#!/usr/bin/env python3
"""Build (or --check) every sound in assets/sfx. Needs numpy and, to build, ffmpeg.

Kenney CC0 samples are used as layers when the local library is present; without
it every sound is still produced by synthesis. Loops are periodic by construction
(circular FFT filtering, integer cycle counts, wrapped events), so they are seamless.
"""
import os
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
    "joint_click": ("action", 4), "whoosh": ("action", 4), "punch_light": ("impact", 5), "punch_heavy": ("big", 5),
    "punch_arm": ("big", 3), "body_wall": ("big", 3), "body_container": ("big", 3), "ko": ("big", 3),
    "shield_clang": ("impact", 3), "board_clang": ("impact", 3), "rampage_1": ("stinger", 1), "rampage_2": ("stinger", 1),
    "rampage_3": ("stinger", 1), "rampage_4": ("big", 1), "couple_short": ("impact", 2), "gauntlet_slam": ("big", 2),
    "crowd_gasp": ("action", 3), "crowd_cheer": ("stinger", 3), "crowd_whoa": ("action", 3), "crowd_boo": ("action", 2),
    "thunder": ("impact", 3), "car_pass": ("action", 3), "sting_bank": ("stinger", 1), "sting_ko": ("big", 1),
    "sting_win": ("stinger", 1),
}
LOOPS = {
    "roll_asphalt": "loop", "grind": "loop", "wind": "ambient", "boost_loop": "loop", "rain": "ambient",
    "city": "ambient", "siren": "ambient", "drone_hum": "loop", "spray_loop": "loop", "engine": "loop",
    "roll_tile": "loop", "roll_concrete": "loop", "roll_wood": "loop", "roll_metal": "loop", "roll_wet": "loop",
    "throne_loop": "loop",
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
               (burst(0.08, 250, 2600, 0.018), 0, 0.6), (crack(1.0), 0.003, 0.3), (cloth(0.12), 0.012, 0.3))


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
    hiss = unit(band(noise(n), 900, 7000, 2)) * (1 + 0.12 * lfo(n, 0.7))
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


# ---------------------------------------------------------------- combat

def whoosh(dur, lo, hi):
    n = secs(dur)
    k = np.linspace(0, 1, n)
    x = noise(n)
    arc = np.sin(np.pi * k ** 0.7) ** 2
    return (unit(band(x, lo, lo * 3, 2)) * (1 - k) + unit(band(x, hi / 3, hi, 2)) * k) * arc


def cloth(dur=0.14):
    n = secs(dur)
    flutter = np.clip(1 + 1.4 * unit(band(noise(n), 25, 140, 2)), 0, None)
    return unit(band(noise(n), 900, 6500, 2) * flutter) * env(n, 0.008, dur * 0.3)


def crack(size=1.0):
    """Knuckle on bone: a few very short dry snaps, a hair apart."""
    parts = []
    at = 0.0
    for g in (1.0, 0.7, 0.45):
        parts.append((burst(0.012, 1400 / size, 7500, 0.0018, 0.0001), at, g))
        parts.append((modes([rng.uniform(750, 1100) / size, rng.uniform(1700, 2400) / size], [0.009, 0.005], [1, 0.6], secs(0.04)), at, g * 0.45))
        at += rng.uniform(0.004, 0.011)
    return mix(*parts)


def s_whoosh(v):
    return whoosh(0.2 + 0.03 * v, 250 + 60 * v, 3200 + 500 * v)


def s_punch_light(v):
    return mix((whoosh(0.08, 500, 3500), 0, 0.18), (kimpact("impactPunch_medium", v, 1.1 + 0.04 * v), 0.05, 0.8),
               (thump(190 - 8 * v, 80, 0.028), 0.05, 0.8), (burst(0.05, 700, 4500, 0.01), 0.05, 0.55),
               (crack(0.85), 0.051, 0.25), (cloth(0.1), 0.058, 0.25))


