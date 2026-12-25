# The recorder on the Arty A7-35 (pins: Digilent, Arty-A7-35-Master.xdc)
# [clocks
create_clock -name clk    -period 10.000 [get_ports clk]
create_clock -name tx_clk -period 40.000 [get_ports eth_tx_clk]
create_clock -name rx_clk -period 40.000 [get_ports eth_rx_clk]
# ]clocks

# [mii
# DP83848J: T2.4.2 setup 10 ns, T2.4.3 hold 0 ns, T2.5.2 delay 10 to 30 ns
set_output_delay -clock tx_clk -max 10.0 \
  [get_ports {eth_txd[*] eth_tx_en}]
set_output_delay -clock tx_clk -min  0.0 \
  [get_ports {eth_txd[*] eth_tx_en}]
set_input_delay -clock rx_clk -max 30.0 \
  [get_ports {eth_rxd[*] eth_rx_dv eth_rxerr}]
set_input_delay -clock rx_clk -min 10.0 \
  [get_ports {eth_rxd[*] eth_rx_dv eth_rxerr}]
# ]mii

# [cross
# Gray codes and words of the FIFOs: at most one clock of 100 MHz
set_max_delay -datapath_only 10.0 \
  -from [get_clocks clk] -to [get_clocks {tx_clk rx_clk}]
set_max_delay -datapath_only 10.0 \
  -from [get_clocks {tx_clk rx_clk}] -to [get_clocks clk]
# ]cross

# [slow
# SPI: the flip-flops sit in the pins, Chapter 18 calculates the rest
set_property IOB TRUE [get_ports {ja_cs_n ja_sclk ja_sdata[*]}]
set_false_path -to   [get_ports {ja_cs_n ja_sclk}]
set_false_path -from [get_ports {ja_sdata[*]}]
# wires without a clock of their own, or much slower than ours
set_false_path -to   [get_ports {led[*] scl sda scl_pup sda_pup}]
set_false_path -from [get_ports {scl sda eth_mdio}]
set_false_path -to   [get_ports {eth_rstn eth_ref_clk eth_mdc eth_mdio}]
# ]slow

# [pins
set_property PACKAGE_PIN E3  [get_ports clk]
set_property PACKAGE_PIN H5  [get_ports {led[0]}]
set_property PACKAGE_PIN J5  [get_ports {led[1]}]
set_property PACKAGE_PIN T9  [get_ports {led[2]}]
set_property PACKAGE_PIN T10 [get_ports {led[3]}]
set_property PACKAGE_PIN G13 [get_ports ja_cs_n]
set_property PACKAGE_PIN B11 [get_ports {ja_sdata[0]}]
set_property PACKAGE_PIN A11 [get_ports {ja_sdata[1]}]
set_property PACKAGE_PIN D12 [get_ports ja_sclk]
set_property PACKAGE_PIN L18 [get_ports scl]
set_property PACKAGE_PIN M18 [get_ports sda]
set_property PACKAGE_PIN A14 [get_ports scl_pup]
set_property PACKAGE_PIN A13 [get_ports sda_pup]
set_property PACKAGE_PIN G18 [get_ports eth_ref_clk]
set_property PACKAGE_PIN C16 [get_ports eth_rstn]
set_property PACKAGE_PIN F16 [get_ports eth_mdc]
set_property PACKAGE_PIN K13 [get_ports eth_mdio]
set_property PACKAGE_PIN H16 [get_ports eth_tx_clk]
set_property PACKAGE_PIN H15 [get_ports eth_tx_en]
set_property PACKAGE_PIN H14 [get_ports {eth_txd[0]}]
set_property PACKAGE_PIN J14 [get_ports {eth_txd[1]}]
set_property PACKAGE_PIN J13 [get_ports {eth_txd[2]}]
set_property PACKAGE_PIN H17 [get_ports {eth_txd[3]}]
set_property PACKAGE_PIN F15 [get_ports eth_rx_clk]
set_property PACKAGE_PIN G16 [get_ports eth_rx_dv]
set_property PACKAGE_PIN C17 [get_ports eth_rxerr]
set_property PACKAGE_PIN D18 [get_ports {eth_rxd[0]}]
set_property PACKAGE_PIN E17 [get_ports {eth_rxd[1]}]
set_property PACKAGE_PIN E18 [get_ports {eth_rxd[2]}]
set_property PACKAGE_PIN G17 [get_ports {eth_rxd[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports *]
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
# ]pins
