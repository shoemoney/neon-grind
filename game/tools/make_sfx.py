#!/usr/bin/env python3
"""Build (or --check) every sound in assets/sfx. Needs numpy and, to build, ffmpeg.

Kenney CC0 samples are used as layers when the local library is present; without
it every sound is still produced by synthesis. Loops are periodic by construction
(circular FFT filtering, integer cycle counts, wrapped events), so they are seamless.
"""
import io
import subprocess
import sys
import wave
import zipfile
import zlib
from pathlib import Path

import numpy as np

SR = 44100
GAME = Path(__file__).resolve().parent.parent
OUT = GAME / "assets" / "sfx"
LIB = Path("/data/Projects/GameAssets/source/downloads")
ZIPS = {
    "impact": LIB / "kenney-audio" / "impact.zip",
    "scifi": LIB / "kenney-audio" / "sci-fi.zip",
    "ui": LIB / "kenney_ui-audio.zip",
}

# Loudness is the RMS of the loudest 100 ms window, in dBFS.
TARGETS = {"big": -11.0, "impact": -14.0, "action": -17.0, "stinger": -15.0, "ui": -21.0, "loop": -18.0, "ambient": -23.0}
CEILING = 10 ** (-1.0 / 20)

# id -> (class, variants)
ONE_SHOTS = {
    "ollie": ("impact", 4), "land": ("impact", 4), "land_hard": ("big", 3), "flip": ("action", 3),
    "catch": ("action", 3), "grind_start": ("impact", 3), "grind_end": ("action", 2), "bail": ("big", 3),
    "bash": ("big", 3), "hit": ("impact", 3), "coin_shot": ("action", 3), "coin_hit": ("action", 3),
    "money": ("stinger", 1), "combo_tick": ("ui", 1), "combo_bank": ("stinger", 1), "combo_big": ("stinger", 1),
    "special_ready": ("stinger", 1), "overclock_on": ("big", 1), "overclock_off": ("stinger", 1),
    "ui_move": ("ui", 1), "ui_ok": ("ui", 1), "ui_back": ("ui", 1), "mission_start": ("stinger", 1),
    "mission_win": ("stinger", 1), "mission_fail": ("stinger", 1), "siren_blip": ("action", 1),
    "gunshot": ("big", 3), "laser": ("action", 3), "explosion": ("big", 3), "drone_down": ("impact", 2),
    "glass": ("impact", 3), "spray": ("action", 2), "pickup": ("ui", 1), "push": ("action", 4),
    "wallride": ("impact", 2), "heat_up": ("stinger", 1), "boost": ("impact", 2), "horn": ("stinger", 1),
}
LOOPS = {
    "roll_asphalt": "loop", "grind": "loop", "wind": "ambient", "boost_loop": "loop", "rain": "ambient",
    "city": "ambient", "siren": "ambient", "drone_hum": "loop", "spray_loop": "loop", "engine": "loop",
}

rng = np.random.default_rng(0)


# ---------------------------------------------------------------- primitives

def secs(n):
    return int(round(n * SR))


def tline(n):
    return np.arange(n) / SR


def noise(n):
    return rng.standard_normal(n)


def band(x, lo=20.0, hi=20000.0, order=4):
    """Zero-phase Butterworth-shaped band pass. Circular, so periodic input stays periodic."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    f[0] = 1e-3
    g = 1 / np.sqrt(1 + (lo / f) ** (2 * order)) / np.sqrt(1 + (f / hi) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def resonate(x, peaks):
    """Circular filter with (frequency, bandwidth, gain) resonances."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.zeros_like(f)
    for freq, bw, gain in peaks:
        g += gain / (1 + ((f - freq) / (bw * 0.5)) ** 2)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def unit(x):
    p = np.max(np.abs(x))
    return x / p if p > 0 else x


def env(n, attack=0.002, decay=0.1):
    t = tline(n)
    return np.minimum(1.0, t / max(attack, 1e-5)) * np.exp(-t / decay)


def tone(freq, n, phase=0.0):
    """Sine from a constant or per-sample frequency."""
    f = np.broadcast_to(freq, (n,))
    return np.sin(2 * np.pi * np.cumsum(f) / SR + phase)


def glide(a, b, n, curve=1.0):
    return a * (b / a) ** (np.linspace(0, 1, n) ** curve)


def modes(freqs, decays, gains, n=None, jitter=0.03):
    """Struck body: a sum of damped sinusoids."""
    n = n or secs(min(1.5, max(decays) * 6))
    t = tline(n)
    y = np.zeros(n)
    for f, d, g in zip(freqs, decays, gains):
        f *= 1 + rng.uniform(-jitter, jitter)
        y += g * np.sin(2 * np.pi * f * t) * np.exp(-t / (d * rng.uniform(0.85, 1.15)))
    return y * np.minimum(1.0, t / 0.0006)


def burst(dur, lo, hi, decay, attack=0.0008):
    n = secs(dur)
    return unit(band(noise(n), lo, hi)) * env(n, attack, decay)


def thump(f0, f1, decay, dur=None):
    n = secs(dur or decay * 5)
    return tone(glide(f0, f1, n, 0.4), n) * env(n, 0.002, decay)


