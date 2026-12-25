library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.axi_pkg.all;

-- The AXI DMA of AMD (PG021) in the place of ours: its three masters
-- share one port, and its streams are joined by a FIFO.
entity amd_loop is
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
        irq           : out std_logic_vector(1 downto 0);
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

architecture rtl of amd_loop is
  component amd_dma is
    port (s_axi_lite_aclk        : in  std_logic;
          m_axi_sg_aclk          : in  std_logic;
          m_axi_mm2s_aclk        : in  std_logic;
          m_axi_s2mm_aclk        : in  std_logic;
          axi_resetn             : in  std_logic;
          s_axi_lite_awvalid     : in  std_logic;
          s_axi_lite_awready     : out std_logic;
          s_axi_lite_awaddr      : in  std_logic_vector(9 downto 0);
          s_axi_lite_wvalid      : in  std_logic;
          s_axi_lite_wready      : out std_logic;
          s_axi_lite_wdata       : in  std_logic_vector(31 downto 0);
          s_axi_lite_bresp       : out std_logic_vector(1 downto 0);
          s_axi_lite_bvalid      : out std_logic;
          s_axi_lite_bready      : in  std_logic;
          s_axi_lite_arvalid     : in  std_logic;
          s_axi_lite_arready     : out std_logic;
          s_axi_lite_araddr      : in  std_logic_vector(9 downto 0);
          s_axi_lite_rvalid      : out std_logic;
          s_axi_lite_rready      : in  std_logic;
          s_axi_lite_rdata       : out std_logic_vector(31 downto 0);
          s_axi_lite_rresp       : out std_logic_vector(1 downto 0);
          m_axi_sg_awaddr        : out std_logic_vector(31 downto 0);
          m_axi_sg_awlen         : out std_logic_vector(7 downto 0);
          m_axi_sg_awsize        : out std_logic_vector(2 downto 0);
          m_axi_sg_awburst       : out std_logic_vector(1 downto 0);
          m_axi_sg_awprot        : out std_logic_vector(2 downto 0);
          m_axi_sg_awcache       : out std_logic_vector(3 downto 0);
          m_axi_sg_awvalid       : out std_logic;
          m_axi_sg_awready       : in  std_logic;
          m_axi_sg_wdata         : out std_logic_vector(31 downto 0);
          m_axi_sg_wstrb         : out std_logic_vector(3 downto 0);
          m_axi_sg_wlast         : out std_logic;
          m_axi_sg_wvalid        : out std_logic;
          m_axi_sg_wready        : in  std_logic;
          m_axi_sg_bresp         : in  std_logic_vector(1 downto 0);
          m_axi_sg_bvalid        : in  std_logic;
          m_axi_sg_bready        : out std_logic;
          m_axi_sg_araddr        : out std_logic_vector(31 downto 0);
          m_axi_sg_arlen         : out std_logic_vector(7 downto 0);
          m_axi_sg_arsize        : out std_logic_vector(2 downto 0);
          m_axi_sg_arburst       : out std_logic_vector(1 downto 0);
          m_axi_sg_arprot        : out std_logic_vector(2 downto 0);
          m_axi_sg_arcache       : out std_logic_vector(3 downto 0);
          m_axi_sg_arvalid       : out std_logic;
          m_axi_sg_arready       : in  std_logic;
          m_axi_sg_rdata         : in  std_logic_vector(31 downto 0);
          m_axi_sg_rresp         : in  std_logic_vector(1 downto 0);
          m_axi_sg_rlast         : in  std_logic;
          m_axi_sg_rvalid        : in  std_logic;
          m_axi_sg_rready        : out std_logic;
          m_axi_mm2s_araddr      : out std_logic_vector(31 downto 0);
          m_axi_mm2s_arlen       : out std_logic_vector(7 downto 0);
          m_axi_mm2s_arsize      : out std_logic_vector(2 downto 0);
          m_axi_mm2s_arburst     : out std_logic_vector(1 downto 0);
          m_axi_mm2s_arprot      : out std_logic_vector(2 downto 0);
          m_axi_mm2s_arcache     : out std_logic_vector(3 downto 0);
          m_axi_mm2s_arvalid     : out std_logic;
          m_axi_mm2s_arready     : in  std_logic;
          m_axi_mm2s_rdata       : in  std_logic_vector(31 downto 0);
          m_axi_mm2s_rresp       : in  std_logic_vector(1 downto 0);
          m_axi_mm2s_rlast       : in  std_logic;
          m_axi_mm2s_rvalid      : in  std_logic;
          m_axi_mm2s_rready      : out std_logic;
          mm2s_prmry_reset_out_n : out std_logic;
          m_axis_mm2s_tdata      : out std_logic_vector(31 downto 0);
          m_axis_mm2s_tkeep      : out std_logic_vector(3 downto 0);
          m_axis_mm2s_tvalid     : out std_logic;
          m_axis_mm2s_tready     : in  std_logic;
          m_axis_mm2s_tlast      : out std_logic;
          m_axi_s2mm_awaddr      : out std_logic_vector(31 downto 0);
          m_axi_s2mm_awlen       : out std_logic_vector(7 downto 0);
          m_axi_s2mm_awsize      : out std_logic_vector(2 downto 0);
          m_axi_s2mm_awburst     : out std_logic_vector(1 downto 0);
          m_axi_s2mm_awprot      : out std_logic_vector(2 downto 0);
          m_axi_s2mm_awcache     : out std_logic_vector(3 downto 0);
          m_axi_s2mm_awvalid     : out std_logic;
          m_axi_s2mm_awready     : in  std_logic;
          m_axi_s2mm_wdata       : out std_logic_vector(31 downto 0);
          m_axi_s2mm_wstrb       : out std_logic_vector(3 downto 0);
          m_axi_s2mm_wlast       : out std_logic;
          m_axi_s2mm_wvalid      : out std_logic;
          m_axi_s2mm_wready      : in  std_logic;
          m_axi_s2mm_bresp       : in  std_logic_vector(1 downto 0);
          m_axi_s2mm_bvalid      : in  std_logic;
          m_axi_s2mm_bready      : out std_logic;
          s2mm_prmry_reset_out_n : out std_logic;
          s_axis_s2mm_tdata      : in  std_logic_vector(31 downto 0);
          s_axis_s2mm_tkeep      : in  std_logic_vector(3 downto 0);
          s_axis_s2mm_tvalid     : in  std_logic;
          s_axis_s2mm_tready     : out std_logic;
          s_axis_s2mm_tlast      : in  std_logic;
          mm2s_introut           : out std_logic;
          s2mm_introut           : out std_logic;
          axi_dma_tstvec         : out std_logic_vector(31 downto 0));
  end component;
  signal aw, ar : ax_v(0 to 3) := (others => AX_NONE);
  signal w      : w_v(0 to 3) := (others => W_NONE);
  signal b      : b_v(0 to 3);
  signal r      : r_v(0 to 3);
  signal awrdy, wrdy, arrdy : std_logic_vector(0 to 3);
  signal rrdy   : std_logic_vector(0 to 3) := "0000";
  signal s_aw, s_ar : ax_t;
  signal s_w    : w_t;
  signal rst    : std_logic;
  signal a_data, b_data : std_logic_vector(31 downto 0);
  signal a_keep, b_keep : std_logic_vector(3 downto 0);
  signal a_last, a_valid, a_ready : std_logic;
  signal b_last, b_valid, b_ready : std_logic;
