library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.axi_pkg.all;
use work.dma_map.all;

-- DMA with two rings: memory to stream (TX) and stream to memory (RX)
entity dma is
  generic (AHEAD : boolean := false);       -- one descriptor in reserve
  port (clk, resetn   : in  std_logic;
        s_axi_awaddr  : in  std_logic_vector(6 downto 0);
        s_axi_awvalid : in  std_logic;
        s_axi_awready : out std_logic;
        s_axi_wdata   : in  std_logic_vector(31 downto 0);
        s_axi_wstrb   : in  std_logic_vector(3 downto 0);
        s_axi_wvalid  : in  std_logic;
        s_axi_wready  : out std_logic;
        s_axi_bresp   : out std_logic_vector(1 downto 0);
        s_axi_bvalid  : out std_logic;
        s_axi_bready  : in  std_logic;
        s_axi_araddr  : in  std_logic_vector(6 downto 0);
        s_axi_arvalid : in  std_logic;
        s_axi_arready : out std_logic;
        s_axi_rdata   : out std_logic_vector(31 downto 0);
        s_axi_rresp   : out std_logic_vector(1 downto 0);
        s_axi_rvalid  : out std_logic;
        s_axi_rready  : in  std_logic;
        irq           : out std_logic;
        run           : out std_logic;     -- for the source of the stream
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
        m_axi_awid    : out std_logic_vector(3 downto 0);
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
        m_axi_bid     : in  std_logic_vector(3 downto 0);
        m_axi_bresp   : in  std_logic_vector(1 downto 0);
        m_axi_bvalid  : in  std_logic;
        m_axi_bready  : out std_logic;
        m_axi_arid    : out std_logic_vector(3 downto 0);
        m_axi_araddr  : out std_logic_vector(31 downto 0);
        m_axi_arlen   : out std_logic_vector(7 downto 0);
        m_axi_arsize  : out std_logic_vector(2 downto 0);
        m_axi_arburst : out std_logic_vector(1 downto 0);
        m_axi_arvalid : out std_logic;
        m_axi_arready : in  std_logic;
        m_axi_rid     : in  std_logic_vector(3 downto 0);
        m_axi_rdata   : in  std_logic_vector(31 downto 0);
        m_axi_rresp   : in  std_logic_vector(1 downto 0);
        m_axi_rlast   : in  std_logic;
        m_axi_rvalid  : in  std_logic;
        m_axi_rready  : out std_logic);
end entity;

architecture rtl of dma is
  constant TX : natural := 0;                             -- masters
  constant RX : natural := 1;
  constant TX_RING : natural := 2;
  constant RX_RING : natural := 3;
  signal rst      : std_logic;
  signal q, d     : word_v(0 to 23);
  signal hit      : std_logic_vector(0 to 23);
  signal events   : std_logic_vector(2 downto 0) := "000";
  signal packets  : unsigned(31 downto 0) := (others => '0');
  signal fresh    : unsigned(15 downto 0) := (others => '0');
  signal age      : unsigned(31 downto 0) := (others => '0');
  signal start, done, waits, fin, bad : std_logic_vector(0 to 1);
  type num_v is array (0 to 1) of unsigned(15 downto 0);
  type adr_v is array (0 to 1) of unsigned(31 downto 0);
  type siz_v is array (0 to 1) of unsigned(23 downto 0);
  type res_v is array (0 to 1) of std_logic_vector(30 downto 0);
  signal index    : num_v;
  signal address  : adr_v;
  signal size     : siz_v;
  signal result   : res_v;
  signal failed   : std_logic_vector(0 to 1);
  signal long     : std_logic;
  signal rx_bytes : unsigned(23 downto 0);
  signal aw, ar   : ax_v(0 to 3) := (others => AX_NONE);
  signal w        : w_v(0 to 3) := (others => W_NONE);
  signal b        : b_v(0 to 3);
  signal r        : r_v(0 to 3);
  signal awrdy, wrdy, arrdy, rrdy : std_logic_vector(0 to 3);
  signal s_aw, s_ar : ax_t;
  signal s_w      : w_t;
  signal mon_rst, mon_old : std_logic := '0';
  type mon_t is array (0 to 6) of unsigned(31 downto 0);
  signal mon      : mon_t;
