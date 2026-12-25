"""Recordings and exercises of Chapters 6 and 7: bursts at the pins of axi_ram."""
import os
import random

import cocotb
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge
from cocotbext.axi import AxiBus, AxiMaster

from book import Recorder, fact
from test_axi import start

TOP, OWN = os.environ.get("TOP"), "START" in os.environ
WRITE = ("awaddr", "awlen", "awsize", "awburst", "awvalid", "awready", "wdata", "wstrb", "wlast", "wvalid", "wready", "bresp", "bvalid", "bready")
READ = ("araddr", "arlen", "arsize", "arburst", "arvalid", "arready", "rdata", "rresp", "rlast", "rvalid", "rready")


def record(dut, name, signals):
    return Recorder(name, clk=dut.clk, **{n: getattr(dut, f"s_axi_{n}") for n in signals})


# [thirteen
@cocotb.test(skip=TOP != "axi_ram" or OWN)
async def thirteen_bytes(dut):
    """For Figures 6.2 and 6.3: 13 bytes at address 106; each byte has the lower half of its address as its value."""
    await start(dut)
    bus = AxiMaster(AxiBus.from_prefix(dut, "s_axi"), dut.clk, dut.rst)
    dut.rst.value = 0
    await ClockCycles(dut.clk, 4)
    bus.write_if.w_channel.set_pause_generator(iter([0, 0, 0, 0, 1] + [0] * 99))
    rec = record(dut, "write", WRITE)
    data = bytes(range(0x06, 0x13))
    await bus.write(0x106, data)
    await ClockCycles(dut.clk, 2)
    rec.stop()
    bus.read_if.r_channel.set_pause_generator(iter([0, 0, 0, 0, 0, 1] + [0] * 99))
    rec = record(dut, "read", READ)
    assert (await bus.read(0x106, 13)).data == data
    await ClockCycles(dut.clk, 2)
    rec.stop()
# ]thirteen


@cocotb.test(skip=TOP != "axi_ram" or OWN)
async def order_of_addresses(dut):
    """For Figure 6.4: which words answer to a read of four beats at 108, for each type of a burst."""
    from test_axi import raw_read
    await start(dut)
    for n in ("awvalid", "wvalid", "bready", "arvalid", "rready"):
        getattr(dut, f"s_axi_{n}").value = 0
    dut.s_axi_arid.value = 0
    dut.rst.value = 0
    await FallingEdge(dut.clk)
    for k in range(2 ** 10):
        dut.ram[k].value = 4 * k
    await FallingEdge(dut.clk)
    fact("burst.order", {name: await raw_read(dut, 0x108, 4, 2, kind) for kind, name in enumerate(("fixed", "incr", "wrap"))})
    assert await raw_read(dut, 0x238, 8, 2, 2) == [0x238, 0x23C, 0x220, 0x224, 0x228, 0x22C, 0x230, 0x234]     # Exercise 6.2


@cocotb.test(skip=TOP != "burst_check")
async def legal_or_not(dut):
    """Exercise 6.6: compared with the sentences of the specification."""
    from cocotb.triggers import Timer
    rng, seen = random.Random(66), {"crosses": 0, "illegal": 0, "good": 0}
    for _ in range(20_000):
        burst, size = rng.randrange(4), rng.choice((0, 1, 2, 2, 2, 3))
        count = rng.choice((1, 2, 4, 8, 16, rng.randint(1, 256)))
        addr = rng.choice((rng.randrange(4096), rng.randrange(1024) * 4, 4096 - count * 2 ** size + rng.randint(-4, 4)))  % 4096
        dut.addr.value, dut.len.value, dut.size.value, dut.burst.value, dut.valid.value = addr, count - 1, size, burst, 1
        await Timer(1, "ns")
        step = 2 ** size
        last = addr // step * step + (count - 1) * step + step - 1
        crosses = burst == 1 and last > 4095
        illegal = step > 4 or burst == 3 or burst == 2 and (count not in (2, 4, 8, 16) or addr % step) or burst != 1 and count > 16
        assert (int(dut.crosses.value), int(dut.illegal.value)) == (int(crosses), int(bool(illegal))), (addr, count, size, burst)
        seen["crosses"] += crosses
        seen["illegal"] += bool(illegal)
        seen["good"] += not crosses and not illegal
    assert min(seen.values()) > 200, seen


# [own
@cocotb.test(skip=TOP != "axi_ram" or not OWN)
async def your_own(dut):
    """START=0x203 BYTES=22 python3 tools/sim.py show-burst -v: every transfer of a write and of a read is printed."""
    await start(dut)
    bus = AxiMaster(AxiBus.from_prefix(dut, "s_axi"), dut.clk, dut.rst)
    dut.rst.value = 0
    await ClockCycles(dut.clk, 4)

    async def watch():
        def bits(name):
            return int(getattr(dut, f"s_axi_{name}").value)
        while True:
            await RisingEdge(dut.clk)
            for ch in ("aw", "w", "b", "ar", "r"):
                if bits(ch + "valid") and bits(ch + "ready"):
                    if ch in ("aw", "ar"):
                        print(f"## {ch.upper()}  address {bits(ch + 'addr'):03X}, len {bits(ch + 'len')}, size {bits(ch + 'size')}, burst {bits(ch + 'burst')}")
                    elif ch == "b":
                        print("## B   response", bits("bresp"))
                    else:
                        print(f"## {ch.upper():2}  {bits(ch + 'data'):08X}", f"strb {bits('wstrb'):04b}" if ch == "w" else "", "last" if bits(ch + "last") else "")
    cocotb.start_soon(watch())
    at, n = int(os.environ["START"], 0), int(os.environ["BYTES"], 0)
    data = bytes((at + k) % 256 for k in range(n))
    await bus.write(at, data)
    assert (await bus.read(at, n)).data == data
