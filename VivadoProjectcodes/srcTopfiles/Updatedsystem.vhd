library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
 
-- =============================================================================
--  Updatedsystem.vhd  (Xilinx FFT IP path)  -  with FIRST-FRAME-SKIP gate
--
--  Pipeline: SignalGen -> xfft_0 IP -> MagCalc -> SystolicSort -> BRAMWriter -> BRAM
--
--  FIX vs previous: the sorter was ranking the IP's UNSETTLED first frame
--  (pipeline-fill transients with near-full-scale values), giving scattered
--  bins. This version skips frames until the IP has produced its first clean
--  output frame boundary (m_axis_data_tlast), then enables the sorter. Set
--  SKIP_FRAMES = 2 if one frame is not enough (IP reorder adds startup latency).
--
--  SCALING: use the IP in SCALED mode (tuser = 16 bits: bin in low 10 bits).
--  Do NOT use Block-Floating-Point here - BFP widens tuser to 24 bits and the
--  config channel to 16 bits, which would require further width edits. Scaled
--  keeps a stable 16-bit tuser. If Scaled overflows on the full-amplitude
--  signal, drive the proper scaling-schedule on s_axis_config_tdata (from the
--  IP example design) instead of all-zeros.
-- =============================================================================
 
entity Updatedsystem is
    generic (
        FUNC_TYPE   : integer := 4;
        SKIP_FRAMES : integer := 1     -- number of IP output frames to discard first
    );
    port (
        clk           : in  std_logic;
        rst           : in  std_logic;
        addrb         : in  std_logic_vector(7  downto 0);
        bram_dout     : out std_logic_vector(63 downto 0);
        sort_done_out : out std_logic;
        bram_done_out : out std_logic;
 
        -- GROUP B: FFT OUTPUT
        dbg_fft_re    : out std_logic_vector(15 downto 0);
        dbg_fft_im    : out std_logic_vector(15 downto 0);
        dbg_fft_valid : out std_logic;
        dbg_fft_bin   : out std_logic_vector(9  downto 0);
        dbg_fft_tlast : out std_logic;
 
        -- GROUP C: MAGNITUDE CALC OUTPUT
        dbg_mag_valid : out std_logic;
        dbg_mag_bin   : out std_logic_vector(9  downto 0);
        dbg_mag_mag   : out std_logic_vector(31 downto 0);
 
        -- GROUP E: SORTED TOP-10  (combined packed registers)
        dbg_sort_done : out std_logic;
        dbg_disp_mags : out std_logic_vector(479 downto 0);
        dbg_disp_bins : out std_logic_vector(319 downto 0);
 
        -- GROUP F: BRAM READBACK
        dbg_bram_done : out std_logic;
        dbg_bram_bin  : out std_logic_vector(9  downto 0);
        dbg_bram_mag  : out std_logic_vector(31 downto 0)
    );
end entity Updatedsystem;
 
