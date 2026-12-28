----------------------------------------------------------------------------------
-- nbody_bd_wrapper: omotac koji povezuje akcelerator nbody_accel sa Block
-- Design-om u Vivadu (druga faza projekta). Ovaj fajl je DAT.
--
-- * Pet blok memorija (x, y, m, ax, ay) pravi Block Memory Generator u modu
--   "BRAM Controller"; port A je povezan na AXI BRAM Controller (procesor),
--   a port B na ovaj omotac. U tom modu adresa je bajtovska (adresa reci * 4),
--   sirina podatka je 32 bita, a signal upisa ima 4 bita (po jedan za bajt).
-- * Akcelerator vidi memorije kao HIGH_PERFORMANCE (kasnjenje citanja dva takta,
--   isto kao body_ram u simulaciji): blok memorija ima kasnjenje jedan takt, a
--   izlazni registar je ovde, odmah iza nje. Registar se upisuje samo dok je
--   rd_en = '1', isto kao izlazni registar u body_ram. Ovako sistem radi isto u
--   svim verzijama Vivada, bez obzira na to kako alat podesi memoriju.
-- * Upravljanje ide preko AXI GPIO blokova:
--     gpio_ctrl   (izlaz GPIO, ulaz u omotac): bit 0 = start
--     gpio_n      (izlaz GPIO): broj tela N
--     gpio_eps2   (izlaz GPIO): eps^2 u formatu Q6.24
--     gpio_status (ulaz GPIO, izlaz iz omotaca): bit 0 = done, bit 1 = busy
--     gpio_cycles (ulaz GPIO): broj taktova poslednje obrade
--
-- Atributi X_INTERFACE_INFO omogucavaju Vivadu da portove prepozna kao BRAM
-- interfejse, pa se u Block Design-u povezuju jednom linijom. Ako ih alat ne
-- prepozna, pinovi se mogu povezati i pojedinacno.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;

