"""mutants.py - one mistake at a time goes into a block, then the tests and the proof look for it (WSL): python3 tools/mutants.py [stream|memory] [word ...]
Result: results/mutants.json. The tests run in several versions. "cex" writes the counterexample of one proof to results/waves/cex-mux.json."""
import concurrent.futures
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

BOOK = os.path.realpath(os.path.join(os.path.dirname(__file__), ".."))
# name: (test, proof, file, a place in it, what stands there instead, ...)
# [mistakes
STREAM = {
    "FIFO: `tvalid` waits for `tready`": ("axis_fifo", "fifo", "axis_fifo", "m_axis_tvalid <= q_valid;", "m_axis_tvalid <= q_valid and m_axis_tready;"),
    "FIFO: \"full\" comes one word too late": ("axis_fifo", "fifo", "axis_fifo", "full          <= '1' when wptr - rptr = 2 ** AW else '0';", "full <= '1' when wptr - rptr > 2 ** AW else '0';"),
    "FIFO for packets: a hole is forgotten": ("axis_fifo-packets", "fifo-packets", "axis_fifo", "lost := losing or full;", "lost := full;"),
    "`axis_up`: takes a byte while its word waits": ("axis_up", "up", "axis_up", "s_axis_tready <= not m_axis_tvalid or m_axis_tready;", "s_axis_tready <= '1';"),
    "`axis_up`: `tkeep` is not cleared": ("axis_up", "up", "axis_up", 'm_axis_tkeep <= "0001";', "m_axis_tkeep(0) <= '1';"),
    "`axis_down`: the next word comes too early": ("axis_down", "down", "axis_down", "s_axis_tready <= not keep(0) or (m_axis_tready and not keep(1));", "s_axis_tready <= not keep(1);"),
    "`axis_mux`: decides while a word waits": ("axis_mux", "mux", "axis_mux", "elsif m_axis_tvalid = '1' and m_axis_tready = '1'\n", "elsif m_axis_tvalid = '1'\n"),
    "`axis_mux`: decides after each word": ("axis_mux", "mux", "axis_mux", "and m_axis_tlast = '1' then", "then"),
    "`axis_mux`: sender 0 always wins": ("axis_mux", "mux", "axis_mux", "k := (who + i) mod N;", "k := i - 1;"),
    "`axis_copy`: does not remember who has the word": ("axis_copy", "copy", "axis_copy", "had <= \"00\" when s_axis_tready = '1' else ok;", 'had <= "00";'),
    "`axis_copy`: each side waits for the other one": ("axis_copy", "copy", "axis_copy", "(s_axis_tvalid and not had(1))", "(s_axis_tvalid and m_axis_tready(0))", "(s_axis_tvalid and not had(0))", "(s_axis_tvalid and m_axis_tready(1))",
                                                      "<= had or m_axis_tready;", "<= m_axis_tready;"),
}
# ]mistakes
MEMORY = {
    "The strobes are ignored": ("s_axi_wstrb(i) = '1'", "true"),
    "The output does not wait for `rready`": ("go            <= not s_axi_rvalid or s_axi_rready;", "go <= '1';"),
    "The size is always four bytes": ("size_n := to_integer(unsigned(size));", "size_n := 2;"),
    "The ID of a read is lost": ("s_axi_rid <= rid_now;", "s_axi_rid <= (others => '0');"),
    "WRAP goes on like INCR": ("return (a and not mask) or (n and mask);", "return n;"),
    "FIXED goes on like INCR": ('when "00"   => return a; ', 'when "00"   => return n; '),
    "A read is accepted while one is running": ("s_axi_arready <= not reading or (go and final);", "s_axi_arready <= '1';"),
    "A write is accepted while one is running": ("        s_axi_awready <= '0';\n        s_axi_wready", "        s_axi_wready"),
    "The next address is not rounded": ("n := shift_left(shift_right(a, size_n) + 1, size_n);", "n := a + shift_left(ONE, size_n);"),
}
FOREIGN = ("like_a_bytearray", "both_ways")                                 # tests with the master of cocotbext-axi
# how a test becomes easier: pieces of the test files that are replaced in the copy
NOT_SHY = [("stream.py", "shy = len(packets) % 2", "shy = False"), ("test_stream.py", "if word % 2:", "if False:")]
NO_PAUSE = NOT_SHY + [("test_stream.py", "return lambda: rng.random() < p", "return lambda: False"), ("test_stream.py", "while r.random() < 0.3:", "while False:"),
                       ("test_stream.py", "valid, ready = rng.random() < 0.7 or int(dut.s_axis_tvalid.value), rng.randrange(4)", "valid, ready = True, 3")]


def change(path, pairs, name):
    text = open(path, encoding="utf-8").read()
    for a, b in zip(pairs[::2], pairs[1::2]):
        if text.count(a) != 1:
            sys.exit(f"{name}: the place was found {text.count(a)} times in {path}: {a}")
        text = text.replace(a, b)
    open(path, "w", encoding="utf-8").write(text)


def copy(file, places, name, easier=()):
    d = tempfile.mkdtemp(prefix="mutant-")
    for x in ("rtl", "tests", "tools", "formal"):
        shutil.copytree(os.path.join(BOOK, x), os.path.join(d, x), ignore=shutil.ignore_patterns("__pycache__"))
    os.makedirs(f"{d}/results")
    if file:
        change(f"{d}/rtl/{file}.vhd", places, name)
    for f, a, b in easier:
        change(f"{d}/tests/{f}", (a, b), name)
    return d


