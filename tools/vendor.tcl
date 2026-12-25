# vendor.tcl - the AXI DMA of AMD as an IP, alone: size for the Arty Z7, and a netlist that the laboratory can simulate
# (WSL)  bash tools/viv.sh tools/vendor.tcl            the mode with descriptors
#        bash tools/viv.sh tools/vendor.tcl simple     only registers: the size, no netlist
set book $::env(BOOK)
set_param general.maxThreads 2
create_project -part xc7z020clg400-1 v v
# [ip
create_ip -vlnv xilinx.com:ip:axi_dma -module_name amd_dma
set_property -dict {
  CONFIG.c_include_sg {1} CONFIG.c_sg_include_stscntrl_strm {0}
  CONFIG.c_sg_length_width {16} CONFIG.c_num_mm2s_channels {1}
  CONFIG.c_m_axi_mm2s_data_width {32}
  CONFIG.c_m_axis_mm2s_tdata_width {32}
  CONFIG.c_m_axi_s2mm_data_width {32}
  CONFIG.c_mm2s_burst_size {16} CONFIG.c_s2mm_burst_size {16}
} [get_ips amd_dma]
# ]ip
if {$argv eq "simple"} {set_property CONFIG.c_include_sg 0 [get_ips amd_dma]}
generate_target synthesis [get_ips amd_dma]
set_property generate_synth_checkpoint false [get_files amd_dma.xci]
synth_design -top amd_dma -part xc7z020clg400-1 -mode out_of_context
foreach line [split [report_utilization -hierarchical -hierarchical_depth 3 -return_string] \n] {
  if {[string match "|*" $line]} {puts "@@ use $line"}
}
set kinds {}
foreach c [get_cells -hierarchical -filter IS_PRIMITIVE] {dict incr kinds [get_property REF_NAME $c]}
puts "@@ cells $kinds"
if {$argv eq "simple"} {return}
file mkdir $book/build/tmp/vendor
write_verilog -force -mode funcsim $book/build/tmp/vendor/amd_dma.v
foreach p [get_ports] {puts "@@ port [get_property DIRECTION $p] $p"}
