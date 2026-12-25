library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Exercise 13.6: up to 2**AW jobs wait here for an engine. A job that is
-- written while the queue is full is refused, and lost says so.
entity job_queue is
  generic (AW : positive := 3);
  port (clk, rst : in  std_logic;
        put      : in  std_logic;                         -- one clock
        address  : in  unsigned(31 downto 0);
        size     : in  unsigned(23 downto 0);
        full     : out std_logic;
        lost     : out std_logic := '0';                  -- until rst
        busy     : in  std_logic;                         -- the engine
        start    : out std_logic := '0';                  -- one clock
        at       : out unsigned(31 downto 0) := (others => '0');
        bytes    : out unsigned(23 downto 0) := (others => '0'));
end entity;

architecture rtl of job_queue is
  type ram_t is array (0 to 2 ** AW - 1) of unsigned(55 downto 0);
  signal ram        : ram_t := (others => (others => '0'));
  signal wptr, rptr : unsigned(AW downto 0) := (others => '0');
begin
  -- [body
  full <= '1' when wptr - rptr = 2 ** AW else '0';

  process (clk)
  begin
    if rising_edge(clk) then
      start <= '0';
      if put = '1' and full = '0' then
        ram(to_integer(wptr(AW - 1 downto 0))) <= address & size;
        wptr <= wptr + 1;
      elsif put = '1' then
        lost <= '1';
      end if;
      if wptr /= rptr and busy = '0' and start = '0' then
        (at, bytes) <= ram(to_integer(rptr(AW - 1 downto 0)));
        start       <= '1';
        rptr        <= rptr + 1;
      end if;
      if rst = '1' then
        wptr  <= (others => '0');
        rptr  <= (others => '0');
        start <= '0';
        lost  <= '0';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
