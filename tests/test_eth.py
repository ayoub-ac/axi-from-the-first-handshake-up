"""Tests of the Ethernet blocks (Chapters 22 and 23). The PHY is the model of cocotbext-eth; the packets come from scapy."""
import os
import random
import zlib

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer
from cocotb.simtime import get_sim_time
from cocotbext.eth import GmiiFrame, MiiPhy

from book import Recorder, fact
from stream import Sink, Source

TOP = os.environ.get("TOP")


async def start(dut):
    dut.rst.value = 1
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns", impl="gpi").start())
    await ClockCycles(dut.clk, 20)
    await FallingEdge(dut.clk)
    dut.rst.value = 0
    await ClockCycles(dut.clk, 40)
    await FallingEdge(dut.clk)


def phy(dut):
    return MiiPhy(dut.txd, None, dut.tx_en, dut.tx_clk, dut.rxd, dut.rx_er, dut.rx_dv, dut.rx_clk, speed=100e6)


def frame(payload):
    """Preamble, payload with at least 60 bytes, and the CRC-32 of zlib."""
    p = payload + bytes(max(0, 60 - len(payload)))
    return bytes(7 * [0x55] + [0xD5]) + p + zlib.crc32(p).to_bytes(4, "little")


@cocotb.test(skip=TOP != "eth_mac")
async def frames_to_the_wire(dut):
    """Every frame of our MAC is one that a foreign model accepts, and between two frames there are 96 bits of pause."""
    dut.s_axis_tvalid.value = 0
    dut.m_axis_tready.value = 1
    p = phy(dut)
    await start(dut)
    rng = random.Random(21)
    sent = [bytes(rng.randrange(256) for _ in range(rng.choice((1, 14, 59, 60, 61, 100, 1000, 1514)))) for _ in range(40)]
    gaps = []

    async def measure():
        while True:
            await FallingEdge(dut.tx_en)
            t = get_sim_time("ns")
            await RisingEdge(dut.tx_en)
            gaps.append(round((get_sim_time("ns") - t) / 10))
    cocotb.start_soon(measure())

    async def user():
        for k, s in enumerate(sent):
            await Source(dut, "s_axis").send(s, lambda: k % 3 == 0 and rng.random() < 0.95)
    cocotb.start_soon(user())
    for s in sent:
        f = await p.tx.recv()
        assert bytes(f.data) == frame(s), len(s)
        assert f.get_payload()[:len(s)] == s and f.check_fcs()
    fact("mii.gap_bits", min(gaps))
    assert min(gaps) >= 96, gaps


@cocotb.test(skip=TOP != "eth_mac")
async def frames_from_the_wire(dut):
    """Good frames come out, whatever the user does; damaged, short and too long ones disappear and are counted."""
    dut.s_axis_tvalid.value = 0
    dut.m_axis_tready.value = 1
    p = phy(dut)
    await start(dut)
    rng, got, want, dropped = random.Random(22), [], [], 0
    cocotb.start_soon(Sink(dut, "m_axis").run(got, lambda: rng.random() < 0.3))
    seen = []

    async def count():
        while True:
            await RisingEdge(dut.rx_dropped)
            seen.append(get_sim_time("ns"))
    cocotb.start_soon(count())
    for k in range(60):
        s = bytes(rng.randrange(256) for _ in range(rng.choice((60, 61, 64, 100, 300, 1514))))
        f = GmiiFrame.from_payload(s)
        kind = rng.randrange(6)
        if kind == 0:                                     # one wrong bit
            f.data[rng.randrange(8, len(f.data))] ^= 1 << rng.randrange(8)
        elif kind == 1:                                   # the PHY reports an error
            f.error = [0] * len(f.data)
            f.error[rng.randrange(8, len(f.data))] = 1
        elif kind == 2:                                   # too short, too long, with a good CRC
            s = bytes(rng.choice((20, 59, 1515, 1600)))
            f = GmiiFrame(bytes(7 * [0x55] + [0xD5]) + s + zlib.crc32(s).to_bytes(4, "little"))
        else:
            want.append(s)
        dropped += kind < 3
        await p.rx.send(f)
    await p.rx.wait()
    await Timer(5, "us")
    assert got == want
    assert len(seen) == dropped, (len(seen), dropped)
    fact("mii.rx", {"good": len(want), "dropped": dropped})


