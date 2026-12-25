"""Experiments for Chapters 10 to 12: order, two masters at two slaves, silence. The slaves here are small and stubborn on purpose."""
import collections
import logging
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, RisingEdge, with_timeout
from cocotbext.axi import AxiBus, AxiMaster, AxiResp

from book import Recorder, fact

TOP = os.environ.get("TOP")


def only(*names):
    return dict(skip=TOP not in names)


async def start(dut, *zero):
    logging.getLogger("cocotb").setLevel(logging.WARNING)
    for n in zero:
        getattr(dut, n).value = 0
    dut.rst.value = 1
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    for _ in range(4):
        await FallingEdge(dut.clk)


def moved(dut, prefix):
    return int(getattr(dut, prefix + "valid").value) and int(getattr(dut, prefix + "ready").value)


# ---------------------------------------------------------------- Chapter 10
@cocotb.test(**only("axi_ram"))
async def old_value(dut):
    """A write and a read of the same word begin in one clock: the read gets the old value. After B it gets the new one."""
    s = "s_axi_"
    await start(dut, *(s + n for n in ("awvalid", "wvalid", "bready", "arvalid", "rready", "awid", "arid", "awlen", "arlen")))
    for n, v in (("awsize", 2), ("arsize", 2), ("awburst", 1), ("arburst", 1), ("awaddr", 16), ("araddr", 16), ("wstrb", 15), ("wlast", 1), ("wdata", 0x01D), ("bready", 1), ("rready", 1)):
        getattr(dut, s + n).value = v
    dut.rst.value = 0
    dut.s_axi_awvalid.value = dut.s_axi_wvalid.value = 1  # the old value
    while not int(dut.s_axi_bvalid.value):
        await FallingEdge(dut.clk)
        dut.s_axi_awvalid.value = int(dut.s_axi_awready.value)
        dut.s_axi_wvalid.value = not int(dut.s_axi_bvalid.value)
    dut.s_axi_wdata.value = 0x2E3
    await FallingEdge(dut.clk)
    rec = Recorder("order", clk=dut.clk, **{n: getattr(dut, s + n) for n in ("awvalid", "awready", "wvalid", "wready", "bvalid", "arvalid", "arready", "rvalid", "rdata")})
    await FallingEdge(dut.clk)
    dut.s_axi_awvalid.value = dut.s_axi_wvalid.value = dut.s_axi_arvalid.value = 1
    seen, answered = [], False
    for _ in range(12):
        await RisingEdge(dut.clk)
        aw, w, b, ar, r = (moved(dut, s + c) for c in ("aw", "w", "b", "ar", "r"))
        if r:
            seen.append(int(dut.s_axi_rdata.value))
        await FallingEdge(dut.clk)
        if aw:
            dut.s_axi_awvalid.value = 0
        if w:
            dut.s_axi_wvalid.value = 0
        if ar:
            dut.s_axi_arvalid.value = 0
        if b and not answered:                            # now the write is done
            answered = True
            dut.s_axi_arvalid.value = 1
    rec.stop()
    assert seen == [0x01D, 0x2E3], [hex(x) for x in seen]


@cocotb.test(**only("order_gate"))
async def writes_first(dut):
    """Random writes and reads: a read appears only when no earlier write is open, and it is never taken back."""
    await start(dut, "awvalid", "awready", "bvalid", "bready", "s_arvalid", "m_arready")
    dut.rst.value = 0
    rng, open_n, shown, passed, together = random.Random(3), 0, False, 0, 0
    for _ in range(5000):
        await FallingEdge(dut.clk)
        if not int(dut.awvalid.value) or aw:              # noqa: F821  (set below)
            dut.awvalid.value = open_n < 8 and rng.random() < 0.2
        dut.awready.value = rng.random() < 0.6
        dut.bvalid.value = open_n > 0 and rng.random() < 0.4
        dut.bready.value = 1
        if not int(dut.s_arvalid.value) or ar:            # noqa: F821
            dut.s_arvalid.value = rng.random() < 0.4
        dut.m_arready.value = rng.random() < 0.3
        await RisingEdge(dut.clk)
        valid = int(dut.m_arvalid.value)
        assert valid or not shown, "the request was taken back"
        if valid and not shown:
            assert open_n == 0 and not int(dut.awvalid.value), "an earlier write is open"
        aw = moved(dut, "aw")
        ar = moved(dut, "s_ar")
        assert ar == moved(dut, "m_ar")
        together += valid and shown and open_n > 0        # a write came while the read was already waiting
        shown = bool(valid and not ar)
        passed += bool(ar)
        open_n += bool(aw) - bool(int(dut.bvalid.value))
    assert passed > 200 and together > 5, (passed, together)


