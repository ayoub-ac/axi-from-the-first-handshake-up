library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- A packet goes in, its sum and then the packet come out (Chapter 4).
-- The stream is copied: one branch adds, the other one waits in a FIFO.
entity sum_first is
  generic (AW : positive := 4);                   -- 2**AW words wait
  port (clk, rst      : in  std_logic;
        s_axis_tdata  : in  std_logic_vector(31 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tdata  : out std_logic_vector(31 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic;
        waiting       : out unsigned(AW downto 0));
end entity;

architecture rtl of sum_first is
  signal two_valid, two_ready : std_logic_vector(1 downto 0);
  signal d_data  : std_logic_vector(31 downto 0);
  signal d_keep  : std_logic_vector(3 downto 0);
  signal d_last, d_valid, d_ready : std_logic;
  signal sum     : unsigned(31 downto 0) := (others => '0');
  signal sum_ok  : std_logic := '0';                -- it is complete
  signal sent    : std_logic := '0';                -- it has left
begin
  both : entity work.axis_copy
    port map (clk, rst, s_axis_tvalid, s_axis_tready, two_valid,
              two_ready);
  room : entity work.axis_fifo generic map (AW => AW)
    port map (clk, rst, s_axis_tdata, "1111", s_axis_tlast, '0',
              two_valid(0), two_ready(0), d_data, d_keep, d_last,
              d_valid, d_ready, waiting, open);

  -- [join
  two_ready(1)  <= not sum_ok;                      -- the adder
  m_axis_tdata  <= d_data when sent = '1' else std_logic_vector(sum);
  m_axis_tlast  <= d_last and sent;
  m_axis_tvalid <= d_valid when sent = '1' else sum_ok;
  d_ready       <= m_axis_tready and sent;

  process (clk)
  begin
    if rising_edge(clk) then
      if two_valid(1) = '1' and two_ready(1) = '1' then
        sum    <= sum + unsigned(s_axis_tdata);
        sum_ok <= s_axis_tlast;
      end if;
      if m_axis_tvalid = '1' and m_axis_tready = '1' then
        sent <= not m_axis_tlast;
        if m_axis_tlast = '1' then
          sum    <= (others => '0');
          sum_ok <= '0';
        end if;
      end if;
      if rst = '1' then
        sum    <= (others => '0');
        sum_ok <= '0';
        sent   <= '0';
      end if;
    end if;
  end process;
  -- ]join
end architecture;
