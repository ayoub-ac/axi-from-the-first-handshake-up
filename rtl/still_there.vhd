library ieee;
use ieee.std_logic_1164.all;

-- Samples go out only as long as somebody asks for them again and again
entity still_there is
  generic (LIMIT : positive := 300_000_000);             -- 3 s
  port (clk, rst : in  std_logic;
        ask      : in  std_logic;                -- a packet with a 1
        stop     : in  std_logic;                -- a packet with a 0
        run      : out std_logic := '0');
end entity;

architecture rtl of still_there is
  signal left : natural range 0 to LIMIT := 0;
begin
  -- [body
  run <= '1' when left /= 0 else '0';

  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or stop = '1' then
        left <= 0;
      elsif ask = '1' then
        left <= LIMIT;
      elsif left /= 0 then
        left <= left - 1;
      end if;
    end if;
  end process;
  -- ]body
end architecture;
