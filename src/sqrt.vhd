library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sqrt is
    generic(
        G_IN_BW : natural;
        G_OUT_BW : natural;
        G_OUT_FRAC : natural
    );
    port(
        clk : in std_logic;
        reset : in std_logic;
        d_in : in std_logic_vector(G_IN_BW - 1 downto 0);
        valid_in : in std_logic;

        d_out : out std_logic_vector(G_OUT_BW - 1 downto 0);
        valid_out : out std_logic
    );
end entity;

architecture Behavioral_sqrt_seq of sqrt is
    -- we have G_IN_BW / 2 iterations, rounded up, + G_OUT_FRAC
    constant ITERATIONS : natural := (G_IN_BW + 1) / 2 + G_OUT_FRAC;
    constant IN_SHIFT_BW : natural := 2 * ITERATIONS;
    constant REM_BW : natural := ITERATIONS + 2;

    signal in_shift : unsigned(IN_SHIFT_BW - 1 downto 0);
    signal remainder : unsigned(REM_BW - 1 downto 0);
    signal root : unsigned(ITERATIONS - 1 downto 0);

    signal counter : integer range 0 to ITERATIONS;

    type state_t is (state_idle, state_calc, state_result);
    signal current_state, next_state : state_t;
begin
    seq_update_state: process(clk) is
    begin
        if rising_edge(clk) then
            if reset = '1' then
                current_state <= state_idle;
            else
                current_state <= next_state;
            end if;
        end if;
    end process;

    comb_next_state: process(all) is
    begin
        case(current_state) is
            when state_idle =>
                if valid_in = '1' then
                    -- if valid data then we start the calculation
                    next_state <= state_calc;
                else
                    -- stay idle
                    next_state <= state_idle;
                end if;
            when state_calc =>
                -- since in the first iteration counter is 0
                if counter = ITERATIONS - 1 then
                    -- this is the last one
                    next_state <= state_result;
                else
                    -- loop more
                    next_state <= state_calc;
                end if;
            when state_result =>
                -- we are here just for a single cycle
                next_state <= state_idle;
        end case;
    end process;

    -- we do not need to handle reset here since the first state after reset is `state_idle`
    -- which will populate it with the right data when it arrives
    seq_update_counter: process(clk)
    begin
        if rising_edge(clk) then
            if current_state = state_calc then
                counter <= counter + 1;
            else
                counter <= 0;
            end if;
        end if;
    end process;

    seq_datapath: process(clk) is
        variable rem_new : unsigned(REM_BW - 1 downto 0);
        variable compare : unsigned(REM_BW - 1 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                in_shift <= (others => '0');
                remainder <= (others => '0');
                root <= (others => '0');
            else
                case current_state is
                    when state_idle =>
                        -- load a value, we may do this only when the data is valid but it makes no diff
                        -- load it into the high bits of a register, the lower ones are zeros
                        -- note: this prepads the number with a zero if its size is odd
                        in_shift <= shift_left(resize(unsigned(d_in), IN_SHIFT_BW), 2 * G_OUT_FRAC);
                        remainder <= (others => '0');
                        root <= (others => '0');
                    when state_calc =>
                        rem_new := remainder(REM_BW - 3 downto 0) &
                            in_shift(IN_SHIFT_BW - 1 downto IN_SHIFT_BW - 2);

                        compare := resize(root & "01", REM_BW);

                        if rem_new >= compare then
                            remainder <= rem_new - compare;
                            root <= resize(root & '1', ITERATIONS);
                        else
                            remainder <= rem_new;
                            root <= resize(root & '0', ITERATIONS);
                        end if;

                        -- shift it by 2 for the next iteration
                        in_shift <= shift_left(in_shift, 2);
                    when state_result =>
                        null;
                end case;
            end if;
        end if;
    end process;

    d_out <= std_logic_vector(resize(root, G_OUT_BW));
    valid_out <= '1' when current_state = state_result else '0';
end architecture;

architecture Behavioral_sqrt_pipelined of sqrt is
    constant STAGES : natural := (G_IN_BW + 1) / 2 + G_OUT_FRAC;
    constant SHIFT_BW : natural := 2 * STAGES;
    constant REM_BW : natural := STAGES + 2;

    type shifts_arr_t is array (0 to STAGES) of unsigned(SHIFT_BW - 1 downto 0);
    type roots_arr_t is array (0 to STAGES) of unsigned(G_OUT_BW - 1 downto 0);
    type rems_arr_t is array (0 to STAGES) of unsigned(REM_BW - 1 downto 0);
    type valids_arr_t is array (0 to STAGES) of std_logic;

    signal shifts : shifts_arr_t;
    signal roots : roots_arr_t;
    signal rems : rems_arr_t;
    signal valids : valids_arr_t;
begin
    shifts(0) <= shift_left(resize(unsigned(d_in), SHIFT_BW), 2 * G_OUT_FRAC);
    roots(0) <= (others => '0');
    rems(0) <= (others => '0');
    valids(0) <= valid_in;

    gen: for k in 0 to STAGES - 1 generate
        st: entity work.sqrt_stage
            generic map(
                G_IN_BW => SHIFT_BW,
                G_ROOT_BW => G_OUT_BW,
                G_REM_BW => REM_BW
            )
            port map(
                clk => clk,
                reset => reset,
                valid_in => valids(k),
                shift_in => shifts(k),
                root_in => roots(k),
                rem_in => rems(k),
                valid_out => valids(k+1),
                shift_out => shifts(k+1),
                root_out => roots(k+1),
                rem_out => rems(k+1)
        );
    end generate;

    d_out <= std_logic_vector(resize(roots(STAGES), G_OUT_BW));
    valid_out <= valids(STAGES);
end architecture;
