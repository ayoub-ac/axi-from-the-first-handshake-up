library ieee;
use ieee.std_logic_1164.all;

-- axi_ram without a path from an input to an output (Exercise 7.6)
entity axi_ram_reg is
  generic (AW : positive := 14; IDW : positive := 4);
  port (clk, rst      : in  std_logic;
        s_axi_awid    : in  std_logic_vector(IDW - 1 downto 0);
        s_axi_awaddr  : in  std_logic_vector(AW - 1 downto 0);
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
        s_axi_bid     : out std_logic_vector(IDW - 1 downto 0);
        s_axi_bresp   : out std_logic_vector(1 downto 0);
        s_axi_bvalid  : out std_logic;
        s_axi_bready  : in  std_logic;
        s_axi_arid    : in  std_logic_vector(IDW - 1 downto 0);
        s_axi_araddr  : in  std_logic_vector(AW - 1 downto 0);
        s_axi_arlen   : in  std_logic_vector(7 downto 0);
        s_axi_arsize  : in  std_logic_vector(2 downto 0);
        s_axi_arburst : in  std_logic_vector(1 downto 0);
        s_axi_arvalid : in  std_logic;
        s_axi_arready : out std_logic;
        s_axi_rid     : out std_logic_vector(IDW - 1 downto 0);
        s_axi_rdata   : out std_logic_vector(31 downto 0);
        s_axi_rresp   : out std_logic_vector(1 downto 0);
        s_axi_rlast   : out std_logic;
        s_axi_rvalid  : out std_logic;
        s_axi_rready  : in  std_logic);
end entity;

architecture rtl of axi_ram_reg is
  signal id    : std_logic_vector(IDW - 1 downto 0);
  signal addr  : std_logic_vector(AW - 1 downto 0);
  signal len   : std_logic_vector(7 downto 0);
  signal size  : std_logic_vector(2 downto 0);
  signal burst : std_logic_vector(1 downto 0);
  signal valid, ready : std_logic;
  signal a, q  : std_logic_vector(IDW + AW + 12 downto 0);
begin
  -- [stage
  a <= s_axi_arid & s_axi_araddr & s_axi_arlen & s_axi_arsize
       & s_axi_arburst;
  stage : entity work.skid
    generic map (W => a'length)
    port map (clk, rst, a, s_axi_arvalid, s_axi_arready,
              q, valid, ready);
  (id, addr, len, size, burst) <= q;
  -- ]stage
  core : entity work.axi_ram
    generic map (AW => AW, IDW => IDW)
    port map (clk, rst, s_axi_awid, s_axi_awaddr, s_axi_awlen,
              s_axi_awsize, s_axi_awburst, s_axi_awvalid, s_axi_awready,
              s_axi_wdata, s_axi_wstrb, s_axi_wlast, s_axi_wvalid,
              s_axi_wready, s_axi_bid, s_axi_bresp, s_axi_bvalid,
              s_axi_bready, id, addr, len, size, burst, valid, ready,
              s_axi_rid, s_axi_rdata, s_axi_rresp, s_axi_rlast,
              s_axi_rvalid, s_axi_rready);
end architecture;