def mix(*parts):
    """parts: (signal, start_seconds, gain)."""
    n = max(secs(at) + len(s) for s, at, _ in parts)
    y = np.zeros(n)
    for s, at, gain in parts:
        i = secs(at)
        y[i:i + len(s)] += s * gain
    return y


def wrap_add(y, s, start, gain):
    """Add an event into a loop, wrapping past the end."""
    np.add.at(y, (start + np.arange(len(s))) % len(y), s * gain)


_zip_cache = {}


def sample(pack, name, pitch=1.0):
    """A Kenney sample as mono float, peak 1. Silence when the library is missing."""
    path = ZIPS[pack]
    if not path.exists():
        return np.zeros(16)
    key = (pack, name)
    if key not in _zip_cache:
        with zipfile.ZipFile(path) as z:
            data = z.read("Audio/%s.ogg" % name)
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-ac", "1", "-ar", str(SR), "-f", "f32le", "pipe:1"],
                             input=data, capture_output=True, check=True).stdout
        x = np.frombuffer(raw, dtype="<f4").astype(float)
        loud = np.nonzero(np.abs(x) > 0.02 * np.max(np.abs(x)))[0]
        _zip_cache[key] = unit(x[loud[0]:loud[-1] + 1])
    x = _zip_cache[key]
    if pitch != 1.0:
        x = np.interp(np.arange(0, len(x) - 1, pitch), np.arange(len(x)), x)
    return x


def kimpact(kind, v, pitch=1.0):
    return sample("impact", "%s_%03d" % (kind, v % 5), pitch)


# ---------------------------------------------------------------- skate foley

DECK = [262, 415, 618, 884, 1370, 2290]


def deck_hit(scale=1.0, ring=1.0):
    """Maple on asphalt: sharp contact plus deck resonance."""
    body = unit(modes([f * scale for f in DECK], [0.05 * ring, 0.042 * ring, 0.033 * ring, 0.024 * ring, 0.014, 0.008],
                      [0.7, 1.0, 0.8, 0.6, 0.35, 0.2], jitter=0.05))
    return mix((body, 0, 0.8), (burst(0.02, 1800, 11000, 0.003, 0.0002), 0, 0.9), (burst(0.05, 500, 4000, 0.009), 0, 0.5))


def wheel_clack():
    """Hard urethane meeting rough ground."""
    body = unit(modes([1150, 1780, 2600], [0.012, 0.009, 0.006], [1, 0.7, 0.4], jitter=0.12))
    return mix((body, 0, 0.6), (burst(0.035, 900, 7000, 0.006), 0, 0.8), (thump(170, 90, 0.02), 0, 0.5))


def roll_tail(dur, decay):
    n = secs(dur)
    grit = band(noise(n), 250, 3500, 2) * (1 + 0.8 * unit(band(noise(n), 5, 45, 2)))
    return unit(grit) * env(n, 0.01, decay)


def s_ollie(v):
    return mix((deck_hit(1.0 + 0.04 * v, 1.0), 0, 1.0), (kimpact("impactWood_medium", v, 1.15), 0, 0.45),
               (thump(190, 95, 0.028), 0, 0.55), (burst(0.12, 1500, 6000, 0.03, 0.02), 0.035, 0.12))


def s_land(v):
    gap = rng.uniform(0.012, 0.03)
    return mix((wheel_clack(), 0, 0.9), (wheel_clack(), gap, 0.75), (deck_hit(0.74, 1.15), 0.004, 0.55),
               (kimpact("impactPlank_medium", v, 0.95), 0, 0.5), (thump(125, 55, 0.055), 0.003, 0.9),
               (roll_tail(0.3, 0.075), 0.025, 0.3))


def s_land_hard(v):
    rattle = unit(modes([1420, 2310, 3170], [0.05, 0.035, 0.025], [1, 0.6, 0.4], secs(0.18)))
    return mix((wheel_clack(), 0, 1.0), (wheel_clack(), rng.uniform(0.008, 0.02), 0.9), (deck_hit(0.62, 1.7), 0, 0.8),
               (kimpact("impactWood_heavy", v, 0.85), 0, 0.8), (thump(105, 38, 0.11), 0, 1.2),
               (burst(0.25, 80, 1400, 0.055), 0, 0.6), (rattle, 0.035, 0.25), (rattle, 0.082, 0.12),
               (roll_tail(0.45, 0.12), 0.04, 0.3))


def s_flip(v):
    n = secs(0.36 + 0.03 * v)
    x = noise(n)
    k = np.linspace(0, 1, n)
    arc = np.sin(np.pi * k) ** 1.5
    air = unit(band(x, 300, 1300, 2)) * (1 - arc) + unit(band(x, 1200, 4800, 2)) * arc
    spin = 0.6 + 0.4 * np.sin(2 * np.pi * (15 + 3 * v) * tline(n)) ** 2
    return mix((air * arc * spin, 0.012, 0.8), (deck_hit(1.5, 0.4), 0, 0.22))


def s_catch(v):
    return mix((burst(0.03, 700, 5000, 0.006), 0, 0.9), (deck_hit(1.18 + 0.05 * v, 0.5), 0.006, 0.6),
               (kimpact("impactSoft_medium", v, 1.4), 0, 0.5), (burst(0.05, 2000, 9000, 0.012), 0.018, 0.25))


