# ddr_rx on the connector JD of the Arty A7-35: pclk on a pin that can
# carry a clock
create_clock -name clk -period 10.000 [get_ports clk]
# [in
# a bit begins 5 ns before an edge of pclk and ends 5 ns after it; all
# wires together may be wrong by 0.8 ns
create_clock -name pclk -period 20.000 [get_ports pclk]
set wires [get_ports {frame d[*]}]
set_input_delay -clock pclk -max 5.8 $wires
set_input_delay -clock pclk -min 4.2 $wires
set_input_delay -clock pclk -max 5.8 $wires -clock_fall -add_delay
set_input_delay -clock pclk -min 4.2 $wires -clock_fall -add_delay
# ]in
# [cross
set_max_delay -datapath_only 10.0 \
  -from [get_clocks pclk] -to [get_clocks clk]
set_max_delay -datapath_only 10.0 \
  -from [get_clocks clk] -to [get_clocks pclk]
# ]cross
set_property PACKAGE_PIN F4 [get_ports pclk]
set_property PACKAGE_PIN F3 [get_ports frame]
set_property PACKAGE_PIN E2 [get_ports {d[0]}]
set_property PACKAGE_PIN D2 [get_ports {d[1]}]
set_property PACKAGE_PIN H2 [get_ports {d[2]}]
set_property PACKAGE_PIN G2 [get_ports {d[3]}]
set_property PACKAGE_PIN E3 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports *]
