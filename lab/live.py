"""live.py - Linux talks to the recorder in the simulator. Everything happens in a network of its own (unshare), without root:
python3 lab/live.py [packets] [name]        the output goes to results/text/<name>.txt, the packets to results/facts/<name>.json; LOSE=5 or BUSY=1 in the environment: Chapter 25"""
import os
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.realpath(__file__))
BOOK = os.path.dirname(HERE)
if os.environ.get("LIVE") != "1":
    os.execvpe("unshare", ["unshare", "-rn", sys.executable, *sys.argv], {**os.environ, "LIVE": "1"})
sys.path.insert(0, os.path.join(BOOK, "tests"))
from catalog import RECORDER, NET  # noqa: E402

CHILD = """
import os, sys
from cocotb_tools.runner import get_runner
sys.path[:0] = [sys.argv[2], sys.argv[3]]
r = get_runner("ghdl")
r.build(sources=sys.argv[4:], hdl_toplevel="recorder_net", build_args=["--std=08", "-frelaxed"], always=True, build_dir=sys.argv[1])
r.test(hdl_toplevel="recorder_net", test_module="live_net", parameters={"TEMP_EVERY": 20000, "AW": 10 if os.environ.get("BUSY") else 12}, test_args=["--std=08", "-frelaxed"], build_dir=sys.argv[1], test_dir=sys.argv[1])
"""


def sh(command):
    p = subprocess.run(command, shell=True, capture_output=True, text=True, timeout=100)
    return f"$ {command}\n{p.stdout}{p.stderr}\n"


for c in ("ip link set lo up", "ip tuntap add rec0 mode tap", "ip addr add 192.168.50.1/24 dev rec0", "ip link set rec0 up"):
    subprocess.run(c.split(), check=True)
d = tempfile.mkdtemp(prefix="live-")
files = [os.path.join(BOOK, "rtl", f) for f in dict.fromkeys([*RECORDER, "axis_down.vhd", *NET, "recorder_net.vhd"])]
ready = os.path.join(d, "ready")
name = sys.argv[2] if len(sys.argv) > 2 else "live"
sim = subprocess.Popen([sys.executable, "-c", CHILD, d, HERE, os.path.join(BOOK, "tests"), *files], stdout=open(f"{d}/log", "w"), stderr=subprocess.STDOUT, cwd=d,
                       env={**os.environ, "READY": ready, "BOOK_OUT": d, "LOG": os.path.join(BOOK, "results", "facts", name + ".json")})
for _ in range(300):
    if os.path.exists(ready) or sim.poll() is not None:
        break
    time.sleep(0.1)
text = sh("ping -c 3 -W 10 192.168.50.5") + sh("ip neigh show dev rec0") + sh(f"python3 {BOOK}/pc/record.py 192.168.50.5 {sys.argv[1] if len(sys.argv) > 1 else 20} {d}/samples.csv").replace(BOOK + "/", "").replace(d + "/", "")
text += sh(f"head -3 {d}/samples.csv").replace(d + "/", "")
if os.path.exists(ready):
    os.remove(ready)
sim.wait(20)
text = text.replace("python3 pc/", "python3 ")
open(os.path.join(BOOK, "results", "text", name + ".txt"), "w").write(text)
print(text, *[x for x in open(f"{d}/log").read().splitlines() if "simulated" in x or "rror" in x][-8:], sep="\n")
