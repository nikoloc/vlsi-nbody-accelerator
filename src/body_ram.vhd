----------------------------------------------------------------------------------
-- body_ram: Simple Dual Port blok memorija sa inicijalizacijom iz fajla.
-- Port A sluzi za upis, port B za citanje.
-- G_RAM_PERFORMANCE = "HIGH_PERFORMANCE" (podrazumevano): memorija ima izlazni
--   registar, kao blok memorija u Block Design-u. Kasnjenje citanja je dva takta:
--   podatak sa adrese postavljene u taktu t dostupan je na doutb u taktu t+2.
--   I citanje i izlazni registar rade samo kada je enb = '1' (isto kao Block
--   Memory Generator bez REGCE pina), pa enb mora biti aktivan u taktovima t i t+1.
-- G_RAM_PERFORMANCE = "LOW_LATENCY": bez izlaznog registra, kasnjenje jedan takt.
-- Koristi se u simulaciji za memorije polozaja (x, y) i masa (m). Fajl za
-- inicijalizaciju sadrzi po jedan binarni broj sirine G_RAM_WIDTH po liniji i
-- tacno G_RAM_DEPTH linija (generise ga Pajton skripta).
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use std.textio.all;
library work;
use work.RAM_definitions_PK.all;

entity body_ram is
    generic (
        G_RAM_WIDTH : integer := 32;          -- sirina podatka
        G_RAM_DEPTH : integer := 1024;        -- broj lokacija
        G_INIT_FILE : string  := "";          -- fajl za inicijalizaciju ("" = nule)
        G_RAM_PERFORMANCE : string := "HIGH_PERFORMANCE"  -- ili "LOW_LATENCY"
    );
    port (
        clka  : in  std_logic;
        wea   : in  std_logic;
        addra : in  std_logic_vector(clogb2(G_RAM_DEPTH)-1 downto 0);
        dina  : in  std_logic_vector(G_RAM_WIDTH-1 downto 0);
        enb   : in  std_logic;
        addrb : in  std_logic_vector(clogb2(G_RAM_DEPTH)-1 downto 0);
        doutb : out std_logic_vector(G_RAM_WIDTH-1 downto 0)
    );
end body_ram;

architecture Behavioral of body_ram is
    type ram_type is array (0 to G_RAM_DEPTH-1) of std_logic_vector(G_RAM_WIDTH-1 downto 0);

    impure function init_ram(ramfilename : string) return ram_type is
        file ramfile         : text;
        variable ramfileline : line;
        variable ram_v       : ram_type := (others => (others => '0'));
        variable bitvec      : bit_vector(G_RAM_WIDTH-1 downto 0);
    begin
        if ramfilename /= "" then
            file_open(ramfile, ramfilename, read_mode);
            for i in ram_type'range loop
                exit when endfile(ramfile);
                readline(ramfile, ramfileline);
                read(ramfileline, bitvec);
                ram_v(i) := to_stdlogicvector(bitvec);
            end loop;
            file_close(ramfile);
        end if;
        return ram_v;
    end function;

    signal ram_v : ram_type := init_ram(G_INIT_FILE);
    signal dout  : std_logic_vector(G_RAM_WIDTH-1 downto 0) := (others => '0');
    signal dout_reg : std_logic_vector(G_RAM_WIDTH-1 downto 0) := (others => '0');
begin
    process(clka)
    begin
        if rising_edge(clka) then
            if wea = '1' then
                ram_v(to_integer(unsigned(addra))) <= dina;
            end if;
            if enb = '1' then
                dout <= ram_v(to_integer(unsigned(addrb)));
            end if;
        end if;
    end process;

    no_out_reg : if G_RAM_PERFORMANCE = "LOW_LATENCY" generate
        doutb <= dout;
    end generate;

    with_out_reg : if G_RAM_PERFORMANCE /= "LOW_LATENCY" generate
        process(clka)
        begin
            if rising_edge(clka) then
                if enb = '1' then
                    dout_reg <= dout;
                end if;
            end if;
        end process;
        doutb <= dout_reg;
    end generate;
end Behavioral;
