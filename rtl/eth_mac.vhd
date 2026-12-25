library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- A MAC for 100 Mbit/s, full duplex, with three clocks: clk for the
-- user, tx_clk and rx_clk from the PHY. Only good frames come out.
entity eth_mac is
  port (clk, rst      : in  std_logic;
        s_axis_tdata  : in  std_logic_vector(7 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tdata  : out std_logic_vector(7 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic;
        rx_dropped    : out std_logic;                    -- one clock
        tx_clk        : in  std_logic;
        txd           : out std_logic_vector(3 downto 0);
        tx_en         : out std_logic;
        rx_clk        : in  std_logic;
        rxd           : in  std_logic_vector(3 downto 0);
        rx_dv, rx_er  : in  std_logic);
end entity;

architecture rtl of eth_mac is
  signal tx_rst, rx_rst : std_logic;
  -- whole packets, still with the clock of the user
  signal pt_data             : std_logic_vector(7 downto 0);
  signal pt_last, pt_valid, pt_ready : std_logic;
  -- after the crossings
  signal ct_data             : std_logic_vector(8 downto 0);
  signal ct_valid, ct_ready  : std_logic;
  signal mr_data             : std_logic_vector(7 downto 0);
  signal mr_last, mr_user, mr_valid : std_logic;
  signal cr_data             : std_logic_vector(9 downto 0);
  signal cr_valid            : std_logic;
begin
  sync_t : entity work.reset_sync port map (tx_clk, rst, tx_rst);
  sync_r : entity work.reset_sync port map (rx_clk, rst, rx_rst);

  -- [send
  -- a frame starts only when it is complete: 100 MB/s fill a FIFO that
  -- 12.5 MB/s empty, so no byte can be missing
  collect : entity work.axis_fifo
    generic map (AW => 11, DW => 8, PACKETS => true, DROP => false)
    port map (clk, rst, s_axis_tdata, "1", s_axis_tlast, '0',
              s_axis_tvalid, s_axis_tready, pt_data, open, pt_last,
              pt_valid, pt_ready, open, open);
  cross_t : entity work.fifo_async
    generic map (AW => 4, DW => 9)
    port map (clk, rst, pt_valid, pt_last & pt_data, pt_ready,
              tx_clk, tx_rst, ct_valid, ct_data, ct_ready);
  sender : entity work.mii_tx
    port map (tx_clk, tx_rst, ct_data(7 downto 0), ct_data(8), ct_valid,
              ct_ready, txd, tx_en, open);
  -- ]send

  -- [take
  taker : entity work.mii_rx
    port map (rx_clk, rx_rst, rxd, rx_dv, rx_er,
              mr_data, mr_last, mr_user, mr_valid);
  cross_r : entity work.fifo_async
    generic map (AW => 4, DW => 10)
    port map (rx_clk, rx_rst, mr_valid, mr_user & mr_last & mr_data, open,
              clk, rst, cr_valid, cr_data, '1');
  good_only : entity work.axis_fifo
    generic map (AW => 12, DW => 8, PACKETS => true)
    port map (clk, rst, cr_data(7 downto 0), "1", cr_data(8), cr_data(9),
              cr_valid, open, m_axis_tdata, open, m_axis_tlast,
              m_axis_tvalid, m_axis_tready, open, rx_dropped);
  -- ]take
end architecture;
