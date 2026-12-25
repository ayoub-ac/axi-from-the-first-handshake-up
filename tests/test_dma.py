"""The DMA with its two rings, as a driver would use it: descriptors in an AxiRam, registers over AXI4-Lite."""
import logging
import random
import struct

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, RisingEdge, Timer
from cocotbext.axi import AxiBus, AxiLiteBus, AxiLiteMaster, AxiRam

from stream import Sink, Source, strict

ID, CONTROL, STATUS, EVENTS, ENABLE, IRQ_COUNT, IRQ_TIME = range(0, 28, 4)
TX_RING, TX_COUNT, TX_KICK, TX_INDEX, RX_RING, RX_COUNT, RX_KICK, RX_INDEX, RX_PACKETS = range(0x1C, 0x40, 4)
OWN = 1 << 31


def pauses(seed, p):
    rng = random.Random(seed)
    while True:
        yield rng.random() < p


async def bench(dut):
    dut.resetn.value = dut.s_axis_tvalid.value = dut.m_axis_tready.value = 0
    await Timer(1, "ns")
    t = Bench(dut)
    await t.reset()
    return t


class Bench:
    def __init__(self, dut):
        logging.getLogger("cocotb").setLevel(logging.WARNING)
        self.dut = dut
        cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start(start_high=False))
        self.bus = AxiLiteMaster(AxiLiteBus.from_prefix(dut, "s_axi"), dut.clk, dut.resetn, reset_active_level=False)
        self.ram = AxiRam(AxiBus.from_prefix(dut, "m_axi"), dut.clk, dut.resetn, reset_active_level=False, size=2 ** 20)

    async def reset(self):
        d = self.dut
        await ClockCycles(d.clk, 4)
        d.resetn.value = 1
        await ClockCycles(d.clk, 2)
        assert await self.get(ID) == 0x444D0100

    async def get(self, a):
        return await self.bus.read_dword(a)

    async def put(self, a, v):
        await self.bus.write_dword(a, v)

    def tell(self, at, address, size, state=OWN):
        self.ram.write(at, struct.pack("<IIII", address, size, state, 0))

    def state(self, at):
        return struct.unpack("<I", self.ram.read(at + 8, 4))[0]


@cocotb.test()
async def both_rings(dut):
    """300 packets in each direction at the same time through rings of 8, with a program that is sometimes late."""
    await both_ways(dut, 300)


@cocotb.test()
async def strict_memory(dut):
    """The same with a memory that waits for WVALID before it takes an address. AXI allows this."""
    await both_ways(dut, 40, waits_for_data=True)


# [loop
async def both_ways(dut, packets, waits_for_data=False):
    t = await bench(dut)
    rng, N = random.Random(11), 8
    ring = {"tx": 0x1000, "rx": 0x2000}
    buf = {"tx": 0x10000, "rx": 0x40000}
    out = [rng.randbytes(rng.randint(1, 1500)) for _ in range(packets)]
    into = [rng.randbytes(rng.randint(1, 1500)) for _ in range(packets)]
    for c, p in ((t.ram.write_if.aw_channel, 0.2), (t.ram.write_if.w_channel, 0.2), (t.ram.write_if.b_channel, 0.5), (t.ram.read_if.ar_channel, 0.2), (t.ram.read_if.r_channel, 0.2)):
        c.set_pause_generator(pauses(rng.random(), p))
    if waits_for_data:
        t.ram.write_if.aw_channel.set_pause_generator(strict(dut.m_axi_wvalid))
    sent = []
    cocotb.start_soon(Sink(dut, "m_axis").run(sent, lambda r=random.Random(1): r.random() < 0.2))

    async def feed():
        r = random.Random(2)
        for p in into:
            await Source(dut, "s_axis").send(p, lambda: r.random() < 0.2)
    for k in range(N):
        t.tell(ring["rx"] + 16 * k, buf["rx"] + 2048 * k, 2048)
        t.tell(ring["tx"] + 16 * k, 0, 0, 0)
    for a, v in ((TX_RING, ring["tx"]), (TX_COUNT, N), (RX_RING, ring["rx"]), (RX_COUNT, N), (IRQ_COUNT, 4), (IRQ_TIME, 3000), (ENABLE, 7), (CONTROL, 3)):
        await t.put(a, v)
    cocotb.start_soon(feed())
    got, head, tail, rx, calls = [], 0, 0, 0, 0
    r = random.Random(3)
    while len(got) < packets or tail < packets:
        for _ in range(200000):
            if int(dut.irq.value):
                break
            await RisingEdge(dut.clk)
            if head - tail < N and head < packets:
                break
        else:
            raise AssertionError(f"time is over: {len(got)} in, {tail} out")
        if r.random() < 0.1:
            await ClockCycles(dut.clk, 4000)               # the program is busy elsewhere
        events = await t.get(EVENTS)
        await t.put(EVENTS, events)
        assert not events & 4
        calls += 1
        while tail < head and not t.state(ring["tx"] + 16 * (tail % N)) & OWN:
            tail += 1
        while head - tail < N and head < packets:
            k = head % N
            t.ram.write(buf["tx"] + 2048 * k, out[head])
            t.tell(ring["tx"] + 16 * k, buf["tx"] + 2048 * k, len(out[head]))
            head += 1
            await t.put(TX_KICK, 1)
        while len(got) < packets and not (s := t.state(ring["rx"] + 16 * (rx % N))) & OWN:
            k = rx % N
            got.append(t.ram.read(buf["rx"] + 2048 * k, s & 0xFFFFFF))
            t.tell(ring["rx"] + 16 * k, buf["rx"] + 2048 * k, 2048)
            rx += 1
            await t.put(RX_KICK, 1)
    assert got == into
    await ClockCycles(dut.clk, 3000)
    assert sent == out
    assert await t.get(RX_PACKETS) == packets
# ]loop


@cocotb.test()
async def too_long(dut):
    """A packet that is longer than its buffer is cut, marked, and does not touch the bytes behind the buffer."""
    t = await bench(dut)
    t.tell(0x100, 0x1000, 64)
    t.tell(0x110, 0x2000, 64)
    t.ram.write(0x1040, b"\xEE" * 64)
    for a, v in ((RX_RING, 0x100), (RX_COUNT, 2), (IRQ_COUNT, 1), (CONTROL, 2)):
        await t.put(a, v)
    long, short = bytes(range(200)), b"next one"
    await Source(dut, "s_axis").send(long)
    await Source(dut, "s_axis").send(short)
    await ClockCycles(dut.clk, 300)
    assert t.state(0x100) == 1 << 29 | 64 and t.ram.read(0x1000, 128) == long[:64] + b"\xEE" * 64
    assert t.state(0x110) == len(short) and t.ram.read(0x2000, len(short)) == short
    assert await t.get(STATUS) == 2 and await t.get(EVENTS) == 2
