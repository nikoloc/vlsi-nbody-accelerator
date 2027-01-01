library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.nbody_pkg.all;

use std.env.finish;

entity nbody_accum_tb is
end entity;

architecture testbench of nbody_accum_tb is
    constant CLK_PERIOD : time := 10 ns;
    signal clk : std_logic := '0';
    signal reset : std_logic := '0';

    signal valid_in, first_in, last_in : std_logic := '0';
    signal valid_out : std_logic := '0';

    signal cx, cy : signed(C_C_BW - 1 downto 0) := (others => '0');
    signal ax, ay : signed(C_A_BW - 1 downto 0);

    constant A_MAX : signed(C_A_BW - 1 downto 0) := (C_A_BW - 1 => '0', others => '1');
    constant A_MIN : signed(C_A_BW - 1 downto 0) := (C_A_BW - 1 => '1', others => '0');
begin
    clk <= not clk after CLK_PERIOD / 2;
    
    dut: entity work.nbody_accum
        port map(
            clk => clk,     
            reset => reset,
            valid_in => valid_in,
            first => first_in,
            last => last_in,
            valid_out => valid_out,
            cx => cx,
            cy => cy,
            ax => ax,
            ay => ay
        );

    stim: process is
    begin
        wait for 5 * CLK_PERIOD;

        reset <= '1';
        wait for 5 * CLK_PERIOD;
        reset <= '0';
        wait for 5 * CLK_PERIOD;

        wait until rising_edge(clk);

        valid_in <= '1';
        first_in <= '1';
        last_in <= '0';

        -- write the values from the `nbody_pipeline` testbench
        cx <= to_signed(20025036, C_C_BW);
        cy <= to_signed(26699369, C_C_BW);

        wait until rising_edge(clk);
        first_in <= '0';
        last_in <= '1';

        -- second pair
        cx <= to_signed(16130984, C_C_BW);
        cy <= to_signed(-35068008, C_C_BW);

        wait until rising_edge(clk);

        -- second round, back to back
        first_in <= '1';
        last_in <= '0';
        cx <= to_signed(20025036, C_C_BW);
        cy <= to_signed(26699369, C_C_BW);
        wait until rising_edge(clk);

        first_in <= '0';
        last_in <= '1';
        cx <= to_signed(16130984, C_C_BW);
        cy <= to_signed(-35068008, C_C_BW);
        wait until rising_edge(clk);

        -- single pair
        first_in <= '1';
        last_in <= '1';
        cx <= to_signed(20025036, C_C_BW);
        cy <= to_signed(26699369, C_C_BW);
        wait until rising_edge(clk);

        -- saturation by providing a single big-big pair
        cx <= shift_left(to_signed(1, C_C_BW), 40);
        cy <= - shift_left(to_signed(1, C_C_BW), 40);
        wait until rising_edge(clk);

        valid_in <= '0';
        first_in <= '0';
        last_in <= '0';
        wait;
    end process;

    check: process is
    begin
        wait until valid_out = '1' and rising_edge(clk);

        assert ax = to_signed(2259751, C_A_BW) and ay = to_signed(-523040, C_A_BW)
            report "value not right" severity error;

        wait until rising_edge(clk);
        assert valid_out = '0' report "marked as valid when not" severity error;

        wait until rising_edge(clk);
        assert valid_out = '1' and ax = to_signed(2259751, C_A_BW) and ay = to_signed(-523040, C_A_BW)
            report "second round" severity error;

        wait until rising_edge(clk);
        assert valid_out = '1' and ax = to_signed(1251565, C_A_BW) and ay = to_signed(1668711, C_A_BW)
            report "one value" severity error;

        wait until rising_edge(clk);
        assert valid_out = '1' and ax = A_MAX and ay = A_MIN
            report "saturation" severity error;

        wait for 20 * CLK_PERIOD;
        finish;
    end process;
end architecture;

