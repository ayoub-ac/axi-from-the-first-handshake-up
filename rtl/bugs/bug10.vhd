library ieee;
use ieee.std_logic_1164.all;
use work.crc_pkg.all;

-- Checks a packet: the last two bytes are its CRC
entity bug10 is
  port (clk, rst : in  std_logic;
        data     : in  std_logic_vector(7 downto 0);
        last     : in  std_logic;
        valid    : in  std_logic;
        good     : out std_logic := '0';                  -- one clock
        bad      : out std_logic := '0');                 -- one clock
end entity;

architecture rtl of bug10 is
  -- [check
  constant START : std_logic_vector(15 downto 0) := x"0000";  --! bad
  constant START : std_logic_vector(15 downto 0) := x"FFFF";  --! good
  signal crc : std_logic_vector(15 downto 0) := START;
begin
  process (clk)
    variable c : std_logic_vector(15 downto 0);
  begin
    if rising_edge(clk) then
      good <= '0';
      bad  <= '0';
      if valid = '1' then
        c   := crc16(crc, data);
        crc <= c;
        if last = '1' then
          good <= '1' when c = x"0000" else '0';
          bad  <= '0' when c = x"0000" else '1';
          crc  <= START;
        end if;
      end if;
    end if;
  end process;
  -- ]check
end architecture;
