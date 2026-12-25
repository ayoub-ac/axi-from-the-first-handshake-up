"""Tests of the two engines that move data between a stream and the memory. The memory is the AxiRam of cocotbext-axi."""
import logging
import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge
from cocotbext.axi import AxiRamRead, AxiRamWrite, AxiReadBus, AxiWriteBus

from book import fact
from stream import Sink, Source, strict

TOP, SIZE = os.environ.get("TOP"), 2 ** 16


def pauses(seed, p):
    rng = random.Random(seed)
    while True:
        yield rng.random() < p


async def start(dut):
    logging.getLogger("cocotb").setLevel(logging.WARNING)
    dut.start.value = 0
    for n in ("s_axis_tvalid", "m_axis_tready"):
        if hasattr(dut, n):
            getattr(dut, n).value = 0
    dut.rst.value = 1
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    await ClockCycles(dut.clk, 4)


def rules(address, beats, width, longest):
    """What every burst must respect."""
    assert beats <= longest, f"{beats} beats"
    assert address % width == 0
    assert address // 4096 == (address + beats * width - 1) // 4096, f"{address:x} crosses 4 KB"


# [bursts
async def watch(dut, ch, bursts):
    """Notes every request on the address channel and checks it."""
    p = f"m_axi_{ch}"
    while True:
        await RisingEdge(dut.clk)
        if int(getattr(dut, p + "valid").value) and int(getattr(dut, p + "ready").value):
            a, n = int(getattr(dut, p + "addr").value), int(getattr(dut, p + "len").value) + 1
            rules(a, n, len(getattr(dut, "m_axi_wdata" if ch == "aw" else "m_axi_rdata")) // 8, 16)
            bursts.append((a, n))
# ]bursts


@cocotb.test(skip=TOP != "axi_write")
async def into_memory(dut):
    """Packets of any length to any word address: the right bytes change, and no others."""
    await start(dut)
    ram = AxiRamWrite(AxiWriteBus.from_prefix(dut, "m_axi"), dut.clk, dut.rst, size=SIZE)
    bursts, rng, width = [], random.Random(7), len(dut.s_axis_tdata) // 8
    cocotb.start_soon(watch(dut, "aw", bursts))
    await FallingEdge(dut.clk)
    dut.rst.value = 0
    src = Source(dut, "s_axis")
    model = bytearray(SIZE)
    for k in range(150):
        p = rng.choice((0, 0, 0.3, 0.8))
        for ch in (ram.aw_channel, ram.w_channel, ram.b_channel):
            ch.set_pause_generator(pauses(rng.random(), rng.choice((0, 0.3, 0.8))))
        if k % 3 == 2:
            ram.aw_channel.set_pause_generator(strict(dut.m_axi_wvalid))
        n = rng.choice((rng.randint(1, 12), rng.randint(1, 600), rng.randint(1, 5000)))
        at = rng.randrange((SIZE - 5100) // width) * width
        room = rng.choice((n + rng.randint(0, 40), n + 2000, max(width, n // 2))) // width * width + width
        data = rng.randbytes(n)
        await FallingEdge(dut.clk)
        dut.address.value, dut.room.value, dut.start.value = at, room, 1
        await FallingEdge(dut.clk)
        dut.start.value = 0
        cocotb.start_soon(src.send(data, lambda r=random.Random(k), p=p: r.random() < p))
        for _ in range(60000):
            await RisingEdge(dut.clk)
            if int(dut.done.value):
                break
        else:
            raise AssertionError("time is over")
        kept = min(n, room)
        model[at:at + kept] = data[:kept]
        assert int(dut.bytes.value) == kept and int(dut.too_long.value) == (n > room) and not int(dut.failed.value)
        assert ram.read(0, SIZE) == model, f"{n} bytes at {at:x}"


@cocotb.test(skip=TOP != "axi_read")
async def out_of_memory(dut):
    """Any length from any word address, while the memory and the receiver pause."""
    await start(dut)
    ram = AxiRamRead(AxiReadBus.from_prefix(dut, "m_axi"), dut.clk, dut.rst, size=SIZE)
    rng, bursts, width = random.Random(8), [], len(dut.m_axis_tdata) // 8
    model = rng.randbytes(SIZE)
    ram.write(0, model)
    cocotb.start_soon(watch(dut, "ar", bursts))
    await FallingEdge(dut.clk)
    dut.rst.value = 0
    got, slow = [], [0]
    cocotb.start_soon(Sink(dut, "m_axis").run(got, lambda: rng.random() < slow[0]))
    for k in range(150):
        slow[0] = rng.choice((0, 0.3, 0.9))
        for ch in (ram.ar_channel, ram.r_channel):
            ch.set_pause_generator(pauses(rng.random(), rng.choice((0, 0.3, 0.8))))
        n = rng.choice((rng.randint(1, 12), rng.randint(1, 600), rng.randint(1, 5000)))
        at = rng.randrange((SIZE - 5100) // width) * width
        await FallingEdge(dut.clk)
        dut.address.value, dut.size.value, dut.start.value = at, n, 1
        await FallingEdge(dut.clk)
        dut.start.value = 0
        for _ in range(60000):
            await RisingEdge(dut.clk)
            if int(dut.done.value):
                break
        else:
            raise AssertionError("time is over")
        await FallingEdge(dut.clk)
        assert got.pop() == model[at:at + n], f"{n} bytes at {at:x}"
        assert not got and not int(dut.failed.value)
