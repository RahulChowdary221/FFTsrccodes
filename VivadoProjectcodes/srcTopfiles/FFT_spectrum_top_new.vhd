library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
 
-- ============================================================================
-- fft_spectrum_top.vhd  -  COMPLETE SYSTEM
--
--   complex_signalMachine -> fft_axi_wrapper (FRAME_SYNC + NATURAL_ORDER)
--      -> magnitude_calc -> systolic_array_top -> bram_writer
--      -> blk_mem_gen_0 (64-bit x 256 simple dual-port RAM)
--
-- Port A of the RAM is written by bram_writer. Port B is exposed at the top
-- (rd_addr / rd_data) so results can be read back for verification or by the PS.
--
-- RAM word: [63:42]=pad  [41:32]=bin(10b)  [31:0]=magnitude(32b)
--
-- NOTE: blk_mem_gen_0 is a generated Xilinx Block Memory Generator IP. It must
-- exist in the project. If your IP has a different name, change blk_mem_gen_0
-- below. If Port A/B were set "Always Enabled", remove the ena/enb lines.
-- ============================================================================
 
entity fft_spectrum_top is
    generic (
        FUNC_TYPE : integer := 4
    );
    port (
        clk        : in  std_logic;
        rst_n      : in  std_logic;
        -- results read-back port (BRAM Port B)
        rd_addr    : in  std_logic_vector(7  downto 0);
        rd_data    : out std_logic_vector(63 downto 0);
        -- status / visibility
        sort_done  : out std_logic;
        bram_done  : out std_logic;
        disp_mags  : out std_logic_vector(479 downto 0);
        disp_bins  : out std_logic_vector(319 downto 0)
    );
end entity fft_spectrum_top;
 
