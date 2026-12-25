library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Puts 0 to 3 empty bytes in front of a packet, so that it can begin at
-- any byte of the memory. The first word then has a keep like "1100".
entity axis_shift is
  port (clk, rst      : in  std_logic;
        offset        : in  unsigned(1 downto 0);  -- stable in a packet
        s_axis_tdata  : in  std_logic_vector(31 downto 0);
        s_axis_tkeep  : in  std_logic_vector(3 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tdata  : out std_logic_vector(31 downto 0);
        m_axis_tkeep  : out std_logic_vector(3 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic);
end entity;

architecture rtl of axis_shift is
  signal old_d  : std_logic_vector(31 downto 0) := (others => '0');
  signal old_k  : std_logic_vector(3 downto 0) := "0000";
  signal tail   : std_logic := '0';                 -- one more word
  signal wide_d : std_logic_vector(63 downto 0);
  signal wide_k : std_logic_vector(7 downto 0);
  signal more   : std_logic;
begin
  -- [body
  process (all)
    variable n : natural range 0 to 3;
  begin
    n      := to_integer(offset);
    wide_d <= (others => '0');
    wide_k <= (others => '0');
    if tail = '0' then
      wide_d(31 + 8 * n downto 8 * n) <= s_axis_tdata;
      wide_k(3 + n downto n)          <= s_axis_tkeep;
    end if;
  end process;

  more          <= or wide_k(7 downto 4);           -- does not fit
  m_axis_tdata  <= wide_d(31 downto 0) or old_d;
  m_axis_tkeep  <= wide_k(3 downto 0) or old_k;
  m_axis_tlast  <= tail or (s_axis_tlast and not more);
  m_axis_tvalid <= tail or s_axis_tvalid;
  s_axis_tready <= m_axis_tready and not tail;

  process (clk)
  begin
    if rising_edge(clk) then
      if m_axis_tvalid = '1' and m_axis_tready = '1' then
        old_d <= wide_d(63 downto 32);
        old_k <= wide_k(7 downto 4);
        tail  <= s_axis_tlast and more and not tail;
        if m_axis_tlast = '1' then
          old_d <= (others => '0');
          old_k <= "0000";
        end if;
      end if;
      if rst = '1' then
        old_d <= (others => '0');
        old_k <= "0000";
        tail  <= '0';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
