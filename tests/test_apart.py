"""Tests and recordings of Chapters 4 and 5: the places where streams meet, and the exercises."""
import os
import random

import cocotb
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge

from book import Recorder, fact
from stream import Sink, Source
from test_stream import sometimes, start, until

TOP = os.environ.get("TOP")


# [deadlock
@cocotb.test(skip=TOP != "sum_first")
async def longest_packet(dut):
    """Packets that become longer by one word each time: the first one that never comes out shows how much the FIFO must hold."""
    await start(dut)
    longest = 0
    for words in range(1, 80):
        sent, got = random.Random(words).randbytes(4 * words), []
        tasks = [cocotb.start_soon(Source(dut, "s_axis").send(sent)), cocotb.start_soon(Sink(dut, "m_axis").run(got))]
        await ClockCycles(dut.clk, 4 * words + 60)
        for t in tasks:
            t.cancel()
        if not got:
            break
        total = sum(int.from_bytes(sent[k:k + 4], "little") for k in range(0, len(sent), 4)) % 2 ** 32
        assert got == [total.to_bytes(4, "little") + sent]
        longest = words
    assert int(dut.s_axis_tvalid.value) and not int(dut.s_axis_tready.value) and not int(dut.m_axis_tvalid.value)
    fact(f"copy.longest.{2 ** (len(dut.waiting) - 1)}", {"words": longest, "waiting": int(dut.waiting.value)})
    assert longest == 2 ** (len(dut.waiting) - 1) + 1
# ]deadlock


@cocotb.test(skip=TOP != "axis_down")
async def bytes_without_a_gap(dut):
    """For Figure 4.1: packets of 6, 3 and 4 bytes leave in 13 clocks one after the other, with one pause of the receiver."""
    d = dut
    d.s_axis_tdata.value = d.s_axis_tkeep.value = d.s_axis_tlast.value = 0
    await start(d)
    rec = Recorder("down", **{n: getattr(d, n) for n in ("clk", "s_axis_tdata", "s_axis_tkeep", "s_axis_tlast", "s_axis_tvalid", "s_axis_tready", "m_axis_tdata", "m_axis_tlast", "m_axis_tvalid", "m_axis_tready")})
    src, got, clocks = Source(d, "s_axis"), [], []
    d.m_axis_tready.value = 1

    async def send():
        for p in (range(0xA0, 0xA6), range(0xB0, 0xB3), range(0xC0, 0xC4)):
            await src.send(bytes(p))
    cocotb.start_soon(send())
    for k in range(17):
        d.m_axis_tready.value = k != 9
        await RisingEdge(d.clk)
        if int(d.m_axis_tvalid.value) and int(d.m_axis_tready.value):
            got.append(int(d.m_axis_tdata.value))
            clocks.append(k)
        await FallingEdge(d.clk)
    rec.stop()
    assert bytes(got) == bytes([*range(0xA0, 0xA6), *range(0xB0, 0xB3), *range(0xC0, 0xC4)])
    assert clocks[-1] - clocks[0] == 13, clocks


@cocotb.test(skip=TOP != "axis_mux")
async def two_packets_wait(dut):
    """For Figure 4.2: sender 0 has packets of 7 words, sender 1 has packets of 2 words, and both always have something."""
    d = dut
    await start(d)
    rec = Recorder("mux", **{n: getattr(d, n) for n in ("clk", "s_axis_tlast", "s_axis_tvalid", "s_axis_tready", "m_axis_tdata", "m_axis_tlast", "m_axis_tvalid", "m_axis_tready", "busy", "who")})
    size, word, n = (7, 2), [0, 0], [0, 0]
    ready = [0, 0]
    d.m_axis_tready.value = 1
    d.s_axis_tkeep.value = 255
    for k in range(48):
        valid = (k >= 2) | (k >= 5) << 1
        d.s_axis_tvalid.value = valid
        d.s_axis_tlast.value = sum((word[i] == size[i] - 1) << i for i in (0, 1))
        d.s_axis_tdata.value = sum((i << 16 | n[i] << 8 | word[i]) << 32 * i for i in (0, 1))
        await RisingEdge(d.clk)
        ready = [int(d.s_axis_tready.value) >> i & valid >> i & 1 for i in (0, 1)]
        await FallingEdge(d.clk)
        for i in (0, 1):
            word[i] += ready[i]
            if word[i] == size[i]:
                word[i], n[i] = 0, n[i] + 1
    rec.stop()


