library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- mdio_write with the wire from the PHY that the model wants to see
entity mdio_flat is
  port (clk, rst, go   : in  std_logic;
        reg            : in  unsigned(4 downto 0);
        value          : in  std_logic_vector(15 downto 0);
        mdio_i         : in  std_logic;
        busy, mdc      : out std_logic;
        mdio_o, mdio_t : out std_logic);
end entity;

architecture tb of mdio_flat is
begin
  dut : entity work.mdio_write
    port map (clk, rst, go, reg, value, busy, mdc, mdio_o, mdio_t);
end architecture;
