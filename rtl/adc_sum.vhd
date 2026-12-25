library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Adds up 16 values of a converter with 12 bits (Exercise 18.5)
entity adc_sum is
  port (clk, rst : in  std_logic;
        sample   : in  std_logic_vector(15 downto 0);
        valid    : in  std_logic;
        sum      : out unsigned(15 downto 0) := (others => '0');
        sum_ok   : out std_logic := '0');                 -- one clock
end entity;

architecture rtl of adc_sum is
  signal total : unsigned(15 downto 0) := (others => '0');
  signal count : natural range 0 to 15 := 0;
begin
  -- [body
  process (clk)
    variable now : unsigned(15 downto 0);
  begin
    if rising_edge(clk) then
      sum_ok <= '0';
      if valid = '1' then
        now   := total + unsigned(sample);
        total <= now;
        count <= count + 1 when count /= 15 else 0;
        if count = 15 then
          sum    <= now;
          sum_ok <= '1';
          total  <= (others => '0');
        end if;
      end if;
      if rst = '1' then
        total <= (others => '0');
        count <= 0;
      end if;
    end if;
  end process;
  -- ]body
end architecture;
