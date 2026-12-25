"""The ring of descriptors, looked at closely (Chapter 14): one descriptor from the program to the DMA and back, the moment of the kick, switching off, a restart."""
import os

import cocotb
from cocotb.simtime import get_sim_time
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge

from book import fact
from stream import Sink, Source
from test_dma import CONTROL, ENABLE, EVENTS, IRQ_COUNT, IRQ_TIME, OWN, RX_COUNT, RX_INDEX, RX_KICK, RX_RING, STATUS, TX_COUNT, TX_KICK, TX_RING, bench

RING, PLACE = 0x1000, 0x10000
AHEAD = "AHEAD" in os.environ


async def watch(dut, log):
    """Every address and every group of words on the port to the memory, with their times in ns."""
    d, asked, words = dut, [], None
    while True:
        await RisingEdge(d.clk)
        now = get_sim_time("ns")
        if int(d.m_axi_arvalid.value) and int(d.m_axi_arready.value):
            asked.append((now, int(d.m_axi_araddr.value)))
        if int(d.m_axi_rvalid.value) and int(d.m_axi_rready.value):
            if words is None:
                words = [asked.pop(0), now]
            if int(d.m_axi_rlast.value):
                log.append(["read", words[0][1], words[0][0], words[1] - 10, now])
                words = None
        if int(d.m_axi_awvalid.value) and int(d.m_axi_awready.value):
            log.append(["write", int(d.m_axi_awaddr.value), now, None, None])
        if int(d.m_axi_wvalid.value) and int(d.m_axi_wready.value):
            k = next(x for x in log if x[0] == "write" and x[4] is None)
            k[3] = k[3] or now - 10
            if int(d.m_axi_wlast.value):
                k[4] = now
        if int(d.m_axi_bvalid.value):
            log.append(["answer", 0, now, now - 10, now])


# [life
@cocotb.test()
async def life_of_a_descriptor(dut):
    """For the figure: the program fills a descriptor, a packet of 64 words arrives 1 us later, and the descriptor comes back."""
    t = await bench(dut)
    log, d = [], dut
    t.tell(RING, 0, 0, 0)
    for a, v in ((RX_RING, RING), (RX_COUNT, 8), (IRQ_COUNT, 1), (ENABLE, 2), (CONTROL, 2)):
        await t.put(a, v)
    await ClockCycles(d.clk, 20)
    assert await t.get(STATUS) == 2                    # the ring waits
    cocotb.start_soon(watch(dut, log))
    t0 = get_sim_time("ns")
    t.tell(RING, PLACE, 1024)
    await t.put(RX_KICK, 1)
    kick = get_sim_time("ns")
    await ClockCycles(d.clk, 40)
    begin = get_sim_time("ns")
    cocotb.start_soon(Source(dut, "s_axis").send(bytes(256)))
    while not int(d.irq.value):
        await FallingEdge(d.clk)
    irq = get_sim_time("ns")
    assert t.state(RING) == 256
    if not AHEAD:
        fact("ring.life", {"tell": t0, "kick": kick, "packet": begin, "irq": irq, "bus": log})
# ]life


# [kick
@cocotb.test()
async def kick_at_any_moment(dut):
    """The program gives a new descriptor while the DMA looks for one: 60 runs, each time one clock later."""
    t = await bench(dut)
    asleep = []
    t.ram.read_if.r_channel.set_pause_generator(slow())       # a memory that needs some time
    sent = []
    cocotb.start_soon(Sink(dut, "m_axis").run(sent))
    for a, v in ((TX_RING, RING), (TX_COUNT, 8)):
        await t.put(a, v)
    for wait in range(60):
        await t.put(CONTROL, 0)
        await ClockCycles(dut.clk, 60)
        t.tell(RING, PLACE, 8, 0)
        await t.put(CONTROL, 1)                                # it looks and finds nothing ...
        await ClockCycles(dut.clk, wait)
        t.tell(RING, PLACE, 8)                                 # ... and now there is a job
        await t.put(TX_KICK, 1)
        await ClockCycles(dut.clk, 200)
        if t.state(RING) & OWN:
            asleep.append(wait)
    assert not asleep, f"the DMA sleeps beside a job after {asleep} clocks"
    assert len(sent) == 60
# ]kick


def slow():
    """Of 12 clocks, the memory answers in 4."""
    while True:
        for k in range(12):
            yield k < 8