# ]own


async def quiet(dut):
    """All inputs of the master side at 0, and the memory holds its own addresses."""
    await start(dut)
    for n in ("awvalid", "wvalid", "bready", "arvalid", "rready", "awid", "arid"):
        getattr(dut, f"s_axi_{n}").value = 0
    dut.rst.value = 0
    await FallingEdge(dut.clk)
    if hasattr(dut, "ram"):
        for k in range(len(dut.ram)):
            dut.ram[k].value = 4 * k
        await FallingEdge(dut.clk)


@cocotb.test(skip=TOP != "axi_ram" or OWN, timeout_time=1, timeout_unit="ms")
async def reads_with_a_pause(dut):
    """For Figure 7.2: two reads of three beats, the second one asked early, and a master that is not ready for two clocks."""
    d = dut
    await quiet(d)
    rec = Recorder("ram_read", **{n: getattr(d, n) for n in ("clk", "s_axi_araddr", "s_axi_arvalid", "s_axi_arready", "reading", "raddr", "go", "final", "s_axi_rdata", "s_axi_rlast", "s_axi_rvalid", "s_axi_rready")})
    d.s_axi_arlen.value, d.s_axi_arsize.value, d.s_axi_arburst.value = 2, 2, 1
    asked, words, first = 0, [], None
    for k in range(13):
        d.s_axi_arvalid.value = asked < 2
        d.s_axi_araddr.value = (0x100, 0x200, 0x200)[asked]
        d.s_axi_rready.value = k not in (4, 5)
        await RisingEdge(d.clk)
        moved = int(d.s_axi_arvalid.value) and int(d.s_axi_arready.value)
        if moved and first is None:
            first = k
        if int(d.s_axi_rvalid.value) and int(d.s_axi_rready.value):
            words.append((k, int(d.s_axi_rdata.value)))
        await FallingEdge(d.clk)
        asked += moved
    rec.stop()
    assert [w for _, w in words] == [0x100, 0x104, 0x108, 0x200, 0x204, 0x208]
    fact("ram.first", words[0][0] - first)


@cocotb.test(skip=TOP != "axi_ram" or OWN, timeout_time=1, timeout_unit="ms")
async def clocks_of_a_write(dut):
    """How many clocks does the slave need for a write, if the master never makes it wait?"""
    d = dut
    await quiet(d)
    d.s_axi_awsize.value, d.s_axi_awburst.value, d.s_axi_wstrb.value, d.s_axi_bready.value, d.s_axi_awaddr.value, d.s_axi_wdata.value = 2, 1, 15, 1, 0, 0
    clocks = {}
    for beats in (1, 16, 256):
        d.s_axi_awlen.value, n, ends = beats - 1, 0, []
        d.s_axi_awvalid.value = d.s_axi_wvalid.value = 1
        for k in range(6 * beats + 30):
            d.s_axi_wlast.value = n == beats - 1
            await RisingEdge(d.clk)
            moved = int(d.s_axi_wready.value)
            if int(d.s_axi_bvalid.value):
                ends.append(k)
            await FallingEdge(d.clk)
            n = (n + moved) % beats
        d.s_axi_awvalid.value = 0
        for _ in range(300):                               # let the last one finish
            d.s_axi_wlast.value = n == beats - 1
            await RisingEdge(d.clk)
            n = (n + int(d.s_axi_wready.value)) % beats
            await FallingEdge(d.clk)
        clocks[beats] = ends[2] - ends[1]
    fact("ram.write", clocks)
    assert clocks == {b: b + 2 for b in clocks}


@cocotb.test(skip=TOP != "axi_ram" or OWN, timeout_time=1, timeout_unit="ms")
async def both_at_once(dut):
    """For Figure 7.4: the master of cocotbext-axi sends three writes and three reads of eight beats at the same time."""
    await start(dut)
    bus = AxiMaster(AxiBus.from_prefix(dut, "s_axi"), dut.clk, dut.rst)
    dut.rst.value = 0
    await ClockCycles(dut.clk, 4)
    rec = record(dut, "ram_both", [f"{c}{s}" for c in ("aw", "w", "b", "ar", "r") for s in ("valid", "ready")] + ["wlast", "rlast"])
    todo = [bus.init_write(0x100 * k, bytes(32)) for k in range(3)] + [bus.init_read(0x800 + 0x100 * k, 32) for k in range(3)]
    for t in todo:
        await t.wait()
    await ClockCycles(dut.clk, 2)
    rec.stop()


# [outside
@cocotb.test(skip=TOP != "axi_ram_err", timeout_time=5, timeout_unit="ms")
async def answers_outside(dut):
    """Exercise 7.5: inside like a memory, outside SLVERR, all beats, and nothing is written."""
    from cocotbext.axi import AxiResp
    await start(dut)
    bus = AxiMaster(AxiBus.from_prefix(dut, "s_axi"), dut.clk, dut.rst)
    rng, size, model = random.Random(75), 4096, bytearray(4096)
    dut.rst.value = 0
    await ClockCycles(dut.clk, 2)
    for k in range(200):
        n = rng.randint(1, 200)
        at, data = rng.randrange(size - n), rng.randbytes(n)
        page = rng.choice((0, 0, rng.randrange(1, 16))) * size
        right = AxiResp.SLVERR if page else AxiResp.OKAY
        assert (await bus.write(page + at, data)).resp == right
        if not page:
            model[at:at + n] = data
        r = await bus.read(page + at, n)
        assert r.resp == right and len(r.data) == n and (page or r.data == model[at:at + n])
    assert (await bus.read(0, size)).data == model
# ]outside
