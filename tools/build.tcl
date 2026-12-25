# build.tcl top part xdc file.vhd ... - synthesis, placement, routing; numbers as lines "@@ key value"
set book $env(BOOK)
lassign $argv top part xdc
foreach f [lrange $argv 3 end] {read_vhdl -vhdl2008 $book/rtl/$f}
read_xdc $book/rtl/$xdc
set_param general.maxThreads 4
synth_design -top $top -part $part
opt_design
place_design
phys_opt_design
route_design
proc worst {type} {
  set p [get_timing_paths -delay_type $type -max_paths 1]
  return "[get_property SLACK $p] [get_property STARTPOINT_PIN $p] [get_property ENDPOINT_PIN $p]"
}
puts "@@ wns [worst max]"
puts "@@ whs [worst min]"
foreach c [get_clocks] {
  foreach t {max min} {
    set p [get_timing_paths -delay_type $t -max_paths 1 -group $c]
    if {[llength $p]} {puts "@@ slack_${t}_$c [get_property SLACK $p]"}
  }
}
foreach {name port} {tx eth_txd* rx eth_rxd*} {
  if {![llength [get_ports -quiet $port]]} continue
  foreach t {max min} {
    set p [expr {$name eq "tx" ? [get_timing_paths -delay_type $t -to [get_ports $port]] : [get_timing_paths -delay_type $t -from [get_ports $port]]}]
    puts "@@ mii_${name}_$t [get_property SLACK $p]"
  }
}
foreach line [split [report_utilization -hierarchical -hierarchical_depth 4 -return_string] \n] {
  if {[string match "|*" $line]} {puts "@@ use $line"}
}
foreach line [split [report_cdc -return_string] \n] {if {[regexp {^(CDC|Severity|Critical|Warning|Info)|tx_clk|rx_clk} $line]} {puts "@@ cdc $line"}}
report_methodology -file $book/build/tmp/log/$top.method.txt
puts "@@ methodology [llength [get_methodology_violations]]"
puts "@@ checks [regexp -all {\(1[0-9]*\)|register/latch pins with no clock} [check_timing -return_string]]"
if {[llength [get_ports -quiet ja_sclk]]} {
  foreach p {ja_cs_n ja_sclk} {
    set r [report_timing -to [get_ports $p] -no_header -return_string -delay_type max]
    puts "@@ out_$p [lindex [regexp -inline {arrival time *(-?[0-9.]+)} $r] 1]"
  }
}
report_timing_summary -file $book/build/tmp/log/$top.timing.txt
report_cdc -details -file $book/build/tmp/log/$top.cdc.txt
write_checkpoint -force $book/build/tmp/$top.dcp
if {[catch {write_bitstream -force $book/build/tmp/$top.bit} e]} {puts "@@ bit $e"} else {puts "@@ bit written"}