def s_punch_heavy(v):
    return mix((whoosh(0.14, 180, 2600), 0, 0.3), (kimpact("impactPunch_heavy", v, 0.88 + 0.03 * v), 0.1, 1.0),
               (thump(135 - 7 * v, 40, 0.085), 0.1, 1.2), (burst(0.14, 120, 2200, 0.03), 0.1, 0.8),
               (crack(1.1 + 0.08 * v), 0.104, 0.6), (kimpact("impactWood_heavy", v + 1, 0.9), 0.1, 0.25),
               (cloth(0.22), 0.115, 0.35))


def servo(dur, a, b):
    n = secs(dur)
    f = glide(a, b, n)
    gears = 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 95 * tline(n)))
    y = (tone(f, n) + 0.45 * np.sign(tone(f * 2.01, n)) + 0.25 * tone(f * 3.7, n)) * gears
    return band(y, 300, 7000) * np.minimum(1.0, tline(n) / 0.01) * np.minimum(1.0, (dur - tline(n)) / 0.02) * 0.6


def s_punch_arm(v):
    return mix((servo(0.16, 320 + 40 * v, 1500 + 120 * v), 0, 0.45), (whoosh(0.13, 220, 3000), 0.02, 0.25),
               (kimpact("impactPunch_heavy", v + 2, 0.9), 0.15, 0.9), (clank(0.55 + 0.05 * v, 0.45), 0.15, 0.5),
               (kimpact("impactMetal_heavy", v, 0.8), 0.15, 0.5), (thump(120, 36, 0.1), 0.15, 1.2),
               (crack(1.2), 0.153, 0.45), (servo(0.09, 900, 420), 0.24, 0.16))


def s_body_wall(v):
    parts = [(thump(100, 34, 0.12), 0, 1.3), (kimpact("impactSoft_heavy", v, 0.75), 0, 0.9),
             (burst(0.2, 90, 1800, 0.045), 0, 0.9), (burst(0.06, 900, 5000, 0.012), 0.004, 0.6),
             (crack(1.3), 0.012, 0.3), (cloth(0.3), 0.04, 0.3), (thump(85, 45, 0.05), 0.19 + 0.02 * v, 0.6)]
    for _ in range(14):  # masonry grit
        at = 0.02 + rng.exponential(0.09)
        parts.append((burst(0.012, rng.uniform(1500, 4000), 9000, 0.0025), min(at, 0.55), 0.2 * np.exp(-at * 4)))
    return mix(*parts)


def s_body_container(v):
    freqs = [f * (1 + 0.08 * v) for f in (68, 113, 171, 262, 391, 577, 840, 1310)]
    boom = unit(modes(freqs, [0.7, 0.55, 0.48, 0.34, 0.26, 0.18, 0.12, 0.07], [1.0, 0.9, 0.8, 0.65, 0.5, 0.35, 0.25, 0.15], secs(1.6)))
    return mix((boom, 0, 0.9), (kimpact("impactPlate_heavy", v, 0.6), 0, 0.9), (thump(95, 30, 0.15), 0, 1.1),
               (kimpact("impactSoft_heavy", v, 0.8), 0, 0.6), (burst(0.08, 300, 5000, 0.015), 0, 0.7),
               (boom[:secs(0.6)], 0.11, 0.18), (cloth(0.2), 0.06, 0.2))


def sub_drop(dur, a, b):
    n = secs(dur)
    y = tone(glide(a, b, n, 0.5), n)
    return np.tanh(y * 2.0) * np.minimum(1.0, tline(n) / 0.006) * np.minimum(1.0, (dur - tline(n)) / (dur * 0.6))


def s_ko(v):
    return mix((kimpact("impactPunch_heavy", v, 0.8), 0, 1.0), (crack(1.4), 0, 0.7), (burst(0.1, 200, 4000, 0.02), 0, 0.8),
               (sub_drop(0.85, 105 - 6 * v, 27), 0.01, 1.15), (kimpact("impactBell_heavy", v, 0.55), 0, 0.14),
               (cloth(0.25), 0.05, 0.25), (thump(80, 36, 0.09), 0.34 + 0.03 * v, 0.55))


def s_shield_clang(v):
    n = secs(0.35)
    zing = tone(glide(2900 + 250 * v, 1400, n), n) * (0.5 + 0.5 * np.sin(2 * np.pi * 70 * tline(n))) * env(n, 0.002, 0.09)
    return mix((clank(1.45 + 0.09 * v, 0.85), 0, 0.85), (kimpact("impactPlate_medium", v, 1.2), 0, 0.6),
               (burst(0.02, 2500, 12000, 0.003, 0.0002), 0, 0.8), (zing, 0, 0.25), (thump(180, 90, 0.03), 0, 0.5))


