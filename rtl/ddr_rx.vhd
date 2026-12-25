library ieee;
use ieee.std_logic_1164.all;
library unisim;
use unisim.vcomponents.all;

-- The other end of ddr_tx: takes the bits with the clock that came with
-- them and hands the bytes over to our own clock
entity ddr_rx is
  port (pclk          : in  std_logic;
        frame         : in  std_logic;
        d             : in  std_logic_vector(3 downto 0);
        clk, rst      : in  std_logic;
        m_axis_tdata  : out std_logic_vector(7 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic);
end entity;

architecture rtl of ddr_rx is
  signal io_clk, p_rst  : std_logic;
  signal pins, up, down : std_logic_vector(4 downto 0);
  signal hold     : std_logic_vector(7 downto 0) := (others => '0');
  signal inside   : std_logic := '0';
  signal word     : std_logic_vector(8 downto 0);
begin
  buf    : BUFG port map (I => pclk, O => io_clk);
  sync_p : entity work.reset_sync port map (io_clk, rst, p_rst);

  -- [pins
  -- Q1: the bit at the rising edge, Q2: the one at the falling edge
  -- after it; both come out together at the next rising edge
  pins <= frame & d;
  wires : for k in pins'range generate
    ff : IDDR
      generic map (DDR_CLK_EDGE => "SAME_EDGE_PIPELINED")
      port map (C => io_clk, CE => '1', D => pins(k), R => '0', S => '0',
                Q1 => up(k), Q2 => down(k));
  end generate;
  -- ]pins

  -- [bytes
  -- a byte waits until we know whether it was the last one
  process (io_clk)
  begin
    if rising_edge(io_clk) then
      hold   <= down(3 downto 0) & up(3 downto 0);
      inside <= up(4) and not p_rst;
    end if;
  end process;
  word <= not up(4) & hold;

  cross : entity work.fifo_async
    generic map (AW => 5, DW => 9)
    port map (wr_clk => io_clk, wr_rst => p_rst, wr_valid => inside,
              wr_data => word, wr_ready => open,
              rd_clk => clk, rd_rst => rst, rd_valid => m_axis_tvalid,
              rd_data(8) => m_axis_tlast,
              rd_data(7 downto 0) => m_axis_tdata,
              rd_ready => m_axis_tready);
  -- ]bytes
end architecture;
