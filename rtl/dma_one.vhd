library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.axi_pkg.all;
use work.one_map.all;

-- The simple DMA: an engine for each direction, and registers in which
-- the program writes one job after the other
entity dma_one is
  port (clk, resetn   : in  std_logic;
        s_axi_awaddr  : in  std_logic_vector(5 downto 0);
        s_axi_awvalid : in  std_logic;
        s_axi_awready : out std_logic;
        s_axi_wdata   : in  std_logic_vector(31 downto 0);
        s_axi_wstrb   : in  std_logic_vector(3 downto 0);
        s_axi_wvalid  : in  std_logic;
        s_axi_wready  : out std_logic;
        s_axi_bresp   : out std_logic_vector(1 downto 0);
        s_axi_bvalid  : out std_logic;
        s_axi_bready  : in  std_logic;
        s_axi_araddr  : in  std_logic_vector(5 downto 0);
        s_axi_arvalid : in  std_logic;
        s_axi_arready : out std_logic;
        s_axi_rdata   : out std_logic_vector(31 downto 0);
        s_axi_rresp   : out std_logic_vector(1 downto 0);
        s_axi_rvalid  : out std_logic;
        s_axi_rready  : in  std_logic;
        irq           : out std_logic;
        s_axis_tdata  : in  std_logic_vector(31 downto 0);
        s_axis_tkeep  : in  std_logic_vector(3 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tdata  : out std_logic_vector(31 downto 0);
        m_axis_tkeep  : out std_logic_vector(3 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic;
        m_axi_awid    : out std_logic_vector(1 downto 0);
        m_axi_awaddr  : out std_logic_vector(31 downto 0);
        m_axi_awlen   : out std_logic_vector(7 downto 0);
        m_axi_awsize  : out std_logic_vector(2 downto 0);
        m_axi_awburst : out std_logic_vector(1 downto 0);
        m_axi_awvalid : out std_logic;
        m_axi_awready : in  std_logic;
        m_axi_wdata   : out std_logic_vector(31 downto 0);
        m_axi_wstrb   : out std_logic_vector(3 downto 0);
        m_axi_wlast   : out std_logic;
        m_axi_wvalid  : out std_logic;
        m_axi_wready  : in  std_logic;
        m_axi_bid     : in  std_logic_vector(1 downto 0);
        m_axi_bresp   : in  std_logic_vector(1 downto 0);
        m_axi_bvalid  : in  std_logic;
        m_axi_bready  : out std_logic;
        m_axi_arid    : out std_logic_vector(1 downto 0);
        m_axi_araddr  : out std_logic_vector(31 downto 0);
        m_axi_arlen   : out std_logic_vector(7 downto 0);
        m_axi_arsize  : out std_logic_vector(2 downto 0);
        m_axi_arburst : out std_logic_vector(1 downto 0);
        m_axi_arvalid : out std_logic;
        m_axi_arready : in  std_logic;
        m_axi_rid     : in  std_logic_vector(1 downto 0);
        m_axi_rdata   : in  std_logic_vector(31 downto 0);
        m_axi_rresp   : in  std_logic_vector(1 downto 0);
        m_axi_rlast   : in  std_logic;
        m_axi_rvalid  : in  std_logic;
        m_axi_rready  : out std_logic);
end entity;

architecture rtl of dma_one is
  signal rst      : std_logic;
  signal q, d     : word_v(0 to 15);
  signal hit      : std_logic_vector(0 to 15);
  signal tx_go, tx_busy, tx_done, tx_bad           : std_logic := '0';
  signal rx_go, rx_busy, rx_done, rx_bad, rx_long  : std_logic := '0';
  signal rx_bytes : unsigned(23 downto 0);
  signal events   : std_logic_vector(1 downto 0) := "00";
begin
  rst <= not resetn;

  -- [registers
  file_i : entity work.axil_file
    port map (clk, rst, s_axi_awaddr, s_axi_awvalid, s_axi_awready,
              s_axi_wdata, s_axi_wstrb, s_axi_wvalid, s_axi_wready,
              s_axi_bresp, s_axi_bvalid, s_axi_bready,
              s_axi_araddr, s_axi_arvalid, s_axi_arready,
              s_axi_rdata, s_axi_rresp, s_axi_rvalid, s_axi_rready,
              q, hit, d);

  -- writing the size is the order to begin
  tx_go <= hit(A_TX_SIZE / 4);
  rx_go <= hit(A_RX_ROOM / 4);

  process (all)
  begin
    d                 <= q;
    d(A_ID / 4)       <= R_ID;
    d(A_STATUS / 4)   <= (0 => tx_busy or tx_go, 1 => rx_busy or rx_go,
                          2 => tx_bad, 3 => rx_bad, 4 => rx_long,
                          others => '0');
    d(A_EVENTS / 4)   <= (0 => events(0), 1 => events(1), others => '0');
    d(A_RX_BYTES / 4) <= x"00" & std_logic_vector(rx_bytes);
  end process;
  -- ]registers

  -- [events
  irq <= or (events and q(A_IRQ_ENABLE / 4)(1 downto 0));
  process (clk)
    variable clear : std_logic_vector(1 downto 0);
  begin
    if rising_edge(clk) then
      clear  := q(A_EVENTS / 4)(1 downto 0) when hit(A_EVENTS / 4) = '1'
                else "00";
      events <= (events and not clear) or (rx_done & tx_done);
      if rst = '1' then
        events <= "00";
      end if;
    end if;
  end process;
  -- ]events

  -- [engines
  tx : entity work.axi_read
    port map (clk, rst, tx_go, unsigned(q(A_TX_ADDRESS / 4)),
              unsigned(q(A_TX_SIZE / 4)(23 downto 0)), tx_busy, tx_done,
              tx_bad, m_axis_tdata, m_axis_tkeep, m_axis_tlast,
              m_axis_tvalid, m_axis_tready, m_axi_arid, m_axi_araddr,
              m_axi_arlen, m_axi_arsize, m_axi_arburst, m_axi_arvalid,
              m_axi_arready, m_axi_rid, m_axi_rdata, m_axi_rresp,
              m_axi_rlast, m_axi_rvalid, m_axi_rready);
  rx : entity work.axi_write
    port map (clk, rst, rx_go, unsigned(q(A_RX_ADDRESS / 4)),
              unsigned(q(A_RX_ROOM / 4)(23 downto 0)), rx_busy, rx_done,
              rx_bytes, rx_bad, rx_long, s_axis_tdata, s_axis_tkeep,
              s_axis_tlast, s_axis_tvalid, s_axis_tready, m_axi_awid,
              m_axi_awaddr, m_axi_awlen, m_axi_awsize, m_axi_awburst,
              m_axi_awvalid, m_axi_awready, m_axi_wdata, m_axi_wstrb,
              m_axi_wlast, m_axi_wvalid, m_axi_wready, m_axi_bid,
              m_axi_bresp, m_axi_bvalid, m_axi_bready);
  -- ]engines
end architecture;
