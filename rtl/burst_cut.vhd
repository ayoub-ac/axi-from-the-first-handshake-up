library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- The longest burst of AXI4 that may begin at this address: up to 256
-- beats, not over a border of 4 KB, not more than is left. (Exercise 8.6)
entity burst_cut is
  generic (LOW : natural := 2);                 -- 2**LOW bytes in a beat
  port (address : in  unsigned(31 downto 0);
        left    : in  unsigned(23 downto 0);                  -- in beats
        beats   : out unsigned(8 downto 0);
        len     : out unsigned(7 downto 0));
end entity;

architecture rtl of burst_cut is
begin
  -- [body
  process (all)
    constant PAGE   : natural := 2 ** (12 - LOW);      -- beats in 4 KB
    variable border : natural range 1 to PAGE;
    variable n      : natural range 0 to 256;
  begin
    border := PAGE - to_integer(address(11 downto LOW));
    n      := minimum(border, 256);
    if left < n then
      n := to_integer(left(8 downto 0));
    end if;
    beats <= to_unsigned(n, 9);
    len   <= resize(to_unsigned(n, 9) - 1, 8);
  end process;
  -- ]body
end architecture;
