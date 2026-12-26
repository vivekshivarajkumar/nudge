"""Synthesises the app's original sounds. Run: python3 tool/make_sounds.py"""
import math, os, shutil, struct, wave

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds")


def bell(freq, t):
    if t < 0:
        return 0
    parts = [(1, 1, 5), (2.0, 0.45, 8), (2.76, 0.28, 11), (5.4, 0.12, 20)]
    return min(t / 0.003, 1) * sum(
        a * math.exp(-d * t) * math.sin(2 * math.pi * freq * r * t) for r, a, d in parts
    )


def save(name, seconds, fn):
    raw = [fn(i / RATE) for i in range(int(seconds * RATE))]
    peak = max(map(abs, raw)) or 1
    fade = int(0.02 * RATE)
    data = b"".join(
        struct.pack("<h", int(v / peak * 0.8 * 32767 * min(1, (len(raw) - i) / fade)))
        for i, v in enumerate(raw)
    )
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)


os.makedirs(OUT, exist_ok=True)
# Signature: a quick "ti-ti-TING" (E6, B5, G#6)
save("bell", 0.95, lambda t: 0.6 * bell(1318.5, t) + 0.5 * bell(987.8, t - 0.09) + bell(1661.2, t - 0.2))
# Sent: short rising pop
save("sent", 0.12, lambda t: math.exp(-32 * t) * math.sin(2 * math.pi * (420 * t + 2600 * t * t)))


def clean(freq, t):
    """One pure, round note: soft start, quick fade, no echo."""
    soft = 0.5 - 0.5 * math.cos(math.pi * min(t / 0.012, 1))
    return soft * math.exp(-15 * t) * (
        math.sin(2 * math.pi * freq * t) + 0.08 * math.sin(4 * math.pi * freq * t)
    )


# Nudge: a single soft "tup" (A5)
save("nudge", 0.32, lambda t: clean(880, t))
# Android plays its notifications from its own copies.
RAW = os.path.join(OUT, "..", "..", "android", "app", "src", "main", "res", "raw")
for name in ("bell", "nudge"):
    shutil.copy(os.path.join(OUT, name + ".wav"), RAW)
