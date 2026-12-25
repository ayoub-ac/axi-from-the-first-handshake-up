"""Tests of the stream blocks of Part I."""
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, with_timeout

from book import fact
from stream import Sink, Source

TOP, PACKETS = os.environ.get("TOP"), os.environ.get("PACKETS") == "1"


def only(*names):
    return dict(skip=TOP not in names)


async def start(dut):
    for n in dir(dut):
        if n.endswith("_tvalid") and n.startswith("s_") or n.endswith("_tready") and n.startswith("m_"):
            getattr(dut, n).value = 0
    dut.rst.value = 1
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    await ClockCycles(dut.clk, 3)
    await FallingEdge(dut.clk)
    dut.rst.value = 0


def sometimes(rng, p):
    return lambda: rng.random() < p


def some_packets(rng, n, longest):
    return [rng.randbytes(rng.randint(1, longest)) for _ in range(n)]


async def until(dut, done, limit=200_000):
    for _ in range(limit):
        if done():
            return
        await RisingEdge(dut.clk)
    raise AssertionError("time is over")


# [same
@cocotb.test(**only("axis_fifo", "axis_up", "axis_down"))
async def same_packets(dut):
    """What goes in comes out, with every mix of pauses on both sides."""
    await start(dut)
    rng = random.Random(1)
    for p_in, p_out in ((0, 0), (0.5, 0), (0, 0.5), (0.5, 0.5), (0.1, 0.9)):
        sent, got = some_packets(rng, 60, 40), []
        sink = cocotb.start_soon(Sink(dut, "m_axis").run(got, sometimes(rng, p_out)))
        for packet in sent:
            while PACKETS and int(dut.count.value) > 50:       # this one never says no, it drops
                await FallingEdge(dut.clk)
            await Source(dut, "s_axis").send(packet, sometimes(rng, p_in))
        await until(dut, lambda: len(got) == len(sent))
        assert got == sent
        sink.cancel()
        await FallingEdge(dut.clk)
# ]same


@cocotb.test(skip=not PACKETS)
async def whole_packets(dut):
    """Complete packets only: no gap inside, and a packet with an error or without room disappears as a whole."""
    await start(dut)
    rng = random.Random(2)
    size = 4 * 2 ** (len(dut.count) - 1)
    # an error, and one that is too long
    got = []
    dut.m_axis_tready.value = 0
    src = Source(dut, "s_axis")
    lost = 0

    async def watch():
        nonlocal lost
        while True:
            await RisingEdge(dut.clk)
            lost += int(dut.dropped.value)
    cocotb.start_soon(watch())
    good = [rng.randbytes(20), rng.randbytes(33), rng.randbytes(7)]
    await src.send(good[0])
    await src.send(rng.randbytes(50), error=True)
    await src.send(good[1])
    await src.send(rng.randbytes(size + 40))
    await src.send(good[2])
    sink = cocotb.start_soon(Sink(dut, "m_axis").run(got))
    await until(dut, lambda: len(got) == 3)
    await ClockCycles(dut.clk, 20)
    assert got == good and lost == 2, (len(got), lost)
    sink.cancel()
    await FallingEdge(dut.clk)
    # a slow sender: the packet still leaves without a gap
    dut.m_axis_tready.value = 1
    packet = rng.randbytes(64)
    cocotb.start_soon(src.send(packet, sometimes(rng, 0.8)))
    await RisingEdge(dut.m_axis_tvalid)
    for k in range(16):
        await RisingEdge(dut.clk)
        assert int(dut.m_axis_tvalid.value), f"gap at word {k}"


