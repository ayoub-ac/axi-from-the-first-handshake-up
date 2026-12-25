"""Tests of the links between chips (Part IV). The chips on the other side are models written from their data sheets."""
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer
from cocotb.simtime import get_sim_time

from book import Recorder, fact
from parts import Adcs7476, Tmp102
from serial_line import packed, slip, unpacked

TOP = os.environ.get("TOP")


async def start(dut):
    dut.rst.value = 1
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    await ClockCycles(dut.clk, 3)
    await FallingEdge(dut.clk)
    dut.rst.value = 0


@cocotb.test(skip=TOP != "spi_adc" or "WAVE" in os.environ)
async def million_samples(dut):
    """Every word is right for all delays that belong to this LATE, and the distance of two samples never changes."""
    late = int(os.environ["LATE"])
    dut.on_i.value = dut.sdata.value = 0
    await start(dut)
    rng, good = random.Random(13), []
    for way in range(0, 41):
        dut.rst.value = 1
        dut.on_i.value = 0
        await ClockCycles(dut.clk, 200)
        dut.rst.value = 0
        adc = Adcs7476(dut, [lambda t: rng.randrange(4096)] * len(dut.sdata), way)
        dut.on_i.value = 1
        ok = True
        for k in range(20):
            await RisingEdge(dut.valid)
            await FallingEdge(dut.clk)
            word = str(dut.sample.value)
            ok &= word == "".join(f"{v:016b}" for v in reversed(adc.samples[k]))
        assert {b - a for a, b in zip(adc.moments, adc.moments[1:])} == {1000}
        if ok:
            good.append(way)
        for t in adc.tasks:
            t.cancel()
    fact(f"adc.late{late}", good)
    assert good == {0: list(range(0, 11)), 1: list(range(5, 21)), 2: list(range(15, 31))}[late], str(good)


@cocotb.test(skip=TOP != "spi_adc" or "WAVE" not in os.environ)
async def one_microsecond(dut):
    """The first two values of one converter with 12 ns of wires, for the figures of Chapter 18."""
    dut.on_i.value = 0
    dut.sdata.value = 0
    await start(dut)
    levels = iter((0xA5C, 0x3C7, 0x111, 0x222))
    adc = Adcs7476(dut, [lambda t: next(levels)], int(os.environ["WAVE"]))
    await FallingEdge(dut.clk)
    rec = Recorder("adc", clk=dut.clk, cs_n=dut.cs_n, sclk=dut.sclk, sdata=dut.sdata, sample=dut.sample, valid=dut.valid)
    dut.on_i.value = 1
    for v in (0xA5C, 0x3C7):
        await RisingEdge(dut.valid)
        await FallingEdge(dut.clk)
        dut._log.info(str(dut.sample.value))
        assert dut.sample.value.to_unsigned() == v
    await ClockCycles(dut.clk, 30)
    rec.stop()
    assert adc.moments[1] - adc.moments[0] == 1000


async def ask(dut):
    await FallingEdge(dut.clk)
    dut.go.value = 1
    await FallingEdge(dut.clk)
    dut.go.value = 0
    for _ in range(300_000):
        await RisingEdge(dut.clk)
        if int(dut.valid.value) or int(dut.failed.value):
            ok, v = int(dut.valid.value), dut.value.value.to_signed()
            await FallingEdge(dut.clk)
            return v if ok else None
    raise AssertionError(f"time is over in step {dut.step.value}")