METAL = [487, 1163, 1871, 2737, 3919, 5213, 6840]


def clank(scale, ring):
    return unit(modes([f * scale for f in METAL], [0.3 * ring, 0.22 * ring, 0.17 * ring, 0.12 * ring, 0.08 * ring, 0.05, 0.03],
                      [0.6, 1.0, 0.8, 0.75, 0.5, 0.35, 0.2]))


def sparks(n, rate, lo=3500.0):
    y = np.zeros(n)
    idx = rng.integers(0, n, int(rate * n / SR))
    np.add.at(y, idx, rng.standard_normal(len(idx)) * rng.random(len(idx)) ** 3 * 4)
    return unit(band(y, lo, 14000, 2))


def s_grind_start(v):
    n = secs(0.22)
    scrape = unit(resonate(noise(n), [(f * (1 + 0.04 * v), 90, 1.0) for f in METAL[1:6]])) * env(n, 0.008, 0.07)
    return mix((clank(1.0 + 0.07 * v, 0.6), 0, 0.8), (kimpact("impactMetal_heavy", v), 0, 0.6),
               (burst(0.03, 1200, 9000, 0.004, 0.0002), 0, 0.8), (thump(160, 80, 0.03), 0, 0.6),
               (scrape, 0.012, 0.6), (sparks(n, 500) * env(n, 0.005, 0.08), 0.01, 0.4))


def s_grind_end(v):
    return mix((clank(1.21 + 0.1 * v, 0.55), 0, 0.55), (kimpact("impactMetal_light", v), 0, 0.5),
               (burst(0.08, 2000, 9000, 0.022), 0, 0.4), (deck_hit(1.1, 0.5), 0.03, 0.3))


def s_bail(v):
    parts = [(thump(115, 42, 0.09), 0, 1.0), (kimpact("impactPunch_heavy", v, 0.85), 0, 0.7),
             (kimpact("impactSoft_heavy", v, 0.8), 0.07, 0.8), (burst(0.3, 90, 1500, 0.07), 0.01, 0.7),
             (thump(90, 40, 0.07), 0.17, 0.7), (burst(0.5, 600, 4500, 0.12, 0.05), 0.12, 0.2)]
    at, gain = 0.05 + 0.02 * v, 0.75
    for i in range(5):  # the board clattering away
        parts.append((deck_hit(rng.uniform(0.8, 1.25), 0.8), at, gain))
        parts.append((kimpact("impactPlank_medium", v + i, rng.uniform(0.9, 1.3)), at, gain * 0.4))
        at += rng.uniform(0.07, 0.17) * (1 - i * 0.1)
        gain *= 0.66
    return mix(*parts)


def s_bash(v):
    return mix((burst(0.11, 500, 3500, 0.05, 0.08), 0, 0.3), (deck_hit(0.85 + 0.05 * v, 1.3), 0.07, 1.0),
               (kimpact("impactWood_heavy", v, 1.05), 0.07, 0.8), (kimpact("impactPunch_heavy", v), 0.07, 0.6),
               (thump(140, 50, 0.06), 0.07, 0.9))


def s_hit(v):
    return mix((kimpact("impactPunch_medium", v), 0, 0.9), (thump(155, 62, 0.045), 0, 0.8),
               (burst(0.08, 250, 2600, 0.018), 0, 0.6))


def s_push(v):
    n = secs(0.24)
    k = np.linspace(0, 1, n)
    scuff = unit(band(noise(n), 350, 3200, 2) * (1 + unit(band(noise(n), 20, 120, 2))))
    return mix((scuff * np.sin(np.pi * k) ** 2, 0.02, 0.6), (kimpact("footstep_concrete", v, 0.9), 0, 0.8),
               (thump(110, 65, 0.025), 0, 0.5))


def s_wallride(v):
    return mix((wheel_clack(), 0, 1.0), (wheel_clack(), 0.035, 0.8), (deck_hit(0.8, 1.0), 0, 0.4),
               (kimpact("impactPlate_medium", v, 0.8), 0, 0.5), (thump(130, 70, 0.045), 0, 0.7),
               (roll_tail(0.55, 0.18), 0.04, 0.55))


# ---------------------------------------------------------------- game and city

def pluck(freq, dur, decay, bright=0.5):
    n = secs(dur)
    t = tline(n)
    y = np.zeros(n)
    for h in range(1, 9):
        if freq * h < 12000:
            y += np.sin(2 * np.pi * freq * h * t) * bright ** (h - 1) * np.exp(-t * h ** 0.6 / decay)
    return y * np.minimum(1.0, t / 0.003)


def synth(freq, dur, cutoff=4000.0, attack=0.008, release=0.12, detune=0.006):
    """Fat detuned saw note for stingers."""
    n = secs(dur)
    t = tline(n)
    y = np.zeros(n)
    for d in (-detune, 0.0, detune):
        f = freq * (1 + d)
        for h in range(1, int(min(cutoff * 2, 14000) / f) + 1):
            y += np.sin(2 * np.pi * f * h * t + h * d * 700) / h / np.sqrt(1 + (f * h / cutoff) ** 4)
    return unit(y) * np.minimum(1.0, t / attack) * np.minimum(1.0, (dur - t) / release) * np.exp(-t / (dur * 1.4))


