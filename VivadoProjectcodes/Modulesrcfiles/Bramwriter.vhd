library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity bram_writer is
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
    end entity bram_writer;
    architecture rtl of bram_writer is

    type state_t     is (IDLE, WRITING, WRITE_LAST, DONE);
    type mag_array_t is array (0 to 9) of std_logic_vector(31 downto 0);
    type bin_array_t is array (0 to 9) of std_logic_vector(9  downto 0);

    signal state           : state_t;
    signal idx             : unsigned(3 downto 0);
    signal base_addr       : unsigned(7 downto 0);
    signal top_mag         : mag_array_t;
    signal top_bin         : bin_array_t;
    signal sort_done_latch : std_logic;

begin

    top_mag(0)<=top_mag_0; top_mag(1)<=top_mag_1;
    top_mag(2)<=top_mag_2; top_mag(3)<=top_mag_3;
    top_mag(4)<=top_mag_4; top_mag(5)<=top_mag_5;
    top_mag(6)<=top_mag_6; top_mag(7)<=top_mag_7;
    top_mag(8)<=top_mag_8; top_mag(9)<=top_mag_9;

    top_bin(0)<=top_bin_0; top_bin(1)<=top_bin_1;
    top_bin(2)<=top_bin_2; top_bin(3)<=top_bin_3;
    top_bin(4)<=top_bin_4; top_bin(5)<=top_bin_5;
    top_bin(6)<=top_bin_6; top_bin(7)<=top_bin_7;
    top_bin(8)<=top_bin_8; top_bin(9)<=top_bin_9;

    fsm_proc : process(clk)
        variable v_idx : integer range 0 to 9;
    begin
        if rising_edge(clk) then
            if rst = '0' then
                state           <= IDLE;
                wea             <= (others => '0');
                bram_done       <= '0';
                base_addr       <= (others => '0');
                idx             <= (others => '0');
                addra           <= (others => '0');
                dina            <= (others => '0');
                sort_done_latch <= '0';
            else
                wea       <= (others => '0');
                bram_done <= '0';

                -- Latch sort_done if it arrives outside IDLE
                if sort_done = '1' and state /= IDLE then
                    sort_done_latch <= '1';
                end if;

                case state is
                    when IDLE =>
                        if sort_done = '1' or sort_done_latch = '1' then
                            sort_done_latch <= '0';
                            idx             <= to_unsigned(0, 4);
                            state           <= WRITING;
                        end if;

                    when WRITING =>
                        v_idx := to_integer(idx);
                        addra <= std_logic_vector(
                                   base_addr + 
                                  to_unsigned(to_integer(idx), 8));
                        dina  <= std_logic_vector(to_unsigned(0, 22))
                                 & top_bin(v_idx) & top_mag(v_idx);
                        wea   <= "11111111";

                        if idx = to_unsigned(9, 4) then
                            state <= WRITE_LAST;
                        else
                            idx <= idx +1;
                        end if;

                    when WRITE_LAST =>
                        wea   <= "00000000";
                        state <= DONE;

                    when DONE =>
                        bram_done <= '1';
                        base_addr <= base_addr + to_unsigned(10, 8);
                        state     <= IDLE;

                    when others =>
                        state <= IDLE;
                end case;
            end if;
        end if;
    end process fsm_proc;
          end architecture rtl;