@cocotb.test(**only("axis_mux", "axis_mux_fast"))
async def packets_stay_whole(dut):
    """Three senders at the same time: no packet is torn, the order of each sender stays, and nobody waits for more than one packet of each other one."""
    await start(dut)
    rng = random.Random(3)
    n, w = len(dut.s_axis_tvalid), len(dut.m_axis_tdata) // 8
    sent = [[bytes([k]) + rng.randbytes(rng.randint(0, 40)) for _ in range(80)] for k in range(n)]
    show = [(0, 0, 0, 0)] * n
    begun, others = [], 0

    def drive():
        dut.s_axis_tvalid.value = sum(s[0] << k for k, s in enumerate(show))
        dut.s_axis_tlast.value = sum(s[1] << k for k, s in enumerate(show))
        dut.s_axis_tkeep.value = sum(s[2] << k * w for k, s in enumerate(show))
        dut.s_axis_tdata.value = sum(s[3] << 8 * k * w for k, s in enumerate(show))

    async def sender(k):
        nonlocal others
        r = random.Random(k)
        for p in sent[k]:
            for i in range(0, len(p), w):
                while r.random() < 0.3:
                    await FallingEdge(dut.clk)
                part = p[i:i + w]
                show[k] = (1, int(i + w >= len(p)), (1 << len(part)) - 1, int.from_bytes(part, "little"))
                drive()
                taken, before = 0, len(begun)
                while not taken:
                    await RisingEdge(dut.clk)
                    taken = int(dut.s_axis_tready.value) >> k & 1
                    await FallingEdge(dut.clk)
                if i == 0:
                    others = max(others, len(begun) - before)      # packets that were allowed to go first
                    begun.append(k)
                show[k] = (0, 0, 0, 0)
                drive()
    got = []
    cocotb.start_soon(Sink(dut, "m_axis").run(got, sometimes(rng, 0.2)))
    for k in range(n):
        cocotb.start_soon(sender(k))
    await until(dut, lambda: len(got) == 80 * n)
    for k in range(n):
        assert [p for p in got if p[0] == k] == sent[k]
    assert others <= n - 1, f"{others} packets went first"
    longest = run = 0
    for a, b in zip(got[:80], got[1:80]):
        run = run + 1 if a[0] == b[0] else 0
        longest = max(longest, run)
    if TOP == "axis_mux":
        fact("mux.longest", longest + 1)


@cocotb.test(**only("axis_copy"))
async def both_get_everything(dut):
    """Two receivers with their own pauses get the same words, each exactly once. For every second word they are shy."""
    await start(dut)
    rng, got, word = random.Random(4), [[], []], 0
    for _ in range(20_000):
        if word == 500:
            break
        valid, ready = rng.random() < 0.7 or int(dut.s_axis_tvalid.value), rng.randrange(4)
        if word % 2:
            ready &= int(dut.m_axis_tvalid.value)                  # only who sees a word is ready
        dut.s_axis_tvalid.value, dut.m_axis_tready.value = valid, ready
        await RisingEdge(dut.clk)
        for k in (0, 1):
            if int(dut.m_axis_tvalid.value) >> k & 1 and ready >> k & 1:
                got[k].append(word)
        moved = valid and int(dut.s_axis_tready.value)
        await FallingEdge(dut.clk)
        if moved:
            word += 1
            dut.s_axis_tvalid.value = 0
    assert got[0] == got[1] == list(range(500)), f"{word} words, the receivers have {len(got[0])} and {len(got[1])}"


@cocotb.test(**only("axis_shift"))
async def any_first_byte(dut):
    """Packets with 0 to 3 empty bytes in front: keep shows the holes, the bytes stay in order."""
    await start(dut)
    rng = random.Random(5)
    side = Sink(dut, "m_axis")
    for k in range(300):
        packet, n = rng.randbytes(rng.randint(1, 30)), k % 4
        dut.offset.value = n
        cocotb.start_soon(Source(dut, "s_axis").send(packet, sometimes(rng, 0.3)))
        lanes, last = [], 0
        while not last:
            ready = rng.random() < 0.7
            dut.m_axis_tready.value = ready
            await RisingEdge(dut.clk)
            now = side.look()
            await FallingEdge(dut.clk)
            if now and ready:
                data, keep, last = now
                lanes += [b if keep >> i & 1 else None for i, b in enumerate(data)]
        dut.m_axis_tready.value = 0
        assert lanes[:n] == [None] * n and bytes(b for b in lanes if b is not None) == packet
        assert None not in lanes[n:n + len(packet)] and len(lanes) == (n + len(packet) + 3) // 4 * 4
        await FallingEdge(dut.clk)


