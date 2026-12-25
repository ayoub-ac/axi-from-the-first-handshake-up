library ieee;
use ieee.std_logic_1164.all;

-- The complete Arty A7 design for a test, with the resistors at the
-- wires that both sides can pull down. The reset needs 2.6 us here.
entity whole_a7 is
  port (clk          : in  std_logic;
        led          : out std_logic_vector(3 downto 0);
        cs_n, sclk   : out std_logic;
        sdata        : in  std_logic_vector(1 downto 0);
        scl_i, sda_i : in  std_logic;
        eth_rstn     : out std_logic;
        eth_ref_clk  : out std_logic;
        mdc          : out std_logic;
        mdio_i       : in  std_logic;
        tx_clk       : in  std_logic;
        txd          : out std_logic_vector(3 downto 0);
        tx_en        : out std_logic;
        rx_clk       : in  std_logic;
        rxd          : in  std_logic_vector(3 downto 0);
        rx_dv, rx_er : in  std_logic);
end entity;

architecture tb of whole_a7 is
  signal scl, sda, mdio : std_logic;
begin
  scl  <= '0' when scl_i = '0' else 'H';
  sda  <= '0' when sda_i = '0' else 'H';
  mdio <= '0' when mdio_i = '0' else 'H';

  board : entity work.recorder_a7
    generic map (START => 8, TEMP_EVERY => 20000)
    port map (clk, led, cs_n, sclk, sdata, scl, sda, open, open,
              eth_ref_clk, eth_rstn, mdc, mdio, tx_clk, txd, tx_en,
              rx_clk, rxd, rx_dv, rx_er);
end architecture;
