#!/usr/bin/env python3
"""牌桌树脂麻将牌音效离线合成（NumPy only）。

按 audio/音效生成提示词.md 生成 8 个键各 8 个 take。只依赖 numpy，
使用固定种子；在项目根目录运行：
    python tools/synth_tile_audio.py
默认写入 assets/audio/tile/，并生成 measurements.csv 方便复验。
"""
from __future__ import annotations

import argparse
import csv
import math
import wave
from pathlib import Path

import numpy as np

RATE = 44100
TAU = 2.0 * math.pi
PEAK_DBFS = -3.0
PEAK = 10.0 ** (PEAK_DBFS / 20.0)

# 同一张硬树脂牌的典型模态（频率比、相对幅值、衰减时间常数）
TILE_RATIOS = np.array([1.00, 1.43, 1.86, 2.37, 2.94, 3.61, 4.32, 5.10])
TILE_AMPS = np.array([1.00, 0.78, 0.62, 0.48, 0.36, 0.27, 0.18, 0.12])
TILE_TAUS = np.array([0.016, 0.014, 0.011, 0.009, 0.007, 0.0055, 0.0045, 0.0035])

LOW_MODES = [  # ratio, amplitude, tau(s)
    (0.50, 0.62, 0.155),
    (0.73, 0.72, 0.135),
    (1.00, 1.00, 0.105),
    (1.37, 0.52, 0.070),
    (1.82, 0.34, 0.050),
    (2.24, 0.24, 0.038),
    (2.82, 0.15, 0.026),
]

THOCK_MODES = [  # 桌面/木头的短促低共振
    (0.54, 0.50, 0.110),
    (0.78, 0.75, 0.085),
    (1.00, 1.00, 0.065),
    (1.34, 0.45, 0.045),
    (1.78, 0.28, 0.032),
    (2.25, 0.18, 0.022),
]

# 打牌的低频主体：让各模态的相位有正有负，既不像单个正弦波「咚」，
# 也让 8 个 take 的峰值因数（响度）落在相近的范围。
BODY_SIGNS = (0.0, math.pi, 0.0, math.pi, 0.0, math.pi, 0.0, math.pi)


def time_axis(n: int) -> np.ndarray:
    return np.arange(n, dtype=np.float64) / RATE


def peak_norm(x: np.ndarray) -> np.ndarray:
    x = np.asarray(x, dtype=np.float64)
    m = float(np.max(np.abs(x)))
    return x / m if m > 0 else x


def rise(t: np.ndarray, tau: float = 0.00028) -> np.ndarray:
    return 1.0 - np.exp(-t / tau)


def band_noise(rng: np.random.Generator, n: int, low: float | None = None,
               high: float | None = None, order: int = 2) -> np.ndarray:
    """单位 RMS 的 FFT 整形噪声（Butterworth 幅频形状）。"""
    x = rng.standard_normal(n)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / RATE)
    h = np.ones_like(f)
    if low is not None:
        h *= 1.0 / np.sqrt(1.0 + (low / np.maximum(f, 1e-6)) ** (2 * order))
    if high is not None:
        h *= 1.0 / np.sqrt(1.0 + (f / high) ** (2 * order))
    y = np.fft.irfft(spec * h, n)
    rms = float(np.sqrt(np.mean(y * y)))
    return y / rms if rms > 0 else y


def noise_burst(n: int, rng: np.random.Generator, low: float, high: float,
                tau: float, attack_ms: float = 0.2, order: int = 2) -> np.ndarray:
    """短促宽带碰撞噪声；attack_ms 是到 90% 所需时间（按指数上升近似）。"""
    t = time_axis(n)
    raw = band_noise(rng, n, low, high, order)
    env = (1.0 - np.exp(-t / (attack_ms * 1e-3 / 2.3))) * np.exp(-t / tau)
    return peak_norm(raw * env)


def windowed_band_noise(n: int, rng: np.random.Generator, low: float, high: float,
                        order: int = 1) -> np.ndarray:
    raw = band_noise(rng, n, low, high, order)
    w = np.sin(np.linspace(0.0, np.pi, n, endpoint=False)) ** 2
    return peak_norm(raw * w)