@cocotb.test(skip=TOP != "tmp102" or "RESETS" in os.environ)
async def thermometer(dut):
    """Values, a slave that stretches the clock, times of the bus, nobody at the address, and a wire that stays low."""
    dut.go.value = 0
    dut.scl_i.value = dut.sda_i.value = 1
    await start(dut)
    chip = Tmp102(dut)
    # the times of the table in the data sheet, measured at every edge
    low, high, last = [], [], {}

    async def measure():
        while True:
            await FallingEdge(dut.scl_i)
            t = get_sim_time("ns")
            if "r" in last:
                high.append(t - last["r"])
            await RisingEdge(dut.scl_i)
            last["r"] = get_sim_time("ns")
            low.append(last["r"] - t)
    cocotb.start_soon(measure())
    for v in (0, 400, -400, 2047, -2048, 1):
        chip.value = v
        assert await ask(dut) == v
        await ClockCycles(dut.clk, 300)
    assert min(low) >= 1300 and min(high) >= 600
    fact("i2c.times", {"low": min(low), "high": min(high)})
    chip.stretch, chip.value = 50_000, 123
    assert await ask(dut) == 123
    chip.stretch = 0
    await ClockCycles(dut.clk, 300)
    chip.address = 0x10
    assert await ask(dut) is None
    chip.address = 0x48
    await ClockCycles(dut.clk, 300)
    assert await ask(dut) == 123


async def cut_off(dut, us):
    """Starts a reading and resets the FPGA after so many microseconds; the chip knows nothing about it."""
    for signal, wait in ((dut.go, 100 * us), (dut.rst, 200)):
        await FallingEdge(dut.clk)
        signal.value = 1
        await FallingEdge(dut.clk)
        signal.value = 0
        await ClockCycles(dut.clk, wait)
    return not int(dut.sda_i.value)


@cocotb.test(skip=TOP != "tmp102" or "RESETS" in os.environ)
async def a_wire_stays_low(dut):
    """The clock stays low: the master gives up in time. Then a reset in the middle of a byte: the chip holds sda, and nine clocks free the bus."""
    dut.go.value = 0
    dut.scl_i.value = dut.sda_i.value = 1
    await start(dut)
    chip = Tmp102(dut)
    chip.scl = 0
    t = get_sim_time("us")
    assert await ask(dut) is None
    fact("i2c.gave_up_us", round(get_sim_time("us") - t))
    chip.scl = 1
    await ClockCycles(dut.clk, 300)
    chip.value = 77
    assert await cut_off(dut, 91)                         # it is sending a 0
    steps = Recorder("i2c-free", scl=dut.scl_i, sda=dut.sda_i, scl_low=dut.scl_low, sda_low=dut.sda_low, step=dut.step, valid=dut.valid)
    assert await ask(dut) == 77
    steps.stop()
    assert int(steps.trace["step"][1][1], 2) == 0         # the nine clocks came first


@cocotb.test(skip=TOP != "tmp102" or "RESETS" in os.environ)
async def one_reading(dut):
    """21.5 degrees, for the figures of Chapter 19."""
    dut.go.value = 0
    dut.scl_i.value = dut.sda_i.value = 1
    await start(dut)
    chip = Tmp102(dut)
    chip.value = 344
    rec, t = Recorder("i2c", scl=dut.scl_i, sda=dut.sda_i, scl_low=dut.scl_low, sda_low=dut.sda_low, step=dut.step, valid=dut.valid), get_sim_time("ns")
    assert await ask(dut) == 344
    fact("i2c.reading_us", round((get_sim_time("ns") - t) / 1000, 1))
    await ClockCycles(dut.clk, 200)
    rec.stop()


@cocotb.test(skip="RESETS" not in os.environ)
async def reset_at_any_moment(dut):
    """137 readings, and each one is cut off by a reset one microsecond later than the one before. The next reading is always right."""
    dut.go.value = 0
    dut.scl_i.value = dut.sda_i.value = 1
    await start(dut)
    chip = Tmp102(dut)
    held, bad = 0, 0
    for us in range(1, 138):
        chip.value = 344
        held += await cut_off(dut, us)
        chip.value = 77
        bad += await ask(dut) != 77
        await ClockCycles(dut.clk, 200)
    fact("i2c.resets", {"moments": 137, "held": held, "bad": bad})
    assert not bad, f"{bad} of 137"


