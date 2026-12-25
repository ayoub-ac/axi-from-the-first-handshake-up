"""The twelve bugs of Chapter 26. Each test writes what the reader sees (results/text/bugNN.txt), and checks that the repaired version is right."""
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge

from book import OUT, Recorder
from stream import Sink, Source

TOP, BAD = os.environ.get("TOP"), os.environ.get("VERSION") == "bad"


def only(name):
    return dict(skip=TOP != name)


def show(lines):
    """The output of the version with the mistake goes into the book."""
    os.makedirs(os.path.join(OUT, "text"), exist_ok=True)
    with open(os.path.join(OUT, "text", TOP + ("" if BAD else "-good") + ".txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


async def start(dut, **zero):
    for n, v in zero.items():
        getattr(dut, n).value = v
    dut.rst.value = 1
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    await ClockCycles(dut.clk, 3)
    await FallingEdge(dut.clk)
    dut.rst.value = 0


async def give(dut, data, valid, ready, value):
    """One word with the handshake."""
    data.value, valid.value = value, 1
    while True:
        await RisingEdge(dut.clk)
        ok = int(ready.value)
        await FallingEdge(dut.clk)
        if ok:
            break
    valid.value = 0


@cocotb.test(**only("bug01"))
async def stage(dut):
    await start(dut, s_valid=0, m_ready=0, s_data=0)
    rng, got, changed, before = random.Random(2), [], 0, None

    async def receiver():
        nonlocal changed, before
        while True:
            dut.m_ready.value = ready = rng.random() < 0.5
            await RisingEdge(dut.clk)
            now = int(dut.m_data.value) if int(dut.m_valid.value) else None
            changed += before not in (None, now)                # the rule of axis_check: a waiting word stays (Exercise 26.2)
            before = None if ready else now
            if ready and int(dut.m_valid.value):
                got.append(int(dut.m_data.value))
            await FallingEdge(dut.clk)
    cocotb.start_soon(receiver())
    for v in range(1, 13):
        await give(dut, dut.s_data, dut.s_valid, dut.s_ready, v)
    await ClockCycles(dut.clk, 20)
    show(["sent:     " + " ".join(f"{v:2}" for v in range(1, 13)), "received: " + " ".join(f"{v:2}" for v in got)])
    assert (got == list(range(1, 13))) != BAD and (changed > 0) == BAD, (got, changed)


@cocotb.test(**only("bug02"))
async def collect(dut):
    await start(dut, s_axis_tvalid=0, m_axis_tready=1)
    got, sizes = [], (3, 4, 5, 2, 8, 1)
    cocotb.start_soon(Sink(dut, "m_axis").run(got))
    for n in sizes:
        await Source(dut, "s_axis").send(bytes(range(n)))
    await ClockCycles(dut.clk, 10)
    show([f"sent {n} bytes, received {len(p)}" for n, p in zip(sizes, got)])
    assert ([len(p) for p in got] == list(sizes)) != BAD


@cocotb.test(**only("bug03"))
async def choose(dut):
    await start(dut, s_valid=0, m_ready=1, s_data=0, s_last=0)
    now, got = [None, None], []

    async def sender(k, pauses):
        for packet in range(2):
            for i in range(4):
                for _ in range(pauses[i]):
                    await FallingEdge(dut.clk)
                now[k] = (0xA0 if k == 0 else 0xB0) + 4 * packet + i, i == 3
                while now[k]:
                    await FallingEdge(dut.clk)

    async def wires():
        while True:
            dut.s_valid.value = sum((n is not None) << k for k, n in enumerate(now))
            dut.s_data.value = sum((n[0] if n else 0) << 8 * k for k, n in enumerate(now))
            dut.s_last.value = sum((n[1] if n else 0) << k for k, n in enumerate(now))
            shown = list(now)
            await RisingEdge(dut.clk)
            for k in (0, 1):
                if shown[k] and int(dut.s_ready.value) >> k & 1:
                    got.append((f"{int(dut.m_data.value):02X}", int(dut.m_last.value)))
                    now[k] = None
            await FallingEdge(dut.clk)
    cocotb.start_soon(wires())
    cocotb.start_soon(sender(0, (0, 0, 2, 0)))
    cocotb.start_soon(sender(1, (0, 0, 0, 0)))
    await ClockCycles(dut.clk, 60)
    text = " ".join(w + (" |" if last else "") for w, last in got)
    show(["received: " + text])
    whole = all(len({w[0] for w in p.split()}) == 1 for p in text.split("|") if p.strip())
    assert whole != BAD and len(got) == 16, text


class Memory:
    """A slave as AXI allows it: `beats` counts by AWLEN, the answer comes `late` clocks after the last word; `strict` waits for WVALID before AWREADY.
    Each memory has 4 KB, so the address inside of it has 12 bits; the upper bits choose the memory when the burst begins."""

    def __init__(self, dut, late=6, strict=False):
        self.dut, self.late, self.strict = dut, late, strict
        self.words, self.log, self.answers = {}, [], []
        dut.awready.value = dut.wready.value = dut.bvalid.value = 0
        cocotb.start_soon(self.run())

    async def run(self):
        d, burst, clocks = self.dut, None, 0
        while True:
            aw = burst is None and (not self.strict or int(d.wvalid.value))
            d.awready.value, d.wready.value = int(bool(aw)), int(burst is not None)
            d.bvalid.value = int(bool(self.answers) and self.answers[0][0] <= clocks)
            await RisingEdge(d.clk)
            clocks += 1
            if int(d.bvalid.value):
                for a, v in self.answers.pop(0)[1]:           # only now the words are really there
                    self.words[a] = v
            if aw and int(d.awvalid.value):
                burst = [int(d.awaddr.value), int(d.awlen.value) + 1, []]
                self.log.append((burst[0], burst[1]))
            elif burst and int(d.wvalid.value):
                a, n, data = burst
                data.append((a & ~0xFFF | (a + 4 * len(data)) & 0xFFF, int(d.wdata.value)))
                if len(data) == n:
                    self.answers.append((clocks + self.late, data))
                    burst = None
            await FallingEdge(d.clk)


async def fill(dut, address, words, limit=600):
    dut.address.value, dut.words.value, dut.start.value = address, words, 1
    await FallingEdge(dut.clk)
    dut.start.value = 0
    for k in range(limit):
        await RisingEdge(dut.clk)
        if int(dut.done.value):
            return k
    return None


@cocotb.test(**only("bug04"))
async def one_burst(dut):
    await start(dut, start=0, address=0, words=0, awready=0, wready=0, bvalid=0)
    m, seen = Memory(dut), []

    async def watch():
        while True:
            await RisingEdge(dut.clk)
            if int(dut.awvalid.value) and int(dut.awready.value):
                seen.append(f"address {int(dut.awaddr.value):04x}, awlen {int(dut.awlen.value)}")
            if int(dut.wvalid.value) and int(dut.wready.value):
                seen.append(f"  word {int(dut.wdata.value)}" + (", wlast" if int(dut.wlast.value) else ""))
    cocotb.start_soon(watch())
    end = await fill(dut, 0x100, 4)
    await FallingEdge(dut.clk)
    show(seen + ["done" if end is not None else "... and no answer in 6 us"])
    assert (end is not None) != BAD
    if not BAD:
        assert m.words == {0x100 + 4 * k: k for k in range(4)}


@cocotb.test(**only("bug05"))
async def border(dut):
    await start(dut, start=0, address=0, words=0, awready=0, wready=0, bvalid=0)
    m = Memory(dut)
    assert await fill(dut, 0x0FA0, 40) is not None
    await FallingEdge(dut.clk)
    where = {v: a for a, v in m.words.items()}
    lines = ["bursts: " + ", ".join(f"{a:04x} ({n})" for a, n in m.log)]
    runs = []
    for v in range(40):
        if runs and where[v] == runs[-1][2] + 4:
            runs[-1][1:3] = [v, where[v]]
        else:
            runs.append([v, v, where[v], where[v]])
    lines += [f"words {a:2} to {b:2} are at {s:04x} to {e:04x}" for a, b, e, s in runs]
    show(lines)
    right = all(where[v] == 0x0FA0 + 4 * v for v in range(40))
    assert right != BAD, lines


@cocotb.test(**only("bug06"))
async def too_early(dut):
    await start(dut, start=0, address=0, words=0, awready=0, wready=0, bvalid=0)
    m = Memory(dut, late=int(os.environ.get("LATE", 20)))
    for a in range(0, 0x400, 4):
        m.words[a] = 9999
    assert await fill(dut, 0x100, 40) is not None
    now = [m.words[0x100 + 4 * k] for k in range(40)]          # the program reads as soon as it hears "done"
    good = sum(v == k for k, v in enumerate(now))
    await ClockCycles(dut.clk, 60)
    later = sum(m.words[0x100 + 4 * k] == k for k in range(40))
    if "LATE" in os.environ:                                   # Exercise 26.4
        assert good == 0
        return
    show([f"done: {good} of 40 words are right, word 39 is {now[39]}", f"0.6 us later: {later} of 40 words are right"])
    assert later == 40 and (good == 40) != BAD


@cocotb.test(**only("bug07"))
async def around(dut):
    await start(dut, base=0x2000, count=4, step=0)
    seen = []
    for _ in range(9):
        await RisingEdge(dut.clk)
        seen.append(int(dut.address.value))
        await FallingEdge(dut.clk)
        dut.step.value = 1
        await FallingEdge(dut.clk)
        dut.step.value = 0
    show(["ring at 2000 with 4 descriptors", "read: " + " ".join(f"{a:04x}" for a in seen)])
    assert (seen == [0x2000 + 16 * (k % 4) for k in range(9)]) != BAD


@cocotb.test(**only("bug09"))
async def converter(dut):
    await start(dut, start=0, sdata=0)
    lines, ok = [], True
    for v in (100, 1000, 2047, 2048, 4095):
        async def chip():
            await FallingEdge(dut.cs_n)
            for b in f"{v:016b}" + "0":                      # the first bit with cs_n, the others after a falling edge of sclk
                dut.sdata.value = int(b)
                await FallingEdge(dut.sclk)
        task = cocotb.start_soon(chip())
        dut.start.value = 1
        await FallingEdge(dut.clk)
        dut.start.value = 0
        await RisingEdge(dut.valid)
        await FallingEdge(dut.clk)
        got = int(dut.value.value)
        ok &= got == v
        lines.append(f"converter {v:4}, value {got:4}")
        task.cancel()
        await ClockCycles(dut.clk, 5)
        await FallingEdge(dut.clk)
    show(lines)
    assert ok != BAD, lines


def crc(data, c):
    for b in data:
        c ^= b
        for _ in range(8):
            c = c >> 1 ^ (0x8408 if c & 1 else 0)
    return c


@cocotb.test(**only("bug10"))
async def check(dut):
    await start(dut, valid=0, last=0, data=0)
    first = 0 if BAD else 0xFFFF
    packet = bytes([0x00, 0x00, 0x12, 0x34])
    full = packet + crc(packet, first).to_bytes(2, "little")
    cases = [("as it was sent", full), ("one bit wrong", bytes([0, 0, 0x13]) + full[3:]), ("the last data byte is missing", full[:3] + full[4:]), ("the first byte is missing", full[1:]), ("three zeros in front of it", bytes(3) + full)]
    lines, wrong = [], 0
    for name, p in cases:
        for k, b in enumerate(p):
            dut.data.value, dut.valid.value, dut.last.value = b, 1, k == len(p) - 1
            await FallingEdge(dut.clk)
        dut.valid.value = 0
        good = int(dut.good.value)
        wrong += good != (p == full)
        lines.append(f"{name + ':':<31}{'good' if good else 'damaged'}")
        await FallingEdge(dut.clk)
    show(lines)
    assert (wrong == 0) != BAD, lines


@cocotb.test(**only("bug11"))
async def payload(dut):
    from scapy.layers.inet import IP, UDP
    from scapy.layers.l2 import Ether
    from scapy.packet import Raw
    await start(dut, s_valid=0, s_last=0, s_data=0)
    got, part, sizes = [], bytearray(), (1, 5, 17, 18, 19, 100)

    async def look():
        while True:
            await RisingEdge(dut.clk)
            if int(dut.m_valid.value):
                part.append(int(dut.m_data.value))
                if int(dut.m_last.value):
                    got.append(bytes(part))
                    part.clear()
    cocotb.start_soon(look())
    for n in sizes:
        f = bytes(Ether() / IP(src="192.168.50.1", dst="192.168.50.5") / UDP(sport=1, dport=5001) / Raw(bytes([0x41] * n))).ljust(60, b"\0")
        for k, b in enumerate(f):
            dut.s_data.value, dut.s_valid.value, dut.s_last.value = b, 1, k == len(f) - 1
            await FallingEdge(dut.clk)
        dut.s_valid.value = 0
        await FallingEdge(dut.clk)
    await ClockCycles(dut.clk, 3)
    show([f"the PC sent {n:3} bytes, the board got {len(p):3}" for n, p in zip(sizes, got)])
    assert ([len(p) for p in got] == list(sizes)) != BAD


@cocotb.test(**only("bug12"))
async def polite(dut):
    await start(dut, start=0, address=0, words=0, awready=0, wready=0, bvalid=0)
    m = Memory(dut)
    first = await fill(dut, 0x100, 20)
    await FallingEdge(dut.clk)
    ok = m.words == {0x100 + 4 * k: k for k in range(20)}
    m.strict = True
    rec = Recorder("bug12", **{n: getattr(dut, n) for n in ("clk", "start", "awvalid", "awready", "wvalid", "wready", "wlast", "bvalid")}) if BAD else None
    second = await fill(dut, 0x200, 20)
    if rec:
        rec.stop()
    show([f"memory A: done after {first} clocks, all words are right" if ok else "memory A: wrong", f"memory B: done after {second} clocks" if second else "memory B: no word in 6 us"])
    assert ok and first and (second is not None) != BAD
