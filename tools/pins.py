"""pins.py - what Vivado says about the pins of Chapters 18 and 21 (report_datasheet, WSL): python3 tools/pins.py -> results/facts/pins.json
The converter: the finished recorder (build/tmp/recorder_a7.dcp). The link with six wires: ddr_rx and ddr_tx alone, with their files .xdc."""
import json
import os
import re
import subprocess

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
TCL = """
proc sheet {name} {puts "@@@ $name"; puts [report_datasheet -return_string]; puts "@@@ end"}
open_checkpoint $env(BOOK)/build/tmp/recorder_a7.dcp
reset_timing
create_clock -name clk -period 10.000 [get_ports clk]
set_input_delay -clock clk 0 [get_ports {ja_sdata[*]}]
set_output_delay -clock clk 0 [get_ports {ja_sclk ja_cs_n}]
sheet adc
close_project
foreach top {ddr_rx ddr_tx} {
  foreach f {reset_sync.vhd fifo_async.vhd ddr_rx.vhd ddr_tx.vhd} {read_vhdl -vhdl2008 $env(BOOK)/rtl/$f}
  read_xdc $env(BOOK)/rtl/$top.xdc
  synth_design -top $top -part xc7a35ticsg324-1L
  opt_design; place_design; route_design
  sheet $top
  if {$top eq "ddr_rx"} {
    foreach t {max min} {
      puts "@@ $t [lindex [lsort -real [get_property SLACK [get_timing_paths -from [get_ports {frame d[*]}] -delay_type $t -max_paths 20]]] 0]"
    }
  }
  close_project
}
"""
path = os.path.join(BOOK, "build", "tmp", "pins.tcl")
open(path, "w").write(TCL)
p = subprocess.run(["bash", "tools/viv.sh", path], cwd=BOOK, capture_output=True, text=True, env={**os.environ, "TAG": "pins"})
log = open(os.path.join(BOOK, "build", "tmp", "log", "pins.log")).read()
out = {}
number = r"\s*(-?[\d.]+) \([rf]\)\s*\|\s*\w+\s*\|"
for name, sheet in re.findall(r"^@@@ (\w+)\n(.*?)^@@@ end", log, re.S | re.M):
    ports = {}
    for port, a, b in re.findall(r"^\w+\s*\|\s*([\w\[\]]+)\s*\|[^|]*\|[^|]*\|" + number + number, sheet, re.M):
        if re.match(r"ja_|d\[|frame|pclk", port):
            q = ports.setdefault(port, [float(a), float(b)])
            ports[port] = [max(q[0], float(a)), max(q[1], float(b))] if name == "ddr_rx" else q
    out[name] = ports
out["slack"] = {k: float(v) for k, v in re.findall(r"^@@ (max|min) (\S+)$", log, re.M)}
adc, rx, tx = out["adc"], out["ddr_rx"], out["ddr_tx"]
sd, sc = [adc[f"ja_sdata[{k}]"] for k in (0, 1)], [adc["ja_sclk"], adc["ja_cs_n"]]
out["short"] = {"adc": {"out_max": max(x[0] for x in sc), "out_min": min(x[1] for x in sc), "setup": max(x[0] for x in sd), "hold": max(x[1] for x in sd)},
                "rx": {"setup": max(x[0] for x in rx.values()), "hold": max(x[1] for x in rx.values())},
                "tx": {"max": max(x[0] for x in tx.values()), "min": min(x[1] for x in tx.values()), "spread": max(max(x[k] for x in tx.values()) - min(x[k] for x in tx.values()) for k in (0, 1))}}
json.dump(out, open(os.path.join(BOOK, "results", "facts", "pins.json"), "w"), indent=1)
print(json.dumps(out, indent=1))