# ---------------------------------------------------------------- Chapter 11
@cocotb.test(**only("nobody_flat"))
async def always_decerr(dut):
    """Every burst gets its beats and DECERR."""
    await start(dut)
    bus = AxiMaster(AxiBus.from_prefix(dut, "s_axi"), dut.clk, dut.rst)
    dut.rst.value = 0
    rng = random.Random(4)
    for _ in range(60):
        n, a = rng.randint(1, 700), rng.randrange(2 ** 20)
        r = cocotb.start_soon(bus.read(a, n))
        w = await with_timeout(bus.write(a, bytes(n)), 100, "us")
        r = await with_timeout(r, 100, "us")
        assert w.resp == r.resp == AxiResp.DECERR and len(r.data) == n


async def slave(dut, p, latency, log=None):
    """Reads only: takes every request, the first word comes `latency` clocks later."""
    line, t = collections.deque(), 0
    g = lambda n: getattr(dut, f"{p}_axi_{n}")            # noqa: E731
    g("rresp").value = 0
    g("rdata").value = 0
    while True:
        g("arready").value = 1
        ready = bool(line) and line[0][0] <= t
        g("rvalid").value = ready
        if ready:
            g("rid").value, g("rlast").value = line[0][1], line[0][2]
        await RisingEdge(dut.clk)
        if ready and int(g("rready").value):
            if log is not None:
                log.append((t, p, line[0][1] >> 3, line[0][2]))
            line.popleft()
        if int(g("arvalid").value):
            i, n = int(g("arid").value), int(g("arlen").value) + 1
            line.extend((t + latency, i, k == n - 1) for k in range(n))
        await FallingEdge(dut.clk)
        t += 1


async def ask(dut, m, jobs, log=None, patience=5000):
    """A master that shows its next request as soon as the last one is taken, and waits for all data: [(address, beats)]."""
    g = lambda n: getattr(dut, f"s{m}_axi_{n}")           # noqa: E731
    g("arid").value, g("arsize").value, g("arburst").value, g("rready").value = 0, 2, 1, 1
    k, ends, t = 0, 0, 0
    while ends < len(jobs):
        g("arvalid").value = k < len(jobs)
        if k < len(jobs):
            g("araddr").value, g("arlen").value = jobs[k][0], jobs[k][1] - 1
        await RisingEdge(dut.clk)
        if k < len(jobs) and int(g("arready").value):
            if log is not None:
                log.append((t, m, k))
            k += 1
        ends += int(g("rvalid").value) and int(g("rlast").value)
        await FallingEdge(dut.clk)
        t += 1
        assert t < patience, f"master {m}: {ends} of {len(jobs)} bursts are complete, and nothing more comes"
    return t


QUIET = [f"s{m}_axi_{n}" for m in (0, 1) for n in ("arvalid", "awvalid", "wvalid", "bready", "rready")] + [f"m{s}_axi_{n}" for s in (0, 1) for n in ("rvalid", "bvalid", "awready", "wready", "arready", "rid", "bid", "rlast", "rdata", "rresp", "bresp")]


@cocotb.test(**only("axi_xbar"))
async def who_works_where(dut):
    """Both masters read four bursts of 16 words, in turn from both slaves; the drawing shows who uses which slave."""
    await start(dut, *QUIET)
    data, asked = [], []
    for s in (0, 1):
        cocotb.start_soon(slave(dut, f"m{s}", 8, data))
    dut.rst.value = 0
    await FallingEdge(dut.clk)
    plan = ([(0x0, 16), (0x40, 16), (0x40000000, 16)], [(0x1000, 16), (0x40001000, 16), (0x40001040, 16)])
    both = [cocotb.start_soon(ask(dut, m, plan[m], asked)) for m in (0, 1)]
    for b in both:
        await with_timeout(b, 20, "us")
    beats = collections.Counter((p, m) for _, p, m, _ in data)
    assert beats == {("m0", 0): 32, ("m1", 0): 16, ("m0", 1): 16, ("m1", 1): 32}, beats
    fact("xbar.gantt", {"beats": data, "asked": asked})


