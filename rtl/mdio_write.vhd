library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Writes one register of a PHY over MDC and MDIO
entity mdio_write is
  generic (PHY  : natural range 0 to 31 := 1;
           HALF : positive := 32);                       -- clocks
  port (clk, rst : in  std_logic;
        go       : in  std_logic;                        -- one clock
        reg      : in  unsigned(4 downto 0);
        value    : in  std_logic_vector(15 downto 0);
        busy     : out std_logic := '0';
        mdc      : out std_logic := '0';
        mdio_o   : out std_logic;
        mdio_t   : out std_logic);                       -- 1: listen
end entity;

architecture rtl of mdio_write is
  -- [body
  signal line_o : std_logic_vector(63 downto 0) := (others => '1');
  signal left   : natural range 0 to 64 := 0;           -- bits to send
  signal wait_n : natural range 0 to HALF - 1 := 0;
begin
  mdio_o <= line_o(63);
  mdio_t <= not busy;
  busy   <= '1' when left /= 0 else '0';

  process (clk)
  begin
    if rising_edge(clk) then
      if left = 0 then
        mdc    <= '0';
        wait_n <= 0;
        if go = '1' then
          line_o <= x"FFFFFFFF" & "01" & "01"      -- start, write
                    & std_logic_vector(to_unsigned(PHY, 5))
                    & std_logic_vector(reg) & "10" & value;
          left   <= 64;
        end if;
      elsif wait_n /= HALF - 1 then
        wait_n <= wait_n + 1;
      else
        wait_n <= 0;
        mdc    <= not mdc;
        if mdc = '1' then                          -- falls: the next bit
          line_o <= line_o(62 downto 0) & '1';
          left   <= left - 1;
        end if;
      end if;
      if rst = '1' then
        left <= 0;
      end if;
    end if;
  end process;
  -- ]body
end architecture;
