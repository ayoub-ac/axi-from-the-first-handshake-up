# z7_amd.tcl - the DMA of the catalog in a block design for the Arty Z7-20, with a FIFO that connects its two streams
# (WSL, from the folder of the volume)  bash tools/viv.sh tools/z7_amd.tcl [interconnect]     the second form takes the older AXI Interconnect
set book $::env(BOOK)
set_param general.maxThreads 2
set_param board.repoPaths [list $book/build/tmp/boards]
create_project -part xc7z020clg400-1 z7 z7
set_property board_part digilentinc.com:arty-z7-20:part0:1.1 [current_project]
set_property target_language VHDL [current_project]
create_bd_design sys
create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7 ps
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
  -config {make_external "FIXED_IO, DDR" apply_board_preset "1"} \
  [get_bd_cells ps]
set_property -dict {CONFIG.PCW_USE_S_AXI_HP0 1 \
  CONFIG.PCW_S_AXI_HP0_DATA_WIDTH 32 \
  CONFIG.PCW_USE_FABRIC_INTERRUPT 1 CONFIG.PCW_IRQ_F2P_INTR 1} \
  [get_bd_cells ps]

# [cells
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma dma
set_property -dict {CONFIG.c_include_sg 1 \
  CONFIG.c_sg_include_stscntrl_strm 0 \
  CONFIG.c_sg_length_width 16} [get_bd_cells dma]
create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect sc
set_property -dict {CONFIG.NUM_SI 3 CONFIG.NUM_MI 1} \
  [get_bd_cells sc]
create_bd_cell -type ip -vlnv xilinx.com:ip:axis_data_fifo fifo
create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat irqs
# ]cells

# [wires
apply_bd_automation -rule xilinx.com:bd_rule:axi4 \
  -config {Master /ps/M_AXI_GP0 Clk /ps/FCLK_CLK0} \
  [get_bd_intf_pins dma/S_AXI_LITE]
foreach {i m} {00 SG 01 MM2S 02 S2MM} {
  connect_bd_intf_net [get_bd_intf_pins dma/M_AXI_$m] \
    [get_bd_intf_pins sc/S${i}_AXI]
}
connect_bd_intf_net [get_bd_intf_pins sc/M00_AXI] \
  [get_bd_intf_pins ps/S_AXI_HP0]
connect_bd_intf_net [get_bd_intf_pins dma/M_AXIS_MM2S] \
  [get_bd_intf_pins fifo/S_AXIS]
connect_bd_intf_net [get_bd_intf_pins fifo/M_AXIS] \
  [get_bd_intf_pins dma/S_AXIS_S2MM]
connect_bd_net [get_bd_pins dma/mm2s_introut] [get_bd_pins irqs/In0]
connect_bd_net [get_bd_pins dma/s2mm_introut] [get_bd_pins irqs/In1]
connect_bd_net [get_bd_pins irqs/dout] [get_bd_pins ps/IRQ_F2P]
# ]wires

# [rest
connect_bd_net [get_bd_pins ps/FCLK_CLK0] \
  [get_bd_pins -quiet {dma/m_axi_sg_aclk dma/m_axi_mm2s_aclk
    dma/m_axi_s2mm_aclk sc/aclk fifo/s_axis_aclk
    ps/S_AXI_HP0_ACLK}]
connect_bd_net [get_bd_pins -of [get_bd_nets -of \
    [get_bd_pins dma/axi_resetn]] -filter {DIR == O}] \
  [get_bd_pins {sc/aresetn fifo/s_axis_aresetn}]
assign_bd_address
set_property -dict {offset 0x43C00000 range 64K} \
  [get_bd_addr_segs ps/Data/SEG_dma*]
validate_bd_design
# ]rest
if {$argv eq "interconnect"} {
  delete_bd_objs [get_bd_cells sc]
  create_bd_cell -type ip -vlnv xilinx.com:ip:axi_interconnect ic
  set_property -dict {CONFIG.NUM_SI 3 CONFIG.NUM_MI 1} [get_bd_cells ic]
  foreach {i m} {00 SG 01 MM2S 02 S2MM} {
    connect_bd_intf_net [get_bd_intf_pins dma/M_AXI_$m] [get_bd_intf_pins ic/S${i}_AXI]
  }
  connect_bd_intf_net [get_bd_intf_pins ic/M00_AXI] [get_bd_intf_pins ps/S_AXI_HP0]
  connect_bd_net [get_bd_pins ps/FCLK_CLK0] [get_bd_pins -of [get_bd_cells ic] -filter {NAME =~ *ACLK}]
  connect_bd_net [get_bd_pins dma/axi_resetn] [get_bd_pins -of [get_bd_cells ic] -filter {NAME =~ *ARESETN}]
  assign_bd_address
  validate_bd_design
}
save_bd_design
make_wrapper -files [get_files sys.bd] -top -import
set_property top sys_wrapper [current_fileset]
generate_target all [get_files sys.bd]
puts "@@ cells: [get_bd_cells -hierarchical]"
foreach s [get_bd_addr_segs -hierarchical] {catch {puts "@@ seg $s [get_property OFFSET $s] [get_property RANGE $s]"}}
launch_runs impl_1 -jobs 2
wait_on_run impl_1
open_run impl_1
puts "@@ WNS [get_property SLACK [get_timing_paths]] WHS [get_property SLACK [get_timing_paths -hold]]"
foreach line [split [report_utilization -hierarchical -hierarchical_depth 4 -return_string] \n] {
  if {[string match "|*" $line]} {puts "@@ use $line"}
}