architecture rtl of fft_spectrum_top is
 
    component complex_signalMachine is
        generic ( FFT_Size : integer := 1024; FUNC_TYPE : integer := 3 );
        port (
            clk         : in  std_logic;
            reset       : in  std_logic;
            real_out    : out std_logic_vector(15 downto 0);
            imagery_out : out std_logic_vector(15 downto 0);
            tvalid      : out std_logic;
            tlast       : out std_logic
        );
    end component;
 
    component fft_axi_wrapper is
        generic (
            N : integer := 1024; INPUT_WIDTH : integer := 16;
            TWIDDLE_WIDTH : integer := 18; OUTPUT_WIDTH : integer := 32;
            NATURAL_ORDER : integer := 1; FRAME_SYNC : integer := 1
        );
        port (
            aclk                : in  std_logic;
            aresetn             : in  std_logic;
            s_axis_data_tdata   : in  std_logic_vector(31 downto 0);
            s_axis_data_tvalid  : in  std_logic;
            s_axis_data_tready  : out std_logic;
            s_axis_data_tlast   : in  std_logic;
            m_axis_data_tdata   : out std_logic_vector(31 downto 0);
            m_axis_data_tuser   : out std_logic_vector(9  downto 0);
            m_axis_data_tvalid  : out std_logic;
            m_axis_data_tlast   : out std_logic
        );
    end component;
 
    component magnitude_calc is
        port (
            clk       : in  std_logic;
            valid_in  : in  std_logic;
            tlast_in  : in  std_logic;
            tdata_in  : in  std_logic_vector(31 downto 0);
            tuser_in  : in  std_logic_vector(15 downto 0);
            valid_out : out std_logic;
            tlast_out : out std_logic;
            bin_out   : out std_logic_vector(15 downto 0);
            mag_out   : out std_logic_vector(31 downto 0)
        );
    end component;
 
    component systolic_array_top is
        port (
            clk       : in  std_logic;
            rst       : in  std_logic;
            valid_in  : in  std_logic;
            mag_in    : in  std_logic_vector(31 downto 0);
            bin_in    : in  std_logic_vector(15 downto 0);
            tlast_in  : in  std_logic;
            bram_done : in  std_logic;
            top_mag_0 : out std_logic_vector(31 downto 0);
            top_mag_1 : out std_logic_vector(31 downto 0);
            top_mag_2 : out std_logic_vector(31 downto 0);
            top_mag_3 : out std_logic_vector(31 downto 0);
            top_mag_4 : out std_logic_vector(31 downto 0);
            top_mag_5 : out std_logic_vector(31 downto 0);
            top_mag_6 : out std_logic_vector(31 downto 0);
            top_mag_7 : out std_logic_vector(31 downto 0);
            top_mag_8 : out std_logic_vector(31 downto 0);
            top_mag_9 : out std_logic_vector(31 downto 0);
            top_bin_0 : out std_logic_vector(9 downto 0);
            top_bin_1 : out std_logic_vector(9 downto 0);
            top_bin_2 : out std_logic_vector(9 downto 0);
            top_bin_3 : out std_logic_vector(9 downto 0);
            top_bin_4 : out std_logic_vector(9 downto 0);
            top_bin_5 : out std_logic_vector(9 downto 0);
            top_bin_6 : out std_logic_vector(9 downto 0);
            top_bin_7 : out std_logic_vector(9 downto 0);
            top_bin_8 : out std_logic_vector(9 downto 0);
            top_bin_9 : out std_logic_vector(9 downto 0);
            sort_done : out std_logic;
            pe_rst    : out std_logic;
            disp_mags : out std_logic_vector(479 downto 0);
            disp_bins : out std_logic_vector(319 downto 0)
        );
    end component;
 
    component bram_writer is
        port (
            clk        : in  std_logic;
            rst        : in  std_logic;
            sort_done  : in  std_logic;
            top_mag_0  : in  std_logic_vector(31 downto 0);
            top_mag_1  : in  std_logic_vector(31 downto 0);
            top_mag_2  : in  std_logic_vector(31 downto 0);
            top_mag_3  : in  std_logic_vector(31 downto 0);
            top_mag_4  : in  std_logic_vector(31 downto 0);
            top_mag_5  : in  std_logic_vector(31 downto 0);
            top_mag_6  : in  std_logic_vector(31 downto 0);
            top_mag_7  : in  std_logic_vector(31 downto 0);
            top_mag_8  : in  std_logic_vector(31 downto 0);
            top_mag_9  : in  std_logic_vector(31 downto 0);
            top_bin_0  : in  std_logic_vector(9 downto 0);
            top_bin_1  : in  std_logic_vector(9 downto 0);
            top_bin_2  : in  std_logic_vector(9 downto 0);
            top_bin_3  : in  std_logic_vector(9 downto 0);
            top_bin_4  : in  std_logic_vector(9 downto 0);
            top_bin_5  : in  std_logic_vector(9 downto 0);
            top_bin_6  : in  std_logic_vector(9 downto 0);
            top_bin_7  : in  std_logic_vector(9 downto 0);
            top_bin_8  : in  std_logic_vector(9 downto 0);
            top_bin_9  : in  std_logic_vector(9 downto 0);
            addra      : out std_logic_vector(7 downto 0);
            dina       : out std_logic_vector(63 downto 0);
            wea        : out std_logic_vector(7 downto 0);
            bram_done  : out std_logic
        );
    end component;
 
    -- Block Memory Generator: simple dual-port, 64b x 256, byte-write (8 bits).
    -- Remove ena/enb if your IP ports were set "Always Enabled".
    component blk_mem_gen_0 is
        port (
            clka  : in  std_logic;
            --ena   : in  std_logic;
            wea   : in  std_logic_vector(7  downto 0);
            addra : in  std_logic_vector(7  downto 0);
            dina  : in  std_logic_vector(63 downto 0);
            clkb  : in  std_logic;
            --enb   : in  std_logic;
            addrb : in  std_logic_vector(7  downto 0);
            doutb : out std_logic_vector(63 downto 0)
        );
    end component;
 
    -- generator outputs
    signal gen_re, gen_im      : std_logic_vector(15 downto 0);
    signal gen_tvalid, gen_tlast : std_logic;
    signal fft_tdata_in        : std_logic_vector(31 downto 0);
 
    -- FFT -> magnitude
    signal s_tready    : std_logic;
    signal fft_tdata   : std_logic_vector(31 downto 0);
    signal fft_tuser   : std_logic_vector(9  downto 0);
    signal fft_tvalid  : std_logic;
    signal fft_tlast   : std_logic;
    signal fft_tuser16 : std_logic_vector(15 downto 0);
 
    -- magnitude -> sorter
    signal mag_valid  : std_logic;
    signal mag_tlast  : std_logic;
    signal mag_bin    : std_logic_vector(15 downto 0);
    signal mag_val    : std_logic_vector(31 downto 0);
 
    type mag_arr is array(0 to 9) of std_logic_vector(31 downto 0);
    type bin_arr is array(0 to 9) of std_logic_vector(9  downto 0);
    signal tm          : mag_arr;
    signal tb          : bin_arr;
    signal s_sort_done : std_logic;
    signal s_bram_done : std_logic;
 
    -- bram_writer -> BRAM Port A
    signal w_addra : std_logic_vector(7  downto 0);
    signal w_dina  : std_logic_vector(63 downto 0);
    signal w_wea   : std_logic_vector(7  downto 0);
 
