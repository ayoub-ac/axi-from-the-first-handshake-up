"""bench.py - what hangs on the pins of the recorder in the laboratory: two sine waves and 21.5 degrees."""
import math

from parts import Adcs7476, Tmp102


def wave(hertz, height):
    return lambda t: round(2048 + height * math.sin(2 * math.pi * hertz * t * 1e-9))


def start(dut):
    dut.sdata.value = 0
    dut.scl_i.value = dut.sda_i.value = 1
    Adcs7476(dut, [wave(1000, 1500), wave(5000, 700)], 8, unknown="0")
    Tmp102(dut).value = 344
