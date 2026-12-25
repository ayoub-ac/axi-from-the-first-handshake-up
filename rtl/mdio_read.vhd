library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Reads one register of a PHY again and again over MDC and MDIO
entity mdio_read is
  generic (PHY  : natural range 0 to 31 := 1;
           REG  : natural range 0 to 31 := 16;          -- DP83848: PHYSTS
           HALF : positive := 32);                       -- clocks
  port (clk, rst  : in  std_logic;
        value     : out std_logic_vector(15 downto 0) := (others => '0');
        valid     : out std_logic := '0';                -- one clock
        mdc       : out std_logic := '0';
        mdio_i    : in  std_logic;
        mdio_o    : out std_logic := '1';
        mdio_t    : out std_logic := '1');               -- 1: listen
end entity;

architecture rtl of mdio_read is
  -- [frame
  -- [question
  constant QUESTION : std_logic_vector(0 to 45) :=
    x"FFFFFFFF" & "01" & "10"                    -- 32 ones, start, read
    & std_logic_vector(to_unsigned(PHY, 5))
    & std_logic_vector(to_unsigned(REG, 5));
  -- ]question
  signal k     : natural range 0 to 63 := 0;     -- 46, 47: turn around
  signal wait_n : natural range 0 to HALF - 1 := 0;
  signal shift : std_logic_vector(15 downto 0) := (others => '0');
begin
  process (clk)
  begin
    if rising_edge(clk) then
      valid  <= '0';
      wait_n <= wait_n + 1 when wait_n /= HALF - 1 else 0;
      if wait_n = HALF - 1 then
        mdc <= not mdc;
        if mdc = '0' then                        -- rises: the PHY looks
          shift <= shift(14 downto 0) & mdio_i;
        else                                     -- falls: the next bit
          k      <= k + 1 when k /= 63 else 0;
          mdio_t <= '0' when k < 45 or k = 63 else '1';
          mdio_o <= QUESTION(k + 1) when k < 45 else '1';
          if k = 63 then
            value <= shift;
            valid <= '1';
          end if;
        end if;
      end if;
      if rst = '1' then
        k <= 0;
      end if;
    end if;
  end process;
  -- ]frame
end architecture;
