library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity div_pipelined_tb is
end entity;

architecture testbench of div_pipelined_tb is

    constant C_DIVIDEND_BW : integer := 41;
    constant C_DIVISOR_BW  : integer := 32;
    constant C_QUOT_BW     : integer := 32;
    constant C_CLK_PERIOD  : time := 10 ns;

    signal clk       : std_logic := '1';
    signal reset     : std_logic := '0';
    signal dividend  : std_logic_vector(C_DIVIDEND_BW - 1 downto 0) := (others => '0');
    signal divisor   : std_logic_vector(C_DIVISOR_BW - 1 downto 0) := (others => '0');
    signal valid_in  : std_logic := '0';
    signal quotient  : std_logic_vector(C_QUOT_BW - 1 downto 0);
    signal valid_out : std_logic;
    signal quot_exp  : std_logic_vector(C_QUOT_BW - 1 downto 0);
    signal sim_done  : boolean := false;

    function bv_to_string(v : bit_vector) return string is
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

    clk <= not clk after C_CLK_PERIOD / 2 when not sim_done else clk;

    dut: entity work.div(Behavioral_div_pipelined)
        generic map (
            G_DIVIDEND_BW => C_DIVIDEND_BW,
            G_DIVISOR_BW  => C_DIVISOR_BW,
            G_QUOT_BW     => C_QUOT_BW
        )
        port map (
            clk       => clk,
            reset     => reset,
            dividend  => dividend,
            divisor   => divisor,
            valid_in  => valid_in,
            quotient  => quotient,
            valid_out => valid_out
        );

    stim_proc: process
        file n_file : text;
        file d_file : text;
        variable v_n_line, v_d_line : line;
        variable v_n_vec : bit_vector(C_DIVIDEND_BW - 1 downto 0);
        variable v_d_vec : bit_vector(C_DIVISOR_BW - 1 downto 0);
    begin
        file_open(n_file, "data/div_dividend.txt", read_mode);
        file_open(d_file, "data/div_divisor.txt",  read_mode);

        reset <= '1';
        valid_in <= '0';
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        reset <= '0';

        while not endfile(n_file) loop
            readline(n_file, v_n_line); read(v_n_line, v_n_vec);
            readline(d_file, v_d_line); read(v_d_line, v_d_vec);

            dividend <= to_stdlogicvector(v_n_vec);
            divisor  <= to_stdlogicvector(v_d_vec);
            valid_in <= '1';
            wait until rising_edge(clk);
        end loop;

        valid_in <= '0';
        wait;
    end process;

    check_proc: process
        file ref_file : text;
        variable v_ref_line : line;
        variable v_ref_vec  : bit_vector(C_QUOT_BW - 1 downto 0);
        variable v_errors   : integer := 0;
        variable v_count    : integer := 0;
    begin
        file_open(ref_file, "data/div_quotient.txt", read_mode);

        while not endfile(ref_file) loop
            wait until rising_edge(clk);
            if valid_out = '1' then
                readline(ref_file, v_ref_line);
                read(v_ref_line, v_ref_vec);
                quot_exp <= to_stdlogicvector(v_ref_vec);
                v_count := v_count + 1;
                if quotient /= to_stdlogicvector(v_ref_vec) then
                    v_errors := v_errors + 1;
                    report "GRESKA na vektoru " & integer'image(v_count) &
                           ": dobijeno " & bv_to_string(to_bitvector(quotient)) &
                           ", ocekivano " & bv_to_string(v_ref_vec)
                        severity error;
                end if;
            end if;
        end loop;

        report "Provereno " & integer'image(v_count) & " deljenja, gresaka: " &
               integer'image(v_errors) severity note;
        sim_done <= true;
        wait;
    end process;

end architecture;
