"""生成绷带小瓶的四种短音效；仅使用 Python 标准库，固定随机种子。"""
from pathlib import Path
import math
import random
import struct
import wave

RATE = 22050
OUT = Path(__file__).resolve().parents[1] / "assets" / "audio" / "items"
TAU = math.tau


def save(name, samples):
    peak = max(0.001, max(abs(x) for x in samples))
    gain = 0.88 / peak
    pcm = b"".join(struct.pack("<h", int(max(-1, min(1, x * gain)) * 32767)) for x in samples)
    with wave.open(str(OUT / (name + ".wav")), "wb") as out:
        out.setparams((1, 2, RATE, len(samples), "NONE", "not compressed"))
        out.writeframes(pcm)


def seconds(duration):
    return [0.0] * round(duration * RATE)


def tone(buf, start, duration, freq, amp, decay=12, end_freq=None):
    begin = round(start * RATE)
    count = round(duration * RATE)
    for i in range(count):
        if begin + i >= len(buf):
            break
        t = i / RATE
        f = freq if end_freq is None else freq + (end_freq - freq) * t / duration
        phase = TAU * (freq * t if end_freq is None else (freq * t + (end_freq - freq) * t * t / (2 * duration)))
        buf[begin + i] += amp * math.exp(-decay * t) * math.sin(phase)


def noise(buf, start, duration, amp, decay=10, smooth=0.0, seed=1):
    rng = random.Random(seed)
    begin = round(start * RATE)
    count = round(duration * RATE)
    filtered = 0.0
    for i in range(count):
        if begin + i >= len(buf):
            break
        t = i / RATE
        raw = rng.uniform(-1, 1)
        filtered = filtered * smooth + raw * (1 - smooth)
        envelope = min(1.0, t * 500) * math.exp(-decay * t)
        buf[begin + i] += amp * envelope * filtered


def cap_open():
    buf = seconds(0.42)
    noise(buf, 0, 0.12, 0.65, 34, 0.15, 41)
    for freq, amp in [(1380, 0.28), (2370, 0.20), (3590, 0.12)]:
        tone(buf, 0, 0.22, freq, amp, 23)
    noise(buf, 0.07, 0.30, 0.22, 8, 0.72, 42)
    tone(buf, 0.055, 0.16, 790, 0.18, 22, 460)
    return buf


def cap_drop():
    buf = seconds(1.05)
    for hit, (start, amp, pitch) in enumerate([(0, 0.50, 1), (0.17, 0.32, 1.08), (0.31, 0.22, 1.16), (0.43, 0.14, 1.25), (0.54, 0.08, 1.31)]):
        noise(buf, start, 0.08, amp * 0.55, 48, 0.05, 70 + hit)
        for freq, level in [(1540, 0.28), (2670, 0.18), (4110, 0.11)]:
            tone(buf, start, 0.34, freq * pitch, amp * level, 17)
    return buf


def drink():
    buf = seconds(1.02)
    for gulp, start in enumerate([0.04, 0.34, 0.64]):
        noise(buf, start, 0.24, 0.48, 8, 0.94, 90 + gulp)
        tone(buf, start, 0.22, 270 - gulp * 22, 0.25, 10, 92)
        tone(buf, start + 0.08, 0.15, 150, 0.18, 13, 70)
    noise(buf, 0.82, 0.17, 0.18, 12, 0.86, 99)
    return buf


def glass_break():
    buf = seconds(1.35)
    noise(buf, 0, 0.34, 1.2, 13, 0.08, 120)
    tone(buf, 0, 0.12, 180, 0.32, 24, 72)
    rng = random.Random(121)
    for i in range(24):
        start = rng.uniform(0.015, 0.82)
        freq = rng.uniform(1700, 6100)
        tone(buf, start, rng.uniform(0.08, 0.28), freq, rng.uniform(0.035, 0.13), rng.uniform(12, 26))
        if i % 3 == 0:
            noise(buf, start, 0.06, 0.16, 35, 0.1, 130 + i)
    return buf


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name, build in [("vial_open", cap_open), ("cap_drop", cap_drop), ("vial_drink", drink), ("glass_break", glass_break)]:
        save(name, build())
        print(OUT / (name + ".wav"))
