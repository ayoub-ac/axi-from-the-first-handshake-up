"""run.py - compiles a program, starts it on the emulated Zynq, with or without VHDL in the PL, and shows what comes out of the UART.

    python3 lab/run.py sw/hello.c [more.c ...]                           a program alone
    python3 lab/run.py sw/regs.c --pl rtl/regs_top.vhd rtl/axi_regs.vhd  with a design; its first file is the top level
    options: --ld sw/ocm.ld  --define NAME[=VALUE]  --seconds 20 (limit)  --quantum 1000 (ns between two meetings of both sides)
             --input "text" (typed when the program prints a prompt "> ")  --log transfers.json  --smp 2  --free (real parallel processors, no exact time)  --keep folder
             --fast (the design as C++ with yosys and Verilator: some seconds to build, then many times faster)
             --us (a Cortex-A53 of the Zynq UltraScale+ instead of the Zynq-7000)

A program ends the run with the character EOT (4) on the UART. ARM_GCC is the prefix of the compiler, LAB the folder of the emulator.
"""
import argparse
import glob
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time

HERE = os.path.dirname(os.path.realpath(__file__))
BOOK = os.path.dirname(HERE)
LAB = os.environ.get("LAB", os.path.expanduser("~/zynq-lab"))
VITIS = os.path.expanduser("~/Xilinx/2025.2/gnu/aarch32/lin/gcc-arm-none-eabi/bin/arm-none-eabi-")
GCC = os.environ.get("ARM_GCC", VITIS if os.path.exists(VITIS + "gcc") else "arm-none-eabi-")
FLAGS = ["-mcpu=cortex-a9", "-mfpu=vfpv3", "-mfloat-abi=hard", "-marm", "-O2", "-g", "-Wall", "-Wextra", "-ffreestanding", "-fno-common",
         "-ffunction-sections", "-nostartfiles", "-nostdlib", "-Wl,--gc-sections,--build-id=none"]
SIM = r"""
import json, os, sys
o = json.loads(sys.argv[1])
sys.path[:0] = [o["here"], o["here"] + "/../tests"]
from cocotb_tools.runner import get_runner
if o["fast"]:                                                  # VHDL -> netlist in Verilog -> C++; the result is kept
    import hashlib, shutil, subprocess
    g = " ".join(f"-g{k}={x}" for k, x in o["generics"].items())
    key = hashlib.sha1((o["top"] + g + "".join(open(f, encoding="utf-8").read() for f in o["files"] + o["netlists"])).encode()).hexdigest()[:16]
    ready = os.path.expanduser(f"~/.cache/zynq-lab/{o['top']}-{key}")
    r = get_runner("verilator")
    if not os.path.exists(ready):
        new = f"{ready}.{os.getpid()}"
        os.makedirs(new)
        v = f"{new}/{o['top']}.v"
        subprocess.run(["yosys", "-q", "-m", "ghdl", "-p", f"ghdl --std=08 -frelaxed {g} {' '.join(o['files'])} -e {o['top']}; flatten; opt -fast; clean -purge; write_verilog -noattr {v}"], check=True)
        if o["netlists"]:                                      # a part of AMD as a netlist: its cells are in cells7.v
            o["netlists"] += [o["here"] + "/cells7.v"]
        command = r._build_command                             # only the ports must be visible
        r._build_command = lambda: [sum([["--public-depth", "1"] if a == "--public-flat-rw" else [a] for a in c], []) for c in command()]
        r.build(sources=[v, *o["netlists"]], hdl_toplevel=o["top"], build_args=["-O3", "-Wno-fatal", "-Wno-lint", "--no-assert", "-CFLAGS", "-O3"], build_dir=new, always=True)
        try:
            os.rename(new, ready)
        except OSError:                                        # another run was faster
            shutil.rmtree(new)
    shutil.copytree(ready, o["dir"])
    r._sources = r._verilog_sources = r._vhdl_sources = []
    extra = []
else:
    r = get_runner("ghdl")
    r.build(sources=o["files"], hdl_toplevel=o["top"], build_args=["--std=08", "-frelaxed"], build_dir=o["dir"], always=True)
    extra = ["--std=08", "-frelaxed"]
r.test(hdl_toplevel=o["top"], hdl_toplevel_lang="verilog" if o["fast"] else "vhdl", test_module="bridge", test_args=extra, build_dir=o["dir"], test_dir=o["dir"],
       parameters=o["generics"] if extra else {}, results_xml="results.xml", extra_env=o["env"])
"""
TOGETHER = ["setpriv", "--pdeathsig", "KILL"]                 # a killed runner takes its programs with it


