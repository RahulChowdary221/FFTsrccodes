library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
 
entity systolic_array_top is
    port (
        clk       : in  std_logic;
        rst       : in  std_logic;
        valid_in  : in  std_logic;
        mag_in    : in  std_logic_vector(31 downto 0);
        bin_in    : in  std_logic_vector(15 downto 0);  -- 16-bit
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
        
        -- Each value is followed by a 0xFFFF marker so the numbers read clearly,
        -- e.g. in hex:  <mag9> FFFF <mag8> FFFF ... <mag0> FFFF
        disp_mags : out std_logic_vector(479 downto 0);  -- 10 x (32-bit value + 16-bit sep)
        disp_bins : out std_logic_vector(319 downto 0)   -- 10 x (16-bit value + 16-bit sep)
    );
end entity systolic_array_top;
 
architecture rtl of systolic_array_top is
 
    component PEunit is
        port (
            clk          : in  std_logic;
            rst          : in  std_logic;
            valid_in     : in  std_logic;
            mag_in       : in  std_logic_vector(31 downto 0);
            bin_in       : in  std_logic_vector(9  downto 0);  -- 10-bit
            valid_out    : out std_logic;
            mag_out      : out std_logic_vector(31 downto 0);
            bin_out      : out std_logic_vector(9  downto 0);
            stored_mag_o : out std_logic_vector(31 downto 0);
            stored_bin_o : out std_logic_vector(9  downto 0)
        );
    end component PEunit;
 
    type slv32_array_t is array (0 to 10) of std_logic_vector(31 downto 0);
    type slv10_array_t is array (0 to 10) of std_logic_vector(9  downto 0);
    type sl_array_t    is array (0 to 10) of std_logic;
 
    signal pe_valid : sl_array_t;
    signal pe_mag   : slv32_array_t;
    signal pe_bin   : slv10_array_t;
 
    type top_mag_t is array (0 to 9) of std_logic_vector(31 downto 0);
    type top_bin_t is array (0 to 9) of std_logic_vector(9  downto 0);
    signal s_top_mag : top_mag_t;
    signal s_top_bin : top_bin_t;
 
    type state_t is (SORTING, FLUSH_WAIT, WRITE_WAIT, HOLD, RESETTING);
    signal state       : state_t;
    signal flush_count : unsigned(3 downto 0);
    signal s_sort_done : std_logic;
    signal s_pe_rst    : std_logic;
 
    -- NEW: frozen display registers (with 0xFFFF separators between values)
    constant SEP        : std_logic_vector(15 downto 0) := x"FFFF";  -- the "comma"
    signal s_disp_mags : std_logic_vector(479 downto 0);
    signal s_disp_bins : std_logic_vector(319 downto 0);
 
    -- NEW: bin-range gate (accept only the unique half, exclude DC)
    signal bin_u       : unsigned(15 downto 0);
    signal bin_in_range: std_logic;
 
