library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.crc_pkg.all;

-- Sends frames to a PHY, four bits per clock: preamble, the bytes of the
-- packet, zeros up to 60 bytes, the CRC, and the pause between frames.
-- Inside of a packet the next byte must always be there in time.
entity mii_tx is
  port (tx_clk, rst   : in  std_logic;                    -- 25 MHz
        s_axis_tdata  : in  std_logic_vector(7 downto 0);
        s_axis_tlast  : in  std_logic;
        s_axis_tvalid : in  std_logic;
        s_axis_tready : out std_logic;
        txd           : out std_logic_vector(3 downto 0) := x"0";
        tx_en         : out std_logic := '0';
        late          : out std_logic := '0');     -- a byte was missing
end entity;

architecture rtl of mii_tx is
  type state_t is (IDLE, PREAMBLE, DATA, PAD, FCS, GAP);
  signal state : state_t := IDLE;
  signal upper : std_logic := '0';                  -- second half of byte
  signal n     : unsigned(5 downto 0) := (others => '0');   -- stops at 60
  signal crc   : std_logic_vector(31 downto 0) := (others => '1');
  signal b     : std_logic_vector(7 downto 0);
begin
  -- [byte
  b <= x"D5" when state = PREAMBLE and n = 7
       else x"55" when state = PREAMBLE
       else s_axis_tdata when state = DATA
       else not crc(7 downto 0) when state = FCS
       else x"00";
  s_axis_tready <= upper when state = DATA else '0';
  -- ]byte

  -- [walk
  process (tx_clk)
  begin
    if rising_edge(tx_clk) then
      tx_en <= '0' when state = IDLE or state = GAP else '1';
      txd   <= b(7 downto 4) when upper = '1' else b(3 downto 0);
      late  <= '0';
      upper <= not upper;
      if state = IDLE then
        upper <= '0';
        n     <= (others => '0');
        crc   <= (others => '1');
        if s_axis_tvalid = '1' then
          state <= PREAMBLE;
        end if;
      elsif upper = '1' then                         -- a byte is done
        n <= n + 1 when n /= 60 or state = GAP else n;
        case state is
          when PREAMBLE =>
            if n = 7 then
              state <= DATA;
              n     <= (others => '0');
            end if;
          -- [pad
          when DATA | PAD =>
            crc  <= crc32(crc, b);
            late <= '1' when state = DATA and s_axis_tvalid = '0'
                    else '0';
            if state = PAD or s_axis_tlast = '1' then
              state <= PAD;
              if n >= 59 then
                state <= FCS;
                n     <= (others => '0');
              end if;
            end if;
          when FCS =>
            crc <= x"FF" & crc(31 downto 8);
            if n = 3 then
              state <= GAP;
              n     <= (others => '0');
            end if;
          -- ]pad
          when others =>
            if n = 11 then                           -- 12 bytes of pause
              state <= IDLE;
            end if;
        end case;
      end if;
      if rst = '1' then
        state <= IDLE;
        tx_en <= '0';
      end if;
    end if;
  end process;
  -- ]walk
end architecture;