def compile_us(sources, out):
    """A program for the Cortex-A53 of a Zynq UltraScale+."""
    gcc = os.environ.get("ARM64_GCC", os.path.expanduser("~/Xilinx/2025.2/gnu/aarch64/lin/aarch64-none/bin/aarch64-none-elf-")) + "gcc"
    subprocess.run([gcc, "-mcpu=cortex-a53", "-O2", "-Wall", "-Wextra", "-ffreestanding", "-nostdlib", "-nostartfiles", "-Wl,--build-id=none",
                    "-T", f"{BOOK}/sw/us/ddr.ld", f"{BOOK}/sw/us/start.S", *[f"{BOOK}/{s}" for s in sources], "-o", out], check=True)
    return out


def compile_program(sources, out, ld="sw/ddr.ld", defines=(), flags=(), libs=()):
    start = [] if any(s.endswith("start.S") for s in sources) else [os.path.join(BOOK, "sw", "start.S")]
    files = start + [s if os.path.isabs(s) else os.path.join(BOOK, s) for s in sources]
    cmd = [GCC + "gcc", *FLAGS, *flags, "-DLAB", "-I", os.path.join(BOOK, "sw"), *[f"-D{d}" for d in defines],
           "-T", os.path.join(BOOK, ld), *files, *libs, "-lgcc", "-o", out]
    p = subprocess.run(cmd, capture_output=True, text=True)
    if p.returncode or p.stderr.strip():
        raise SystemExit(p.stderr) if p.returncode else RuntimeError(p.stderr)
    return out