def simulate(name, test, file, places, easier, says=None):
    """The tests that fail; says collects the numbers in their message."""
    d = copy(file, places, name, easier)
    try:
        p = subprocess.run([sys.executable, "tools/sim.py", test], cwd=d, capture_output=True, text=True, timeout=170)
        if says is not None:
            says += [int(x) for line in p.stdout.splitlines() if "AssertionError: " in line for x in re.findall(r"\d+", line.split("Error: ")[1])]
        return json.load(open(f"{d}/results/sim.json"))[test]["failed"]
    except subprocess.TimeoutExpired:
        return ["time is over"]
    finally:
        shutil.rmtree(d, ignore_errors=True)


def prove(name, proof, file, places):
    d = copy(file, places, name)
    p = subprocess.run([sys.executable, "tools/prove.py", proof], cwd=d, capture_output=True, text=True)
    shutil.rmtree(d, ignore_errors=True)
    if "roved" not in p.stdout and "PROVED" not in p.stdout:
        sys.exit(f"{name}: {p.stdout[-300:]} {p.stderr[-800:]}")
    return "NOT PROVED" in p.stdout


def read_vcd(path):
    """{name: [[time, value], ...]} with the last part of each name; the first signal with a name wins."""
    names, trace, now = {}, {}, 0
    for w in (line.split() for line in open(path)):
        if w and w[0] == "$var":
            names.setdefault(w[4], w[3])
        elif w and w[0][0] == "#":
            now = int(w[0][1:])
        elif w and w[0][0] in "01x":
            trace.setdefault(w[0][1:], []).append([now, w[0][0]])
        elif w and w[0][0] == "b":
            trace.setdefault(w[1], []).append([now, w[0][1:]])
    return {n: trace[k] for n, k in names.items() if k in trace}


def counterexample(word, out, signals):
    """Runs the proof of one block with a mistake and keeps the waveform; one step of the solver is one clock of 10 ns."""
    import prove as proofs
    name, (_, proof, file, *places) = next((n, m) for n, m in STREAM.items() if word in n)
    d, p = copy(file, places, name), proofs.PROOFS[proof]
    open(f"{d}/x.sby", "w").write(proofs.SBY.format(mode="prove", depth=20, engine="abc pdr", gen=" ".join(f"-g{k}={v}" for k, v in p["gen"].items()),
                                                    names=" ".join(os.path.basename(f) for f in p["src"]), top=p["top"], files="\n".join(f"{d}/{f}" for f in p["src"])))
    r = subprocess.run(["sby", "--yosys", "yosys -m ghdl", "-f", "x.sby"], cwd=d, capture_output=True, text=True)
    vcd = read_vcd(f"{d}/x/engine_0/trace.vcd")
    steps = [t for t, _ in vcd["smt_step"]]
    waves = {"end": steps[-1] * 1000, "signals": {n: [[t * 1000, v] for t, v in vcd[n]] for n in signals}}
    json.dump(waves, open(os.path.join(BOOK, "results", "waves", f"{out}.json"), "w"), separators=(",", ":"))
    print("\n".join(x.split("summary:")[1].strip() for x in r.stdout.splitlines() if "failed assertion" in x))
    shutil.rmtree(d, ignore_errors=True)


WAYS = {"easy": NO_PAUSE, "pauses": NOT_SHY, "shy": ()}


def look(item):
    """What fails with the mistake and not with the right block (without pauses, a test that needs losses fails in any case)."""
    name, (test, proof, file, *places) = item
    r = {way: sorted(set(simulate(name, test, file, places, easier)) - set(simulate("right", test, None, (), easier))) for way, easier in WAYS.items()}
    says = []
    simulate(name, test, file, places, (), says)
    return name, {**r, "proof": prove(name, proof, file, places), "says": says[:6]}


def look_memory(item):
    name, places = item
    bad = simulate(name, "axi_ram", "axi_ram", places, ())
    return name, {"foreign": [t for t in bad if t in FOREIGN], "own": [t for t in bad if t not in FOREIGN]}


def main():
    if "cex" in sys.argv:
        return counterexample("decides while a word waits", "cex-mux", ("clk", "v", "l", "busy", "who", "mv", "r", "ml", "md"))
    words = [x for x in sys.argv[1:] if x not in ("stream", "memory")]
    path = os.path.join(BOOK, "results", "mutants.json")
    done = json.load(open(path)) if os.path.exists(path) else {}
    for group, table, how in (("stream", STREAM, look), ("memory", MEMORY, look_memory)):
        if len(sys.argv) > 1 and {"stream", "memory"} & set(sys.argv) and group not in sys.argv:
            continue
        with concurrent.futures.ThreadPoolExecutor(5) as pool:
            for name, r in pool.map(how, [(n, m) for n, m in table.items() if not words or any(w in n for w in words)]):
                done.setdefault(group, {})[name] = r
                print(name, r, flush=True)
        done[group] = {n: done[group][n] for n in table if n in done[group]}
    json.dump(done, open(path, "w", encoding="utf-8"), indent=1, ensure_ascii=False)


if __name__ == "__main__":
    main()