# [phyreg
class PhyRegisters:
    """The management side of a PHY: answers a read of its own address."""

    def __init__(self, dut, address, registers):
        self.dut, self.address, self.registers = dut, address, registers
        cocotb.start_soon(self.run())

    async def bit(self):
        await RisingEdge(self.dut.mdc)
        d = self.dut
        return 1 if int(d.mdio_t.value) else int(d.mdio_o.value)

    async def run(self):
        ones = 0
        self.dut.mdio_i.value = 1
        while True:
            if await self.bit():
                ones += 1
                continue
            if ones < 32:
                ones = 0
                continue
            head = [await self.bit() for _ in range(13)]
            op, phy, reg = (int("".join(map(str, head[a:b])), 2) for a, b in ((1, 3), (3, 8), (8, 13)))
            ones = 0
            if head[0] == 1 and op == 2 and phy == self.address:
                await RisingEdge(self.dut.mdc)
                for b in f"0{self.registers[reg]:016b}":
                    await Timer(40, "ns")                 # T2.3.1 allows 30
                    self.dut.mdio_i.value = int(b)
                    assert int(self.dut.mdio_t.value)
                    await RisingEdge(self.dut.mdc)
                await Timer(40, "ns")
                self.dut.mdio_i.value = 1
            elif head[0] == 1 and op == 1:                # a write: 10, then 16 bits
                bits = [await self.bit() for _ in range(18)]
                if phy == self.address and bits[:2] == [1, 0]:
                    self.registers[reg] = int("".join(map(str, bits[2:])), 2)
# ]phyreg


@cocotb.test(skip=TOP != "mdio_read")
async def status(dut):
    """The register of the right PHY arrives; without a PHY the value is FFFF."""
    dut.mdio_i.value = 1
    await start(dut)
    await RisingEdge(dut.valid)
    await FallingEdge(dut.valid)
    assert int(dut.value.value) == 0xFFFF
    p = PhyRegisters(dut, 1, {16: 0x0615})
    for v in (0x0615, 0x4001, 0x8000):
        p.registers[16] = v
        for _ in range(2):
            await FallingEdge(dut.valid)
        assert int(dut.value.value) == v, hex(int(dut.value.value))


# [scapy
def ether(p):
    """A packet of scapy as bytes, with the zeros that make a frame of 60 bytes."""
    b = bytes(p)
    return b + bytes(max(0, 60 - len(b)))

# ]scapy


MY_MAC, MY_IP, PC_MAC, PC_IP = "02:00:00:00:00:05", "192.168.50.5", "02:00:00:00:00:01", "192.168.50.1"


@cocotb.test(skip=TOP != "net_flat")
async def node(dut):
    """Questions and data in random order, built by scapy; the answers must be the bytes that scapy would build."""
    from scapy.layers.inet import ICMP, IP, UDP
    from scapy.layers.l2 import ARP, Ether
    from scapy.packet import Raw
    for n in ("s_axis_tvalid", "send_axis_tvalid", "send_size"):
        getattr(dut, n).value = 0
    dut.m_axis_tready.value = 1
    await start(dut)
    rng, out, got, want, replies = random.Random(23), [], [], [], []
    cocotb.start_soon(Sink(dut, "m_axis").run(out, lambda: rng.random() < 0.3))

    async def user():
        part = b""
        while True:
            await RisingEdge(dut.clk)
            if int(dut.got_axis_tvalid.value):
                part += bytes([int(dut.got_axis_tdata.value)])
                if int(dut.got_axis_tlast.value):
                    assert not int(dut.got_axis_tuser.value)
                    got.append((part, int(dut.got_ip.value), int(dut.got_port.value)))
                    part = b""
    cocotb.start_soon(user())
    to_us, answer = Ether(src=PC_MAC, dst=MY_MAC), Ether(src=MY_MAC, dst=PC_MAC)
    ip, my_ip = IP(src=PC_IP, dst=MY_IP), IP(src=MY_IP, dst=PC_IP, id=0, flags="DF")
    source = Source(dut, "s_axis")
    for k in range(120):
        data = bytes(rng.randrange(256) for _ in range(rng.choice((0, 1, 2, 17, 18, 19, 56, 300, 1471, 1472))))
        kind = rng.randrange(12)
        before = len(out)
        if kind == 0:
            q = Ether(src=PC_MAC, dst="ff:ff:ff:ff:ff:ff") / ARP(hwsrc=PC_MAC, psrc=PC_IP, pdst=MY_IP)
            a = answer / ARP(op=2, hwsrc=MY_MAC, psrc=MY_IP, hwdst=PC_MAC, pdst=PC_IP)
        elif kind in (1, 2):
            n = rng.randrange(65536)
            q = to_us / ip / ICMP(id=n, seq=k) / Raw(data)
            a = answer / my_ip / ICMP(type=0, id=n, seq=k) / Raw(data)
        elif kind in (3, 4, 5):
            q, a = to_us / ip / UDP(sport=k + 1024, dport=5001) / Raw(data), None
            if data:
                want.append((data, 0xC0A83201, k + 1024))
        else:                                             # nothing of this is for us
            q, a = [to_us / ip / UDP(sport=1, dport=5002) / Raw(data),
                    to_us / IP(src=PC_IP, dst="192.168.50.6") / ICMP() / Raw(data),
                    Ether(src=PC_MAC, dst="02:00:00:00:00:06") / ip / ICMP() / Raw(data),
                    to_us / IP(src=PC_IP, dst=MY_IP, chksum=0x1234) / ICMP() / Raw(data),
                    to_us / IP(src=PC_IP, dst=MY_IP, frag=3) / UDP(dport=5001) / Raw(data),
                    Ether(src=PC_MAC, dst="ff:ff:ff:ff:ff:ff") / ARP(hwsrc=PC_MAC, psrc=PC_IP, pdst="192.168.50.7")][kind - 6], None
        await source.send(ether(q), lambda: rng.random() < 0.1)
        if a is not None:
            for _ in range(8000):
                await FallingEdge(dut.clk)
                if len(out) > before:
                    break
            assert out[before:] == [bytes(a)], (k, a.summary(), len(data))
        else:
            await ClockCycles(dut.clk, 100)
            assert len(out) == before, (k, q.summary())
            await FallingEdge(dut.clk)
    assert got == want
    for size in (1, 18, 1040, 1472):
        data = bytes(rng.randrange(256) for _ in range(size))
        dut.send_size.value = size
        await Source(dut, "send_axis").send(data, lambda: rng.random() < 0.1)
        await ClockCycles(dut.clk, 100)
        await FallingEdge(dut.clk)
        assert out[-1] == bytes(answer / my_ip / UDP(sport=5001, dport=40000, chksum=0) / Raw(data)), size