def s_board_clang(v):
    return mix((deck_hit(0.9 + 0.08 * v, 1.1), 0, 1.0), (clank(0.8 + 0.06 * v, 0.55), 0, 0.55),
               (kimpact("impactMetal_medium", v), 0, 0.6), (kimpact("impactWood_heavy", v, 1.1), 0, 0.5),
               (thump(150, 60, 0.045), 0, 0.7), (burst(0.03, 1500, 10000, 0.004), 0, 0.7))


def rampage(level):
    root = [-17, -14, -12, -10][level]
    n = secs(0.5 + 0.2 * level)
    cym = unit(band(noise(n), 4000, 15000)) * env(n, 0.004, 0.08 + 0.07 * level)
    parts = [(thump(140 - 10 * level, 36, 0.09 + 0.03 * level), 0, 1.1), (cym, 0, 0.14 + 0.05 * level),
             (kimpact("impactMetal_heavy", level, 0.7), 0, 0.35)]
    for semi in [0, 7, 12, 15, 19][:2 + level]:
        parts.append((synth(note(root + semi), 0.35 + 0.18 * level, 2200 + 900 * level, release=0.18), 0.0, 0.3))
    for i in range(level):  # a run-up that gets longer with every tier
        parts.append((pluck(note(root + 24 + 3 * i), 0.3, 0.08, 0.6), 0.07 * (i + 1), 0.3))
    if level == 3:
        parts.append((sub_drop(1.0, 90, 28), 0.02, 0.8))
    return mix(*parts)


def s_rampage_1(_v):
    return rampage(0)


def s_rampage_2(_v):
    return rampage(1)


def s_rampage_3(_v):
    return rampage(2)


def s_rampage_4(_v):
    return rampage(3)


def s_couple_short(v):
    """A power coupling shorting out."""
    n = secs(0.6)
    gate = (band(noise(n), 0.1, 45, 2) > 0).astype(float)
    gate = band(gate, 0.1, 900, 2)
    buzz = band(np.sign(np.sin(2 * np.pi * (118 + 7 * v) * tline(n))) + 0.6 * noise(n), 500, 9000) * gate * env(n, 0.003, 0.2)
    return mix((kimpact("impactMetal_heavy", v, 0.85), 0, 0.8), (thump(140, 55, 0.05), 0, 0.8),
               (unit(buzz), 0.01, 0.7), (sparks(n, 260, 2500) * env(n, 0.005, 0.18), 0.01, 0.6),
               (sample("scifi", "forceField_%03d" % v, 1.5)[:secs(0.25)], 0, 0.25))


def s_gauntlet_slam(v):
    parts = [(servo(0.3, 180, 1100 + 100 * v), 0, 0.3), (whoosh(0.25, 120, 1800), 0.08, 0.35),
             (thump(90, 24, 0.28), 0.32, 1.4), (sample("scifi", "explosionCrunch_%03d" % (v + 3)), 0.32, 0.45),
             (clank(0.4 + 0.05 * v, 1.2), 0.32, 0.55), (kimpact("impactPlate_heavy", v, 0.55), 0.32, 0.8),
             (burst(0.8, 60, 1100, 0.2, 0.002), 0.32, 0.9), (burst(0.04, 800, 9000, 0.008), 0.32, 0.9)]
    for _ in range(18):
        at = rng.exponential(0.16)
        parts.append((kimpact("impactMining", int(rng.integers(5)), rng.uniform(0.8, 1.5)), 0.36 + min(at, 0.7), 0.25 * np.exp(-at * 3)))
    return mix(*parts)


# ---------------------------------------------------------------- crowd, weather, stingers

OO, OH, AH, EH = [320, 850, 2250], [520, 900, 2450], [760, 1180, 2550], [540, 1750, 2500]


