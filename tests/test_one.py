"""The simple DMA of Chapter 13, as a program would use it: one job for each direction in the registers."""
import logging
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.simtime import get_sim_time
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer
from cocotbext.axi import AxiBus, AxiLiteBus, AxiLiteMaster, AxiRam

from book import Recorder, fact
from stream import Sink, Source, strict

ID, STATUS, EVENTS, IRQ_ENABLE, TX_ADDRESS, TX_SIZE, RX_ADDRESS, RX_ROOM, RX_BYTES = range(0, 36, 4)
TX, RX = 1, 2
TOP = os.environ.get("TOP")


def pauses(seed, p):
    rng = random.Random(seed)
    while True:
        yield rng.random() < p


class Bench:
    def __init__(self, dut):
        logging.getLogger("cocotb").setLevel(logging.WARNING)
        self.dut = dut
        cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start(start_high=False))
        self.bus = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.clk, dut.resetn, reset_active_level=False)
        self.ram = AxiRam(AxiBus.from_prefix(dut, "m_axi"), dut.clk, dut.resetn, reset_active_level=False, size=2 ** 16)

    async def reset(self):
        d = self.dut
        await ClockCycles(d.clk, 4)
        d.resetn.value = 1
        await ClockCycles(d.clk, 2)
        assert await self.get(ID) == 0x4F4E0100

    async def get(self, a):
        return await self.bus.read_dword(a)

    async def put(self, a, v):
        await self.bus.write_dword(a, v)

    async def wait(self, event):
        for _ in range(2000):
            if await self.get(EVENTS) & event:
                await self.put(EVENTS, event)
                return
        raise AssertionError(f"event {event} never comes")


async def bench(dut):
    dut.resetn.value = dut.s_axis_tvalid.value = dut.m_axis_tready.value = 0
    await Timer(1, "ns")
    t = Bench(dut)
    await t.reset()
    return t


@cocotb.test(skip=TOP != "dma_one")
async def both_ways(dut):
    """100 packets of any length in each direction, with pauses everywhere and a memory that waits for WVALID."""
    t = await bench(dut)
    rng, sent = random.Random(13), []
    for c, p in ((t.ram.write_if.w_channel, 0.2), (t.ram.write_if.b_channel, 0.5), (t.ram.read_if.ar_channel, 0.2), (t.ram.read_if.r_channel, 0.2)):
        c.set_pause_generator(pauses(rng.random(), p))
    t.ram.write_if.aw_channel.set_pause_generator(strict(dut.m_axi_wvalid))
    cocotb.start_soon(Sink(dut, "m_axis").run(sent, lambda r=random.Random(1): r.random() < 0.2))
    for _ in range(100):
        out, into = rng.randbytes(rng.randint(1, 1500)), rng.randbytes(rng.randint(1, 1500))
        t.ram.write(0x1000, out)
        await t.put(RX_ADDRESS, 0x4000)
        await t.put(RX_ROOM, 2048)
        await t.put(TX_ADDRESS, 0x1000)
        await t.put(TX_SIZE, len(out))
        assert await t.get(STATUS) & 3
        cocotb.start_soon(Source(dut, "s_axis").send(into, lambda r=random.Random(2): r.random() < 0.2))
        await t.wait(TX)
        await t.wait(RX)
        assert sent[-1] == out and await t.get(RX_BYTES) == len(into)
        assert t.ram.read(0x4000, len(into)) == into and await t.get(STATUS) == 0


# [late
@cocotb.test(skip=TOP != "dma_one")
async def job_comes_late(dut):
    """A packet that is there before its job waits on the stream, and nothing is lost."""
    t = await bench(dut)
    packet = bytes(range(100))
    cocotb.start_soon(Source(dut, "s_axis").send(packet))
    await ClockCycles(dut.clk, 500)
    assert not int(dut.s_axis_tready.value) and int(dut.s_axis_tdata.value) == 0x03020100
    await t.put(RX_ADDRESS, 0x4000)
    await t.put(RX_ROOM, 256)
    await t.wait(RX)
    assert t.ram.read(0x4000, 100) == packet
# ]late


@cocotb.test(skip=TOP != "dma_one")
async def packet_too_long(dut):
    """100 bytes for a room of 64: 64 of them arrive, the rest disappears, and the bytes behind the room stay as they were."""
    t = await bench(dut)
    t.ram.write(0x4040, b"\xEE" * 64)
    packet = bytes(range(100))
    await t.put(RX_ADDRESS, 0x4000)
    await t.put(RX_ROOM, 64)
    await Source(dut, "s_axis").send(packet)
    await t.wait(RX)
    assert await t.get(RX_BYTES) == 64 and await t.get(STATUS) == 1 << 4
    assert t.ram.read(0x4000, 128) == packet[:64] + b"\xEE" * 64
    dut.resetn.value = 0
    await ClockCycles(dut.clk, 4)
    dut.resetn.value = 1
    await ClockCycles(dut.clk, 2)
    assert await t.get(STATUS) == 0                    # the reset value of the table


@cocotb.test(skip=TOP != "dma_one")
async def second_job_too_early(dut):
    """A size that is written while the engine works does not start anything: the job is lost."""
    t = await bench(dut)
    sent = []
    cocotb.start_soon(Sink(dut, "m_axis").run(sent))
    t.ram.write(0x1000, b"A" * 1024)
    t.ram.write(0x2000, b"B" * 64)
    await t.put(TX_ADDRESS, 0x1000)
    await t.put(TX_SIZE, 1024)
    await t.put(TX_ADDRESS, 0x2000)
    await t.put(TX_SIZE, 64)
    assert await t.get(STATUS) == 1
    await ClockCycles(dut.clk, 600)
    assert sent == [b"A" * 1024] and await t.get(STATUS) == 0