@cocotb.test(**only("axi_xbar"))
async def price_of_the_arbiter(dut):
    """Words in 100 clocks for bursts of 1, 2, 4 and 16 beats: a new request passes in every second clock."""
    await start(dut, *QUIET)
    cocotb.start_soon(slave(dut, "m0", 8))
    out = {}
    for n in (1, 2, 4, 16):
        dut.rst.value = 1
        await FallingEdge(dut.clk)
        dut.rst.value = 0
        await FallingEdge(dut.clk)
        jobs = [(4 * n * k, n) for k in range(512 // n)]
        out[n] = round(512 / await ask(dut, 0, jobs) * 400, 1)
    fact("xbar.rate", out)


@cocotb.test(**only("axi_xbar"))
async def price_of_the_rule(dut):
    """Eight bursts of 16 words from two slaves with 30 clocks of latency: in turn, and first all from one (Exercise 10.2)."""
    await start(dut, *QUIET)
    for s in (0, 1):
        cocotb.start_soon(slave(dut, f"m{s}", 30))
    out = {}
    for name, where in (("in turn", (0, 1) * 4), ("sorted", (0,) * 4 + (1,) * 4)):
        dut.rst.value = 1
        await FallingEdge(dut.clk)
        dut.rst.value = 0
        await FallingEdge(dut.clk)
        out[name] = await ask(dut, 0, [(s << 30 | 0x40 * k, 16) for k, s in enumerate(where)])
    fact("xbar.rule", out)


@cocotb.test(**only("axi_xbar"))
async def turns_are_not_words(dut):
    """Both masters always want slave 0, one with bursts of 16 words, the other one with single words (Exercise 11.5)."""
    await start(dut, *QUIET)
    data = []
    cocotb.start_soon(slave(dut, "m0", 8, data))
    dut.rst.value = 0
    await FallingEdge(dut.clk)
    for m, n in ((0, 16), (1, 1)):
        cocotb.start_soon(ask(dut, m, [(0x40 * k, n) for k in range(200)]))
    for _ in range(1000):
        await FallingEdge(dut.clk)
    words = collections.Counter(m for _, _, m, _ in data)
    bursts = collections.Counter(m for _, _, m, last in data if last)
    fact("xbar.turns", {"words": [words[0], words[1]], "bursts": [bursts[0], bursts[1]]})


@cocotb.test(**only("axi_xbar"))
async def silence_spreads(dut):
    """Slave 1 takes a request and never answers. How many reads of slave 0 does each master still finish?"""
    await start(dut, *QUIET)
    cocotb.start_soon(slave(dut, "m0", 8))
    dut.m1_axi_arready.value = 1
    dut.rst.value = 0
    await FallingEdge(dut.clk)
    done = [0, 0]

    async def work(m, silent_at):
        for k in range(20):
            await ask(dut, m, [(0x40000000 if k == silent_at else 0x100 * k, 4)], patience=10 ** 6)
            done[m] += 1
    for m, k in ((0, 3), (1, 12)):
        cocotb.start_soon(work(m, k))
    for _ in range(3000):
        await FallingEdge(dut.clk)
    assert done == [3, 12], done
    fact("xbar.silence", done)


# ---------------------------------------------------------------- Chapter 12
class LateBlock:
    """Registers behind the wall: one read at a time, the answer stays until it is taken. slow: clocks until the answer."""

    def __init__(self, dut):
        self.dut, self.slow = dut, 1
        self.task = cocotb.start_soon(self.run())

    def reset(self):
        self.task.cancel()
        self.dut.m_axi_rvalid.value = self.dut.m_axi_arready.value = 0
        self.task = cocotb.start_soon(self.run())

    async def run(self):
        d = self.dut
        while True:
            d.m_axi_arready.value = 1
            await RisingEdge(d.clk)
            taken = int(d.m_axi_arvalid.value)
            a = int(d.m_axi_araddr.value) if taken else 0
            await FallingEdge(d.clk)
            if not taken:
                continue
            d.m_axi_arready.value = 0
            for _ in range(self.slow):
                await FallingEdge(d.clk)
            d.m_axi_rvalid.value, d.m_axi_rdata.value, d.m_axi_rresp.value = 1, a * 0x100, 0
            taken = False
            while not taken:
                await RisingEdge(d.clk)
                taken = int(d.m_axi_rready.value)
                await FallingEdge(d.clk)
            d.m_axi_rvalid.value = 0


async def read_word(dut, address):
    """What a processor does: one address, then wait for the answer."""
    dut.s_axi_araddr.value, dut.s_axi_arvalid.value, dut.s_axi_rready.value = address, 1, 1
    taken = clocks = 0
    while True:
        await RisingEdge(dut.clk)
        clocks += 1
        taken = taken or int(dut.s_axi_arready.value)
        answer = int(dut.s_axi_rvalid.value) and (int(dut.s_axi_rresp.value), int(dut.s_axi_rdata.value))
        await FallingEdge(dut.clk)
        if taken:
            dut.s_axi_arvalid.value = 0
        if answer:
            return (*answer, clocks)


@cocotb.test(**only("axil_wall"))
async def the_answer_to_yesterday(dut):
    """The block answers after the limit. If it is not reset, its old answer belongs to the next question."""
    await start(dut, "clear", *(f"s_axi_{n}" for n in ("awvalid", "wvalid", "bready", "arvalid", "rready")), *(f"m_axi_{n}" for n in ("awready", "wready", "bvalid", "arready", "rvalid", "rdata", "rresp")))
    block, limit = LateBlock(dut), int(dut.LIMIT.value)
    dut.rst.value = 0
    await FallingEdge(dut.clk)

    async def clear():
        dut.clear.value = 1
        await FallingEdge(dut.clk)
        dut.clear.value = 0
    ok, value, normal = await read_word(dut, 0x4)
    assert (ok, value) == (0, 0x400)
    rec = Recorder("late", clk=dut.clk, s_arvalid=dut.s_axi_arvalid, s_araddr=dut.s_axi_araddr, s_rvalid=dut.s_axi_rvalid, s_rresp=dut.s_axi_rresp, s_rdata=dut.s_axi_rdata, closed=dut.closed, clear=dut.clear,
                   m_arvalid=dut.m_axi_arvalid, m_arready=dut.m_axi_arready, m_rvalid=dut.m_axi_rvalid, m_rready=dut.m_axi_rready, m_rdata=dut.m_axi_rdata)
    await FallingEdge(dut.clk)
    block.slow = limit + 2
    bad = await read_word(dut, 0x8)
    block.slow = 1
    quick = await read_word(dut, 0xC)
    assert bad[0] == quick[0] == 2 and int(dut.closed.value)
    for _ in range(3):
        await FallingEdge(dut.clk)
    await clear()                                        # wrong: the block was not reset
    old = [await read_word(dut, a) for a in (0x10, 0x14)]
    assert [x[:2] for x in old] == [(0, 0x800), (0, 0x1000)], old
    await FallingEdge(dut.clk)
    if limit == 8:                                       # Figure 12.2
        rec.stop()
    block.reset()
    block.slow = limit + 2
    assert (await read_word(dut, 0x18))[0] == 2
    block.slow = 1
    block.reset()                                        # right: first the block, then the wall
    await clear()
    assert (await read_word(dut, 0x1C))[:2] == (0, 0x1C00)
    if limit == 100:
        fact("wall.clocks", {"healthy": normal, "silent": bad[2], "closed": quick[2]})


@cocotb.test(**only("first_fault"))
async def only_the_first(dut):
    """Random accesses, some with an error: address, direction and code of the first one stay until clear."""
    await start(dut, "clear", "awvalid", "awready", "arvalid", "arready", "bvalid", "bready", "rvalid", "rready", "bresp", "rresp", "awaddr", "araddr")
    dut.rst.value = 0
    rng = random.Random(8)
    for _ in range(40):
        first, n = None, 0
        for _ in range(rng.randint(1, 30)):
            write, a, code = rng.random() < 0.5, rng.randrange(2 ** 30) * 4, rng.choice((0, 0, 0, 2, 3))
            x, y = ("aw", "b") if write else ("ar", "r")
            for prefix, value, field in ((x, a, x + "addr"), (y, code, y + "resp")):
                getattr(dut, field).value = value
                getattr(dut, prefix + "valid").value = 1
                for _ in range(rng.randint(0, 3)):
                    await FallingEdge(dut.clk)
                getattr(dut, prefix + "ready").value = 1
                await FallingEdge(dut.clk)
                getattr(dut, prefix + "valid").value = getattr(dut, prefix + "ready").value = 0
            if code:
                first, n = first or (a, write, code), n + 1
            assert int(dut.faults.value) == n
            assert not first or (int(dut.address.value), bool(int(dut.writing.value)), int(dut.code.value)) == first
        dut.clear.value = 1
        await FallingEdge(dut.clk)
        dut.clear.value = 0