def resin_modes(n: int, rng: np.random.Generator, base: float,
                brightness: float = 1.0, tau_scale: float = 1.0) -> np.ndarray:
    """多个非谐阻尼模态叠加；返回峰值归一化的单次硬质碰撞体。"""
    t = time_axis(n)
    out = np.zeros(n, dtype=np.float64)
    for i in range(len(TILE_RATIOS)):
        amp = TILE_AMPS[i] * (brightness ** i) * rng.uniform(0.82, 1.10)
        freq = base * TILE_RATIOS[i] * rng.uniform(0.994, 1.006)
        tau = TILE_TAUS[i] * tau_scale * rng.uniform(0.9, 1.1)
        phase = rng.uniform(0.0, TAU)
        out += amp * np.sin(TAU * freq * t + phase) * np.exp(-t / tau)
    out *= rise(t)
    return peak_norm(out)


def table_thock(n: int, rng: np.random.Generator, base: float = 200.0,
                tau_scale: float = 1.0, brightness: float = 0.9) -> np.ndarray:
    t = time_axis(n)
    b = base * rng.uniform(0.92, 1.08)
    out = np.zeros(n, dtype=np.float64)
    for i, (ratio, amp, tau) in enumerate(THOCK_MODES):
        freq = b * ratio * rng.uniform(0.985, 1.015)
        a = amp * (brightness ** i) * rng.uniform(0.85, 1.08)
        ph = rng.uniform(0.0, TAU)
        out += a * np.sin(TAU * freq * t + ph) * np.exp(-t / (tau * tau_scale * rng.uniform(0.9, 1.1)))
    out *= rise(t)
    return peak_norm(out)


def add_at(buf: np.ndarray, event: np.ndarray, start_s: float, gain: float = 1.0) -> None:
    start = int(round(start_s * RATE))
    if start < 0:
        event = event[-start:]
        start = 0
    if start >= len(buf):
        return
    n = min(len(event), len(buf) - start)
    if n > 0:
        buf[start:start + n] += gain * event[:n]


def finish(x: np.ndarray, fade_ms: float = 12.0) -> np.ndarray:
    """峰值 -3 dBFS，去掉尾部静音只留约 20 ms，尾部柔和收掉。"""
    x = np.asarray(x, dtype=np.float64).copy()
    x -= float(np.mean(x))
    peak = float(np.max(np.abs(x)))
    if peak == 0:
        return x
    threshold = peak * 10.0 ** (-55.0 / 20.0)
    nz = np.flatnonzero(np.abs(x) > threshold)
    if len(nz) == 0:
        return x
    i0 = max(0, int(nz[0]) - int(0.0002 * RATE))
    i1 = min(len(x), int(nz[-1]) + int(0.020 * RATE))
    x = x[i0:i1].copy()
    fade_n = min(int(fade_ms * 1e-3 * RATE), len(x))
    if fade_n > 1:
        ramp = 0.5 * (1.0 + np.cos(np.linspace(0.0, np.pi, fade_n)))
        x[-fade_n:] *= ramp
    x = peak_norm(x) * PEAK
    return x


def quantize(x: np.ndarray) -> np.ndarray:
    return np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")


def write_wav(path: Path, x: np.ndarray) -> None:
    pcm = quantize(x)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


# ----------------------------------------------------------------------------
# tile_select — 单张最轻的触碰
# ----------------------------------------------------------------------------
def make_select(idx: int) -> np.ndarray:
    rng = np.random.default_rng(7100 + idx)
    dur = rng.uniform(0.064, 0.082)
    n = int(round(dur * RATE))
    buf = np.zeros(n)
    base = rng.uniform(3000.0, 3380.0)
    ev = (0.86 * resin_modes(n, rng, base, rng.uniform(1.0, 1.12), rng.uniform(0.55, 0.72))
          + 0.46 * noise_burst(n, rng, 2400.0, 16000.0, 0.0009, 0.12)
          + 0.05 * noise_burst(n, rng, 3000.0, 11000.0, 0.005, 0.4, order=1))
    add_at(buf, ev, 0.0)
    return finish(buf, fade_ms=8.0)