@cocotb.test(skip=TOP != "eth_mac")
async def one_frame(dut):
    """The waveforms of Chapter 22: how a frame begins at the pins of the sender, and how it ends in the receiver."""
    dut.s_axis_tvalid.value = 0
    dut.m_axis_tready.value = 1
    p = phy(dut)
    await start(dut)
    s, r = dut.sender, dut.taker
    rec = Recorder("mii_start", tx_clk=dut.tx_clk, txd=dut.txd, tx_en=dut.tx_en, b=s.b, tready=s.s_axis_tready)
    cocotb.start_soon(Source(dut, "s_axis").send(bytes.fromhex("020000000001 020000000005 0806") + bytes(range(1, 47))))
    await p.tx.recv()
    rec.stop()
    rec = Recorder("mii_end", rx_clk=dut.rx_clk, rxd=dut.rxd, rx_dv=dut.rx_dv, tdata=r.m_axis_tdata, tvalid=r.m_axis_tvalid, tlast=r.m_axis_tlast, tuser=r.m_axis_tuser, crc=r.crc)
    f = frame(bytes(range(1, 61)))
    await p.rx.send(GmiiFrame(f))
    await p.rx.wait()
    await Timer(400, "ns")
    rec.stop()
    fact("mii.last_crc", f[-4:].hex(" ").upper())


@cocotb.test(skip=TOP != "mdio_flat")
async def registers(dut):
    """Exercise 22.6: the values arrive in the registers, and the data are quiet for 10 ns around every rising edge of mdc."""
    dut.go.value = dut.reg.value = dut.value.value = dut.mdio_i.value = 0
    await start(dut)
    p, moved = PhyRegisters(dut, 1, {}), [0.0]

    async def watch():
        while True:
            await dut.mdio_o.value_change
            moved[0] = get_sim_time("ns")

    async def edges():
        while True:
            await RisingEdge(dut.mdc)
            a = get_sim_time("ns")
            assert a - moved[0] >= 10 or moved[0] == 0
            await Timer(10, "ns")
            assert moved[0] <= a, "hold"
    cocotb.start_soon(watch())
    cocotb.start_soon(edges())
    want = {0: 0x2100, 4: 0x0101, 25: 0x8001}
    for reg, value in want.items():
        dut.reg.value, dut.value.value, dut.go.value = reg, value, 1
        await FallingEdge(dut.clk)
        dut.go.value = 0
        await FallingEdge(dut.busy)
        await FallingEdge(dut.clk)
    assert p.registers == want, p.registers


@cocotb.test(skip=TOP != "udp_sum")
async def checksums(dut):
    """Exercise 23.6: the checksum of scapy for packets with 1 to 1,472 bytes, also for the one whose sum would be 0."""
    from scapy.layers.inet import IP, UDP
    from scapy.packet import Raw
    dut.moved.value = dut.tlast.value = dut.tdata.value = dut.first_sum.value = 0
    await start(dut)
    rng = random.Random(26)

    def add(words):
        s = sum(words)
        while s >> 16:
            s = (s & 0xFFFF) + (s >> 16)
        return s

    for k in range(60):
        n = rng.choice((1, 2, 3, 18, 1040, 1471, 1472)) if k else 2
        data = bytes(rng.randrange(256) for _ in range(n))
        head = [0xC0A8, 0x3205, 0xC0A8, 0x3201, 17, n + 8, 5001, 40000, n + 8]
        if k == 0:                                        # the last word makes the sum FFFF
            data = (0xFFFF - add(head)).to_bytes(2, "big")
        want = UDP(bytes(IP(src=MY_IP, dst=PC_IP) / UDP(sport=5001, dport=40000) / Raw(data))[20:]).chksum
        assert k or want == 0xFFFF
        dut.first_sum.value = add(head)
        for i, b in enumerate(data):
            while rng.random() < 0.3:
                await FallingEdge(dut.clk)
            dut.tdata.value, dut.tlast.value, dut.moved.value = b, i == n - 1, 1
            await FallingEdge(dut.clk)
            dut.moved.value = 0
        assert int(dut.valid.value) and int(dut.checksum.value) == want, (n, hex(int(dut.checksum.value)), hex(want))
