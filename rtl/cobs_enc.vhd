library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.crc_pkg.all;

-- A packet for a serial line: two bytes of CRC behind it, then COBS,
-- then a zero. Inside of the packet there is no zero any more.
entity cobs_enc is
  port (clk, rst      : in  std_logic;
        s_axis_tdata  : in  std_logic_vector(7 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        m_axis_tdata  : out std_logic_vector(7 downto 0);
        m_axis_tvalid : out std_logic;
        m_axis_tready : in  std_logic);
end entity;

architecture rtl of cobs_enc is
  type state_t is (COLLECT, CRC_LOW, CRC_HIGH, CODE, BYTES, ZERO);
  type ram_t is array (0 to 255) of std_logic_vector(7 downto 0);
  signal ram    : ram_t := (others => x"00");
  signal state  : state_t := COLLECT;
  signal back   : state_t := COLLECT;               -- after the group
  signal crc    : std_logic_vector(15 downto 0) := x"FFFF";
  signal n      : unsigned(7 downto 0) := x"01";    -- code of the group
  signal i      : unsigned(7 downto 0) := x"00";
  signal b      : std_logic_vector(7 downto 0);
  signal take   : std_logic;
  signal final  : std_logic := '0';
begin
  -- [group
  -- a group ends at a zero, after 254 bytes, or at the end
  s_axis_tready <= '1' when state = COLLECT else '0';
  b <= s_axis_tdata when state = COLLECT
       else not crc(7 downto 0) when state = CRC_LOW
       else not crc(15 downto 8);
  take <= '1' when (state = COLLECT and s_axis_tvalid = '1')
          or state = CRC_LOW or state = CRC_HIGH else '0';

  m_axis_tvalid <= '1' when state = CODE or state = BYTES
                   or state = ZERO else '0';
  m_axis_tdata  <= std_logic_vector(n) when state = CODE
                   else ram(to_integer(i)) when state = BYTES
                   else x"00";
  -- ]group

  -- [walk
  process (clk)
  begin
    if rising_edge(clk) then
      if take = '1' then
        ram(to_integer(n)) <= b;
        if state = COLLECT then
          crc   <= crc16(crc, b);
          state <= CRC_LOW when s_axis_tlast = '1' else COLLECT;
          back  <= CRC_LOW when s_axis_tlast = '1' else COLLECT;
        elsif state = CRC_LOW then
          state <= CRC_HIGH;
          back  <= CRC_HIGH;
        end if;
        if b /= x"00" then
          n <= n + 1;
        end if;
        if state = CRC_HIGH then
          final <= '1' when b /= x"00" else '0';
          back  <= ZERO when b /= x"00" else CODE;
        end if;
        if b = x"00" or n = 254 or state = CRC_HIGH then
          state <= CODE;
        end if;
      elsif m_axis_tready = '1' then
        case state is
          when CODE =>
            i     <= x"01";
            state <= BYTES;
            if n = 1 then
              state <= back;
            end if;
          when BYTES =>
            i <= i + 1;
            if i = n - 1 then
              state <= back;
            end if;
          when ZERO =>
            crc   <= x"FFFF";
            state <= COLLECT;
          when others => null;
        end case;
        if (state = CODE and n = 1) or (state = BYTES and i = n - 1) then
          n <= x"01";
          if back = CODE then                  -- the CRC ended with zero:
            back <= ZERO;                      -- an empty group follows
          end if;
        end if;
      end if;
      if rst = '1' then
        state <= COLLECT;
        n     <= x"01";
        crc   <= x"FFFF";
      end if;
    end if;
  end process;
  -- ]walk
end architecture;