def odd_packets(rng, n):
    """Many zeros, no zeros, and lengths around the 254 bytes of a group."""
    for k in range(n):
        size = rng.choice((1, 2, 3, 10, 40, 250, 251, 252, 253, 254, 255, 256, 508, 600))
        kind = rng.randrange(3)
        yield bytes(rng.choice((0, 0, 1, 255)) if kind == 0 else rng.randint(1, 255) if kind == 1 else rng.randrange(256) for _ in range(size))


@cocotb.test(skip=TOP != "cobs_enc")
async def encoder(dut):
    from stream import Source
    dut.s_axis_tvalid.value = 0
    await start(dut)
    rng, sent, got = random.Random(14), [], bytearray()

    async def line():
        while True:
            ready = rng.random() < 0.7
            dut.m_axis_tready.value = ready
            await RisingEdge(dut.clk)
            if ready and int(dut.m_axis_tvalid.value):
                got.append(int(dut.m_axis_tdata.value))
            await FallingEdge(dut.clk)
    cocotb.start_soon(line())
    for p in odd_packets(rng, 150):
        await Source(dut, "s_axis").send(p, lambda: rng.random() < 0.2)
        sent.append(p)
    await ClockCycles(dut.clk, 2000)
    want = [packed(p) for p in sent]
    parts = [x + b"\0" for x in bytes(got).split(b"\0")[:-1]]
    for k, (a, b) in enumerate(zip(parts, want)):
        assert unpacked(a) == sent[k], (k, len(sent[k]))
        assert len(a) <= len(b) + 1
    assert len(parts) == len(want)


class Line:
    """Puts bytes on the input of cobs_dec and collects (packet, tuser)."""

    def __init__(self, dut):
        self.dut, self.got, self.packet = dut, [], bytearray()

    async def put(self, data, rest=3):
        d = self.dut
        for b in (*data, *[None] * rest):
            d.s_axis_tvalid.value = b is not None
            if b is not None:
                d.s_axis_tdata.value = b
            await RisingEdge(d.clk)
            if int(d.m_axis_tvalid.value):
                self.packet.append(int(d.m_axis_tdata.value))
                if int(d.m_axis_tlast.value):
                    self.got.append((bytes(self.packet), int(d.m_axis_tuser.value)))
                    self.packet.clear()
            await FallingEdge(d.clk)
        d.s_axis_tvalid.value = 0


@cocotb.test(skip=TOP != "cobs_dec")
async def decoder(dut):
    """Good packets arrive. After a broken, a missing or an additional byte, only the packet that was hit is marked."""
    dut.s_axis_tvalid.value = 0
    await start(dut)
    rng, line = random.Random(15), Line(dut)
    wrong = missed = split = 0
    for k, p in enumerate(odd_packets(rng, 200)):
        f = bytearray(packed(p))
        what, at = rng.randrange(5) if k % 2 else 4, rng.randrange(len(f) - 1)
        if what == 0:
            f[at] ^= 1 << rng.randrange(8)
        elif what == 1:
            del f[at]
        elif what == 2:
            f.insert(at, rng.randint(1, 255))
        line.got.clear()
        line.packet.clear()
        await line.put(f)
        if what > 2:
            assert line.got == [(p, 0)], (k, len(p), [(len(a), b) for a, b in line.got])
        else:
            wrong += 1
            assert all(b or a == p for a, b in line.got), k
            missed += not line.got
            split += len(line.got) > 1
    fact("cobs.damaged", {"frames": wrong, "without_a_trace": missed, "two_pieces": split})


@cocotb.test(skip=TOP != "cobs_dec")
async def the_zero_is_lost(dut):
    """Without the zero between them, two packets become one that is marked, and the next one is good. Four small packets for Figure 20.3."""
    dut.s_axis_tvalid.value = 0
    await start(dut)
    rng, line = random.Random(20), Line(dut)
    for a, b, c in zip(*[odd_packets(rng, 60)] * 3):
        line.got.clear()
        await line.put(packed(a)[:-1] + packed(b) + packed(c))
        assert [t for _, t in line.got] == [1, 0] and line.got[1][0] == c
    small = [bytes((k, 0, v)) for k, v in ((1, 0x2A), (2, 0x2B), (3, 0x2C), (4, 0x2D))]
    sent = [bytearray(packed(p)) for p in small]
    del sent[1][3]
    line.got.clear()
    await line.put(b"".join(sent))
    fact("cobs.small", {"wire": [p.hex(" ").upper() for p in sent], "out": [[p.hex(" ").upper(), t] for p, t in line.got]})
    assert [t for _, t in line.got] == [0, 1, 0, 0]