def voice(dur, f0, vowels, breath=0.12):
    """One synthetic shout: glottal buzz through formants that glide between vowels."""
    n = secs(dur)
    t = tline(n)
    f = np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(f0)), f0)
    f = f * (1 + 0.018 * np.sin(2 * np.pi * rng.uniform(4.5, 6.5) * t + rng.uniform(0, 6)) + 0.012 * unit(band(noise(n), 2, 30, 2)))
    ph = 2 * np.pi * np.cumsum(f) / SR
    src = sum(np.sin(h * ph) / h ** 1.1 for h in range(1, 24))
    src = src + breath * noise(n) * 3
    size = rng.uniform(0.92, 1.12)
    shaped = [resonate(src, [(vw[0] * size, 130, 1.0), (vw[1] * size, 170, 0.6), (vw[2] * size, 260, 0.25), (3400, 500, 0.08)]) for vw in vowels]
    pos = np.linspace(0, len(vowels) - 1, n)
    y = sum(sh * np.clip(1 - np.abs(pos - i), 0, 1) for i, sh in enumerate(shaped))
    return unit(y) * np.minimum(1.0, t / 0.05) * np.minimum(1.0, (dur - t) / (dur * 0.35))


def walla(count, spread, make):
    parts = []
    for i in range(count):
        base = rng.uniform(105, 165) if i % 3 else rng.uniform(200, 290)
        parts.append((make(base), rng.uniform(0, spread), rng.uniform(0.4, 1.0)))
    y = mix(*parts)
    return y + 0.25 * mix((y, 0.043, 1.0))[:len(y)] + 0.15 * mix((y, 0.097, 1.0))[:len(y)]


def s_crowd_gasp(v):
    return walla(9 + v, 0.09, lambda b: voice(rng.uniform(0.35, 0.55), [b * 1.1, b * 1.55], [EH, AH], breath=0.9))


def s_crowd_cheer(v):
    y = walla(16 + 2 * v, 0.35, lambda b: voice(rng.uniform(0.8, 1.5), [b * 1.2, b * 1.75, b * 1.6, b * 1.3], [EH, AH, AH] if rng.random() < 0.6 else [OH, OO, OO]))
    claps = [(burst(0.03, 900, 3800, 0.006), rng.uniform(0.1, 1.3), rng.uniform(0.02, 0.09)) for _ in range(90)]
    return mix((y, 0, 0.28), *claps)


def s_crowd_whoa(v):
    return walla(10 + v, 0.14, lambda b: voice(rng.uniform(0.7, 1.0), [b, b * 1.45, b * (1.2 + 0.05 * v)], [OO, OH, AH]))


def s_crowd_boo(v):
    return walla(13 + v, 0.3, lambda b: voice(rng.uniform(0.9, 1.3), [b * 0.95, b * 0.9, b * 0.75], [OH, OO, OO]))


def s_thunder(v):
    n = secs(3.6 + 0.4 * v)
    t = tline(n)
    roll = unit(band(noise(n), 28, 260, 2)) * np.clip(0.75 + 0.8 * unit(band(noise(n), 0.5, 5, 2)), 0.05, None)
    roll *= np.minimum(1.0, t / (0.02 + 0.25 * v)) * np.exp(-t / (1.1 + 0.2 * v)) * np.minimum(1.0, (n / SR - t) / 0.6)
    parts = [(roll, 0, 1.0), (burst(1.2, 200, 1400, 0.3, 0.01), 0.02, 0.35)]
    for _ in range(9 - 3 * v):  # the crack is sharp when close, gone when far
        parts.append((burst(0.12, 500, 9000, 0.02), rng.uniform(0, 0.28), rng.uniform(0.15, 0.6) / (1 + v)))
    return mix(*parts)


def s_car_pass(v):
    n = secs(1.3)
    k = np.linspace(0, 1, n)
    swell = np.exp(-((k - 0.45) / 0.17) ** 2) * np.minimum(1.0, (1 - k) * 8) * np.minimum(1.0, k * 8)
    x = noise(n)
    air = unit(band(x, 500, 3200 + 300 * v, 2)) * (1 - k) + unit(band(x, 160, 1200, 2)) * k
    motor = sum(tone(glide((95 + 8 * v) * 1.14, (95 + 8 * v) * 0.86, n, 1.0) * h, n) / h for h in range(1, 7))
    spray = unit(band(noise(n), 3000, 11000, 2))
    return (air * 0.9 + unit(motor) * 0.45 + spray * 0.25) * swell