# ----------------------------------------------------------------------------
# tile_draw — 软刮擦 + 轻敲 + 稍后一声极轻的落定
# ----------------------------------------------------------------------------
def make_draw(idx: int) -> np.ndarray:
    rng = np.random.default_rng(7200 + idx)
    dur = rng.uniform(0.165, 0.205)
    n = int(round(dur * RATE))
    buf = np.zeros(n)
    base = rng.uniform(2880.0, 3120.0)
    bright = rng.uniform(1.00, 1.07)
    tau_scale = rng.uniform(0.74, 0.92)

    n_main = int(round(0.115 * RATE))
    main = (0.82 * resin_modes(n_main, rng, base, bright, tau_scale)
            + 0.34 * noise_burst(n_main, rng, 2400.0, 15000.0, 0.0013, 0.18)
            + 0.045 * noise_burst(n_main, rng, 2600.0, 9000.0, 0.008, 0.5, order=1))
    add_at(buf, main, 0.0)

    gap = rng.uniform(0.022, 0.034)
    n_sec = int(round(0.085 * RATE))
    second = (0.62 * resin_modes(n_sec, rng, base * rng.uniform(0.88, 0.97),
                                 bright * 0.94, tau_scale * rng.uniform(0.75, 0.95))
              + 0.30 * noise_burst(n_sec, rng, 2200.0, 14000.0, 0.0012, 0.2))
    add_at(buf, second, gap, gain=rng.uniform(0.16, 0.24))

    # 落回手牌/牌河时极轻的一声；它也让 0.10 秒的极短版尾巴自然收到位
    n_thr = int(round(0.070 * RATE))
    third = (0.62 * resin_modes(n_thr, rng, base * rng.uniform(0.82, 0.92),
                                bright * 0.86, tau_scale * 0.72)
             + 0.24 * noise_burst(n_thr, rng, 2000.0, 12000.0, 0.0010, 0.2))
    add_at(buf, third, gap + rng.uniform(0.030, 0.050), gain=rng.uniform(0.04, 0.08))

    # 构造上全部是 2 kHz 以上的模态与带通噪声，无需额外高通（高通会在 -55 dB 处留下振铃尾巴）
    return finish(buf, fade_ms=10.0)


# ----------------------------------------------------------------------------
# tile_discard — 硬树脂「咔」+ 实心木桌的短促闷响与余振
# ----------------------------------------------------------------------------
def make_discard(idx: int) -> np.ndarray:
    rng = np.random.default_rng(7300 + idx)
    dur = rng.uniform(0.385, 0.435)
    n = int(round(dur * RATE))
    t = time_axis(n)
    pitch = rng.uniform(0.94, 1.06)

    body = np.zeros(n)
    for i, (ratio, amp, tau) in enumerate(LOW_MODES):
        f = 183.0 * pitch * ratio * rng.uniform(0.985, 1.015)
        ph = BODY_SIGNS[i]
        body += amp * np.sin(TAU * f * t + ph) * np.exp(-t / (tau * rng.uniform(0.9, 1.1)))
    body *= rise(t)
    body = peak_norm(body)

    low_noise = peak_norm(band_noise(rng, n, 75.0, 420.0, 2) * rise(t) * np.exp(-t / 0.050))
    felt = noise_burst(n, rng, 250.0, 1400.0, 0.006, 0.25, order=2)
    clack_modes = resin_modes(n, rng, rng.uniform(1320.0, 1560.0), 0.86, 0.70)
    clack_noise = noise_burst(n, rng, 1200.0, 11000.0, 0.0016, 0.14)
    tail = peak_norm(band_noise(rng, n, 90.0, 430.0, 2) * (1.0 - np.exp(-t / 0.012)) * np.exp(-t / 0.11))

    mix = (1.00 * body + 0.30 * low_noise + 0.22 * felt
           + 0.34 * clack_modes + 0.52 * clack_noise + 0.050 * tail)
    return finish(mix, fade_ms=16.0)