begin
  rst <= not resetn;

  ip : amd_dma
    port map (s_axi_lite_aclk => clk, m_axi_sg_aclk => clk,
              m_axi_mm2s_aclk => clk, m_axi_s2mm_aclk => clk,
              axi_resetn => resetn, s_axi_lite_awvalid => s_axi_awvalid,
              s_axi_lite_awready => s_axi_awready,
              s_axi_lite_awaddr => "000" & s_axi_awaddr,
              s_axi_lite_wvalid => s_axi_wvalid,
              s_axi_lite_wready => s_axi_wready,
              s_axi_lite_wdata => s_axi_wdata,
              s_axi_lite_bresp => s_axi_bresp,
              s_axi_lite_bvalid => s_axi_bvalid,
              s_axi_lite_bready => s_axi_bready,
              s_axi_lite_arvalid => s_axi_arvalid,
              s_axi_lite_arready => s_axi_arready,
              s_axi_lite_araddr => "000" & s_axi_araddr,
              s_axi_lite_rvalid => s_axi_rvalid,
              s_axi_lite_rready => s_axi_rready,
              s_axi_lite_rdata => s_axi_rdata,
              s_axi_lite_rresp => s_axi_rresp,
              m_axi_sg_awaddr => aw(2).addr, m_axi_sg_awlen => aw(2).len,
              m_axi_sg_awsize => aw(2).size,
              m_axi_sg_awburst => aw(2).burst, m_axi_sg_awprot => open,
              m_axi_sg_awcache => open, m_axi_sg_awvalid => aw(2).valid,
              m_axi_sg_awready => awrdy(2), m_axi_sg_wdata => w(2).data,
              m_axi_sg_wstrb => w(2).strb, m_axi_sg_wlast => w(2).last,
              m_axi_sg_wvalid => w(2).valid, m_axi_sg_wready => wrdy(2),
              m_axi_sg_bresp => b(2).resp, m_axi_sg_bvalid => b(2).valid,
              m_axi_sg_bready => open, m_axi_sg_araddr => ar(2).addr,
              m_axi_sg_arlen => ar(2).len, m_axi_sg_arsize => ar(2).size,
              m_axi_sg_arburst => ar(2).burst, m_axi_sg_arprot => open,
              m_axi_sg_arcache => open, m_axi_sg_arvalid => ar(2).valid,
              m_axi_sg_arready => arrdy(2), m_axi_sg_rdata => r(2).data,
              m_axi_sg_rresp => r(2).resp, m_axi_sg_rlast => r(2).last,
              m_axi_sg_rvalid => r(2).valid, m_axi_sg_rready => rrdy(2),
              m_axi_mm2s_araddr => ar(0).addr,
              m_axi_mm2s_arlen => ar(0).len,
              m_axi_mm2s_arsize => ar(0).size,
              m_axi_mm2s_arburst => ar(0).burst,
              m_axi_mm2s_arprot => open, m_axi_mm2s_arcache => open,
              m_axi_mm2s_arvalid => ar(0).valid,
              m_axi_mm2s_arready => arrdy(0),
              m_axi_mm2s_rdata => r(0).data,
              m_axi_mm2s_rresp => r(0).resp,
              m_axi_mm2s_rlast => r(0).last,
              m_axi_mm2s_rvalid => r(0).valid,
              m_axi_mm2s_rready => rrdy(0),
              mm2s_prmry_reset_out_n => open,
              m_axis_mm2s_tdata => a_data, m_axis_mm2s_tkeep => a_keep,
              m_axis_mm2s_tvalid => a_valid,
              m_axis_mm2s_tready => a_ready, m_axis_mm2s_tlast => a_last,
              m_axi_s2mm_awaddr => aw(1).addr,
              m_axi_s2mm_awlen => aw(1).len,
              m_axi_s2mm_awsize => aw(1).size,
              m_axi_s2mm_awburst => aw(1).burst,
              m_axi_s2mm_awprot => open, m_axi_s2mm_awcache => open,
              m_axi_s2mm_awvalid => aw(1).valid,
              m_axi_s2mm_awready => awrdy(1),
              m_axi_s2mm_wdata => w(1).data,
              m_axi_s2mm_wstrb => w(1).strb,
              m_axi_s2mm_wlast => w(1).last,
              m_axi_s2mm_wvalid => w(1).valid,
              m_axi_s2mm_wready => wrdy(1),
              m_axi_s2mm_bresp => b(1).resp,
              m_axi_s2mm_bvalid => b(1).valid, m_axi_s2mm_bready => open,
              s2mm_prmry_reset_out_n => open,
              s_axis_s2mm_tdata => b_data, s_axis_s2mm_tkeep => b_keep,
              s_axis_s2mm_tvalid => b_valid,
              s_axis_s2mm_tready => b_ready, s_axis_s2mm_tlast => b_last,
              mm2s_introut => irq(0), s2mm_introut => irq(1),
              axi_dma_tstvec => open);

  fifo : entity work.axis_fifo
    generic map (AW => 9, DW => 32)
    port map (clk, rst, a_data, a_keep, a_last, '0', a_valid, a_ready,
              b_data, b_keep, b_last, b_valid, b_ready, open, open);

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
