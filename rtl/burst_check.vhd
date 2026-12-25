library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Looks at an address channel of AXI4 (Exercise 6.6).
entity burst_check is
  generic (DW : positive := 32);
  port (addr    : in  std_logic_vector(11 downto 0);
        len     : in  std_logic_vector(7 downto 0);
        size    : in  std_logic_vector(2 downto 0);
        burst   : in  std_logic_vector(1 downto 0);
        valid   : in  std_logic;
        crosses : out std_logic;                    -- a 4 KB border
        illegal : out std_logic);                   -- type, length, size
end entity;

architecture rtl of burst_check is
begin
  -- [body
  process (all)
    variable s     : natural range 0 to 7;
    variable first : unsigned(15 downto 0);           -- aligned
    variable bytes : unsigned(15 downto 0);
  begin
    s     := to_integer(unsigned(size));
    first := shift_left(shift_right(resize(unsigned(addr), 16), s), s);
    bytes := shift_left(resize(unsigned(len), 16) + 1, s);
    crosses <= '0';
    illegal <= '0';
    if valid = '1' then
      if burst = "01" and first + bytes > 4096 then
        crosses <= '1';
      end if;
      if 2 ** s > DW / 8 or burst = "11"
         or (burst /= "01" and unsigned(len) > 15) then
        illegal <= '1';
      end if;
      if burst = "10" and (first /= unsigned(addr)
          or (len /= x"01" and len /= x"03" and len /= x"07"
              and len /= x"0F")) then
        illegal <= '1';
      end if;
    end if;
  end process;
  -- ]body
end architecture;
