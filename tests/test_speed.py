"""How fast axi_read is, for memories with a fixed latency (Chapters 9 and 17)."""
import collections
import os

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, RisingEdge

from book import Recorder, fact

BOXES, BEATS = int(os.environ["BOXES"]), int(os.environ.get("BEATS", 16))


# [memory
async def memory(dut, latency):
    """Takes a request in each clock; its first word comes `latency` clocks later, then one word in each clock."""
    line, t = collections.deque(), 0
    while True:
        dut.m_axi_arready.value = 1
        ready = bool(line) and line[0][0] <= t
        dut.m_axi_rvalid.value = ready
        if ready:
            dut.m_axi_rdata.value, dut.m_axi_rlast.value = line[0][1], line[0][2]
        await RisingEdge(dut.clk)
        if ready and int(dut.m_axi_rready.value):
            line.popleft()
        if int(dut.m_axi_arvalid.value):
            a, n = int(dut.m_axi_araddr.value), int(dut.m_axi_arlen.value) + 1
            line.extend((t + latency, a + 4 * k, k == n - 1) for k in range(n))
        await FallingEdge(dut.clk)
        t += 1
# ]memory


@cocotb.test(skip=BEATS != 16)
async def bandwidth(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    dut.start.value = dut.run.value = 0
    dut.m_axi_rvalid.value = 0
    dut.m_axis_tready.value = 1
    out, size = {}, 16384
    for latency in (5, 10, 20, 30, 40, 60, 80, 100, 150):
        dut.rst.value = 1
        mem = cocotb.start_soon(memory(dut, latency))
        for _ in range(4):
            await FallingEdge(dut.clk)
        dut.rst.value = 0
        await FallingEdge(dut.clk)
        dut.address.value, dut.size.value, dut.start.value = 0, size, 1
        await FallingEdge(dut.clk)
        dut.start.value, dut.run.value = 0, 1
        clocks = 0
        while True:
            await RisingEdge(dut.clk)
            clocks += 1
            if int(dut.done.value):
                break
        await FallingEdge(dut.clk)
        dut.run.value = 0
        r = {n: int(getattr(dut, n).value) for n in ("clocks", "beats", "no_data", "no_room", "nothing", "bursts", "latency_sum", "latency_max")}
        assert r["beats"] == size // 4 and r["clocks"] == r["beats"] + r["no_data"] + r["no_room"] + r["nothing"]
        out[latency] = {**r, "mbs": round(size / (clocks * 10e-9) / 1e6, 1)}
        mem.cancel()
    fact(f"read.{BOXES}", out)


async def transfer(dut, latency, size):
    """One transfer after a reset; returns its clocks."""
    dut.rst.value, dut.start.value, dut.run.value, dut.m_axis_tready.value = 1, 0, 0, 1
    dut.m_axi_rvalid.value = 0
    mem = cocotb.start_soon(memory(dut, latency))
    for _ in range(4):
        await FallingEdge(dut.clk)
    dut.rst.value = 0
    await FallingEdge(dut.clk)
    dut.address.value, dut.size.value, dut.start.value = 0, size, 1
    await FallingEdge(dut.clk)
    dut.start.value = 0
    clocks = 0
    while True:
        await RisingEdge(dut.clk)
        clocks += 1
        if int(dut.done.value):
            break
    mem.cancel()
    await FallingEdge(dut.clk)
    return clocks


@cocotb.test()
async def few_bursts(dut):
    """Four bursts as a drawing, and the latencies around the knee (Chapter 9)."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    if BEATS == 16:
        rec = Recorder(f"read-{BOXES}", **{n: getattr(dut, f"m_axi_{n}") for n in ("arvalid", "arready", "rvalid", "rready", "rlast")}, clk=dut.clk)
        await transfer(dut, 30, 256)
        rec.stop()
    near = 16 * BOXES - 17
    fact(f"knee.{BOXES}" + ("" if BEATS == 16 else f"x{BEATS}"),
         {latency: round(16384 / (await transfer(dut, latency, 16384) * 10e-9) / 1e6, 1) for latency in sorted({30, near - 2, near, near + 2, near + 4}) if latency > 4})


async def display(dut, late):
    """A receiver that takes one word in every fourth clock; request 9 is answered `late` clocks later than normal. Are there gaps?"""
    line, t, asked, gaps = collections.deque(), 0, 0, 0
    dut.rst.value, dut.m_axis_tready.value, dut.m_axi_rvalid.value = 1, 0, 0
    await FallingEdge(dut.clk)
    await FallingEdge(dut.clk)
    dut.rst.value = 0
    dut.address.value, dut.size.value, dut.start.value = 0, 4096, 1
    await FallingEdge(dut.clk)
    dut.start.value = 0
    dut.m_axi_arready.value = 1
    for t in range(1600):
        ready, slot = bool(line) and line[0][0] <= t, t > 300 and t % 4 == 0
        dut.m_axi_rvalid.value, dut.m_axis_tready.value = ready, slot
        if ready:
            dut.m_axi_rdata.value, dut.m_axi_rlast.value = 0, line[0][1]
        await RisingEdge(dut.clk)
        gaps += slot and not int(dut.m_axis_tvalid.value)
        if ready:
            line.popleft()
        if int(dut.m_axi_arvalid.value):
            n = int(dut.m_axi_arlen.value) + 1
            when = t + 30 + (late if asked == 9 else 0)
            line.extend((max(when, line[-1][0] if line else 0), k == n - 1) for k in range(n))
            asked += 1
        await FallingEdge(dut.clk)
    return gaps


@cocotb.test(skip=BEATS != 16)
async def no_gap(dut):
    """The longest delay of one answer that the receiver does not notice (Exercise 9.6)."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    dut.start.value = dut.run.value = 0
    low, high = 0, 600                                    # no gap with low, gaps with high
    if await display(dut, 0):
        low = high = -1
    while high - low > 1:
        middle = (low + high) // 2
        low, high = (low, middle) if await display(dut, middle) else (middle, high)
    fact(f"display.{BOXES}", low)
