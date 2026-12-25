"""live_net.py - the recorder in the simulator, connected to the network of Linux through a TAP device (started by lab/live.py)."""
import fcntl
import json
import math
import os
import struct

import cocotb
from cocotb.simtime import get_sim_time
from cocotb.triggers import FallingEdge, RisingEdge, Timer

from parts import Adcs7476, Tmp102
from stream import Source
from test_links import start

# [tap
IFF_TAP, IFF_NO_PI, TUNSETIFF = 0x0002, 0x1000, 0x400454CA


def tap(name):
    """What Linux sends to this network card can be read here, and what is written here arrives in Linux."""
    fd = os.open("/dev/net/tun", os.O_RDWR | os.O_NONBLOCK)
    fcntl.ioctl(fd, TUNSETIFF, struct.pack("16sH", name.encode(), IFF_TAP | IFF_NO_PI))
    return fd
# ]tap


@cocotb.test()
async def live(dut):
    d, fd = dut, tap("rec0")
    d.sdata.value = d.s_axis_tvalid.value = 0
    d.scl_i.value = d.sda_i.value = d.m_axis_tready.value = 1
    await start(d)

    def wave(hertz, height):
        return lambda t: round(2048 + height * math.sin(2 * math.pi * hertz * t * 1e-9))
    Adcs7476(d, [wave(1000, 1500), wave(5000, 700)], 8)
    chip = Tmp102(d)
    chip.value = 344                                      # 21.5 degrees

    async def to_board():
        source = Source(d, "s_axis")
        while True:
            try:
                await source.send(os.read(fd, 2048).ljust(60, b"\0"))
            except BlockingIOError:
                await Timer(20, "us")
                await FallingEdge(d.clk)

    async def from_board():
        """LOSE=5: every fifth packet with samples disappears on the way."""
        frame, count, lose, log = bytearray(), 0, int(os.environ.get("LOSE", 0)), []
        while True:
            await RisingEdge(d.m_axis_tvalid)
            while True:
                await RisingEdge(d.clk)                   # what the MAC would see
                if not int(d.m_axis_tvalid.value):
                    break
                if not int(d.m_axis_tready.value):
                    continue
                frame.append(int(d.m_axis_tdata.value))
                if int(d.m_axis_tlast.value):
                    count += len(frame) > 1000
                    arrives = not lose or len(frame) < 1000 or count % lose != 0
                    if arrives:
                        os.write(fd, frame)
                    if len(frame) > 1000:                 # time in us, number, lost, does it arrive
                        log.append([round(get_sim_time("us"), 1), int.from_bytes(frame[42:46], "little"), int.from_bytes(frame[48:50], "little"), arrives])
                        with open(os.environ["LOG"], "w") as f:
                            json.dump(log, f)
                    frame.clear()

    async def busy():
        """BUSY=1: the MAC takes nothing for 1.6 ms, and the FIFO of the board has only 1024 words."""
        await Timer(3, "ms")
        d.m_axis_tready.value = 0
        await Timer(1600, "us")
        await FallingEdge(d.clk)
        d.m_axis_tready.value = 1
    if os.environ.get("BUSY"):
        cocotb.start_soon(busy())
    cocotb.start_soon(to_board())
    cocotb.start_soon(from_board())
    open(os.environ["READY"], "w").close()
    while os.path.exists(os.environ["READY"]):
        await Timer(100, "us")
    print("simulated", get_sim_time("us"), "us")
