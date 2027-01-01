library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.nbody_pkg.all;
use work.nbody_util.all;

-- accumulates all the results of this round and does the saturation of the result.
-- enabled only when `valid_in` is high, and starts the accumulation when `first` is high.
-- pipelined; result is valid 2 cycles after `last` was set high. this is done since we have
-- two adders in this stage (one for the accumulation and the other one for rounding the result)
-- in order to achieve greater cycle frequency.
entity nbody_accum is
    port(
        clk : in std_logic;
        reset : in std_logic;

        valid_in : in std_logic;
        first : in std_logic;
        last : in std_logic;

        cx, cy : in signed(C_C_BW - 1 downto 0);

        valid_out : out std_logic;
        ax, ay : out signed(C_A_BW - 1 downto 0)
    );
end entity;

architecture behavior of nbody_accum is
    -- since there are not a lot of stages, and all of them are contained here we will use
    -- hardcoded constants here, unlike in the main pipeline.
    type valid_pipe_t is array(0 to 1) of std_logic;
    signal valids : valid_pipe_t;

    -- raw accumulated values, results of the first stage. same bitwidth as input values.
    signal acc_x, acc_y : signed(C_C_BW - 1 downto 0);
begin
    pipe_valid: process(clk) is
    begin
        if rising_edge(clk) then
            if reset = '1' then
                valids <= (others => '0');
            else
                -- the results becomes valid once the last has arrived. we propagate this flag
                -- through the pipeline.
                valids(0) <= valid_in and last;
                valids(1) <= valids(0);
            end if;
        end if;
    end process;

    -- last valid is the result
    valid_out <= valids(1);

    stage_accum: process(clk) is
    begin
        if rising_edge(clk) then
            -- first stage, so it can use the inputs directly, no need for piping
            if first = '1' then
                -- first value, so we need to reset the accumulator
                acc_x <= cx;
                acc_y <= cy;
            else
                -- just add it. note: we do not handle the `last` flag explicitly since the
                -- flag is all we need and is set by `pipe_valid` process.
                acc_x <= acc_x + cx;
                acc_y <= acc_y + cy;
            end if;
        end if;
    end process;

    -- output stage
    stage_round_saturate: process(clk) is
    begin
        if rising_edge(clk) then
            -- we first round it using the longer bitwidth, then saturate it and bring it to the shorter range.
            ax <= saturate(round_closest(acc_x, C_S_A, C_C_BW), C_A_BW);
            ay <= saturate(round_closest(acc_y, C_S_A, C_C_BW), C_A_BW);
        end if;
    end process;
end architecture;