def coin(base=4100.0):
    return unit(modes([base, base * 1.37, base * 1.71, base * 2.26], [0.09, 0.07, 0.05, 0.03], [1, 0.7, 0.45, 0.25]))


def note(semi):
    return 440.0 * 2 ** (semi / 12)


def s_coin_shot(v):
    n = secs(0.16)
    zap = tone(glide(2600 + 200 * v, 500, n, 0.6), n) * env(n, 0.001, 0.035)
    return mix((zap, 0, 0.5), (sample("scifi", "laserSmall_%03d" % v, 1.2), 0, 0.35), (burst(0.03, 2000, 9000, 0.005), 0, 0.6),
               (thump(200, 90, 0.02), 0, 0.6), (coin(3600 + 300 * v), 0.008, 0.45))


def s_coin_hit(v):
    return mix((coin(3900 + 280 * v), 0, 0.8), (coin(4600 + 200 * v), 0.045, 0.4), (kimpact("impactMetal_light", v, 1.5), 0, 0.5),
               (burst(0.02, 3000, 12000, 0.003), 0, 0.5))


def s_money(_v):
    return mix((coin(3300), 0, 0.5), (coin(4200), 0.055, 0.45), (pluck(note(14), 0.45, 0.14, 0.35), 0.09, 0.8),
               (pluck(note(21), 0.5, 0.18, 0.35), 0.16, 0.8))


def s_combo_tick(_v):
    return mix((pluck(note(22), 0.08, 0.022, 0.4), 0, 0.9), (burst(0.01, 3000, 9000, 0.002), 0, 0.3))


def s_combo_bank(_v):
    parts = [(pluck(note(s), 0.55, 0.16, 0.55), i * 0.065, 0.7) for i, s in enumerate([3, 7, 10, 15])]
    return mix(*parts, (coin(4000), 0.26, 0.3), (thump(130, 65, 0.06), 0, 0.5))


def s_combo_big(_v):
    parts = [(pluck(note(s), 0.5, 0.15, 0.6), i * 0.055, 0.55) for i, s in enumerate([-2, 2, 5, 10, 14])]
    parts += [(synth(note(s), 0.9, 5000, release=0.4), 0.28, 0.32) for s in [-14, -2, 2, 5, 10]]
    n = secs(0.8)
    shimmer = unit(band(noise(n), 5000, 14000)) * env(n, 0.15, 0.22)
    return mix(*parts, (thump(150, 42, 0.18), 0.28, 0.9), (shimmer, 0.28, 0.2))


def s_special_ready(_v):
    n = secs(0.45)
    rise = tone(glide(300, 1500, n), n) * np.linspace(0, 1, n) ** 2 * np.minimum(1.0, (0.45 - tline(n)) / 0.02)
    return mix((rise, 0, 0.3), (synth(note(5), 0.6, 6000), 0.42, 0.5), (synth(note(12), 0.6, 6000), 0.42, 0.4),
               (pluck(note(24), 0.5, 0.2, 0.3), 0.42, 0.4))


def s_overclock_on(_v):
    n = secs(0.55)
    k = np.linspace(0, 1, n)
    rise = (unit(band(noise(n), 1500, 9000)) * 0.5 + tone(glide(90, 900, n, 1.5), n)) * k ** 2.5 * np.minimum(1.0, (1 - k) * 30)
    n2 = secs(1.0)
    wash = unit(resonate(noise(n2), [(220, 30, 1), (440, 40, .7), (1320, 80, .5), (2640, 150, .3)])) * env(n2, 0.02, 0.28)
    return mix((rise, 0, 0.6), (thump(160, 34, 0.25), 0.53, 1.2), (sample("scifi", "forceField_000"), 0.5, 0.45),
               (wash, 0.53, 0.45), (burst(0.1, 800, 8000, 0.025), 0.53, 0.5))


def s_overclock_off(_v):
    n = secs(0.6)
    down = (tone(glide(900, 70, n, 0.7), n) + 0.4 * tone(glide(1360, 105, n, 0.7), n)) * env(n, 0.01, 0.22)
    air = unit(band(noise(n), 300, 3000, 2)) * env(n, 0.02, 0.16)
    return mix((down, 0, 0.7), (air, 0, 0.3), (thump(90, 40, 0.09), 0.3, 0.6))


def s_ui_move(_v):
    return mix((sample("ui", "rollover2"), 0, 0.5), (pluck(note(19), 0.07, 0.016, 0.3), 0, 0.6))


def s_ui_ok(_v):
    return mix((sample("ui", "click1"), 0, 0.4), (pluck(note(12), 0.1, 0.03, 0.4), 0, 0.6),
               (pluck(note(19), 0.18, 0.05, 0.4), 0.05, 0.7))


def s_ui_back(_v):
    return mix((sample("ui", "click3"), 0, 0.4), (pluck(note(12), 0.1, 0.03, 0.4), 0, 0.6),
               (pluck(note(5), 0.18, 0.05, 0.4), 0.05, 0.7))


