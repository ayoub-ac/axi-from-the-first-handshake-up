library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- The recorder on the Arty A7-35: converters on the connector JA,
-- thermometer on the I2C pins of the shield connector, Ethernet
entity recorder_a7 is
  generic (START      : positive := 24;        -- reset: 2**START clocks
           TEMP_EVERY : positive := 10_000_000);
  port (clk           : in    std_logic;                  -- 100 MHz
        led           : out   std_logic_vector(3 downto 0);
        ja_cs_n       : out   std_logic := '1';
        ja_sclk       : out   std_logic := '1';
        ja_sdata      : in    std_logic_vector(1 downto 0);
        scl, sda      : inout std_logic;
        scl_pup       : out   std_logic;                 -- the resistors
        sda_pup       : out   std_logic;                 -- of the board
        eth_ref_clk   : out   std_logic := '0';          -- 25 MHz
        eth_rstn      : out   std_logic := '0';
        eth_mdc       : out   std_logic;
        eth_mdio      : inout std_logic;
        eth_tx_clk    : in    std_logic;
        eth_txd       : out   std_logic_vector(3 downto 0);
        eth_tx_en     : out   std_logic;
        eth_rx_clk    : in    std_logic;
        eth_rxd       : in    std_logic_vector(3 downto 0);
        eth_rx_dv     : in    std_logic;
        eth_rxerr     : in    std_logic);
end entity;

architecture rtl of recorder_a7 is
  signal ticks    : unsigned(START - 1 downto 0) := (others => '0');
  signal rst      : std_logic := '1';
  signal scl_low, sda_low, scl_s, sda_s : std_logic;
  signal running, losing : std_logic;
  signal status   : std_logic_vector(15 downto 0);
  signal mdio_i, mdio_o, mdio_t : std_logic;
  signal rx_data, tx_data : std_logic_vector(7 downto 0);
  signal rx_last, rx_valid, rx_ready : std_logic;
  signal tx_last, tx_valid, tx_ready : std_logic;
begin
  -- [start
  -- 168 ms: the PHY needs 167 ms after power-up (DP83848J, T2.1.1)
  process (clk)
  begin
    if rising_edge(clk) then
      ticks       <= ticks + 1;
      eth_ref_clk <= ticks(1);                            -- 100 MHz / 4
      if ticks = 2 ** START - 1 then
        rst <= '0';
      end if;
      eth_rstn <= ticks(START - 1) or not rst;
    end if;
  end process;
  -- ]start

  -- [open
  -- an I2C pin is either low or open; the resistor makes the 1
  scl     <= '0' when scl_low = '1' else 'Z';
  sda     <= '0' when sda_low = '1' else 'Z';
  scl_pup <= '1';
  sda_pup <= '1';
  -- ]open
  scl_s <= to_x01(scl);
  sda_s <= to_x01(sda);

  core : entity work.recorder_net
    generic map (TEMP_EVERY => TEMP_EVERY)
    port map (clk, rst, ja_cs_n, ja_sclk, ja_sdata, scl_s, sda_s,
              scl_low, sda_low, running, losing,
              rx_data, rx_last, rx_valid, rx_ready,
              tx_data, tx_last, tx_valid, tx_ready);

  mac : entity work.eth_mac
    port map (clk, rst, tx_data, tx_last, tx_valid, tx_ready,
              rx_data, rx_last, rx_valid, rx_ready, open,
              eth_tx_clk, eth_txd, eth_tx_en,
              eth_rx_clk, eth_rxd, eth_rx_dv, eth_rxerr);

  sync_m : entity work.sync_bit port map (clk, eth_mdio, mdio_i);
  management : entity work.mdio_read
    port map (clk, rst, status, open, eth_mdc, mdio_i, mdio_o, mdio_t);
  eth_mdio <= 'Z' when mdio_t = '1' else mdio_o;

  led(0) <= status(0);                         -- there is a link
  led(1) <= status(2) and not status(1);       -- 100 Mbit/s, full duplex
  led(2) <= running;
  led(3) <= losing;
end architecture;
