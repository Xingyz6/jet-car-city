#!/usr/bin/env python3
"""程序合成喷气小汽车的背景音乐和界面音效。

产物是原创波形，不包含任何第三方采样。授权见 assets/audio/polish/LICENSE.md（CC0）。
"""
from __future__ import annotations

import math
import wave
from pathlib import Path

import numpy as np

SR = 22050
OUT = Path(__file__).resolve().parents[1] / "assets" / "audio" / "polish"
RNG = np.random.default_rng(2026)


def save(name: str, samples: np.ndarray) -> None:
    data = np.clip(samples, -1.0, 1.0)
    stereo = data.ndim == 2
    pcm = (data * 32767.0).astype(np.int16)
    path = OUT / name
    with wave.open(str(path), "w") as handle:
        handle.setnchannels(2 if stereo else 1)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        handle.writeframes(pcm.astype("<i2").tobytes())
    peak = float(np.max(np.abs(data)))
    rms = float(np.sqrt(np.mean(data ** 2)))
    print(f"{name:16} {pcm.shape} peak={peak:.2f} rms={rms:.3f} {path.stat().st_size}B")


def env(n: int, attack: float, decay: float, sustain: float, release: float) -> np.ndarray:
    e = np.full(n, sustain, dtype=np.float64)
    na = min(n, int(attack * SR))
    nd = min(n - na, int(decay * SR))
    nr = min(n, int(release * SR))
    if na > 0:
        e[:na] = np.linspace(0.0, 1.0, na, endpoint=False)
    if nd > 0:
        e[na:na + nd] = np.linspace(1.0, sustain, nd, endpoint=False)
    if nr > 0:
        tail = np.linspace(e[-nr] if n > nr else sustain, 0.0, nr)
        e[-nr:] = np.minimum(e[-nr:], tail)
    return e


def place(buf: np.ndarray, start: float, sig: np.ndarray) -> None:
    i = int(start * SR)
    if i >= len(buf) or len(sig) == 0:
        return
    n = min(len(sig), len(buf) - i)
    buf[i:i + n] += sig[:n]


def tone(freq: float, dur: float, vol: float, kind: str) -> np.ndarray:
    n = max(1, int(dur * SR))
    t = np.arange(n) / SR
    ph = 2.0 * math.pi * freq * t
    if kind == "bass":
        wave_s = np.sin(ph) + 0.18 * np.sin(ph * 2.0)
        wave_s *= env(n, 0.012, 0.11, 0.42, 0.09)
    elif kind == "pad":
        wave_s = np.sin(ph) + 0.22 * np.sin(ph * 2.0 + 0.4)
        wave_s *= env(n, 0.16, 0.2, 0.72, 0.28)
    elif kind == "mel":
        wave_s = np.sin(ph) + 0.16 * np.sin(ph * 2.0)
        wave_s *= env(n, 0.018, 0.09, 0.38, 0.14)
    else:
        wave_s = np.sin(ph) * env(n, 0.005, 0.04, 0.2, 0.04)
    return wave_s * vol


def kick(strong: bool) -> np.ndarray:
    dur = 0.16 if strong else 0.1
    n = int(dur * SR)
    t = np.arange(n) / SR
    f0 = 150.0 if strong else 120.0
    freq = f0 * np.exp(-t * 22.0) + 46.0
    phase = 2.0 * math.pi * np.cumsum(freq) / SR
    body = np.sin(phase) * np.exp(-t * (10.0 if strong else 16.0))
    click = RNG.uniform(-1.0, 1.0, n) * np.exp(-t * 70.0) * 0.18
    return (body + click) * (0.55 if strong else 0.28)


def hat() -> np.ndarray:
    n = int(0.035 * SR)
    t = np.arange(n) / SR
    noise = RNG.uniform(-1.0, 1.0, n)
    noise = noise - _lowpass(noise, 1800.0)
    return noise * np.exp(-t * 55.0) * 0.22


def _lowpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    dt = 1.0 / SR
    a = dt / (1.0 / (2.0 * math.pi * cutoff) + dt)
    y = np.empty_like(x)
    acc = 0.0
    for i, sample in enumerate(x):
        acc += a * (float(sample) - acc)
        y[i] = acc
    return y


def seamless(x: np.ndarray, fade_s: float = 0.04) -> np.ndarray:
    fade = int(fade_s * SR)
    if fade < 2 or fade * 2 >= len(x):
        return x
    out = x[:-fade].copy()
    w = np.linspace(0.0, 1.0, fade)
    out[:fade] = x[:fade] * w + x[-fade:] * (1.0 - w)
    return out


