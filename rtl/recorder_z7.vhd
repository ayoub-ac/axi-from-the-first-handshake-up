library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- The recorder beside a processor: its packets go into the memory. The
-- other stream of the DMA comes back through a FIFO, for tests.
entity recorder_z7 is
  generic (TEMP_EVERY : positive := 10_000_000;
           AHEAD      : boolean  := false);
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
        m_axi_rready  : out std_logic;
        cs_n, sclk    : out std_logic;
        sdata         : in  std_logic_vector(1 downto 0);
        scl_i, sda_i  : in  std_logic;
        scl_o, sda_o  : out std_logic;                    -- always 0
        scl_t, sda_t  : out std_logic);                   -- 1: open
end entity;

architecture rtl of recorder_z7 is
  signal rst    : std_logic := '1';
  signal run    : std_logic;
  signal a_data, b_data, r_data, d_data : std_logic_vector(31 downto 0);
  signal a_keep, b_keep, r_keep, d_keep : std_logic_vector(3 downto 0);
  signal a_last, a_valid, a_ready : std_logic;        -- from the memory
  signal b_last, b_valid, b_ready : std_logic;        -- after the FIFO
  signal r_last, r_valid, r_ready : std_logic;        -- the recorder
  signal d_last, d_valid, d_ready : std_logic;        -- to the memory
  signal scl_low, sda_low : std_logic;
  signal two_data : std_logic_vector(63 downto 0);    -- both of them
  signal two_keep : std_logic_vector(7 downto 0);
  signal two_last, two_valid, two_ready : std_logic_vector(1 downto 0);

  attribute x_interface_info      : string;
  attribute x_interface_parameter : string;
  attribute x_interface_info of clk : signal is
    "xilinx.com:signal:clock:1.0 clk CLK";
  attribute x_interface_parameter of clk : signal is
    "ASSOCIATED_BUSIF s_axi:m_axi, ASSOCIATED_RESET resetn";
  attribute x_interface_info of irq : signal is
    "xilinx.com:signal:interrupt:1.0 irq INTERRUPT";
  attribute x_interface_parameter of irq : signal is
    "SENSITIVITY LEVEL_HIGH";
  -- six pins that belong together: Vivado adds the open pins
  attribute x_interface_info of scl_i : signal is
    "xilinx.com:interface:iic:1.0 iic SCL_I";
  attribute x_interface_info of scl_o : signal is
    "xilinx.com:interface:iic:1.0 iic SCL_O";
  attribute x_interface_info of scl_t : signal is
    "xilinx.com:interface:iic:1.0 iic SCL_T";
  attribute x_interface_info of sda_i : signal is
    "xilinx.com:interface:iic:1.0 iic SDA_I";
  attribute x_interface_info of sda_o : signal is
    "xilinx.com:interface:iic:1.0 iic SDA_O";
  attribute x_interface_info of sda_t : signal is
    "xilinx.com:interface:iic:1.0 iic SDA_T";
begin
  rst   <= not resetn when rising_edge(clk);
  scl_o <= '0';
  sda_o <= '0';
  scl_t <= not scl_low;
  sda_t <= not sda_low;

  dma : entity work.dma
    generic map (AHEAD => AHEAD)
    port map (clk => clk, resetn => resetn,
              s_axi_awaddr => s_axi_awaddr,
              s_axi_awvalid => s_axi_awvalid,
              s_axi_awready => s_axi_awready,
              s_axi_wdata => s_axi_wdata, s_axi_wstrb => s_axi_wstrb,
              s_axi_wvalid => s_axi_wvalid,
              s_axi_wready => s_axi_wready, s_axi_bresp => s_axi_bresp,
              s_axi_bvalid => s_axi_bvalid,
              s_axi_bready => s_axi_bready,
              s_axi_araddr => s_axi_araddr,
              s_axi_arvalid => s_axi_arvalid,
              s_axi_arready => s_axi_arready,
              s_axi_rdata => s_axi_rdata, s_axi_rresp => s_axi_rresp,
              s_axi_rvalid => s_axi_rvalid,
              s_axi_rready => s_axi_rready, irq => irq, run => run,
              s_axis_tdata => d_data, s_axis_tkeep => d_keep,
              s_axis_tlast => d_last, s_axis_tvalid => d_valid,
              s_axis_tready => d_ready, m_axis_tdata => a_data,
              m_axis_tkeep => a_keep, m_axis_tlast => a_last,
              m_axis_tvalid => a_valid, m_axis_tready => a_ready,
              m_axi_awid => m_axi_awid, m_axi_awaddr => m_axi_awaddr,
              m_axi_awlen => m_axi_awlen, m_axi_awsize => m_axi_awsize,
              m_axi_awburst => m_axi_awburst,
              m_axi_awvalid => m_axi_awvalid,
              m_axi_awready => m_axi_awready,
              m_axi_wdata => m_axi_wdata, m_axi_wstrb => m_axi_wstrb,
              m_axi_wlast => m_axi_wlast, m_axi_wvalid => m_axi_wvalid,
              m_axi_wready => m_axi_wready, m_axi_bid => m_axi_bid,
              m_axi_bresp => m_axi_bresp, m_axi_bvalid => m_axi_bvalid,
              m_axi_bready => m_axi_bready, m_axi_arid => m_axi_arid,
              m_axi_araddr => m_axi_araddr, m_axi_arlen => m_axi_arlen,
              m_axi_arsize => m_axi_arsize,
              m_axi_arburst => m_axi_arburst,
              m_axi_arvalid => m_axi_arvalid,
              m_axi_arready => m_axi_arready, m_axi_rid => m_axi_rid,
              m_axi_rdata => m_axi_rdata, m_axi_rresp => m_axi_rresp,
              m_axi_rlast => m_axi_rlast, m_axi_rvalid => m_axi_rvalid,
              m_axi_rready => m_axi_rready);

  -- [sources
  front : entity work.recorder
    generic map (AW => 11, TEMP_EVERY => TEMP_EVERY)
    port map (clk, rst, run, cs_n, sclk, sdata, scl_i, sda_i, scl_low,
              sda_low, r_data, r_keep, r_last, r_valid, r_ready, open);
  back : entity work.axis_fifo
    generic map (AW => 9, DW => 32)
    port map (clk, rst, a_data, a_keep, a_last, '0', a_valid, a_ready,
              b_data, b_keep, b_last, b_valid, b_ready, open, open);
  two_data  <= r_data & b_data;
  two_keep  <= r_keep & b_keep;
  two_last  <= r_last & b_last;
  two_valid <= r_valid & b_valid;
  r_ready   <= two_ready(1);
  b_ready   <= two_ready(0);
  both : entity work.axis_mux
    generic map (N => 2, DW => 32)
    port map (clk, rst, two_data, two_keep, two_last, two_valid,
              two_ready, d_data, d_keep, d_last, d_valid, d_ready);
  -- ]sources
end architecture;
