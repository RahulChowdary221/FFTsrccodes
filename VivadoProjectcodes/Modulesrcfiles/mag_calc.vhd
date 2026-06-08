library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity magnitude_calc is
    port (
        clk       : in  std_logic;
        -- From FFT
        valid_in  : in  std_logic;
        tlast_in  : in  std_logic;
        tdata_in  : in  std_logic_vector(31 downto 0); -- {Im,Re}
        tuser_in  : in  std_logic_vector(15 downto 0); -- bin number
        -- To Systolic Array (all aligned)
        valid_out : out std_logic;
        tlast_out : out std_logic;
        bin_out   : out std_logic_vector(15 downto 0);
        mag_out   : out std_logic_vector(31 downto 0)
    );
end entity magnitude_calc;

architecture rtl of magnitude_calc is

    signal re_in  : signed(15 downto 0);
    signal im_in  : signed(15 downto 0);
    signal re_sq  : unsigned(31 downto 0);
    signal im_sq  : unsigned(31 downto 0);

    -- Pipeline stage 1
    signal re_sq_p1  : unsigned(31 downto 0);
    signal im_sq_p1  : unsigned(31 downto 0);
    signal valid_p1  : std_logic;
    signal tlast_p1  : std_logic;
    signal bin_p1    : std_logic_vector(15 downto 0);

begin

    re_in <= signed(tdata_in(15 downto 0));
    im_in <= signed(tdata_in(31 downto 16));

    process(clk)
    begin
        if rising_edge(clk) then
            -- Stage 1: square both
            re_sq_p1 <= unsigned(re_in * re_in);
            im_sq_p1 <= unsigned(im_in * im_in);
            valid_p1 <= valid_in;
            tlast_p1 <= tlast_in;
            bin_p1   <= tuser_in;

            -- Stage 2: add ? all outputs aligned ?
            mag_out   <= std_logic_vector(re_sq_p1 + im_sq_p1);
            valid_out <= valid_p1;
            tlast_out <= tlast_p1;
            bin_out   <= bin_p1;
        end if;
    end process;

end architecture rtl;
