library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
 
-- ============================================================================
-- tb_updatedsystem.vhd  -  for the Xilinx-IP path (slimmed debug ports)
--
-- Drives clk/rst, waits for bram_done, reads the 10 stored words back through
-- addrb / bram_dout, decodes bin/mag, prints the ranked top-10 and checks the
-- strongest bin. FUNC_TYPE is set on the DUT generic (match it to EXPECT_BIN).
--
-- BRAM word: bram_dout[63:0] = [63:42]=pad [41:32]=bin(10b) [31:0]=magnitude
--   3 cosine -> 64    4 vibration -> 150    5 swell -> 100
-- rst is ACTIVE-LOW.
-- ============================================================================
 
entity tb_updatedsystem is
end entity tb_updatedsystem;
 
architecture sim of tb_updatedsystem is
 
    constant FUNC_TYPE  : integer := 4;
    constant EXPECT_BIN : integer := 150;
 
    component Updatedsystem is
        generic ( FUNC_TYPE : integer := 4 );
        port (
            clk           : in  std_logic;
            rst           : in  std_logic;
            addrb         : in  std_logic_vector(7  downto 0);
            bram_dout     : out std_logic_vector(63 downto 0);
            sort_done_out : out std_logic;
            bram_done_out : out std_logic;
            dbg_fft_re    : out std_logic_vector(15 downto 0);
            dbg_fft_im    : out std_logic_vector(15 downto 0);
            dbg_fft_valid : out std_logic;
            dbg_fft_bin   : out std_logic_vector(9  downto 0);
            dbg_fft_tlast : out std_logic;
            dbg_mag_valid : out std_logic;
            dbg_mag_bin   : out std_logic_vector(9  downto 0);
            dbg_mag_mag   : out std_logic_vector(31 downto 0);
            dbg_sort_done : out std_logic;
            dbg_disp_mags : out std_logic_vector(479 downto 0);
            dbg_disp_bins : out std_logic_vector(319 downto 0);
            dbg_bram_done : out std_logic;
            dbg_bram_bin  : out std_logic_vector(9  downto 0);
            dbg_bram_mag  : out std_logic_vector(31 downto 0)
        );
    end component;
 
    signal clk           : std_logic := '0';
    signal rst           : std_logic := '0';   -- active-low
    signal addrb         : std_logic_vector(7  downto 0) := (others => '0');
    signal bram_dout     : std_logic_vector(63 downto 0);
    signal sort_done_out : std_logic;
    signal bram_done_out : std_logic;
 
    -- debug outs (observed in waveform)
    signal dbg_fft_re, dbg_fft_im : std_logic_vector(15 downto 0);
    signal dbg_fft_valid, dbg_fft_tlast : std_logic;
    signal dbg_fft_bin : std_logic_vector(9 downto 0);
    signal dbg_mag_valid : std_logic;
    signal dbg_mag_bin   : std_logic_vector(9 downto 0);
    signal dbg_mag_mag   : std_logic_vector(31 downto 0);
    signal dbg_sort_done : std_logic;
    signal dbg_disp_mags : std_logic_vector(479 downto 0);
    signal dbg_disp_bins : std_logic_vector(319 downto 0);
    signal dbg_bram_done : std_logic;
    signal dbg_bram_bin  : std_logic_vector(9 downto 0);
    signal dbg_bram_mag  : std_logic_vector(31 downto 0);
 
begin
 
    clk <= not clk after 5 ns;   -- 100 MHz
 
    dut : Updatedsystem
        generic map ( FUNC_TYPE => FUNC_TYPE )
        port map (
            clk => clk, rst => rst,
            addrb => addrb, bram_dout => bram_dout,
            sort_done_out => sort_done_out, bram_done_out => bram_done_out,
            dbg_fft_re => dbg_fft_re, dbg_fft_im => dbg_fft_im,
            dbg_fft_valid => dbg_fft_valid, dbg_fft_bin => dbg_fft_bin,
            dbg_fft_tlast => dbg_fft_tlast,
            dbg_mag_valid => dbg_mag_valid, dbg_mag_bin => dbg_mag_bin,
            dbg_mag_mag => dbg_mag_mag,
            dbg_sort_done => dbg_sort_done,
            dbg_disp_mags => dbg_disp_mags, dbg_disp_bins => dbg_disp_bins,
            dbg_bram_done => dbg_bram_done,
            dbg_bram_bin => dbg_bram_bin, dbg_bram_mag => dbg_bram_mag
        );
 
    stim : process
        variable bin_v         : integer;
        variable mag_v         : unsigned(31 downto 0);
        variable strongest_bin : integer := -1;
        variable strongest_mag : unsigned(31 downto 0) := (others => '0');
    begin
        rst <= '0';
        wait for 200 ns;
        rst <= '1';
 
        wait until bram_done_out = '1';
        wait for 50 ns;
 
        report "============ XILINX-IP PATH: TOP-10 PEAKS ============";
        for i in 0 to 9 loop
            addrb <= std_logic_vector(to_unsigned(i, 8));
            wait until rising_edge(clk);
            wait until rising_edge(clk);   -- Port B read latency
            wait for 1 ns;
 
            mag_v := unsigned(bram_dout(31 downto 0));
            bin_v := to_integer(unsigned(bram_dout(41 downto 32)));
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
            report "RESULT: PASS - IP path matches expected bin." severity note;
        else
            report "RESULT: CHECK - strongest bin differs from expected." severity warning;
        end if;
        report "======================================================";
 
        wait for 200 ns;
        std.env.stop;
    end process;
 
end architecture sim;