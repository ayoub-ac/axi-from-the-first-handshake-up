library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Reads the temperature of a TMP102, one value for each go
entity tmp102 is
  generic (T_LOW : positive := 140; T_HIGH : positive := 130;
           PATIENCE : positive := 4_000_000);
  port (clk, rst : in  std_logic;
        go       : in  std_logic;
        value    : out signed(11 downto 0) := (others => '0'); -- 1/16 C
        valid    : out std_logic := '0';                  -- one clock
        failed   : out std_logic := '0';                  -- one clock
        scl_i    : in  std_logic;
        scl_low  : out std_logic;
        sda_i    : in  std_logic;
        sda_low  : out std_logic);
end entity;

architecture rtl of tmp102 is
  -- [script
  type step_t is record
    what : std_logic_vector(1 downto 0);
    data : std_logic_vector(7 downto 0);
    nack : std_logic;
  end record;
  type script_t is array (0 to 9) of step_t;
  constant SCRIPT : script_t := (
    0 => ("11", x"FF", '1'),              -- nine clocks: free the bus
    1 => ("01", x"00", '0'),              -- stop
    2 => ("00", x"00", '0'),              -- start: the reading begins
    3 => ("10", x"90", '0'),              -- address 48, write
    4 => ("10", x"00", '0'),              -- register 0
    5 => ("00", x"00", '0'),              -- start again
    6 => ("10", x"91", '0'),              -- address 48, read
    7 => ("11", x"FF", '0'),              -- upper byte, go on
    8 => ("11", x"FF", '1'),              -- lower byte, no more
    9 => ("01", x"00", '0'));             -- stop
  -- ]script
  signal step   : natural range 0 to 9 := 0;
  signal active : std_logic := '0';
  signal start, busy, nack, stuck, lost : std_logic := '0';
  signal bad    : std_logic := '0';
  signal rx     : std_logic_vector(7 downto 0);
  signal upper  : std_logic_vector(7 downto 0) := x"00";
  signal pause  : std_logic := '0';
  signal scl_s, sda_s : std_logic;
begin
  sync_c : entity work.sync_bit port map (clk, scl_i, scl_s);
  sync_d : entity work.sync_bit port map (clk, sda_i, sda_s);
  engine : entity work.i2c_byte
    generic map (T_LOW, T_HIGH, PATIENCE)
    port map (clk, rst, start, SCRIPT(step).what, SCRIPT(step).data,
              SCRIPT(step).nack, rx, nack, stuck, lost, busy,
              scl_s, scl_low, sda_s, sda_low);

  -- [walk
  process (clk)
  begin
    if rising_edge(clk) then
      start  <= '0';
      valid  <= '0';
      failed <= '0';
      pause  <= start;                      -- busy needs a clock to rise
      if active = '0' then
        if go = '1' then
          active <= '1';
          start  <= '1';
          bad    <= '0';
          step   <= 0 when sda_s = '0' else 2;
        end if;
      elsif start = '0' and pause = '0' and busy = '0' then
        if step = 7 then
          upper <= rx;
        elsif step = 8 then
          value <= signed(upper & rx(7 downto 4));
        end if;
        if step = 9 or stuck = '1' or lost = '1' then      -- the end
          active <= '0';
          valid  <= not (bad or stuck or lost);
          failed <= bad or stuck or lost;
        else
          start <= '1';
          step  <= step + 1;
          if SCRIPT(step).what = "10" and nack = '1' then
            bad  <= '1';                                -- nobody there
            step <= 9;
          end if;
        end if;
      end if;
      if rst = '1' then
        active <= '0';
      end if;
    end if;
  end process;
  -- ]walk
end architecture;
