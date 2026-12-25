library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.net_pkg.all;

-- Reads the good frames of a MAC: 42 bytes into a register, a look at
-- it, then the payload, cut to the length that the IP header gives.
entity net_rx is
  generic (MY_MAC  : std_logic_vector(47 downto 0);
           MY_IP   : std_logic_vector(31 downto 0);
           MY_PORT : std_logic_vector(15 downto 0));
  port (clk, rst      : in  std_logic;
        s_axis_tdata  : in  std_logic_vector(7 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        ping_free     : in  std_logic;              -- 0: no ping now
        head          : out head_t;                 -- stays for a while
        kind          : out kind_t := IS_OTHER;
        size          : out unsigned(10 downto 0) := (others => '0');
        done          : out std_logic := '0';       -- one clock: the end
        m_axis_tdata  : out std_logic_vector(7 downto 0);
        m_axis_tlast  : out std_logic;
        m_axis_tuser  : out std_logic;              -- it was cut off
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic);
end entity;

architecture rtl of net_rx is
  type state_t is (COLLECT, CHECK, DECIDE, PAYLOAD, REST);
  signal state : state_t := COLLECT;
  signal h     : head_t := (others => '0');
  signal n     : natural range 0 to 41 := 0;
  signal sum   : unsigned(15 downto 0) := (others => '0');
  signal left  : unsigned(15 downto 0) := (others => '0');
  signal whole : std_logic := '0';
  signal to_us, arp_ok, ip_ok, ping_ok, udp_ok : boolean := false;
begin
  -- [stream
  head          <= h;
  s_axis_tready <= m_axis_tready when state = PAYLOAD
                   else '1' when state = COLLECT or state = REST
                   else '0';
  m_axis_tdata  <= s_axis_tdata;
  m_axis_tvalid <= s_axis_tvalid when state = PAYLOAD else '0';
  m_axis_tlast  <= '1' when left = 1 else s_axis_tlast;
  m_axis_tuser  <= '0' when left = 1 else s_axis_tlast;
  -- ]stream

  process (clk)
    variable k     : kind_t;
    variable total : unsigned(15 downto 0);
  begin
    if rising_edge(clk) then
      done <= '0';
      case state is
        -- [collect
        when COLLECT =>
          if s_axis_tvalid = '1' then
            h <= h(8 to 335) & s_axis_tdata;
            n <= n + 1 when n /= 41 else 0;
            if n >= 14 and n < 34 and n mod 2 = 0 then      -- IP header
              sum <= add1(sum, unsigned(s_axis_tdata) & x"00");
            elsif n >= 14 and n < 34 then
              sum <= add1(sum, x"00" & unsigned(s_axis_tdata));
            end if;
            if s_axis_tlast = '1' then
              n     <= 0;
              sum   <= (others => '0');
            elsif n = 41 then
              state <= CHECK;
            end if;
          end if;
        -- ]collect
        -- [check
        when CHECK =>
          -- [test
          total   := unsigned(field(h, 16, 2));
          to_us   <= field(h, 0, 6) = MY_MAC
                     or field(h, 0, 6) = x"FFFFFFFFFFFF";
          arp_ok  <= field(h, 12, 10) = x"08060001080006040001"
                     and field(h, 38, 4) = MY_IP;
          ip_ok   <= field(h, 12, 2) = x"0800"
                     and field(h, 14, 1) = x"45" and sum = x"FFFF"
                     and (field(h, 20, 2) and x"BFFF") = x"0000"
                     and field(h, 30, 4) = MY_IP
                     and total >= 28 and total <= 1500;
          ping_ok <= field(h, 23, 1) = x"01"
                     and field(h, 34, 2) = x"0800";
          udp_ok  <= field(h, 23, 1) = x"11"
                     and field(h, 36, 2) = MY_PORT
                     and unsigned(field(h, 38, 2)) = total - 20;
          -- ]test
          left    <= total - 28;
          sum     <= (others => '0');
          state   <= DECIDE;
        when DECIDE =>
          k := IS_OTHER;
          if to_us and arp_ok then
            k := IS_ARP;
          elsif to_us and ip_ok and ping_ok and ping_free = '1' then
            k := IS_PING;
          elsif to_us and ip_ok and udp_ok then
            k := IS_UDP;
          end if;
          kind  <= k;
          size  <= left(10 downto 0);
          whole <= '0' when k = IS_OTHER else '1';
          state <= REST;
          if (k = IS_PING or k = IS_UDP) and left /= 0 then
            whole <= '0';
            state <= PAYLOAD;
          end if;
        -- ]check
        -- [payload
        when PAYLOAD =>
          if s_axis_tvalid = '1' and m_axis_tready = '1' then
            left <= left - 1;
            if s_axis_tlast = '1' then
              done  <= '1' when left = 1 else '0';
              state <= COLLECT;
            elsif left = 1 then
              whole <= '1';                      -- the rest is padding
              state <= REST;
            end if;
          end if;
        when REST =>
          if s_axis_tvalid = '1' and s_axis_tlast = '1' then
            done  <= whole;
            state <= COLLECT;
          end if;
        -- ]payload
      end case;
      if rst = '1' then
        state <= COLLECT;
        n     <= 0;
        sum   <= (others => '0');
      end if;
    end if;
  end process;
end architecture;
