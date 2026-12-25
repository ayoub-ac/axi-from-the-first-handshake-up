# z7.tcl - the complete system for the Arty Z7-20: processing system, interconnect and the recorder with its DMA
# (WSL, from the folder of the volume)  bash tools/viv.sh tools/z7.tcl file.vhd ...
set book $::env(BOOK)
set_param general.maxThreads 2
set_param board.repoPaths [list $book/build/tmp/boards]
create_project -part xc7z020clg400-1 z7 z7
set_property board_part digilentinc.com:arty-z7-20:part0:1.1 [current_project]
set_property target_language VHDL [current_project]
foreach f $argv { add_files -norecurse $book/rtl/$f }
set_property file_type {VHDL 2008} [get_files -filter {NAME !~ *recorder_z7.vhd} *.vhd]
add_files -fileset constrs_1 -norecurse $book/rtl/recorder_z7.xdc

# [design
create_bd_design sys
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7 ps
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
  -config {make_external "FIXED_IO, DDR" apply_board_preset "1"} \
  [get_bd_cells ps]
set_property -dict {CONFIG.PCW_USE_S_AXI_HP0 1 \
  CONFIG.PCW_S_AXI_HP0_DATA_WIDTH 32 \
  CONFIG.PCW_USE_FABRIC_INTERRUPT 1 CONFIG.PCW_IRQ_F2P_INTR 1} \
  [get_bd_cells ps]
create_bd_cell -type module -reference recorder_z7 pl
set_property CONFIG.AHEAD true [get_bd_cells pl]
apply_bd_automation -rule xilinx.com:bd_rule:axi4 \
  -config {Master /ps/M_AXI_GP0 Clk /ps/FCLK_CLK0} \
  [get_bd_intf_pins pl/s_axi]
apply_bd_automation -rule xilinx.com:bd_rule:axi4 \
  -config {Master /pl/m_axi Clk /ps/FCLK_CLK0} \
  [get_bd_intf_pins ps/S_AXI_HP0]
connect_bd_net [get_bd_pins pl/irq] [get_bd_pins ps/IRQ_F2P]
foreach p {cs_n sclk sdata} {
  make_bd_pins_external -name $p [get_bd_pins pl/$p]
}
make_bd_intf_pins_external -name iic [get_bd_intf_pins pl/iic]
set_property -dict {offset 0x43C00000 range 64K} \
  [get_bd_addr_segs ps/Data/SEG_pl*]
validate_bd_design
# ]design
save_bd_design
make_wrapper -files [get_files sys.bd] -top -import
set_property top sys_wrapper [current_fileset]
generate_target all [get_files sys.bd]
set out $book/build/tmp/log
puts "@@ cells: [get_bd_cells -hierarchical]"
launch_runs impl_1 -to_step write_bitstream -jobs 2
wait_on_run impl_1
open_run impl_1
report_timing_summary -file $out/z7.timing.txt
report_utilization -hierarchical -file $out/z7.use.txt
report_cdc -details -file $out/z7.cdc.txt
report_methodology -file $out/z7.method.txt
puts "@@ WNS [get_property SLACK [get_timing_paths]] WHS [get_property SLACK [get_timing_paths -hold]] [get_property STARTPOINT_PIN [get_timing_paths]] [get_property ENDPOINT_PIN [get_timing_paths]]"
foreach line [split [report_utilization -hierarchical -hierarchical_depth 6 -return_string] \n] {
  if {[string match "|*" $line]} {puts "@@ use $line"}
}
write_hw_platform -fixed -force -include_bit $book/build/tmp/recorder_z7.xsa
