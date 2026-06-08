library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
 
-- ============================================================================
-- tb_fft_spectrum.vhd  -  for the COMPLETE system (BRAM inside the top)
--
-- Drives clk/rst_n, waits for bram_done, then reads the 10 stored words back
-- through the top's rd_addr / rd_data port (BRAM Port B), decodes bin/mag,
-- prints the ranked top-10 and checks the strongest bin.
--
-- BRAM word: rd_data[63:0] = [63:42]=pad [41:32]=bin(10b) [31:0]=magnitude(32b)
--
-- Set FUNC_TYPE + EXPECT_BIN together:
--   3 cosine -> 64    4 vibration -> 150    5 swell -> 100
--
-- Note: blk_mem_gen_0 must be available for simulation (generate the IP, or
-- let Vivado compile its sim model). Port B read latency is 1 cycle (no output
-- register) or 2 (with output register) - this TB waits 2 cycles to be safe.
-- ============================================================================
 
entity tb_fft_spectrum is
end entity tb_fft_spectrum;
 
architecture sim of tb_fft_spectrum is
 
    constant FUNC_TYPE  : integer := 4;
    constant EXPECT_BIN : integer := 150;
 
    component fft_spectrum_top is
        generic ( FUNC_TYPE : integer := 4 );
        port (
            clk       : in  std_logic;
            rst_n     : in  std_logic;
            rd_addr   : in  std_logic_vector(7  downto 0);
            rd_data   : out std_logic_vector(63 downto 0);
            sort_done : out std_logic;
            bram_done : out std_logic;
            disp_mags : out std_logic_vector(479 downto 0);
            disp_bins : out std_logic_vector(319 downto 0)
        );
    end component;
 
    signal clk       : std_logic := '0';
    signal rst_n     : std_logic := '0';
    signal rd_addr   : std_logic_vector(7  downto 0) := (others => '0');
    signal rd_data   : std_logic_vector(63 downto 0);
    signal sort_done : std_logic;
    signal bram_done : std_logic;
    signal disp_mags : std_logic_vector(479 downto 0);
    signal disp_bins : std_logic_vector(319 downto 0);
 
begin
 
    clk <= not clk after 5 ns;   -- 100 MHz
 
    dut : fft_spectrum_top
        generic map ( FUNC_TYPE => FUNC_TYPE )
        port map (
            clk => clk, rst_n => rst_n,
            rd_addr => rd_addr, rd_data => rd_data,
            sort_done => sort_done, bram_done => bram_done,
            disp_mags => disp_mags, disp_bins => disp_bins
        );
 
    stim : process
        variable bin_v         : integer;
        variable mag_v         : unsigned(31 downto 0);
        variable strongest_bin : integer := -1;
        variable strongest_mag : unsigned(31 downto 0) := (others => '0');
    begin
        rst_n <= '0';
        wait for 200 ns;
        rst_n <= '1';
 
        -- wait until the first BRAM write burst completes
        wait until bram_done = '1';
        wait for 50 ns;
 
        report "================ TOP-10 SPECTRAL PEAKS ================";
        for i in 0 to 9 loop
            rd_addr <= std_logic_vector(to_unsigned(i, 8));
            wait until rising_edge(clk);
            wait until rising_edge(clk);   -- Port B read latency (1-2 cyc)
            wait for 1 ns;
 
            mag_v := unsigned(rd_data(31 downto 0));
            bin_v := to_integer(unsigned(rd_data(41 downto 32)));
            report "rank " & integer'image(i) &
                   " : bin " & integer'image(bin_v) &
                   "  mag " & integer'image(to_integer(mag_v));
            if mag_v > strongest_mag then
                strongest_mag := mag_v;
                strongest_bin := bin_v;
            end if;
        end loop;
 
        report "------------------------------------------------------";
        report "Strongest bin = " & integer'image(strongest_bin) &
               "   (expected " & integer'image(EXPECT_BIN) & ")";
        if strongest_bin = EXPECT_BIN then
            report "RESULT: PASS - full system works on your FFT." severity note;
        else
            report "RESULT: CHECK - strongest bin differs from expected." severity warning;
        end if;
        report "======================================================";
 
        wait for 200 ns;
        std.env.stop;
    end process;
 
end architecture sim;