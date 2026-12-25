library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- axi_read with the monitor on its bus, for the measurements
entity read_bench is
  generic (BOXES : positive := 4;
           LONG  : positive := 16);                   -- beats of a burst
  port (clk, rst, start, run : in std_logic;
        address       : in  unsigned(31 downto 0);
        size          : in  unsigned(23 downto 0);
        done          : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic;
        m_axi_araddr  : out std_logic_vector(31 downto 0);
        m_axi_arlen   : out std_logic_vector(7 downto 0);
        m_axi_arvalid : out std_logic;
        m_axi_arready : in  std_logic;
        m_axi_rdata   : in  std_logic_vector(31 downto 0);
        m_axi_rlast   : in  std_logic;
        m_axi_rvalid  : in  std_logic;
        m_axi_rready  : out std_logic;
        clocks, beats, no_data, no_room, nothing, bursts, latency_sum
                      : out unsigned(31 downto 0);
        latency_max   : out unsigned(15 downto 0));
end entity;

architecture rtl of read_bench is
begin
  dut : entity work.axi_read generic map (BOXES => BOXES, BEATS => LONG)
    port map (clk => clk, rst => rst, start => start, address => address,
              size => size, busy => open, done => done, failed => open,
              m_axis_tdata => open, m_axis_tkeep => open,
              m_axis_tlast => open, m_axis_tvalid => m_axis_tvalid,
              m_axis_tready => m_axis_tready, m_axi_arid => open,
              m_axi_araddr => m_axi_araddr, m_axi_arlen => m_axi_arlen,
              m_axi_arsize => open, m_axi_arburst => open,
              m_axi_arvalid => m_axi_arvalid,
              m_axi_arready => m_axi_arready, m_axi_rid => "00",
              m_axi_rdata => m_axi_rdata, m_axi_rresp => "00",
              m_axi_rlast => m_axi_rlast, m_axi_rvalid => m_axi_rvalid,
              m_axi_rready => m_axi_rready);

  mon : entity work.axi_monitor
    port map (clk => clk, rst => rst, run => run,
              axi_arvalid => m_axi_arvalid, axi_arready => m_axi_arready,
              axi_rvalid => m_axi_rvalid, axi_rready => m_axi_rready,
              axi_rlast => m_axi_rlast, clocks => clocks, beats => beats,
              no_data => no_data, no_room => no_room, nothing => nothing,
              bursts => bursts, latency_sum => latency_sum,
              latency_max => latency_max);
end architecture;
