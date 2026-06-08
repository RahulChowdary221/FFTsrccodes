library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_top_level is
end entity tb_top_level;

architecture sim of tb_top_level is

    -- Only ports of top_level
    signal clk           : std_logic := '0';
    signal rst           : std_logic := '0';
    signal addrb         : std_logic_vector(7  downto 0) := (others=>'0');
    signal bram_dout     : std_logic_vector(63 downto 0);
    signal sort_done     : std_logic;
    signal bram_done_out : std_logic;

    component top_level is
        port (
            clk           : in  std_logic;
            rst           : in  std_logic;
            addrb         : in  std_logic_vector(7  downto 0);
            bram_dout     : out std_logic_vector(63 downto 0);
            sort_done_out : out std_logic;
            bram_done_out : out std_logic
        );
    end component;

begin

    clk <= not clk after 5 ns;

    u_dut : top_level
        port map (
            clk           => clk,
            rst           => rst,
            addrb         => addrb,
            bram_dout     => bram_dout,
            sort_done_out => sort_done,
            bram_done_out => bram_done_out
        );

    stim : process
        variable t_reset_release : time;
        variable t_first_sort    : time;
        variable t_first_bram    : time;
        variable t_second_sort   : time;
        variable got_bin         : integer;
        variable got_mag         : integer;
        variable pass_count      : integer := 0;
        variable fail_count      : integer := 0;
    begin
        -- Reset
        rst <= '0';
        wait for 200 ns;
        rst <= '1';
        t_reset_release := now;
        report "=== RESET RELEASED at " &
               time'image(t_reset_release) severity note;

        -- Wait for FFT block to complete
        -- 1024 samples × 10ns + FFT latency + sort + BRAM
        wait until sort_done = '1';
        t_first_sort := now;
        report "=== FIRST SORT DONE at " &
               time'image(t_first_sort) severity note;
        report "Sort latency from reset = " &
               time'image(t_first_sort - t_reset_release) severity note;

        wait until bram_done_out = '1';
        t_first_bram := now;
        report "=== BRAM DONE at " &
               time'image(t_first_bram) severity note;
        report "Total pipeline latency = " &
               time'image(t_first_bram - t_reset_release) severity note;

        wait for 100 ns;

        -- Read block 1 (addr 0-9)
        report "=== READING BRAM BLOCK 1 ===" severity note;
        for i in 0 to 9 loop
            addrb <= std_logic_vector(to_unsigned(i, 8));
            wait until rising_edge(clk);
            wait until rising_edge(clk);
            wait until rising_edge(clk);
            got_bin := to_integer(unsigned(bram_dout(41 downto 32)));
            got_mag := to_integer(unsigned(bram_dout(31 downto  0)));
            report "BRAM[" & integer'image(i) &
                   "] Rank=" & integer'image(i+1) &
                   " bin="   & integer'image(got_bin) &
                   " mag="   & integer'image(got_mag)
                   severity note;
        end loop;

        -- Verify rank 1 = bin 8
        addrb <= (others => '0');
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        got_bin := to_integer(unsigned(bram_dout(41 downto 32)));
        if got_bin = 8 then
            report "PASS: Rank1 bin=8 ?" severity note;
            pass_count := pass_count + 1;
        else
            report "FAIL: Rank1 expected bin=8 got=" &
                   integer'image(got_bin) severity error;
            fail_count := fail_count + 1;
        end if;

        -- Wait for second block
        wait until sort_done = '1';
        t_second_sort := now;
        report "=== SECOND SORT DONE at " &
               time'image(t_second_sort) severity note;
        report "Block period = " &
               time'image(t_second_sort - t_first_sort) severity note;

        wait until bram_done_out = '1';
        wait for 100 ns;

        -- Read block 2 (addr 10-19)
        report "=== READING BRAM BLOCK 2 ===" severity note;
        for i in 10 to 19 loop
            addrb <= std_logic_vector(to_unsigned(i, 8));
            wait until rising_edge(clk);
            wait until rising_edge(clk);
            wait until rising_edge(clk);
            got_bin := to_integer(unsigned(bram_dout(41 downto 32)));
            got_mag := to_integer(unsigned(bram_dout(31 downto  0)));
            report "BRAM[" & integer'image(i) &
                   "] Rank=" & integer'image(i-9) &
                   " bin="   & integer'image(got_bin) &
                   " mag="   & integer'image(got_mag)
                   severity note;
        end loop;

        -- Verify block 1 not overwritten
        report "=== CHECKING BLOCK 1 INTEGRITY ===" severity note;
        addrb <= (others => '0');
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        got_bin := to_integer(unsigned(bram_dout(41 downto 32)));
        if got_bin = 8 then
            report "PASS: Block1 addr0 intact bin=8 ?" severity note;
            pass_count := pass_count + 1;
        else
            report "FAIL: Block1 overwritten ?" severity error;
            fail_count := fail_count + 1;
        end if;

        -- Final
        report "=== FINAL RESULT ===" severity note;
        report "PASS=" & integer'image(pass_count) &
               " FAIL=" & integer'image(fail_count) severity note;
        if fail_count = 0 then
            report "ALL TESTS PASSED ?" severity note;
        else
            report "SOME TESTS FAILED ?" severity error;
        end if;

        wait;
    end process stim;

end architecture sim;