library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.nbody_pkg.all;

entity nbody_ctl is
    generic(
        G_ADDR_BW : natural := 10
    );

    port(
        clk : in std_logic;
        reset : in std_logic; -- active high

        start : in std_logic;
        busy : out std_logic; -- high while working
        done : out std_logic; -- high when done
        cycles : out std_logic_vector(31 downto 0); -- cycles the last calculation took

        first : out std_logic; 
        last : out std_logic;

        j : out unsigned(G_ADDR_BW - 1 downto 0)
    );
end entity;

architecture behavioral of nbody_ctl is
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
end architecture;
