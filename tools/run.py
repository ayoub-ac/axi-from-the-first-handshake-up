"""run.py - compiles and runs the programs of tests/catalog.py in the lab and compares their output (WSL).

    python3 tools/run.py [name ...] [-j 4]      a name that ends with - stands for all names that begin with it
Results: results/text/<name>.txt (the UART), results/run.json (result, sizes), results/transfers/<name>.json where "log" is set, results/waves/<name>.json for "waves".
"""
import concurrent.futures
import fcntl
import json
import os
import re
import subprocess
import sys
import tempfile

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
sys.path[:0] = [os.path.join(BOOK, "lab"), os.path.join(BOOK, "tests"), os.path.join(BOOK, "tools")]
import run as lab  # noqa: E402
from catalog import LIB, PROGRAMS  # noqa: E402


def compare(text, expect):
    lines = [x.rstrip() for x in text.rstrip("\n").split("\n")]
    for k, (a, b) in enumerate(zip(lines, expect)):
        if not re.fullmatch(b, a):
            return f"line {k + 1} is {a!r} and should be {b!r}"
    return "" if len(lines) == len(expect) else f"{len(lines)} lines, expected {len(expect)}"


# [model
MODEL = "dcachesize=32768,dassoc=4,dblksize=32,icachesize=32768,iassoc=4,iblksize=32,l2=on,l2cachesize=524288,l2assoc=8,l2blksize=32,evict=lru,limit=4"
# ]model


def cache_report(path):
    """The first data line of the cache plugin: accesses and misses of L1 data, L1 instructions and L2."""
    v = open(path).read().split("\n")[1].split()
    return {"data": int(v[1]), "data_miss": int(v[2]), "insn": int(v[4]), "insn_miss": int(v[5]), "l2": int(v[7]), "l2_miss": int(v[8])}


def one(name):
    p = PROGRAMS[name]
    with tempfile.TemporaryDirectory(prefix=f"zynq-{name}-") as d:
        elf = f"{d}/program.elf"
        src = [os.path.expanduser(s) if s[0] in "~/" else os.path.join("sw", s) for s in p["src"] + [x for x in LIB if x not in p.get("drop", [])]]
        for f, wrong_ in p.get("mutate_sw", {}).items():       # a copy of a file with a mistake (Chapter 26)
            k = next(k for k, x in enumerate(src) if x.endswith("/" + f))
            src[k] = f"{d}/{os.path.basename(f)}"
            open(src[k], "w").write(wrong_(open(os.path.join(BOOK, "sw", f), encoding="utf-8").read()))
        pl = [os.path.join(BOOK, "rtl", x) for x in p.get("pl", [])]
        for f, wrong_ in p.get("mutate", {}).items():
            k = next(k for k, x in enumerate(pl) if x.endswith("/" + f))
            pl[k] = f"{d}/{f}"
            open(pl[k], "w").write(wrong_(open(os.path.join(BOOK, "rtl", f), encoding="utf-8").read()))
        try:
            if p.get("us"):
                lab.compile_us([os.path.join("sw", x) for x in p["src"]], elf)
            else:
                lab.compile_program(src, elf, ld=os.path.join("sw", p.get("ld", "ddr.ld")), defines=p.get("define", []), flags=[x if x[:2] != "-I" else "-I" + os.path.expanduser(x[2:]) if x[2] in "~/" else f"-I{BOOK}/{x[2:]}" for x in p.get("flags", [])], libs=p.get("libs", []))
        except (SystemExit, RuntimeError) as e:
            return name, {"ok": False, "wrong": str(e)[-900:]}, ""
        size = subprocess.run([lab.GCC.replace("aarch32/lin/gcc-arm-none-eabi/bin/arm-none-eabi-", "aarch64/lin/aarch64-none/bin/aarch64-none-elf-") + "size" if p.get("us") else lab.GCC + "size", elf], capture_output=True, text=True).stdout.splitlines()[1].split()[:3]
        if p.get("build_only"):
            return name, {"ok": True, "wrong": "", "text": int(size[0]), "data": int(size[1]), "bss": int(size[2]), "not_run": True}, ""
        log = os.path.join(BOOK, "results", "transfers", f"{name}.json") if p.get("log") else None
        if log:
            os.makedirs(os.path.dirname(log), exist_ok=True)
        extra = list(p.get("extra", ()))
        if p.get("cache"):
            extra += ["-plugin", f"{lab.LAB}/plugins/libcache.so,{MODEL}", "-d", "plugin", "-D", f"{d}/cache.txt"]
        waves = p.get("waves")                                  # {"signals": [...], "first": number of the transfer, "length": ns}
        if waves:
            os.makedirs(os.path.join(BOOK, "results", "waves"), exist_ok=True)
            waves = {"file": os.path.join(BOOK, "results", "waves", f"{name}.json"), **waves}
        text, how = lab.run(elf, pl, top=p.get("top"), generics=p.get("generics"), seconds=p["seconds"] if p.get("hangs") else 6 * p.get("seconds", 20),
                            quantum=p.get("quantum", 1000), typed=p.get("typed", ""), log=log, smp=p.get("smp", 1), folder=f"{d}/lab", extra=extra, free=p.get("free", False), fast=p.get("fast", False), us=p.get("us", False), waves=waves, parts=p.get("parts"), latency=p.get("latency", 0), netlists=p.get("netlists", ()))
        cache = cache_report(f"{d}/cache.txt") if p.get("cache") and how == "end" else None
    wrong = compare(text, p["expect"]) if how == "end" or p.get("hangs") else how      # "hangs": it must stop there
    r = {"ok": not wrong, "wrong": wrong, "text": int(size[0]), "data": int(size[1]), "bss": int(size[2])}
    if cache:
        r["cache"] = cache
    return name, r, text


def main():
    args, jobs = sys.argv[1:], 4
    if "-j" in args:
        k = args.index("-j")
        jobs = int(args[k + 1])
        del args[k:k + 2]
    names = [n for n in PROGRAMS if not args or any(n == a or a[-1] == "-" and n.startswith(a) for a in args)]
    path = os.path.join(BOOK, "results", "run.json")
    fresh = {}
    os.makedirs(os.path.join(BOOK, "results", "text"), exist_ok=True)
    bad = 0
    with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
        for name, r, text in pool.map(one, names):
            fresh[name] = r
            if r["ok"]:
                open(os.path.join(BOOK, "results", "text", f"{name}.txt"), "w", newline="\n").write(text)
            else:
                bad += 1
                print(f"{name}: {r['wrong']}\n--- output\n{text}")
    with open(os.path.join(tempfile.gettempdir(), "zynq-run.lock"), "w") as lock:      # two runs at the same time keep both results
        fcntl.flock(lock, fcntl.LOCK_EX)
        done = {**(json.load(open(path)) if os.path.exists(path) else {}), **fresh}
        json.dump({k: done[k] for k in sorted(done) if k in PROGRAMS}, open(path + ".new", "w"), indent=1)
        os.replace(path + ".new", path)
    print(f"{len(names) - bad} programs passed, {bad} failed")
    sys.exit(bad > 0)


if __name__ == "__main__":
    main()
