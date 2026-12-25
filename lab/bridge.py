"""bridge.py - the connection between the emulated processor and the simulated PL.

The emulator (AMD's QEMU) sends each access to 0x40000000..0xBFFFFFFF as a packet through a socket and waits for the answer. This file
turns the packet into a real AXI4-Lite transfer on the pins of the VHDL design, and the interrupt lines of the design into packets. Both
sides share one time: before a transfer the simulation runs until it is as late as the processor, and the processor is as late as the
simulation when it goes on. The packets are described in libremote-port/remote-port-proto.h of AMD's libsystemctlm-soc.
"""
import json
import os
import socket
import struct
import time

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, ReadOnly, RisingEdge, Timer, ValueChange
from cocotb.utils import get_sim_time

HELLO, CFG, READ, WRITE, IRQ, SYNC = 1, 2, 3, 4, 5, 6
RESPONSE, POSTED = 2, 4
HEAD, BUS = ">IIIII", ">QQQIIIH"                        # header; time, attributes, address, length, width, stream width, master
N_BUS = struct.calcsize(BUS)
HP0, ACP, GP0, GP1, F2P, RESETS = 2, 6, 7, 8, 9, 10     # numbers of the ports in arty-z7.dts
DECERR = 2 << 8


class Link:
    """Packets on the socket."""

    def __init__(self, path):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        for _ in range(300):                            # the emulator may need a moment until its door is open
            try:
                self.sock.connect(path)
                break
            except (FileNotFoundError, ConnectionRefusedError):
                time.sleep(0.1)
        self.id = 1 << 20
        self.waiting = []                               # packets that came while we waited for an answer

    def bytes(self, n):
        out = b""
        while len(out) < n:
            part = self.sock.recv(n - len(out))
            if not part:
                raise EOFError
            out += part
        return out

    def receive(self):
        cmd, size, ident, flags, dev = struct.unpack(HEAD, self.bytes(20))
        return cmd, ident, flags, dev, self.bytes(size)

    def send(self, cmd, ident, flags, dev, body):
        self.sock.sendall(struct.pack(HEAD, cmd, len(body), ident, flags, dev) + body)

    def next(self):
        return self.waiting.pop(0) if self.waiting else self.receive()

    def memory(self, dev, address, data=None, size=0):
        """An access of the PL to the memory of the processor: the answer is the data, or None after an error."""
        self.id += 1
        n = len(data) if data is not None else size
        body = struct.pack(BUS, now(), 1 << 1, address, n, 0, n, 0)
        self.send(READ if data is None else WRITE, self.id, 0, dev, body + (data or b""))
        while True:
            p = self.receive()
            if p[2] & RESPONSE and p[1] == self.id:
                attributes = struct.unpack(BUS, p[4][:N_BUS])[1]
                return None if attributes >> 8 & 15 else p[4][N_BUS:] if data is None else b""
            self.waiting.append(p)


def now():
    return int(get_sim_time("ns"))