def s_mission_start(_v):
    parts = []
    for at, semi, dur in [(0.0, -12, 0.14), (0.16, -12, 0.14), (0.32, -5, 0.7)]:
        parts += [(synth(note(semi), dur, 2800), at, 0.5), (synth(note(semi + 7), dur, 2800), at, 0.3),
                  (thump(130, 45, 0.07), at, 0.6), (burst(0.08, 1500, 8000, 0.018), at, 0.18)]
    return mix(*parts)


def s_mission_win(_v):
    parts = [(synth(note(s), 0.2, 4500), i * 0.13, 0.5) for i, s in enumerate([-9, -5, -2])]
    parts += [(synth(note(s), 1.3, 4500, release=0.6), 0.39, 0.32) for s in [-21, -9, -5, -2, 3]]
    parts += [(pluck(note(s), 0.6, 0.2, 0.4), 0.45 + i * 0.07, 0.3) for i, s in enumerate([15, 19, 22, 27])]
    return mix(*parts, (thump(140, 45, 0.15), 0.39, 0.8))


def s_mission_fail(_v):
    parts = []
    for i, semi in enumerate([-7, -10, -13]):
        parts += [(synth(note(semi), 0.3 if i < 2 else 0.9, 1800, detune=0.012), i * 0.24, 0.6),
                  (synth(note(semi - 12), 0.3 if i < 2 else 0.9, 900), i * 0.24, 0.45)]
    return mix(*parts, (thump(100, 35, 0.2), 0.48, 0.7))


def siren_wave(freq):
    """Harmonic-rich horn speaker from an instantaneous frequency."""
    ph = 2 * np.pi * np.cumsum(freq) / SR
    return np.sin(ph) + 0.45 * np.sin(2 * ph) + 0.3 * np.sin(3 * ph) + 0.12 * np.sin(5 * ph)


def s_siren_blip(_v):
    n = secs(0.42)
    k = np.linspace(0, 1, n)
    f = 650 + 850 * np.sin(np.pi * np.minimum(1.0, k * 1.25)) ** 0.7
    y = siren_wave(f) * np.minimum(1.0, k * 30) * np.minimum(1.0, (1 - k) * 8)
    return band(y, 350, 5000)


def s_gunshot(v):
    return mix((burst(0.012, 900, 15000, 0.003, 0.0001), 0, 1.3), (burst(0.18, 150, 5000, 0.028, 0.0003), 0, 1.0),
               (thump(180 - 15 * v, 45, 0.05), 0, 1.0), (kimpact("impactPlate_heavy", v, 0.7), 0, 0.35),
               (burst(0.6, 200, 2200, 0.14, 0.02), 0.04, 0.22), (burst(0.25, 300, 2500, 0.05, 0.004), 0.13 + 0.02 * v, 0.12))


def s_laser(v):
    n = secs(0.24)
    f = glide(2100 + 180 * v, 260, n, 0.55)
    y = (tone(f, n) + 0.4 * np.sign(tone(f * 0.501, n))) * env(n, 0.001, 0.065)
    return mix((band(y, 200, 9000), 0, 0.55), (sample("scifi", "laserRetro_%03d" % v), 0, 0.45),
               (sample("scifi", "laserSmall_%03d" % v), 0, 0.35))


def s_explosion(v):
    return mix((burst(0.03, 500, 12000, 0.007, 0.0002), 0, 0.9), (sample("scifi", "explosionCrunch_%03d" % v), 0, 0.9),
               (sample("scifi", "lowFrequency_explosion_%03d" % (v % 2), 0.9), 0, 0.8), (thump(95, 28, 0.3), 0, 1.0),
               (burst(1.4, 50, 900, 0.34, 0.004), 0, 0.9), (burst(0.7, 1500, 8000, 0.14, 0.03), 0.05, 0.2),
               (sparks(secs(1.0), 130, 1200) * env(secs(1.0), 0.05, 0.3), 0.18, 0.3))


def s_drone_down(v):
    n = secs(0.9)
    f = glide(1250 + 120 * v, 110, n, 1.6) * (1 + 0.05 * np.sin(2 * np.pi * 27 * tline(n)))
    whine = band(np.sign(tone(f, n)) * 0.5 + tone(f * 1.5, n), 150, 5000) * env(n, 0.005, 0.42) * np.minimum(1.0, (0.9 - tline(n)) / 0.05)
    return mix((whine, 0, 0.5), (sparks(n, 160, 1500) * env(n, 0.01, 0.35), 0, 0.5), (kimpact("impactMetal_heavy", v, 0.8), 0, 0.7),
               (kimpact("impactPlate_heavy", v, 0.9), 0.82, 0.8), (thump(110, 40, 0.08), 0.82, 0.8),
               (kimpact("impactTin_medium", v), 0.95, 0.4))


def s_glass(v):
    parts = [(kimpact("impactGlass_heavy", v), 0, 1.0), (kimpact("impactGlass_medium", v + 2, 1.15), 0.02, 0.6),
             (burst(0.2, 3000, 15000, 0.04), 0, 0.6), (thump(200, 90, 0.025), 0, 0.3)]
    for _ in range(38):
        at = rng.exponential(0.11)
        shard = modes([rng.uniform(2800, 11000)], [rng.uniform(0.008, 0.045)], [1.0], secs(0.14))
        parts.append((shard, min(at, 0.6), 0.28 * np.exp(-at * 3.5)))
    return mix(*parts)


