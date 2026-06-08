library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity subsystem_top is
    port (
        clk          : in  std_logic;
        rst          : in  std_logic;
        
        -- Inputs from FFT (or Testbench)
        valid_in     : in  std_logic;
        mag_in       : in  std_logic_vector(31 downto 0);
        bin_in       : in  std_logic_vector(15 downto 0);
        
        -- External BRAM Read Ports
        ext_addrb    : in  std_logic_vector(7 downto 0);
        ext_doutb    : out std_logic_vector(63 downto 0);
        
        -- DEBUG PINS (To watch the pipeline live)
        debug_addra  : out std_logic_vector(7 downto 0);
        debug_dina   : out std_logic_vector(63 downto 0);
        debug_wea    : out std_logic_vector(7 downto 0);
        debug_sort_d : out std_logic;
        debug_bram_d : out std_logic;
        
        -- Exposing the Top 10 Array for Waveform Viewing
        out_mag_0 : out std_logic_vector(31 downto 0); out_bin_0 : out std_logic_vector(9 downto 0);
        out_mag_1 : out std_logic_vector(31 downto 0); out_bin_1 : out std_logic_vector(9 downto 0);
        out_mag_2 : out std_logic_vector(31 downto 0); out_bin_2 : out std_logic_vector(9 downto 0);
        out_mag_9 : out std_logic_vector(31 downto 0); out_bin_9 : out std_logic_vector(9 downto 0)
    );
end entity subsystem_top;

architecture rtl of subsystem_top is

    -- Component Declarations
    component systolic_array_top is
        port (
            clk, rst, valid_in, tlast_in, bram_done : in std_logic;
            mag_in : in std_logic_vector(31 downto 0);
            bin_in : in std_logic_vector(15 downto 0);
            sort_done, pe_rst : out std_logic;
            top_mag_0, top_mag_1, top_mag_2, top_mag_3, top_mag_4, 
            top_mag_5, top_mag_6, top_mag_7, top_mag_8, top_mag_9 : out std_logic_vector(31 downto 0);
            top_bin_0, top_bin_1, top_bin_2, top_bin_3, top_bin_4, 
            top_bin_5, top_bin_6, top_bin_7, top_bin_8, top_bin_9 : out std_logic_vector(9 downto 0)
        );
    end component;

    component bram_writer is
        port (
            clk, rst, sort_done : in std_logic;
            top_mag_0, top_mag_1, top_mag_2, top_mag_3, top_mag_4, 
            top_mag_5, top_mag_6, top_mag_7, top_mag_8, top_mag_9 : in std_logic_vector(31 downto 0);
            top_bin_0, top_bin_1, top_bin_2, top_bin_3, top_bin_4, 
            top_bin_5, top_bin_6, top_bin_7, top_bin_8, top_bin_9 : in std_logic_vector(9 downto 0);
            addra : out std_logic_vector(7 downto 0);
            dina  : out std_logic_vector(63 downto 0);
            wea   : out std_logic_vector(7 downto 0);
            bram_done : out std_logic
        );
    end component;

    component blk_mem_gen_0 is
        port (
            clka, clkb : in std_logic;
            wea   : in std_logic_vector(7 downto 0);
            addra, addrb : in std_logic_vector(7 downto 0);
            dina  : in std_logic_vector(63 downto 0);
            doutb : out std_logic_vector(63 downto 0)
        );
    end component;

    -- Internal Signals
    signal gated_valid, gated_tlast : std_logic;
    signal s_sort_done, s_bram_done : std_logic;
    signal s_addra, s_wea : std_logic_vector(7 downto 0);
    signal s_dina : std_logic_vector(63 downto 0);
    
    -- Array routing signals
    signal t_mag_0, t_mag_1, t_mag_2, t_mag_3, t_mag_4, t_mag_5, t_mag_6, t_mag_7, t_mag_8, t_mag_9 : std_logic_vector(31 downto 0);
    signal t_bin_0, t_bin_1, t_bin_2, t_bin_3, t_bin_4, t_bin_5, t_bin_6, t_bin_7, t_bin_8, t_bin_9 : std_logic_vector(9 downto 0);

begin

    -- =========================================================
    -- THE 50% THROUGHPUT FILTER (Combinational Logic)
    -- =========================================================
    -- Only allow data to enter the array if it is between Bin 1 and 511
    gated_valid <= valid_in when (unsigned(bin_in) >= 1 and unsigned(bin_in) <= 511) else '0';
    
    -- Force an early flush the exact moment Bin 511 arrives
    gated_tlast <= '1' when (unsigned(bin_in) = 511 and valid_in = '1') else '0';

    -- =========================================================
    -- INSTANTIATIONS
    -- =========================================================
    u_sort : systolic_array_top
        port map (
            clk => clk, rst => rst, valid_in => gated_valid, 
            mag_in => mag_in, bin_in => bin_in, tlast_in => gated_tlast, 
            bram_done => s_bram_done, sort_done => s_sort_done, pe_rst => open,
            top_mag_0 => t_mag_0, top_bin_0 => t_bin_0, top_mag_1 => t_mag_1, top_bin_1 => t_bin_1,
            top_mag_2 => t_mag_2, top_bin_2 => t_bin_2, top_mag_3 => t_mag_3, top_bin_3 => t_bin_3,
            top_mag_4 => t_mag_4, top_bin_4 => t_bin_4, top_mag_5 => t_mag_5, top_bin_5 => t_bin_5,
            top_mag_6 => t_mag_6, top_bin_6 => t_bin_6, top_mag_7 => t_mag_7, top_bin_7 => t_bin_7,
            top_mag_8 => t_mag_8, top_bin_8 => t_bin_8, top_mag_9 => t_mag_9, top_bin_9 => t_bin_9
        );

    u_writer : bram_writer
        port map (
            clk => clk, rst => rst, sort_done => s_sort_done,
            top_mag_0 => t_mag_0, top_bin_0 => t_bin_0, top_mag_1 => t_mag_1, top_bin_1 => t_bin_1,
            top_mag_2 => t_mag_2, top_bin_2 => t_bin_2, top_mag_3 => t_mag_3, top_bin_3 => t_bin_3,
            top_mag_4 => t_mag_4, top_bin_4 => t_bin_4, top_mag_5 => t_mag_5, top_bin_5 => t_bin_5,
            top_mag_6 => t_mag_6, top_bin_6 => t_bin_6, top_mag_7 => t_mag_7, top_bin_7 => t_bin_7,
            top_mag_8 => t_mag_8, top_bin_8 => t_bin_8, top_mag_9 => t_mag_9, top_bin_9 => t_bin_9,
            addra => s_addra, dina => s_dina, wea => s_wea, bram_done => s_bram_done
        );

    u_bram : blk_mem_gen_0
        port map (
            clka => clk, wea => s_wea, addra => s_addra, dina => s_dina,
            clkb => clk, addrb => ext_addrb, doutb => ext_doutb
        );

    -- Drive Debug Pins
    debug_addra <= s_addra; debug_dina <= s_dina; debug_wea <= s_wea;
    debug_sort_d <= s_sort_done; debug_bram_d <= s_bram_done;
    
    out_mag_0 <= t_mag_0; out_bin_0 <= t_bin_0;
    out_mag_1 <= t_mag_1; out_bin_1 <= t_bin_1;
    out_mag_2 <= t_mag_2; out_bin_2 <= t_bin_2;
    out_mag_9 <= t_mag_9; out_bin_9 <= t_bin_9;

end architecture rtl;