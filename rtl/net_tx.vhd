library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.net_pkg.all;

-- Builds a frame: a header of 42 bytes, and behind it the payload
entity net_tx is
  generic (MY_MAC  : std_logic_vector(47 downto 0);
           MY_IP   : std_logic_vector(31 downto 0);
           MY_PORT : std_logic_vector(15 downto 0));
  port (clk, rst      : in  std_logic;
        kind          : in  kind_t;                 -- IS_OTHER: nothing
        peer          : in  peer_t;
        size          : in  unsigned(10 downto 0);  -- of the payload
        echo          : in  std_logic_vector(47 downto 0);    -- ping only
        now           : out kind_t;                 -- in work
        s_axis_tdata  : in  std_logic_vector(7 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tdata  : out std_logic_vector(7 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic);
end entity;

architecture rtl of net_tx is
  type state_t is (IDLE, ADD, BUILD, HEADER, PAYLOAD);
  signal state : state_t := IDLE;
  signal k     : kind_t := IS_OTHER;
  signal who   : peer_t := NOBODY;
  signal len   : unsigned(15 downto 0) := (others => '0');
  signal more  : std_logic_vector(47 downto 0) := (others => '0');
  signal sum   : unsigned(15 downto 0) := (others => '0');
  signal n     : natural range 0 to 41 := 0;
  signal h     : head_t := (others => '0');

  -- [sum
  -- everything in the IP header that is the same for all packets
  function base return unsigned is
    variable s : unsigned(15 downto 0) := x"4500";
  begin
    s := add1(s, x"4000");                          -- do not fragment
    s := add1(s, x"4000");                          -- time to live: 64
    s := add1(s, unsigned(MY_IP(31 downto 16)));
    return add1(s, unsigned(MY_IP(15 downto 0)));
  end function;
  constant START : unsigned(15 downto 0) := base;
  -- ]sum
begin
  now           <= k;
  s_axis_tready <= m_axis_tready when state = PAYLOAD else '0';
  m_axis_tdata  <= s_axis_tdata when state = PAYLOAD else h(0 to 7);
  m_axis_tvalid <= '1' when state = HEADER
                   else s_axis_tvalid when state = PAYLOAD else '0';
  m_axis_tlast  <= s_axis_tlast when state = PAYLOAD
                   else '1' when n = 41 and len = 28 else '0';

  process (clk)
    variable proto : std_logic_vector(7 downto 0);
    variable word  : std_logic_vector(15 downto 0);
  begin
    if rising_edge(clk) then
      proto := x"01" when k = IS_PING else x"11";
      case state is
        -- [add
        when IDLE =>
          k    <= kind;
          who  <= peer;
          len  <= ("00000" & size) + 28 when kind /= IS_ARP
                  else to_unsigned(28, 16);
          more <= echo;
          sum  <= START;
          n    <= 0;
          if kind /= IS_OTHER then
            state <= ADD;
          end if;
        when ADD =>
          n <= n + 1;
          case n is
            when 0      => word := std_logic_vector(len);
            when 1      => word := x"00" & proto;
            when 2      => word := who.ip(31 downto 16);
            when others => word := who.ip(15 downto 0);
                           state <= BUILD;
          end case;
          sum <= add1(sum, unsigned(word));
        -- ]add
        -- [build
        when BUILD =>
          n <= 0;
          -- [concat
          h <= who.mac & MY_MAC & x"0800"                  -- Ethernet
               & x"4500" & std_logic_vector(len)           -- IP
               & x"0000" & x"4000" & x"40" & proto
               & not std_logic_vector(sum) & MY_IP & who.ip
               & MY_PORT & who.port_no                     -- UDP
               & std_logic_vector(len - 20) & x"0000";
          -- ]concat
          if k = IS_PING then
            h(34 * 8 to 335) <= x"0000" & more;            -- ICMP
          elsif k = IS_ARP then
            h(12 * 8 to 335) <= x"0806" & x"0001" & x"0800"
                                & x"0604" & x"0002" & MY_MAC & MY_IP
                                & who.mac & who.ip;
          end if;
          state <= HEADER;
        when HEADER =>
          if m_axis_tready = '1' then
            h <= h(8 to 335) & x"00";
            if n = 41 then
              state <= IDLE when len = 28 else PAYLOAD;
              k     <= IS_OTHER when len = 28 else k;
            else
              n <= n + 1;
            end if;
          end if;
        -- ]build
        when PAYLOAD =>
          if (s_axis_tvalid and s_axis_tlast and m_axis_tready) = '1' then
            state <= IDLE;
            k     <= IS_OTHER;
          end if;
      end case;
      if rst = '1' then
        state <= IDLE;
        k     <= IS_OTHER;
      end if;
    end if;
  end process;
end architecture;