def cymbal(dur, decay, attack=0.004):
    n = secs(dur)
    return unit(band(noise(n), 3500, 15000)) * env(n, attack, decay) * np.minimum(1.0, (dur - tline(n)) / 0.05)


def s_sting_bank(_v):
    parts = [(cymbal(0.5, 1.0, 0.45), 0, 0.12), (thump(120, 40, 0.14), 0.45, 0.9), (cymbal(1.2, 0.35), 0.45, 0.16)]
    parts += [(synth(note(s), 1.4, 3600, attack=0.3, release=0.6), 0.15, 0.24) for s in [-21, -9, -2, 2, 5]]
    return mix(*parts)


def s_sting_ko(_v):
    parts = [(thump(100, 30, 0.22), 0, 1.2), (burst(0.12, 200, 7000, 0.025), 0, 0.5), (cymbal(1.0, 0.25), 0, 0.14)]
    parts += [(synth(note(s), 0.9, 2600, attack=0.004, release=0.5, detune=0.01), 0, 0.26) for s in [-26, -14, -11, -7, -2]]
    return mix(*parts)


def s_sting_win(_v):
    parts = [(cymbal(2.2, 0.7), 0.4, 0.14), (cymbal(0.45, 0.8, 0.4), 0, 0.1)]
    parts += [(thump(105, 55, 0.14), at, 0.8) for at in (0.0, 0.2, 0.4)]
    parts += [(synth(note(s), 2.2, 2400, attack=0.35, release=1.2), 0.1, 0.22) for s in [-33, -21, -14, -9, -5]]
    return mix(*parts)


def s_joint_click(v):
    return mix((wheel_clack(), 0, 0.9), (modes([430 + 40 * v, 690 + 30 * v], [0.016, 0.01], [1, 0.6], secs(0.06)), 0, 0.5),
               (thump(150, 80, 0.012), 0, 0.5))


# ---------------------------------------------------------------- surfaces

def roll_bed(dur, body_lo, body_hi, grain_lo, grain_hi, peaks, body, grain, ring, pebbles, pebble_hz):
    n = secs(dur)
    y = (unit(band(noise(n), body_lo, body_hi, 3)) * (1 + 0.2 * lfo(n, 8)) * body
         + unit(band(noise(n), grain_lo, grain_hi, 2)) * np.clip(1 + 0.6 * lfo(n, 55), 0, None) * grain
         + unit(resonate(noise(n), peaks)) * ring)
    y *= 1 + 0.07 * np.sin(2 * np.pi * periodic(13, dur) * tline(n))
    dots = np.zeros(n)
    scatter(dots, pebbles, lambda: modes([rng.uniform(*pebble_hz)], [rng.uniform(0.001, 0.004)], [1.0], secs(0.014)), 1.0)
    return y + dots * 0.5


def l_roll_tile():
    # smooth and glassy; the joints themselves are triggered by distance in sfx.gd
    return roll_bed(3.0, 80, 420, 900, 4500, [(540, 45, 1.0), (1240, 90, 0.7), (2350, 200, 0.35)], 0.55, 0.22, 0.65, 160, (2000, 5000))


def l_roll_concrete():
    return roll_bed(3.0, 60, 380, 700, 5200, [(230, 40, 0.8), (640, 90, 0.7), (1450, 180, 0.4)], 0.75, 0.55, 0.4, 700, (1200, 5500))


def l_roll_wood():
    y = roll_bed(3.0, 45, 210, 500, 2200, [(92, 12, 1.0), (178, 22, 0.9), (318, 35, 0.7), (540, 70, 0.3)], 0.6, 0.14, 1.1, 120, (700, 1800))
    n = len(y)
    for at in (0.31, 1.12, 1.74, 2.55):  # sheet seams
        wrap_add(y, unit(modes([120, 250, 430], [0.07, 0.05, 0.03], [1, 0.7, 0.4])), secs(at) % n, 1.3)
    return y


