"""Where the time goes (Chapter 17): one direction alone, from the memory to a receiver, with a memory that answers after an exact number of clocks. The monitor inside the DMA counts."""
import collections
import logging
import os
import random
import struct

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer
from cocotbext.axi import AxiLiteBus, AxiLiteMaster

from book import Recorder, fact
from test_dma import CONTROL, OWN, STATUS, TX_COUNT, TX_RING

MON_RUN, MON = 0x40, range(0x44, 0x60, 4)
NAMES = ("clocks", "beats", "no_data", "no_room", "nothing", "bursts", "latency")
AHEAD, TOP = "AHEAD" in os.environ, os.environ.get("TOP")
RING, PLACE, COUNT = 0x1000, 0x10000, 16


# [memory
class Memory:
    """Takes an address in every clock. The first word of an answer comes `latency` clocks later, then one word in every clock."""

    def __init__(self, dut, latency):
        self.dut, self.latency, self.ram = dut, latency, bytearray(2 ** 20)
        self.reads, self.answers, self.t = collections.deque(), collections.deque(), 0
        self.on_state = lambda a: None                     # called when a state word has been written
        self.task = cocotb.start_soon(self.run())

    async def run(self):
        d, writes, words = self.dut, collections.deque(), collections.deque()
        d.m_axi_arready.value = d.m_axi_awready.value = d.m_axi_wready.value = 1
        d.m_axi_rresp.value = d.m_axi_bresp.value = 0
        while True:
            r = self.reads[0] if self.reads and self.reads[0][0] <= self.t else None
            b = self.answers[0] if self.answers and self.answers[0][0] <= self.t else None
            d.m_axi_rvalid.value, d.m_axi_bvalid.value = r is not None, b is not None
            if r:
                _, address, d.m_axi_rlast.value, d.m_axi_rid.value = r
                d.m_axi_rdata.value = int.from_bytes(self.ram[address:address + 4], "little")
            if b:
                d.m_axi_bid.value = b[1]
            await RisingEdge(d.clk)
            if r and int(d.m_axi_rready.value):
                self.reads.popleft()
            if b:
                self.answers.popleft()
            if int(d.m_axi_arvalid.value):
                a, n = int(d.m_axi_araddr.value), int(d.m_axi_arlen.value) + 1
                self.reads.extend((self.t + self.latency, a + 4 * k, k == n - 1, int(d.m_axi_arid.value)) for k in range(n))
            if int(d.m_axi_awvalid.value):
                writes.append((int(d.m_axi_awaddr.value), int(d.m_axi_awid.value)))
            if int(d.m_axi_wvalid.value):
                words.append(int(d.m_axi_wdata.value))
            if writes and words:                                # only state words are written here
                a, ident = writes.popleft()
                self.ram[a:a + 4] = words.popleft().to_bytes(4, "little")
                self.answers.append((self.t + self.latency, ident))
                self.on_state(a)
            await FallingEdge(d.clk)
            self.t += 1
# ]memory


