library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.net_pkg.all;

-- A node of the network: answers ARP and ping, gives the payload of UDP
-- packets to the user and sends the user's payload in UDP packets.
entity net_udp is
  generic (MY_MAC  : std_logic_vector(47 downto 0) := x"020000000005";
           MY_IP   : std_logic_vector(31 downto 0) := x"C0A83205";
           MY_PORT : std_logic_vector(15 downto 0) := x"1389");
  port (clk, rst         : in  std_logic;
        -- from and to the MAC
        s_axis_tdata     : in  std_logic_vector(7 downto 0);
        s_axis_tlast     : in  std_logic;
        s_axis_tvalid    : in  std_logic;
        s_axis_tready    : out std_logic;
        m_axis_tdata     : out std_logic_vector(7 downto 0);
        m_axis_tlast     : out std_logic;
        m_axis_tvalid    : out std_logic;
        m_axis_tready    : in  std_logic;
        -- UDP payload that arrived, always taken; and from whom
        got_axis_tdata   : out std_logic_vector(7 downto 0);
        got_axis_tlast   : out std_logic;
        got_axis_tuser   : out std_logic;
        got_axis_tvalid  : out std_logic;
        got_from         : out peer_t;
        -- UDP payload to send; size and peer belong to its first byte
        send_axis_tdata  : in  std_logic_vector(7 downto 0);
        send_axis_tlast  : in  std_logic;
        send_axis_tvalid : in  std_logic;
        send_axis_tready : out std_logic;
        send_size        : in  unsigned(10 downto 0);
        send_to          : in  peer_t);
end entity;

architecture rtl of net_udp is
  signal head      : head_t;
  signal rx_kind, tx_kind, now : kind_t;
  signal rx_size   : unsigned(10 downto 0);
  signal rx_done   : std_logic;
  signal rx_data   : std_logic_vector(7 downto 0);
  signal rx_last, rx_user, rx_valid : std_logic;
  -- a box for one ARP question and one for a ping
  signal arp_wait, ping_wait : std_logic := '0';
  signal arp_peer, ping_peer : peer_t := NOBODY;
  signal ping_size : unsigned(10 downto 0) := (others => '0');
  signal echo      : std_logic_vector(47 downto 0) := (others => '0');
  signal p_valid, p_last, p_ready, ping_valid : std_logic;
  signal p_data    : std_logic_vector(7 downto 0);
  signal tx_peer   : peer_t;
  signal tx_size   : unsigned(10 downto 0);
  signal b_data    : std_logic_vector(7 downto 0);
  signal b_last, b_valid, b_ready, tx_end : std_logic;
  signal source    : peer_t;
begin
  receiver : entity work.net_rx
    generic map (MY_MAC, MY_IP, MY_PORT)
    port map (clk, rst, s_axis_tdata, s_axis_tlast, s_axis_tvalid,
              s_axis_tready, not ping_wait, head, rx_kind, rx_size,
              rx_done, rx_data, rx_last, rx_user, rx_valid, '1');

  -- [got
  source <= (mac     => field(head, 6, 6),
             ip      => field(head, 26, 4),
             port_no => field(head, 34, 2));
  got_from        <= source;
  got_axis_tdata  <= rx_data;
  got_axis_tlast  <= rx_last;
  got_axis_tuser  <= rx_user;
  got_axis_tvalid <= rx_valid when rx_kind = IS_UDP else '0';
  -- ]got

  -- [boxes
  process (clk)
    variable c : unsigned(15 downto 0);
  begin
    if rising_edge(clk) then
      if tx_end = '1' and now = IS_ARP then
        arp_wait <= '0';
      elsif tx_end = '1' and now = IS_PING then
        ping_wait <= '0';
      end if;
      if rx_done = '1' and rx_kind = IS_ARP then
        arp_wait <= '1';
        arp_peer <= (source.mac, field(head, 28, 4), x"0000");
      elsif rx_done = '1' and rx_kind = IS_PING then
        ping_wait <= '1';
        ping_peer <= source;
        ping_size <= rx_size;
        -- [echo
        c    := add1(unsigned(field(head, 36, 2)), x"0800");
        echo <= std_logic_vector(c) & field(head, 38, 4);
        -- ]echo
      end if;
      if rst = '1' then
        arp_wait  <= '0';
        ping_wait <= '0';
      end if;
    end if;
  end process;
  -- ]boxes

  ping_valid <= rx_valid when rx_kind = IS_PING else '0';
  ping_data : entity work.axis_fifo
    generic map (AW => 11, DW => 8, PACKETS => true)
    port map (clk, rst, rx_data, "1", rx_last, rx_user, ping_valid, open,
              p_data, open, p_last, p_valid, p_ready, open, open);

  -- [choose
  tx_kind <= IS_ARP when arp_wait = '1' else IS_PING when ping_wait = '1'
             else IS_UDP when send_axis_tvalid = '1' else IS_OTHER;
  tx_peer <= arp_peer when arp_wait = '1'
             else ping_peer when ping_wait = '1' else send_to;
  tx_size <= ping_size when ping_wait = '1' else send_size;

  b_data           <= p_data when now = IS_PING else send_axis_tdata;
  b_last           <= p_last when now = IS_PING else send_axis_tlast;
  b_valid          <= p_valid when now = IS_PING else send_axis_tvalid;
  p_ready          <= b_ready when now = IS_PING else '0';
  send_axis_tready <= b_ready when now = IS_UDP else '0';
  tx_end           <= m_axis_tvalid and m_axis_tready and m_axis_tlast;
  -- ]choose

  sender : entity work.net_tx
    generic map (MY_MAC, MY_IP, MY_PORT)
    port map (clk, rst, tx_kind, tx_peer, tx_size, echo, now,
              b_data, b_last, b_valid, b_ready,
              m_axis_tdata, m_axis_tlast, m_axis_tvalid, m_axis_tready);
end architecture;
