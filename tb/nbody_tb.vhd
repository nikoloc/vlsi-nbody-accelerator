----------------------------------------------------------------------------------
-- nbody_tb: testbench za akcelerator nbody_accel. Ovaj fajl je DAT.
--
-- Potrebni fajlovi (generise ih notebook nbody_model.ipynb), dodati ih kao
-- Simulation Sources:
--   x_init.dat, y_init.dat, m_init.dat : sadrzaj ulaznih memorija (1024 linije)
--   nbody_params.txt                   : broj tela N i eps2 (dekadno, po jedna linija)
--   ax_expected.txt, ay_expected.txt   : ocekivana ubrzanja (N linija, 32 bita)
--
-- Testbench pokrece obradu, proverava svaki upis rezultata u trenutku upisa,
-- upisuje rezultate u fajl acc_out.txt (adresa, ax, ay, dekadno) i na kraju
-- proverava da je za svako telo upisan tacno jedan rezultat.
----------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.nbody_pkg.all;

entity nbody_tb is
end nbody_tb;

architecture Test of nbody_tb is
    constant C_ADDR_BW    : integer := 10;
    constant C_DEPTH      : integer := 2**C_ADDR_BW;
    constant C_CLK_PERIOD : time    := 10 ns;
    constant C_TIMEOUT    : time    := 50 ms;

    signal clk      : std_logic := '1';
    signal reset    : std_logic := '1';
    signal start    : std_logic := '0';
    signal n_bodies : std_logic_vector(C_ADDR_BW downto 0) := (others => '0');
    signal eps2     : std_logic_vector(C_R2_BW-1 downto 0) := (others => '0');
    signal busy     : std_logic;
    signal done     : std_logic;
    signal cycles   : std_logic_vector(31 downto 0);
    signal rd_en    : std_logic;
    signal rd_addr  : std_logic_vector(C_ADDR_BW-1 downto 0);
    signal x_word, y_word, m_word : std_logic_vector(31 downto 0);
    signal wr_en    : std_logic;
    signal wr_addr  : std_logic_vector(C_ADDR_BW-1 downto 0);
    signal ax_out   : std_logic_vector(C_A_BW-1 downto 0);
    signal ay_out   : std_logic_vector(C_A_BW-1 downto 0);

    type acc_arr_t is array (0 to C_DEPTH-1) of std_logic_vector(31 downto 0);
    type cnt_arr_t is array (0 to C_DEPTH-1) of integer;
    signal n_int : integer := 0;
    signal test_done : boolean := false;
    signal sim_done  : boolean := false;
    -- Port A memorija se ne koristi (nule; VHDL-93 ne dozvoljava izraz u port map)
    signal zero_addr : std_logic_vector(C_ADDR_BW-1 downto 0) := (others => '0');
    signal zero_data : std_logic_vector(31 downto 0) := (others => '0');

    impure function read_expected(fname : string; n : integer) return acc_arr_t is
        file f : text;
        variable l : line;
        variable b : bit_vector(31 downto 0);
        variable a : acc_arr_t := (others => (others => '0'));
    begin
        file_open(f, fname, read_mode);
        for i in 0 to n-1 loop
            readline(f, l);
            read(l, b);
            a(i) := to_stdlogicvector(b);
        end loop;
        file_close(f);
        return a;
    end function;

