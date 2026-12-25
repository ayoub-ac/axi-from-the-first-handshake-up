"""serial_line.py - packets on a serial line in Python: CRC-16, COBS and the escape bytes of RFC 1055 (tests, tools/serial_try.py)."""


# [cobs
def crc16(data):
    c = 0xFFFF
    for b in data:
        c ^= b
        for _ in range(8):
            c = c >> 1 ^ (0x8408 if c & 1 else 0)
    return c ^ 0xFFFF


def cobs(data):
    """Each group: its length + 1, then its bytes; the zeros are gone."""
    out, group = b"", b""
    for b in data + b"\0":
        if b == 0:
            out, group = out + bytes([len(group) + 1]) + group, b""
        else:
            group += bytes([b])
            if len(group) == 254:
                out, group = out + b"\xFF" + group, b""
    return out


def packed(data):
    return cobs(data + crc16(data).to_bytes(2, "little")) + b"\0"
# ]cobs


def groups(frame):
    """The bytes in a frame without its zero, or None if the lengths do not fit."""
    out, i = b"", 0
    while i < len(frame):
        n = frame[i]
        if i + n > len(frame) or n == 0:
            return None
        out += frame[i + 1:i + n]
        i += n
        if n < 255 and i < len(frame):
            out += b"\0"
    return out


def unpacked(frame):
    """The packet in a frame, or None."""
    out = groups(frame[:-1])
    return out[:-2] if out and len(out) > 2 and crc16(out[:-2]) == int.from_bytes(out[-2:], "little") else None


def slip(data):
    """RFC 1055, without the END in front."""
    return data.replace(b"\xDB", b"\xDB\xDD").replace(b"\xC0", b"\xDB\xDC") + b"\xC0"
