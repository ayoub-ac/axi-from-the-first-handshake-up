library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Every FRAME-th word on the wire is the training word. The block finds
-- its place, and it notices when the border is lost (Exercise 21.6)
entity word_watch is
  generic (TRAINING : std_logic_vector(7 downto 0) := x"2C";
           FRAME    : positive := 256);
  port (clk, rst : in  std_logic;
        word     : in  std_logic_vector(7 downto 0);
        good     : out std_logic := '0';
        n        : out natural range 0 to FRAME - 1 := 0);
end entity;

architecture rtl of word_watch is
  signal trust : natural range 0 to 6 := 0;       -- from 3 on: good
begin
  -- [body
  good <= '1' when trust >= 3 else '0';

  process (clk)
  begin
    if rising_edge(clk) then
      n <= n + 1 when n /= FRAME - 1 else 0;
      if n = 0 then                          -- the place of the word
        if word = TRAINING then
          trust <= 6 when trust >= 2 else trust + 1;
        elsif trust > 4 then
          trust <= trust - 1;                -- the first two mistakes
        else
          trust <= 0;                        -- not here: search
          n     <= 0;
        end if;
      end if;
      if rst = '1' then
        trust <= 0;
        n     <= 0;
      end if;
    end if;
  end process;
  -- ]body
end architecture;