entity nbody_bd_wrapper is
    generic (
        G_ADDR_BW : natural := 10
    );
    port (
        clk         : in  std_logic;
        resetn      : in  std_logic;   -- aktivan na '0' (peripheral_aresetn)
        gpio_ctrl   : in  std_logic_vector(31 downto 0);
        gpio_n      : in  std_logic_vector(31 downto 0);
        gpio_eps2   : in  std_logic_vector(31 downto 0);
        gpio_status : out std_logic_vector(31 downto 0);
        gpio_cycles : out std_logic_vector(31 downto 0);
        -- BRAM X (citanje)
        bram_x_clk  : out std_logic;
        bram_x_rst  : out std_logic;
        bram_x_en   : out std_logic;
        bram_x_we   : out std_logic_vector(3 downto 0);
        bram_x_addr : out std_logic_vector(31 downto 0);
        bram_x_din  : out std_logic_vector(31 downto 0);
        bram_x_dout : in  std_logic_vector(31 downto 0);
        -- BRAM Y (citanje)
        bram_y_clk  : out std_logic;
        bram_y_rst  : out std_logic;
        bram_y_en   : out std_logic;
        bram_y_we   : out std_logic_vector(3 downto 0);
        bram_y_addr : out std_logic_vector(31 downto 0);
        bram_y_din  : out std_logic_vector(31 downto 0);
        bram_y_dout : in  std_logic_vector(31 downto 0);
        -- BRAM M (citanje)
        bram_m_clk  : out std_logic;
        bram_m_rst  : out std_logic;
        bram_m_en   : out std_logic;
        bram_m_we   : out std_logic_vector(3 downto 0);
        bram_m_addr : out std_logic_vector(31 downto 0);
        bram_m_din  : out std_logic_vector(31 downto 0);
        bram_m_dout : in  std_logic_vector(31 downto 0);
        -- BRAM AX (upis)
        bram_ax_clk  : out std_logic;
        bram_ax_rst  : out std_logic;
        bram_ax_en   : out std_logic;
        bram_ax_we   : out std_logic_vector(3 downto 0);
        bram_ax_addr : out std_logic_vector(31 downto 0);
        bram_ax_din  : out std_logic_vector(31 downto 0);
        bram_ax_dout : in  std_logic_vector(31 downto 0);
        -- BRAM AY (upis)
        bram_ay_clk  : out std_logic;
        bram_ay_rst  : out std_logic;
        bram_ay_en   : out std_logic;
        bram_ay_we   : out std_logic_vector(3 downto 0);
        bram_ay_addr : out std_logic_vector(31 downto 0);
        bram_ay_din  : out std_logic_vector(31 downto 0);
        bram_ay_dout : in  std_logic_vector(31 downto 0)
    );

    attribute X_INTERFACE_INFO : string;
    attribute X_INTERFACE_PARAMETER : string;
    attribute X_INTERFACE_MODE : string;
    attribute X_INTERFACE_INFO of bram_x_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_X CLK";
    attribute X_INTERFACE_INFO of bram_x_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_X RST";
    attribute X_INTERFACE_INFO of bram_x_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_X EN";
    attribute X_INTERFACE_INFO of bram_x_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_X WE";
    attribute X_INTERFACE_INFO of bram_x_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_X ADDR";
    attribute X_INTERFACE_INFO of bram_x_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_X DIN";
    attribute X_INTERFACE_INFO of bram_x_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_X DOUT";
    attribute X_INTERFACE_PARAMETER of bram_x_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_x_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
    attribute X_INTERFACE_INFO of bram_y_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_Y CLK";
    attribute X_INTERFACE_INFO of bram_y_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_Y RST";
    attribute X_INTERFACE_INFO of bram_y_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_Y EN";
    attribute X_INTERFACE_INFO of bram_y_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_Y WE";
    attribute X_INTERFACE_INFO of bram_y_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_Y ADDR";
    attribute X_INTERFACE_INFO of bram_y_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_Y DIN";
    attribute X_INTERFACE_INFO of bram_y_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_Y DOUT";
    attribute X_INTERFACE_PARAMETER of bram_y_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_y_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
    attribute X_INTERFACE_INFO of bram_m_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_M CLK";
    attribute X_INTERFACE_INFO of bram_m_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_M RST";
    attribute X_INTERFACE_INFO of bram_m_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_M EN";
    attribute X_INTERFACE_INFO of bram_m_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_M WE";
    attribute X_INTERFACE_INFO of bram_m_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_M ADDR";
    attribute X_INTERFACE_INFO of bram_m_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_M DIN";
    attribute X_INTERFACE_INFO of bram_m_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_M DOUT";
    attribute X_INTERFACE_PARAMETER of bram_m_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_m_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
    attribute X_INTERFACE_INFO of bram_ax_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_AX CLK";
    attribute X_INTERFACE_INFO of bram_ax_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_AX RST";
    attribute X_INTERFACE_INFO of bram_ax_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_AX EN";
    attribute X_INTERFACE_INFO of bram_ax_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_AX WE";
    attribute X_INTERFACE_INFO of bram_ax_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_AX ADDR";
    attribute X_INTERFACE_INFO of bram_ax_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_AX DIN";
    attribute X_INTERFACE_INFO of bram_ax_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_AX DOUT";
    attribute X_INTERFACE_PARAMETER of bram_ax_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_ax_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
    attribute X_INTERFACE_INFO of bram_ay_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_AY CLK";
    attribute X_INTERFACE_INFO of bram_ay_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_AY RST";
    attribute X_INTERFACE_INFO of bram_ay_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_AY EN";
    attribute X_INTERFACE_INFO of bram_ay_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_AY WE";
    attribute X_INTERFACE_INFO of bram_ay_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_AY ADDR";
    attribute X_INTERFACE_INFO of bram_ay_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_AY DIN";
    attribute X_INTERFACE_INFO of bram_ay_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_AY DOUT";
    attribute X_INTERFACE_PARAMETER of bram_ay_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_ay_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