@cocotb.test(skip=TOP != "dma_one")
async def size_zero(dut):
    """A job without bytes never ends."""
    t = await bench(dut)
    dut.m_axis_tready.value = 1
    await t.put(TX_ADDRESS, 0x1000)
    await t.put(TX_SIZE, 0)
    await ClockCycles(dut.clk, 5000)
    assert await t.get(STATUS) == 1 and await t.get(EVENTS) == 0


@cocotb.test(skip=TOP != "dma_one")
async def size_before_address(dut):
    """The write of the size starts the engine, so an address that comes later is used only by the next job."""
    t = await bench(dut)
    packet = bytes(range(100))
    await t.put(RX_ADDRESS, 0x4000)
    await t.put(RX_ROOM, 256)
    await Source(dut, "s_axis").send(packet)
    await t.wait(RX)
    t.ram.write(0x4000, bytes(100))
    await t.put(RX_ROOM, 256)
    await t.put(RX_ADDRESS, 0x5000)
    await Source(dut, "s_axis").send(packet)
    await t.wait(RX)
    assert t.ram.read(0x4000, 100) == packet and t.ram.read(0x5000, 100) == bytes(100)


async def receive(t, answer, packets, size=1024):
    """The program: it waits for the interrupt, comes `answer` ns later, and makes the next job. Returns the time of the first and the last word."""
    d = t.dut
    await t.put(IRQ_ENABLE, RX)
    await t.put(RX_ADDRESS, 0x4000)
    await t.put(RX_ROOM, 4096)
    for k in range(packets):
        while not int(d.irq.value):
            await FallingEdge(d.clk)
        if answer:
            await Timer(answer, "ns")
        assert await t.get(RX_BYTES) == size
        await t.put(EVENTS, RX)
        await t.put(RX_ADDRESS, 0x4000 + 4096 * (k % 2))
        await t.put(RX_ROOM, 4096)


# [gap
@cocotb.test(skip=TOP != "dma_one")
async def between_two_packets(dut):
    """Packets without a pause, and a program that needs some time after each interrupt: how much arrives?"""
    t = await bench(dut)
    done, packets = {}, 20

    async def feed(n, size):
        for _ in range(n):
            await Source(dut, "s_axis").send(bytes(size))

    for size, answer in ((1024, 0), (1024, 500), (1024, 1000), (1024, 2000), (1024, 5000), (1024, 20000), (256, 1000), (4096, 1000)):
        job = cocotb.start_soon(receive(t, answer, packets, size))
        while not int(dut.s_axis_tready.value):
            await FallingEdge(dut.clk)
        first = get_sim_time("ns")
        cocotb.start_soon(feed(packets, size))
        await job                                       # one job is open: the next round begins with it
        ns = get_sim_time("ns") - first
        done[f"{size}-{answer}"] = {"ns": round(ns / packets), "mbs": round(size * packets / ns * 1000, 1)}
    fact("one.gap", done)
# ]gap


@cocotb.test(skip=TOP != "dma_one")
async def three_packets(dut):
    """For the figure: three packets of 256 words, and a program that comes 1 us after the interrupt."""
    t = await bench(dut)
    rec = Recorder("one-gap", clk=dut.clk, tvalid=dut.s_axis_tvalid, tready=dut.s_axis_tready, tlast=dut.s_axis_tlast, irq=dut.irq,
                   awvalid=dut.s_axi_awvalid, awready=dut.s_axi_awready, awaddr=dut.s_axi_awaddr, wvalid=dut.m_axi_wvalid, wready=dut.m_axi_wready, bvalid=dut.m_axi_bvalid)
    cocotb.start_soon(receive(t, 1000, 3))

    async def feed():
        for _ in range(3):
            await Source(dut, "s_axis").send(bytes(1024))
    cocotb.start_soon(feed())
    await Timer(12, "us")
    rec.stop()


@cocotb.test(skip=TOP != "job_queue")
async def jobs_in_order(dut):
    """The engine gets every accepted job once and in the right order, and never one while it works."""
    d, rng = dut, random.Random(6)
    d.rst.value, d.put.value, d.busy.value = 1, 0, 0
    d.address.value = d.size.value = 0
    cocotb.start_soon(Clock(d.clk, 10, unit="ns", impl="gpi").start(start_high=False))
    await ClockCycles(d.clk, 3)
    await FallingEdge(d.clk)
    d.rst.value = 0
    given, got = [], []

    async def engine():                               # like axi_read: busy from the clock after start
        while True:
            await RisingEdge(d.clk)
            if int(d.start.value):
                got.append((int(d.at.value), int(d.bytes.value)))
                await FallingEdge(d.clk)
                d.busy.value = 1
                for _ in range(rng.randint(1, 30)):
                    await RisingEdge(d.clk)
                    assert not int(d.start.value)
                await FallingEdge(d.clk)
                d.busy.value = 0
    cocotb.start_soon(engine())
    refused = 0
    for k in range(400):
        full = int(d.full.value)
        d.put.value, d.address.value, d.size.value = 1, k * 64, k + 1
        if full:
            refused += 1
        else:
            given.append((k * 64, k + 1))
        await FallingEdge(d.clk)
        d.put.value = 0
        assert int(d.lost.value) == (refused > 0)
        for _ in range(rng.choice((0, 0, 1, 40))):
            await FallingEdge(d.clk)
    await ClockCycles(d.clk, 500)
    assert got == given and refused > 0