def l_roll_metal():
    y = roll_bed(3.0, 80, 360, 1500, 6500, [(243, 7, 1.0), (611, 11, 0.9), (1137, 16, 0.7), (1893, 30, 0.5), (3010, 60, 0.3)], 0.45, 0.25, 0.95, 250, (2500, 6000))
    return y * (1 + 0.18 * np.sin(2 * np.pi * periodic(31, 3.0) * tline(len(y))))


def l_roll_wet():
    """Water thrown off the wheels, layered over any surface."""
    n = secs(3.0)
    y = unit(band(noise(n), 2200, 10000, 2)) * np.clip(1 + 0.55 * lfo(n, 14), 0, None) * 0.8
    y += unit(band(noise(n), 500, 1800, 2)) * np.clip(lfo(n, 6), 0, None) * 0.3
    scatter(y, 500, lambda: modes([rng.uniform(2500, 8000)], [rng.uniform(0.001, 0.003)], [1.0], secs(0.012)), 1.1)
    return y


def l_throne_loop():
    dur = 3.0
    n = secs(dur)
    t = tline(n)
    hum = sum(np.sin(2 * np.pi * periodic(55 * h, dur) * t + h) / h for h in range(1, 9))
    hum2 = sum(np.sin(2 * np.pi * periodic(82.5 * h, dur) * t) / h for h in range(1, 6))
    jet = unit(band(noise(n), 120, 1600, 2)) * (1 + 0.25 * lfo(n, 11))
    shimmer = (np.sin(2 * np.pi * periodic(1318, dur) * t) + np.sin(2 * np.pi * periodic(1325, dur) * t)) * (0.5 + 0.5 * np.sin(2 * np.pi * periodic(2, dur) * t))
    wob = 1 + 0.22 * np.sin(2 * np.pi * periodic(6, dur) * t)
    return (unit(hum + 0.6 * hum2) * 0.85 + jet * 0.4) * wob + shimmer * 0.025


# ---------------------------------------------------------------- beat grids

MUSIC = GAME / "assets" / "music"
VOICE = GAME / "assets" / "vo"
BEATS = GAME / "audio" / "beats.gd"


def decode(path, rate):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(rate), "-f", "f32le", "pipe:1"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(float)


def estimate_beat(path):
    """(bpm, seconds of the first beat) from spectral flux, assuming a steady tempo."""
    rate, hop, size = 11025, 128, 1024
    x = decode(path, rate)
    frames = np.lib.stride_tricks.sliding_window_view(x, size)[::hop] * np.hanning(size)
    mag = np.log1p(20 * np.abs(np.fft.rfft(frames, axis=1)))
    flux = np.maximum(0, np.diff(mag, axis=0)).sum(axis=1)
    flux = np.maximum(0, flux - np.convolve(flux, np.ones(87) / 87, "same"))
    fps = rate / hop
    spec = np.fft.rfft(flux, 2 * len(flux))
    ac = np.fft.irfft(spec * np.conj(spec))[:len(flux)]
    lags = np.arange(int(fps * 60 / 180), int(fps * 60 / 70))
    bpms = 60 * fps / lags
    lag = lags[np.argmax(ac[lags] * np.exp(-0.5 * (np.log2(bpms / 112) / 0.7) ** 2))]
    best = (0.0, 120.0, 0.0)
    at = np.arange(len(flux))
    for bpm in np.arange(60 * fps / lag - 3, 60 * fps / lag + 3, 0.01):
        period = 60 * fps / bpm
        phases = np.arange(0, period, 1.0)
        grid = phases[:, None] + np.arange(int((len(flux) - period) / period)) * period
        score = np.interp(grid, at, flux).mean(axis=1)
        i = int(np.argmax(score))
        if score[i] > best[0]:
            best = (score[i], float(bpm), float(phases[i]))
    # flux peaks sit at the centre of the analysis window
    return round(best[1], 2), round(((best[2] + 1) * hop + size / 2) / rate % (60 / best[1]), 3)


def build_beats():
    rows = []
    for path in sorted(MUSIC.glob("*.mp3")):
        bpm, offset = estimate_beat(path)
        rows.append('\t"%s": Vector2(%s, %s),' % (path.stem, bpm, offset))
        print("beat", path.stem, bpm, "bpm, first beat", offset, "s")
    if rows:
        BEATS.write_text("## Built by tools/make_sfx.py: track -> (bpm, first beat in seconds).\nconst TRACKS: Dictionary = {\n%s\n}\n" % "\n".join(rows))