def s_spray(v):
    n = secs(0.34 + 0.08 * v)
    hiss = unit(band(noise(n), 2500, 13000)) * np.minimum(1.0, tline(n) / 0.015) * np.minimum(1.0, (n / SR - tline(n)) / 0.09)
    return mix((hiss, 0.008, 0.8), (burst(0.012, 1500, 6000, 0.002), 0, 0.7))


def s_pickup(_v):
    return mix((pluck(note(10), 0.12, 0.04, 0.4), 0, 0.7), (pluck(note(17), 0.12, 0.04, 0.4), 0.06, 0.7),
               (pluck(note(22), 0.35, 0.11, 0.3), 0.12, 0.8))


def s_heat_up(_v):
    parts = []
    for i, semi in enumerate([2, 8, 2, 8]):
        parts.append((synth(note(semi), 0.13, 3200, release=0.02), i * 0.13, 0.6))
    return mix(*parts, (thump(90, 45, 0.12), 0, 0.7))


def s_boost(v):
    n = secs(0.7)
    k = np.linspace(0, 1, n)
    x = noise(n)
    whoosh = (unit(band(x, 150, 900, 2)) * (1 - k) + unit(band(x, 900, 5000, 2)) * k) * env(n, 0.06, 0.24)
    jet = sample("scifi", "thrusterFire_%03d" % v)[:secs(0.6)]
    return mix((whoosh, 0, 0.8), (jet * env(len(jet), 0.02, 0.2), 0, 0.6),
               (thump(120, 38, 0.13), 0, 1.0), (tone(glide(180, 720, n), n) * env(n, 0.08, 0.18), 0, 0.2))


def s_horn(_v):
    y = synth(370, 0.6, 2600, 0.012, 0.05, 0.003) + synth(466, 0.6, 2600, 0.012, 0.05, 0.003)
    return band(np.tanh(unit(y) * 2.5), 250, 4500)


# ---------------------------------------------------------------- loops

def periodic(freq, dur):
    """Nearest frequency with a whole number of cycles in the loop."""
    return max(1, round(freq * dur)) / dur


def lfo(n, rate_hz):
    """Smooth periodic random modulation in roughly -1..1."""
    return unit(band(noise(n), 0.01, rate_hz, 2))


def scatter(y, count, make, gain):
    for _ in range(count):
        wrap_add(y, make(), int(rng.integers(len(y))), gain * rng.random() ** 2)


def l_roll_asphalt():
    dur = 4.0
    n = secs(dur)
    rumble = unit(band(noise(n), 55, 340, 3)) * (1 + 0.25 * lfo(n, 9))
    grain = unit(band(noise(n), 500, 3800, 2)) * np.clip(1 + 0.7 * lfo(n, 60), 0, None)
    hum = unit(resonate(noise(n), [(172, 26, 1.0), (415, 60, 0.6), (930, 130, 0.45), (1620, 220, 0.3)]))
    wheel = 1 + 0.08 * np.sin(2 * np.pi * periodic(13, dur) * tline(n))
    y = (rumble * 0.8 + grain * 0.42 + hum * 0.55) * wheel
    pebbles = np.zeros(n)
    scatter(pebbles, 900, lambda: modes([rng.uniform(900, 4800)], [rng.uniform(0.001, 0.0045)], [1.0], secs(0.016)), 1.0)
    y += pebbles * 0.55
    at = 0.13
    while at < dur - 0.2:  # pavement seams: front pair then rear pair
        g = rng.uniform(1.5, 2.8)
        for off, lvl in ((0.0, 1.0), (0.082, 0.7)):
            wrap_add(y, wheel_clack(), secs(at + off), g * lvl)
        at += rng.uniform(0.42, 0.66)
    return y


def l_grind():
    dur = 3.0
    n = secs(dur)
    partials = [(523, 22, 1.0), (1187, 35, 0.95), (1893, 45, 0.9), (2741, 70, 0.85), (3347, 80, 0.55), (3919, 110, 0.6),
                (5213, 180, 0.45), (6840, 300, 0.3)]
    ring = unit(resonate(noise(n), partials)) * (1 + 0.3 * lfo(n, 14))
    scrape = unit(band(noise(n), 1100, 7500, 2)) * np.clip(0.75 + 0.6 * lfo(n, 85), 0, None)
    rumble = unit(band(noise(n), 70, 420)) * (1 + 0.3 * lfo(n, 25))
    y = ring * 0.75 + scrape * 0.45 + rumble * 0.45
    y += sparks(n, 140) * 0.55
    scatter(y, 16, lambda: modes([rng.uniform(1500, 3800)], [0.02], [1.0], secs(0.08)), 0.5)
    return y


def l_wind():
    dur = 6.0
    n = secs(dur)
    gust = lfo(n, 1.2)
    low = unit(band(noise(n), 70, 500, 2)) * (1 + 0.35 * gust)
    mid = unit(band(noise(n), 450, 2200, 2)) * np.clip(0.6 + 0.6 * lfo(n, 2.0), 0.05, None)
    whistle = unit(resonate(noise(n), [(1180, 60, 1.0)])) * np.clip(gust, 0, None)
    return low * 0.8 + mid * 0.4 + whistle * 0.08


