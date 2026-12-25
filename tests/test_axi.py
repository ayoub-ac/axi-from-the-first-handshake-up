"""Tests of the blocks of Part II. The other side of the bus is cocotbext-axi: somebody else's model of the same specification."""
import logging
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge
from cocotb.utils import get_sim_time
from cocotbext.axi import AxiBus, AxiLiteBus, AxiLiteMaster, AxiLiteRam, AxiMaster, AxiRam, AxiResp

from stream import strict

TOP, LIMIT = os.environ.get("TOP"), 100


async def start(dut):
    logging.getLogger("cocotb").setLevel(logging.WARNING)
    dut.rst.value = 1
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    await ClockCycles(dut.clk, 4)
    await FallingEdge(dut.clk)


def pauses(rng, p):
    while True:
        yield rng.random() < p


@cocotb.test(skip=TOP != "axi_ram", timeout_time=10, timeout_unit="ms")
async def like_a_bytearray(dut):
    """Random writes and reads of any length against a list of bytes."""
    await start(dut)
    bus = AxiMaster(AxiBus.from_prefix(dut, "s_axi"), dut.clk, dut.rst)
    rng = random.Random(5)
    dut.rst.value = 0
    await ClockCycles(dut.clk, 2)
    size = 2 ** len(dut.s_axi_awaddr)
    model = bytearray(size)
    for turn in range(3):
        p = (0, 0.4, 0.7)[turn]
        for ch in (bus.write_if.aw_channel, bus.write_if.w_channel, bus.write_if.b_channel, bus.read_if.ar_channel, bus.read_if.r_channel):
            ch.set_pause_generator(pauses(random.Random(rng.random()), p) if p else None)
        for _ in range(120):
            n, at, step = rng.randint(1, 300), rng.randrange(size - 300), rng.randint(0, 2)
            data = rng.randbytes(n)
            await bus.write(at, data, size=step)
            model[at:at + n] = data
            at, n = max(0, at - 20), n + 20
            assert (await bus.read(at, n)).data == model[at:at + n]


# [both
@cocotb.test(skip=TOP != "axi_ram", timeout_time=5, timeout_unit="ms")
async def both_ways(dut):
    """The master sends new requests before the old ones are finished,
    and it writes and reads at the same time."""
    await start(dut)
    bus = AxiMaster(AxiBus.from_prefix(dut, "s_axi"), dut.clk, dut.rst)
    rng = random.Random(8)
    dut.rst.value = 0
    await ClockCycles(dut.clk, 2)
    half = 2 ** (len(dut.s_axi_awaddr) - 1)
    model = bytearray(rng.randbytes(2 * half))
    await bus.write(0, bytes(model))
    for turn in range(3):
        for ch in (bus.write_if.w_channel, bus.write_if.b_channel,
                   bus.read_if.r_channel):
            p = (0, 0.4, 0.7)[turn]
            ch.set_pause_generator(pauses(rng, p) if p else None)
        writes, reads = [], []
        for _ in range(60):
            n = rng.randint(1, 100)
            at, data = rng.randrange(half - n), rng.randbytes(n)
            writes.append(bus.init_write(at, data))
            model[at:at + n] = data
            at = half + rng.randrange(half - n)
            reads.append((at, n, bus.init_read(at, n)))
        for w in writes:
            await w.wait()
        for at, n, r in reads:
            await r.wait()
            assert r.data.data == model[at:at + n]
        assert (await bus.read(0, half)).data == model[:half]
# ]both


# [raw
async def raw_read(dut, address, beats, step, burst):
    """One read burst by hand: the words, as they stand on the wires."""
    dut.s_axi_araddr.value, dut.s_axi_arlen.value = address, beats - 1
    dut.s_axi_arsize.value, dut.s_axi_arburst.value = step, burst
    dut.s_axi_arvalid.value = dut.s_axi_rready.value = 1
    words, last = [], 0
    while not last:
        await RisingEdge(dut.clk)
        taken = int(dut.s_axi_arvalid.value) and int(dut.s_axi_arready.value)
        if int(dut.s_axi_rvalid.value):
            words.append(int(dut.s_axi_rdata.value))
            last = int(dut.s_axi_rlast.value)
        await FallingEdge(dut.clk)
        if taken:
            dut.s_axi_arvalid.value = 0
    return words
# ]raw