def run(elf, pl=(), top=None, generics=None, seconds=20, quantum=1000, typed="", log=None, smp=1, folder=None, extra=(), show=False, free=False, fast=False, us=False, waves=None, parts=None, latency=0, netlists=()):
    """Runs one program; the result is (text of the UART, how it ended)."""
    d = folder or tempfile.mkdtemp(prefix="zynq-")
    os.makedirs(d, exist_ok=True)
    tree = "arty-z7-pl" if pl else "arty-z7"
    subprocess.run(["dtc", "-q", "-I", "dts", "-O", "dtb", "-o", f"{d}/board.dtb", f"{HERE}/{tree}.dts"], check=True)
    if smp == 1:                                               # otherwise processor 1 would run through empty memory and take half of the time
        subprocess.run(["fdtput", "-r", f"{d}/board.dtb", "/cpus/cpu@1"], check=True)
    sim = None
    if pl:
        o = {"here": HERE, "files": [f if os.path.isabs(f) else os.path.join(BOOK, f) for f in pl], "dir": f"{d}/sim", "fast": fast,
             "netlists": [os.path.join(BOOK, f) for f in netlists], "top": top or os.path.basename(pl[0]).split(".")[0], "generics": generics or {},
             "env": {"PL_SOCKET": f"{d}/qemu-rport-_cosim@0", "COCOTB_ANSI_OUTPUT": "0", **({"PL_LOG": os.path.abspath(log)} if log else {}), **({"PL_WAVES": json.dumps(waves)} if waves else {}), **({"PL_PARTS": parts} if parts else {}), "PL_LATENCY": str(latency)}}
        sim = subprocess.Popen([*TOGETHER, sys.executable, "-c", SIM, json.dumps(o)], stdout=open(f"{d}/sim.txt", "w"), stderr=subprocess.STDOUT, cwd=d)
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    if os.path.exists(f"{d}/uart"):                            # from the last run in this folder
        os.unlink(f"{d}/uart")
    server.bind(f"{d}/uart")
    server.listen(1)
    cmd = [f"{LAB}/build/qemu-system-aarch64", "-M", "arm-generic-fdt-7series", "-hw-dtb", f"{d}/board.dtb", "-m", "512", "-smp", str(smp), "-display", "none",
           "-monitor", "none", "-serial", f"unix:{d}/uart", "-serial", "null", *extra]
    cmd += ["-accel", "tcg,thread=multi"] if free else ["-icount", "shift=1,sleep=off"]    # free: each processor in a thread of its own
    if us:                                                     # another chip: the board ZCU102
        cmd = [cmd[0], "-M", "xlnx-zcu102,secure=on", "-m", "2G", "-display", "none", "-monitor", "none", "-serial", f"unix:{d}/uart"]
    if pl:
        cmd += ["-machine-path", d, "-sync-quantum", str(quantum)]
    cmd += ["-device", f"loader,file={elf},cpu-num=0"]
    if smp > 1:                                                # processor 1 waits as it does after the BootROM
        subprocess.run([GCC + "gcc", "-mcpu=cortex-a9", "-nostdlib", "-Wl,-e,start,-Ttext=0xFFFFFF00,--build-id=none", f"{HERE}/bootrom.S", "-o", f"{d}/bootrom.elf"], check=True)
        cmd += ["-device", f"loader,file={d}/bootrom.elf,cpu-num=1", "-device", "loader,addr=0xFFFFFFF0,data=0xFFFFFF00,data-len=4"]
    end = time.time() + seconds
    qemu = subprocess.Popen(TOGETHER + cmd, stdout=open(f"{d}/qemu.txt", "w"), stderr=subprocess.STDOUT, cwd=d)
    server.settimeout(10)
    uart, _ = server.accept()
    uart.settimeout(0.2)
    text, how, keys = b"", "time is over", typed.splitlines()
    while time.time() < end:
        try:
            part = uart.recv(4096)
            if not part:
                how = "the emulator has ended"
                break
        except socket.timeout:
            if qemu.poll() is not None:
                how = "the emulator has ended"
                break
            if sim and sim.poll() is not None:
                how = "the simulation has ended"
                break
            continue
        text += part
        if show:
            sys.stdout.write(part.replace(b"\x04", b"").decode("utf-8", "replace"))
            sys.stdout.flush()
        if b"\x04" in text:
            how = "end"
            break
        if text.endswith(b"> ") and keys:
            uart.sendall(keys.pop(0).encode() + b"\r")
    qemu.terminate()
    try:
        qemu.wait(5)
    except subprocess.TimeoutExpired:                          # it waits for an answer of the design that never comes
        qemu.kill()
        qemu.wait()
    if sim:
        try:
            sim.wait(15)
        except subprocess.TimeoutExpired:
            sim.kill()
        if how != "end":
            how += "\n" + "\n".join(x for x in open(f"{d}/sim.txt", errors="replace").read().splitlines() if "rror" in x)[-600:]
    if how != "end":
        how += "\n" + open(f"{d}/qemu.txt", errors="replace").read()[-600:]
    if not folder:
        shutil.rmtree(d, ignore_errors=True)
    return text.split(b"\x04")[0].decode("utf-8", "replace").replace("\r\n", "\n"), how


def main():
    p = argparse.ArgumentParser()
    p.add_argument("sources", nargs="+")
    p.add_argument("--pl", nargs="+", default=[])
    p.add_argument("--ld", default="sw/ddr.ld")
    p.add_argument("--define", action="append", default=[])
    p.add_argument("--seconds", type=float, default=30)
    p.add_argument("--quantum", type=int, default=1000)
    p.add_argument("--input", default="")
    p.add_argument("--log")
    p.add_argument("--smp", type=int, default=1)
    p.add_argument("--keep")
    p.add_argument("--free", action="store_true")
    p.add_argument("--fast", action="store_true")
    p.add_argument("--latency", type=int, default=0)
    p.add_argument("--parts")
    p.add_argument("--us", action="store_true")
    a = p.parse_args()
    d = tempfile.mkdtemp(prefix="zynq-elf-")
    if a.sources[0].endswith(".elf"):
        elf = os.path.abspath(a.sources[0])
    elif a.us:
        elf = compile_us(a.sources, f"{d}/program.elf")
    else:
        elf = compile_program(a.sources, f"{d}/program.elf", a.ld, a.define)
    _, how = run(elf, a.pl, seconds=a.seconds, quantum=a.quantum, typed=a.input, log=a.log, smp=a.smp, folder=a.keep, show=True, free=a.free, fast=a.fast, us=a.us, latency=a.latency, parts=a.parts)
    if a.keep:                                                 # for addr2line and objdump
        shutil.copy(elf, f"{a.keep}/program.elf")
    shutil.rmtree(d, ignore_errors=True)
    print("" if how == "end" else f"\n[{how}]")


if __name__ == "__main__":
    main()