end nbody_bd_wrapper;

architecture Structural of nbody_bd_wrapper is
    signal reset    : std_logic;
    signal busy     : std_logic;
    signal done     : std_logic;
    signal cycles   : std_logic_vector(31 downto 0);
    signal rd_en    : std_logic;
    signal rd_addr  : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal wr_en    : std_logic;
    signal wr_addr  : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal ax_out   : std_logic_vector(C_A_BW-1 downto 0);
    signal ay_out   : std_logic_vector(C_A_BW-1 downto 0);
    signal rd_baddr : std_logic_vector(31 downto 0);
    signal wr_baddr : std_logic_vector(31 downto 0);
    -- izlazni registri memorija x, y i m (drugi takt kasnjenja citanja)
    signal x_q      : std_logic_vector(C_POS_BW-1 downto 0) := (others => '0');
    signal y_q      : std_logic_vector(C_POS_BW-1 downto 0) := (others => '0');
    signal m_q      : std_logic_vector(C_M_BW-1 downto 0) := (others => '0');
begin
    reset <= not resetn;

    accel : entity work.nbody_accel
        generic map (G_ADDR_BW => G_ADDR_BW)
        port map (
            clk      => clk,
            reset    => reset,
            start    => gpio_ctrl(0),
            n_bodies => gpio_n(G_ADDR_BW downto 0),
            eps2     => gpio_eps2(C_R2_BW-1 downto 0),
            busy     => busy,
            done     => done,
            cycles   => cycles,
            rd_en    => rd_en,
            rd_addr  => rd_addr,
            x_in     => x_q,
            y_in     => y_q,
            m_in     => m_q,
            wr_en    => wr_en,
            wr_addr  => wr_addr,
            ax_out   => ax_out,
            ay_out   => ay_out);

    -- izlazni registri memorija: rade samo dok je rd_en = '1'
    process(clk)
    begin
        if rising_edge(clk) then
            if rd_en = '1' then
                x_q <= bram_x_dout(C_POS_BW-1 downto 0);
                y_q <= bram_y_dout(C_POS_BW-1 downto 0);
                m_q <= bram_m_dout(C_M_BW-1 downto 0);
            end if;
        end if;
    end process;

    gpio_status <= (0 => done, 1 => busy, others => '0');
    gpio_cycles <= cycles;

    -- bajtovske adrese: adresa reci pomerena za dva mesta ulevo
    rd_baddr <= std_logic_vector(shift_left(resize(unsigned(rd_addr), 32), 2));
    wr_baddr <= std_logic_vector(shift_left(resize(unsigned(wr_addr), 32), 2));

    -- ulazne memorije: samo citanje
    bram_x_clk <= clk;  bram_x_rst <= '0';  bram_x_en <= rd_en;  bram_x_we <= "0000";
    bram_x_addr <= rd_baddr;  bram_x_din <= (others => '0');
    bram_y_clk <= clk;  bram_y_rst <= '0';  bram_y_en <= rd_en;  bram_y_we <= "0000";
    bram_y_addr <= rd_baddr;  bram_y_din <= (others => '0');
    bram_m_clk <= clk;  bram_m_rst <= '0';  bram_m_en <= rd_en;  bram_m_we <= "0000";
    bram_m_addr <= rd_baddr;  bram_m_din <= (others => '0');

    -- izlazne memorije: samo upis
    bram_ax_clk <= clk;  bram_ax_rst <= '0';  bram_ax_en <= wr_en;  bram_ax_we <= (others => wr_en);
    bram_ax_addr <= wr_baddr;  bram_ax_din <= std_logic_vector(resize(signed(ax_out), 32));
    bram_ay_clk <= clk;  bram_ay_rst <= '0';  bram_ay_en <= wr_en;  bram_ay_we <= (others => wr_en);
    bram_ay_addr <= wr_baddr;  bram_ay_din <= std_logic_vector(resize(signed(ay_out), 32));
end Structural;