def l_boost_loop():
    dur = 2.0
    n = secs(dur)
    t = tline(n)
    roar = unit(band(noise(n), 90, 2400, 2)) * (1 + 0.3 * lfo(n, 30))
    hiss = unit(band(noise(n), 2800, 9000, 2))
    whine = sum(np.sin(2 * np.pi * periodic(f, dur) * t) * g for f, g in [(146, 0.5), (219, 0.3), (880, 0.12), (1320, 0.07)])
    return roar * 0.8 + hiss * 0.18 + whine * 0.35


def l_rain():
    dur = 8.0
    n = secs(dur)
    hiss = unit(band(noise(n), 900, 9000, 2)) * (1 + 0.12 * lfo(n, 0.7))
    wash = unit(band(noise(n), 180, 1200, 2))
    y = hiss * 0.34 + wash * 0.22
    scatter(y, 2600, lambda: modes([rng.uniform(1800, 7500)], [rng.uniform(0.001, 0.005)], [1.0], secs(0.02)), 0.55)
    for _ in range(150):  # puddle plinks: a short upward chirp
        m = secs(0.035)
        f = rng.uniform(550, 1700)
        wrap_add(y, tone(glide(f, f * 1.7, m), m) * env(m, 0.001, 0.009), int(rng.integers(n)), rng.uniform(0.04, 0.2))
    return y


def l_city():
    dur = 16.0
    n = secs(dur)
    t = tline(n)
    hum = sum(np.sin(2 * np.pi * periodic(f, dur) * t) * g for f, g in [(58, 0.5), (60, 0.35), (120, 0.2), (180, 0.08)])
    traffic = unit(band(noise(n), 40, 320, 2)) * (1 + 0.3 * lfo(n, 0.3))
    air = unit(band(noise(n), 300, 1800, 2)) * (1 + 0.3 * lfo(n, 0.5))
    y = traffic * 0.7 + air * 0.16 + hum * 0.16
    for at, length in [(2.0, 3.6), (7.5, 2.8), (12.8, 4.4)]:  # cars passing
        m = secs(length)
        k = np.linspace(0, 1, m)
        wrap_add(y, unit(band(noise(m), 120, 1400, 2)) * np.sin(np.pi * k) ** 4, secs(at), 0.3)
    far = np.zeros(n)
    for at, length, lo, hi, rate in [(3.0, 5.5, 620, 1150, 0.32), (11.0, 4.0, 700, 930, 1.6)]:  # distant sirens
        m = secs(length)
        k = np.linspace(0, 1, m)
        f = lo + (hi - lo) * (0.5 - 0.5 * np.cos(2 * np.pi * rate * tline(m)))
        wrap_add(far, siren_wave(f) * np.sin(np.pi * k) ** 2, secs(at), 1.0)
    far = band(far, 400, 1700, 2)
    echo = far + 0.5 * np.roll(far, secs(0.21)) + 0.3 * np.roll(far, secs(0.47))
    return y + unit(echo) * 0.14


def l_siren():
    dur = 4.0
    n = secs(dur)
    f = 620 + 830 * (0.5 - 0.5 * np.cos(2 * np.pi * tline(n) / dur * 2)) ** 0.8
    f *= periodic(np.mean(f), dur) / np.mean(f)  # whole cycles, so the phase meets itself
    return band(siren_wave(f), 350, 4500, 2)


def l_drone_hum():
    dur = 2.0
    n = secs(dur)
    t = tline(n)
    y = np.zeros(n)
    for base in (92.0, 95.5, 137.0, 141.5):  # four rotors beating
        for h in range(1, 12):
            y += np.sin(2 * np.pi * periodic(base * h, dur) * t + rng.uniform(0, 6.3)) / h ** 0.9
    air = unit(band(noise(n), 1500, 6000, 2)) * (1 + 0.5 * np.sin(2 * np.pi * periodic(46, dur) * t))
    return unit(band(y, 80, 3500, 2)) * 0.8 + air * 0.16


def l_spray_loop():
    n = secs(2.0)
    return unit(band(noise(n), 2500, 13000)) * (1 + 0.12 * lfo(n, 18)) + unit(band(noise(n), 700, 2000, 2)) * 0.12


def l_engine():
    dur = 2.0
    n = secs(dur)
    t = tline(n)
    fire = periodic(42, dur)
    y = sum(np.sin(2 * np.pi * fire * h * t + h * h) / h ** 0.8 for h in range(1, 22))
    pulse = np.clip(np.sin(2 * np.pi * fire * t), 0, None) ** 3
    grit = unit(band(noise(n), 200, 2200, 2)) * (0.25 + pulse)
    half = np.sin(2 * np.pi * periodic(21, dur) * t)
    return unit(band(y, 30, 1800, 2)) * 0.8 + grit * 0.3 + half * 0.18


# ---------------------------------------------------------------- mastering

def loudness(x):
    w = min(len(x), secs(0.1))
    c = np.concatenate(([0.0], np.cumsum(x * x)))
    return 10 * np.log10(np.max(c[w:] - c[:-w]) / w + 1e-12)


