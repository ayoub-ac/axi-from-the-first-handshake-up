library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Holds a read request back until all earlier writes are answered. It
-- stands in the AR channel and watches AW and B. (Exercise 10.6)
entity order_gate is
  port (clk, rst  : in  std_logic;
        awvalid   : in  std_logic;
        awready   : in  std_logic;
        bvalid    : in  std_logic;
        bready    : in  std_logic;
        s_arvalid : in  std_logic;                      -- from the master
        s_arready : out std_logic;
        m_arvalid : out std_logic;                      -- to the bus
        m_arready : in  std_logic);
end entity;

architecture rtl of order_gate is
  signal open_n : unsigned(3 downto 0) := x"0";           -- writes
  signal shown  : std_logic := '0';           -- the bus has seen it
  signal pass   : std_logic;
begin
  -- [body
  pass      <= '1' when shown = '1'
                   or (open_n = 0 and awvalid = '0') else '0';
  m_arvalid <= s_arvalid and pass;
  s_arready <= m_arready and pass;

  process (clk)
    variable n : unsigned(3 downto 0);
  begin
    if rising_edge(clk) then
      n := open_n;
      if awvalid = '1' and awready = '1' then
        n := n + 1;
      end if;
      if bvalid = '1' and bready = '1' then
        n := n - 1;
      end if;
      open_n <= n;
      shown  <= m_arvalid and not m_arready;
      if rst = '1' then
        open_n <= x"0";
        shown  <= '0';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
