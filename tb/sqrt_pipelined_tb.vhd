library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use std.env.finish;

entity sqrt_pipelined_tb is
end entity;

architecture testbench of sqrt_pipelined_tb is
    constant C_IN_BW : integer := 16;
    constant C_OUT_BW : integer := 16;
    constant C_OUT_FRAC: integer := 8;
    constant C_CLK_PERIOD : time := 10 ns;

    signal clk : std_logic := '1';
    signal reset : std_logic := '0';
    signal d_in : std_logic_vector(C_IN_BW - 1 downto 0) := (others => '0');
    signal valid_in : std_logic := '0';
    signal d_out : std_logic_vector(C_OUT_BW - 1 downto 0);
    signal valid_out : std_logic := '0';

    function vector_to_string(v : std_logic_vector) return string is
        variable s : string(1 to v'length);
        variable k : integer := 1;
    begin
        for i in v'range loop
            if v(i) = '1' then
                s(k) := '1';
            else
                s(k) := '0';
            end if;
            k := k + 1;
        end loop;
        return s;
    end function;
begin
    clk <= not clk after C_CLK_PERIOD / 2;

    dut: entity work.sqrt(Behavioral_sqrt_pipelined)
        generic map(
            G_IN_BW => C_IN_BW,
            G_OUT_BW => C_OUT_BW,
            G_OUT_FRAC => C_OUT_FRAC
        )

        port map(
            clk => clk,
            reset => reset,
            d_in => d_in,
            valid_in => valid_in,
            valid_out => valid_out,
            d_out => d_out
        );

    stim_proc: process
        file input_file : text;
        variable line : line;
        variable input : std_logic_vector(C_IN_BW - 1 downto 0);
    begin
        file_open(input_file, "data/sqrt_input.txt", read_mode);

        reset <= '1';
        wait until rising_edge(clk);
        reset <= '0';
        wait until rising_edge(clk);

        valid_in <= '1';
        while not endfile(input_file) loop
            readline(input_file, line);
            read(line, input);
            
            -- send the input data
            d_in <= input;

            -- wait to send next
            wait until rising_edge(clk);
        end loop;

        -- once all of them are done stop, but have enough time for all the others to finish
        valid_in <= '0';
        wait;
    end process;

    grade: process
        file result_file : text;
        variable line   : line;
        variable result : std_logic_vector(C_OUT_BW - 1 downto 0);
        variable errors : natural := 0;
        variable checked : natural := 0;
    begin
        file_open(result_file, "data/sqrt_output.txt", read_mode);

        -- wait for the first valid result
        wait until valid_out = '1';
        while not endfile(result_file) loop
            -- every new rising edge we should have a new result
            wait until rising_edge(clk);

            readline(result_file, line);
            read(line, result);

            checked := checked + 1;
            if d_out /= result then
                errors := errors + 1;
                report "error: got " & vector_to_string(d_out) & ", expected " & vector_to_string(result) severity error;
            end if;
        end loop;

        report "done, checked " & integer'image(checked) & ", errors " & integer'image(errors);

        finish;
    end process;
end architecture;