# ----------------------------------------------------------------------------
# tile_sort — 7–9 声不均等的干点击 + 极轻牌面摩擦
# ----------------------------------------------------------------------------
def make_sort(idx: int) -> np.ndarray:
    rng = np.random.default_rng(7400 + idx)
    dur = rng.uniform(0.88, 1.16)
    n = int(round(dur * RATE))
    buf = np.zeros(n)

    count = int(rng.choice([7, 8, 9], p=[0.2, 0.45, 0.35]))
    start = rng.uniform(0.006, 0.018)
    tail_pad = rng.uniform(0.10, 0.14)
    span = dur - start - tail_pad
    weights = rng.lognormal(0.0, 0.38, count - 1)
    gaps = weights * (span / float(weights.sum()))
    times = start + np.concatenate([[0.0], np.cumsum(gaps)])

    base_take = rng.uniform(2620.0, 3000.0)
    for i, tm in enumerate(times):
        ne = int(round(min(0.16, dur - tm) * RATE))
        base = base_take * rng.uniform(0.89, 1.09)
        bright = rng.uniform(0.92, 1.08)
        tau_scale = rng.uniform(0.52, 0.80)
        ev = (0.86 * resin_modes(ne, rng, base, bright, tau_scale)
              + 0.46 * noise_burst(ne, rng, 1900.0, 13000.0, 0.0011, 0.16)
              + 0.04 * noise_burst(ne, rng, 2400.0, 8000.0, 0.004, 0.35, order=1))
        if rng.random() < 0.85:
            ev += rng.uniform(0.08, 0.16) * table_thock(ne, rng, base=rng.uniform(185.0, 255.0),
                                                       tau_scale=rng.uniform(0.45, 0.70))
        gain = rng.uniform(0.55, 1.0)
        add_at(buf, ev, tm, gain=gain)

    # 手牌轻擦声：非常轻的带通噪声，Hann 窗
    for _ in range(int(rng.integers(2, 5))):
        width = rng.uniform(0.025, 0.070)
        ns = int(round(width * RATE))
        scrape = windowed_band_noise(ns, rng, rng.uniform(2200.0, 3000.0),
                                     rng.uniform(5000.0, 8000.0), order=1)
        center = rng.uniform(start + 0.02, dur - 0.05)
        add_at(buf, scrape, center - width * 0.5, gain=rng.uniform(0.015, 0.045))

    return finish(buf, fade_ms=12.0)


# ----------------------------------------------------------------------------
# meld — 三声紧凑的硬树脂牌连敲
# ----------------------------------------------------------------------------
def make_meld(idx: int) -> np.ndarray:
    rng = np.random.default_rng(7500 + idx)
    # 缓冲区留够长，让最后一声的 0.35 s 尾巴完整收掉（finish 会裁到实际有声长度）
    dur = rng.uniform(0.40, 0.45)
    n = int(round(dur * RATE))
    buf = np.zeros(n)
    t0 = rng.uniform(0.0, 0.004)
    times = [t0, t0 + rng.uniform(0.055, 0.075)]
    times.append(times[1] + rng.uniform(0.058, 0.082))
    base_take = rng.uniform(2050.0, 2380.0)
    gains = [rng.uniform(0.82, 1.0), rng.uniform(0.72, 0.92), rng.uniform(0.82, 1.0)]

    for i, tm in enumerate(times):
        ne = int(round(0.20 * RATE))
        base = base_take * rng.uniform(0.92, 1.09)
        ev = (0.86 * resin_modes(ne, rng, base, rng.uniform(0.93, 1.05), rng.uniform(0.72, 0.95))
              + 0.50 * noise_burst(ne, rng, 2000.0, 14000.0, 0.0012, 0.16)
              + 0.22 * table_thock(ne, rng, base=rng.uniform(185.0, 240.0), tau_scale=rng.uniform(0.5, 0.7)))
        add_at(buf, ev, tm, gain=gains[i])
    return finish(buf, fade_ms=12.0)


# ----------------------------------------------------------------------------
# kan — 四张一起落下，再补一声较轻的确认敲击
# ----------------------------------------------------------------------------
def make_kan(idx: int) -> np.ndarray:
    rng = np.random.default_rng(7600 + idx)
    dur = rng.uniform(0.405, 0.455)
    n = int(round(dur * RATE))
    buf = np.zeros(n)

    offsets = [0.0, rng.uniform(0.0015, 0.003), rng.uniform(0.0035, 0.006), rng.uniform(0.006, 0.010)]
    base_take = rng.uniform(1250.0, 1550.0)
    for off in offsets:
        ne = int(round(0.20 * RATE))
        ev = (0.85 * resin_modes(ne, rng, base_take * rng.uniform(0.90, 1.10), rng.uniform(0.82, 0.98), rng.uniform(0.75, 0.95))
              + 0.50 * noise_burst(ne, rng, 1400.0, 12000.0, 0.0015, 0.16)
              + 0.22 * table_thock(ne, rng, base=rng.uniform(165.0, 220.0), tau_scale=rng.uniform(0.6, 0.85)))
        add_at(buf, ev, off, gain=rng.uniform(0.75, 1.0))
    # 较长的木质低共振
    buf += 0.30 * table_thock(n, rng, base=rng.uniform(165.0, 195.0), tau_scale=rng.uniform(0.9, 1.15))

    # 单声更轻的确认敲击
    t2 = rng.uniform(0.165, 0.20)
    ne2 = int(round(0.14 * RATE))
    tap = (0.82 * resin_modes(ne2, rng, rng.uniform(2150.0, 2550.0), rng.uniform(0.88, 1.0), rng.uniform(0.65, 0.82))
           + 0.44 * noise_burst(ne2, rng, 1900.0, 14000.0, 0.0011, 0.16)
           + 0.15 * table_thock(ne2, rng, base=rng.uniform(210.0, 260.0), tau_scale=0.55))
    add_at(buf, tap, t2, gain=rng.uniform(0.42, 0.56))
    return finish(buf, fade_ms=12.0)