@cocotb.test(skip=TOP != "ddr_pair" or "WAVE" in os.environ)
async def two_chips(dut):
    """Packets go from chip to chip. The two crystals differ by 200 ppm; with a skew of 5 ns the bits are wrong."""
    from stream import Sink, Source
    dut.s_axis_tvalid.value, dut.m_axis_tready.value = 0, 1
    dut.far_clk.value = 0
    cocotb.start_soon(Clock(dut.far_clk, 10002, unit="ps").start(start_high=False))
    await start(dut)
    await ClockCycles(dut.clk, 20)
    await FallingEdge(dut.clk)
    rng, got = random.Random(16), []
    cocotb.start_soon(Sink(dut, "m_axis", dut.far_clk).run(got))
    sent = [bytes(rng.randrange(256) for _ in range(rng.choice((1, 2, 3, 64, 500)))) for _ in range(30)]
    for p in sent:
        await Source(dut, "s_axis").send(p)
        for _ in range(rng.choice((0, 0, 3, 40))):
            await FallingEdge(dut.clk)
    await ClockCycles(dut.clk, 60)
    if abs(int(os.environ["SKEW"])) < 5000:
        assert got == sent
    else:
        assert got != sent


@cocotb.test(skip=TOP != "ddr_pair" or "WAVE" not in os.environ)
async def three_bytes(dut):
    """12, 34 and 56 on the six wires, for the figures of Chapter 21."""
    from stream import Sink, Source
    dut.s_axis_tvalid.value, dut.m_axis_tready.value = 0, 1
    cocotb.start_soon(Clock(dut.far_clk, 10, unit="ns").start(start_high=False))
    await start(dut)
    got = []
    cocotb.start_soon(Sink(dut, "m_axis", dut.far_clk).run(got))
    await ClockCycles(dut.clk, 20)
    await FallingEdge(dut.clk)
    rec = Recorder("ddr", **{n: getattr(dut, n) for n in ("clk", "s_axis_tdata", "s_axis_tvalid", "s_axis_tlast", "s_axis_tready", "pclk", "frame", "d", "pclk_f", "frame_f", "d_f", "m_axis_tdata", "m_axis_tvalid", "m_axis_tlast")})
    await Source(dut, "s_axis").send(bytes((0x12, 0x34, 0x56)))
    await ClockCycles(dut.clk, 30)
    rec.stop()
    assert [p.hex() for p in got] == ["123456"]


@cocotb.test(skip=TOP != "word_find")
async def border(dut):
    """From each of the eight positions the search ends at the right one, and afterwards data never move it."""
    dut.word.value = 0
    await start(dut)
    turns = []
    for first in range(8):
        dut.rst.value = 1
        await FallingEdge(dut.clk)
        dut.rst.value = 0
        shift, pipe, clocks = first, [0] * 3, 0
        while not int(dut.locked.value):
            await RisingEdge(dut.clk)
            shift += int(dut.slip.value)                  # as the ISERDESE2: visible after three words
            pipe = [shift % 8] + pipe[:2]
            bits = f"{0x2C:08b}" * 2
            await FallingEdge(dut.clk)
            dut.word.value = int(bits[pipe[2]:pipe[2] + 8], 2)
            clocks += 1
            assert clocks < 500
        assert shift % 8 == 0
        turns.append(clocks)
        for v in range(256):
            dut.word.value = v
            await FallingEdge(dut.clk)
            assert int(dut.locked.value) and not int(dut.slip.value)
    fact("word_find.clocks", max(turns))


