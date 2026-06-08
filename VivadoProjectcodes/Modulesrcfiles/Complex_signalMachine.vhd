library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.MATH_REAL.ALL;
 
entity complex_signalMachine is
    generic (
        FFT_Size : integer := 1024;
        -- 0: exp(j*theta)   1: sinc   2: rectangular
        -- 3: pure cosine (real)        4: vibration  (real)
        -- 5: swell+damp sine (real)    6: DC constant (real)
        FUNC_TYPE : integer := 4
    );
    port (
        clk          : in  STD_LOGIC;
        reset        : in  STD_LOGIC;
        real_out     : out STD_LOGIC_VECTOR(15 downto 0);
        imagery_out  : out STD_LOGIC_VECTOR(15 downto 0);
        tvalid       : out STD_LOGIC;
        tlast        : out STD_LOGIC
    );
end entity complex_signalMachine;
 
architecture Behavioral of complex_signalMachine is
    type LUT_TYPE is array (0 to FFT_Size-1) of integer range -32768 to 32767;
    signal cos_LUT, sin_LUT, sinc_LUT, rect_LUT : LUT_TYPE;
    signal pcos_LUT, vib_LUT, swell_LUT         : LUT_TYPE;  -- new real signals
    signal theta_index      : integer range 0 to FFT_Size-1 := 0;
    signal real_temp, imag_temp : integer range -32768 to 32767;
 
    -- new-signal parameters
    constant A      : real := 0.8;                 -- headroom amplitude (avoid overflow)
    constant COSBIN : real := 64.0;                -- pure cosine bin
    constant VBIN1  : real := 150.0;                -- vibration order 1 (fundamental)
    constant VBIN2  : real := 300.0;                -- order 2
    constant VBIN3  : real := 450.0;                -- order 3
    constant SWBIN  : real := 100.0;               -- swell carrier bin
    constant SIGMA  : real := real(FFT_Size)/6.0;  -- Gaussian envelope width
begin
    -- Generate LUT values at elaboration time
    process
        variable angle  : real;
        variable env    : real;
        variable center : real := real(FFT_Size) / 2.0;
    begin
        for i in 0 to FFT_Size-1 loop
            angle := (8*2.0 * MATH_PI * real(i)) / real(FFT_Size);
            cos_LUT(i) <= integer(round(32767.0 * cos(angle)));
            sin_LUT(i) <= integer(round(32767.0 * sin(angle)));
 
            if i = 0 then
                sinc_LUT(i) <= 0;
            else
                sinc_LUT(i) <= integer(round(32767.0 * sin(angle-4.0*2.0*3.14) / (angle-4.0*2.0*3.14)));
            end if;
 
            if i > (FFT_Size / 2)-3 and  i < (FFT_Size / 2)+3 then
                rect_LUT(i) <= 32767;
            else
                rect_LUT(i) <= 0;
            end if;
 
            -- 3) pure cosine, real only -> peaks at bin 64 and 960
            pcos_LUT(i) <= integer(round(
                A * 32767.0 * cos(2.0*MATH_PI*COSBIN*real(i)/real(FFT_Size)) ));
 
            -- 4) vibration telemetry: 3 machine orders, decreasing amplitude, real only
            --    peaks at 32 (0.25), 64 (0.125), 96 (0.075) and their mirrors
            vib_LUT(i) <= integer(round( 32767.0 * (
                  0.50 * cos(2.0*MATH_PI*VBIN1*real(i)/real(FFT_Size))
                + 0.25 * cos(2.0*MATH_PI*VBIN2*real(i)/real(FFT_Size))
                + 0.15 * cos(2.0*MATH_PI*VBIN3*real(i)/real(FFT_Size)) ) ));
 
            -- 5) swell + damp: Gaussian envelope (rises to peak mid-frame, decays) x carrier
            --    real only -> dominant bin 100, energy spread to neighbours (99..101)
            env := exp( -((real(i)-center)*(real(i)-center)) / (2.0*SIGMA*SIGMA) );
            swell_LUT(i) <= integer(round(
                A * 32767.0 * env * cos(2.0*MATH_PI*SWBIN*real(i)/real(FFT_Size)) ));
        end loop;
        wait;
    end process;
 
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '0' then
                theta_index <= 0;
                real_temp <= 0;
                imag_temp <= 0;
                tvalid <= '0';
                tlast <= '0';
            else
                theta_index <= (theta_index + 1) mod FFT_Size;
                tvalid <= '1'; -- Always valid unless reset
 
                if theta_index = FFT_Size - 1 then
                    tlast <= '1';
                else
                    tlast <= '0';
                end if;
 
                case FUNC_TYPE is
                    when 0 =>                       -- complex exponential
                        real_temp <= cos_LUT(theta_index);
                        imag_temp <= sin_LUT(theta_index);
                    when 1 =>                       -- sinc
                        real_temp <= sinc_LUT(theta_index);
                        imag_temp <= sinc_LUT(theta_index);
                    when 2 =>                       -- rectangular
                        real_temp <= rect_LUT(theta_index);
                        imag_temp <= rect_LUT(theta_index);
                    when 3 =>                       -- pure cosine (REAL)
                        real_temp <= pcos_LUT(theta_index);
                        imag_temp <= 0;
                    when 4 =>                       -- vibration telemetry (REAL)
                        real_temp <= vib_LUT(theta_index);
                        imag_temp <= 0;
                    when 5 =>                       -- swell + damp sine (REAL)
                        real_temp <= swell_LUT(theta_index);
                        imag_temp <= 0;
                    when 6 =>                       -- DC constant (REAL)
                        real_temp <= integer(round(A * 32767.0));
                        imag_temp <= 0;
                    when others =>
                        real_temp <= 0;
                        imag_temp <= 0;
                end case;
            end if;
        end if;
    end process;
 
    real_out    <= std_logic_vector(to_signed(real_temp, 16));
    imagery_out <= std_logic_vector(to_signed(imag_temp, 16));
 
end Behavioral;
