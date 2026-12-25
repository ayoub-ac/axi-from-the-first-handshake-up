"""Experiments for Chapter 8: how axi_write cuts a transfer, how fast it is, and a calculator for bursts."""
import collections
import logging
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, RisingEdge, Timer
from cocotbext.axi import AxiRamWrite, AxiWriteBus

from book import fact
from stream import Source

TOP = os.environ.get("TOP")


def only(*names):
    return dict(skip=TOP not in names)


class Memory:
    """Takes addresses and data at once; the answer comes `latency` clocks after the last word of a burst."""

    def __init__(self, dut, latency):
        self.dut, self.latency = dut, latency
        self.bursts, self.beats, self.answers, self.task = [], [], [], cocotb.start_soon(self.run())

    async def run(self):
        d, line, t = self.dut, collections.deque(), -2     # two clocks before the first word
        d.m_axi_awready.value = d.m_axi_wready.value = 1
        d.m_axi_bresp.value = d.m_axi_bid.value = 0
        while True:
            answer = bool(line) and line[0] <= t
            d.m_axi_bvalid.value = answer
            await RisingEdge(d.clk)
            if answer:
                line.popleft()
                self.answers.append(t)
            if int(d.m_axi_awvalid.value):
                self.bursts.append((t, int(d.m_axi_awaddr.value), int(d.m_axi_awlen.value) + 1))
            if int(d.m_axi_wvalid.value):
                last = int(d.m_axi_wlast.value)
                self.beats.append((t, int(d.m_axi_wstrb.value), last))
                if last:
                    line.append(t + self.latency)
            await FallingEdge(d.clk)
            t += 1


async def transfer(dut, address, size, latency, every=1):
    """One packet; its words come in every clock, or in every second one ...: the memory, the clocks, the clocks in which the stream waits."""
    logging.getLogger("cocotb").setLevel(logging.WARNING)
    dut.rst.value, dut.start.value, dut.s_axis_tvalid.value, dut.m_axi_bvalid.value = 1, 0, 0, 0
    for _ in range(4):
        await FallingEdge(dut.clk)
    memory = Memory(dut, latency)
    dut.rst.value = 0
    await FallingEdge(dut.clk)
    dut.address.value, dut.room.value, dut.start.value = address, 2 ** 20, 1
    await FallingEdge(dut.clk)
    dut.start.value = 0
    words, k, clocks, waits, words_at = (size + 3) // 4, 0, 0, 0, []
    while True:
        dut.s_axis_tvalid.value = k < words and clocks >= k * every
        rest = size - 4 * k
        dut.s_axis_tdata.value, dut.s_axis_tlast.value = k, rest <= 4
        dut.s_axis_tkeep.value = 15 if rest >= 4 else (1 << max(rest, 0)) - 1
        await RisingEdge(dut.clk)
        shown, taken = int(dut.s_axis_tvalid.value), int(dut.s_axis_tready.value)
        waits += shown and not taken
        if shown and taken:
            words_at.append(clocks)
            k += 1
        clocks += 1
        if int(dut.done.value):
            break
        await FallingEdge(dut.clk)
    await FallingEdge(dut.clk)
    memory.task.cancel()
    return memory, clocks, waits, words_at


@cocotb.test(**only("axi_write"))
async def three_pieces(dut):
    """150 bytes at 00100FE8: the bursts, and the times of all events for the drawing. A word of the stream comes in every third clock."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    memory, clocks, _, words = await transfer(dut, 0x00100FE8, 150, 8, every=3)
    assert [(a, n) for _, a, n in memory.bursts] == [(0x00100FE8, 6), (0x00101000, 16), (0x00101040, 16)]
    assert [s for _, s, _ in memory.beats] == [15] * 37 + [3]
    fact("write.pieces", {"words": words, "asked": [t for t, _, _ in memory.bursts], "beats": [(t, last) for t, _, last in memory.beats],
                          "answers": memory.answers, "done": clocks - 1})


@cocotb.test(**only("axi_write"))
async def late_answers(dut):
    """The largest latency of the answers at which a stream with one word per clock never waits, and the rate for some latencies."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    out = {}
    for latency in (5, 10, 20, 30, 40, 60, 80, 100, 150):
        _, clocks, _, _ = await transfer(dut, 0, 8192, latency)
        out[latency] = round(8192 / (clocks * 10e-9) / 1e6, 1)
    limit = 0
    while not (await transfer(dut, 0, 2048, limit + 1))[2]:
        limit += 1
    fact("write.rate", {**out, "never_waits": limit})


@cocotb.test(**only("burst_cut"))
async def as_calculated(dut):
    """The block against the same rule in Python, also exactly at the borders."""
    rng, wide = random.Random(2), 1 << int(dut.LOW.value)
    for _ in range(5000):
        at = rng.choice((rng.randrange(2 ** 32), rng.randrange(2 ** 20) * 4096 + 4096 - rng.randint(1, 300) * wide)) // wide * wide
        left = rng.choice((rng.randint(1, 300), rng.randrange(1, 2 ** 24)))
        dut.address.value, dut.left.value = at % 2 ** 32, left
        await Timer(1, "ns")
        n = min(left, 256, (4096 - at % 4096) // wide)
        assert int(dut.beats.value) == n and int(dut.len.value) == n - 1, (hex(at), left)


@cocotb.test(**only("any_byte"))
async def to_any_byte(dut):
    """axis_shift and axi_write together: packets of any length to any byte address, and nothing beside them changes."""
    logging.getLogger("cocotb").setLevel(logging.WARNING)
    dut.start.value = dut.s_axis_tvalid.value = 0
    dut.rst.value = 1
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    ram = AxiRamWrite(AxiWriteBus.from_prefix(dut, "m_axi"), dut.clk, dut.rst, size=2 ** 14)
    for _ in range(4):
        await FallingEdge(dut.clk)
    dut.rst.value = 0
    rng, model, source = random.Random(6), bytearray(2 ** 14), Source(dut, "s_axis")
    for _ in range(200):
        n, at = rng.randint(1, 300), rng.randrange(2 ** 14 - 300)
        data = rng.randbytes(n)
        await FallingEdge(dut.clk)
        dut.address.value, dut.room.value, dut.start.value = at, 1024, 1
        await FallingEdge(dut.clk)
        dut.start.value = 0
        cocotb.start_soon(source.send(data, lambda: rng.random() < 0.2))
        while not int(dut.done.value):
            await RisingEdge(dut.clk)
        model[at:at + n] = data
        assert int(dut.bytes.value) == n and ram.read(0, 2 ** 14) == model, f"{n} bytes at {at:x}"
