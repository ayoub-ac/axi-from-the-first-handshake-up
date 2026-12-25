"""size.py - the size of every block after synthesis (Vivado, xc7a35ticsg324-1L, alone): python3 tools/size.py [name ...]; result in results/size.json"""
import json
import os
import re
import subprocess
import sys

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(BOOK, "tests"))
from catalog import DMA, MAC, NET, RECORDER  # noqa: E402

FIFO = ["axis_fifo.vhd"]
XBAR = ["axi_pkg.vhd", "axi_xbar_rd.vhd", "axi_xbar_wr.vhd", "axi_xbar.vhd"]
BLOCKS = {                                                 # name: files (the last one is the top level), generics
    "axis_fifo": (FIFO, "AW=9 DW=32"), "axis_fifo-packets": (FIFO, "AW=9 DW=32 PACKETS=true"), "axis_fifo-small": (FIFO, "AW=4 DW=32"),
    "skid": (["skid.vhd"], ""), "axis_up": (["axis_up.vhd"], ""), "axis_down": (["axis_down.vhd"], ""), "axis_mux": (["axis_mux.vhd"], "N=2 DW=32"), "axis_mux-4": (["axis_mux.vhd"], "N=4 DW=32"),
    "axis_copy": (["axis_copy.vhd"], ""), "axis_check": (["axis_check.vhd"], "DW=32"), "axis_shift": (["axis_shift.vhd"], ""), "axi_ram": (["axi_ram.vhd"], "AW=12"),
    "axi_write": (["axi_write.vhd"], "DW=32"), "axi_write-64": (["axi_write.vhd"], "DW=64"), "axi_read": (["axi_read.vhd"], "DW=32"), "axi_read-64": (["axi_read.vhd"], "DW=64"),
    **{f"axi_read-{b}": (["axi_read.vhd"], f"DW=32 BOXES={b}") for b in (1, 2, 8)},
    "axi_xbar": (XBAR, ""), "axi_join": (["axi_pkg.vhd", "axi_join.vhd"], "N=4"), "axil_wall": (["axil_wall.vhd"], "LIMIT=1000"), "axi_monitor": (["axi_monitor.vhd"], ""), "axil_file": (["axi_pkg.vhd", "axil_file.vhd"], ""),
    "ring": (["axi_pkg.vhd", "ring.vhd"], ""), "ring_ahead": (["axi_pkg.vhd", "ring_ahead.vhd"], ""), "dma": (DMA, ""), "dma-ahead": (DMA, "AHEAD=true"),
    "dma_one": (["axi_pkg.vhd", "one_map.vhd", "axil_file.vhd", "axi_read.vhd", "axi_write.vhd", "dma_one.vhd"], ""),
    "spi_adc": (["spi_adc.vhd"], ""), "tmp102": (["sync_bit.vhd", "i2c_byte.vhd", "tmp102.vhd"], ""), "cobs_enc": (["crc_pkg.vhd", "cobs_enc.vhd"], ""), "cobs_dec": (["crc_pkg.vhd", "cobs_dec.vhd"], ""),
    "ddr_tx": (["ddr_tx.vhd"], ""), "ddr_rx": (["reset_sync.vhd", "fifo_async.vhd", "ddr_rx.vhd"], ""), "word_find": (["word_find.vhd"], ""),
    "eth_mac": (MAC, ""), "mii_tx": (["crc_pkg.vhd", "mii_tx.vhd"], ""), "mii_rx": (["crc_pkg.vhd", "mii_rx.vhd"], ""), "mdio_read": (["mdio_read.vhd"], ""),
    "net_udp": (NET, ""), "net_rx": (["net_pkg.vhd", "net_rx.vhd"], "MY_MAC=48'h020000000005 MY_IP=32'hC0A83205 MY_PORT=16'h1389"),
    "net_tx": (["net_pkg.vhd", "net_tx.vhd"], "MY_MAC=48'h020000000005 MY_IP=32'hC0A83205 MY_PORT=16'h1389"),
    "packer": (["packer.vhd"], ""), "recorder": (RECORDER, ""),
}
TCL = """
set_param general.maxThreads 2
foreach job [lrange $argv 0 end] {
  lassign [split $job |] name files generics
  if {[catch {
    foreach f [split $files ,] {read_vhdl -vhdl2008 $env(BOOK)/rtl/$f}
    set g {}
    foreach x $generics {lappend g -generic $x}
    synth_design -top [file rootname [lindex [split $files ,] end]] -part xc7a35ticsg324-1L -mode out_of_context {*}$g
    set u [report_utilization -return_string]
    set out {}
    foreach {k r} {lut {Slice LUTs\\*?\\s*\\|\\s*(\\d+)} memory {LUT as Memory\\s*\\|\\s*(\\d+)} ff {Slice Registers\\s*\\|\\s*(\\d+)} bram {Block RAM Tile\\s*\\|\\s*([\\d.]+)}} {
      regexp $r $u - v; lappend out $k $v
    }
    puts "@@ $name $out"
  } e]} {puts "@@ $name failed [string range $e 0 200]"}
  close_project -quiet
}
"""
if __name__ == "__main__":
    names = sys.argv[1:] or list(BLOCKS)
    tcl = os.path.join(BOOK, "build", "tmp", "size.tcl")
    open(tcl, "w").write(TCL)
    jobs = [f"{n}|{','.join(BLOCKS[n][0])}|{BLOCKS[n][1]}" for n in names]
    p = subprocess.run(["bash", "tools/viv.sh", tcl, *jobs], cwd=BOOK, capture_output=True, text=True, env={**os.environ, "TAG": f"size-{names[0]}"})
    path = os.path.join(BOOK, "results", "size.json")
    done = json.load(open(path)) if os.path.exists(path) else {}
    for line in p.stdout.splitlines():
        w = line.split()
        if line.startswith("@@") and "failed" not in line and len(w) == 10:
            done[w[1]] = {k: float(v) if "." in v else int(v) for k, v in zip(w[2::2], w[3::2])}
        else:
            print(line)
    json.dump(done, open(path, "w"), indent=1, sort_keys=True)
    print(len([n for n in names if n in done]), "of", len(names), "blocks")
