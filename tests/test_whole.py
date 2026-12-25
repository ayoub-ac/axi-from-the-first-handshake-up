"""The complete recorder of the Arty A7 between models of all its neighbors (Chapter 24): converters, thermometer, PHY with its registers, and a PC made of scapy."""
from types import SimpleNamespace

import cocotb
from cocotb.clock import Clock
from cocotb.simtime import get_sim_time
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer

from book import Recorder, fact
from parts import Adcs7476, Tmp102
from test_eth import MY_IP, MY_MAC, PC_IP, PC_MAC, PhyRegisters, ether, phy
from test_recorder import unpack
from cocotbext.eth import GmiiFrame

PAIRS, FRAME = 256, 8 + 14 + 20 + 8 + 1040 + 4             # bytes with preamble and CRC


async def free_clock(signal, first, half):
    """A clock of the PHY: 25 MHz, but not exactly, and with its own phase."""
    await Timer(first, "ps")
    while True:
        signal.value = 1
        await Timer(half, "ps")
        signal.value = 0
        await Timer(half, "ps")


def inside(fifo, bits):
    return (int(fifo.wptr.value) - int(fifo.rptr.value)) % 2 ** bits


@cocotb.test()
async def from_the_pins_to_the_pc(dut):
    """ARP, a ping, a 1, and then four packets with the right samples; the LEDs show link, speed and running."""
    from scapy.layers.inet import ICMP, IP, UDP
    from scapy.layers.l2 import ARP, Ether
    from scapy.packet import Raw
    b, core, mac = dut.board, dut.board.core, dut.board.mac
    d = SimpleNamespace(**{n: getattr(dut, n) for n in ("clk", "led", "cs_n", "sclk", "sdata", "scl_i", "sda_i", "mdc", "mdio_i", "tx_clk", "txd", "tx_en", "rx_clk", "rxd", "rx_dv", "rx_er")},
                        rst=b.rst, scl_low=b.scl_low, sda_low=b.sda_low, mdio_o=b.mdio_o, mdio_t=b.mdio_t)
    store, collect = core.front.store, mac.collect
    d.sdata.value = d.rxd.value = d.rx_dv.value = d.rx_er.value = 0
    d.scl_i.value = d.sda_i.value = d.mdio_i.value = 1
    p = phy(d)
    p._clock_cr.cancel()                                     # both clocks a little wrong, +50 and -50 ppm
    cocotb.start_soon(free_clock(d.tx_clk, 1300, 20001))
    cocotb.start_soon(free_clock(d.rx_clk, 7700, 19999))
    cocotb.start_soon(Clock(d.clk, 10, unit="ns", impl="gpi").start())
    await ClockCycles(d.clk, 2)
    adc = Adcs7476(d, [lambda t: int(t / 1000) % 4096, lambda t: 4095 - int(t / 1000) % 4096], 8)
    Tmp102(d).value = 344
    PhyRegisters(d, 1, {16: 0x0615})
    await FallingEdge(d.rst)

    async def reading():
        await RisingEdge(core.front.t_go)
        t = get_sim_time("us")
        await RisingEdge(core.front.t_valid)
        fact("whole.reading_us", round(get_sim_time("us") - t, 1))
    cocotb.start_soon(reading())
    await Timer(450, "us")                                   # the first temperature, and a look at the PHY
    assert int(d.led.value) == 0b0011, d.led.value
    to_us, ip = Ether(src=PC_MAC, dst=MY_MAC), IP(src=PC_IP, dst=MY_IP)

    async def ask(q):
        """The frame that comes back, and the time between the last bit of the question and the first one of the answer."""
        await p.rx.send(GmiiFrame.from_payload(ether(q)))
        await FallingEdge(d.rx_dv)
        t = get_sim_time("ns")
        await RisingEdge(d.tx_en)
        t = get_sim_time("ns") - t
        a = await p.tx.recv()
        assert a.check_fcs()
        return bytes(a.get_payload()), t
    x = mac.cross_r

    async def crossing():
        while not int(x.wr_valid.value) or int(x.wr_data.value) != 0x21:       # inside of the ping
            await FallingEdge(x.wr_clk)
        rec = Recorder("cross", rx_clk=x.wr_clk, wr_valid=x.wr_valid, wr_data=x.wr_data, wptr=x.wptr, clk=x.rd_clk, rptr=x.rptr, rd_data=x.rd_data, rd_valid=x.rd_valid)
        await Timer(400, "ns")
        rec.stop()
    cocotb.start_soon(crossing())
    a, t_arp = await ask(Ether(src=PC_MAC, dst="ff:ff:ff:ff:ff:ff") / ARP(hwsrc=PC_MAC, psrc=PC_IP, pdst=MY_IP))
    assert Ether(a)[ARP].hwsrc == MY_MAC and Ether(a)[ARP].op == 2
    a, t_ping = await ask(to_us / ip / ICMP(id=7, seq=1) / Raw(bytes(range(56))))
    assert Ether(a)[ICMP].type == 0 and Ether(a)[Raw].load == bytes(range(56))
    a, t_long = await ask(to_us / ip / ICMP(id=7, seq=2) / Raw(bytes(1472)))
    assert len(Ether(a)[Raw].load) == 1472
    fact("whole.answer_ns", {"arp": round(t_arp), "ping": round(t_ping), "long": round(t_long)})

    curve, t0 = [], get_sim_time("ns")

    async def look():
        while True:
            curve.append([round((get_sim_time("ns") - t0) / 1000, 2), inside(store, 13), inside(collect, 12), int(d.tx_en.value)])
            await Timer(1, "us")
    task = cocotb.start_soon(look())
    await p.rx.send(GmiiFrame.from_payload(ether(to_us / ip / UDP(sport=40000, dport=5001) / Raw(b"\x01"))))
    frames, seen = [], []
    for _ in range(4):
        f = await p.tx.recv()
        frames.append(f)
        u = Ether(bytes(f.get_payload()))[UDP]
        assert f.check_fcs() and u.dport == 40000 and u.len == 1048
        seen.append(unpack(bytes(u.payload)))
    task.cancel()
    assert int(d.led.value) == 0b0111, d.led.value
    for k, (number, temperature, lost, time, samples) in enumerate(seen):
        assert (number, temperature, lost) == (k, 21.5, 0)
        assert [list(s) for s in samples] == adc.samples[k * PAIRS:(k + 1) * PAIRS], k
        assert time - seen[0][3] == k * 256_000
    step = get_sim_time("ns") / get_sim_time("step")
    starts, ends = [f.sim_time_start * step for f in frames], [f.sim_time_end * step for f in frames]
    period, first, last = (starts[3] - starts[0]) / 3, adc.moments[PAIRS], adc.moments[2 * PAIRS - 1]
    fact("whole.wire", {"bytes": FRAME + 12, "frame_us": round((ends[1] - starts[1]) / 1000, 2), "period_us": round(period / 1000, 2), "used": round(100 * (ends[1] - starts[1] + 12 * 80) / period, 1),
                        "first_us": round((starts[1] - first) / 1000, 1), "last_us": round((starts[1] - last) / 1000, 2), "arrived_us": round((ends[1] - first) / 1000, 1)})
    fact("whole.curve", curve)
    assert max(c[1] for c in curve) <= 264 and abs(period - 256_000) < 200, (period, max(c[1] for c in curve))
    await ClockCycles(d.clk, 10)
