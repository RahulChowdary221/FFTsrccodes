library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
 
entity top_level is
    port (
        clk       : in  std_logic;
        rst       : in  std_logic;          -- active LOW (sync_rst)
        addrb     : in  std_logic_vector(7  downto 0);
        bram_dout : out std_logic_vector(63 downto 0);
        sort_done_out : out std_logic;
        bram_done_out : out std_logic;
 
        -- ????? DEBUG PORTS (add to waveform viewer) ??????????
        dbg_rank1_bin : out std_logic_vector(9  downto 0);  -- top_bin_0
        dbg_rank1_mag : out std_logic_vector(31 downto 0);  -- top_mag_0
        dbg_rank2_bin : out std_logic_vector(9  downto 0);  -- top_bin_1
        dbg_rank2_mag : out std_logic_vector(31 downto 0);  -- top_mag_1
        dbg_bram_bin  : out std_logic_vector(9  downto 0);  -- bram_dout[41:32]
        dbg_bram_mag  : out std_logic_vector(31 downto 0);  -- bram_dout[31:0]
        dbg_mag_valid : out std_logic;                      -- gated_valid
        dbg_mag_out   : out std_logic_vector(31 downto 0);  -- raw magnitude
        dbg_mag_bin   : out std_logic_vector(9  downto 0);  -- raw bin (10-bit)
        dbg_sort_done : out std_logic;                      -- sort_done pulse
        dbg_bram_done : out std_logic                       -- bram_done pulse
    );
end entity top_level;
 
architecture rtl of top_level is
 
    ---fft ip .vho
    COMPONENT xfft_0
      PORT (
        aclk : IN STD_LOGIC;
        s_axis_config_tdata : IN STD_LOGIC_VECTOR(15 DOWNTO 0);
        s_axis_config_tvalid : IN STD_LOGIC;
        s_axis_config_tready : OUT STD_LOGIC;
        s_axis_data_tdata : IN STD_LOGIC_VECTOR(31 DOWNTO 0);
        s_axis_data_tvalid : IN STD_LOGIC;
        s_axis_data_tready : OUT STD_LOGIC;
        s_axis_data_tlast : IN STD_LOGIC;
        m_axis_data_tdata : OUT STD_LOGIC_VECTOR(31 DOWNTO 0);
        m_axis_data_tuser : OUT STD_LOGIC_VECTOR(15 DOWNTO 0);
        m_axis_data_tvalid : OUT STD_LOGIC;
        m_axis_data_tready : IN STD_LOGIC;
        m_axis_data_tlast : OUT STD_LOGIC;
        event_frame_started : OUT STD_LOGIC;
        event_tlast_unexpected : OUT STD_LOGIC;
        event_tlast_missing : OUT STD_LOGIC;
        event_status_channel_halt : OUT STD_LOGIC;
        event_data_in_channel_halt : OUT STD_LOGIC;
        event_data_out_channel_halt : OUT STD_LOGIC
      );
    END COMPONENT;
 
    ---blck_mem_gen
    COMPONENT blk_mem_gen_0
      PORT (
        clka : IN STD_LOGIC;
        wea : IN STD_LOGIC_VECTOR(7 DOWNTO 0);
        addra : IN STD_LOGIC_VECTOR(7 DOWNTO 0);
        dina : IN STD_LOGIC_VECTOR(63 DOWNTO 0);
        clkb : IN STD_LOGIC;
        addrb : IN STD_LOGIC_VECTOR(7 DOWNTO 0);
        doutb : OUT STD_LOGIC_VECTOR(63 DOWNTO 0)
      );
    END COMPONENT;
 
    -- ?? Signal Generator outputs
    signal fft_din    : std_logic_vector(31 downto 0);
    signal sig_real   : std_logic_vector(15 downto 0);
    signal sig_imag   : std_logic_vector(15 downto 0);
    signal sig_tvalid : std_logic;
    signal sig_tlast  : std_logic;
 
    -- ?? FFT outputs
    signal fft_tdata  : std_logic_vector(31 downto 0);
    signal fft_tuser  : std_logic_vector(15 downto 0);
    signal fft_tvalid : std_logic;
    signal fft_tlast  : std_logic;
 
    -- ?? Magnitude outputs
    signal mag_out    : std_logic_vector(31 downto 0);
    signal mag_bin    : std_logic_vector(15 downto 0);
    signal mag_valid  : std_logic;
    signal mag_tlast  : std_logic;
 
    -- ?? Systolic Array outputs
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
 
    -- ?? BRAM Writer outputs
    signal addra      : std_logic_vector(7  downto 0);
    signal dina       : std_logic_vector(63 downto 0);
    signal wea        : std_logic_vector(7  downto 0);
 
    -- ?? Gated valid (bins 1-511 only)
    signal mag_bin_10  : std_logic_vector(9 downto 0);
    signal gated_valid : std_logic;
 
    -- ?? Internal BRAM dout (needed because 'out' ports cannot be read back)
    signal bram_dout_i : std_logic_vector(63 downto 0);
 
