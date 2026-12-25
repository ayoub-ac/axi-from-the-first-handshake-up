library ieee;
use ieee.std_logic_1164.all;
use work.axi_pkg.all;

-- axi_nobody with one port for each wire
entity nobody_flat is
  port (clk, rst      : in  std_logic;
        s_axi_awid    : in  std_logic_vector(3 downto 0);
        s_axi_awaddr  : in  std_logic_vector(31 downto 0);
        s_axi_awlen   : in  std_logic_vector(7 downto 0);
        s_axi_awsize  : in  std_logic_vector(2 downto 0);
        s_axi_awburst : in  std_logic_vector(1 downto 0);
        s_axi_awvalid : in  std_logic;
        s_axi_awready : out std_logic;
        s_axi_wdata   : in  std_logic_vector(31 downto 0);
        s_axi_wstrb   : in  std_logic_vector(3 downto 0);
        s_axi_wlast   : in  std_logic;
        s_axi_wvalid  : in  std_logic;
        s_axi_wready  : out std_logic;
        s_axi_bid     : out std_logic_vector(3 downto 0);
        s_axi_bresp   : out std_logic_vector(1 downto 0);
        s_axi_bvalid  : out std_logic;
        s_axi_bready  : in  std_logic;
        s_axi_arid    : in  std_logic_vector(3 downto 0);
        s_axi_araddr  : in  std_logic_vector(31 downto 0);
        s_axi_arlen   : in  std_logic_vector(7 downto 0);
        s_axi_arsize  : in  std_logic_vector(2 downto 0);
        s_axi_arburst : in  std_logic_vector(1 downto 0);
        s_axi_arvalid : in  std_logic;
        s_axi_arready : out std_logic;
        s_axi_rid     : out std_logic_vector(3 downto 0);
        s_axi_rdata   : out std_logic_vector(31 downto 0);
        s_axi_rresp   : out std_logic_vector(1 downto 0);
        s_axi_rlast   : out std_logic;
        s_axi_rvalid  : out std_logic;
        s_axi_rready  : in  std_logic);
end entity;

architecture test of nobody_flat is
  signal b : b_t;
  signal r : r_t;
begin
  dut : entity work.axi_nobody
    port map (clk => clk, rst => rst,
              aw => (s_axi_awid, s_axi_awaddr, s_axi_awlen, s_axi_awsize,
                     s_axi_awburst, s_axi_awvalid),
              awready => s_axi_awready,
              w => (s_axi_wdata, s_axi_wstrb, s_axi_wlast, s_axi_wvalid),
              wready => s_axi_wready, b => b, bready => s_axi_bready,
              ar => (s_axi_arid, s_axi_araddr, s_axi_arlen, s_axi_arsize,
                     s_axi_arburst, s_axi_arvalid),
              arready => s_axi_arready, r => r, rready => s_axi_rready);
  (s_axi_bid, s_axi_bresp, s_axi_bvalid) <= b;
  (s_axi_rid, s_axi_rdata, s_axi_rresp, s_axi_rlast, s_axi_rvalid) <= r;
end architecture;
