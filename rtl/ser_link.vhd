library ieee;
use ieee.std_logic_1164.all;
library unisim;
use unisim.vcomponents.all;

-- Eight bits for each clock over one wire: serializer and deserializer
-- of the pins, and the search for the border of the words. While
-- train = '1' the sender repeats the training word.
entity ser_link is
  port (clk, fast : in  std_logic;                 -- fast: four times clk
        rst       : in  std_logic;
        train     : in  std_logic;
        tx        : in  std_logic_vector(7 downto 0);
        wire_o    : out std_logic;
        wire_i    : in  std_logic;
        rx        : out std_logic_vector(7 downto 0);
        locked    : out std_logic);
end entity;

architecture rtl of ser_link is
  constant TRAINING : std_logic_vector(7 downto 0) := x"2C";
  signal t, q : std_logic_vector(7 downto 0) := x"00";
  signal slip, fast_n : std_logic;
begin
  fast_n <= not fast;
  t      <= TRAINING when train = '1' else tx;

  -- [send
  -- D1 leaves first: the highest bit of the word
  sender : OSERDESE2
    generic map (DATA_RATE_OQ => "DDR", DATA_RATE_TQ => "SDR",
                 DATA_WIDTH => 8, TRISTATE_WIDTH => 1)
    port map (CLK => fast, CLKDIV => clk, RST => rst, OCE => '1',
              D1 => t(7), D2 => t(6), D3 => t(5), D4 => t(4),
              D5 => t(3), D6 => t(2), D7 => t(1), D8 => t(0),
              OQ => wire_o, T1 => '0', T2 => '0', T3 => '0', T4 => '0',
              TCE => '0', TBYTEIN => '0', SHIFTIN1 => '0',
              SHIFTIN2 => '0');
  -- ]send

  -- [take
  -- Q8 is the bit that came first
  taker : ISERDESE2
    generic map (DATA_RATE => "DDR", DATA_WIDTH => 8, IOBDELAY => "NONE",
                 INTERFACE_TYPE => "NETWORKING", NUM_CE => 1)
    port map (CLK => fast, CLKB => fast_n, CLKDIV => clk, RST => rst,
              CE1 => '1', CE2 => '1', D => wire_i, BITSLIP => slip,
              Q8 => q(7), Q7 => q(6), Q6 => q(5), Q5 => q(4),
              Q4 => q(3), Q3 => q(2), Q2 => q(1), Q1 => q(0),
              DDLY => '0', OFB => '0', OCLK => '0', OCLKB => '0',
              CLKDIVP => '0', DYNCLKDIVSEL => '0', DYNCLKSEL => '0',
              SHIFTIN1 => '0', SHIFTIN2 => '0');
  -- ]take

  search : entity work.word_find
    generic map (TRAINING => TRAINING)
    port map (clk, rst, q, slip, locked);
  rx <= q;
end architecture;