begin
 
    -- =========================================================
    -- Primary outputs
    -- =========================================================
    sort_done_out <= sort_done;
    bram_done_out <= bram_done;
    bram_dout     <= bram_dout_i;        -- drive output port from internal signal
 
    -- FIX: pack real+imag into FFT input  [31:16]=Im  [15:0]=Re
    fft_din <= sig_imag & sig_real;
 
    -- Slice bin to 10-bit for gating
    mag_bin_10 <= mag_bin(9 downto 0);
 
    -- Gate: bins 1-511 only (no DC, no mirror)
    gated_valid <= mag_valid
                   when (unsigned(mag_bin_10) >= 1 and
                         unsigned(mag_bin_10) <= 511)
                   else '0';
 
    -- =========================================================
    -- DEBUG signal assignments  <-- add these to waveform viewer
    -- =========================================================
 
    -- Systolic sorter top-2 results (readable before BRAM write)
    dbg_rank1_bin <= top_bin_0;          -- highest magnitude bin
    dbg_rank1_mag <= top_mag_0;          -- highest magnitude value
    dbg_rank2_bin <= top_bin_1;          -- second highest bin
    dbg_rank2_mag <= top_mag_1;          -- second highest magnitude
 
    -- BRAM readback unpacked (reads from internal signal, not the 'out' port)
    dbg_bram_bin  <= bram_dout_i(41 downto 32);   -- bits [41:32] = bin
    dbg_bram_mag  <= bram_dout_i(31 downto  0);   -- bits [31:0]  = magnitude
 
    -- Mid-pipeline visibility (magnitude calc output)
    dbg_mag_valid <= gated_valid;        -- valid after DC/mirror gate
    dbg_mag_out   <= mag_out;            -- magnitude squared value
    dbg_mag_bin   <= mag_bin_10;         -- which FFT bin (0-511)
 
    -- Handshake pulses
    dbg_sort_done <= sort_done;          -- 1-cycle pulse: sort complete
    dbg_bram_done <= bram_done;          -- 1-cycle pulse: BRAM write done
 
    -- =========================================================
    -- Stage 1: Signal Generator
    -- =========================================================
    u_sig : entity work.complex_signalMachine
        generic map (
            FFT_Size  => 1024,
            FUNC_TYPE => 0
        )
        port map (
            clk         => clk,
            reset       => rst,
            real_out    => sig_real,
            imagery_out => sig_imag,
            tvalid      => sig_tvalid,
            tlast       => sig_tlast
        );
 
    -- =========================================================
    -- Stage 2: FFT IP
    -- =========================================================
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
 
    -- =========================================================
    -- Stage 3: Magnitude Calc
    -- =========================================================
    u_mag : entity work.magnitude_calc
        port map (
            clk       => clk,
            valid_in  => fft_tvalid,
            tlast_in  => fft_tlast,
            tdata_in  => fft_tdata,
            tuser_in  => fft_tuser,
            valid_out => mag_valid,
            tlast_out => mag_tlast,
            bin_out   => mag_bin,
            mag_out   => mag_out
        );
 
    -- =========================================================
    -- Stage 4: Systolic Array
    -- =========================================================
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
            pe_rst    => open
        );
 
    -- =========================================================
    -- Stage 5: BRAM Writer
    -- =========================================================
    u_writer : entity work.bram_writer
        port map (
            clk       => clk,
            rst       => rst,
            sort_done => sort_done,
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
            addra     => addra,
            dina      => dina,
            wea       => wea,
            bram_done => bram_done
        );
 
    -- =========================================================
    -- Stage 6: Block Memory
    -- =========================================================
    u_bram : blk_mem_gen_0
        port map (
            clka  => clk,
            addra => addra,
            dina  => dina,
            wea   => wea,
            clkb  => clk,
            addrb => addrb,
            doutb => bram_dout_i         -- drives internal signal; port gets it via bram_dout <= bram_dout_i
        );
 
end architecture rtl;