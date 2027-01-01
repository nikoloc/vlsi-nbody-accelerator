library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.nbody_pkg.all;
use work.nbody_util.all;

entity nbody_pipeline is
    port(
        clk : in std_logic;
        reset : in std_logic; -- active high

        -- we assume that i-th body parametars are valid from the first to the last cycle.
        -- the user has to ensure so
        x_i, y_i : in signed(C_POS_BW - 1 downto 0);

        -- in order for this pipeline to not think a lot, we pass it all the values externaly.
        -- this means the logic here is easier to follow, because there is no memory access anywhere,
        -- and also easier to test, as this is the part of the project thats the most error-prone.
        -- the interface assumes that once `valid_in` is set the first j-th body parametars arrive
        x_j, y_j : in signed(C_POS_BW - 1 downto 0);
        m_j : in unsigned(C_M_BW - 1 downto 0);

        eps2 : in unsigned(C_R2_BW - 1 downto 0);

        -- this we receive from the control unit
        valid_in : in std_logic;
        first_in : in std_logic; 
        last_in : in std_logic;

        -- we pipe those inputs all the way to the end of the pipeline, so the accumulator knows when to do what
        valid_out : out std_logic;
        first_out : out std_logic; 
        last_out : out std_logic;

        cx, cy : out signed(C_C_BW - 1 downto 0)
    );
end entity;

architecture behavior of nbody_pipeline is
    -- everthing that needs to be pipelined through multiple stages we do the following way: we create a pipe (array)
    -- whose indices mark the first and the last stage the value is used. that way, if some result should be calculated
    -- in the k-th stage for the first time, and used til l-th case, the indices are going to be k-th through l-th, and the
    -- first write in them should be in the k-th stage process. it also makes for a sort of double check when coding.

    -- latencies of the modules, same as their number of stages
    constant SQRT_LATENCY : natural := (C_SQRT_IN_BW + 1) / 2 + C_SQRT_OUT_FRAC;
    constant DIV_LATENCY : natural := C_DIV_QUOT_BW;
    
    -- these next constants keep count of how many clocks are there until k-th stage. note that these would ideally follow
    -- the stage count, but since we have sqrt/div components that take multiple cycles (but are still pipelined) we calculate
    -- these explicitly.
    constant CLK_DX_DY : natural := 1;
    constant CLK_DX_DY_SQUARED : natural := 1;
    constant CLK_DX_DY_SQUARED_SUM : natural := 1;
    constant CLK_ESP2_SUM : natural := 1;
    constant CLK_SQRT : natural := SQRT_LATENCY;
    constant CLK_R_CUBED : natural := 1; -- TODO: pipeline
    constant CLK_DIV : natural := DIV_LATENCY;
    constant CLK_INV_SATURATE : natural := 1;
    constant CLK_K : natural := 1; -- TODO: pipeline this
    constant CLK_K_ROUND : natural := 1;
    constant CLK_K_DX_DY : natural := 1; -- TODO: pipeline
    constant CLK_CX_CY : natural := 1; -- TODO: pipeline

    -- cummulative clocks for the stage
    constant CUMM_DX_DY : natural := CLK_DX_DY;
    constant CUMM_DX_DY_SQUARED : natural := CUMM_DX_DY + CLK_DX_DY_SQUARED;
    constant CUMM_DX_DY_SQUARED_SUM : natural := CUMM_DX_DY_SQUARED + CLK_DX_DY_SQUARED_SUM;
    constant CUMM_EPS2_SUM : natural := CUMM_DX_DY_SQUARED_SUM + CLK_ESP2_SUM;
    constant CUMM_SQRT : natural := CUMM_EPS2_SUM + CLK_SQRT;
    constant CUMM_R_CUBED : natural := CUMM_SQRT + CLK_R_CUBED;
    constant CUMM_DIV : natural := CUMM_R_CUBED + CLK_DIV;
    constant CUMM_INV_SATURATE : natural := CUMM_DIV + CLK_INV_SATURATE;
    constant CUMM_K : natural := CUMM_INV_SATURATE + CLK_K;
    constant CUMM_K_ROUND : natural := CUMM_K + CLK_K_ROUND;
    constant CUMM_K_DX_DY : natural := CUMM_K_ROUND + CLK_K_DX_DY;
    constant CUMM_CX_CY : natural := CUMM_K_DX_DY + CLK_CX_CY;

    -- results are dx and dy, and are needed in all the later stages, so make a pipe for them. bitwidth needs to be
    -- one bit longer than those for positions. we need it first in the stage where they are calculated and lastly after the
    -- k_round stage, where they are used for k dx/dy calculations.
    type dx_dy_pipe_t is array(CUMM_DX_DY to CUMM_K_ROUND) of signed(C_DX_BW - 1 downto 0);
    signal dx_reg, dy_reg : dx_dy_pipe_t;

    -- these are not piped afterwards, so a single register is needed. format 6.32
    signal dx_squared_reg, dy_squared_reg : unsigned(2 * C_DX_BW - 1 downto 0);

    -- rounded down to the size of r squared, as need by the spec. format 6.24
    signal dx_dy_squared_sum_reg : unsigned(C_R2_BW - 1 downto 0);

    -- previous plus esp2, needed after the sqrt calculation, so pipe it through it
    type r_squared_pipe_t is array(CUMM_EPS2_SUM to CUMM_SQRT) of unsigned(C_R2_BW - 1 downto 0);
    signal r_squared_reg : r_squared_pipe_t;
    
    -- each of these is one pipeline stage
    signal r_reg : unsigned(C_R_BW - 1 downto 0);
    signal r_cubed_reg : unsigned(C_R3_BW - 1 downto 0);
    signal inv_reg : unsigned(C_INV_BW - 1 downto 0);
    signal inv_saturated_reg : unsigned(C_INV_BW - 1 downto 0);

    -- for calculating `k` we need `m_j` which is the input to the pipeline, hence we need to pipe it all the way to here.
    type m_j_pipe is array(CUMM_DX_DY to CUMM_INV_SATURATE) of unsigned(C_M_BW - 1 downto 0);
    signal m_j_reg : m_j_pipe;

    -- raw calculation, not rounded. of the shape 16.40
    signal k_reg : unsigned(C_M_BW + C_INV_BW - 1 downto 0);
    -- actual k per spec, 16.20
    signal k_rounded_reg : unsigned(C_K_BW - 1 downto 0);

    -- not rounded, rounded ones are the outputs `cx` and `cy`. plus ones are there for the zero-extension of the unsigned
    -- k_rounded. of the shape 20.36
    signal k_dx : signed(C_K_BW + 1 + C_DX_BW - 1 downto 0);
    signal k_dy : signed(C_K_BW + 1 + C_DX_BW - 1 downto 0);
    
    -- in order to track the `valid`, `first` and `last` flags we create a pipe for them.
    type flags_t is array(CUMM_DX_DY to CUMM_CX_CY) of std_logic;
    signal valids, firsts, lasts : flags_t;
