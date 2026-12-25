library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- axis_shift in front of axi_write: a packet to any byte address
entity any_byte is
  port (clk, rst, start : in  std_logic;
        address         : in  unsigned(31 downto 0);
        room            : in  unsigned(23 downto 0);
        done            : out std_logic;
        bytes           : out unsigned(23 downto 0);
        s_axis_tdata    : in  std_logic_vector(31 downto 0);
        s_axis_tkeep    : in  std_logic_vector(3 downto 0);
        s_axis_tlast    : in  std_logic;
        s_axis_tvalid   : in  std_logic;
        s_axis_tready   : out std_logic;
        m_axi_awid      : out std_logic_vector(1 downto 0);
        m_axi_awaddr    : out std_logic_vector(31 downto 0);
        m_axi_awlen     : out std_logic_vector(7 downto 0);
        m_axi_awsize    : out std_logic_vector(2 downto 0);
        m_axi_awburst   : out std_logic_vector(1 downto 0);
        m_axi_awvalid   : out std_logic;
        m_axi_awready   : in  std_logic;
        m_axi_wdata     : out std_logic_vector(31 downto 0);
        m_axi_wstrb     : out std_logic_vector(3 downto 0);
        m_axi_wlast     : out std_logic;
        m_axi_wvalid    : out std_logic;
        m_axi_wready    : in  std_logic;
        m_axi_bid       : in  std_logic_vector(1 downto 0);
        m_axi_bresp     : in  std_logic_vector(1 downto 0);
        m_axi_bvalid    : in  std_logic;
        m_axi_bready    : out std_logic);
end entity;

architecture test of any_byte is
  signal d    : std_logic_vector(31 downto 0);
  signal k    : std_logic_vector(3 downto 0);
  signal l, v, r : std_logic;
begin
  shift : entity work.axis_shift
    port map (clk, rst, address(1 downto 0), s_axis_tdata, s_axis_tkeep,
              s_axis_tlast, s_axis_tvalid, s_axis_tready, d, k, l, v, r);
  engine : entity work.axi_write
    port map (clk => clk, rst => rst, start => start,
              address => address(31 downto 2) & "00", room => room,
              busy => open, done => done, bytes => bytes, failed => open,
              too_long => open, s_axis_tdata => d, s_axis_tkeep => k,
              s_axis_tlast => l, s_axis_tvalid => v, s_axis_tready => r,
              m_axi_awid => m_axi_awid, m_axi_awaddr => m_axi_awaddr,
              m_axi_awlen => m_axi_awlen, m_axi_awsize => m_axi_awsize,
              m_axi_awburst => m_axi_awburst,
              m_axi_awvalid => m_axi_awvalid,
              m_axi_awready => m_axi_awready, m_axi_wdata => m_axi_wdata,
              m_axi_wstrb => m_axi_wstrb, m_axi_wlast => m_axi_wlast,
              m_axi_wvalid => m_axi_wvalid, m_axi_wready => m_axi_wready,
              m_axi_bid => m_axi_bid, m_axi_bresp => m_axi_bresp,
              m_axi_bvalid => m_axi_bvalid, m_axi_bready => m_axi_bready);
end architecture;
