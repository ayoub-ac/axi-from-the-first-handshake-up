"""Tests of the recorder (Chapters 24 and 25): converters and thermometer are models, the numbers in the packets are checked one by one."""
import os
import random
import struct

import cocotb
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer
from cocotb.simtime import get_sim_time

from book import Recorder, fact
from parts import Adcs7476, Tmp102
from stream import Sink, Source
from test_links import start

TOP = os.environ.get("TOP")


def unpack(p):
    """[number, temperature in degrees, lost, time in ns, samples (a, b)] of a packet of 1040 bytes."""
    number, temperature, lost, clocks = struct.unpack_from("<IhHQ", p)
    return number, temperature / 16, lost, clocks * 10, list(struct.iter_unpack("<HH", p[16:]))


@cocotb.test(skip=TOP != "recorder")
async def packets(dut):
    """Every sample arrives once; when the receiver sleeps, whole packets are missing, and the numbers say how many."""
    dut.run.value = dut.sdata.value = 0
    dut.scl_i.value = dut.sda_i.value = dut.m_axis_tready.value = 1
    await start(dut)
    rng = random.Random(24)
    adc = Adcs7476(dut, [lambda t: rng.randrange(4096)] * 2, 8)
    chip = Tmp102(dut)
    chip.value = -5 * 16 + 3
    out, sleep = [], [False]
    cocotb.start_soon(Sink(dut, "m_axis").run(out, lambda: sleep[0] or rng.random() < 0.5))
    await Timer(400, "us")                    # the first temperature
    dut.run.value = 1
    await Timer(2 * 256 + 100, "us")
    sleep[0] = True
    await Timer(6 * 256, "us")
    sleep[0] = False
    await Timer(2 * 256, "us")
    dut.run.value = 0
    await Timer(2 * 256, "us")
    seen = [unpack(p) for p in out]
    for number, temperature, lost, time, samples in seen:
        assert temperature == -5 + 3 / 16
        assert [list(s) for s in samples] == adc.samples[number * 256:(number + 1) * 256], number
        assert time - seen[0][3] == (number - seen[0][0]) * 256_000
    numbers = [s[0] for s in seen]
    missing = numbers[-1] + 1 - len(numbers)
    assert numbers == sorted(set(numbers)) and 0 < missing == int(dut.lost.value) == seen[-1][2]
    fact("recorder.sleep", {"made": numbers[-1] + 1, "arrived": len(numbers), "numbers": numbers, "lost": missing})


@cocotb.test(skip=TOP != "packet_demo")
async def one_packet(dut):
    """A small packet for the figures: three pairs of samples behind the header, and a receiver that is not always ready."""
    d = dut
    d.run.value, d.valid.value, d.sample.value, d.temperature.value, d.m_axis_tready.value = 1, 0, 0, 21 * 16 + 8, 0
    await start(d)
    names = ("clk", "sample", "valid", "p_tdata", "p_tlast", "p_tvalid", "m_axis_tdata", "m_axis_tkeep", "m_axis_tlast", "m_axis_tvalid", "m_axis_tready", "dropped")
    rec = Recorder("packet", **{n: getattr(d, n) for n in names})
    words = []

    async def pairs():
        await FallingEdge(d.clk)
        for n in range(3):
            d.sample.value, d.valid.value = 0x0A00_0B00 + n * 0x0001_0001, 1
            await FallingEdge(d.clk)
            d.valid.value = 0
            await ClockCycles(d.clk, 8 if n else 7, rising=False)

    async def receiver():
        await RisingEdge(d.m_axis_tvalid)
        for ready in (0, 1, 1, 0, 0, 1, 1, 0, 1, 1, 1, 1, 0):
            await FallingEdge(d.clk)
            d.m_axis_tready.value = ready
            await RisingEdge(d.clk)
            if ready and int(d.m_axis_tvalid.value):
                words.append(int(d.m_axis_tdata.value))
    cocotb.start_soon(pairs())
    await receiver()
    await FallingEdge(d.clk)
    rec.stop()
    assert words[0] == 0 and words[1] == 344 and words[3] == 0 and words[4:] == [0x0A000B00, 0x0A010B01, 0x0A020B02], [hex(w) for w in words]


@cocotb.test(skip=TOP != "packet_demo")
async def no_room(dut):
    """Packets of seven words, a FIFO with 16 words, and a receiver that sleeps: two packets fit, the third one disappears, the fourth one arrives."""
    d = dut
    d.run.value, d.valid.value, d.sample.value, d.temperature.value, d.m_axis_tready.value = 1, 0, 0, 0, 0
    await start(d)
    rec = Recorder("drop", **{n: getattr(d, n) for n in ("clk", "p_tdata", "p_tlast", "p_tvalid", "count", "m_axis_tdata", "m_axis_tlast", "m_axis_tvalid", "m_axis_tready", "dropped")})
    numbers, last = [], True

    async def receiver():
        nonlocal last
        while True:
            await RisingEdge(d.clk)
            if int(d.m_axis_tvalid.value) and int(d.m_axis_tready.value):
                if last:
                    numbers.append(int(d.m_axis_tdata.value))
                last = int(d.m_axis_tlast.value)
    cocotb.start_soon(receiver())
    await ClockCycles(d.clk, 2, rising=False)
    for n in range(12):
        d.valid.value = 1
        await FallingEdge(d.clk)
        d.valid.value = 0
        await ClockCycles(d.clk, 5, rising=False)
        if n == 8:
            d.m_axis_tready.value = 1
    await ClockCycles(d.clk, 14, rising=False)
    rec.stop()
    assert numbers == [0, 1, 3]


@cocotb.test(skip=TOP != "still_there")
async def nobody_listens(dut):
    """Exercise 24.6: it runs while the question is repeated, ends LIMIT clocks after the last one, and at once with a 0."""
    d = dut
    d.ask.value = d.stop.value = 0
    await start(d)

    async def pulse(signal):
        signal.value = 1
        await FallingEdge(d.clk)
        signal.value = 0

    async def clocks_until_off():
        n = 0
        while int(d.run.value):
            await FallingEdge(d.clk)
            n += 1
            assert n < 1000
        return n
    assert not int(d.run.value)
    for _ in range(5):
        await pulse(d.ask)
        await ClockCycles(d.clk, 80, rising=False)
        assert int(d.run.value)
    await pulse(d.ask)
    assert await clocks_until_off() == 100
    await pulse(d.ask)
    await pulse(d.stop)
    assert not int(d.run.value)
