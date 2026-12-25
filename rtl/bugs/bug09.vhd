library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Reads a converter with 16 bits: four zeros, then 12 bits, the highest
-- one first. The converter changes its bit after each falling edge.
entity bug09 is
  port (clk, rst : in  std_logic;
        start    : in  std_logic;
        cs_n     : out std_logic := '1';
        sclk     : out std_logic := '1';
        sdata    : in  std_logic;
        value    : out unsigned(15 downto 0) := (others => '0');
        valid    : out std_logic := '0');
end entity;

architecture rtl of bug09 is
  signal phase : unsigned(1 downto 0) := "00";
  signal bits  : natural range 0 to 16 := 0;
  signal shift : std_logic_vector(15 downto 0) := (others => '0');
begin
  process (clk)
  begin
    if rising_edge(clk) then
      valid <= '0';
      -- [bits
      if bits = 0 then
        cs_n <= '1';
        if start = '1' then
          cs_n  <= '0';                       -- the first bit appears
          bits  <= 16;
          phase <= "00";
        end if;
      else
        phase <= phase + 1;
        case phase is
          when "01" =>                                        --! good
            shift <= shift(14 downto 0) & sdata;              --! good
            sclk  <= '0';                     -- the next bit --! good
          when "01" => sclk <= '0';           -- the next bit --! bad
          when "11" =>
            shift <= shift(14 downto 0) & sdata;              --! bad
            sclk  <= '1';
            bits  <= bits - 1;
          when others => null;
        end case;
      end if;
      -- ]bits
      if bits = 1 and phase = "11" then
        valid <= '1';
      end if;
      if rst = '1' then
        bits <= 0;
      end if;
    end if;
  end process;
  value <= unsigned(shift);
end architecture;
