"""record.py - the PC side of the recorder: python3 record.py ADDRESS [packets] [file.csv]"""
import socket
import struct
import sys

BOARD = (sys.argv[1], 5001)
WANTED = int(sys.argv[2]) if len(sys.argv) > 2 else 1000
table = open(sys.argv[3], "w") if len(sys.argv) > 3 else None

# [receive
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4 << 20)
s.settimeout(10)
s.sendto(b"\x01", BOARD)                      # "send it to me"

expected = None
got = in_board = on_the_way = 0
while got < WANTED:
    packet, sender = s.recvfrom(2048)
    # [count
    number, temperature, lost, clocks = struct.unpack_from("<IhHQ", packet)
    samples = list(struct.iter_unpack("<HH", packet[16:]))
    if expected is not None and number != expected:
        missing = (number - expected) % 2 ** 32
        full = (lost - lost_before) % 2 ** 16     # its FIFO had no room
        in_board += full
        on_the_way += missing - full
    expected, lost_before = (number + 1) % 2 ** 32, lost
    got += 1
    # ]count
    if table:
        for k, (a, b) in enumerate(samples):
            table.write(f"{clocks * 10 + k * 1000},{a},{b}\n")
s.sendto(b"\x00", BOARD)
# ]receive

print(f"{got} packets from {sender[0]}, the last one has number {number}")
print(f"temperature {temperature / 16:.2f} degrees, last samples {samples[-1]}")
print(f"lost in the board: {in_board}, lost on the way: {on_the_way}")