@cocotb.test(skip=TOP != "adc_sum")
async def sums(dut):
    """Each sum of 16 values is right, also the largest one, whatever the pauses are."""
    dut.valid.value = 0
    await start(dut)
    rng, got = random.Random(17), []
    values = [4095] * 16 + [0] * 16 + [rng.randrange(4096) for _ in range(160)]

    async def look():
        while True:
            await FallingEdge(dut.clk)
            if int(dut.sum_ok.value):
                got.append(int(dut.sum.value))
    cocotb.start_soon(look())
    for v in values:
        dut.sample.value, dut.valid.value = v, 1
        await FallingEdge(dut.clk)
        dut.valid.value = 0
        await ClockCycles(dut.clk, rng.choice((0, 0, 1, 5)), rising=False)
    await ClockCycles(dut.clk, 3)
    assert got == [sum(values[k:k + 16]) for k in range(0, len(values), 16)] and got[0] == 65520


@cocotb.test(skip=TOP != "i2c_scan")
async def who_is_there(dut):
    """The thermometer answers at its address and nobody at the 111 others; then it is alone and silent."""
    dut.go.value = 0
    dut.scl_i.value = dut.sda_i.value = 1
    await start(dut)
    chip = Tmp102(dut)
    for address in (0x48, 0x10):
        chip.address = address if address == 0x48 else 0x7F
        await FallingEdge(dut.clk)
        dut.go.value = 1
        await FallingEdge(dut.clk)
        dut.go.value = 0
        t = get_sim_time("us")
        await FallingEdge(dut.busy)
        fact("i2c.scan_us", round(get_sim_time("us") - t))
        assert int(dut.there.value) == (1 << 0x48 if address == 0x48 else 0)


@cocotb.test(skip=TOP != "slip_enc")
async def escapes(dut):
    from stream import Source
    dut.s_axis_tvalid.value = 0
    await start(dut)
    rng, sent, got = random.Random(18), [], bytearray()

    async def line():
        while True:
            ready = rng.random() < 0.7
            dut.m_axis_tready.value = ready
            await RisingEdge(dut.clk)
            if ready and int(dut.m_axis_tvalid.value):
                got.append(int(dut.m_axis_tdata.value))
            await FallingEdge(dut.clk)
    cocotb.start_soon(line())
    for _ in range(200):
        sent.append(bytes(rng.choice((0xC0, 0xDB, 0xDC, 0xDD, rng.randrange(256))) for _ in range(rng.randint(1, 30))))
        await Source(dut, "s_axis").send(sent[-1], lambda: rng.random() < 0.2)
    await ClockCycles(dut.clk, 100)
    assert bytes(got) == b"".join(slip(p) for p in sent)


@cocotb.test(skip=TOP != "word_watch")
async def watch(dut):
    """The place is found although the data contain the training word, two mistakes are forgiven, and a lost border is noticed after three frames."""
    rng, frame = random.Random(19), 32
    dut.word.value = 0
    await start(dut)
    k, shift, spoiled = 5, 0, 0                               # we come in the middle of a frame

    async def words(n):
        """n words of the wire; good after each of them."""
        nonlocal k, spoiled
        out = []
        for _ in range(n):
            w = 0x2C if k % frame == 0 or rng.random() < 0.05 else rng.randrange(256)
            if k % frame == 0 and spoiled:
                w, spoiled = 0x2D, spoiled - 1
            dut.word.value = (w << 1 & 255 | 1) if shift else w
            k += 1
            await FallingEdge(dut.clk)
            out.append(int(dut.good.value))
        return out
    good = await words(frame * 200)
    first = good.index(1)
    assert all(good[first:])
    assert (int(dut.n.value) - k) % frame == 0
    spoiled = 2
    assert all(await words(frame * 5))
    shift = 1                                                 # one bit too much
    good = await words(frame * 3 + 1)
    assert not good[-1]
    shift = 0
    good = await words(frame * 200)
    assert good[-1] and (int(dut.n.value) - k) % frame == 0
