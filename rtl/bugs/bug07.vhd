library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- The number of the next descriptor in a ring
entity bug07 is
  port (clk, rst : in  std_logic;
        base     : in  unsigned(15 downto 0);
        count    : in  unsigned(7 downto 0);          -- of descriptors
        step     : in  std_logic;                     -- one is finished
        address  : out unsigned(15 downto 0));        -- of the next one
end entity;

architecture rtl of bug07 is
  signal n : unsigned(7 downto 0) := (others => '0');
begin
  address <= base + shift_left(resize(n, 16), 4);        -- 16 bytes each

  process (clk)
  begin
    if rising_edge(clk) then
      -- [next
      if step = '1' then
        if n = count then                                     --! bad
        if n = count - 1 then                                 --! good
          n <= (others => '0');
        else
          n <= n + 1;
        end if;
      end if;
      -- ]next
      if rst = '1' then
        n <= (others => '0');
      end if;
    end if;
  end process;
end architecture;