async def measure(dut, latency, size, receiver, packets=40, wave=None):
    """A program that is never late: the ring always has a next job. Percent of the clocks for `packets` packets."""
    d = dut
    d.resetn.value = d.s_axis_tvalid.value = d.m_axis_tready.value = 0
    await Timer(1, "ns")
    m = Memory(d, latency)
    bus = AxiLiteMaster(AxiLiteBus.from_prefix(d, "s_axi"), d.clk, d.resetn, reset_active_level=False)
    await ClockCycles(d.clk, 6)
    d.resetn.value = 1
    await ClockCycles(d.clk, 6)

    def job(k):
        m.ram[RING + 16 * k:RING + 16 * k + 16] = struct.pack("<IIII", PLACE + 4096 * k, size, OWN, 0)
    for k in range(COUNT):
        job(k)
    m.on_state = lambda a: job((a - RING) // 16)               # the program gives a finished descriptor back at once
    for a, v in ((TX_RING, RING), (TX_COUNT, COUNT), (CONTROL, 1)):
        await bus.write_dword(a, v)
    done, t, stalled, rec = 0, 0, 0, None
    while done < packets + 8:
        await FallingEdge(d.clk)
        t += 1
        d.m_axis_tready.value = receiver(t)
        valid, ready = int(d.m_axis_tvalid.value), int(d.m_axis_tready.value)
        stalled += 4 <= done < 4 + packets and valid and not ready
        if valid and ready and int(d.m_axis_tlast.value):
            done += 1
            if done == 4:
                cocotb.start_soon(bus.write_dword(MON_RUN, 1))
            if wave and done == 5:                              # some clocks around the border of two packets
                rec = Recorder(wave, clk=d.clk, arvalid=d.m_axi_arvalid, araddr=d.m_axi_araddr, arid=d.m_axi_arid, rvalid=d.m_axi_rvalid, rready=d.m_axi_rready, rlast=d.m_axi_rlast, rid=d.m_axi_rid,
                               awvalid=d.m_axi_awvalid, wvalid=d.m_axi_wvalid, bvalid=d.m_axi_bvalid, tvalid=d.m_axis_tvalid, tlast=d.m_axis_tlast)
            if rec and done == 7:
                rec.stop()
                rec = None
            if done == 4 + packets:
                cocotb.start_soon(bus.write_dword(MON_RUN, 0))
    v = dict(zip(NAMES, [await bus.read_dword(a) for a in MON]))
    assert v["clocks"] == v["beats"] + v["no_data"] + v["no_room"] + v["nothing"]
    assert not await bus.read_dword(STATUS) & 1
    await bus.write_dword(CONTROL, 0)                          # no burst may be on its way when the next run begins
    d.m_axis_tready.value = 1
    await ClockCycles(d.clk, 4000)
    m.task.cancel()
    return {**v, **{n + "_pc": round(100 * v[n] / v["clocks"], 1) for n in NAMES[1:5]}, "wait": round(v["latency"] / v["bursts"], 1), "stalled_pc": round(100 * stalled / v["clocks"], 1),
            "mbs": round(size * packets / (v["clocks"] * 10e-9) / 1e6, 1)}


@cocotb.test(skip=TOP != "dma")
async def one_direction(dut):
    logging.getLogger("cocotb").setLevel(logging.WARNING)
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start(start_high=False))
    fast, half = (lambda t: 1), (lambda t: t % 2)
    out = {}
    for name, latency, size, receiver in (("5", 5, 1024, fast), ("30", 30, 1024, fast), ("100", 100, 1024, fast), ("30-4096", 30, 4096, fast), ("30-half", 30, 1024, half), ("40-2048", 40, 2048, fast)):
        out[name] = await measure(dut, latency, size, receiver, 16 if size == 4096 else 40, f"where-{'ahead' if AHEAD else 'ring'}-{name}" if name in ("5", "30") else None)
    fact("where.ahead" if AHEAD else "where.ring", out)


@cocotb.test(skip=TOP != "axis_watch")
async def every_clock_has_a_reason(dut):
    """Random valid and ready: the block counts the same as a few lines of Python."""
    d, rng = dut, random.Random(17)
    d.rst.value, d.run.value, d.axis_tvalid.value, d.axis_tready.value = 1, 0, 0, 0
    cocotb.start_soon(Clock(d.clk, 10, unit="ns", impl="gpi").start(start_high=False))
    await ClockCycles(d.clk, 3)
    await FallingEdge(d.clk)
    d.rst.value = 0
    clocks = words = no_receiver = no_sender = longest = pause = 0
    for _ in range(3000):
        run, valid, ready = rng.random() < 0.95, rng.random() < 0.7, rng.random() < 0.4
        d.run.value, d.axis_tvalid.value, d.axis_tready.value = run, valid, ready
        if run:
            clocks += 1
            words += valid and ready
            no_receiver += valid and not ready
            no_sender += not valid
            pause = pause + 1 if valid and not ready else 0
            longest = max(longest, pause)
        await FallingEdge(d.clk)
    d.run.value = 0
    assert [int(getattr(d, n).value) for n in ("clocks", "words", "no_receiver", "no_sender", "longest")] == [clocks, words, no_receiver, no_sender, longest]
    assert clocks == words + no_receiver + no_sender and longest > 5
