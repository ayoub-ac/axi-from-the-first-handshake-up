"""check_losses.py - pc/losses.py against a network that loses, delays and doubles packets: python3 tests/check_losses.py"""
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "pc"))
from losses import Losses  # noqa: E402

for seed in range(500):
    rng = random.Random(seed)
    number, lost = 2 ** 32 - rng.randrange(400), 2 ** 16 - rng.randrange(50)      # both counters pass their end
    way, board, sent = 0, 0, []
    for k in range(600):
        ends = k in (0, 599)                          # the first and the last packet arrive in their place
        if not ends and rng.random() < 0.1:           # no room in the FIFO: the next header knows it
            board += 1
            lost += 1
        elif not ends and rng.random() < 0.1:
            way += 1
        else:
            place = k if ends else k + rng.choice((0, 0, 0, rng.random() * 4))
            sent.append((min(place, 598.9) if not ends else place, (number + k) % 2 ** 32, lost % 2 ** 16))
            if not ends and rng.random() < 0.05:
                sent.append((min(place + 1.5, 598.95), *sent[-1][1:]))
    loss = Losses()
    for _, n, x in sorted(sent):
        loss.packet(n, x)
    assert (loss.in_board, loss.on_the_way) == (board, way), (seed, loss.in_board, board, loss.on_the_way, way)
print("500 recordings with 600 packets each: every loss is counted at the right place")
