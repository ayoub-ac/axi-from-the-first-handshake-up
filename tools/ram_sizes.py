"""ram_sizes.py - what the types and sizes of a burst cost in axi_ram (Chapter 7): python3 tools/ram_sizes.py (WSL, Vivado); results/facts/ram.sizes.json"""
import json
import os
import re
import subprocess

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
TCL = """
set_param general.maxThreads 2
foreach name {all incr full} {
  read_vhdl -vhdl2008 $env(BOOK)/build/tmp/ram_sizes/$name.vhd
  synth_design -top axi_ram -part xc7a35ticsg324-1L -mode out_of_context -generic AW=12
  regexp {Slice LUTs\\*?\\s*\\|\\s*(\\d+)} [report_utilization -return_string] - l
  puts "@@ $name $l"
  close_project -quiet
}
"""
source = open(f"{BOOK}/rtl/axi_ram.vhd", encoding="utf-8").read()
incr, n = re.subn(r"    case burst is\n.*?    end case;\n", "    return n;\n", source, count=1, flags=re.S)      # INCR only
full, m = re.subn(r"size_n := to_integer\(unsigned\(size\)\);", "size_n := 2;", incr)                          # and always four bytes
assert n == m == 1
d = f"{BOOK}/build/tmp/ram_sizes"
os.makedirs(d, exist_ok=True)
for name, text in (("all", source), ("incr", incr), ("full", full)):
    open(f"{d}/{name}.vhd", "w", encoding="utf-8").write(text)
open(f"{d}/x.tcl", "w").write(TCL)
p = subprocess.run(["bash", "tools/viv.sh", f"{d}/x.tcl"], cwd=BOOK, capture_output=True, text=True, env={**os.environ, "TAG": "ram_sizes"})
sizes = {w[1]: int(w[2]) for w in (x.split() for x in p.stdout.splitlines()) if w[:1] == ["@@"]}
print(sizes)
assert len(sizes) == 3, p.stdout
json.dump(sizes, open(f"{BOOK}/results/facts/ram.sizes.json", "w"))
