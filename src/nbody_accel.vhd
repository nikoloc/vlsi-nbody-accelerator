----------------------------------------------------------------------------------
-- nbody_accel: akcelerator za racunanje ubrzanja u sistemu N tela.
--
-- INTERFEJS JE ZADAT I NE SME SE MENJATI (koriste ga testbench nbody_tb.vhd i
-- omotac nbody_bd_wrapper.vhd za drugu fazu). Arhitekturu pisu studenti.
--
-- Formati su zadati konstantama u paketu nbody_pkg (tekst zadatka, odeljak 4.3):
--   x_in, y_in     : Q2.16 sa znakom  (C_POS_BW = 18 bita)
--   m_in           : Q0.24 bez znaka  (C_M_BW = 24 bita), G je vec uracunato u masu
--   eps2           : Q6.24 bez znaka  (C_R2_BW = 30 bita)
--   ax_out, ay_out : Q12.20 sa znakom (C_A_BW = 32 bita)
-- U arhitekturi ne sme biti brojeva koji zavise od formata, vec samo konstante iz paketa.
--
-- Memorije x, y i m citaju se istom adresom rd_addr; podatak je dostupan na
-- x_in, y_in i m_in dva takta posle postavljanja adrese (memorije imaju izlazni
-- registar, HIGH_PERFORMANCE), a rd_en mora biti '1' u oba takta.
-- Rezultat za telo i upisuje se postavljanjem wr_en = '1' u trajanju jednog
-- takta, uz wr_addr = i i vrednosti na ax_out i ay_out.
----------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.nbody_pkg.all;

entity nbody_accel is
    generic(
        G_ADDR_BW : natural := 10
    );
    port(
        clk : in std_logic;
        reset : in std_logic; -- active high

        start : in std_logic;
        n_bodies : in std_logic_vector(G_ADDR_BW downto 0);
        eps2 : in std_logic_vector(C_R2_BW - 1 downto 0);
        busy : out std_logic; -- high while working
        done : out std_logic; -- high when done
        cycles : out std_logic_vector(31 downto 0); -- cycles the last calculation took

        -- input memories, two cycles of delay
        rd_en : out std_logic;
        rd_addr : out std_logic_vector(G_ADDR_BW - 1 downto 0);
        x_in : in std_logic_vector(C_POS_BW - 1 downto 0);
        y_in : in std_logic_vector(C_POS_BW - 1 downto 0);
        m_in : in std_logic_vector(C_M_BW - 1 downto 0);

        -- output memories
        wr_en : out std_logic;
        wr_addr : out std_logic_vector(G_ADDR_BW - 1 downto 0);
        ax_out : out std_logic_vector(C_A_BW - 1 downto 0);
        ay_out : out std_logic_vector(C_A_BW - 1 downto 0)
    );
end entity;

architecture behavioral of nbody_accel is
    type state_t is (state_idle, state_busy);

    signal current_state, next_state : state_t;
begin
    seq_update_state: process(clk) is
    begin
        if rising_edge(clk) then
            if reset = '1' then
                current_state <= state_idle;
            else
                current_state <= next_state;
            end if;
        end if;
    end process;

    comb_next_state: process(start, current_state) is
    begin
        case(current_state) is
            when state_idle =>
                if start = '1' then
                    next_state <= state_busy;
                else
                    next_state <= state_idle;
                end if;
            when state_busy =>
                -- TODO: when should we return to the idle state? how to know when we are done?
                next_state <= state_busy;
        end case;
    end process;

    busy <= '1' when current_state = state_busy else '0';
    -- TODO: see with professor if this is good enough
    done <= '1' when current_state = state_idle else '0';

    sqrt: entity work.sqrt(behavioral_sqrt_pipelined)
        generic map(
            G_IN_BW => 30,
            G_OUT_BW => 23,
            G_OUT_FRAC => 8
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
            G_DIVIDEND_BW => 41,
            G_DIVISOR_BW => 32,
            G_QUOT_BW => 32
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
