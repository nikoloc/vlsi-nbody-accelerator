library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.nbody_pkg.all;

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
    
    -- these next constants keep count of how many clocks are there until k-th stage. note that these would ideally follow
    -- the stage count, but since we have sqrt/div components that take multiple cycles (but are still pipelined) we calculate
    -- these explicitly.
    constant CLK_STAGE_0 : natural := 1;
    constant CLK_UNTIL_STAGE_1 : natural := CLK_STAGE_0;

    -- stage 0: results are dx and dy, and are needed in all the later stages, so make a pipe for them.
    -- bitwidth needs to be one bit longer than those for positions.
    -- TODO: 12 is hardcoded now
    type dx_dy_reg_t is array(0 to 12) of signed(C_DX_BW - 1 downto 0);
    signal dx_reg, dy_reg : dx_dy_reg_t;
begin
    -- stage 0: calculating dx and dy. latency: 1 (clk)
    stage_0: process(clk) is
    begin
        if rising_edge(clk) then
            -- no need for reset (TODO: i think?), since we can just mark it as not valid
            -- we need to resize (sign extend) the input registers and only then subtract
            dx_reg <= resize(x_j, C_DX_BW) - resize(x_i, C_DX_BW);
            dy_reg <= resize(y_j, C_DX_BW) - resize(y_i, C_DX_BW);

            -- we also need `x_i`, `x_j` in later stages, so pipe them
        end if;
    end process;

    -- stage 1: 

    sqrt: entity work.sqrt(behavioral_sqrt_pipelined)
        generic map(
            G_IN_BW => C_SQRT_IN_BW,
            G_OUT_BW => C_SQRT_OUT_BW,
            G_OUT_FRAC => C_SQRT_OUT_FRAC
        )

        port map(
            clk => clk,
            reset => reset,
            d_in => open,
            valid_in => open,
            d_out => open,
            valid_out => open
        );

    div: entity work.div(behavioral_div_pipelined)
        generic map(
            G_DIVIDEND_BW => C_DIV_DIVIDEND_BW,
            G_DIVISOR_BW => C_DIV_DIVISOR_BW,
            G_QUOT_BW => C_DIV_QUOT_BW
        )

        port map(
            clk => clk,
            reset => reset,
            dividend => open,
            divisor => open,
            valid_in => open,
            quotient => open,
            valid_out => open
        );
end architecture;