@cocotb.test(skip=TOP != "axis_check")
async def three_mistakes(dut):
    """A right stream leaves the checker silent; each of three mistakes raises its own flag, and it stays."""
    d = dut
    d.rst.value = 1
    d.axis_tvalid.value = d.axis_tready.value = d.axis_tlast.value = d.axis_tdata.value = 0
    d.axis_tkeep.value = 0
    cocotb.start_soon(Clock(d.clk, 10, unit="ns", impl="gpi").start())

    async def step(valid, ready, data=0, keep=15, last=0):
        d.axis_tvalid.value, d.axis_tready.value, d.axis_tdata.value, d.axis_tkeep.value, d.axis_tlast.value = valid, ready, data, keep, last
        await FallingEdge(d.clk)

    async def reset():
        d.rst.value = 1
        await step(0, 0)
        await FallingEdge(d.clk)
        d.rst.value = 0

    def flags():
        return int(d.taken_back.value), int(d.changed.value), int(d.holes.value)
    await reset()
    rng, waiting = random.Random(5), None
    for _ in range(2000):
        ready = rng.randrange(2)
        now = waiting or (rng.randrange(2), rng.randrange(2 ** 32), *rng.choice(((15, 0), (15, 1), (1, 1), (3, 1), (7, 1))))
        await step(now[0], ready, *now[1:])
        waiting = now if now[0] and not ready else None
    assert flags() == (0, 0, 0)
    for wrong, want in (([(1, 0, 5), (0, 0, 5)], (1, 0, 0)), ([(1, 0, 5), (1, 1, 6)], (0, 1, 0)), ([(1, 1, 5, 5, 1)], (0, 0, 1)), ([(1, 1, 5, 3, 0)], (0, 0, 1))):
        await reset()
        for s in wrong:
            await step(*s)
        await step(0, 1)
        await step(0, 1)
        assert flags() == want, wrong


@cocotb.test(skip=TOP != "packet_check")
async def length_and_number(dut):
    """Exercise 2.6: packets with a jump in the number or with a wrong length raise exactly one flag, all others none."""
    d = dut
    d.rst.value = 1
    d.axis_tvalid.value = d.axis_tready.value = d.axis_tlast.value = d.axis_tdata.value = 0
    cocotb.start_soon(Clock(d.clk, 10, unit="ns", impl="gpi").start())
    for _ in range(3):
        await FallingEdge(d.clk)
    d.rst.value = 0
    rng, number, got, want = random.Random(26), 77, [], []

    async def look():
        while True:
            await FallingEdge(d.clk)
            if int(d.wrong_length.value):
                got.append("length")
            if int(d.wrong_number.value):
                got.append("number")
    cocotb.start_soon(look())
    for k in range(60):
        size = 8 if rng.random() < 0.7 else rng.choice((1, 2, 7, 9, 10, 30))
        if k and rng.random() < 0.2:
            number += rng.randrange(1, 5)
            want.append("number")
        if size != 8:
            want.append("length")
        for i in range(size):
            moved = False
            while not moved:
                moved = rng.random() < 0.6
                d.axis_tvalid.value = rng.randrange(2) if not moved else 1
                d.axis_tready.value = moved and 1 or 0
                d.axis_tdata.value = number if i == 0 else rng.randrange(2 ** 32)
                d.axis_tlast.value = i == size - 1
                await FallingEdge(d.clk)
        number += 1
    d.axis_tvalid.value = 0
    await ClockCycles(d.clk, 3)
    assert got == want, (got, want)


@cocotb.test(skip=TOP != "packet_count")
async def complete_packets(dut):
    """Exercise 3.5: both events in every combination."""
    dut.rst.value = 1
    dut.came.value = dut.left_out.value = 0
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    for _ in range(3):
        await FallingEdge(dut.clk)
    dut.rst.value = 0
    rng, inside = random.Random(35), 0
    for _ in range(3000):
        came, left = rng.randrange(2), rng.randrange(2) and inside > 0
        dut.came.value, dut.left_out.value = came, int(left)
        inside += came - int(left)
        await FallingEdge(dut.clk)
        assert int(dut.packets.value) == inside


# [holes
@cocotb.test(skip=not PACKETS)
async def never_a_hole(dut):
    """The receiver is too slow, so packets get lost all the time. What arrives must be complete and in order, and each loss is counted."""
    await start(dut)
    rng, got, lost = random.Random(7), [], 0

    async def watch():
        nonlocal lost
        while True:
            await RisingEdge(dut.clk)
            lost += int(dut.dropped.value)
    cocotb.start_soon(watch())
    cocotb.start_soon(Sink(dut, "m_axis").run(got, sometimes(rng, 0.7)))
    sent = some_packets(rng, 150, 120)
    for packet in sent:
        await Source(dut, "s_axis").send(packet, sometimes(rng, 0.3))
    await until(dut, lambda: int(dut.count.value) == 0 and not int(dut.m_axis_tvalid.value))
    await ClockCycles(dut.clk, 3)
    rest = iter(sent)
    assert all(p in rest for p in got), "a packet that nobody has sent"
    assert len(got) + lost == len(sent) and lost > 10, (len(got), lost)
# ]holes