@cocotb.test(skip=TOP != "axis_copy")
async def one_after_the_other(dut):
    """For Figure 4.3: five words for two receivers that are ready at different times."""
    d = dut
    await start(d)
    rec = Recorder("copy", **{n: getattr(d, n) for n in ("clk", "s_axis_tvalid", "s_axis_tready", "m_axis_tvalid", "m_axis_tready", "had")})
    word, got = 0, ([], [])
    ready = (1, 1, 0, 1, 1, 0, 0, 1, 1), (1, 0, 0, 1, 0, 1, 1, 1, 1)
    await FallingEdge(d.clk)
    for k in range(9):
        d.s_axis_tvalid.value = word < 5
        d.m_axis_tready.value = ready[0][k] | ready[1][k] << 1
        await RisingEdge(d.clk)
        v, moved = int(d.m_axis_tvalid.value), int(d.s_axis_tready.value) and word < 5
        for i in (0, 1):
            if v >> i & 1 and ready[i][k]:
                got[i].append(word)
        await FallingEdge(d.clk)
        word += moved
    rec.stop()
    assert got[0] == got[1] == [0, 1, 2, 3, 4], got


@cocotb.test(skip=TOP != "axis_copy_n")
async def all_get_everything(dut):
    """Exercise 4.5: three receivers with their own pauses, shy for every second word."""
    await start(dut)
    n = len(dut.m_axis_tvalid)
    rng, got, word = random.Random(45), [[] for _ in range(n)], 0
    for _ in range(20_000):
        if word == 500:
            break
        valid, ready = rng.random() < 0.7 or int(dut.s_axis_tvalid.value), rng.randrange(2 ** n)
        if word % 2:
            ready &= int(dut.m_axis_tvalid.value)
        dut.s_axis_tvalid.value, dut.m_axis_tready.value = valid, ready
        await RisingEdge(dut.clk)
        for k in range(n):
            if int(dut.m_axis_tvalid.value) >> k & 1 and ready >> k & 1:
                got[k].append(word)
        moved = valid and int(dut.s_axis_tready.value)
        await FallingEdge(dut.clk)
        if moved:
            word += 1
            dut.s_axis_tvalid.value = 0
    assert got == [list(range(500))] * n


@cocotb.test(skip=TOP not in ("axis_mux", "axis_mux_fast"))
async def clocks_for_a_packet(dut):
    """Exercise 4.6: senders that always have a packet of two words; how many clocks do 30 packets need?"""
    await start(dut)
    n = len(dut.s_axis_tvalid)
    word, ends = [0] * n, []
    dut.m_axis_tready.value = 1
    dut.s_axis_tkeep.value = 2 ** (4 * n) - 1
    for k in range(200):
        dut.s_axis_tvalid.value = 2 ** n - 1
        dut.s_axis_tlast.value = sum(w << i for i, w in enumerate(word))
        dut.s_axis_tdata.value = sum((i << 8 | w) << 32 * i for i, w in enumerate(word))
        await RisingEdge(dut.clk)
        taken = int(dut.s_axis_tready.value)
        if int(dut.m_axis_tvalid.value) and int(dut.m_axis_tlast.value):
            ends.append((k, int(dut.m_axis_tdata.value) >> 8))
        await FallingEdge(dut.clk)
        word = [w ^ (taken >> i & 1) for i, w in enumerate(word)]
    assert [w for _, w in ends[:9]] == [(i + 1) % n for i in range(9)]
    fact(f"mux.clocks.{TOP}", (ends[30][0] - ends[0][0]) / 30)
