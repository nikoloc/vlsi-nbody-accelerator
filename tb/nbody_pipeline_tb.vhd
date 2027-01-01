library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.nbody_pkg.all;

use std.env.finish;

entity nbody_pipeline_tb is
end entity;

architecture testbench of nbody_pipeline_tb is
    constant CLK_PERIOD : time := 10 ns;
    signal clk : std_logic := '0';
    signal reset : std_logic := '0';

    signal x_i, y_i :  signed(C_POS_BW - 1 downto 0) := (others => '0');

    signal x_j, y_j : signed(C_POS_BW - 1 downto 0) := (others => '0');
    signal m_j : unsigned(C_M_BW - 1 downto 0) := (others => '0');

    signal eps2 : unsigned(C_R2_BW - 1 downto 0) := (others => '0');

    signal valid_in, first_in, last_in : std_logic := '0';
    signal valid_out, first_out, last_out : std_logic := '0';

    signal cx, cy : signed(C_C_BW - 1 downto 0) := (others => '0');
begin
    clk <= not clk after CLK_PERIOD / 2;
    
    dut: entity work.nbody_pipeline
        port map(
            clk => clk,     
            reset => reset,
            x_i => x_i,
            y_i => y_i,
            x_j => x_j,
            y_j => y_j,
            m_j => m_j,
            eps2 => eps2,
            valid_in => valid_in,
            first_in => first_in,
            last_in => last_in,
            valid_out => valid_out,
            first_out => first_out,
            last_out => last_out,
            cx => cx,
            cy => cy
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

        x_i <= to_signed(0, C_POS_BW);
        y_i <= to_signed(0, C_POS_BW);

        x_j <= to_signed(19661, C_POS_BW);
        y_j <= to_signed(26214, C_POS_BW);
        m_j <= to_unsigned(8388608, C_M_BW);

        eps2 <= to_unsigned(15099, C_R2_BW);

        wait until rising_edge(clk);

        -- second pair, generated from the notebook with params `m_j = 0.7`, `x_j = 0.23` and `y_j = -0.5`
        first_in <= '0';
        last_in <= '1';

        x_j <= to_signed(15073, C_POS_BW);
        y_j <= to_signed(-32768, C_POS_BW);
        m_j <= to_unsigned(11744051, C_M_BW);

        wait until rising_edge(clk);
        valid_in <= '0';
        first_in <= '0';
        last_in <= '0';

        wait;
    end process;

    check: process is
    begin
        wait until valid_out = '1' and rising_edge(clk);

        -- the results are now comming every cycle; we have two
        assert cx = to_signed(20025036, C_C_BW) and cy = to_signed(26699369, C_C_BW)
            report "first calculation not right" severity error;

        assert first_out = '1' report "not marked as first" severity error;
        assert last_out = '0' report "marked as last when not" severity error;

        -- next 
        wait until rising_edge(clk);

        assert cx = to_signed(16130984, C_C_BW) and cy = to_signed(-35068008, C_C_BW)
            report "second calculation not right" severity error;

        assert valid_out = '1' report "not marked as valid" severity error;
        assert first_out = '0' report "marked as first when not" severity error;
        assert last_out = '1' report "not marked as last" severity error;

        -- so the results are easier to zoom into on the waveforms
        wait for 20 * CLK_PERIOD;
        finish;
    end process;
end architecture;