class Pl:
    """The PS side of the design under test: clock, reset, GP0, HP0 and the interrupt lines."""

    def __init__(self, dut, period=10):
        self.dut, self.period = dut, period
        self.link = Link(os.environ["PL_SOCKET"])
        self.late = 0                                   # the last time that the processor has seen
        self.log = []                                   # every transfer, for the figures
        self.keep = "PL_LOG" in os.environ
        self.lines = 0

    async def run(self):
        d = self.dut
        for name in ("s_axi_awvalid", "s_axi_wvalid", "s_axi_bready", "s_axi_arvalid", "s_axi_rready"):
            getattr(d, name).value = 0
        d.resetn.value = 0
        cocotb.start_soon(Clock(d.clk, self.period, unit="ns", impl="gpi").start())
        if hasattr(d, "pin_clk"):                       # the 125 MHz of the board
            cocotb.start_soon(Clock(d.pin_clk, 8, unit="ns", impl="gpi").start())
        for _ in range(4):
            await RisingEdge(d.clk)
        d.resetn.value = 1
        if hasattr(d, "irq"):
            cocotb.start_soon(self.watch_irq())
        if hasattr(d, "m_axi_awvalid"):
            cocotb.start_soon(self.hp_write())
        if hasattr(d, "m_axi_arvalid"):
            cocotb.start_soon(self.hp_read())
        if "PL_PARTS" in os.environ:                    # what is connected to the other pins: a module with start(dut)
            __import__(os.environ["PL_PARTS"]).start(d)
        self.waves = json.loads(os.environ["PL_WAVES"]) if "PL_WAVES" in os.environ else None
        self.count = 0
        try:
            while True:
                await self.packet(*self.link.next())
        except (EOFError, ConnectionError):             # the emulator has ended
            pass
        if self.keep:
            json.dump(self.log, open(os.environ["PL_LOG"], "w"))

    async def record(self, o):
        """Every change of some pins for a drawing: o = {file, signals, first (number of the transfer that starts it), length (ns)}; times in ps."""
        t0 = get_sim_time("ps")
        pins = {n: getattr(self.dut, n) for n in o["signals"]}
        trace = {n: [[0, str(h.value)]] for n, h in pins.items()}

        async def watch(n, h):
            while True:
                await h.value_change
                trace[n].append([get_sim_time("ps") - t0, str(h.value)])

        tasks = [cocotb.start_soon(watch(n, h)) for n, h in pins.items()]
        await Timer(o["length"], "ns")
        for t in tasks:
            t.cancel()
        json.dump({"end": get_sim_time("ps") - t0, "signals": trace}, open(o["file"], "w"))

    async def until(self, t):
        if t > now():
            await Timer(t - now(), "ns")

    async def packet(self, cmd, ident, flags, dev, body):
        link = self.link
        if cmd == HELLO:
            link.send(HELLO, ident, 0, dev, struct.pack(">HHIHH", 4, 3, 32, 0, 0))
        elif cmd == SYNC:
            t, = struct.unpack(">Q", body[:8])
            await self.until(t)
            link.send(SYNC, ident, RESPONSE, dev, struct.pack(">Q", now()))
        elif cmd in (READ, WRITE):
            t, attributes, address, n, width, stream, master = struct.unpack(BUS, body[:N_BUS])
            await self.until(t)
            self.count += 1
            if self.waves and self.count == self.waves["first"]:
                await FallingEdge(self.dut.clk)
                cocotb.start_soon(self.record(self.waves))
            answer, data = 0, b""
            if dev not in (GP0, GP1) or n > 4:
                answer = DECERR
            elif cmd == READ:
                value, resp = await self.read(address, n)
                data = value.to_bytes(4, "little")[address & 3:][:n]
                answer = DECERR if resp else 0
            else:
                if await self.write(address, body[N_BUS:N_BUS + n]):
                    answer = DECERR
            out = struct.pack(BUS, now(), attributes | answer, address, n, width, stream, master)
            link.send(cmd, ident, flags | RESPONSE, dev, out + data)
        elif cmd == IRQ and dev == RESETS:
            line, value = struct.unpack(">IB", body[16:21])
            if line == 0:
                self.dut.resetn.value = 0 if value else 1

    # [transfers
    async def write(self, address, data):
        d = self.dut
        shift = address & 3
        await FallingEdge(d.clk)
        first = now()
        d.s_axi_awaddr.value = address & (1 << len(d.s_axi_awaddr)) - 1
        d.s_axi_wdata.value = int.from_bytes(data, "little") << 8 * shift
        d.s_axi_wstrb.value = (1 << len(data)) - 1 << shift
        d.s_axi_awvalid.value = d.s_axi_wvalid.value = d.s_axi_bready.value = 1
        taken = set()
        while len(taken) < 2:
            await ReadOnly()
            for c in ("aw", "w"):
                if c not in taken and int(getattr(d, f"s_axi_{c}ready").value):
                    taken.add(c)
            await RisingEdge(d.clk)
            await FallingEdge(d.clk)
            for c in taken:
                getattr(d, f"s_axi_{c}valid").value = 0
        while not int(d.s_axi_bvalid.value):
            await FallingEdge(d.clk)
        resp = int(d.s_axi_bresp.value)
        await RisingEdge(d.clk)
        await FallingEdge(d.clk)
        d.s_axi_bready.value = 0
        self.note("write", address, data, first)
        return resp

    async def read(self, address, n):
        d = self.dut
        await FallingEdge(d.clk)
        first = now()
        d.s_axi_araddr.value = address & (1 << len(d.s_axi_araddr)) - 1
        d.s_axi_arvalid.value = d.s_axi_rready.value = 1
        while True:
            await ReadOnly()
            ready = int(d.s_axi_arready.value)
            await RisingEdge(d.clk)
            await FallingEdge(d.clk)
            if ready:
                break
        d.s_axi_arvalid.value = 0
        while not int(d.s_axi_rvalid.value):
            await FallingEdge(d.clk)
        value, resp = int(d.s_axi_rdata.value), int(d.s_axi_rresp.value)
        await RisingEdge(d.clk)
        await FallingEdge(d.clk)
        d.s_axi_rready.value = 0
        self.note("read", address, value.to_bytes(4, "little")[address & 3:][:n], first)
        return value, resp
    # ]transfers

    def note(self, kind, address, data, first):
        if self.keep:
            self.log.append({"what": kind, "address": address, "data": data.hex(), "from": first, "to": now()})

    async def watch_irq(self):
        d = self.dut
        while True:
            await ReadOnly()
            new = int(d.irq.value) if d.irq.value.is_resolvable else 0
            for line in range(16):
                if (new ^ self.lines) >> line & 1:
                    self.link.id += 1
                    value = new >> line & 1
                    self.link.send(IRQ, self.link.id, POSTED, F2P, struct.pack(">QQIB", now(), 0, line, value))
                    if self.keep:
                        self.log.append({"what": "irq", "line": line, "value": value, "from": now(), "to": now()})
            self.lines = new
            await ValueChange(d.irq)

    # [memory
    # S_AXI_HP0: up to eight bursts of each kind are on their way, and an answer comes at least LATENCY clocks after its address.
    # The time of the memory itself is not modeled: PL_LATENCY says what the experiment needs.
    LATENCY, WAYS = int(os.environ.get("PL_LATENCY", 0)), 8

    async def hp_read(self):
        d, jobs = self.dut, []
        d.m_axi_arready.value = d.m_axi_rvalid.value = d.m_axi_rlast.value = 0
        d.m_axi_rresp.value = 0
        cocotb.start_soon(self.hp_data(jobs))
        while True:
            await FallingEdge(d.clk)
            d.m_axi_arready.value = len(jobs) < self.WAYS
            await ReadOnly()
            if int(d.m_axi_arvalid.value) and int(d.m_axi_arready.value):
                jobs.append((int(d.m_axi_araddr.value), int(d.m_axi_arlen.value) + 1, 1 << int(d.m_axi_arsize.value), int(d.m_axi_arid.value), now()))

    async def hp_data(self, jobs):
        d, wide = self.dut, len(self.dut.m_axi_rdata) // 8
        while True:
            await FallingEdge(d.clk)
            if not jobs or now() < jobs[0][4] + self.LATENCY * self.period:
                continue
            address, beats, size, ident, first = jobs.pop(0)
            data = self.link.memory(HP0, address, size=beats * size)
            for k in range(beats):
                lane = (address + k * size) % wide
                word = (data or bytes(beats * size))[k * size:(k + 1) * size]
                d.m_axi_rdata.value = int.from_bytes(bytes(lane) + word, "little")
                d.m_axi_rresp.value = 0 if data is not None else 3
                d.m_axi_rlast.value, d.m_axi_rid.value, d.m_axi_rvalid.value = int(k == beats - 1), ident, 1
                done = 0
                while not done:
                    await ReadOnly()
                    done = int(d.m_axi_rready.value)
                    if not done or k < beats - 1:
                        await FallingEdge(d.clk)
            await RisingEdge(d.clk)
            await Timer(1, "ns")
            d.m_axi_rvalid.value = d.m_axi_rlast.value = 0
            self.note("hp read", address, data or b"", first)
    # ]memory

    async def hp_write(self):
        d, answers = self.dut, []
        d.m_axi_awready.value = d.m_axi_wready.value = d.m_axi_bvalid.value = 0
        d.m_axi_bresp.value = 0
        cocotb.start_soon(self.hp_answer(answers))
        while True:
            await FallingEdge(d.clk)
            if not int(d.m_axi_awvalid.value) or len(answers) >= self.WAYS:
                continue
            address, beats, size = int(d.m_axi_awaddr.value), int(d.m_axi_awlen.value) + 1, 1 << int(d.m_axi_awsize.value)
            ident, first = int(d.m_axi_awid.value), now()
            d.m_axi_awready.value = 1
            await FallingEdge(d.clk)
            d.m_axi_awready.value = 0
            d.m_axi_wready.value = 1
            runs, wide, bad = [], len(d.m_axi_wdata) // 8, 0         # [address, bytes]: only where a strobe is 1
            for k in range(beats):
                while True:
                    await ReadOnly()
                    if int(d.m_axi_wvalid.value):
                        break
                    await FallingEdge(d.clk)
                word, strobes = (address // size * size + k * size) // wide * wide, int(d.m_axi_wstrb.value)
                for lane, byte in enumerate(int(d.m_axi_wdata.value).to_bytes(wide, "little")):
                    if strobes >> lane & 1:
                        if not runs or word + lane != runs[-1][0] + len(runs[-1][1]):
                            runs.append([word + lane, bytearray()])
                        runs[-1][1].append(byte)
                bad |= int(d.m_axi_wlast.value) != (k == beats - 1)
                await FallingEdge(d.clk)
            d.m_axi_wready.value = 0
            if bad:
                raise AssertionError(f"WLAST is not at the last of {beats} beats")
            ok = [self.link.memory(HP0, a, bytes(b)) is not None for a, b in runs]
            answers.append((0 if all(ok) else 3, ident, now()))
            for a, b in runs:
                self.note("hp write", a, b, first)

    async def hp_answer(self, answers):
        d = self.dut
        while True:
            await FallingEdge(d.clk)
            if not answers or now() < answers[0][2] + self.LATENCY * self.period:
                continue
            d.m_axi_bresp.value, d.m_axi_bid.value, _ = answers.pop(0)
            d.m_axi_bvalid.value = 1
            while True:
                await ReadOnly()
                done = int(d.m_axi_bready.value)
                await FallingEdge(d.clk)
                if done:
                    break
            d.m_axi_bvalid.value = 0


@cocotb.test()
async def pl(dut):
    await Pl(dut).run()
