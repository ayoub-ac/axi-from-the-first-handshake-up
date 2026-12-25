"""parts.py - models of the parts on the other side of the wires, written from their data sheets."""
import cocotb
from cocotb.simtime import get_sim_time
from cocotb.triggers import FallingEdge, First, RisingEdge, Timer


# [adc
class Adcs7476:
    """Two converters on one cs_n, as slow as the data sheet allows; `way` is the delay of the wires there and back."""

    def __init__(self, dut, level, way, unknown="X"):
        self.dut, self.level, self.way, self.unknown = dut, level, way, unknown
        self.samples, self.moments = [], []
        self.tasks = [cocotb.start_soon(self.run())]

    async def run(self):
        d, quiet = self.dut, -1e9
        while True:
            await FallingEdge(d.cs_n)
            t = get_sim_time("ns")
            assert t - quiet >= 50, "quiet time"
            self.moments.append(t)
            self.samples.append([f(t) for f in self.level])
            words = [f"{v:016b}" for v in self.samples[-1]]
            self.tasks.append(cocotb.start_soon(self.show(words, 0, 0, 20)))
            edges = [t]
            for k in range(1, 17):
                await FallingEdge(d.sclk)
                e = get_sim_time("ns")
                assert not int(d.cs_n.value) and e - edges[-1] >= (10 if k == 1 else 50), "edges"
                edges.append(e)
                if k < 16:
                    self.tasks.append(cocotb.start_soon(self.show(words, k, 7, 40)))
                else:                                       # t8: nobody drives the wire any more
                    self.tasks.append(cocotb.start_soon(self.show(None, k, 6, 6)))
            await RisingEdge(d.cs_n)
            quiet = get_sim_time("ns")

    async def show(self, words, k, hold, access):
        """The old bit goes after `hold` ns, the new one (if there is one) is there after `access` ns."""
        await Timer(self.way + max(hold, 1), "ns")
        self.dut.sdata.value = cocotb.types.LogicArray(self.unknown * len(self.level))
        if words:
            await Timer(access - max(hold, 1), "ns")
            self.dut.sdata.value = int("".join(w[k] for w in reversed(words)), 2)
# ]adc


# [slave
class Tmp102:
    """A TMP102 on two wires: address 48, register 0, two bytes; it can hold scl low. A start or a stop ends whatever it does."""

    def __init__(self, dut, address=0x48):
        self.dut, self.address, self.value = dut, address, 0
        self.scl, self.sda, self.stretch = 1, 1, 0
        self.log, self.task = [], None
        cocotb.start_soon(self.wires())
        cocotb.start_soon(self.run())

    async def wires(self):
        """A wire is 1 only if nobody pulls it down."""
        d = self.dut
        while True:
            d.scl_i.value = int(self.scl and not int(d.scl_low.value))
            d.sda_i.value = int(self.sda and not int(d.sda_low.value))
            await RisingEdge(d.clk)

    async def run(self):
        """sda changes while scl is 1: down is a start, up is a stop."""
        d = self.dut
        while True:
            await d.sda_i.value_change
            if int(d.scl_i.value):
                if self.task:
                    self.task.cancel()
                self.task = None if int(d.sda_i.value) else cocotb.start_soon(self.talk())

    async def bit(self, out=1):
        """One clock: 300 ns after scl has fallen, the chip shows its bit; it returns what is on the wire."""
        d = self.dut
        self.sda = out
        await RisingEdge(d.scl_i)
        await Timer(20, "ns")
        v = int(d.sda_i.value)
        await FallingEdge(d.scl_i)
        await Timer(300, "ns")
        return v

    async def byte(self):
        v = 0
        for _ in range(8):
            v = v << 1 | await self.bit()
        return v

    async def talk(self):
        self.sda = 1
        await FallingEdge(self.dut.scl_i)
        await Timer(300, "ns")
        a = await self.byte()
        if a >> 1 != self.address:
            return
        await self.bit(0)
        if self.stretch:                                  # "I need a moment"
            self.scl = 0
            await Timer(self.stretch, "ns")
            self.scl = 1
        if a & 1:
            word = (self.value & 0xFFF) << 4
            nack = 0
            while not nack:                               # until the master has enough
                for k in range(7, -1, -1):
                    await self.bit(word >> 8 + k & 1)
                word = word << 8 & 0xFF00
                nack = await self.bit()
            self.sda = 1
        else:
            while True:
                self.sda = 1
                self.log.append(await self.byte())
                await self.bit(0)
# ]slave