architecture rtl of Updatedsystem is
 
    COMPONENT xfft_0
      PORT (
        aclk                    : IN  STD_LOGIC;
        s_axis_config_tdata     : IN  STD_LOGIC_VECTOR(15 DOWNTO 0);   -- 16b in Scaled mode
        s_axis_config_tvalid    : IN  STD_LOGIC;
        s_axis_config_tready    : OUT STD_LOGIC;
        s_axis_data_tdata       : IN  STD_LOGIC_VECTOR(31 DOWNTO 0);
        s_axis_data_tvalid      : IN  STD_LOGIC;
        s_axis_data_tready      : OUT STD_LOGIC;
        s_axis_data_tlast       : IN  STD_LOGIC;
        m_axis_data_tdata       : OUT STD_LOGIC_VECTOR(31 DOWNTO 0);
        m_axis_data_tuser       : OUT STD_LOGIC_VECTOR(15 DOWNTO 0);   -- 16b: bin in low 10
        m_axis_data_tvalid      : OUT STD_LOGIC;
        m_axis_data_tready      : IN  STD_LOGIC;
        m_axis_data_tlast       : OUT STD_LOGIC;
        event_frame_started     : OUT STD_LOGIC;
        event_tlast_unexpected  : OUT STD_LOGIC;
        event_tlast_missing     : OUT STD_LOGIC;
        event_status_channel_halt   : OUT STD_LOGIC;
        event_data_in_channel_halt  : OUT STD_LOGIC;
        event_data_out_channel_halt : OUT STD_LOGIC
      );
    END COMPONENT;
 
    COMPONENT blk_mem_gen_0
      PORT (
        clka  : IN  STD_LOGIC;
        wea   : IN  STD_LOGIC_VECTOR(7  DOWNTO 0);
        addra : IN  STD_LOGIC_VECTOR(7  DOWNTO 0);
        dina  : IN  STD_LOGIC_VECTOR(63 DOWNTO 0);
        clkb  : IN  STD_LOGIC;
        addrb : IN  STD_LOGIC_VECTOR(7  DOWNTO 0);
        doutb : OUT STD_LOGIC_VECTOR(63 DOWNTO 0)
      );
    END COMPONENT;
 
    -- Stage 1: Signal Generator
    signal fft_din    : std_logic_vector(31 downto 0);
    signal sig_real   : std_logic_vector(15 downto 0);
    signal sig_imag   : std_logic_vector(15 downto 0);
    signal sig_tvalid : std_logic;
    signal sig_tlast  : std_logic;
 
    -- Stage 2: FFT outputs
    signal fft_tdata  : std_logic_vector(31 downto 0);
    signal fft_tuser  : std_logic_vector(15 downto 0);
    signal fft_tvalid : std_logic;
    signal fft_tlast  : std_logic;
 
    -- Stage 3: Magnitude calc outputs
    signal mag_out    : std_logic_vector(31 downto 0);
    signal mag_bin    : std_logic_vector(15 downto 0);
    signal mag_valid  : std_logic;
    signal mag_tlast  : std_logic;
 
    -- Gating
    signal mag_bin_10  : std_logic_vector(9 downto 0);
    signal gated_valid : std_logic;
 
    -- FIRST-FRAME-SKIP: count IP output frames, enable sorter after SKIP_FRAMES
    signal frame_cnt   : integer range 0 to 15 := 0;
    signal frames_done : std_logic;
 
    -- Stage 4: Systolic Array outputs
    signal top_mag_0, top_mag_1, top_mag_2,
           top_mag_3, top_mag_4, top_mag_5,
           top_mag_6, top_mag_7, top_mag_8,
           top_mag_9 : std_logic_vector(31 downto 0);
    signal top_bin_0, top_bin_1, top_bin_2,
           top_bin_3, top_bin_4, top_bin_5,
           top_bin_6, top_bin_7, top_bin_8,
           top_bin_9 : std_logic_vector(9 downto 0);
    signal sort_done  : std_logic;
    signal bram_done  : std_logic;
 
    -- packed display registers from newer systolic_array_top
    signal disp_mags  : std_logic_vector(479 downto 0);
    signal disp_bins  : std_logic_vector(319 downto 0);
 
    -- Stage 5: BRAM Writer outputs
    signal addra      : std_logic_vector(7  downto 0);
    signal dina       : std_logic_vector(63 downto 0);
    signal wea        : std_logic_vector(7  downto 0);
 
    -- Stage 6: Internal BRAM dout
    signal bram_dout_i : std_logic_vector(63 downto 0);
 