@cocotb.test(skip=TOP != "axi_ram", timeout_time=2, timeout_unit="ms")
async def fixed_and_wrap(dut):
    """The two rare kinds of a burst, compared with the formula of the specification. It stands behind the tests that write,
    because GHDL keeps a bit that was set from outside until the design changes it."""
    await start(dut)
    for n in ("awvalid", "wvalid", "bready", "arvalid", "rready"):
        getattr(dut, f"s_axi_{n}").value = 0
    dut.s_axi_arid.value = 0
    dut.rst.value = 0
    await FallingEdge(dut.clk)
    rng = random.Random(6)
    size = 2 ** len(dut.s_axi_awaddr)
    ram = dut.ram if hasattr(dut, "ram") else dut.core.ram          # Exercise 7.6
    for k in range(size // 4):
        ram[k].value = k * 0x01010101 & 0xFFFFFFFF
    await FallingEdge(dut.clk)
    for _ in range(200):
        step = rng.randint(0, 2)
        beats = rng.choice((2, 4, 8, 16))
        at = rng.randrange(size) >> step << step
        for burst in (0, 2):
            total = beats << step
            low = at // total * total
            where = [at if burst == 0 else low + (at - low + (k << step)) % total for k in range(beats)]
            assert await raw_read(dut, at, beats, step, burst) == [a // 4 * 0x01010101 & 0xFFFFFFFF for a in where], (burst, step, beats, at)


@cocotb.test(skip=TOP != "axi_ram", timeout_time=1, timeout_unit="ms")
async def one_beat_per_clock(dut):
    """64 beats need 64 clocks and a few for the start, and a second read follows without a gap."""
    await start(dut)
    for n in ("awvalid", "wvalid", "bready", "arvalid", "rready"):
        getattr(dut, f"s_axi_{n}").value = 0
    dut.rst.value = 0
    await FallingEdge(dut.clk)
    dut.s_axi_arlen.value, dut.s_axi_arsize.value, dut.s_axi_arburst.value = 31, 2, 1
    dut.s_axi_araddr.value = dut.s_axi_arid.value = 0
    dut.s_axi_arvalid.value = dut.s_axi_rready.value = 1
    seen, asked = [], 0
    for k in range(80):
        await RisingEdge(dut.clk)
        seen.append(int(dut.s_axi_rvalid.value))
        asked += int(dut.s_axi_arvalid.value) and int(dut.s_axi_arready.value)
        await FallingEdge(dut.clk)
        dut.s_axi_arvalid.value = asked < 2
    first = seen.index(1)
    assert seen[first:first + 64] == [1] * 64 and sum(seen) == 64, seen


@cocotb.test(skip=TOP != "axi_xbar")
async def two_by_two(dut):
    """Two masters work at the same time in both memories; an address without an owner is answered with DECERR."""
    await start(dut)
    masters = [AxiMaster(AxiBus.from_prefix(dut, f"s{k}_axi"), dut.clk, dut.rst) for k in (0, 1)]
    rams = [AxiRam(AxiBus.from_prefix(dut, f"m{k}_axi"), dut.clk, dut.rst, size=2 ** 14) for k in (0, 1)]
    rng = random.Random(9)
    chans = [c for m in masters + rams for i in (m.write_if, m.read_if) for c in vars(i).values() if hasattr(c, "set_pause_generator")]
    dut.rst.value = 0
    await ClockCycles(dut.clk, 2)

    async def work(k, turn):
        """Each master has its own half of both memories."""
        r, bus = random.Random(10 * turn + k), masters[k]
        model = [bytearray(2 ** 13), bytearray(2 ** 13)]
        for s in (0, 1):
            await bus.write(s << 30 | k << 13, bytes(2 ** 13))
        for _ in range(40):
            s, n = r.randrange(2), r.randint(1, 400)
            at = r.randrange(2 ** 13 - n)
            what = r.random()
            if what < 0.1:
                a = r.choice((0x10000000, 0x80000000, 0xF0000004))
                assert (await bus.read(a, n)).resp == AxiResp.DECERR
                assert (await bus.write(a, bytes(n))).resp == AxiResp.DECERR
            elif what < 0.55:
                data = r.randbytes(n)
                done = await bus.write(s << 30 | k << 13 | at, data)
                assert done.resp == AxiResp.OKAY
                model[s][at:at + n] = data
            else:
                # two reads at the same time, to both memories
                a = cocotb.start_soon(bus.read(s << 30 | k << 13 | at, n))
                b = cocotb.start_soon(bus.read((1 - s) << 30 | k << 13 | at, n))
                assert (await a).data == model[s][at:at + n]
                assert (await b).data == model[1 - s][at:at + n]
    for turn, p in enumerate((0, 0.3, 0.7, 0)):
        for c in chans:
            c.set_pause_generator(pauses(random.Random(rng.random()), p) if p else None)
            c.pause = False                                # without a generator the last pause would stay forever
        if turn == 3:                                      # memories that wait for WVALID before they take an address
            for k in (0, 1):
                rams[k].write_if.aw_channel.set_pause_generator(strict(getattr(dut, f"m{k}_axi_wvalid")))
        both = [cocotb.start_soon(work(k, turn)) for k in (0, 1)]
        for b in both:
            await b


@cocotb.test(skip=TOP != "axil_wall")
async def the_wall(dut):
    """Healthy: like a wire. Dead: SLVERR after the limit, then at once. After clear: like a wire again."""
    await start(dut)
    dut.clear.value = 0
    bus = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.clk, dut.rst)
    ram = AxiLiteRam(AxiLiteBus.from_prefix(dut, "m_axi"), dut.clk, dut.rst, size=1024)
    dut.rst.value = 0
    await ClockCycles(dut.clk, 2)
    rng, model = random.Random(12), bytearray(1024)

    async def healthy():
        for _ in range(40):
            a, d = rng.randrange(256) * 4, rng.randbytes(4)
            assert (await bus.write(a, d)).resp == AxiResp.OKAY
            model[a:a + 4] = d
            a = rng.randrange(256) * 4
            r = await bus.read(a, 4)
            assert r.resp == AxiResp.OKAY and r.data == model[a:a + 4]
    ram.write(0, bytes(1024))
    await healthy()
    for ch in (ram.read_if.ar_channel, ram.write_if.w_channel):
        ch.pause = True                                 # the block is dead
    t = get_sim_time("ns")
    assert (await bus.read(0, 4)).resp == AxiResp.SLVERR
    slow = get_sim_time("ns") - t
    assert int(dut.closed.value)
    t = get_sim_time("ns")
    assert (await bus.write(0, b"1234")).resp == AxiResp.SLVERR
    quick = get_sim_time("ns") - t
    assert slow > 10 * LIMIT and quick < 100, (slow, quick)
    for ch in (ram.read_if.ar_channel, ram.write_if.w_channel):
        ch.pause = False
    await FallingEdge(dut.clk)
    dut.clear.value = 1
    await FallingEdge(dut.clk)
    dut.clear.value = 0
    await ClockCycles(dut.clk, 5)
    await healthy()
