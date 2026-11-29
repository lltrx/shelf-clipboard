#!/usr/bin/env python3
"""Makes the welcome guide's sounds: Resources/Sounds/*.wav.

They're synthesized here from sine and triangle tones and filtered noise (the same recipes as the
approved design demo), so there are no recorded or licensed sounds in Shelf. Run it again after
changing a recipe:

    python3 scripts/make_sounds.py

Pure Python (no packages). Mono, 16-bit, 32 kHz. The noise uses a fixed seed, so the files only change
when a recipe does.
"""
import math
import os
import random
import struct
import wave

RATE = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Resources", "Sounds")


def exp_ramp(v0, v1, t0, t1, t):
    """Web Audio's exponentialRampToValueAtTime between (t0, v0) and (t1, v1)."""
    if t <= t0:
        return v0
    if t >= t1:
        return v1
    return v0 * (v1 / v0) ** ((t - t0) / (t1 - t0))


class Mix:
    def __init__(self, seconds):
        self.samples = [0.0] * int(RATE * seconds)

    def note(self, freq, at, dur, kind="sine", vol=0.6, slide=None):
        """A tone that starts at `at`, rises in 12 ms and fades out exponentially over `dur`."""
        phase = 0.0
        start = int(at * RATE)
        end = min(len(self.samples), int((at + dur + 0.05) * RATE))
        for i in range(start, end):
            t = i / RATE
            f = exp_ramp(freq, freq * slide, at, at + dur, t) if slide else freq
            phase += 2 * math.pi * f / RATE
            wave_value = math.sin(phase) if kind == "sine" else (2 / math.pi) * math.asin(math.sin(phase))
            if t < at + 0.012:
                gain = exp_ramp(0.0001, vol, at, at + 0.012, t)
            else:
                gain = exp_ramp(vol, 0.0001, at + 0.012, at + dur, t)
            self.samples[i] += wave_value * gain

    def air(self, at, dur, low, high, vol=0.4, seed=1):
        """Noise through a band-pass filter that sweeps from `low` to `high` Hz: a whoosh."""
        rng = random.Random(seed)
        x1 = x2 = y1 = y2 = 0.0
        q = 1.4
        start = int(at * RATE)
        end = min(len(self.samples), int((at + dur) * RATE))
        for i in range(start, end):
            t = i / RATE
            f = exp_ramp(low, high, at, at + dur, t)
            w = 2 * math.pi * f / RATE
            alpha = math.sin(w) / (2 * q)
            b0, b2 = alpha, -alpha
            a0, a1, a2 = 1 + alpha, -2 * math.cos(w), 1 - alpha
            x = rng.uniform(-1, 1)
            y = (b0 * x + b2 * x2 - a1 * y1 - a2 * y2) / a0
            x2, x1, y2, y1 = x1, x, y1, y
            peak = at + dur * 0.45
            gain = exp_ramp(0.0001, vol, at, peak, t) if t < peak else exp_ramp(vol, 0.0001, peak, at + dur, t)
            self.samples[i] += y * gain


def tick():
    m = Mix(0.12)
    m.note(2400, 0, 0.04, "triangle", 0.22)
    return m


def pop():
    m = Mix(0.25)
    m.note(600, 0, 0.13, "sine", 0.7, slide=1.7)
    m.note(1500, 0.015, 0.07, "triangle", 0.12)
    return m


def open_shelf():
    m = Mix(0.95)
    m.air(0, 0.42, 260, 2600, 0.32, seed=2)
    m.note(783.99, 0.2, 0.35, "sine", 0.45)
    m.note(1174.66, 0.3, 0.55, "sine", 0.4)
    return m


def close_shelf():
    m = Mix(0.4)
    m.air(0, 0.32, 2400, 320, 0.22, seed=3)
    return m


def success():
    m = Mix(1.3)
    m.note(659.25, 0, 0.5, "sine", 0.5)
    m.note(987.77, 0.09, 0.7, "sine", 0.45)
    m.note(1318.51, 0.18, 1.0, "sine", 0.3)
    return m


def intro():
    """Timed to the welcome animation: the shelf line draws, three cards land, the title appears."""
    m = Mix(2.95)
    m.air(0.08, 0.55, 380, 2400, 0.28, seed=4)
    m.note(523.25, 0.78, 0.55, "triangle", 0.45)
    m.note(659.25, 0.93, 0.55, "triangle", 0.45)
    m.note(783.99, 1.08, 0.6, "triangle", 0.45)
    m.note(1046.5, 1.25, 1.6, "sine", 0.35)
    m.note(1567.98, 1.3, 1.3, "sine", 0.12)
    return m


def fly():
    """The guide shrinking into the menu bar icon, then landing."""
    m = Mix(1.8)
    m.air(0, 0.62, 420, 4200, 0.36, seed=5)
    m.note(1567.98, 0.64, 0.7, "sine", 0.4)
    m.note(2093, 0.72, 1.0, "sine", 0.22)
    return m


SOUNDS = {"tick": tick, "pop": pop, "open": open_shelf, "close": close_shelf,
          "success": success, "intro": intro, "fly": fly}

# The demo played them through a 0.22 master gain. One gain for all keeps them as loud as each other
# was there; the loudest peak ends up at 0.8.
MASTER = 0.22


def main():
    os.makedirs(OUT, exist_ok=True)
    mixes = {name: make() for name, make in SOUNDS.items()}
    peak = max(abs(s) for m in mixes.values() for s in m.samples) * MASTER
    gain = MASTER * 0.8 / peak
    for name, m in mixes.items():
        path = os.path.join(OUT, name + ".wav")
        with wave.open(path, "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            frames = b"".join(struct.pack("<h", int(max(-1.0, min(1.0, s * gain)) * 32767)) for s in m.samples)
            f.writeframes(frames)
        print(f"{name}.wav  {len(m.samples) / RATE:.2f} s  {os.path.getsize(path) // 1024} KB")


if __name__ == "__main__":
    main()
