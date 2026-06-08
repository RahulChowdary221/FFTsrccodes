library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity PEunit is
    port (
        clk          : in  std_logic;
        rst          : in  std_logic;
        valid_in     : in  std_logic;
        mag_in       : in  std_logic_vector(31 downto 0);
        bin_in       : in  std_logic_vector(9  downto 0);
        valid_out    : out std_logic;
        mag_out      : out std_logic_vector(31 downto 0);
        bin_out      : out std_logic_vector(9  downto 0);
        stored_mag_o : out std_logic_vector(31 downto 0);
        stored_bin_o : out std_logic_vector(9  downto 0)
    );
end entity PEunit;

architecture rtl of PEunit is
    signal stored_mag : std_logic_vector(31 downto 0);
    signal stored_bin : std_logic_vector(9  downto 0);
    signal filled     : std_logic;
begin

    stored_mag_o <= stored_mag;
    stored_bin_o <= stored_bin;

    pe_proc : process(clk)
    begin
        if rising_edge(clk) then
            if rst = '0' then              -- active LOW reset
                stored_mag <= (others => '0');
                stored_bin <= (others => '0');
                filled     <= '0';
                valid_out  <= '0';
                mag_out    <= (others => '0');
                bin_out    <= (others => '0');
            else
                valid_out <= '0';          -- ? default on own line

                if valid_in = '1' then     -- ? separate if statement
                    if filled = '0' then
                        stored_mag <= mag_in;
                        stored_bin <= bin_in;
                        filled     <= '1';

                    elsif unsigned(mag_in) > unsigned(stored_mag) then
                        stored_mag <= mag_in;
                        stored_bin <= bin_in;
                        valid_out  <= '1';
                        mag_out    <= stored_mag;
                        bin_out    <= stored_bin;

                    else
                        valid_out <= '1';
                        mag_out   <= mag_in;
                        bin_out   <= bin_in;
                    end if;
                end if;
            end if;
        end if;
    end process pe_proc;

end architecture rtl;
