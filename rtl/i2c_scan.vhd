library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Asks every address of an I2C bus: who is there? (Exercise 19.6)
entity i2c_scan is
  generic (FIRST : natural := 8; LAST : natural := 119);
  port (clk, rst : in  std_logic;
        go       : in  std_logic;
        there    : out std_logic_vector(127 downto 0) := (others => '0');
        busy     : out std_logic := '0';
        scl_i    : in  std_logic;
        scl_low  : out std_logic;
        sda_i    : in  std_logic;
        sda_low  : out std_logic);
end entity;

architecture rtl of i2c_scan is
  signal address : unsigned(6 downto 0) := (others => '0');
  signal what    : std_logic_vector(1 downto 0) := "00";
  signal tx      : std_logic_vector(7 downto 0);
  signal start, running, nack, stuck, lost, pause : std_logic := '0';
  signal scl_s, sda_s : std_logic;
begin
  sync_c : entity work.sync_bit port map (clk, scl_i, scl_s);
  sync_d : entity work.sync_bit port map (clk, sda_i, sda_s);
  engine : entity work.i2c_byte
    port map (clk, rst, start, what, tx, '1', open, nack, stuck, lost,
              running, scl_s, scl_low, sda_s, sda_low);

  -- [body
  tx <= std_logic_vector(address) & '0';                  -- "write"

  process (clk)
  begin
    if rising_edge(clk) then
      start <= '0';
      pause <= start;                       -- running needs a clock
      if busy = '0' then
        if go = '1' then
          there   <= (others => '0');
          address <= to_unsigned(FIRST, 7);
          what    <= "00";
          start   <= '1';
          busy    <= '1';
        end if;
      elsif start = '0' and pause = '0' and running = '0' then
        start <= '1';
        case what is
          when "00" => what <= "10";        -- start is done: address
          when "10" => what <= "01";        -- address is done: stop
            there(to_integer(address)) <= not nack;
          when others => what <= "00";      -- stop is done: next one
            address <= address + 1;
            if address = LAST then
              start <= '0';
              busy  <= '0';
            end if;
        end case;
        if stuck = '1' or lost = '1' then
          start <= '0';
          busy  <= '0';
        end if;
      end if;
      if rst = '1' then
        start <= '0';
        busy  <= '0';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
