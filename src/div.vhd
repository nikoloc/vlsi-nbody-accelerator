library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity div is
    generic (
        G_DIVIDEND_BW : natural := 8;
        G_DIVISOR_BW  : natural := 4;
        G_QUOT_BW     : natural := 8
    );
    port (
        clk       : in  std_logic;
        reset     : in  std_logic;
        dividend  : in  std_logic_vector(G_DIVIDEND_BW - 1 downto 0);
        divisor   : in  std_logic_vector(G_DIVISOR_BW - 1 downto 0);
        valid_in  : in  std_logic;
        quotient  : out std_logic_vector(G_QUOT_BW - 1 downto 0);
        valid_out : out std_logic
    );
end entity div;

architecture Behavioral_div_seq of div is
    constant C_W : natural := G_DIVIDEND_BW + G_QUOT_BW;

    type t_state is (IDLE, RUN);
    signal state : t_state := IDLE;

    signal r_reg   : unsigned(C_W - 1 downto 0) := (others => '0');
    signal d_reg   : unsigned(C_W - 1 downto 0) := (others => '0');
    signal q_reg   : unsigned(G_QUOT_BW - 1 downto 0) := (others => '0');
    signal cnt_reg : natural range 0 to G_QUOT_BW - 1 := 0;
begin

    process(clk)
        variable v_diff : unsigned(C_W - 1 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                state     <= IDLE;
                r_reg     <= (others => '0');
                d_reg     <= (others => '0');
                q_reg     <= (others => '0');
                cnt_reg   <= 0;
                quotient  <= (others => '0');
                valid_out <= '0';
            else
                valid_out <= '0';

                case state is
                    when IDLE =>
                        if valid_in = '1' then
                            if unsigned(divisor) = 0 then
                                quotient  <= (others => '1');
                                valid_out <= '1';
                            else
                                r_reg   <= resize(unsigned(dividend), C_W);
                                d_reg   <= shift_left(resize(unsigned(divisor), C_W), G_QUOT_BW - 1);
                                q_reg   <= (others => '0');
                                cnt_reg <= G_QUOT_BW - 1;
                                state   <= RUN;
                            end if;
                        end if;

                    when RUN =>
                        if r_reg >= d_reg then
                            v_diff := r_reg - d_reg;
                            r_reg  <= v_diff;
                            q_reg  <= q_reg(G_QUOT_BW - 2 downto 0) & '1';
                        else
                            q_reg  <= q_reg(G_QUOT_BW - 2 downto 0) & '0';
                        end if;

                        if cnt_reg = 0 then
                            if r_reg >= d_reg then
                                quotient <= std_logic_vector(q_reg(G_QUOT_BW - 2 downto 0) & '1');
                            else
                                quotient <= std_logic_vector(q_reg(G_QUOT_BW - 2 downto 0) & '0');
                            end if;
                            valid_out <= '1';
                            state     <= IDLE;
                        else
                            d_reg   <= shift_right(d_reg, 1);
                            cnt_reg <= cnt_reg - 1;
                        end if;
                end case;
            end if;
        end if;
    end process;

end architecture Behavioral_div_seq;


architecture Behavioral_div_pipelined of div is

    constant C_W : natural := G_DIVIDEND_BW + G_QUOT_BW;

    type rem_array_t  is array (0 to G_QUOT_BW - 1) of unsigned(C_W - 1 downto 0);
    type div_array_t  is array (0 to G_QUOT_BW - 1) of unsigned(C_W - 1 downto 0);
    type quot_array_t is array (0 to G_QUOT_BW - 1) of unsigned(G_QUOT_BW - 1 downto 0);

    signal rem_pipe   : rem_array_t := (others => (others => '0'));
    signal div_pipe   : div_array_t := (others => (others => '0'));
    signal quot_pipe  : quot_array_t := (others => (others => '0'));
    signal zero_pipe  : std_logic_vector(0 to G_QUOT_BW - 1) := (others => '0');
    signal valid_pipe : std_logic_vector(0 to G_QUOT_BW - 1) := (others => '0');

begin

    process(clk)
        variable v_rem  : unsigned(C_W - 1 downto 0);
        variable v_div  : unsigned(C_W - 1 downto 0);
        variable v_quot : unsigned(G_QUOT_BW - 1 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                rem_pipe   <= (others => (others => '0'));
                div_pipe   <= (others => (others => '0'));
                quot_pipe  <= (others => (others => '0'));
                zero_pipe  <= (others => '0');
                valid_pipe <= (others => '0');
            else
                valid_pipe(0) <= valid_in;
                if valid_in = '1' then
                    if unsigned(divisor) = 0 then
                        zero_pipe(0) <= '1';
                        rem_pipe(0)  <= (others => '0');
                        div_pipe(0)  <= (others => '0');
                        quot_pipe(0) <= (others => '1');
                    else
                        zero_pipe(0) <= '0';
                        v_rem  := resize(unsigned(dividend), C_W);
                        v_div  := shift_left(resize(unsigned(divisor), C_W), G_QUOT_BW - 1);
                        v_quot := (others => '0');
                        if v_rem >= v_div then
                            v_rem := v_rem - v_div;
                            v_quot(G_QUOT_BW - 1) := '1';
                        end if;
                        rem_pipe(0)  <= v_rem;
                        div_pipe(0)  <= shift_right(v_div, 1);
                        quot_pipe(0) <= v_quot;
                    end if;
                else
                    zero_pipe(0) <= '0';
                    rem_pipe(0)  <= (others => '0');
                    div_pipe(0)  <= (others => '0');
                    quot_pipe(0) <= (others => '0');
                end if;

                for i in 1 to G_QUOT_BW - 1 loop
                    valid_pipe(i) <= valid_pipe(i - 1);
                    zero_pipe(i)  <= zero_pipe(i - 1);
                    if valid_pipe(i - 1) = '1' then
                        if zero_pipe(i - 1) = '1' then
                            rem_pipe(i)  <= (others => '0');
                            div_pipe(i)  <= (others => '0');
                            quot_pipe(i) <= (others => '1');
                        else
                            v_rem  := rem_pipe(i - 1);
                            v_div  := div_pipe(i - 1);
                            v_quot := quot_pipe(i - 1);
                            if v_rem >= v_div then
                                v_rem := v_rem - v_div;
                                v_quot(G_QUOT_BW - 1 - i) := '1';
                            else
                                v_quot(G_QUOT_BW - 1 - i) := '0';
                            end if;
                            rem_pipe(i)  <= v_rem;
                            div_pipe(i)  <= shift_right(v_div, 1);
                            quot_pipe(i) <= v_quot;
                        end if;
                    else
                        rem_pipe(i)  <= (others => '0');
                        div_pipe(i)  <= (others => '0');
                        quot_pipe(i) <= (others => '0');
                    end if;
                end loop;
            end if;
        end if;
    end process;

    quotient  <= std_logic_vector(quot_pipe(G_QUOT_BW - 1));
    valid_out <= valid_pipe(G_QUOT_BW - 1);

end architecture Behavioral_div_pipelined;