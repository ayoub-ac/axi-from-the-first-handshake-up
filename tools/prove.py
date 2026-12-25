"""prove.py - proofs with SymbiYosys: python3 tools/prove.py [name ...]; the list is PROOFS in tests/catalog.py; result in results/proofs.json (WSL)."""
import concurrent.futures
import json
import os
import re
import subprocess
import sys
import tempfile

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
sys.path.insert(0, os.path.join(BOOK, "tests"))
from catalog import PROOFS  # noqa: E402

SBY = """[options]
mode {mode}
depth {depth}
expect pass

[engines]
{engine}

[script]
ghdl --std=08 {gen} {names} -e {top}
prep -top {top}

[files]
{files}
"""


def one(name):
    p = {"mode": "prove", "depth": 20, "engine": "abc pdr", "gen": {}, **PROOFS[name]}
    with tempfile.TemporaryDirectory(prefix="prove-") as d:
        files = [os.path.join(BOOK, f) for f in p["src"]]
        open(f"{d}/x.sby", "w").write(SBY.format(mode=p["mode"], depth=p["depth"], engine=p["engine"], gen=" ".join(f"-g{k}={v}" for k, v in p["gen"].items()),
                                                 names=" ".join(os.path.basename(f) for f in files), top=p["top"], files="\n".join(files)))
        r = subprocess.run(["sby", "--yosys", "yosys -m ghdl", "-f", "x.sby"], cwd=d, capture_output=True, text=True)
        text = r.stdout + r.stderr
        bad = [x[x.find("]") + 1:].strip() for x in text.splitlines() if re.search(r"ERROR|FAIL|failed assertion|Assert failed", x)]
        return name, "DONE (PASS" in text, bad[:6]


if __name__ == "__main__":
    names = [n for n in PROOFS if len(sys.argv) < 2 or n in sys.argv[1:]]
    path = os.path.join(BOOK, "results", "proofs.json")
    done = json.load(open(path)) if os.path.exists(path) else {}
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        for name, ok, bad in pool.map(one, names):
            done[name] = ok
            print(f"{name}: {'proved' if ok else 'NOT PROVED'}" + "".join(f"\n  {b}" for b in bad))
    json.dump({k: done[k] for k in sorted(done) if k in PROOFS}, open(path, "w"), indent=1)
    sys.exit(not all(done[n] for n in names))
