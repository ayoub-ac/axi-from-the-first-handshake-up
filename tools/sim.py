"""sim.py - tests of the VHDL blocks with GHDL and cocotb (WSL): python3 tools/sim.py [name ...]; result in results/sim.json."""
import concurrent.futures
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
sys.path[:0] = [os.path.join(BOOK, "tests"), os.path.join(BOOK, "tools")]
from catalog import TESTS  # noqa: E402
from bugs import version  # noqa: E402

CHILD = """
import json, subprocess, sys
from cocotb_tools.runner import get_runner
o = json.loads(sys.argv[1])
sys.path.insert(0, o["tests"])
r = get_runner("ghdl")
more = []
if o["unisim"]:                                           # our own models of the primitives of AMD
    more = ["-P" + o["dir"]]
    subprocess.run(["ghdl", "-a", "--std=08", "--work=unisim", "--workdir=" + o["dir"], o["tests"] + "/unisim.vhd"], check=True)
r.build(sources=o["src"], hdl_toplevel=o["top"], build_args=["--std=08", "-frelaxed", *more], always=True, build_dir=o["dir"])
r.test(hdl_toplevel=o["top"], test_module=o["test"], parameters=o["gen"], test_args=["--std=08", "-frelaxed", *more], build_dir=o["dir"],
       test_dir=o["dir"], results_xml="results.xml", seed=1, extra_env=o["env"])
"""


def one(name):
    t = TESTS[name]
    d = tempfile.mkdtemp(prefix=f"sim-{name}-")
    o = {"src": [os.path.join(BOOK, "rtl", s) for s in t["src"]], "top": t.get("top", name), "test": t["test"], "gen": t.get("gen", {}), "dir": d,
         "tests": os.path.join(BOOK, "tests"), "unisim": t.get("unisim", False), "env": {"BOOK_OUT": os.path.join(BOOK, "results"), "TOP": t.get("top", name), "COCOTB_ANSI_OUTPUT": "0", **t.get("env", {})}}
    if "version" in t:                                        # Chapter 26: with the mistake or without it
        for k, f in enumerate(o["src"]):
            if "/bugs/" in f:
                o["src"][k] = os.path.join(d, os.path.basename(f))
                open(o["src"][k], "w").write(version(open(f, encoding="utf-8").read(), t["version"]))
        o["env"]["VERSION"] = t["version"]
    p = subprocess.run([sys.executable, "-c", CHILD, json.dumps(o)], capture_output=True, text=True, timeout=110, cwd=d)
    ok, bad = [], []
    if os.path.exists(f"{d}/results.xml"):
        for c in ET.parse(f"{d}/results.xml").iter("testcase"):
            if not list(c.iter("skipped")):
                (bad if list(c.iter("failure")) or list(c.iter("error")) else ok).append(c.get("name"))
    log = [x for x in (p.stdout + p.stderr).splitlines() if re.search(r"rror|assert|\.vhd:", x) and "metavalue" not in x and "-Whide" not in x]
    if "-v" in sys.argv:
        print("\n".join(x for x in p.stdout.splitlines() if "metavalue" not in x)[-7000:])
    shutil.rmtree(d, ignore_errors=True)
    return name, ok, bad or ([] if ok else ["did not run"]), log[-6:]


names = [n for n in TESTS if len(sys.argv) < 2 or n in sys.argv[1:]]
path = os.path.join(BOOK, "results", "sim.json")
done = json.load(open(path)) if os.path.exists(path) else {}
failed = 0
with concurrent.futures.ThreadPoolExecutor(4) as pool:
    for name, ok, bad, log in pool.map(one, names):
        done[name] = {"passed": ok, "failed": bad}
        failed += len(bad)
        print(f"{name}: {len(ok)} passed, {len(bad)} failed" + (f" ({', '.join(bad)})\n  " + "\n  ".join(log) if bad else ""))
json.dump(done, open(path, "w"), indent=1, sort_keys=True)
sys.exit(failed > 0)