begin
 
    fft_tdata_in <= gen_im & gen_re;
    fft_tuser16  <= (15 downto 10 => '0') & fft_tuser;
 
    u_gen : complex_signalMachine
        generic map ( FFT_Size => 1024, FUNC_TYPE => FUNC_TYPE )
        port map (
            clk => clk, reset => rst_n,
            real_out => gen_re, imagery_out => gen_im,
            tvalid => gen_tvalid, tlast => gen_tlast
        );
 
    u_fft : fft_axi_wrapper
        generic map (
            N => 1024, INPUT_WIDTH => 16, TWIDDLE_WIDTH => 18,
            OUTPUT_WIDTH => 32, NATURAL_ORDER => 1, FRAME_SYNC => 1
        )
        port map (
            aclk => clk, aresetn => rst_n,
            s_axis_data_tdata  => fft_tdata_in,
            s_axis_data_tvalid => gen_tvalid,
            s_axis_data_tready => s_tready,
            s_axis_data_tlast  => gen_tlast,
            m_axis_data_tdata  => fft_tdata,
            m_axis_data_tuser  => fft_tuser,
            m_axis_data_tvalid => fft_tvalid,
            m_axis_data_tlast  => fft_tlast
        );
 
    u_mag : magnitude_calc
        port map (
            clk => clk,
            valid_in => fft_tvalid, tlast_in => fft_tlast,
            tdata_in => fft_tdata,  tuser_in => fft_tuser16,
            valid_out => mag_valid, tlast_out => mag_tlast,
            bin_out => mag_bin, mag_out => mag_val
        );
 
    u_sort : systolic_array_top
        port map (
            clk => clk, rst => rst_n,
            valid_in => mag_valid, mag_in => mag_val, bin_in => mag_bin,
            tlast_in => mag_tlast, bram_done => s_bram_done,
            top_mag_0 => tm(0), top_mag_1 => tm(1), top_mag_2 => tm(2),
            top_mag_3 => tm(3), top_mag_4 => tm(4), top_mag_5 => tm(5),
            top_mag_6 => tm(6), top_mag_7 => tm(7), top_mag_8 => tm(8),
            top_mag_9 => tm(9),
            top_bin_0 => tb(0), top_bin_1 => tb(1), top_bin_2 => tb(2),
            top_bin_3 => tb(3), top_bin_4 => tb(4), top_bin_5 => tb(5),
            top_bin_6 => tb(6), top_bin_7 => tb(7), top_bin_8 => tb(8),
            top_bin_9 => tb(9),
            sort_done => s_sort_done, pe_rst => open,
            disp_mags => disp_mags, disp_bins => disp_bins
        );
 
    u_bram_wr : bram_writer
        port map (
            clk => clk, rst => rst_n, sort_done => s_sort_done,
            top_mag_0 => tm(0), top_mag_1 => tm(1), top_mag_2 => tm(2),
            top_mag_3 => tm(3), top_mag_4 => tm(4), top_mag_5 => tm(5),
            top_mag_6 => tm(6), top_mag_7 => tm(7), top_mag_8 => tm(8),
            top_mag_9 => tm(9),
            top_bin_0 => tb(0), top_bin_1 => tb(1), top_bin_2 => tb(2),
            top_bin_3 => tb(3), top_bin_4 => tb(4), top_bin_5 => tb(5),
            top_bin_6 => tb(6), top_bin_7 => tb(7), top_bin_8 => tb(8),
            top_bin_9 => tb(9),
            addra => w_addra, dina => w_dina, wea => w_wea,
            bram_done => s_bram_done
        );
 
    -- BRAM: Port A written by bram_writer, Port B read-back at top level
    u_bram : blk_mem_gen_0
        port map (
            clka  => clk,
            --ena   => '1',          -- remove if Port A "Always Enabled"
            wea   => w_wea,
            addra => w_addra,
            dina  => w_dina,
            clkb  => clk,
            --enb   => '1',          -- remove if Port B "Always Enabled"
            addrb => rd_addr,
            doutb => rd_data
        );
 
    sort_done <= s_sort_done;
    bram_done <= s_bram_done;
 
end architecture rtl;