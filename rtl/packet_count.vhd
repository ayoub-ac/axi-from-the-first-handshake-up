library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- How many complete packets wait in a FIFO (Exercise 3.5)
entity packet_count is
  generic (MAX : positive := 255);
  port (clk, rst : in  std_logic;
        came     : in  std_logic;       -- a good packet is complete
        left_out : in  std_logic;       -- a word with tlast has left
        packets  : out natural range 0 to MAX := 0);
end entity;

architecture rtl of packet_count is
begin
  process (clk)
  begin
    if rising_edge(clk) then
      -- [body
      if came = '1' and left_out = '0' then
        packets <= packets + 1;
      elsif came = '0' and left_out = '1' then
        packets <= packets - 1;
      end if;
      -- ]body
      if rst = '1' then
        packets <= 0;
      end if;
    end if;
  end process;
end architecture;