begin
  rst <= not resetn;
  run <= q(A_CONTROL / 4)(B_CONTROL_RUN);

  -- [registers
  file_i : entity work.axil_file
    generic map (N => 24, AW => 7)
    port map (clk, rst, s_axi_awaddr, s_axi_awvalid, s_axi_awready,
              s_axi_wdata, s_axi_wstrb, s_axi_wvalid, s_axi_wready,
              s_axi_bresp, s_axi_bvalid, s_axi_bready,
              s_axi_araddr, s_axi_arvalid, s_axi_arready,
              s_axi_rdata, s_axi_rresp, s_axi_rvalid, s_axi_rready,
              q, hit, d);

  process (all)
  begin
    d                 <= q;
    d(A_ID / 4)       <= R_ID;
    d(A_STATUS / 4)   <= (0 => waits(TX), 1 => waits(RX), others => '0');
    d(A_EVENTS / 4)   <= x"0000000" & '0' & events;
    d(A_TX_INDEX / 4) <= x"0000" & std_logic_vector(index(TX));
    d(A_RX_INDEX / 4) <= x"0000" & std_logic_vector(index(RX));
    d(A_RX_PACKETS / 4) <= std_logic_vector(packets);
    for i in mon'range loop
      d(A_MON_CLOCKS / 4 + i) <= std_logic_vector(mon(i));
    end loop;
  end process;
  -- ]registers

  -- [events
  irq <= or (events and q(A_IRQ_ENABLE / 4)(2 downto 0));

  process (clk)
    variable set, clear : std_logic_vector(2 downto 0);
  begin
    if rising_edge(clk) then
      set := (or bad) & '0' & fin(TX);
      -- [gather
      if fin(RX) = '1' then
        packets <= packets + 1;
        fresh   <= fresh + 1;
      end if;
      if fresh /= 0 then
        age <= age + 1;                      -- since the first new one
        if fresh >= unsigned(q(A_IRQ_COUNT / 4)(15 downto 0))
           or age >= unsigned(q(A_IRQ_TIME / 4)) then
          set(B_EVENTS_RX) := '1';
          fresh <= (0 => fin(RX), others => '0');
          age   <= (others => '0');
        end if;
      end if;
      -- ]gather
      clear := "000";
      if hit(A_EVENTS / 4) = '1' then
        clear := q(A_EVENTS / 4)(2 downto 0);
      end if;
      events <= (events and not clear) or set;            -- set wins
      if rst = '1' then
        events  <= "000";
        packets <= (others => '0');
        fresh   <= (others => '0');
        age     <= (others => '0');
      end if;
    end if;
  end process;
  -- ]events

  -- [rings
  g : for i in 0 to 1 generate
    simple : if not AHEAD generate
      ring_i : entity work.ring
        port map (clk, rst, q(A_CONTROL / 4)(i),
                  unsigned(q(A_TX_RING / 4 + 4 * i)),
                  unsigned(q(A_TX_COUNT / 4 + 4 * i)(15 downto 0)),
                  hit(A_TX_KICK / 4 + 4 * i), index(i), waits(i), fin(i),
                  bad(i), start(i), address(i), size(i), done(i),
                  result(i),
                  ar(TX_RING + i), arrdy(TX_RING + i), r(TX_RING + i),
                  aw(TX_RING + i), awrdy(TX_RING + i), w(TX_RING + i),
                  wrdy(TX_RING + i), b(TX_RING + i));
    end generate;
    quick : if AHEAD generate
      ring_i : entity work.ring_ahead
        port map (clk, rst, q(A_CONTROL / 4)(i),
                  unsigned(q(A_TX_RING / 4 + 4 * i)),
                  unsigned(q(A_TX_COUNT / 4 + 4 * i)(15 downto 0)),
                  hit(A_TX_KICK / 4 + 4 * i), index(i), waits(i), fin(i),
                  bad(i), start(i), address(i), size(i), done(i),
                  result(i),
                  ar(TX_RING + i), arrdy(TX_RING + i), r(TX_RING + i),
                  aw(TX_RING + i), awrdy(TX_RING + i), w(TX_RING + i),
                  wrdy(TX_RING + i), b(TX_RING + i));
    end generate;
    rrdy(TX_RING + i) <= '1';
  end generate;
  result(TX) <= (30 => failed(TX), others => '0');
  result(RX) <= failed(RX) & long & "00000" & std_logic_vector(rx_bytes);
  -- ]rings

  -- [monitor
  mon_old <= q(A_MON_RUN / 4)(0) when rising_edge(clk);
  mon_rst <= rst or (q(A_MON_RUN / 4)(0) and not mon_old);
  watch : entity work.axi_monitor
    port map (clk, mon_rst, q(A_MON_RUN / 4)(0), m_axi_arvalid,
              m_axi_arready, m_axi_rvalid, m_axi_rready, m_axi_rlast,
              mon(0), mon(1), mon(2), mon(3), mon(4), mon(5), mon(6),
              open);
  -- ]monitor

  tx_i : entity work.axi_read
    port map (clk => clk, rst => rst, start => start(TX),
              address => address(TX), size => size(TX), busy => open,
              done => done(TX), failed => failed(TX),
              m_axis_tdata => m_axis_tdata, m_axis_tkeep => m_axis_tkeep,
              m_axis_tlast => m_axis_tlast,
              m_axis_tvalid => m_axis_tvalid,
              m_axis_tready => m_axis_tready, m_axi_arid => open,
              m_axi_araddr => ar(TX).addr, m_axi_arlen => ar(TX).len,
              m_axi_arsize => ar(TX).size, m_axi_arburst => ar(TX).burst,
              m_axi_arvalid => ar(TX).valid, m_axi_arready => arrdy(TX),
              m_axi_rid => "00", m_axi_rdata => r(TX).data,
              m_axi_rresp => r(TX).resp, m_axi_rlast => r(TX).last,
              m_axi_rvalid => r(TX).valid, m_axi_rready => rrdy(TX));
  ar(TX).id <= x"0";

  rx_i : entity work.axi_write
    port map (clk => clk, rst => rst, start => start(RX),
              address => address(RX), room => size(RX), busy => open,
              done => done(RX), bytes => rx_bytes, failed => failed(RX),
              too_long => long,
              s_axis_tdata => s_axis_tdata, s_axis_tkeep => s_axis_tkeep,
              s_axis_tlast => s_axis_tlast,
              s_axis_tvalid => s_axis_tvalid,
              s_axis_tready => s_axis_tready, m_axi_awid => open,
              m_axi_awaddr => aw(RX).addr, m_axi_awlen => aw(RX).len,
              m_axi_awsize => aw(RX).size, m_axi_awburst => aw(RX).burst,
              m_axi_awvalid => aw(RX).valid, m_axi_awready => awrdy(RX),
              m_axi_wdata => w(RX).data, m_axi_wstrb => w(RX).strb,
              m_axi_wlast => w(RX).last, m_axi_wvalid => w(RX).valid,
              m_axi_wready => wrdy(RX), m_axi_bid => "00",
              m_axi_bresp => b(RX).resp, m_axi_bvalid => b(RX).valid,
              m_axi_bready => open);
  aw(RX).id <= x"0";
  rrdy(RX)  <= '1';

  join_i : entity work.axi_join
    port map (clk, rst, aw, awrdy, w, wrdy, b, ar, arrdy, r, rrdy,
              s_aw, m_axi_awready, s_w, m_axi_wready,
              (m_axi_bid, m_axi_bresp, m_axi_bvalid), s_ar, m_axi_arready,
              (m_axi_rid, m_axi_rdata, m_axi_rresp, m_axi_rlast,
               m_axi_rvalid), m_axi_rready);
  (m_axi_awid, m_axi_awaddr, m_axi_awlen, m_axi_awsize, m_axi_awburst,
   m_axi_awvalid) <= s_aw;
  (m_axi_wdata, m_axi_wstrb, m_axi_wlast, m_axi_wvalid) <= s_w;
  (m_axi_arid, m_axi_araddr, m_axi_arlen, m_axi_arsize, m_axi_arburst,
   m_axi_arvalid) <= s_ar;
  m_axi_bready <= '1';
end architecture;