# ---------------------------------------------------------------- mix check

def lufs(x):
    """Integrated loudness and true peak of stereo float audio, by ffmpeg's EBU R128 meter."""
    r = subprocess.run(["ffmpeg", "-nostats", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "pipe:0", "-af", "ebur128=peak=true", "-f", "null", "-"],
                       input=x.astype("<f4").tobytes(), capture_output=True, check=True).stderr.decode()
    tail = r[r.rindex("Summary:"):].split()
    return float(tail[tail.index("I:") + 1]), float(tail[tail.index("Peak:") + 1])


def read_stereo(path):
    with wave.open(str(path), "rb") as w:
        x = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2") / 32767.0
        x = x.reshape(-1, w.getnchannels())
        if w.getframerate() != SR:
            t = np.arange(0, len(x) - 1, w.getframerate() / SR)
            x = np.stack([np.interp(t, np.arange(len(x)), x[:, c]) for c in range(x.shape[1])], axis=1)
    return x


def mix_check(outdir):
    """Render the scripted 20 s scene in Godot three times (all, music only, voice only) and measure it."""
    outdir = Path(outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    takes = {}
    for stem in ("full", "music", "voice"):
        wav = outdir / ("mix_%s.wav" % stem)
        subprocess.run(["godot", "--headless", "--path", str(GAME), "--script", "res://audio/mix_render.gd"],
                       env={**os.environ, "MIX_STEM": stem, "MIX_OUT": str(wav), "NG_NOSAVE": "1"}, capture_output=True, check=True, timeout=120)
        takes[stem] = read_stereo(wav)
    full_i, full_peak = lufs(takes["full"])
    n = min(len(t) for t in takes.values())
    speech = takes["voice"][:n]
    music = takes["music"][:n]
    hop = SR // 10
    active = [i for i in range(0, n - hop, hop) if np.sqrt(np.mean(speech[i:i + hop] ** 2)) > 0.02]
    if not active:
        print("FAIL no voice in the render")
        return 1
    v = 10 * np.log10(np.mean([np.mean(speech[i:i + hop] ** 2) for i in active]))
    m = 10 * np.log10(np.mean([np.mean(music[i:i + hop] ** 2) for i in active]) + 1e-12)
    clipped = int(np.count_nonzero(np.abs(takes["full"]) >= 0.999))
    print("mix: %.1f s, integrated %.1f LUFS, peak %.1f dBFS, clipped samples %d" % (len(takes["full"]) / SR, full_i, full_peak, clipped))
    print("mix: while speaking, voice %.1f dB, music %.1f dB, voice leads by %.1f dB" % (v, m, v - m))
    ok = abs(full_i + 16) <= 2 and clipped == 0 and full_peak <= -0.3 and v - m >= 6
    for stem in ("full", "music", "voice"):
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(outdir / ("mix_%s.wav" % stem)), "-lavfi",
                        "showspectrumpic=s=1400x500:legend=1:mode=combined", str(outdir / ("mix_%s.png" % stem))], check=True)
    print("OK" if ok else "FAILED")
    return 0 if ok else 1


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
    build_beats()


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
    for path in MUSIC.glob("*.mp3"):
        if not BEATS.exists() or '"%s"' % path.stem not in BEATS.read_text():
            bad.append(path.stem + ": no beat grid")
    print("checked %d files (%d loops): max peak %.2f dBFS, max DC %.5f, max loudness error %.2f dB, max seam step ratio %.2f"
          % (len(wanted), len(LOOPS), worst["peak"], worst["dc"], worst["loud"], worst["seam"]))
    for line in bad:
        print("FAIL", line)
    print("FAILED %d" % len(bad) if bad else "OK")
    return 1 if bad else 0


if __name__ == "__main__":
    if "--check" in sys.argv:
        sys.exit(check())
    if "--mix" in sys.argv:
        sys.exit(mix_check(sys.argv[sys.argv.index("--mix") + 1]))
    build()