def make_bgm() -> None:
    bpm = 112.0
    beat = 60.0 / bpm
    beats = 16
    n = int(beats * beat * SR)
    mono = np.zeros(n)
    melody = np.zeros(n)
    chords = [
        (0, [110.00, 164.81, 220.00]),   # Am
        (4, [87.31, 130.81, 174.61]),    # F
        (8, [65.41, 130.81, 196.00]),    # C
        (12, [98.00, 146.83, 196.00]),   # G
    ]
    for start, notes in chords:
        for freq in notes:
            place(mono, start * beat, tone(freq, 3.55 * beat, 0.055, "pad"))
    bass = [110.00, 110.00, 87.31, 87.31, 65.41, 65.41, 98.00, 98.00]
    for i, freq in enumerate(bass):
        place(mono, i * 2 * beat, tone(freq, 0.85 * beat, 0.34, "bass"))
        place(mono, i * 2 * beat, kick(i % 2 == 0))
        place(mono, (i * 2 + 1) * beat, hat())
        place(mono, (i * 2 + 1.5) * beat, hat() * 0.65)
    lead = [
        (0.0, 1.4, 329.63),
        (1.5, 0.9, 392.00),
        (2.5, 0.9, 440.00),
        (3.5, 0.45, 392.00),
        (4.0, 1.4, 349.23),
        (5.5, 0.9, 440.00),
        (6.5, 1.3, 329.63),
        (8.0, 0.9, 329.63),
        (9.0, 0.9, 392.00),
        (10.0, 1.4, 523.25),
        (11.5, 0.4, 392.00),
        (12.0, 1.3, 293.66),
        (13.5, 0.9, 329.63),
        (14.5, 1.05, 220.00),
    ]
    for start, dur, freq in lead:
        place(melody, start * beat, tone(freq, dur * beat, 0.2, "mel"))
    bed = RNG.uniform(-1.0, 1.0, n)
    bed = _lowpass(bed, 700.0) * 0.012
    mono += bed + melody
    fade = int(0.012 * SR)
    ramp = np.linspace(0.0, 1.0, fade)
    mono[:fade] *= ramp
    mono[-fade:] *= ramp[::-1]
    left = mono + np.pad(melody, (int(0.014 * SR), 0))[:n] * 0.35
    right = mono + melody * 0.22
    stereo = np.stack([left, right], axis=1)
    peak = np.max(np.abs(stereo))
    stereo *= 0.72 / max(peak, 1e-6)
    save("bgm.wav", stereo)


def make_whoosh(name: str, dur: float, f0: float, f1: float, vol: float) -> None:
    n = int(dur * SR)
    t = np.arange(n) / SR
    freq = f0 + (f1 - f0) * (t / max(t[-1], 1e-6))
    phase = 2.0 * math.pi * np.cumsum(freq) / SR
    air = RNG.uniform(-1.0, 1.0, n)
    air = _lowpass(air, max(f0, f1) * 1.4)
    env_s = np.sin(np.linspace(0.0, math.pi, n)) ** 1.3
    body = np.sin(phase) * 0.35 + air * 0.8
    sig = body * env_s * vol
    save(name, sig)


def make_wind() -> None:
    n = int(2.0 * SR)
    white = RNG.normal(0.0, 1.0, n + 64)
    acc = 0.0
    y = np.empty(n + 64)
    for i, sample in enumerate(white):
        acc = acc * 0.985 + sample * 0.04
        y[i] = acc
    y = y[64:]
    y = y - _lowpass(y, 180.0)
    y = _lowpass(y, 2400.0)
    y = seamless(y, 0.06)
    y *= 0.8 / max(float(np.max(np.abs(y))), 1e-6)
    save("wind.wav", y)


def make_chime() -> None:
    n = int(0.62 * SR)
    t = np.arange(n) / SR
    sig = (
        np.sin(2 * math.pi * 880.0 * t) * np.exp(-t * 5.5) * 0.55
        + np.sin(2 * math.pi * 1320.0 * t) * np.exp(-t * 7.2) * 0.28
        + np.sin(2 * math.pi * 1760.0 * t) * np.exp(-t * 11.0) * 0.14
    )
    sig[: int(0.004 * SR)] *= np.linspace(0.0, 1.0, int(0.004 * SR))
    save("chime.wav", sig)


def make_beep(name: str, freq: float, dur: float) -> None:
    n = int(dur * SR)
    t = np.arange(n) / SR
    sig = np.sin(2 * math.pi * freq * t)
    sig *= np.sin(np.linspace(0.0, math.pi, n)) ** 0.6
    save(name, sig * 0.55)


def make_thump() -> None:
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    freq = 160.0 * np.exp(-t * 14.0) + 42.0
    phase = 2.0 * math.pi * np.cumsum(freq) / SR
    noise = RNG.uniform(-1.0, 1.0, n) * np.exp(-t * 36.0)
    sig = np.sin(phase) * np.exp(-t * 7.5) * 0.7 + noise * 0.2
    save("thump.wav", sig)


def make_click() -> None:
    n = int(0.045 * SR)
    t = np.arange(n) / SR
    sig = np.sin(2 * math.pi * 1680.0 * t) * np.exp(-t * 90.0)
    sig += np.sin(2 * math.pi * 2460.0 * t) * np.exp(-t * 120.0) * 0.35
    save("click.wav", sig * 0.7)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    make_bgm()
    make_whoosh("whoosh.wav", 0.55, 680.0, 140.0, 0.85)
    make_whoosh("boost.wav", 0.34, 920.0, 280.0, 0.8)
    make_wind()
    make_chime()
    make_beep("beep.wav", 880.0, 0.11)
    make_beep("beep_go.wav", 1320.0, 0.2)
    make_thump()
    make_click()


if __name__ == "__main__":
    main()
