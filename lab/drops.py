"""drops.py - how many packets of the recorder wait in Linux while a program sleeps: python3 lab/drops.py      output in results/text/drops.txt
The packets come through a network card made by TAP, in a network of its own (unshare), without root."""
import fcntl
import logging
import os
import socket
import struct
import subprocess
import sys

if os.environ.get("ALONE") != "1":
    os.execvpe("unshare", ["unshare", "-rn", sys.executable, *sys.argv], {**os.environ, "ALONE": "1", "LIMIT": open("/proc/sys/net/core/rmem_max").read().strip()})
logging.getLogger("scapy").setLevel(logging.CRITICAL)
from scapy.layers.inet import IP, UDP  # noqa: E402
from scapy.layers.l2 import Ether  # noqa: E402

for c in ("ip link set lo up", "ip tuntap add rec0 mode tap", "ip addr add 192.168.50.1/24 dev rec0", "ip link set rec0 up"):
    subprocess.run(c.split(), check=True)
card = os.open("/dev/net/tun", os.O_RDWR)
fcntl.ioctl(card, 0x400454CA, struct.pack("16sH", b"rec0", 0x0002 | 0x1000))      # TUNSETIFF, IFF_TAP | IFF_NO_PI
mac = subprocess.run(["ip", "-o", "link", "show", "rec0"], capture_output=True, text=True).stdout.split("link/ether ")[1][:17]
out = []


def say(line=""):
    out.append(line)
    print(line)


# [sleep
def kept(wanted, packets=8000):
    """The program sleeps while the packets arrive; afterwards it counts what is there."""
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    if wanted:
        s.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, wanted)
    s.bind(("", 40000))
    for number in range(packets):
        os.write(card, frame(number))
    room = s.getsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF)
    s.setblocking(False)
    got = 0
    while True:
        try:
            s.recv(2048)
            got += 1
        except BlockingIOError:
            return room, got, s
# ]sleep


HEAD = Ether(src="02:00:00:00:00:05", dst=mac) / IP(src="192.168.50.5", dst="192.168.50.1") / UDP(sport=5001, dport=40000, chksum=0)
WHOLE = bytes(HEAD / bytes(1040))


def frame(number):
    return WHOLE[:42] + number.to_bytes(4, "little") + WHOLE[46:]


say(f"net.core.rmem_max is {os.environ['LIMIT']}")
s = None
for wanted in (0, 100_000, 200_000, 4 << 20):
    if s:
        s.close()
    room, got, s = kept(wanted)
    say(f"{'nothing' if not wanted else wanted:>9} wanted, room {room:7}: {got:4} packets wait, {got * 0.256:5.1f} ms")
line = next(x.split() for x in open("/proc/net/udp") if ":9C40" in x)
say(f"/proc/net/udp: port 40000, drops {line[-1]}")
names, values = (x.split() for x in open("/proc/net/snmp") if x.startswith("Udp:"))
say(f"/proc/net/snmp: UdpRcvbufErrors {values[names.index('RcvbufErrors')]}")
open(os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "results", "text", "drops.txt"), "w", newline="\n").write("\n".join(out) + "\n")
