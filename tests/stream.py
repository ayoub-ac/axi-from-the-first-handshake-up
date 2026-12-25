"""stream.py - both ends of an AXI4-Stream for the tests: random pauses, and the rules that every sender must keep.
Inputs of the design change at the falling edge, and both ends look at the rising edge, when nothing has moved yet."""
from cocotb.triggers import FallingEdge, RisingEdge


class Side:
    """The signals of one stream; a missing one has a fixed value."""

    def __init__(self, dut, prefix, clk=None):
        self.clk = clk if clk is not None else dut.clk
        for n in ("tdata", "tkeep", "tlast", "tuser", "tvalid", "tready"):
            setattr(self, n, getattr(dut, f"{prefix}_{n}", None))
        self.lanes = len(self.tdata) // 8

    def look(self):
        if not int(self.tvalid.value):
            return None
        data = int(self.tdata.value).to_bytes(self.lanes, "little")
        keep = int(self.tkeep.value) if self.tkeep is not None else (1 << self.lanes) - 1
        last = int(self.tlast.value) if self.tlast is not None else 0
        return data, keep, last


class Source(Side):
    """Sends packets of bytes. pause() says whether to wait for a clock."""

    # [send
    async def send(self, packet, pause=lambda: False, error=False):
        n = self.lanes
        for k in range(0, len(packet), n):
            while pause():
                await FallingEdge(self.clk)
            self.show(packet[k:k + n], k + n >= len(packet), error)
            taken, waited = False, 0
            while not taken:
                waited += 1
                assert waited < 100_000, "nobody takes this word"
                await RisingEdge(self.clk)
                taken = int(self.tready.value)
                await FallingEdge(self.clk)
            self.tvalid.value = 0
    # ]send

    def show(self, part, last, error):
        self.tdata.value = int.from_bytes(part, "little")
        if self.tkeep is not None:
            self.tkeep.value = (1 << len(part)) - 1
        if self.tlast is not None:
            self.tlast.value = last
        if self.tuser is not None:
            self.tuser.value = error and last
        self.tvalid.value = 1


class Sink(Side):
    """Takes packets and puts them into a list. For every second packet it is shy: it says "ready" only when it sees a word."""

    # [run
    async def run(self, packets, pause=lambda: False):
        packet, held = b"", None
        while True:
            shy = len(packets) % 2
            ready = not pause() and (not shy or int(self.tvalid.value))
            self.tready.value = ready
            await RisingEdge(self.clk)
            now = self.look()
            assert held in (None, now), f"{held} was taken back: {now}"
            held = None if ready else now
            if now and ready:
                data, keep, last = now
                packet += bytes(b for k, b in enumerate(data)
                                if keep >> k & 1)
                if last:
                    packets.append(packet)
                    packet = b""
            await FallingEdge(self.clk)
    # ]run


# [strict
def strict(wvalid):
    """A slave may wait for WVALID before it says AWREADY (IHI 0022, A3.3). This pause for the address channel does it."""
    while True:
        yield not int(wvalid.value)
# ]strict
