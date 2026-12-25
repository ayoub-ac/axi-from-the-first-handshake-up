"""jitter.py - a sine and a converter whose start comes a little late now and then (Chapter 18): python tools/jitter.py -> results/facts/adc.jitter.json"""
import json
import math
import os
import random

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "results", "facts", "adc.jitter.json")
N, HALF = 4096, 2047.5                                     # samples, half of the range in steps


def bits(freq, late):
    """How many good bits are left if each sample comes 0 to `late` clocks of 10 ns too late, at random."""
    rng, w = random.Random(18), 2 * math.pi * freq
    y = [round(HALF + HALF * math.sin(w * (k * 1e-6 + rng.randint(0, late) * 1e-8) + 0.1)) for k in range(N)]
    mean = sum(y) / N
    s = 2 / N * sum(v * math.sin(w * k * 1e-6) for k, v in enumerate(y))
    c = 2 / N * sum(v * math.cos(w * k * 1e-6) for k, v in enumerate(y))
    err = math.sqrt(sum((v - mean - s * math.sin(w * k * 1e-6) - c * math.cos(w * k * 1e-6)) ** 2 for k, v in enumerate(y)) / N)
    snr = 20 * math.log10(math.hypot(s, c) / math.sqrt(2) / err)
    return {"error": round(err, 2), "db": round(snr, 1), "bits": round((snr - 1.76) / 6.02, 1)}


def whole(freq):
    """The nearest frequency with a whole number of periods in N samples."""
    return round(freq * N * 1e-6) / (N * 1e-6)


out = {f"{f // 1000}k": {str(late): bits(whole(f), late) for late in (0, 1, 3)} for f in (1000, 10_000, 100_000)}
out["slope"] = round(2 * math.pi * 1e5 * 2048 * 1e-9, 3)     # steps per ns, 100 kHz, full range
json.dump(out, open(OUT, "w"), indent=1)
print(json.dumps(out, indent=1))
