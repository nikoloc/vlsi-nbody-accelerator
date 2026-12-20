library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sqrt_stage is
    generic(
        G_IN_BW : natural;
        G_ROOT_BW : natural;
        G_REM_BW : natural
    );
    port(
        clk : in std_logic;
        reset : in std_logic;
        valid_in : in std_logic;
        shift_in : in unsigned(G_IN_BW - 1 downto 0);
        root_in : in unsigned(G_ROOT_BW - 1 downto 0);
        rem_in : in unsigned(G_REM_BW - 1 downto 0);

        valid_out : out std_logic;
        shift_out : out unsigned(G_IN_BW - 1 downto 0);
        root_out : out unsigned(G_ROOT_BW - 1 downto 0);
        rem_out : out unsigned(G_REM_BW - 1 downto 0)
    );
end entity;

architecture behavioral of sqrt_stage is
begin
    process(clk)
        variable rem_new : unsigned(G_REM_BW - 1 downto 0);
        variable compare : unsigned(G_REM_BW - 1 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                valid_out <= '0';
            else
                valid_out <= valid_in;
            end if;

            rem_new := resize(rem_in & shift_in(G_IN_BW - 1 downto G_IN_BW - 2), rem_out'length);
            compare := resize(root_in & "01", G_REM_BW);

            if rem_new >= compare then
                rem_out <= rem_new - compare;
                root_out <= resize(root_in & '1', root_out'length);
            else
                rem_out <= rem_new;
                root_out <= resize(root_in & '0', root_out'length);
            end if;

            shift_out <= resize(shift_in & "00", shift_out'length);
        end if;
    end process;
end architecture;