begin
    pipe_inputs_through: process(clk) is
    begin
        if rising_edge(clk) then
            -- write the input `m_j` into the first register
            m_j_reg(CUMM_DX_DY) <= m_j;
            -- for others wepipe them til the end.
            for i in m_j_reg'low + 1 to m_j_reg'high loop
                m_j_reg(i) <= m_j_reg(i - 1);
            end loop;

            if reset = '1' then
                -- on reset just set every valid flag to '0'
                valids(CUMM_DX_DY) <= '0';
            else
                valids(CUMM_DX_DY) <= valid_in;
            end if;

            firsts(CUMM_DX_DY) <= first_in;
            lasts(CUMM_DX_DY) <= last_in;

            for i in valids'low + 1 to valids'high loop
                -- since they are of the same length, we put everything in the same loop
                if reset = '1' then
                    valids(i) <= '0';
                else
                    valids(i) <= valids(i - 1);
                end if;

                firsts(i) <= firsts(i - 1);
                lasts(i) <= lasts(i - 1);
            end loop;
        end if;
    end process;

    -- last in the array is already a register synced with other data in the pipeline, -- so this is just a regular
    -- connection.
    valid_out <= valids(valids'high);
    first_out <= firsts(firsts'high);
    last_out <= lasts(lasts'high);

    -- calculating dx and dy
    stage_dx_dy: process(clk) is
    begin
        if rising_edge(clk) then
            -- we need to resize (sign extend) the inputs and only then subtract. note: they have the same number of decimals,
            -- so no need to shift them beforehand.
            dx_reg(CUMM_DX_DY) <= resize(x_j, C_DX_BW) - resize(x_i, C_DX_BW);
            dy_reg(CUMM_DX_DY) <= resize(y_j, C_DX_BW) - resize(y_i, C_DX_BW);

            -- and pipe them through; note: it would be nicer to extract this logic to a separate process, but then we get
            -- multiple drivers for the same signal situation even tho the indices are never overlapping. doing it this way 
            -- then.
            for i in dx_reg'low + 1 to dx_reg'high loop
                dx_reg(i) <= dx_reg(i - 1);
            end loop;

            for i in dy_reg'low + 1 to dy_reg'high loop
                dy_reg(i) <= dy_reg(i - 1);
            end loop;
        end if;
    end process;

    stage_dx_dy_squared: process(clk) is
    begin 
        if rising_edge(clk) then
            dx_squared_reg <= unsigned(dx_reg(CUMM_DX_DY) * dx_reg(CUMM_DX_DY));
            dy_squared_reg <= unsigned(dy_reg(CUMM_DX_DY) * dy_reg(CUMM_DX_DY));
        end if;
    end process;

    stage_dx_dy_squared_sum: process(clk) is 
    begin
        if rising_edge(clk) then
            dx_dy_squared_sum_reg <= round_down(dx_squared_reg + dy_squared_reg, C_S_R2, C_R2_BW);
        end if;
    end process;

    stage_esp2_sum: process(clk) is
    begin
        if rising_edge(clk) then
            r_squared_reg(CUMM_EPS2_SUM) <= dx_dy_squared_sum_reg + eps2;

            -- and pipe it through
            for i in r_squared_reg'low + 1 to r_squared_reg'high loop
                r_squared_reg(i) <= r_squared_reg(i - 1);
            end loop;
        end if;

    end process;

    stage_sqrt: entity work.sqrt(behavioral_sqrt_pipelined)
        generic map(
            G_IN_BW => C_SQRT_IN_BW,
            G_OUT_BW => C_SQRT_OUT_BW,
            G_OUT_FRAC => C_SQRT_OUT_FRAC
        )

        port map(
            clk => clk,
            reset => reset,
            d_in => r_squared_reg(CUMM_EPS2_SUM),
            -- we are going to pipe it manually along side. since we already have the pipe array, it is easier to use it then
            -- to cut it in two parts. unused registers are probably going to be removed by vivado.
            -- force it to work at all times.
            valid_in => '1',
            d_out => r_reg,
            valid_out => open
        );

    stage_r_cubed: process(clk) is
    begin
        if rising_edge(clk) then
            -- get the r squared from the end of the pipe, this is the value that has propagated the same amount as the sqrt
            -- calcluation took. r_reg holds the value as 3.20 fixed point number, and r_squared is 6.24. the result is a 9.44
            -- fixed point number we need to cut to 8.24, so we first shift it right to align the fixed point and then cut it.
            -- note: extracted the round down logic into a separate function.
            r_cubed_reg <= round_down(r_reg * r_squared_reg(CUMM_SQRT), C_S_R3, C_R3_BW);
        end if;
    end process;


    stage_div: entity work.div(behavioral_div_pipelined)
        generic map(
            G_DIVIDEND_BW => C_DIV_DIVIDEND_BW,
            G_DIVISOR_BW => C_DIV_DIVISOR_BW,
            G_QUOT_BW => C_DIV_QUOT_BW
        )

        port map(
            clk => clk,
            reset => reset,
            dividend => shift_left(to_unsigned(1, C_DIV_DIVIDEND_BW), C_DIV_ONE_BIT),
            divisor => r_cubed_reg,
            -- force it to work at all times
            valid_in => '1',
            quotient => inv_reg,
            valid_out => open
        );

    stage_inv_saturate: process(clk) is
    begin
        if rising_edge(clk) then
            -- TODO: actually do the saturation, rn we just pass it
            inv_saturated_reg <= inv_reg; 
        end if;
    end process;

    stage_k: process(clk) is
    begin
        if rising_edge(clk) then
            k_reg <= m_j_reg(CUMM_INV_SATURATE) * inv_saturated_reg;
        end if;
    end process;

    stage_k_round: process(clk) is
        -- `k_reg` holds the value as 16.40 fixed point number, and we need to round it to a 16.20 number. hence we first add
        -- the one bellow the least significant bit and only then cut the rest of. note: this logic has been extracted into a
        -- function found in the `nbody_util` package because it is used a few times more.
    begin
        if rising_edge(clk) then
            k_rounded_reg <= round_closest(k_reg, C_S_K, C_K_BW);
        end if;
    end process;

    stage_k_dx_dy: process(clk) is
    begin
        if rising_edge(clk) then
            -- we need to extend it with a zero so we can safely interpret it as a signed value (else it would be sign extended
            -- which is not wanted).
            k_dx <= signed('0' & k_rounded_reg) * dx_reg(CUMM_K_ROUND);
            k_dy <= signed('0' & k_rounded_reg) * dy_reg(CUMM_K_ROUND);
        end if;
    end process;

    -- this is the output stage
    stage_cx_cy: process(clk) is
    begin
        if rising_edge(clk) then
            cx <= round_closest(k_dx, C_S_C, C_C_BW);
            cy <= round_closest(k_dy, C_S_C, C_C_BW);
        end if;
    end process;
end architecture;