# ----------------------------------------------------------------------------
# riichi — 塑料点数棒轻点硬板，一点中空余振，随后极轻滑移
# ----------------------------------------------------------------------------
def make_riichi(idx: int) -> np.ndarray:
    rng = np.random.default_rng(7700 + idx)
    dur = rng.uniform(0.28, 0.33)
    n = int(round(dur * RATE))
    buf = np.zeros(n)

    ne = int(round(0.17 * RATE))
    tap = (0.85 * resin_modes(ne, rng, rng.uniform(2450.0, 2950.0), rng.uniform(0.90, 1.02), rng.uniform(0.72, 0.90))
           + 0.44 * noise_burst(ne, rng, 2200.0, 15000.0, 0.0011, 0.16))
    add_at(buf, tap, 0.0)

    # 中空板面短共振
    t = time_axis(n)
    f1 = rng.uniform(540.0, 690.0)
    f2 = f1 * rng.uniform(1.55, 1.75)
    hollow = (0.24 * np.sin(TAU * f1 * t + rng.uniform(0.0, TAU)) * np.exp(-t / rng.uniform(0.045, 0.060))
              + 0.10 * np.sin(TAU * f2 * t + rng.uniform(0.0, TAU)) * np.exp(-t / rng.uniform(0.030, 0.040)))
    hollow *= rise(t)
    buf += peak_norm(hollow) * 0.17

    # 极轻的滑移噪声
    width = rng.uniform(0.14, 0.18)
    begin = rng.uniform(0.055, 0.080)
    ns = int(round(width * RATE))
    slide = windowed_band_noise(ns, rng, rng.uniform(1600.0, 2200.0), rng.uniform(5000.0, 7000.0), order=1)
    add_at(buf, slide, begin, gain=rng.uniform(0.060, 0.090))
    return finish(buf, fade_ms=12.0)


# ----------------------------------------------------------------------------
# wall — 大量牌在毛毡桌面上翻动碰撞的密集乱响
# ----------------------------------------------------------------------------
def make_wall(idx: int) -> np.ndarray:
    rng = np.random.default_rng(7800 + idx)
    dur = rng.uniform(1.80, 1.96)
    n = int(round(dur * RATE))
    buf = np.zeros(n)

    # 牌堆从开始翻动到渐稀：主要密度在早中段，尾段仍有零散牌落下
    n_main = int(rng.integers(60, 76))
    n_mid = int(rng.integers(14, 22))
    n_late = int(rng.integers(10, 15))
    ts_main = rng.beta(1.2, 1.4, n_main) * (dur - 0.20) + 0.010
    ts_mid = rng.uniform(0.06 * dur, 0.78 * dur, n_mid)
    ts_late = rng.uniform(0.72 * dur, 0.91 * dur, n_late)
    times = np.sort(np.concatenate([ts_main, ts_mid, ts_late]))

    extra = []
    for tm in times:
        if rng.random() < 0.22:
            te = tm + rng.uniform(0.003, 0.016)
            if te < dur - 0.04:
                extra.append(te)
            if rng.random() < 0.25:
                te2 = te + rng.uniform(0.008, 0.022)
                if te2 < dur - 0.04:
                    extra.append(te2)
    times = np.sort(np.concatenate([times, np.array(extra)]))
    times = times[times < dur - 0.03]
    # 第一声保证是满力度起音
    times = np.concatenate([[0.002], times[times > 0.012]])

    for j, tm in enumerate(times):
        kind = rng.random()
        if kind < 0.68:
            base = rng.uniform(2300.0, 4100.0)
            bright = rng.uniform(0.90, 1.10)
            tau_scale = rng.uniform(0.42, 0.68)
            is_table = False
        elif kind < 0.92:
            base = rng.uniform(1300.0, 2300.0)
            bright = rng.uniform(0.80, 0.98)
            tau_scale = rng.uniform(0.55, 0.80)
            is_table = True
        else:
            base = rng.uniform(800.0, 1250.0)
            bright = rng.uniform(0.72, 0.90)
            tau_scale = rng.uniform(0.70, 1.00)
            is_table = True
        ne = int(round(min(0.17, dur - tm) * RATE))
        ev = 0.88 * resin_modes(ne, rng, base, bright, tau_scale)
        if is_table:
            ev += 0.45 * noise_burst(ne, rng, 1200.0, 10000.0, 0.0013, 0.16)
            ev += rng.uniform(0.14, 0.28) * table_thock(ne, rng, base=rng.uniform(170.0, 260.0),
                                                       tau_scale=rng.uniform(0.4, 0.7))
        else:
            ev += 0.40 * noise_burst(ne, rng, 1900.0, 14000.0, 0.0010, 0.14)
        gain = 1.0 if j == 0 else float(np.clip(rng.lognormal(mean=-0.55, sigma=0.28), 0.22, 1.0))
        add_at(buf, ev, tm, gain=gain)

    # 牌面在毛毡上拖动/翻面的低幅噪声
    for _ in range(int(rng.integers(5, 9))):
        width = rng.uniform(0.06, 0.20)
        ns = int(round(width * RATE))
        scrape = windowed_band_noise(ns, rng, rng.uniform(600.0, 1400.0),
                                     rng.uniform(3000.0, 6000.0), order=1)
        center = rng.uniform(0.02 + width * 0.5, dur - 0.08 - width * 0.5)
        add_at(buf, scrape, center - width * 0.5, gain=rng.uniform(0.02, 0.06))

    return finish(buf, fade_ms=16.0)


