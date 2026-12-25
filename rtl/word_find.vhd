library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Finds the border of the words behind a deserializer: as long as the
-- training word is not there, it asks for a shift by one bit.
entity word_find is
  generic (TRAINING : std_logic_vector(7 downto 0) := x"2C";
           GOOD     : positive := 64;            -- words until we believe
           SETTLE   : positive := 4);             -- words after a shift
  port (clk, rst : in  std_logic;
        word     : in  std_logic_vector(7 downto 0);
        slip     : out std_logic := '0';                  -- one clock
        locked   : out std_logic := '0');
end entity;

architecture rtl of word_find is
  signal seen : natural range 0 to GOOD := 0;
  signal rest : natural range 0 to SETTLE := SETTLE;
begin
  -- [body
  process (clk)
  begin
    if rising_edge(clk) then
      slip <= '0';
      if rest /= 0 then
        rest <= rest - 1;
      elsif locked = '0' then
        if word /= TRAINING then
          slip <= '1';
          rest <= SETTLE;
          seen <= 0;
        elsif seen = GOOD then
          locked <= '1';
        else
          seen <= seen + 1;
        end if;
      end if;
      if rst = '1' then
        locked <= '0';
        seen   <= 0;
        rest   <= SETTLE;
      end if;
    end if;
  end process;
  -- ]body
end architecture;