begin
 
    sort_done_out <= sort_done;
    bram_done_out <= bram_done;
    bram_dout     <= bram_dout_i;
 
    fft_din    <= sig_imag & sig_real;
    mag_bin_10 <= mag_bin(9 downto 0);
 
    -- ---- first-frame-skip: discard SKIP_FRAMES IP output frames, then enable ----
    process(clk)
    begin
        if rising_edge(clk) then
            if rst = '0' then
                frame_cnt <= 0;
            elsif fft_tvalid = '1' and fft_tlast = '1' then
                if frame_cnt < SKIP_FRAMES then
                    frame_cnt <= frame_cnt + 1;
                end if;
            end if;
        end if;
    end process;
 
    frames_done <= '1' when frame_cnt >= SKIP_FRAMES else '0';
 
    -- sorter sees data only after startup frames settled, bins 1..511 only
    gated_valid <= mag_valid
                   when (frames_done = '1' and
                         unsigned(mag_bin_10) >= 1 and
                         unsigned(mag_bin_10) <= 511)
                   else '0';
 
    -- GROUP B
    dbg_fft_re    <= fft_tdata(15 downto  0);
    dbg_fft_im    <= fft_tdata(31 downto 16);
    dbg_fft_valid <= fft_tvalid;
    dbg_fft_bin   <= fft_tuser(9 downto 0);
    dbg_fft_tlast <= fft_tlast;
 
    -- GROUP C
    dbg_mag_valid <= mag_valid;
    dbg_mag_bin   <= mag_bin_10;
    dbg_mag_mag   <= mag_out;
 
    -- GROUP E
    dbg_sort_done <= sort_done;
    dbg_disp_mags <= disp_mags;
    dbg_disp_bins <= disp_bins;
 
    -- GROUP F
    dbg_bram_done <= bram_done;
    dbg_bram_bin  <= bram_dout_i(41 downto 32);
    dbg_bram_mag  <= bram_dout_i(31 downto  0);
 
    -- Stage 1
    u_sig : entity work.complex_signalMachine
        generic map ( FFT_Size => 1024, FUNC_TYPE => FUNC_TYPE )
        port map (
            clk => clk, reset => rst,
            real_out => sig_real, imagery_out => sig_imag,
            tvalid => sig_tvalid, tlast => sig_tlast
        );
 
    -- Stage 2: Xilinx FFT IP (SCALED mode; config word all-zeros = no override)
    u_fft : xfft_0
        port map (
            aclk                 => clk,
            s_axis_data_tdata    => fft_din,
            s_axis_data_tvalid   => sig_tvalid,
            s_axis_data_tlast    => sig_tlast,
            s_axis_data_tready   => open,
            s_axis_config_tdata  => (others => '0'),
            s_axis_config_tvalid => '1',
            m_axis_data_tdata    => fft_tdata,
            m_axis_data_tuser    => fft_tuser,
            m_axis_data_tvalid   => fft_tvalid,
            m_axis_data_tlast    => fft_tlast,
            m_axis_data_tready   => '1'
        );
 
    -- Stage 3: Magnitude Calc
    u_mag : entity work.magnitude_calc
        port map (
            clk => clk,
            valid_in => fft_tvalid, tlast_in => fft_tlast,
            tdata_in => fft_tdata,  tuser_in => fft_tuser,
            valid_out => mag_valid, tlast_out => mag_tlast,
            bin_out => mag_bin, mag_out => mag_out
        );
 
    -- Stage 4: Systolic Array (NEWER - with disp_mags/disp_bins)
    u_sort : entity work.systolic_array_top
        port map (
            clk       => clk,
            rst       => rst,
            valid_in  => gated_valid,
            mag_in    => mag_out,
            bin_in    => mag_bin,
            tlast_in  => mag_tlast,
            bram_done => bram_done,
            top_mag_0 => top_mag_0, top_bin_0 => top_bin_0,
            top_mag_1 => top_mag_1, top_bin_1 => top_bin_1,
            top_mag_2 => top_mag_2, top_bin_2 => top_bin_2,
            top_mag_3 => top_mag_3, top_bin_3 => top_bin_3,
            top_mag_4 => top_mag_4, top_bin_4 => top_bin_4,
            top_mag_5 => top_mag_5, top_bin_5 => top_bin_5,
            top_mag_6 => top_mag_6, top_bin_6 => top_bin_6,
            top_mag_7 => top_mag_7, top_bin_7 => top_bin_7,
            top_mag_8 => top_mag_8, top_bin_8 => top_bin_8,
            top_mag_9 => top_mag_9, top_bin_9 => top_bin_9,
            sort_done => sort_done,
            pe_rst    => open,
            disp_mags => disp_mags,
            disp_bins => disp_bins
        );
 
    -- Stage 5: BRAM Writer
    u_writer : entity work.bram_writer
        port map (
            clk => clk, rst => rst, sort_done => sort_done,
            top_mag_0 => top_mag_0, top_bin_0 => top_bin_0,
            top_mag_1 => top_mag_1, top_bin_1 => top_bin_1,
            top_mag_2 => top_mag_2, top_bin_2 => top_bin_2,
            top_mag_3 => top_mag_3, top_bin_3 => top_bin_3,
            top_mag_4 => top_mag_4, top_bin_4 => top_bin_4,
            top_mag_5 => top_mag_5, top_bin_5 => top_bin_5,
            top_mag_6 => top_mag_6, top_bin_6 => top_bin_6,
            top_mag_7 => top_mag_7, top_bin_7 => top_bin_7,
            top_mag_8 => top_mag_8, top_bin_8 => top_bin_8,
            top_mag_9 => top_mag_9, top_bin_9 => top_bin_9,
            addra => addra, dina => dina, wea => wea,
            bram_done => bram_done
        );
 
    -- Stage 6: Block Memory
    u_bram : blk_mem_gen_0
        port map (
            clka  => clk, addra => addra, dina => dina, wea => wea,
            clkb  => clk, addrb => addrb, doutb => bram_dout_i
        );
 
end architecture rtl;