@cocotb.test()
async def off_means_between_two_jobs(dut):
    """RX_ON = 0 does not stop a job that has begun: the next packet still goes into its buffer (with AHEAD also the job in reserve). Then the ring is off and begins at 0 again."""
    t = await bench(dut)
    for k in range(4):
        t.tell(RING + 16 * k, PLACE + 64 * k, 64)
    for a, v in ((RX_RING, RING), (RX_COUNT, 4), (CONTROL, 2)):
        await t.put(a, v)
    await Source(dut, "s_axis").send(b"one ")
    await ClockCycles(dut.clk, 40)
    assert t.state(RING) == 4 and await t.get(RX_INDEX) == 1
    await t.put(CONTROL, 0)
    await ClockCycles(dut.clk, 40)
    await Source(dut, "s_axis").send(b"two ")
    await ClockCycles(dut.clk, 40)
    assert t.state(RING + 16) == 4 and t.ram.read(PLACE + 64, 4) == b"two "
    if AHEAD:
        await Source(dut, "s_axis").send(b"more")
        await ClockCycles(dut.clk, 40)
    first = 3 if AHEAD else 2
    assert await t.get(RX_INDEX) == 0 and t.state(RING + 16 * first) == OWN
    await t.put(CONTROL, 2)                                    # descriptor 0 still belongs to the program
    await ClockCycles(dut.clk, 40)
    cocotb.start_soon(Source(dut, "s_axis").send(b"tree"))
    await ClockCycles(dut.clk, 200)
    assert await t.get(STATUS) == 2 and not int(dut.s_axis_tready.value) and t.state(RING + 16 * first) == OWN


@cocotb.test()
async def kick_before_the_owner(dut):
    """The wrong order in the program: first the kick, then the state word. The DMA looks too early and sleeps until the next kick."""
    t = await bench(dut)
    sent = []
    cocotb.start_soon(Sink(dut, "m_axis").run(sent))
    for a, v in ((TX_RING, RING), (TX_COUNT, 8), (CONTROL, 1)):
        await t.put(a, v)
    await ClockCycles(dut.clk, 40)
    await t.put(TX_KICK, 1)
    await ClockCycles(dut.clk, 20)
    t.tell(RING, PLACE, 8)
    await ClockCycles(dut.clk, 1000)
    assert not sent and t.state(RING) == OWN
    await t.put(TX_KICK, 1)
    await ClockCycles(dut.clk, 100)
    assert len(sent) == 1


@cocotb.test()
async def ring_of_one(dut):
    """One descriptor alone: every packet is sent once, also when the program needs some time to look at the state."""
    t = await bench(dut)
    sent = []
    cocotb.start_soon(Sink(dut, "m_axis").run(sent))
    for a, v in ((TX_RING, RING), (TX_COUNT, 1), (CONTROL, 1)):
        await t.put(a, v)
    for k in range(5):
        t.ram.write(PLACE, bytes([k] * 100))
        t.tell(RING, PLACE, 100)
        await t.put(TX_KICK, 1)
        while t.state(RING) & OWN:
            await RisingEdge(dut.clk)
        await ClockCycles(dut.clk, 100)
    assert [p[0] for p in sent] == [0, 1, 2, 3, 4], f"these packets were sent: {[p[0] for p in sent]}"


@cocotb.test()
async def size_zero(dut):
    """A descriptor without bytes stops the ring for ever, because the engine never says done."""
    t = await bench(dut)
    sent = []
    cocotb.start_soon(Sink(dut, "m_axis").run(sent))
    for k, size in enumerate((8, 0, 8)):
        t.tell(RING + 16 * k, PLACE, size)
    for a, v in ((TX_RING, RING), (TX_COUNT, 8), (CONTROL, 1)):
        await t.put(a, v)
    await ClockCycles(dut.clk, 3000)
    assert len(sent) == 1 and [t.state(RING + 16 * k) >> 31 for k in range(3)] == [0, 1, 1] and not await t.get(STATUS) & 1


# [gather
@cocotb.test()
async def one_interrupt_for_many(dut):
    """IRQ_COUNT = 4 and IRQ_TIME = 5 us: ten packets, one every microsecond, make three interrupts."""
    t = await bench(dut)
    done, irq = [], []
    for k in range(16):
        t.tell(RING + 16 * k, PLACE + 1024 * k, 1024)
    for a, v in ((RX_RING, RING), (RX_COUNT, 16), (IRQ_COUNT, 4), (IRQ_TIME, 500), (ENABLE, 2), (CONTROL, 2)):
        await t.put(a, v)

    async def program():
        while True:
            while not int(dut.irq.value):
                await FallingEdge(dut.clk)
            irq.append([get_sim_time("ns"), len(done)])
            await ClockCycles(dut.clk, 50)
            await t.put(EVENTS, 2)
            while int(dut.irq.value):
                await FallingEdge(dut.clk)

    async def states():
        for k in range(10):
            while t.state(RING + 16 * k) & OWN:
                await RisingEdge(dut.clk)
            done.append(get_sim_time("ns"))
    cocotb.start_soon(program())
    cocotb.start_soon(states())
    for _ in range(10):
        cocotb.start_soon(Source(dut, "s_axis").send(bytes(64)))
        await ClockCycles(dut.clk, 100)
    await ClockCycles(dut.clk, 700)
    assert [n for _, n in irq] == [4, 8, 10]
    assert 5000 < irq[2][0] - done[8] < 5100
    if not AHEAD:
        fact("ring.gather", {"done": [x - done[0] for x in done], "irq": [x - done[0] for x, _ in irq]})
# ]gather