begin
 
    -- Only bins 1..511 are sorted:
    --   bin 0      -> DC, excluded
    --   bins 1..511-> unique half of a real-input spectrum
    --   bins 512.. -> conjugate mirror, excluded
    bin_u        <= unsigned(bin_in);
    bin_in_range <= '1' when (bin_u >= 1) and (bin_u <= 511) else '0';
 
    -- gate the data entering the sort: a sample is only "valid" if in range
    pe_valid(0) <= valid_in and bin_in_range;
    pe_mag(0)   <= mag_in;
    pe_bin(0)   <= bin_in(9 downto 0);   -- slice lower 10 bits
 
    GEN_PE : for i in 0 to 9 generate
        u_pe : PEunit
            port map (
                clk          => clk,
                rst          => s_pe_rst,
                valid_in     => pe_valid(i),
                mag_in       => pe_mag(i),
                bin_in       => pe_bin(i),
                valid_out    => pe_valid(i+1),
                mag_out      => pe_mag(i+1),
                bin_out      => pe_bin(i+1),
                stored_mag_o => s_top_mag(i),
                stored_bin_o => s_top_bin(i)
            );
    end generate GEN_PE;
 
    top_mag_0 <= s_top_mag(0); top_mag_1 <= s_top_mag(1);
    top_mag_2 <= s_top_mag(2); top_mag_3 <= s_top_mag(3);
    top_mag_4 <= s_top_mag(4); top_mag_5 <= s_top_mag(5);
    top_mag_6 <= s_top_mag(6); top_mag_7 <= s_top_mag(7);
    top_mag_8 <= s_top_mag(8); top_mag_9 <= s_top_mag(9);
 
    top_bin_0 <= s_top_bin(0); top_bin_1 <= s_top_bin(1);
    top_bin_2 <= s_top_bin(2); top_bin_3 <= s_top_bin(3);
    top_bin_4 <= s_top_bin(4); top_bin_5 <= s_top_bin(5);
    top_bin_6 <= s_top_bin(6); top_bin_7 <= s_top_bin(7);
    top_bin_8 <= s_top_bin(8); top_bin_9 <= s_top_bin(9);
 
    sort_done <= s_sort_done;
    pe_rst    <= s_pe_rst;
 
    -- drive the packed outputs
    disp_mags <= s_disp_mags;
    disp_bins <= s_disp_bins;
 
  fsm_proc : process(clk)
    begin
        if rising_edge(clk) then
            if rst = '0' then
                state       <= SORTING;
                s_sort_done <= '0';
                s_pe_rst    <= '0';  -- LOW during system reset
                flush_count <= (others => '0');
            else
                s_sort_done <= '0';
                s_pe_rst    <= '1';  -- HIGH during normal operation
 
                case state is
                    when SORTING =>
                        if tlast_in = '1' then
                            flush_count <= (others => '0');
                            state       <= FLUSH_WAIT;
                        end if;
 
                    when FLUSH_WAIT =>
                        if flush_count = to_unsigned(10, 4) then
                            s_sort_done <= '1';
                            state       <= WRITE_WAIT;
                        else
                            flush_count <= flush_count + 1;
                        end if;
 
                    when WRITE_WAIT =>
                        if bram_done = '1' then
                            state <= HOLD;
                        end if;
 
                    when HOLD =>
                        s_pe_rst <= '0';  -- wipe PE memories for next frame
                        state    <= RESETTING;
 
                    when RESETTING =>
                        state <= SORTING;
 
                    when others =>
                        state <= SORTING;
                end case;
            end if;
        end if;
    end process fsm_proc;
 
    -- =========================================================================
    -- NEW: latch the final top-10 into packed registers when the sort completes,
    -- inserting a 0xFFFF separator ("comma") after each value. Layout reads
    -- LEFT -> RIGHT as rank0 -> rank9 (descending magnitude, strongest first):
    --   disp_bins = bin0 FFFF bin1 FFFF ... bin9 FFFF   (trailing gap at the end)
    --   disp_mags = mag0 FFFF mag1 FFFF ... mag9 FFFF
    -- View in HEX radix: read the values left to right, rank0 (largest) first.
    -- =========================================================================
    disp_proc : process(clk)
    begin
        if rising_edge(clk) then
            if rst = '0' then
                s_disp_mags <= (others => '0');
                s_disp_bins <= (others => '0');
            elsif s_sort_done = '1' then
                -- magnitudes: rank0 (largest) on the LEFT, descending to rank9
                s_disp_mags <= s_top_mag(0) & SEP & s_top_mag(1) & SEP &
                               s_top_mag(2) & SEP & s_top_mag(3) & SEP &
                               s_top_mag(4) & SEP & s_top_mag(5) & SEP &
                               s_top_mag(6) & SEP & s_top_mag(7) & SEP &
                               s_top_mag(8) & SEP & s_top_mag(9) & SEP;
                -- bins: each zero-extended to 16-bit, rank0 on the LEFT, descending
                s_disp_bins <= std_logic_vector(resize(unsigned(s_top_bin(0)),16)) & SEP &
                               std_logic_vector(resize(unsigned(s_top_bin(1)),16)) & SEP &
                               std_logic_vector(resize(unsigned(s_top_bin(2)),16)) & SEP &
                               std_logic_vector(resize(unsigned(s_top_bin(3)),16)) & SEP &
                               std_logic_vector(resize(unsigned(s_top_bin(4)),16)) & SEP &
                               std_logic_vector(resize(unsigned(s_top_bin(5)),16)) & SEP &
                               std_logic_vector(resize(unsigned(s_top_bin(6)),16)) & SEP &
                               std_logic_vector(resize(unsigned(s_top_bin(7)),16)) & SEP &
                               std_logic_vector(resize(unsigned(s_top_bin(8)),16)) & SEP &
                               std_logic_vector(resize(unsigned(s_top_bin(9)),16)) & SEP;
            end if;
        end if;
    end process disp_proc;
 
end architecture rtl;