begin
    -- Takt staje kada se test zavrsi (sim_done = true), pa se simulacija zavrsava sama
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    -- Ulazne memorije (port A se ne koristi)
    ram_x : entity work.body_ram
        generic map (G_RAM_WIDTH => 32, G_RAM_DEPTH => C_DEPTH, G_INIT_FILE => "x_init.dat")
        port map (clka => clk, wea => '0', addra => zero_addr, dina => zero_data,
                  enb => rd_en, addrb => rd_addr, doutb => x_word);
    ram_y : entity work.body_ram
        generic map (G_RAM_WIDTH => 32, G_RAM_DEPTH => C_DEPTH, G_INIT_FILE => "y_init.dat")
        port map (clka => clk, wea => '0', addra => zero_addr, dina => zero_data,
                  enb => rd_en, addrb => rd_addr, doutb => y_word);
    ram_m : entity work.body_ram
        generic map (G_RAM_WIDTH => 32, G_RAM_DEPTH => C_DEPTH, G_INIT_FILE => "m_init.dat")
        port map (clka => clk, wea => '0', addra => zero_addr, dina => zero_data,
                  enb => rd_en, addrb => rd_addr, doutb => m_word);

    dut : entity work.nbody_accel
        generic map (G_ADDR_BW => C_ADDR_BW)
        port map (
            clk => clk, reset => reset, start => start, n_bodies => n_bodies, eps2 => eps2,
            busy => busy, done => done, cycles => cycles,
            rd_en => rd_en, rd_addr => rd_addr,
            x_in => x_word(C_POS_BW-1 downto 0), y_in => y_word(C_POS_BW-1 downto 0), m_in => m_word(C_M_BW-1 downto 0),
            wr_en => wr_en, wr_addr => wr_addr, ax_out => ax_out, ay_out => ay_out);

    ---------------------------------------------------------------------------
    -- Pokretanje obrade
    ---------------------------------------------------------------------------
    stim_proc : process
        file pf : text;
        variable l : line;
        variable v_n, v_eps2 : integer;
    begin
        file_open(pf, "nbody_params.txt", read_mode);
        readline(pf, l); read(l, v_n);
        readline(pf, l); read(l, v_eps2);
        file_close(pf);
        n_int    <= v_n;
        n_bodies <= std_logic_vector(to_unsigned(v_n, C_ADDR_BW+1));
        eps2     <= std_logic_vector(to_unsigned(v_eps2, C_R2_BW));

        reset <= '1';
        wait for C_CLK_PERIOD*4;
        wait until rising_edge(clk);
        reset <= '0';
        wait for C_CLK_PERIOD*4;
        wait until rising_edge(clk);
        start <= '1';
        wait until rising_edge(clk);
        start <= '0';

        wait until done = '1' for C_TIMEOUT;
        assert done = '1' report "GRESKA: obrada nije zavrsena (timeout)" severity failure;
        wait for C_CLK_PERIOD*4;
        test_done <= true;
        wait;
    end process;

    ---------------------------------------------------------------------------
    -- Provera upisa i upis rezultata u fajl
    ---------------------------------------------------------------------------
    check_proc : process
        file of_h : text;
        variable l : line;
        variable exp_ax, exp_ay : acc_arr_t;
        variable cnt : cnt_arr_t := (others => 0);
        variable errors, writes, a : integer := 0;
    begin
        file_open(of_h, "acc_out.txt", write_mode);
        wait until reset = '0';
        exp_ax := read_expected("ax_expected.txt", n_int);
        exp_ay := read_expected("ay_expected.txt", n_int);

        loop
            wait until rising_edge(clk) or test_done;
            exit when test_done;
            if wr_en = '1' then
                a := to_integer(unsigned(wr_addr));
                writes := writes + 1;
                write(l, a); write(l, string'(" "));
                write(l, to_integer(signed(ax_out))); write(l, string'(" "));
                write(l, to_integer(signed(ay_out)));
                writeline(of_h, l);
                if a >= n_int then
                    errors := errors + 1;
                    report "GRESKA: upis na adresu " & integer'image(a) & " >= N" severity error;
                else
                    cnt(a) := cnt(a) + 1;
                    if to_integer(signed(ax_out)) /= to_integer(signed(exp_ax(a))) or
                       to_integer(signed(ay_out)) /= to_integer(signed(exp_ay(a))) then
                        errors := errors + 1;
                        report "GRESKA: telo " & integer'image(a) &
                               " ax=" & integer'image(to_integer(signed(ax_out))) &
                               " (ocekivano " & integer'image(to_integer(signed(exp_ax(a)))) & ")" &
                               " ay=" & integer'image(to_integer(signed(ay_out))) &
                               " (ocekivano " & integer'image(to_integer(signed(exp_ay(a)))) & ")"
                            severity error;
                    end if;
                end if;
            end if;
        end loop;

        for i in 0 to n_int-1 loop
            if cnt(i) /= 1 then
                errors := errors + 1;
                report "GRESKA: telo " & integer'image(i) & " upisano " &
                       integer'image(cnt(i)) & " puta" severity error;
            end if;
        end loop;
        file_close(of_h);

        report "KRAJ: N = " & integer'image(n_int) & ", upisa: " & integer'image(writes) &
               ", gresaka: " & integer'image(errors) &
               ", taktova (registar cycles): " & integer'image(to_integer(unsigned(cycles)))
            severity note;
        sim_done <= true;   -- zaustavlja takt, a time i simulaciju
        wait;
    end process;
end Test;