GENERATORS = {
    "tile_select": make_select,
    "tile_draw": make_draw,
    "tile_discard": make_discard,
    "tile_sort": make_sort,
    "meld": make_meld,
    "kan": make_kan,
    "riichi": make_riichi,
    "wall": make_wall,
}

TAKES = 8
LETTERS = "abcdefgh"


def analyze(pcm: np.ndarray) -> dict:
    x = pcm.astype(np.float64) / 32768.0
    n = len(x)
    X = np.fft.rfft(x)
    p = np.abs(X) ** 2
    f = np.fft.rfftfreq(n, 1.0 / RATE)
    total = float(p.sum())
    centroid = float((f * p).sum() / total) if total > 0 else 0.0
    low = float(p[f < 500.0].sum() / total) if total > 0 else 0.0
    peak = float(np.max(np.abs(x)))
    rms = float(np.sqrt(np.mean(x * x)))
    # 包络（|x| 的 0.5 ms 滑动 RMS）到达峰值 10% 的时间——衡量起音
    win = max(1, int(0.0005 * RATE))
    env = np.sqrt(np.convolve(x * x, np.ones(win) / win, mode="same"))
    env_peak = float(env.max())
    onset10 = float(np.argmax(env > env_peak * 0.1) / RATE * 1000.0) if env_peak > 0 else 0.0
    return {
        "duration": n / RATE,
        "peak_dbfs": 20 * math.log10(max(peak, 1e-12)),
        "rms_dbfs": 20 * math.log10(max(rms, 1e-12)),
        "centroid_hz": centroid,
        "low500_fraction": low,
        "onset10_ms": onset10,
        "pcm_peak_int": int(np.max(np.abs(pcm.astype(np.int32)))),
    }


def main() -> None:
    here = Path(__file__).resolve().parent
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(here.parent / "assets" / "audio" / "tile"))
    ap.add_argument("--keys", default=",".join(GENERATORS))
    args = ap.parse_args()
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    rows = []
    for key in [k.strip() for k in args.keys.split(",") if k.strip()]:
        gen = GENERATORS[key]
        for i in range(TAKES):
            x = gen(i)
            assert np.all(np.isfinite(x)), f"{key} {i}: non-finite"
            assert abs(float(np.max(np.abs(x))) - PEAK) < 1e-6, f"{key} {i}: peak not normalized"
            pcm = quantize(x)
            path = out / f"{key}_{LETTERS[i]}.wav"
            write_wav(path, x)
            row = {"key": key, "take": LETTERS[i], "file": path.name, **analyze(pcm)}
            rows.append(row)
            print(f"{row['file']:24s} dur={row['duration']:.3f}s peak={row['peak_dbfs']:.2f} "
                  f"rms={row['rms_dbfs']:.2f} centroid={row['centroid_hz']:.0f}Hz "
                  f"low={row['low500_fraction']*100:.1f}% onset10={row['onset10_ms']:.2f}ms")
    with open(out / "measurements.csv", "w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
        writer.writeheader()
        writer.writerows(rows)


if __name__ == "__main__":
    main()
