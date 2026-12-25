library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- One million samples per second from converters like the ADCS7476.
-- The falling edge of cs_n is the moment of the sample: it comes from a
-- counter alone, so the distance is always exactly PERIOD clocks.
entity spi_adc is
  generic (N      : positive := 2;                        -- converters
           PERIOD : positive := 100;                      -- 1 us
           LATE   : natural  := 1);        -- clocks until a bit is read
  port (clk, rst : in  std_logic;
        on_i     : in  std_logic;
        cs_n     : out std_logic := '1';
        sclk     : out std_logic := '1';
        sdata    : in  std_logic_vector(N - 1 downto 0);
        sample   : out std_logic_vector(16 * N - 1 downto 0)
                     := (others => '0');
        valid    : out std_logic := '0');                 -- one clock
end entity;

architecture rtl of spi_adc is
  constant FIRST : natural := 4;            -- cs_n to the first edge
  constant BIT_T : natural := 5;            -- clocks for one bit: 20 MHz
  signal clocks  : natural range 0 to PERIOD - 1 := PERIOD - 1;
  signal pin     : std_logic_vector(N - 1 downto 0) := (others => '0');
begin
  -- [body
  process (clk)
    variable k : integer range -16 to PERIOD;
  begin
    if rising_edge(clk) then
      pin   <= sdata;                             -- flip-flop at the pin
      valid <= '0';
      -- [count
      if clocks = PERIOD - 1 then
        clocks <= 0 when on_i = '1' else PERIOD - 1;
      else
        clocks <= clocks + 1;
      end if;

      cs_n <= '0' when clocks < FIRST + 16 * BIT_T else '1';
      k    := clocks - FIRST;
      sclk <= '1';
      if k >= 0 and k < 16 * BIT_T and k mod BIT_T < 2 then
        sclk <= '0';                              -- 20 ns low, 30 ns high
      end if;
      -- ]count

      -- [look
      -- the bit that belongs to this falling edge
      k := clocks - FIRST - LATE - 1;
      if k >= 0 and k < 16 * BIT_T and k mod BIT_T = 0 then
        for i in 0 to N - 1 loop
          sample(16 * i + 15 downto 16 * i)
            <= sample(16 * i + 14 downto 16 * i) & pin(i);
        end loop;
        if k = 15 * BIT_T then
          valid <= '1';
        end if;
      end if;
      -- ]look
      if rst = '1' then
        clocks <= PERIOD - 1;
        cs_n   <= '1';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
