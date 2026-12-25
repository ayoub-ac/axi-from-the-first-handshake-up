library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.net_pkg.all;

-- net_udp for the tests: cocotb does not see records in the ports
entity net_flat is
  port (clk, rst         : in  std_logic;
        s_axis_tdata     : in  std_logic_vector(7 downto 0);
        s_axis_tlast     : in  std_logic;
        s_axis_tvalid    : in  std_logic;
        s_axis_tready    : out std_logic;
        m_axis_tdata     : out std_logic_vector(7 downto 0);
        m_axis_tlast     : out std_logic;
        m_axis_tvalid    : out std_logic;
        m_axis_tready    : in  std_logic;
        got_axis_tdata   : out std_logic_vector(7 downto 0);
        got_axis_tlast   : out std_logic;
        got_axis_tuser   : out std_logic;
        got_axis_tvalid  : out std_logic;
        got_ip           : out std_logic_vector(31 downto 0);
        got_port         : out std_logic_vector(15 downto 0);
        send_axis_tdata  : in  std_logic_vector(7 downto 0);
        send_axis_tlast  : in  std_logic;
        send_axis_tvalid : in  std_logic;
        send_axis_tready : out std_logic;
        send_size        : in  unsigned(10 downto 0));
end entity;

architecture tb of net_flat is
  signal from_who : peer_t;
begin
  dut : entity work.net_udp
    port map (clk, rst, s_axis_tdata, s_axis_tlast, s_axis_tvalid,
              s_axis_tready, m_axis_tdata, m_axis_tlast, m_axis_tvalid,
              m_axis_tready, got_axis_tdata, got_axis_tlast,
              got_axis_tuser, got_axis_tvalid, from_who,
              send_axis_tdata, send_axis_tlast, send_axis_tvalid,
              send_axis_tready, send_size,
              (x"020000000001", x"C0A83201", x"9C40"));
  got_ip   <= from_who.ip;
  got_port <= from_who.port_no;
end architecture;
