library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- One step on an I2C bus: start, stop, or a byte with its ninth bit.
-- low = '1' pulls the wire down; '0' lets the resistor pull it up.
-- scl_i and sda_i have already passed a synchronizer.
entity i2c_byte is
  generic (T_LOW  : positive := 140;                      -- 1.4 us
           T_HIGH : positive := 130;                      -- 1.3 us
           PATIENCE : positive := 4_000_000);             -- 40 ms
  port (clk, rst : in  std_logic;
        go       : in  std_logic;                         -- one clock
        what     : in  std_logic_vector(1 downto 0);
                   -- 00 start, 01 stop, 10 write, 11 read
        tx       : in  std_logic_vector(7 downto 0);
        nack_i   : in  std_logic;                 -- read: say "no more"
        rx       : out std_logic_vector(7 downto 0) := (others => '0');
        nack_o   : out std_logic := '0';          -- write: nobody there
        stuck    : out std_logic := '0';          -- a wire stays low
        lost     : out std_logic := '0';          -- another master
        busy     : out std_logic := '0';
        scl_i    : in  std_logic;
        scl_low  : out std_logic := '0';
        sda_i    : in  std_logic;
        sda_low  : out std_logic := '0');
end entity;

architecture rtl of i2c_byte is
  type state_t is (IDLE, SETUP, RISE, HIGH, FALL);
  signal state  : state_t := IDLE;
  signal kind   : std_logic_vector(1 downto 0) := "00";
  signal shift  : std_logic_vector(8 downto 0) := (others => '1');
  signal bits   : natural range 0 to 8 := 0;
  signal clocks : natural range 0 to PATIENCE := 0;
begin
  -- [body
  process (clk)
  begin
    if rising_edge(clk) then
      clocks <= clocks + 1;
      case state is
        when IDLE =>
          clocks <= 0;
          if go = '1' then
            kind  <= what;
            stuck <= '0';
            lost  <= '0';
            bits  <= 8 when what(1) = '1' else 0;
            shift <= tx & '1';                    -- 1: listen for the ack
            if what = "11" then
              shift <= x"FF" & nack_i;
            elsif what = "01" then
              shift(8) <= '0';                    -- stop: sda rises later
            elsif what = "00" then
              shift(8) <= '1';                    -- start: it falls later
            end if;
            busy  <= '1';
            state <= SETUP;
          end if;
        -- [rise
        when SETUP =>                            -- scl is low: change sda
          if clocks = T_LOW / 2 then
            sda_low <= not shift(8);
          elsif clocks = T_LOW then
            scl_low <= '0';
            clocks  <= 0;
            state   <= RISE;
          end if;
        when RISE =>                             -- others may hold it low
          if scl_i = '1' then
            clocks <= 0;
            state  <= HIGH;
          elsif clocks = PATIENCE - 1 then
            stuck  <= '1';
            busy   <= '0';
            clocks <= 0;
            state  <= IDLE;
          end if;
        -- ]rise
        when HIGH =>
          if clocks = T_HIGH / 2 then
            if kind(1) = '1' then
              shift <= shift(7 downto 0) & sda_i;
              if shift(8) = '1' and sda_i = '0' and kind = "10"
                 and bits /= 0 then
                lost    <= '1';                   -- somebody else sends 0
                sda_low <= '0';
                busy    <= '0';
                state   <= IDLE;
              end if;
            else
              sda_low <= not kind(0);             -- the start or the stop
            end if;
          elsif clocks = T_HIGH then
            clocks <= 0;
            state  <= FALL;
          end if;
        when FALL =>
          scl_low <= '1' when kind /= "01" else '0';
          if bits /= 0 then
            bits   <= bits - 1;
            clocks <= 0;
            state  <= SETUP;
          elsif kind(1) = '1' or clocks = T_HIGH then
            rx     <= shift(8 downto 1);
            nack_o <= shift(0);
            busy   <= '0';
            state  <= IDLE;
          end if;
      end case;
      if rst = '1' then
        state   <= IDLE;
        busy    <= '0';
        scl_low <= '0';
        sda_low <= '0';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