def soft_clip(x, knee=0.6):
    a = np.abs(x)
    over = knee + (CEILING - knee) * np.tanh((a - knee) / (CEILING - knee))
    return np.where(a > knee, np.sign(x) * over, x)


def master(x, cls, loop):
    target = TARGETS[cls]
    if loop:
        x = band(x, 30, 18000, 2)
    else:
        x = np.concatenate((x, np.zeros(secs(0.02))))
        x = band(np.concatenate((x, np.zeros(SR))), 28, 19000, 2)[:len(x)]
        tail = np.nonzero(np.abs(x) > np.max(np.abs(x)) * 0.002)[0]
        x = x[:min(len(x), tail[-1] + secs(0.01))]
    gain = 10 ** ((target - loudness(x)) / 20)
    for _ in range(12):  # drive into the soft clipper until the level is reached
        y = soft_clip(x * gain)
        err = target - loudness(y)
        if abs(err) < 0.3:
            break
        gain *= 10 ** (min(err, 6.0) / 20)
    y = y - np.mean(y)
    if not loop:
        a, b = secs(0.0005), min(secs(0.012), len(y) // 4)
        y[:a] *= np.linspace(0, 1, a)
        y[-b:] *= np.linspace(1, 0, b)
        y -= np.mean(y) * np.hanning(len(y)) * 2
    return np.clip(y, -CEILING, CEILING)


def write(path, x):
    pcm = np.round(x * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def names():
    """file stem -> (class, is_loop, id, variant)."""
    out = {}
    for sid, (cls, count) in ONE_SHOTS.items():
        for v in range(count):
            out[sid if count == 1 else "%s_%d" % (sid, v + 1)] = (cls, False, sid, v)
    for sid, cls in LOOPS.items():
        out[sid] = (cls, True, sid, 0)
    return out


def build():
    global rng
    OUT.mkdir(parents=True, exist_ok=True)
    missing = [str(p) for p in ZIPS.values() if not p.exists()]
    if missing:
        print("sample library missing, synthesis only:", missing)
    wanted = names()
    for old in OUT.glob("*.wav"):
        if old.stem not in wanted:
            old.unlink()
            Path(str(old) + ".import").unlink(missing_ok=True)
    for stem, (cls, loop, sid, v) in wanted.items():
        rng = np.random.default_rng(zlib.crc32(stem.encode()))
        fn = globals()[("l_" if loop else "s_") + sid]
        write(OUT / (stem + ".wav"), master(fn() if loop else fn(v), cls, loop))
    print("wrote %d files to %s" % (len(wanted), OUT))


def check():
    bad = []
    worst = {"peak": -99.0, "dc": 0.0, "loud": 0.0, "seam": 0.0}
    wanted = names()
    for stem, (cls, loop, _sid, _v) in wanted.items():
        path = OUT / (stem + ".wav")
        if not path.exists():
            bad.append(stem + ": missing")
            continue
        with wave.open(str(path), "rb") as w:
            if (w.getframerate(), w.getnchannels(), w.getsampwidth()) != (SR, 1, 2):
                bad.append(stem + ": not 44.1k 16-bit mono")
                continue
            raw = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2")
        x = raw / 32767.0
        peak = 20 * np.log10(np.max(np.abs(x)) + 1e-12)
        dc = abs(np.mean(x))
        off = loudness(x) - TARGETS[cls]
        worst["peak"] = max(worst["peak"], peak)
        worst["dc"] = max(worst["dc"], dc)
        worst["loud"] = max(worst["loud"], abs(off))
        if peak > -0.5 or np.count_nonzero(np.abs(raw.astype(int)) >= 32767):
            bad.append("%s: clipping, peak %.2f dBFS" % (stem, peak))
        if dc > 0.003:
            bad.append("%s: DC offset %.4f" % (stem, dc))
        if abs(off) > 3.0:
            bad.append("%s: loudness %+.1f dB from %s target" % (stem, off, cls))
        if loop:
            # The jump across the seam must look like any other sample step, and the levels must meet.
            step = np.abs(np.diff(x))
            seam = abs(x[0] - x[-1]) / (np.percentile(step, 99.5) + 1e-9)
            m = secs(0.1)
            ends = 20 * np.log10((np.std(x[:m]) + 1e-9) / (np.std(x[-m:]) + 1e-9))
            worst["seam"] = max(worst["seam"], seam)
            if seam > 1.5 or abs(ends) > 6.0:
                bad.append("%s: loop seam, step ratio %.2f, end levels %+.1f dB" % (stem, seam, ends))
        elif max(abs(x[0]), abs(x[-1])) > 0.02:
            bad.append(stem + ": starts or ends with a click")
    print("checked %d files (%d loops): max peak %.2f dBFS, max DC %.5f, max loudness error %.2f dB, max seam step ratio %.2f"
          % (len(wanted), len(LOOPS), worst["peak"], worst["dc"], worst["loud"], worst["seam"]))
    for line in bad:
        print("FAIL", line)
    print("FAILED %d" % len(bad) if bad else "OK")
    return 1 if bad else 0


if __name__ == "__main__":
    if "--check" in sys.argv:
        sys.exit(check())
    build()
