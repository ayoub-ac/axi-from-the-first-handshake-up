# The recorder on the Arty Z7-20: converters on the connector JA,
# thermometer on the I2C pins of the shield connector
set_property PACKAGE_PIN Y18 [get_ports cs_n]
set_property PACKAGE_PIN Y19 [get_ports {sdata[0]}]
set_property PACKAGE_PIN Y16 [get_ports {sdata[1]}]
set_property PACKAGE_PIN Y17 [get_ports sclk]
set_property PACKAGE_PIN P16 [get_ports iic_scl_io]
set_property PACKAGE_PIN P15 [get_ports iic_sda_io]
set_property IOSTANDARD LVCMOS33 \
  [get_ports {cs_n sclk sdata[*] iic_scl_io iic_sda_io}]
set_property PULLUP true [get_ports {iic_scl_io iic_sda_io}]
set_property IOB TRUE [get_ports {cs_n sclk sdata[*]}]
set_false_path -to   [get_ports {cs_n sclk iic_scl_io iic_sda_io}]
set_false_path -from [get_ports {sdata[*] iic_scl_io iic_sda_io}]
