library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.crc_pkg.all;

-- Takes frames from a PHY. The CRC does not come out: the last byte
-- before it has tlast, and tuser = 1 if the frame is damaged.
entity mii_rx is
  port (rx_clk, rst   : in  std_logic;                    -- 25 MHz
        rxd           : in  std_logic_vector(3 downto 0);
        rx_dv, rx_er  : in  std_logic;
        m_axis_tdata  : out std_logic_vector(7 downto 0)
                            := (others => '0');
        m_axis_tlast  : out std_logic := '0';
        m_axis_tuser  : out std_logic := '0';
        m_axis_tvalid : out std_logic := '0');            -- one clock
end entity;

architecture rtl of mii_rx is
  -- the CRC of a good frame together with its own four bytes
  constant GOOD : std_logic_vector(31 downto 0) := x"DEBB20E3";
  type line_t is array (0 to 4) of std_logic_vector(7 downto 0);
  signal d      : std_logic_vector(3 downto 0) := x"0";
  signal dv, er : std_logic := '0';
  signal low    : std_logic_vector(3 downto 0) := x"0";
  signal upper  : std_logic := '0';
  signal inside : std_logic := '0';                       -- after the SFD
  signal bad    : std_logic := '0';
  signal back   : line_t := (others => x"00");
  signal have   : natural range 0 to 5 := 0;
  signal size   : unsigned(10 downto 0) := (others => '0');
  signal crc    : std_logic_vector(31 downto 0) := (others => '1');
begin
  -- [body
  process (rx_clk)
    variable b : std_logic_vector(7 downto 0);
  begin
    if rising_edge(rx_clk) then
      d  <= rxd;                               -- registers in the pins
      dv <= rx_dv;
      er <= rx_er;
      m_axis_tvalid <= '0';
      b := d & low;
      if inside = '0' then
        upper <= '0';
        bad   <= '0';
        have  <= 0;
        size  <= (others => '0');
        crc   <= (others => '1');
        inside <= '1' when dv = '1' and d = x"D" and low = x"5" else '0';
      elsif dv = '1' then
        upper <= not upper;
        bad   <= bad or er;
        -- [delay
        if upper = '1' then
          crc  <= crc32(crc, b);
          back <= b & back(0 to 3);
          size <= size + 1 when size /= 2047 else size;
          if have = 5 then
            m_axis_tdata  <= back(4);
            m_axis_tlast  <= '0';
            m_axis_tuser  <= '0';
            m_axis_tvalid <= '1';
          else
            have <= have + 1;
          end if;
        end if;
      else                                     -- the frame is over
        inside        <= '0';
        m_axis_tdata  <= back(4);
        m_axis_tlast  <= '1';
        m_axis_tuser  <= '0' when crc = GOOD and (bad or upper) = '0'
                         and size >= 64 and size <= 1518 else '1';
        m_axis_tvalid <= '1' when have = 5 else '0';
        -- ]delay
      end if;
      low <= d;
      if rst = '1' then
        inside <= '0';
        dv     <= '0';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
