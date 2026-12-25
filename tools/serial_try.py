"""serial_try.py - what a sum, COBS and a CRC-16 notice, and how long the frames are (Chapter 20): python tools/serial_try.py -> results/facts/serial.json"""
import json
import os
import random
import sys

BOOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, os.path.join(BOOK, "tests"))
from serial_line import cobs, crc16, groups, slip  # noqa: E402

N, TRIES = 1040, 20_000                                   # bytes of a packet of the recorder; damaged packets of each kind
rng = random.Random(21)
table = []
for b in range(256):
    c = b
    for _ in range(8):
        c = c >> 1 ^ (0x8408 if c & 1 else 0)
    table.append(c)


def crc(data):
    c = 0xFFFF
    for b in data:
        c = c >> 8 ^ table[(c ^ b) & 255]
    return c ^ 0xFFFF


assert all(crc(d) == crc16(d) for d in (b"", b"123456789", bytes(range(256))))
out = {"check": f"{crc(b'123456789'):04X}"}

# the distance at which two wrong bits would cancel: the order of x modulo the polynomial
c, order = 1 << 14, 1
while c != 1 << 15:
    c, order = c >> 1 ^ (0x8408 if c & 1 else 0), order + 1
out["two_bits_apart"] = order

# damage inside a packet, without COBS: how often does the checksum stay the same?
def two_bits(p):
    a, b = rng.sample(range(8 * N), 2)
    p[a // 8] ^= 1 << a % 8
    p[b // 8] ^= 1 << b % 8


def burst(p):
    """Up to 16 neighboring bits, the first and the last one wrong."""
    n = rng.randint(2, 16)
    e = (1 | 1 << n - 1 | rng.randrange(1 << n)) << rng.randrange(8 * N - n + 1)
    for k, x in enumerate(e.to_bytes(N, "little")):
        p[k] ^= x


def swap(p):
    a = rng.randrange(N - 1)
    while p[a] == p[a + 1]:
        a = rng.randrange(N - 1)
    p[a], p[a + 1] = p[a + 1], p[a]


for name, spoil in (("two_bits", two_bits), ("burst", burst), ("swap", swap)):
    miss = [0, 0]
    for _ in range(TRIES):
        p = bytearray(rng.randbytes(N))
        q = bytearray(p)
        spoil(q)
        miss[0] += sum(p) & 0xFFFF == sum(q) & 0xFFFF
        miss[1] += crc(p) == crc(q)
    out[name] = {"sum": 100 * miss[0] / TRIES, "crc": miss[1]}

# damage on the wire: COBS alone, and COBS with the CRC
for name in ("changed", "missing", "added"):
    alone = both = 0
    for _ in range(TRIES // 4):
        p = rng.randbytes(N)
        f = bytearray(cobs(p + crc(p).to_bytes(2, "little")))
        a = rng.randrange(len(f))
        if name == "changed":
            f[a] ^= 1 << rng.randrange(8)
        elif name == "missing":
            del f[a]
        else:
            f.insert(a, rng.randint(1, 255))
        if 0 in f:                                         # a new zero ends the frame here
            f = f[:f.index(0)]
        g = groups(f)
        if g is not None:
            alone += 1
            both += len(g) > 2 and crc(g[:-2]) == int.from_bytes(g[-2:], "little")
    out[name] = {"cobs": 100 * alone / (TRIES // 4), "crc": both}

# sizes for the payload with its CRC
sizes = [len(slip(rng.randbytes(N + 2))) for _ in range(2000)]
out["slip"] = {"typical": round(sum(sizes) / len(sizes)), "worst": len(slip(b"\xC0" * (N + 2)))}
sizes = [len(cobs(rng.randbytes(N + 2))) + 1 for _ in range(2000)]
out["cobs"] = {"typical": round(sum(sizes) / len(sizes)), "worst": len(cobs(b"\x01" * (N + 2))) + 1, "best": len(cobs(b"\0" * (N + 2))) + 1}
json.dump(out, open(os.path.join(BOOK, "results", "facts", "serial.json"), "w"), indent=1)
print(json.dumps(out, indent=1))
