#!/usr/bin/env python3
"""Build (or --check) every sound in assets/sfx. Needs numpy and, to build, ffmpeg.

Foley, weather, city and crowd are edited from CC0 field recordings in audio/src (see audio/CREDITS.txt),
with Kenney CC0 layers; the cyberpunk side (Overclock, drones, lasers, UI, stingers) is synthesised. Loops
(circular FFT filtering, integer cycle counts, wrapped events), so they are seamless.
"""
import json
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
LIB = Path(os.environ.get("NG_SAMPLES", "."))  # folder with the three Kenney packs, see audio/CREDITS.txt
ZIPS = {
    "impact": LIB / "kenney-audio" / "impact.zip",
    "scifi": LIB / "kenney-audio" / "sci-fi.zip",
    "ui": LIB / "kenney_ui-audio.zip",
}

# Loudness is the K-weighted (BS.1770) level of the loudest 100 ms for one-shots, of the whole file for loops.
TARGETS = {"big": -13.5, "impact": -16.0, "action": -18.0, "foley": -21.0, "crowd": -19.0, "cue": -22.0, "stinger": -18.0, "ui": -24.0,
           "loop": -21.0, "scrape": -23.0, "ambient": -23.0}
CEILING = 10 ** (-1.0 / 20)

# id -> (class, variants)
ONE_SHOTS = {
    "ollie": ("action", 7), "land": ("action", 7), "land_wood": ("action", 4), "land_metal": ("action", 4), "land_hard": ("big", 8),
    "flip": ("foley", 5), "catch": ("action", 6), "grind_start": ("impact", 7), "grind_ledge_start": ("impact", 6), "grind_end": ("action", 6),
    "bail": ("big", 4), "bash": ("impact", 8), "hit": ("impact", 8), "coin_shot": ("impact", 9), "coin_hit": ("action", 9),
    "money": ("cue", 4), "combo_tick": ("ui", 3), "combo_bank": ("cue", 4), "combo_big": ("stinger", 3),
    "special_ready": ("cue", 1), "overclock_on": ("big", 1), "overclock_off": ("stinger", 1),
    "ui_move": ("ui", 1), "ui_ok": ("ui", 1), "ui_back": ("ui", 1), "mission_start": ("stinger", 1),
    "mission_win": ("stinger", 1), "mission_fail": ("stinger", 1), "siren_blip": ("cue", 3),
    "gunshot": ("impact", 4), "laser": ("action", 4), "explosion": ("big", 4), "drone_down": ("impact", 2),
    "glass": ("impact", 5), "spray": ("foley", 4), "pickup": ("ui", 3), "push": ("foley", 6), "powerslide": ("action", 4),
    "wallride": ("impact", 4), "heat_up": ("cue", 1), "boost": ("action", 2), "horn": ("action", 3),
    "joint_click": ("foley", 8), "whoosh": ("foley", 7), "punch_light": ("action", 10), "punch_heavy": ("big", 10),
    "punch_arm": ("big", 9), "body_wall": ("big", 8), "body_container": ("big", 7), "ko": ("big", 9),
    "shield_clang": ("impact", 9), "board_clang": ("impact", 9), "rampage_1": ("cue", 1), "rampage_2": ("cue", 1),
    "rampage_3": ("stinger", 1), "rampage_4": ("impact", 1), "couple_short": ("impact", 2), "gauntlet_slam": ("big", 5), "armor_hit": ("big", 9), "iron_body": ("impact", 9), "armor_guard": ("impact", 9), "force_hit": ("impact", 9), "coupling_blast": ("big", 5), "heavy_fall": ("big", 6),
    "crowd_gasp": ("crowd", 3), "crowd_cheer": ("crowd", 3), "crowd_whoa": ("crowd", 3), "crowd_boo": ("crowd", 3), "crowd_claps": ("crowd", 6), "crowd_whistle": ("crowd", 6),
    "thunder": ("impact", 4), "car_pass": ("action", 5), "sting_bank": ("stinger", 1), "sting_ko": ("impact", 1),
    "sting_win": ("stinger", 1), "grunt": ("action", 5), "combo_lost": ("cue", 1), "lock_on": ("cue", 1), "turn_hit": ("impact", 1), "turn_rise": ("action", 1),
    "comms_open": ("ui", 2), "comms_close": ("ui", 2), "grind_neon_start": ("impact", 4), "grind_wood_start": ("impact", 5), "grind_neon_end": ("action", 4), "grind_wood_end": ("action", 4), "grain_rail": ("foley", 10), "grind_spark": ("foley", 6), "grain_ledge": ("foley", 10), "grain_wood": ("foley", 8), "grain_neon": ("foley", 8), "splash": ("action", 6),
    "land_hard_wood": ("big", 6), "land_hard_metal": ("big", 6), "grind_ledge_end": ("action", 4), "grind_tick": ("foley", 6), "grind_tick_ledge": ("foley", 6), "step": ("foley", 6),
    "board_wood": ("impact", 10), "fall_body": ("big", 6), "fall_hands": ("action", 6), "fall_drag": ("action", 5), "fall_knees": ("impact", 5), "board_drop": ("impact", 6),
    "break_wood": ("impact", 6), "break_metal": ("impact", 5), "break_plastic": ("impact", 5), "break_glass": ("impact", 5),
}
LOOPS = {
    "roll_asphalt": "loop", "grind": "scrape", "wind": "ambient", "boost_loop": "loop", "rain": "ambient",
    "city": "ambient", "siren": "ambient", "drone_hum": "loop", "spray_loop": "loop", "engine": "loop",
    "roll_tile": "loop", "roll_concrete": "loop", "roll_wood": "loop", "roll_metal": "loop", "roll_wet": "loop",
    "throne_loop": "loop", "roll_spin": "loop", "slide": "scrape", "grind_ledge": "scrape", "grind_neon": "scrape", "grind_wood": "scrape", "grind_ring": "scrape", "comms_bed": "ambient", "beam": "scrape", "rain_metal": "ambient", "rain_drops": "ambient",
}
STEREO = ("rain", "city", "rain_drops", "rain_metal")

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

METAL = [487, 1163, 1871, 2737, 3919, 5213, 6840]


def clank(scale, ring):
    return unit(modes([f * scale for f in METAL], [0.3 * ring, 0.22 * ring, 0.17 * ring, 0.12 * ring, 0.08 * ring, 0.05, 0.03],
                      [0.6, 1.0, 0.8, 0.75, 0.5, 0.35, 0.2]))


def sparks(n, rate, lo=3500.0):
    y = np.zeros(n)
    idx = rng.integers(0, n, int(rate * n / SR))
    np.add.at(y, idx, rng.standard_normal(len(idx)) * rng.random(len(idx)) ** 3 * 4)
    return unit(band(y, lo, 14000, 2))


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


def s_combo_tick(v):
    long = [1.0, 1.6, 0.7][v]
    return mix((pluck(note([22, 19, 26][v]), 0.08 * long, 0.022 * long, 0.4), 0, 0.9), (burst(0.01, 2000, 6000, 0.002), 0, 0.18))


def s_combo_bank(v):
    notes = [[-9, -5, -2, 3], [-5, -2, 3, 7], [-14, -9, -5, 3], [-9, -2, 3, 10]][v]
    step, ring = [(0.06, 0.15), (0.045, 0.11), (0.075, 0.2), (0.055, 0.17)][v]
    parts = [(pluck(note(s), 3.3 * ring, ring, 0.4), i * step, 0.7) for i, s in enumerate(notes)]
    return mix(*parts, (coins(3 + v), 0.2, 0.28), (coins(v), 0.27, 0.22), (thump(130, 65, 0.06), 0, 0.5))


def s_combo_big(v):
    run = [[-14, -10, -7, -2, 2], [-10, -7, -2, 2, 5], [-19, -14, -7, -2, 5]][v]
    ring = [0.9, 1.2, 0.75][v]
    parts = [(pluck(note(s), 0.5, 0.15, 0.45), i * [0.055, 0.045, 0.07][v], 0.5) for i, s in enumerate(run)]
    parts += [(synth(note(s), ring, 2200, release=0.4), 0.28, 0.32) for s in [-26, -14, -10, -7, -2]]
    return mix(*parts, (thump(150, 42, 0.18), 0.28, 0.9), (coins(2 + v), 0.3, 0.22), (coins(1 + v), 0.36, 0.18))


def s_special_ready(_v):
    n = secs(0.4)
    rise = tone(glide(110, 440, n), n) * np.linspace(0, 1, n) ** 2 * np.minimum(1.0, (0.4 - tline(n)) / 0.02)
    return mix((rise, 0, 0.35), (synth(note(-7), 0.6, 2400), 0.37, 0.5), (synth(note(0), 0.6, 2400), 0.37, 0.4), (thump(120, 45, 0.1), 0.37, 0.6))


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


def s_laser(v):
    """Energy bolt: a falling zap that hangs on for a third of a second, so it still reads as a beam over the chase track."""
    n = secs(0.34)
    f = glide(3600 + 250 * v, 260, n, 0.6)
    y = (tone(f, n) + 0.5 * np.sign(tone(f * 0.501, n)) + 0.3 * tone(f * 1.5, n)) * env(n, 0.001, 0.12)
    fizz = band(noise(n), 3000, 9000, 2) * env(n, 0.001, 0.07)
    return mix((band(y, 150, 11000), 0, 0.8), (sample("scifi", "laserRetro_%03d" % v), 0, 0.5), (sample("scifi", "laserSmall_%03d" % v), 0, 0.3),
               (fizz, 0, 0.25), (thump(170, 60, 0.03), 0, 0.25))


def s_drone_down(v):
    n = secs(0.9)
    f = glide(1250 + 120 * v, 110, n, 1.6) * (1 + 0.05 * np.sin(2 * np.pi * 27 * tline(n)))
    whine = band(np.sign(tone(f, n)) * 0.5 + tone(f * 1.5, n), 150, 5000) * env(n, 0.005, 0.42) * np.minimum(1.0, (0.9 - tline(n)) / 0.05)
    return mix((whine, 0, 0.5), (sparks(n, 160, 1500) * env(n, 0.01, 0.35), 0, 0.5), (kimpact("impactMetal_heavy", v, 0.8), 0, 0.7),
               (kimpact("impactPlate_heavy", v, 0.9), 0.82, 0.8), (thump(110, 40, 0.08), 0.82, 0.8),
               (kimpact("impactTin_medium", v), 0.95, 0.4))


def s_pickup(v):
    a, b, c = [(10, 17, 22), (5, 10, 17), (10, 14, 22)][v]
    ring = [0.11, 0.08, 0.15][v]
    return mix((pluck(note(a), 0.12, 0.04, 0.4), 0, 0.7), (pluck(note(b), 0.12, 0.04, 0.4), 0.06, 0.7),
               (pluck(note(c), 3.2 * ring, ring, 0.3), 0.12, 0.8))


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


def l_wind():
    """Air past his ears: low and round, it swells and lets go. No whistle and nothing above 1.5 kHz to be taken for static."""
    dur = 8.0
    n = secs(dur)
    gust = lfo(n, 0.9)
    low = unit(band(noise(n), 60, 380, 2)) * (1 + 0.5 * gust)
    mid = unit(band(noise(n), 350, 1100, 2)) * np.clip(0.5 + 0.7 * lfo(n, 1.6), 0.05, None)
    return tilt(low * 0.9 + mid * 0.3, 900, 0, -6)


def l_boost_loop():
    dur = 2.0
    n = secs(dur)
    t = tline(n)
    roar = unit(band(noise(n), 90, 2400, 2)) * (1 + 0.3 * lfo(n, 30))
    hiss = unit(band(noise(n), 2800, 9000, 2))
    whine = sum(np.sin(2 * np.pi * periodic(f, dur) * t) * g for f, g in [(146, 0.5), (219, 0.3), (880, 0.12), (1320, 0.07)])
    return roar * 0.8 + hiss * 0.18 + whine * 0.35


def l_drone_hum():
    dur = 2.0
    n = secs(dur)
    t = tline(n)
    y = np.zeros(n)
    for base in (92.0, 95.5, 137.0, 141.5):  # four rotors beating
        for h in range(1, 12):
            y += np.sin(2 * np.pi * periodic(base * h, dur) * t + rng.uniform(0, 6.3)) / h ** 0.9
    air = unit(band(noise(n), 1500, 6000, 2)) * (1 + 0.5 * np.sin(2 * np.pi * periodic(46, dur) * t))
    whine = sum(np.sin(2 * np.pi * periodic(f, dur) * t + 1.5 * lfo(n, 3)) for f in (736.0, 764.0, 1096.0, 1132.0))  # motors, so it carries over a track
    return unit(band(y, 120, 4500, 2)) * 0.65 + unit(whine) * 0.35 + air * 0.2


# ---------------------------------------------------------------- combat

def whoosh(dur, lo, hi):
    n = secs(dur)
    k = np.linspace(0, 1, n)
    x = noise(n)
    arc = np.sin(np.pi * k ** 0.7) ** 2
    return (unit(band(x, lo, lo * 3, 2)) * (1 - k) + unit(band(x, hi / 3, hi, 2)) * k) * arc


def servo(dur, a, b):
    n = secs(dur)
    f = glide(a, b, n)
    gears = 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 95 * tline(n)))
    y = (tone(f, n) + 0.45 * np.sign(tone(f * 2.01, n)) + 0.25 * tone(f * 3.7, n)) * gears
    return band(y, 300, 7000) * np.minimum(1.0, tline(n) / 0.01) * np.minimum(1.0, (dur - tline(n)) / 0.02) * 0.6


def sub_drop(dur, a, b):
    n = secs(dur)
    y = tone(glide(a, b, n, 0.5), n)
    return np.tanh(y * 2.0) * np.minimum(1.0, tline(n) / 0.006) * np.minimum(1.0, (dur - tline(n)) / (dur * 0.6))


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
    """A steel fist the size of an engine block into the floor: slab first, then the plate, then what it broke."""
    slab = unit(tilt(cut(128103, [9.98, 21.19, 4.37, 12.79, 18.82][v % 5], 0.4, False, 0.62, 60, 4500), 160, -7, 0))
    plate_ = unit(cut(*PLATES[(v * 2 + 1) % 9], 0.45, False, 0.5, 60, 4500))
    grit = unit(cut(703247, [0.3, 0.8, 1.3, 0.5, 1.0][v % 5], 0.9, False, 0.9, 200, 8000))
    return mix((slab, 0, [1.0, 0.6, 0.8, 1.0, 0.5][v]), (plate_, 0.003 + 0.004 * v, [0.8, 1.1, 1.0, 0.5, 1.2][v]), (sub_drop(0.8, 110 - 4 * v, 34), 0, [0.5, 0.2, 0.4, 0.1, 0.35][v]), (unit(cut(717547, 0.04, 0.4, False, 0.6, 90, 6000)), 0, 0.7), (grit, 0.05, 0.5))


# ---------------------------------------------------------------- crowd, weather, stingers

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


# ---------------------------------------------------------------- surfaces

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


# ---------------------------------------------------------------- recordings

SRC = GAME / "audio" / "src"  # trimmed CC0 excerpts, FLAC, listed in index.json and audio/CREDITS.txt
_src_cache = {}
_index = {}
_raw = None  # --pack: folder of untrimmed downloads; ranges used are logged to cut the excerpts
_used = {}


def src(k, a, b):
    """Seconds a..b of recording k (a Freesound id), mono float."""
    k = str(k)
    if k not in _src_cache:
        path = Path(_raw) / (k + ".wav") if _raw else SRC / (k + ".flac")
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(SR), "-f", "f32le", "pipe:1"],
                             capture_output=True, check=True).stdout
        _src_cache[k] = np.frombuffer(raw, dtype="<f4").astype(float)
    if _raw:
        lo, hi = _used.get(k, (1e9, 0.0))
        _used[k] = (min(lo, max(a - 0.1, 0.0)), max(hi, b + 0.1))
        offset = 0.0
    else:
        if not _index:
            _index.update(json.loads((SRC / "index.json").read_text()))
        offset = _index[k]["offset"]
    x = _src_cache[k]
    return x[max(0, secs(a - offset)):max(0, secs(b - offset))].copy()


def denoise(x, floor=0.12, size=1024):
    """Spectral gate: the quietest tenth of the frames is taken as the noise print."""
    hop = size // 4
    win = np.hanning(size + 1)[:-1]
    pad = np.concatenate((np.zeros(size), x, np.zeros(size)))
    frames = np.lib.stride_tricks.sliding_window_view(pad, size)[::hop] * win
    spec = np.fft.rfft(frames, axis=1)
    mag = np.abs(spec)
    live = mag[4:-4] if len(mag) > 20 else mag
    print_ = np.percentile(live, 10, axis=0) * 1.8
    gain = np.clip((mag - print_) / (mag + 1e-9), floor, 1.0)
    kernel = np.ones(3) / 3
    gain = np.apply_along_axis(lambda g: np.convolve(g, kernel, "same"), 0, gain)
    y = np.zeros(len(pad))
    out = np.fft.irfft(spec * gain, size, axis=1) * win
    for i, f in enumerate(out):
        y[i * hop:i * hop + size] += f
    return y[size:size + len(x)] / 1.5


def cut(k, t, length, clean=False, pitch=1.0, lo=40.0, hi=17000.0):
    """One hit out of a recording: starts 2 ms before the attack nearest t, fades out over its last 40 %."""
    x = src(k, t - 0.06, t + length + 0.05)
    if clean:
        x = denoise(x)
    head = np.abs(x[:secs(0.12)])
    first = int(np.argmax(head > 0.3 * np.max(head)))
    x = band(x[max(0, first - secs(0.002)):], lo, hi, 2)[:secs(length)]
    n = len(x)
    tail = int(n * 0.4)
    x[-tail:] *= np.cos(np.linspace(0, np.pi / 2, tail)) ** 2
    x[:20] *= np.linspace(0, 1, 20)
    if pitch != 1.0:
        x = np.interp(np.arange(0, n - 1, pitch), np.arange(n), x)
    return unit(x)


def swell(k, a, b, fade_in=0.03, fade_out=0.3, clean=False, lo=40.0, hi=17000.0):
    """A longer passage with its own fades."""
    x = src(k, a, b)
    if clean:
        x = denoise(x)
    x = band(x, lo, hi, 2)
    i, o = secs(fade_in), secs(fade_out)
    x[:i] *= np.sin(np.linspace(0, np.pi / 2, i)) ** 2
    x[-o:] *= np.cos(np.linspace(0, np.pi / 2, o)) ** 2
    return unit(x)


def seamless(x, dur, fade=1.0):
    """Loop: the material after dur is crossfaded (equal power) over the start."""
    n, f = secs(dur), secs(fade)
    y = x[:n].copy()
    ramp = np.sin(np.linspace(0, np.pi / 2, f))
    y[:f] = y[:f] * ramp + x[n:n + f] * np.sqrt(1 - ramp ** 2)
    return y


def texture(x, dur, grain=0.4, smooth=0.6):
    """Endless version of a steady sound: overlapping grains in random order, evened out in level.

    smooth 0..1 drops that share of the grains with the hardest clicks, so no rhythm repeats.
    """
    n, g = secs(dur), secs(grain)
    hop = g // 2
    count = int(np.ceil(n / hop))
    hop = n / count
    starts = np.arange(0, len(x) - g, max(1, g // 12))
    rms = np.array([np.sqrt(np.mean(x[s:s + g] ** 2)) for s in starts])
    crest = np.array([np.max(np.abs(x[s:s + g])) for s in starts]) / (rms + 1e-9)
    mid = np.median(rms)
    ok = starts[(crest <= np.percentile(crest, 100 * (1 - smooth) + 1)) & (np.abs(np.log(rms / mid)) < 0.7)]
    if len(ok) < 6:
        ok = starts
    win = np.sin(np.pi * (np.arange(g) + 0.5) / g)
    y = np.zeros(n)
    recent = []
    for i in range(count):
        free = [s for s in ok if all(abs(s - r) > g // 3 for r in recent)] or list(ok)
        s = int(free[rng.integers(len(free))])
        recent = (recent + [s])[-3:]
        seg = x[s:s + g]
        wrap_add(y, seg * win, int(i * hop), (mid / (np.sqrt(np.mean(seg ** 2)) + 1e-9)) ** 0.8)
    return y


def convolve(x, ir, loop=False):
    if loop:
        k = np.zeros(len(x))
        ir = ir[:len(x)]
        k[:len(ir)] = ir
        return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(k), len(x))
    n = len(x) + len(ir)
    return np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)


def tilt(x, pivot, low_db, high_db):
    """Gentle shelf either side of pivot."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    w = 1 / (1 + (np.maximum(f, 1.0) / pivot) ** 2)
    return np.fft.irfft(np.fft.rfft(x) * 10 ** ((low_db * w + high_db * (1 - w)) / 20), len(x))


def dip(x, freq, width, db):
    """Bell cut (or boost) of db at freq, width in octaves."""
    f = np.maximum(np.fft.rfftfreq(len(x), 1 / SR), 1.0)
    bell = np.exp(-0.5 * (np.log2(f / freq) / (width / 2)) ** 2)
    return np.fft.irfft(np.fft.rfft(x) * 10 ** (db * bell / 20), len(x))


# Where each kind of hit sits in the takes: (recording, seconds).
POPS = [(105064, 0.235), (105067, 0.312), (105073, 2.11), (348326, 1.22), (105078, 0.03), (105077, 0.03), (105076, 0.30)]
LANDS = [(105055, 0.375), (105054, 0.495), (105075, 0.42), (105077, 0.415), (105078, 0.31), (105073, 2.53), (105074, 2.57)]
CATCHES = [(105052, 0.272), (105071, 0.255), (105054, 0.93), (105075, 1.65), (105068, 0.85), (105064, 0.01)]
CLATTERS = [(196703, 3.0, 0.95), (196702, 3.85, 1.3), (78483, 0.2, 1.3), (196703, 0.25, 0.9)]
THROWS = [(395341, 0.02, 0.33), (395342, 0.02, 0.36), (395352, 0.0, 0.26), (395353, 0.0, 0.26), (395336, 0.0, 0.34), (60013, 0.0, 0.3), (60007, 0.0, 0.3)]
FALLS = [(346692, 0.485), (346693, 0.80), (346694, 0.48), (346695, 0.625), (187136, 0.37)]


def pop(v, length=0.16, pitch=1.0):
    k, t = POPS[v % len(POPS)]
    return cut(k, t, length, True, pitch)


def touchdown(v, length=0.26, pitch=1.0):
    k, t = LANDS[v % len(LANDS)]
    return cut(k, t, length, True, pitch)


def fall(v, length=0.42, pitch=1.0):
    k, t = FALLS[v % len(FALLS)]
    return cut(k, t, length, True, pitch, 35)


def air(v, stretch=1.0):
    k, a, b = THROWS[v % len(THROWS)]
    x = swell(k, a, b, 0.02, 0.1, True, 110, 9000)
    return np.interp(np.arange(0, len(x) - 1, 1 / stretch), np.arange(len(x)), x)


def jacket(v, length=0.25):
    """Leather jacket and flapping cloth."""
    k, t = [(97167, 0.45), (97167, 1.15), (97167, 3.85), (280205, 1.1), (280205, 2.7), (97167, 4.2)][v % 6]
    return swell(k, t, t + length, 0.02, length * 0.6, True, 250, 9000)


def thud(v, pitch=1.0):
    """Weight: a struck mattress and a fist-kick on a wall, lows only."""
    k, t = [(405705, 0.02), (369084, 0.08), (369104, 0.03)][v % 3]
    return cut(k, t, 0.3, False, pitch, 30, 900)


def pipe(v, length=0.8, pitch=1.0):
    k, t = [(369081, 0.04), (369119, 0.07), (369082, 0.09)][v % 3]
    return cut(k, t, length, False, pitch, 60, 9000)


def anvil(v, length=0.5, pitch=1.0):
    """Steel on steel: a hammer on a crowbar."""
    return cut(176226, [0.02, 0.61, 1.21, 1.80][v % 4], length, False, pitch, 200, 11000)


def roll_take():
    """Eighteen seconds of a board on paving, the best-identified take of the lot."""
    return tilt(denoise(src(398883, 5.0, 21.5), 0.25), 500, -3, 3)


# ---- skate foley

def knock(x, most=5.0, top=-7):
    """Take the crack off a hit: a dry spike over a boom reads as a gunshot, wood and urethane do not spike."""
    return unit(tilt(even_out(x, most), 3200, 0, top))


def run_on(v, dur=0.55, decay=0.2):
    """Wheels carrying on after contact, so a landing belongs to the ride."""
    a = 1.2 * (v % 8)
    x = roll_take()[secs(a):secs(a + dur)]
    return unit(x) * env(len(x), 0.03, decay)


def s_ollie(v):
    """Pop: the tail cracks on the ground, wood and nothing else; the loudest and shortest of the trick sounds, and it goes up."""
    lift = air(v, 1.5)
    return mix((pop(v, 0.15, 1.08), 0, 1.0), (tilt(pop(v + 3, 0.12, 0.72), 600, 4, -10), 0.0, 0.7), (thud(v, 1.7), 0, 0.3),
               (tilt(lift, 1500, -6, 0), 0.03, 0.16))


def s_land(v):
    return mix((knock(touchdown(v, 0.24, 0.96)), 0, 1.0), (tilt(thud(v, 1.3), 160, -8, 0), 0, 0.22),
               (run_on(v), 0.035, 0.6), (jacket(v + 2, 0.25), 0.02, 0.2))


HEFT = [(128103, 4.37), (266346, 21.07), (128103, 12.79), (266346, 7.32), (128103, 18.82), (266346, 15.24), (128103, 9.98), (266346, 27.74)]
SLAMS = [(540777, 10.93), (540777, 12.94), (717547, 0.04), (540777, 6.34), (435213, 14.11), (515231, 0.50), (540777, 9.21), (243767, 3.92)]


def heavy(v, floor=1.0):
    """What a drop has over a hop: seventy kilos arrive (low), the deck bends and gives them back (a short boom), trucks and wheels rattle in their seats, and it rolls on."""
    k, t = SLAMS[v % 8]
    j, u = HEFT[v % 8]
    return mix((tilt(unit(cut(k, t, 0.28, False, 0.86 + 0.02 * (v % 4), 60, 9000)), 1500, 2, -5), 0, 1.0), (unit(tilt(cut(j, u, 0.4, False, 0.8, 55, 1800), 160, -5, 0)), 0.002, 0.95 * floor), (sub_drop(0.24, 135 - 3 * v, 58), 0, 0.4 * floor),
               (tilt(unit(cut(262081, [0.33, 0.75, 1.17][v % 3], 0.3, False, 1.05, 300, 9000)), 1500, 0, -2), 0.045 + 0.006 * (v % 4), 0.4), (run_on(v + 3, 0.9, 0.32), 0.05, 0.55), (jacket(v, 0.4), 0.03, 0.25))


def s_land_hard(v):
    """A drop onto concrete: hard, short, grit under the wheels. Nothing in the ground answers."""
    return mix((heavy(v), 0, 1.0), (unit(cut(*SLAMS[(v + 3) % 8], 0.06, False, 1.15, 1800, 9000)), 0, 0.4), (scrape(655372, [3.35, 6.35, 12.0, 6.8][v % 4], 0.16, 1.1, 900, 9000), 0.012, 0.25))


def panel(ir_v, x):
    """The same landing heard through a hollow plywood deck."""
    ir = tilt(cut([196702, 196702, 56715, 187136][ir_v % 4], [5.08, 5.88, 1.53, 0.68][ir_v % 4], 0.3, True, 0.8), 350, 5, -9)
    return unit(convolve(x, ir * env(len(ir), 0.001, 0.07)))


def s_land_wood(v):
    dry = knock(touchdown(v, 0.2))
    return mix((dry, 0, 0.5), (panel(v, tilt(dry, 600, 0, -6)), 0, 0.9), (panel(v + 1, run_on(v)), 0.035, 0.45))


def plate(v, size):
    """A sheet of steel under a weight: it clangs, wobbles and rings on. `size` 1 is a manhole cover, 0.6 a truck bed."""
    ring = modes([310 * size, 517 * size, 846 * size, 1290 * size, 1930 * size, 2870 * size], [0.34, 0.3, 0.26, 0.2, 0.15, 0.1], [0.5, 0.8, 1.0, 0.8, 0.6, 0.35], secs(1.1))
    return mix((unit(ring), 0, 0.9), (anvil(v, 0.35, 0.8 * size + 0.1), 0, 0.5), (cut(414848, 0.03, 0.7, False, size, 150, 8000), 0.002, 0.9), (tilt(pipe(v, 0.8, 1.2 * size), 300, -5, 1), 0.001, 0.6))


def s_land_metal(v):
    """Steel first, board second."""
    return mix((plate(v, 1.0), 0, 1.0), (touchdown(v, 0.2), 0, 0.5), (plate(v + 1, 1.12), 0.045, 0.35), (run_on(v), 0.05, 0.15))


def s_land_hard_wood(v):
    """A drop onto a ramp: the same weight, and the hollow deck booms like a box under it. All of the edge is gone."""
    box = modes([98, 156, 231, 342, 505], [0.17, 0.15, 0.1, 0.06, 0.04], [1.0, 1.0, 0.8, 0.5, 0.3], secs(0.7))
    return tilt(mix((heavy(v + 1, 0.7), 0, 0.6), (panel(v, tilt(cut(*SLAMS[v % 8], 0.3, False, 0.8, 60, 5000), 600, 0, -5)), 0, 0.9), (unit(box), 0, 0.9), (panel(v + 1, run_on(v + 3, 0.8, 0.3)), 0.05, 0.4)), 900, 1, -6)


def s_land_hard_metal(v):
    """A drop onto plate: weight, and the whole sheet clangs and goes on ringing."""
    k, t = [(772619, 1.93), (533271, 2.92), (772619, 0.03), (772619, 5.75), (734237, 0.01), (772619, 3.67)][v]
    return mix((heavy(v + 2, 0.6), 0, 0.55), (plate(v, 0.72), 0, 0.9), (plate(v + 2, 0.85), 0.05, 0.35), (tilt(unit(cut(k, t, 1.0, False, 0.6 + 0.04 * v, 350, 9000)), 1500, 0, 3), 0, 0.75))


def s_flip(v):
    """Flick: rubber drags off the grip tape at once, then the board turns over in the air. No knock in it."""
    k, a, b = [(105079, 0.17, 0.36), (105069, 0.02, 0.27), (105070, 0.02, 0.24), (105082, 0.02, 0.22)][v % 4]
    scuff = swell(k, a, b, 0.004, 0.09, True, 900, 11000)
    return mix((scuff, 0, 1.0), (air(v, 1.35), 0.03, 0.75), (jacket(v + 1, 0.28), 0.03, 0.35))


def s_catch(v):
    """Catch: two rubber soles come down on the deck, one just after the other. Dull and close, all below the crack of a pop."""
    def sole(i, pitch):
        k, t = [(431902, 1.15), (431902, 1.69), (166509, 0.01), (431902, 2.22), (431902, 2.79), (166509, 0.105)][i % 6]
        return tilt(cut(k, t, 0.1, True, pitch, 110, 2600), 900, 3, -12)
    deck = tilt(cut(*CATCHES[v % len(CATCHES)], 0.09, True, 0.62 + 0.02 * v, 120, 1500), 500, 3, -14)
    return mix((sole(v, 0.8), 0, 1.0), (deck, 0.001, 0.8), (sole(v + 2, 0.92), 0.034 + 0.004 * (v % 3), 0.75))


def s_push(v):
    k, t = [(431902, 1.15), (431902, 1.69), (166509, 0.01), (431902, 2.22), (431902, 2.79), (166509, 0.105)][v % 6]
    scuff = swell(*[(105079, 0.17, 0.36), (105069, 0.02, 0.27), (105070, 0.02, 0.24), (105082, 0.02, 0.22)][v % 4], 0.05, 0.12, True, 500, 8000)
    return mix((cut(k, t, 0.13, True, 0.92, 90, 6000), 0, 1.0), (scuff, 0.015, 0.32), (jacket(v, 0.25), 0.02, 0.2))


def s_powerslide(v):
    k, a, b = [(105059, 0.03, 0.75), (105059, 0.55, 1.25), (105079, 0.16, 0.85), (105069, 0.0, 0.5)][v % 4]
    return mix((swell(k, a, b, 0.02, 0.3, True, 180, 9000), 0, 1.0), (cut(*LANDS[v % 7], 0.15, True), 0, 0.2))


def s_wallride(v):
    x = swell(*[(105070, 0.02, 0.62), (105069, 0.0, 0.48), (105063, 0.0, 0.32), (105079, 0.16, 0.8)][v % 4], 0.01, 0.25, True, 150, 9000)
    return mix((touchdown(v + 2, 0.22), 0, 1.0), (x, 0.03, 0.5), (thud(v, 1.2), 0, 0.5))


def s_joint_click(v):
    """Wheels over a slab joint, cut from the paving and gutter takes."""
    k, t = [(105081, 0.57), (105081, 0.78), (105081, 1.07), (105081, 1.29), (105081, 1.40), (56720, 0.25), (56720, 0.61), (56720, 0.99)][v % 8]
    return cut(k, t, 0.075, True, 1.0, 120, 9000)


def scrape(k, t, length, pitch=1.0, lo=120.0, hi=12000.0):
    """A stretch of a real grind, unit level, soft at both ends."""
    x = band(src(k, t, t + length * pitch), lo, hi, 2)
    return unit(np.interp(np.arange(0, len(x) - 1, pitch), np.arange(len(x)), x)) * np.minimum(1.0, np.minimum(np.arange(int(np.ceil((len(x) - 1) / pitch))) / secs(0.012), np.arange(int(np.ceil((len(x) - 1) / pitch)))[::-1] / secs(length * 0.45)))


LOCKS = [0.37, 0.94, 2.14, 2.82, 3.90, 4.54, 6.23]  # a skateboard thrown onto a steel rail, seven times
BITES = [0.42, 4.08, 7.20, 10.60, 0.62, 4.30, 7.42]


RAIL = [388, 702, 1163, 1690, 2278, 3015, 3910, 5080]  # a steel handrail on its posts: it has its own notes, and no speed changes them


def rail_rings(length, shift=1.0, hold=1.0):
    """The rail left to itself after a blow. Low notes last, high ones go first."""
    return unit(modes([f * shift for f in RAIL], [0.55 * hold, 0.62 * hold, 0.5 * hold, 0.42 * hold, 0.34 * hold, 0.25 * hold, 0.17 * hold, 0.11 * hold], [0.45, 0.8, 1.0, 0.8, 0.7, 0.5, 0.35, 0.25], secs(length), 0.012))


def s_grind_start(v):
    """Lock: two steel axles drop on a steel rail. A clang that carries, and in the same breath the scrape."""
    k, t = [(772619, 0.03), (533271, 2.92), (772619, 3.67), (772619, 1.93), (533271, 2.92), (772619, 5.75), (772619, 0.03)][v]
    return mix((unit(cut(243766, LOCKS[v % 7], 0.4, False, 1.0, 140, 13000)), 0, 1.0), (tilt(unit(cut(k, t, 0.9, False, 0.9 + 0.05 * (v % 5), 400, 12000)), 2500, 0, 2), 0, 0.8), (rail_rings(1.4, 0.95 + 0.02 * v), 0, 0.6), (thud(v, 1.3), 0, 0.6),
               (scrape(655371, BITES[v % 7], 0.4, 1.05, 500), 0.03, 0.6))


def s_grind_ledge_start(v):
    """Trucks drop on to concrete and bite: a dull knock, grit straight after."""
    t = [0.50, 3.25, 6.25, 11.75, 12.28, 15.0][v % 6]
    return mix((unit(cut(655372, t, 0.3, False, 0.95, 60, 9000)), 0, 1.0), (thud(v, 1.0), 0, 0.5), (scrape(655372, [3.35, 6.35, 12.0, 11.9, 6.8, 3.7][v % 6], 0.45, 0.9, 150, 9000), 0.02, 0.8))


def s_grind_end(v):
    """Off the rail: the tail kicks free, and what stays behind is a rail singing for a second and a half."""
    k, t = [(734237, 0.01), (772619, 1.93), (188200, 8.23), (734237, 0.01), (772619, 0.03), (188200, 9.02)][v]
    return mix((pop(v + 2, 0.12, 1.1), 0, 0.5), (tilt(unit(cut(k, t, 1.2, False, 0.85 + 0.05 * v, 350, 11000)), 2000, 0, 2), 0, 0.8), (rail_rings(1.9, 0.94 + 0.025 * v, 1.35), 0, 0.8), (scrape(655371, BITES[(v + 3) % 7], 0.14, 1.2, 600), 0, 0.35))


def s_grind_ledge_end(v):
    """Off the stone: the pop and a last drag of grit. Nothing rings."""
    return mix((pop(v + 2, 0.14, 1.0), 0, 0.9), (scrape(655372, [12.3, 6.6, 14.6, 3.9][v % 4], 0.25, 0.95, 150, 8000), 0, 0.5), (touchdown(v + 1, 0.12, 1.1), 0, 0.3))


def s_grind_tick(v):
    """A weld or a joint passes under steel trucks: a small bright knock, and the rail answers."""
    return mix((anvil(v, 0.05, 0.95 + 0.06 * v), 0, 0.2), (tilt(pipe(v, 0.08, 1.6 + 0.1 * v), 500, -6, 1), 0.002, 0.2), (s_joint_click(v), 0, 1.0), (tilt(thud(v, 1.8), 200, -6, 0), 0, 0.3))


def s_grind_tick_ledge(v):
    """A joint in stone under the trucks: dull, gritty, over at once."""
    grit = swell(391752, *[(0.8, 0.9), (3.0, 3.11), (5.3, 5.4), (0.2, 0.3), (3.2, 3.31), (5.5, 5.6)][v % 6], 0.003, 0.07, True, 250, 5000)
    return mix((s_joint_click(v), 0, 1.0), (grit, 0.003, 0.7), (tilt(thud(v, 1.8), 200, -6, 0), 0, 0.25))


def s_step(v):
    """One boot on wet ground, heavy: heel, then sole."""
    k, t = [(431902, 1.15), (431902, 1.69), (166509, 0.01), (431902, 2.22), (431902, 2.79), (166509, 0.105)][v % 6]
    return mix((cut(k, t, 0.2, True, 0.8, 60, 6000), 0, 1.0), (tilt(thud(v, 1.5), 200, -4, 0), 0, 0.35), (jacket(v, 0.22), 0.03, 0.25))


def s_bail(v):
    k, a, length = CLATTERS[v % len(CLATTERS)]
    board = swell(k, a, a + length, 0.004, 0.4, True, 90, 11000)
    return mix((fall(v, 0.5), 0, 1.0), (thud(v, 0.9), 0, 0.8), (fall(v + 2, 0.4, 1.1), 0.24, 0.5), (board, 0.09, 0.6), (jacket(v, 0.6), 0.02, 0.5),
               (swell(105059, 0.1, 0.8, 0.05, 0.4, True, 200, 6000), 0.15, 0.22))


# ---- fighting

def slap(v, pitch=1.0):
    k, t = [(413292, 0.58), (413292, 4.87), (413292, 8.34), (413292, 10.82), (413292, 13.18), (413292, 15.55)][v % 6]
    return cut(k, t, 0.14, True, pitch, 120, 7000)


def s_whoosh(v):
    return air(v, 1.0 + 0.06 * (v % 3))


KICKS = [2.56, 4.56, 6.56, 8.54, 10.58, 12.55]  # seven real kicks into a body, recorded for a film
FISTS = [(753427, 0.96), (460509, 0.38), (753427, 5.79), (259542, 0.17), (753427, 3.93), (460509, 2.96), (259542, 2.74), (753427, 4.79), (259542, 3.99), (753427, 0.50), (259542, 7.38), (259542, 8.40)]
DEEP = [(586841, 2.56), (259542, 5.17), (586841, 4.56), (586841, 6.56), (259542, 0.17), (586841, 8.54), (259542, 8.40), (586841, 10.58), (259542, 3.99), (586841, 12.55), (259542, 7.38)]
BONES = [(434147, 0.02), (392883, 0.16), (399183, 0.10), (134025, 0.59), (392883, 0.0)]
SLAPS = [(341723, 1.27), (209764, 0.21), (341723, 4.08), (539163, 0.17), (341723, 3.45), (341723, 7.74)]
CLOTH = [(481921, 0.83), (481921, 1.09), (481921, 0.35), (481921, 1.38), (481921, 1.57), (481921, 0.19)]


def skin(v, length=0.09, pitch=0.8):
    """A slap with the snap taken off: bare, it is heard as a plank."""
    return unit(tilt(even_out(cut(*SLAPS[v % len(SLAPS)], length, False, pitch, 180, 6000), 4.0), 1100, 2, -9))


# What a blow is made of, take by take: fist, skin, deep, bone, cloth, falling sub, pitch, milliseconds until the chest answers.
MAKES = [(1.0, 0.1, 0.5, 0.0, 0.2, 0.7, 1.0, 2), (0.5, 0.8, 0.8, 0.0, 0.5, 0.0, 0.9, 6), (0.9, 0.2, 0.3, 1.0, 0.1, 0.4, 1.15, 0), (0.4, 0.2, 1.3, 0.0, 0.3, 0.3, 0.82, 0), (1.0, 0.4, 0.7, 0.5, 0.9, 0.0, 0.95, 14),
         (0.8, 0.9, 0.2, 0.2, 0.2, 0.8, 1.05, 0), (0.6, 0.1, 1.0, 0.8, 0.6, 0.0, 1.1, 9), (1.0, 0.0, 0.9, 0.0, 0.0, 0.5, 0.78, 3), (0.5, 0.5, 0.4, 0.9, 0.8, 0.5, 0.88, 18), (0.9, 0.6, 1.1, 0.0, 0.4, 0.0, 1.22, 0)]


def body_blow(v, weight):
    """Four things meet: cloth and skin on top, the fist or the edge in the middle, bone in the hard ones, the body underneath. `weight` 0 a jab, 1 the last blow.
    Weight lives at 100 to 300 Hz: put lower, a small speaker leaves it out and the heavy blow is the light one."""
    k, t = FISTS[(v + int(4 * weight)) % len(FISTS)]
    c, w = CLOTH[v % len(CLOTH)]
    j, u = DEEP[(v * 3 + int(5 * weight)) % len(DEEP)]
    b, o = BONES[v % len(BONES)]
    fist, slap_, deep, bone, cloth, sub, pitch, late = MAKES[(v + int(3 * weight)) % 10]
    mid = tilt(cut(k, t, 0.16 + 0.16 * weight, False, (1.12 - 0.28 * weight) * pitch, 45, 7000), 700, 2 + 3 * weight, -4 - 3 * weight)
    low = tilt(cut(j, u, 0.2 + 0.3 * weight, False, (1.2 - 0.35 * weight) * pitch, 60, 2600), 180, -6 * weight, 0)
    y = mix((unit(mid), 0, 0.4 + 0.6 * fist), (skin(v * 5 + 2, 0.07 + 0.05 * weight, (0.9 - 0.25 * weight) * pitch), 0.001, 0.6 * slap_), (unit(low), late / 1000, deep * (0.45 + 0.65 * weight)),
               (sub_drop(0.14 + 0.1 * weight, (190 - 30 * weight) * pitch, 70 * pitch), late / 1000, sub * (0.4 + 0.6 * weight)), (unit(cut(b, o, 0.09, False, 0.95 * pitch, 300, 6000)), 0.003, bone * (0.12 + 0.45 * weight)),
               (unit(swell(c, w, w + 0.25 + 0.2 * weight, 0.01, 0.18, True, 200, 7000)), 0.015, 0.45 * cloth))
    return np.tanh((0.9 + 0.8 * weight) * unit(band(y, 50 + 10 * weight, 16000, 2)))  # driven a little: the overtones carry the weight to small speakers


def s_punch_light(v):
    """A jab is a snap: cloth and skin, a knuckle, over in a tenth of a second. No bottom at all, which is what tells it from the heavy one."""
    k, t = FISTS[(v * 5 + 1) % len(FISTS)]
    c, w = CLOTH[v % len(CLOTH)]
    skin_, fist, cloth, knock, pitch = [(1.0, 0.4, 0.4, 0.0, 1.0), (0.6, 0.9, 0.2, 0.3, 1.12), (0.9, 0.2, 0.8, 0.0, 0.9), (0.4, 1.0, 0.5, 0.5, 1.25), (1.0, 0.6, 0.1, 0.2, 1.18),
                                        (0.7, 0.7, 0.9, 0.0, 1.05), (0.3, 0.9, 0.3, 0.7, 0.95), (1.0, 0.3, 0.6, 0.4, 1.3), (0.8, 0.8, 0.0, 0.0, 0.86), (0.5, 0.6, 1.0, 0.3, 1.15)][v]
    y = mix((unit(slap(v, 1.05 * pitch)), 0, skin_), (unit(cut(k, t, 0.09, False, 1.35 * pitch, 180, 8000)), 0.001, 0.8 * fist), (unit(swell(c, w, w + 0.14, 0.004, 0.1, True, 400, 9000)), 0.004, 0.45 * cloth),
            (unit(cut(*BONES[v % 5], 0.05, False, 1.1 * pitch, 500, 7000)), 0.002, 0.5 * knock))
    return band(y, 170, 16000, 2)


DECKS = [(243767, 3.92), (540777, 12.94), (243767, 12.21), (540777, 10.93), (243767, 6.57), (717547, 0.04), (740122, 0.23), (540777, 13.10), (243767, 10.86), (515231, 0.50)]


def s_punch_heavy(v):
    """The board with a shoulder behind it: maple cracks low, the ribs under it give, the floor hears it. Four times as long as a jab."""
    wood, ribs, sub, coat, pitch, late = [(1.0, 0.8, 0.8, 0.3, 0.72, 4), (0.5, 1.1, 0.6, 0.6, 0.8, 0), (1.1, 0.5, 1.0, 0.0, 0.62, 8), (0.7, 1.0, 0.4, 0.8, 0.88, 2), (0.9, 1.2, 0.9, 0.2, 0.66, 12),
                                          (1.2, 0.6, 0.6, 0.5, 0.78, 0), (0.4, 1.3, 1.0, 0.4, 0.7, 5), (1.0, 0.9, 0.5, 0.7, 0.92, 10), (0.8, 0.7, 1.1, 0.0, 0.58, 3), (0.6, 1.1, 0.8, 0.9, 0.84, 7)][v]
    y = mix((tilt(unit(cut(*DECKS[v], 0.2, False, pitch, 110, 5000)), 900, 2, -4), 0, 1.5 * wood), (unit(tilt(cut(*HEFT[(v * 3) % 8], 0.34, False, 0.95 * pitch + 0.25, 80, 2200), 200, -5, 0)), late / 1000, ribs),
            (sub_drop(0.24, 165 * pitch + 60, 62), 0, 0.75 * sub), (unit(cut(*DEEP[(v * 3 + 2) % 11], 0.3, False, pitch, 60, 2600)), 0.002, 0.6), (jacket(v, 0.35), 0.03, 0.5 * coat), (unit(cut(*BONES[(v + 2) % 5], 0.08, False, 0.8, 250, 5000)), 0.004, [0.5, 0, 0.3, 0, 0.6][v % 5]))
    return np.tanh(1.7 * unit(band(y, 45, 16000, 2)))


def s_punch_arm(v):
    """The chrome arm: steel first and short, the man behind it, and the motor lets go afterwards. It lands on the frame, not after a wind-up."""
    k, t = PLATES[(v * 2 + 3) % 9]
    return mix((tilt(unit(cut(k, t, 0.26, False, 0.85 + 0.05 * (v % 5), 180, 8000)), 1500, 1, -2), 0, 1.0), (anvil(v, 0.22, [0.8, 0.62, 0.95, 0.7][v % 4]), 0, 0.18), (unit(cut(*HEFT[(v + 3) % 8], 0.3, False, 0.95, 60, 1500)), 0.002, 0.8), (sub_drop(0.2, 150, 55), 0, 0.5),
               (servo(0.14, 1250 - 60 * v, 380), 0.07 + 0.01 * (v % 3), 0.16))


def s_hit(v):
    return mix((slap(v + 2, 0.8), 0, 0.2), (cut(348243, 0.02, 0.2, False, 1.0 + 0.05 * v, 50, 6000), 0, 0.9), (thud(v + 1, 1.1), 0, 0.8), (jacket(v + 1, 0.2), 0.01, 0.3))


def s_bash(v):
    """A deck swung into something: air, wood, body."""
    return mix((air(v + 1, 1.0), 0, 0.3), (pop(v, 0.2, 0.75), 0.1, 1.0), (touchdown(v, 0.24, 0.8), 0.102, 0.6), (thud(v, 0.9), 0.1, 1.0), (slap(v, 0.75), 0.1, 0.12))


def s_board_clang(v):
    """The parry: his swing dies on steel. Bright, hard, and it rings for half a second; a short knock under it and no body, because nobody is hit."""
    k, t = [(772619, 0.03), (533271, 2.92), (772619, 1.93), (243766, 0.37), (772619, 3.67), (734237, 0.01), (772619, 5.75), (243766, 2.14), (533271, 2.92)][v]
    ring = tilt(unit(cut(k, t, 0.7, False, [1.0, 1.1, 0.9, 1.2, 1.12, 1.25, 0.95, 1.05, 0.85][v], 500, 12000)), 2500, 0, 3)
    return mix((ring, 0, 1.0), (unit(anvil(v, 0.45, [1.0, 0.85, 1.15, 0.92][v % 4])), 0, 0.55), (unit(cut(243766, LOCKS[v % 7], 0.12, False, 0.8, 120, 3000)), 0, 0.5), (sub_drop(0.09, 210, 110), 0, 0.35))


MESH = [(189220, 2.37), (571421, 1.04), (189220, 6.23), (189224, 2.51), (571421, 2.19), (189220, 7.79)]
FRAME = [(494823, 0.45, 0.8), (345070, 3.17, 0.6), (494823, 0.45, 0.68), (448919, 2.06, 0.5), (494823, 0.45, 0.9), (345070, 3.17, 0.5)]


def s_shield_clang(v):
    """A riot shield of wire mesh in a steel frame: the frame knocks once, the mesh shivers on. No thud in it: that is what a body sounds like."""
    k, t = MESH[[0, 1, 2, 3, 4, 5, 1, 0, 3][v]]
    j, u, slow = FRAME[[0, 1, 2, 3, 4, 5, 3, 5, 0][v]]
    slow *= [1, 1, 1, 1, 1, 1, 1.35, 0.8, 1.3][v]
    mesh = unit(swell(k, t, t + 0.55, 0.003, [0.35, 0.2, 0.45, 0.12, 0.3, 0.5, 0.15, 0.25, 0.4][v], False, 400, 9000))
    return mix((tilt(unit(cut(j, u, 0.35, False, slow, 250, 8000)), 1500, 3, -3), 0, 1.0), (anvil(v, 0.25, 0.6), 0, 0.35),
               (np.interp(np.arange(0, len(mesh) - 1, 0.8), np.arange(len(mesh)), mesh), 0.004, [0.9, 0.6, 1.0, 0.3, 0.8, 0.5, 1.0, 0.4, 0.7][v]), (tilt(mesh, 2500, 2, -8), 0.09 + 0.012 * v, [0.4, 0, 0.5, 0.2, 0, 0.6, 0.3, 0.5, 0][v]))


def s_body_wall(v):
    return mix((cut(*[(369075, 0.03), (369109, 0.03), (369114, 0.01), (369078, 0.05)][v % 4], 0.6, False, 0.85, 35, 6000), 0, 1.0), (fall(v, 0.45), 0.004, 0.8),
               (thud(v, 0.75), 0, 0.9), (slap(v, 0.7), 0.002, 0.25), (jacket(v, 0.4), 0.03, 0.4), (fall(v + 1, 0.4, 1.1), 0.3, 0.4),
               (cut(48980, 0.56, 0.12, False, 1.8, 600, 7000), 0.05, 0.08))


def s_body_container(v):
    """A body thrown into sheet steel: the panel booms and rings, a loose part rattles after it, and under it all there is a man."""
    k, t = [(267486, 0.01), (33923, 0.01), (267486, 0.01), (33925, 0.01)][v % 4]
    return mix((cut(k, t, 1.0, False, 0.62 + 0.05 * v, 70, 9000), 0, 1.0), (cut(369082, 0.09, 1.3, False, 0.62 + 0.05 * v, 35, 5000), 0, 0.9),
               (cut(400866, [1.72, 3.5, 5.26, 7.12][v % 4], 0.6, False, 0.75, 70, 7000), 0, 0.7), (pipe(v, 0.8, 0.75 + 0.06 * v), 0, 0.5),
               (cut([164574, 164578, 164581, 33926][v % 4], [0.06, 0.07, 0.10, 0.01][v % 4], 0.4, False, 0.9, 250, 9000), 0.16 + 0.03 * v, 0.35),
               (anvil(v, 0.5, 0.62), 0, 0.55), (cut(164573, 0.18, 0.7, False, 0.6, 200, 9000), 0, 0.6), (fall(v, 0.45), 0, 0.3), (thud(v, 0.7), 0, 0.35))


def s_iron_body(v):
    """A pipe across a man: the steel is choked by coat and ribs and only says what it is made of."""
    k, t = PLATES[(v * 4 + 1) % 9]
    return mix((unit(cut(*HEFT[(v * 3 + 1) % 8], 0.3, False, 1.0, 60, 2000)), 0, 1.0), (tilt(unit(cut(k, t, 0.09, False, 0.9 + 0.05 * (v % 4), 250, 5000)), 900, 1, -5), 0, 0.7), (unit(slap(v, 0.85)), 0.001, 0.35), (sub_drop(0.16, 170, 62), 0, 0.5), (jacket(v, 0.25), 0.02, 0.3))


def s_ko(v):
    """The blow that ends it, and nothing else in the game sounds like it: a crunch, a steel door slowed to a third that tolls under it, the floor falling away for a second, and then he is down."""
    k, t = [(340539, 0.09), (364686, 1.34), (208695, 0.14), (364686, 2.66), (340539, 0.09), (772619, 3.67), (364686, 1.34), (208695, 0.14), (772619, 0.03)][v]
    toll = tilt(unit(cut(k, t, 1.1, False, [0.3, 0.36, 0.33, 0.3, 0.38, 0.27, 0.32, 0.4, 0.29][v], 70, 1800)), 400, 0, -4)
    toll = toll * env(len(toll), 0.004, 0.33)
    down = unit(cut(*[(417994, 0.42), (266346, 21.07), (172413, 1.59), (128103, 4.37), (266346, 7.32), (417994, 0.70), (128103, 18.82), (266346, 27.74), (504626, 0.90)][v], 0.4, False, 0.85, 40, 5000))
    n = secs(1.1)
    fall_away = np.tanh(tone(glide(128 - 5 * v, 33, n, 0.5), n) * env(n, 0.003, 0.3) * 2.2)
    y = mix((unit(cut(*BONES[v % 5], 0.16, False, 0.62, 180, 6000)), 0, 0.8), (unit(cut(*DECKS[(v + 4) % 10], 0.2, False, 0.6, 120, 4000)), 0, 0.9), (unit(cut(*HEFT[v % 8], 0.4, False, 0.7, 45, 1800)), 0.002, 1.0),
            (fall_away, 0, 0.6), (toll, 0.004, 0.95), (down, 0.42 + 0.03 * ((v * 4) % 9), 0.6))
    return np.tanh(1.4 * unit(y))


# Every heavy hit is three layers over what makes it its own: id -> (low punch, board wood, cloth or bone).
THREE = {"punch_heavy": (0.35, 0.3, 0.4), "punch_arm": (0.45, 0.35, 0.3), "body_wall": (0.4, 0.45, 0.45), "body_container": (0.35, 0.3, 0.4),
         "bash": (0.55, 0.9, 0.35), "hit": (0.6, 0.45, 0.55), "armor_hit": (0.3, 0.3, 0.35), "force_hit": (0.3, 0.25, 0.3), "heavy_fall": (0.5, 0.3, 0.45), "ko": (0.25, 0.2, 0.3)}


def three(x, sid, v):
    low, wood, soft = THREE[sid]
    punch = mix((sub_drop(0.16 + 0.012 * (v % 4), 150 + 9 * (v % 5), 52 + 3 * (v % 3)), 0, 0.8), (unit(cut(586841, KICKS[(v + 1) % 6], 0.16, False, 0.85 + 0.04 * (v % 4), 45, 420)), 0.001, 1.0))
    maple = tilt(unit(cut(*DECKS[(v * 3 + 1) % 10], 0.11, False, 0.78 + 0.05 * (v % 5), 140, 3200)), 1400, 2, -6)
    if v % 2:
        other = unit(cut(*BONES[(v // 2) % 5], 0.09, False, 0.8 + 0.06 * (v % 3), 250, 2200))
    else:
        c, w = CLOTH[(v // 2) % len(CLOTH)]
        other = unit(swell(c, w, w + 0.18, 0.004, 0.12, True, 200, 2000))
    y = mix((unit(x), 0, 1.0), (punch, 0, low), (maple, 0.002 + 0.002 * (v % 3), wood), (other, 0.008, soft))
    return np.tanh(1.3 * unit(y))


# ---- city, weapons, weather, crowd

def s_board_wood(v):
    """The deck across somebody: seven plies of maple on cloth. Its steel is not in it."""
    k, t = [(243767, 3.92), (740122, 0.23), (243767, 12.21), (540777, 12.94), (243767, 6.57), (740122, 0.67), (540777, 10.93), (243767, 10.86), (540777, 13.10), (740122, 0.50)][v % 10]
    return mix((tilt(unit(cut(k, t, 0.13, False, 0.95 + 0.03 * v, 120, 5000)), 1800, 1, -7), 0, 1.0), (unit(cut(*DEEP[(v * 4 + 1) % 11], 0.18, False, 1.1, 50, 2500)), 0.002, 0.45))


def s_fall_body(v):
    """A man meets the road: chest or hip, all of his weight, his jacket with it."""
    k, t, pitch = [(417994, 0.42, 1.0), (172413, 4.72, 1.0), (417994, 0.26, 1.1), (417994, 0.42, 0.85), (172413, 4.72, 0.85), (417994, 0.70, 0.95)][v % 6]
    return mix((unit(cut(k, t, 0.4, False, pitch, 35, 8000)), 0, 1.0), (unit(cut(586841, KICKS[v % 6], 0.35, False, 0.75, 35, 2500)), 0.002, 0.7),
               (skin(v, 0.1, 0.7), 0.004, 0.3), (unit(swell(481863, 0.3 + 0.35 * v, 0.6 + 0.35 * v, 0.01, 0.2, True, 200, 7000)), 0.03, 0.25))


def s_fall_hands(v):
    """Both palms, one after the other, on wet concrete: skin, a little water, grit."""
    wet = unit(cut(249930, [0.30, 0.66, 1.35, 1.60, 2.06, 2.40][v % 6], 0.16, False, 1.1, 300, 6000))
    return mix((skin(v, 0.12, 0.85), 0, 1.0), (skin(v + 2, 0.12, 0.92), 0.05 + 0.008 * v, 0.7), (wet, 0.003, 0.35), (unit(swell(481863, 0.3 + 0.3 * v, 0.55 + 0.3 * v, 0.02, 0.2, True, 300, 8000)), 0.04, 0.3))


def s_fall_drag(v):
    """Denim and leather sliding to a stop on gritty concrete: one long rub that dies away, nothing in it that knocks."""
    a = 0.2 + 0.35 * v
    rub = even_out(band(src(481863, a, a + 1.1), 200, 8000, 2), 2.0)
    grit = even_out(band(src(535762, 4.45, 5.3), 500, 9000, 2), 2.0)
    n = min(len(rub), secs(1.0))
    shape = np.minimum(1.0, np.arange(n) / secs(0.05)) * (1 - np.arange(n) / n) ** (0.9 + 0.2 * (v % 3))
    return mix((unit(rub[:n]) * shape, 0, 1.0), (unit(grit) * np.linspace(1, 0, len(grit)), 0, 0.45))


def s_fall_knees(v):
    """Bone on stone, left and right."""
    k, t = [(504626, 0.41), (504626, 0.57), (447922, 0.01), (172413, 12.94), (504626, 1.15)][v % 5]
    return mix((unit(cut(k, t, 0.16, False, 1.05, 70, 7000)), 0, 1.0), (unit(cut(504626, [0.57, 0.41][v % 2], 0.15, False, 1.15, 90, 7000)), 0.07 + 0.01 * v, 0.7), (unit(cut(586841, KICKS[v % 6], 0.15, False, 1.1, 50, 2000)), 0, 0.4))


def s_board_drop(v):
    """A loose board comes down on concrete: deck, then trucks and wheels."""
    k, t, length = [(717547, 0.04, 0.5), (515231, 0.50, 0.6), (262081, 0.33, 0.4), (740122, 0.23, 0.55), (717547, 1.19, 0.4), (262081, 1.17, 0.45)][v % 6]
    return unit(cut(k, t, length, False, 0.96 + 0.02 * v, 90, 11000))


PLATES = [(364686, 1.34), (208695, 0.14), (772619, 0.03), (340539, 0.09), (364686, 2.66), (772619, 3.67), (533271, 2.92), (371353, 0.20), (772619, 5.75)]


def s_armor_hit(v):
    """A blow on a man in plate: the steel takes it short and hard, the chest behind it goes on. Low, damped, no shimmer: that belongs to the shields."""
    k, t = PLATES[v % 9]
    steel = tilt(cut(k, t, 0.24, False, 0.75 + 0.03 * (v % 4), 140, 6000), 900, 2, -3)
    return mix((body_blow(v + 2, 0.9), 0, 1.0), (sub_drop(0.32, 150 - 3 * v, 50), 0, 0.5), (tilt(unit(steel), 900, 0, -5), 0.012 + 0.004 * (v % 4), 0.45))


def s_armor_guard(v):
    """He has his arms up: the blow slides off forged steel. High, short, choked by the arm behind it."""
    k, t = PLATES[(v * 4 + 2) % 9]
    return mix((tilt(unit(cut(k, t, 0.12, False, 1.0 + 0.04 * (v % 5), 300, 9000)), 2500, 2, -4), 0, 1.0), (unit(cut(*PLATES[(v + 5) % 9], 0.3, False, 0.8, 200, 5000)), 0.006, 0.45),
               (scrape(655371, BITES[v % 7], 0.14, 1.2, 900), 0.02, 0.45))


def s_force_hit(v):
    """The throne's shield is no steel: the blow sinks into it, the air spits, and it throws the blow back."""
    n = secs(0.45)
    return mix((unit(cut(*DEEP[v % 11], 0.22, False, 0.85, 70, 1800)), 0, 0.9), (sub_drop(0.22, 170, 65), 0, 0.5), (unit(zap(v, 0.3, 0.7)), 0.004, 0.65), (unit(zap(v + 3, 0.2, 1.1)), 0.05 + 0.01 * (v % 4), 0.35),
               (np.tanh(4 * tone(glide(95 + 6 * v, 60, n), n) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * (43 + 3 * v) * tline(n)))) * env(n, 0.01, 0.13)), 0.01, 0.55))


def s_coupling_blast(v):
    """A power coupling goes up: the arc snaps, glass bursts, and then the charge itself, low, with a different tail each time."""
    k, t = [(212678, 0.01), (198351, 4.52), (186929, 0.02), (198351, 5.97), (212678, 0.01)][v % 5]
    n = secs(0.9)
    chest = np.tanh(tone(glide(150 - 9 * v, 48, n, 0.6), n) * env(n, 0.003, 0.22) * 2.5)
    fizz = np.concatenate([zap(v + i, 0.16 + 0.05 * ((v + i) % 3), 0.8 + 0.12 * i) for i in range(3)])
    return mix((unit(zap(v, 0.1, 0.6)), 0, 0.8), (unit(cut(k, t, 0.9, False, 0.62 + 0.07 * v, 60, 6000)), 0.02, 1.0), (chest, 0.02, 0.7), (unit(cut(*PLATES[(v * 2) % 9], 0.5, False, 0.55, 120, 4000)), 0.03, 0.5),
               (unit(fizz) * np.linspace(1, 0, len(fizz)), 0.16, 0.4))


def s_heavy_fall(v):
    """Somebody big comes down on the street: a body and what he wears, no board anywhere near it."""
    k, t = HEFT[(v + 2) % 8]
    return mix((unit(tilt(cut(k, t, 0.45, False, 0.85, 50, 5000), 150, -4, 0)), 0, 1.0), (unit(cut(*PLATES[(v * 2 + 1) % 9], 0.2, False, 0.8, 200, 5000)), 0.02, 0.25), (jacket(v, 0.4), 0.02, 0.4), (skin(v, 0.1, 0.7), 0.001, 0.4),
               (unit(cut(*HEFT[(v + 5) % 8], 0.3, False, 1.0, 60, 4000)), 0.17 + 0.02 * (v % 3), 0.35))


def s_gunshot(v):
    k, t = [(427592, 0.115), (427598, 0.03), (368805, 0.065), (368805, 0.925)][v % 4]
    length = [0.9, 0.75, 0.7, 1.4][v % 4]
    return mix((cut(k, t, length, False, 1.0, 40, 12000), 0, 1.0), (thump(150, 45, 0.05), 0, 0.5), (cut(48980, 0.56, 0.2, False, 1.4, 200, 5000), 0.05, 0.08))


def s_explosion(v):
    """Crack, chest, tail. The chest is what was missing: half a second of real cannon and a falling sub, heard on small speakers by its overtones."""
    k, t = [(212678, 0.01), (198351, 4.52), (212678, 0.01), (198351, 5.97)][v % 4]
    n = secs(0.9)
    sub = tone(glide(88 - 5 * v, 34, n, 0.6), n) * env(n, 0.004, 0.26)
    chest = np.tanh(sub * 2.6) + 0.35 * np.tanh(3 * tone(glide(176 - 10 * v, 70, n, 0.6), n) * env(n, 0.004, 0.16))
    cannon = cut(186929, 0.02, 1.5, False, 0.8 + 0.05 * v, 35, 2500)
    y = mix((cut(k, t, 0.35, False, [0.8, 0.9, 0.7, 1.0][v % 4], 60, 12000), 0, 1.0), (sample("scifi", "explosionCrunch_%03d" % v), 0, 0.9), (chest, 0.004, 0.7),
            (cannon, 0.004, 1.0), (burst(1.3, 130, 900, 0.36, 0.004), 0.004, 1.6), (burst(0.9, 1200, 6000, 0.24, 0.03), 0.06, 0.35))
    return np.tanh(dip(y, 260, 2.4, 6) * 0.9)


# ---- things that break: the crack, the body of the thing, the bits that come down after it

CRACKS = [(183450, 0.10), (183453, 0.05), (109359, 0.32), (351422, 1.69), (183451, 0.98), (368621, 2.45)]
BOARDS = [(349271, 0.60), (349267, 0.48), (349273, 0.43), (349265, 0.35), (349272, 0.35), (349264, 0.41)]


def s_break_wood(v):
    """Bench, crate, pallet: it splits, then the boards land."""
    k, t = CRACKS[v % 6]
    b, u = BOARDS[v % 6]
    c, w = BOARDS[(v + 3) % 6]
    return mix((cut(k, t, 0.35, False, 0.85 + 0.03 * v, 120, 11000), 0, 1.0), (cut(*CRACKS[(v + 2) % 6], 0.25, False, 1.1, 300, 10000), 0.035, 0.6), (cut(*CRACKS[(v + 4) % 6], 0.25, False, 0.95, 300, 10000), 0.085, 0.5),
               (cut(b, u, 0.8, False, 0.9, 60, 9000), 0.02, 0.9), (cut(c, w, 0.7, False, 1.15, 120, 9000), 0.24 + 0.02 * v, 0.4), (thud(v, 1.1), 0, 0.5))


def s_break_metal(v):
    """Bin, barrier, street furniture: sheet metal takes the blow, rings, and drops. No glass in any of these takes."""
    k, t = [(267486, 0.01), (33923, 0.01), (164573, 0.18), (33925, 0.01), (164579, 0.18)][v % 5]
    k2, t2 = [(164574, 0.06), (164578, 0.07), (267486, 0.01), (164581, 0.10), (33926, 0.01)][v % 5]
    k3, t3 = [(164578, 0.07), (267486, 0.01), (164581, 0.10), (164574, 0.06), (267486, 0.01)][v % 5]
    return mix((cut(k, t, 0.9, False, 0.7 + 0.03 * v, 90, 9000), 0, 1.0), (cut(400866, [1.72, 3.5, 5.26, 7.12, 1.72][v % 5], 0.5, False, 0.9, 70, 7000), 0, 0.8),
               (pipe(v, 0.7, 0.8 + 0.07 * v), 0, 0.4), (cut(k2, t2, 0.5, False, 0.85, 200, 9000), 0.19 + 0.02 * v, 0.5),
               (cut(k3, t3, 0.4, False, 1.05, 300, 9000), 0.34 + 0.03 * v, 0.28), (thud(v, 1.0), 0, 0.35))


def s_break_plastic(v):
    """Cone, bin, crate: a hollow tub goes bonk, its skin buckles and crackles, and it hops away. Cracks alone were taken for wood."""
    skin = [swell(391500, 4.56, 4.98, 0.003, 0.2, False, 500, 11000), swell(378295, 0.15, 0.6, 0.003, 0.2, False, 500, 11000), swell(390175, 0.55, 1.0, 0.003, 0.2, False, 500, 11000),
            swell(391500, 6.76, 7.2, 0.003, 0.2, False, 500, 11000), swell(274117, 0.62, 1.05, 0.003, 0.2, False, 500, 11000)][v % 5]
    def tub(pitch):
        return dip(tilt(cut(427390, 0.18, 0.25, False, pitch, 80, 6000), 260, -12, 4), 520, 1.0, 6)
    base = 1.7 + 0.16 * v
    return mix((tub(base), 0, 1.0), (skin, 0.004, 0.75), (tub(base * 1.12), 0.15 + 0.015 * v, 0.55), (tub(base * 1.2), 0.27 + 0.02 * v, 0.3), (tub(base * 1.25), 0.36 + 0.025 * v, 0.16))


def s_break_glass(v):
    """A whole pane or a sign, not a bottle: it goes, then it rains down."""
    k, t, length = [(389793, 0.78, 1.1), (177959, 0.23, 1.6), (389804, 0.31, 1.0), (321143, 0.03, 1.5), (378321, 1.57, 1.6)][v % 5]
    k2, t2, l2 = GLASS[(v + 3) % 5]
    return mix((cut(k, t, length, False, 0.92, 150, 13000), 0, 1.0), (cut(k2, t2, l2, False, 0.8, 300, 12000), 0.05, 0.5), (cut(48980, 0.04, 0.25, False, 1.3, 80, 4000), 0, 0.3), (thud(v, 1.1), 0, 0.4))


GLASS = [(389804, 0.31, 0.6), (389793, 0.78, 0.6), (401619, 0.07, 0.9), (378321, 1.57, 1.4), (245410, 0.02, 1.2)]


def s_glass(v):
    k, t, length = GLASS[v % 5]
    k2, t2, l2 = GLASS[(v + 2) % 5]
    return mix((cut(k, t, length, False, 1.0, 200, 13000), 0, 1.0), (cut(k2, t2, l2, False, 0.9, 400, 12000), 0.03, 0.35), (thud(v, 1.4), 0, 0.25))


def s_thunder(v):
    """Far off and rolling: the crack is gone, because next to a skateboard it turns into an explosion."""
    k, a, b = [(394070, 1.3, 4.6), (432163, 1.6, 7.5), (427417, 3.2, 9.5), (414064, 1.8, 7.8)][v % 4]
    return swell(k, a, b, 0.9, 2.0, True, 30, 700)


def s_car_pass(v):
    k, mid = [(233470, 9.2), (233465, 4.0), (233471, 6.4), (233472, 6.2), (233472, 18.4)][v % 5]
    y = swell(k, mid - 1.1, mid + 1.5, 0.7, 1.1, False, 60, 9000)
    spray = swell(396489, 2.0 + v, 4.6 + v, 0.9, 1.3, False, 1500, 10000)  # wet road
    return mix((y, 0, 1.0), (spray, 0, 0.3))


def s_horn(v):
    """Two-tone horn. Two blind rounds preferred this over the recordings."""
    dur = [0.6, 0.28, 0.42][v % 3]
    y = synth(370, dur, 2600, 0.012, 0.05, 0.003) + synth(466, dur, 2600, 0.012, 0.05, 0.003)
    return band(np.tanh(unit(y) * 2.5), 250, 4500)


def s_siren_blip(v):
    a, b = [(10.13, 10.62), (11.24, 11.78), (13.05, 13.6)][v % 3]
    return swell(159743, a, b, 0.004, 0.08, False, 250, 6000)


def s_spray(v):
    a = [10.95, 12.0, 19.2, 20.5][v % 4]
    n = 0.32 + 0.06 * v
    return mix((swell(265579, a, a + n, 0.012, 0.06, False, 900, 13000), 0.02, 1.0), (cut(390334, [10.9, 12.05, 12.62, 13.1][v % 4], 0.12, True, 1.0, 400), 0, 0.2))


def crowd_of(parts, hi=8000):
    """Small outdoor crowd: takes layered at different pitch and distance."""
    out = []
    for k, a, b, at, gain, pitch in parts:
        x = swell(k, a, b, 0.05, min(0.6, (b - a) * 0.5), True, 140, hi)
        out.append((np.interp(np.arange(0, len(x) - 1, pitch), np.arange(len(x)), x), at, gain))
    return mix(*out)


def s_crowd_gasp(v):
    a, b = [(0.8, 1.95), (3.25, 4.5), (5.85, 6.95)][v % 3]
    return crowd_of([(324895, a, b, 0, 1.0, [1.0, 0.92, 1.07][v % 3]), (333412, 0.1, 1.7, 0.04, 0.6, 1.0 + 0.05 * v),
                     ([171942, 232472, 414213][v % 3], 0.0, 1.2, 0.08, 0.3, 1.0)])


def s_crowd_whoa(v):
    """Light, surprised voices at their own pitch: slowed down they turn into a beast."""
    a, b = [(0.8, 2.6), (6.2, 8.0), (0.8, 2.6)][v % 3]
    c, d = [(0.4, 2.0), (2.55, 4.3), (2.55, 4.0)][v % 3]
    return tilt(crowd_of([(397317, c, d, 0, 1.0, [0.97, 1.0, 1.04][v % 3]), (333412, 0.1, 1.9, 0.04, 0.8, 1.05), (324890, a, b, 0.05, 0.25, 1.25)]), 350, -9, 0)


def s_crowd_cheer(v):
    a = [5.4, 8.6, 11.5][v % 3]
    c, d = [(0.2, 1.6), (0.2, 1.7), (0.25, 1.5)][v % 3]
    return crowd_of([(397434, a, a + 2.6, 0, 0.5, 1.0), (403057, c, d, 0.02, 0.8, [1.0, 0.93, 1.06][v % 3]), (267247, [0.3, 5.2, 2.0][v % 3], [2.6, 7.6, 4.2][v % 3], 0.05, 0.6, 1.0)])


def s_crowd_boo(v):
    a = [0.0, 0.05, 0.1][v % 3]
    return tilt(crowd_of([(333393, a, 2.0, 0, 1.0, [1.08, 1.15, 1.02][v % 3]), (333391, [0.1, 1.2, 2.6][v % 3], [2.0, 3.0, 4.4][v % 3], 0.05, 0.5, 1.1)]), 350, -9, 0)


def clap(colour):
    """Two palms: a short burst with a hollow in the middle of it."""
    x = band(noise(secs(0.04)), 700, 3800, 2)
    return unit(dip(x, colour, 0.9, 9)) * env(len(x), 0.0006, 0.006)


def s_crowd_claps(v):
    """Some twenty people clapping, each at a pace of their own, swelling and thinning out."""
    dur = 1.5 + 0.15 * v
    y = np.zeros(secs(dur + 0.1))
    for _ in range(16 + 2 * v):
        at, pace, gain, colour = rng.uniform(0, 0.35), rng.uniform(3.4, 5.6), rng.uniform(0.3, 1.0), rng.uniform(900, 1900)
        while at < dur - 0.05:
            wrap_add(y, clap(colour * rng.uniform(0.93, 1.07)), secs(at), gain * min(1.0, (dur - at) / (0.5 * dur)))
            at += rng.uniform(0.9, 1.12) / pace
    return y


def whistle(low, high, dur, wobble):
    n = secs(dur)
    k = np.linspace(0, 1, n)
    f = (low + (high - low) * np.sin(np.pi * np.clip(k * wobble, 0, 1) / 2)) * (1 + 0.012 * np.sin(2 * np.pi * 6.5 * tline(n)))
    breath = unit(band(noise(n), low, high * 1.2, 2))
    return (tone(f, n) + 0.12 * breath) * np.minimum(1.0, k / 0.1) * np.minimum(1.0, (1 - k) / 0.25)


def s_crowd_whistle(v):
    """One or two in the back: fingers in the mouth, up, or up and down again."""
    first = whistle(1350 + 70 * v, 2050 + 60 * v, 0.3 + 0.04 * (v % 3), 1.0 + v % 2)
    parts = [(first, 0, 1.0)]
    if v % 2:
        parts.append((whistle(1900 - 40 * v, 1300 + 30 * v, 0.4, 1.0), 0.36, 0.7))
    if v % 3 == 0:
        parts.append((whistle(1200, 1750 + 50 * v, 0.5, 1.4), 0.22, 0.45))
    return mix(*parts)


# ---- money, real coins under the tuned notes

def coins(v):
    k, t = [(400112, 0.09), (423337, 0.08), (349277, 0.10), (400113, 0.32), (393911, 0.04)][v % 5]
    return cut(k, t, 0.35 if k != 393911 else 0.22, True, 1.0, 500, 12000)


def s_coin_shot(v):
    """The blaster: a slug of air, a mechanism, a coin that leaves singing. Air gives it the punch it lacked."""
    k, t = [(131304, 0.22), (535621, 1.0), (535621, 4.18), (131304, 0.53), (535621, 7.18), (535621, 17.43), (535621, 11.62), (535621, 14.55), (535621, 19.39)][v]
    air_, sub, thump_, ring_, pitch = [(1.0, 0.6, 0.4, 0.4, 0.8), (0.8, 0.0, 0.9, 0.7, 0.7), (1.0, 0.7, 0.0, 0.3, 0.95), (0.7, 0.3, 0.8, 0.6, 1.0), (1.0, 0.0, 0.5, 0.35, 0.62), (0.6, 0.7, 0.5, 0.8, 0.88), (1.0, 0.4, 0.8, 0.25, 0.75), (0.9, 0.0, 0.3, 0.9, 1.05), (0.7, 0.6, 1.0, 0.5, 0.68)][v]
    ring = unit(cut(709261, 0.07, 0.35, False, 0.78 + 0.05 * v, 1500, 12000))
    return mix((unit(cut(k, t, 0.2, False, pitch, 90, 8000)), 0, air_), (sub_drop(0.16, 230 * pitch, 80 * pitch), 0, sub), (unit(cut(259542, [0.17, 2.74, 3.99, 5.17][v % 4], 0.12, False, 1.5 * pitch, 80, 3000)), 0, thump_), (ring, 0.012 + 0.006 * (v % 3), 0.3 * ring_), (unit(cut(*DEEP[(v * 4 + 2) % 11], 0.16, False, 1.05 * pitch, 60, 1800)), 0, 0.7))


# (2 to 5 kHz snap, low knock, lift of that band): what gets a blow or a shot past the band playing over it
CRACK = {"punch_light": (1.1, 0.25, 6.0), "punch_heavy": (1.3, 0.7, 7.0), "punch_arm": (1.0, 0.6, 5.0), "ko": (1.3, 0.8, 7.0),
         "coin_shot": (1.0, 0.6, 5.0), "coin_hit": (0.7, 0.4, 3.0)}


def crack(x, sid):
    snap, knock, lift = CRACK[sid]
    ping = unit(modes([3100, 4300], [0.035, 0.022], [1.0, 0.6], secs(0.12))) if sid == "coin_shot" else np.zeros(1)
    return mix((unit(dip(np.concatenate((x, np.zeros(secs(0.02)))), 3200, 1.3, lift)), 0, 1.0), (burst(0.045, 2000, 5000, 0.011, 0.0002), 0, snap),
               (thump(165, 62, 0.032), 0, knock), (ping, 0.004, 0.45))


def s_coin_hit(v):
    """A coin at speed: it slaps into cloth, and only then it sings."""
    return mix((body_blow(v, 0.35), 0, 1.0), (unit(cut(435780, [0.4, 1.1, 1.9, 2.6, 3.3, 4.1, 4.8, 0.8][v % 8], 0.16, False, 0.85 + 0.06 * (v % 5), 1200, 12000)), 0.006, [0.3, 0.45, 0.15][v % 3]), (coin(3600.0 + 160 * v)[:secs(0.25)], 0.01, [0.12, 0.0, 0.08][v % 3]))


def s_money(v):
    low, high = [(2, 9), (9, 14), (-3, 2), (2, 14)][v]
    ring = [1.0, 0.75, 1.35, 0.9][v]
    return mix((coins(v), 0, 0.55), (coins(v + 3), 0.06, 0.45), (coins(v + 1), 0.13, 0.3),
               (pluck(note(low), 0.45 * ring, 0.14 * ring, 0.35), 0.09, 0.45), (pluck(note(high), 0.5 * ring, 0.18 * ring, 0.35), 0.16, 0.45))


# ---- music joins

def s_turn_hit(_v):
    """The downbeat when the music changes gear: kick, cymbal, a slammed door far below."""
    return mix((thump(110, 34, 0.2), 0, 1.2), (cymbal(1.8, 0.5), 0, 0.12), (cut(48980, 0.04, 0.7, False, 0.55, 40, 3000), 0, 0.5))


# ---- voices made for this game, not field recordings

def s_grunt(v):
    """Breath knocked out of a gang member (speech model takes, audio/src/own)."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(SRC / "own" / ("grunt_%d.flac" % (v + 1))), "-ac", "1", "-ar", str(SR), "-f", "f32le", "pipe:1"],
                         capture_output=True, check=True).stdout
    x = np.frombuffer(raw, dtype="<f4").astype(float)
    on = np.nonzero(np.abs(x) > 0.03 * np.max(np.abs(x)))[0]
    return band(x[on[0]:on[-1]], 90, 9000, 2)


def s_combo_lost(_v):
    """The run slips away: three notes down and a board rolling off."""
    parts = [(pluck(note(k), 0.45, 0.13, 0.4), i * 0.085, 0.7) for i, k in enumerate([-2, -6, -11])]
    return mix(*parts, (thump(95, 45, 0.12), 0.17, 0.6), (run_on(2, 0.7, 0.25), 0.1, 0.25))


# ---- radio and neon

def l_beam():
    """Sweeping laser: a hot hum with sizzle on top, moving enough to be followed by ear."""
    dur = 3.0
    n = secs(dur)
    t = tline(n)
    hum = sum(np.sin(2 * np.pi * periodic(f, dur) * t + 0.6 * np.sin(2 * np.pi * periodic(5, dur) * t)) * g for f, g in [(98, 1.0), (196, 0.6), (294, 0.35), (589, 0.2)])
    y = unit(hum) * (0.8 + 0.2 * lfo(n, 9)) + unit(band(noise(n), 2500, 7500, 2)) * np.clip(0.4 + 0.6 * lfo(n, 24), 0, None) * 0.3
    scatter(y, 40, lambda: burst(0.012, 1500, 7000, 0.002), 0.4)
    return y


def s_lock_on(_v):
    """You are being aimed at: three rising ticks and a held note."""
    parts = [(pluck(note(k), 0.12, 0.03, 0.5), i * 0.09, 0.7) for i, k in enumerate([-5, 0, 4])]
    return mix(*parts, (pluck(note(7), 0.4, 0.14, 0.5), 0.27, 0.8))


def squelch(dur, v):
    """The receiver's gate on an empty carrier: "kssh", hard edged and narrow, as a handheld radio does it."""
    n = secs(dur)
    hiss = unit(band(noise(n), 600, 3000 - 150 * v, 4))
    return np.tanh(2.2 * hiss) * np.minimum(1.0, tline(n) / 0.002) * np.minimum(1.0, (dur - tline(n)) / 0.008)


def s_comms_open(v):
    """Handset keyed: relay click and the gate opening."""
    return mix((burst(0.012, 700, 3200, 0.002, 0.0002), 0, 1.0), (squelch(0.09 + 0.012 * v, v), 0.008, 0.55),
               (tone(1180 + 90 * v, secs(0.035)) * np.hanning(secs(0.035)), 0.085, 0.18))


def l_comms_bed():
    """Carrier under a radio voice: band-limited hiss that breathes, a faint whistle, a crackle now and then."""
    n = secs(4.0)
    y = unit(band(noise(n), 500, 2200, 2)) * (1 + 0.4 * lfo(n, 3)) + 0.03 * np.sin(2 * np.pi * periodic(1610, 4.0) * tline(n))
    scatter(y, 26, lambda: burst(0.01, 800, 3200, 0.002), 0.7)
    return y


def s_comms_close(v):
    """She lets the key go: a tail of carrier, then the click."""
    return mix((squelch(0.13 + 0.02 * v, v), 0, 0.6), (burst(0.012, 600, 3000, 0.002, 0.0002), 0.135 + 0.02 * v, 0.8))


def zap(v, length=0.16, pitch=1.0):
    return cut(449013, [2.0, 6.5, 11.0, 15.5, 20.0, 24.5, 29.0, 33.5][v % 8], length, False, pitch, 250, 9000)


def s_grind_neon_start(v):
    """A tube of light takes the trucks: the lock of a rail, thinner, and a spit of current."""
    return mix((unit(cut(243766, LOCKS[(v + 2) % 7], 0.35, False, 1.1, 200, 12000)), 0, 0.8), (unit(zap(v, 0.3)), 0.01, 0.6), (scrape(655371, BITES[v % 7], 0.35, 1.15, 400), 0.03, 0.5))


def s_grind_neon_end(v):
    """The tube lets go: pop, a short glassy ring, the hum drops."""
    n = secs(0.5)
    return mix((pop(v + 2, 0.14, 1.1), 0, 0.7), (unit(cut(188200, [8.23, 2.40, 3.55, 9.88][v % 4], 0.6, False, 1.1, 600, 11000)), 0, 0.5), (tone(glide(240, 90, n), n) * env(n, 0.004, 0.12), 0, 0.3), (unit(zap(v + 3, 0.12)), 0.02, 0.3))


def s_grind_wood_start(v):
    """The deck itself comes down across the edge: a hollow slap, then wax and maple."""
    return mix((unit(cut(478164, [2.51, 3.01, 7.85, 8.31, 2.51][v % 5], 0.12, False, 0.75, 120, 7000)), 0, 0.5), (unit(cut(243767, [3.92, 12.21, 6.57, 10.86, 8.31][v % 5], 0.2, False, 0.85, 80, 5000)), 0, 1.0), (scrape(845524, 1.8 + 0.7 * v, 0.4, 0.95, 120, 8000), 0.03, 0.6))


def s_grind_wood_end(v):
    """The deck lets go of the edge."""
    return mix((pop(v, 0.15, 0.95), 0, 1.0), (scrape(845524, 5.0 + 0.4 * v, 0.2, 1.0, 150, 8000), 0, 0.45))


def s_grain_rail(v):
    """A quarter of a second of trucks on steel, and the rail that answers each of them. sfx.gd lays them end to end, a different one every time, as the metres go by."""
    k, t = [(655371, 0.70), (655371, 4.20), (655371, 7.10), (655371, 1.05), (655371, 7.55), (655371, 10.60), (655371, 5.45), (655371, 4.50), (655371, 12.15), (655371, 0.85)][v % 10]
    x = scrape(k, t, 0.18 + 0.035 * ((v * 3) % 5), 1.0 + 0.02 * v, 450, 13000)
    return dip(tilt(x, 1500, -3, 1), 3200, 1.0, -4)  # no ring of its own: laid end to end it was a peal of bells


def s_grind_spark(v):
    """He leans, the steel spits: a spray of bright crackles that thins out."""
    n = secs(0.16 + 0.03 * v)
    return mix((sparks(n, 900 - 90 * v, 3200) * env(n, 0.004, 0.05 + 0.01 * v), 0, 1.0), (scrape(655371, BITES[v % 7], 0.12, 1.5, 2500, 14000), 0, 0.35))


def s_grain_ledge(v):
    k, t = [(655372, 3.75), (655372, 4.05), (655372, 6.75), (655372, 11.8), (655372, 12.05), (478166, 1.0), (478166, 3.2), (478166, 5.0), (655372, 14.7), (478166, 6.2)][v % 10]
    return dip(scrape(k, t, 0.2 + 0.035 * ((v * 3) % 5), 0.9 + 0.02 * v, 130, 8000), 660, 1.3, -8)


def s_grain_wood(v):
    """From a real slide on the belly of the board: the scrape, and the deck it goes through."""
    x = scrape(845524, [1.6, 2.0, 2.45, 2.9, 3.3, 3.8, 4.6, 5.3][v % 8], 0.3, 0.95 + 0.02 * v, 150, 9000)
    return tilt(mix((x, 0, 1.0), (panel(v, x)[:len(x)], 0, 0.35)), 1200, 1, -3)


def s_grain_neon(v):
    return mix((scrape(655371, [0.70, 4.20, 7.10, 1.05, 7.55, 4.50, 0.85, 7.3][v % 8], 0.24, 1.2, 500, 11000), 0, 0.7), (unit(zap(v, 0.1 + 0.02 * (v % 3), 1.1)), 0.02 * (v % 4), 0.8))


def s_turn_rise(_v):
    """A breath in before the bar line, so a change of music is led into: a cymbal and a door slam, backwards."""
    n = secs(1.4)
    x = np.linspace(0, 1, n)
    slam = cut(48980, 0.04, 0.8, False, 0.6, 60, 2500)[::-1]
    y = unit(band(noise(n), 1200, 9000, 2)) * x ** 4 * 0.5 + tone(glide(70, 140, n), n) * x ** 3 * 0.5
    y[-len(slam):] += slam * 0.5
    return y * np.minimum(1.0, (1 - x) * 60)


# ---- loops

def even_out(y, most):
    """Wheels as a surface, not as a rattle: anything over `most` times the usual level is pulled back to it."""
    k = np.hanning(secs(0.006) | 1)
    pad = len(k)
    level = np.convolve(np.abs(np.concatenate((y[-pad:], y, y[:pad]))), k / np.sum(k), "same")[pad:-pad]
    top = most * np.median(level)
    return y * np.minimum(1.0, top / np.maximum(level, 1e-9))


def lane(y, most=2.0):
    """Wheels live at 150 to 1200 Hz: rain keeps the top, the music's lead keeps the middle."""
    return even_out(dip(tilt(y, 1100, 3, -9), 2600, 1.6, -4), most)


def l_roll_asphalt():
    """Coarse ground: the paving take without its joints, over a rougher ride."""
    rough = band(denoise(src(418542, 1.7, 5.2), 0.25), 90, 12000, 2)
    ride = band(denoise(src(348317, 1.0, 5.4), 0.25), 90, 12000, 2)
    y = unit(texture(roll_take(), 9.0, 0.5, 0.75)) * 0.7 + unit(texture(rough, 9.0, 0.35, 0.5)) * 0.4 + unit(texture(ride, 9.0, 0.5, 0.5)) * 0.4
    return lane(tilt(y, 200, -6, 0), 1.5)


def l_roll_tile():
    """Smooth plaza stone: the calm grains only, highs eased; the joints are played by distance in sfx.gd."""
    y = unit(texture(roll_take(), 9.0, 0.3, 0.97)) + 0.5 * unit(texture(denoise(src(154855, 5.8, 9.1), 0.2), 9.0, 0.3, 0.95))
    return lane(tilt(y, 200, -6, 0), 1.4)


def l_roll_concrete():
    smooth = band(denoise(src(154855, 5.8, 9.1), 0.2), 90, 12000, 2)
    ramp = band(denoise(src(243765, 7.0, 9.8), 0.2), 90, 12000, 2)
    return lane(tilt(unit(texture(smooth, 9.0, 0.5, 0.5)) * 0.8 + unit(texture(ramp, 9.0, 0.5, 0.5)) * 0.5 + unit(texture(roll_take(), 9.0, 0.4, 0.8)) * 0.4, 200, -6, 0), 1.6)


def l_roll_wood():
    """Indoor wooden floor and ramp take, plus the hollow answer of the panel."""
    x = band(np.concatenate((src(196702, 0.55, 3.3), src(196702, 12.2, 14.6))), 60, 9000, 2)
    dry = unit(texture(x, 9.0, 0.45, 0.6))
    ir = tilt(cut(196702, 5.08, 0.25, True, 0.8), 350, 6, -10)
    return tilt(dry * 0.6 + unit(convolve(dry, ir, True)) * 0.6, 140, -4, 0)


def l_roll_metal():
    """A board over a steel gutter."""
    x = band(src(238522, 1.25, 3.25), 110, 10000, 2)
    dry = unit(texture(x, 9.0, 0.3, 0.45))
    ring = unit(convolve(dry, pipe(1, 0.35, 1.2), True))
    return even_out(tilt(dry * 0.75 + ring * 0.35, 1500, 2, -7), 1.6)


def _wheel_spray():
    """Water thrown off the wheels, layered over any surface."""
    n = secs(9.0)
    y = unit(band(noise(n), 2200, 10000, 2)) * np.clip(1 + 0.55 * lfo(n, 14), 0, None) * 0.8
    y += unit(band(noise(n), 500, 1800, 2)) * np.clip(lfo(n, 6), 0, None) * 0.3
    scatter(y, 1500, lambda: modes([rng.uniform(2500, 8000)], [rng.uniform(0.001, 0.003)], [1.0], secs(0.012)), 1.1)
    return y




def l_roll_wet():
    """Fine spray off small fast wheels, with real puddle splash in the grain of it."""
    slosh = texture(band(src(249930, 0.5, 3.2), 1800, 12000, 2), 9.0, 0.3, 0.4)
    road = seamless(band(src(396489, 0.5, 11.0), 2500, 12000, 2), 9.0, 1.3)
    return unit(_wheel_spray()) * 0.8 + unit(slosh) * 0.25 + unit(road) * 0.12


def l_roll_spin():
    """Wheels spinning free in the air on their bearings."""
    x = np.concatenate((src(378357, 0.12, 0.75), src(378352, 0.05, 0.55), src(378356, 0.06, 0.45)))
    return even_out(unit(texture(band(denoise(x, 0.2), 350, 3200, 3), 5.0, 0.3, 0.8)), 1.5)


def l_slide():
    """Powerslide: urethane dragged sideways."""
    x = np.concatenate((src(105059, 0.08, 1.3), src(105069, 0.08, 0.26), src(105079, 0.58, 0.82)))
    return tilt(unit(texture(band(denoise(x, 0.25), 150, 9000, 2), 6.0, 0.3, 0.4)), 300, -5, 0)


def scrape_take():
    """Truck metal dragged on something gritty (metal on sandpaper) with the squeal taken down."""
    x = np.concatenate((src(391752, 0.7, 1.35), src(391752, 2.9, 3.6), src(391752, 5.2, 5.7)))
    return band(denoise(x, 0.2), 150, 8000, 2)


def steel(pitch, dur=8.0):
    """A hacksaw on steel slowed right down: the strokes turn into the surge of weight on the trucks."""
    x = band(src(391758, 2.6, 9.0), 150, 12000, 2)
    return seamless(np.interp(np.arange(0, len(x) - 1, pitch), np.arange(len(x)), x), dur, 1.5)


def drag(grain=0.5):
    return unit(texture(band(src(105059, 0.08, 1.3), 150, 7000, 2), 8.0, grain, 0.2))


def friction(lo, hi, rough, dur=11.0):
    """Metal or deck dragged over something: noise that catches and slips tens of times a second and swells slowly under his weight.
    Made with circular filters and whole cycles, so the end runs into the start and there is no point to hear."""
    n = secs(dur)
    x = band(noise(n), lo, hi, 2)
    stick = 1.0 + rough * np.clip(unit(band(noise(n), 18, 90, 2)) * 3.0, -1.0, 1.0)
    return unit(even_out(x * stick * (1.0 + 0.18 * lfo(n, 2.5)), 2.6))


def l_grind():
    """Steel on steel: a dry hiss with grit in it and a little of a real saw on a bar. Nothing that clangs."""
    n = secs(11.0)
    saw = np.resize(unit(even_out(steel(0.45, 7.0), 2.0)), n)
    saw = seamless(np.concatenate((saw, saw[:secs(1.5)])), 11.0, 1.5)
    x = friction(700, 7500, 0.65) * 0.8 + friction(250, 1600, 0.4) * 0.45 + unit(band(saw, 320, 6000, 2)) * 0.25
    return dip(dip(x, 1500, 1.0, 3), 3600, 1.6, -5)


def l_grind_ring():
    """The rail itself while he is on it. Its notes stand still whatever he does; how hard he leans is what makes it sing. Two rails a hair apart, so it breathes."""
    push = even_out(steel(0.62), 2.0)
    a, b = (unit(convolve(push * (0.65 + 0.35 * lfo(len(push), r)), rail_rings(1.6, f, 1.2), True)) for r, f in ((1.3, 1.0), (2.1, 1.013)))
    return a * 0.6 + b * 0.5


def l_grind_neon():
    """Hologram rail: a thin scrape over the hum of a tube."""
    slide = seamless(band(src(845524, 0.1, 7.7), 300, 9000, 2), 6.0, 1.4)
    tube = np.resize(seamless(band(src(871465, 3.0, 11.0), 80, 5000, 2), 6.0, 1.5), len(slide))
    return dip(unit(even_out(slide, 2.0)) * 0.5 + unit(even_out(tube, 3.0)) * 0.6, 3400, 1.6, -4)


def l_grind_ledge():
    """Concrete edge: lower and coarser than steel, grit cracking under the trucks, nothing that rings."""
    n = secs(11.0)
    grit = sparks(n, 140, 900)
    real = seamless(band(src(478166, 0.4, 7.1), 80, 8000, 2), 5.0, 1.5)
    x = friction(120, 2600, 0.9) * 0.9 + unit(band(grit, 700, 5000, 2)) * 0.7 + unit(even_out(np.resize(real, n), 3.0)) * 0.2
    return dip(dip(x, 420, 1.4, 3), 3200, 1.6, -5)


def l_grind_wood():
    """Boardslide: the deck itself on the edge. A dull, waxy drag, and the hollow of seven plies of maple answering it."""
    drg = friction(90, 1500, 0.55)
    deck = unit(convolve(drg, panel(1, np.concatenate((np.ones(1), np.zeros(secs(0.25))))), True))
    return dip(dip(drg * 0.65 + deck * 0.55, 230, 1.0, 5), 2500, 2.0, -6)


def stereo(left, right):
    return np.stack((left, right), axis=1)


def l_rain():
    """The far rain: a whole city of it, a different stretch in each ear, no single drop and nothing sharp."""
    def side(o):
        down = seamless(band(src(680156, 2.0 + o, 21.0 + o), 140, 6500, 2), 16.0, 2.5)
        puddle = seamless(band(np.roll(src(202898, 0.2, 18.4), secs(o * 0.3)), 200, 5000, 2), 16.0, 2.0)
        return unit(down) * 0.9 + unit(puddle) * 0.4
    x = stereo(side(0.0), side(22.0))
    return np.stack([tilt(tilt(x[:, c], 1100, 3, -5), 3500, 0, -6) for c in range(2)], axis=1)


def l_rain_drops():
    """Near, on asphalt: single drops, puddles, water running off a wall. What tells rain from hiss."""
    n = secs(24.0)
    def side(o):
        puddle = np.resize(seamless(band(np.roll(src(202898, 0.2, 18.4), secs(o * 0.4 + 3)), 250, 9000, 2), 12.0, 2.0), n)
        runoff = seamless(band(np.roll(src(394792, 0.2, 26.4), secs(o * 0.2)), 200, 8000, 2), 24.0, 2.0)
        sill = np.resize(seamless(band(np.roll(src(394934, 0.2, 13.5), secs(o * 0.1)), 250, 7000, 2), 12.0, 1.2), n)
        return unit(puddle) * 0.6 + unit(runoff) * 0.9 + unit(sill) * 0.9
    x = stereo(side(0.0), side(30.0))
    return np.stack([tilt(dip(x[:, c], 3200, 1.6, -3), 4000, 0, -4) for c in range(2)], axis=1)


def l_rain_metal():
    """The same rain on sheet steel: roofs, containers, a railing. Hollow and quick."""
    def side(o):
        roof = seamless(band(src(239939, 3.0 + o, 30.0 + o), 180, 8000, 2), 24.0, 2.0)
        drops = seamless(band(src(322579, 2.0 + o, 29.0 + o), 250, 7500, 2), 24.0, 2.0)
        return unit(roof) * 0.7 + unit(drops) * 1.0
    x = stereo(side(0.0), side(30.0))
    return np.stack([tilt(dip(x[:, c], 3200, 1.6, -3), 3500, 1, -4) for c in range(2)], axis=1)


def s_splash(v):
    """Small hard wheels through a puddle: the slap and the sheet of water. No drips in it, drawn or recorded: any rising plop is heard as a cartoon."""
    k = [0.30, 0.66, 1.35, 1.60, 2.06, 2.40][v % 6]
    n = secs(0.32)
    sheet = band(noise(n), 900, 5000, 2) * env(n, 0.012, 0.08)
    slap = tilt(cut(249930, k, 0.32, False, 0.95 + 0.04 * v, 180, 8000), 500, -4, 1)
    return mix((slap, 0, 1.0), (cut(249930, [1.60, 2.06, 0.30, 2.40, 0.66, 1.35][v % 6], 0.3, False, 1.15, 500, 9000), 0.045, 0.45), (sheet, 0, 0.45))


def tilt_pair(x, *args):
    return np.stack([tilt(x[:, c], *args) for c in range(2)], axis=1)


def l_city():
    """Night city: far traffic and a street bed, a distant siren, and the hum of the holograms."""
    dur = 20.0
    n = secs(dur)
    t = tline(n)
    far = band(src(319184, 0.3, 28.8), 45, 3000, 2)
    street = band(src(212194, 0.3, 26.0), 60, 5000, 2)
    hum = sum(np.sin(2 * np.pi * periodic(f, dur) * t) * g for f, g in [(60, 0.4), (120, 0.25), (180, 0.1)])
    wail = band(denoise(src(159753, 5.0, 11.0), 0.05), 450, 1500, 2)
    wail = unit(wail) * np.sin(np.pi * np.linspace(0, 1, len(wail))) ** 2
    side = []
    for o, at in ((0.0, 11.0), (3.4, 11.03)):
        y = unit(seamless(np.roll(far, secs(o)), dur, 4.0)) * 0.7 + unit(seamless(np.roll(street, -secs(o)), dur, 4.0)) * 0.55 + hum * 0.05
        wrap_add(y, wail, secs(at), 0.05)
        wrap_add(y, wail, secs(at + 0.37), 0.025)
        side.append(y)
    return tilt_pair(stereo(*side), 500, 0, -10)


def l_siren():
    """Police wailer, one full rise and fall."""
    x = band(src(159753, 4.3, 16.3), 300, 4500, 2)
    best, at = 1e9, 0
    f = np.abs(np.fft.rfft(np.lib.stride_tricks.sliding_window_view(x, 2048)[::441] * np.hanning(2048), axis=1))
    for lag in range(350, 750):  # the cycle length that repeats best
        d = np.mean(np.abs(f[:300] - f[lag:lag + 300]))
        if d < best:
            best, at = d, lag
    return seamless(x, at * 441 / SR, 0.12)


def l_spray_loop():
    """Aerosol. Two blind rounds preferred this over the recordings."""
    n = secs(2.0)
    return unit(band(noise(n), 2500, 13000)) * (1 + 0.12 * lfo(n, 18)) + unit(band(noise(n), 700, 2000, 2)) * 0.12


def l_engine():
    """A real idle under a thin electric whine: 2089 traffic is hybrid."""
    x = seamless(band(src(401552, 0.05, 3.0), 35, 6000, 2), 2.4, 0.4)
    t = tline(len(x))
    whine = sum(np.sin(2 * np.pi * periodic(f, 2.4) * t) * g for f, g in [(310, 1.0), (620, 0.4), (931, 0.2)])
    return unit(x) * 0.8 + whine * 0.05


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


# track -> (bpm, first beat s, beats to the first downbeat, loop start bar, loop end bar, bar to join at from other music).
# Tempo and first beat come from estimate_beat() on the original masters; bars were read off the level of each bar.
SONGS = {
    "menu": (90.0, 0.058, 0, 4, 52, 0),
    "cruise": (114.67, 0.244, 1, 12, 76, 12),
    "skate": (109.99, 0.058, 0, 2, 82, 2),
    "chase": (85.0, 0.372, 0, 4, 60, 16),
    "boss": (97.33, 0.476, 2, 4, 68, 0),
    "street": (86.0, 0.569, 1, 4, 60, 4),
}


def build_music(stems):
    """Three layers per track (bed, bass, drums) that stay in step, cut to loop on a bar line.

    stems: folder of Demucs htdemucs_ft output, <track>/{other,vocals,bass,drums}.flac.
    """
    rows = []
    for track, (bpm, first, phase, start, end, join) in SONGS.items():
        beat = 60 / bpm
        at = lambda bar: first + (phase + 4 * bar) * beat
        layers = {}
        for name, parts in (("bed", ("other", "vocals")), ("bass", ("bass",)), ("drums", ("drums",))):
            x = 0
            for part in parts:
                raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(Path(stems) / track / (part + ".flac")), "-ac", "2", "-ar", str(SR), "-f", "f32le", "pipe:1"],
                                     capture_output=True, check=True).stdout
                x = x + np.frombuffer(raw, dtype="<f4").reshape(-1, 2).astype(float)
            a, b, f = secs(at(start)), secs(at(end)), secs(beat / 2)
            y = x[:b].copy()
            ramp = np.sin(np.linspace(0, np.pi / 2, f))[:, None]
            y[-f:] = y[-f:] * np.sqrt(1 - ramp ** 2) + x[a - f:a] * ramp  # the last half beat becomes the lead-in to the loop start
            layers[name] = y
        level, _peak = lufs(sum(layers.values()))
        peak = np.max(np.abs(sum(layers.values())))
        gain = min(10 ** ((-14.0 - level) / 20), 0.95 / peak)
        for name, y in layers.items():
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "pipe:0", "-map_metadata", "-1", "-ac", "1" if name == "bass" else "2",
                            "-c:a", "libvorbis", "-q:a", "2" if name == "bass" else "4", str(MUSIC / ("%s_%s.ogg" % (track, name)))], input=(y * gain).astype("<f4").tobytes(), check=True)
        rows.append((track, bpm, first, at(0), at(start), at(join)))
        print("music", track, "%.1f LUFS in, gain %.1f dB, loop %.2f to %.2f s" % (level, 20 * np.log10(gain), at(start), at(end)))
    BEATS.write_text("## Built by tools/make_sfx.py --music: track -> (bpm, first beat in seconds).\nconst TRACKS: Dictionary = {\n%s\n}\n"
                     "## Track -> (first downbeat, loop start, place to join from other music), in seconds.\nconst CUES: Dictionary = {\n%s\n}\n"
                     % ("\n".join('\t"%s": Vector2(%s, %s),' % r[:3] for r in rows), "\n".join('\t"%s": Vector3(%.4f, %.4f, %.4f),' % (r[0], *r[3:]) for r in rows)))
    lifts()


def lifts():
    """Write into beats.gd how many dB each four bars of a track fall short of its usual level, with and without drums.

    A song may whisper for eight bars; under wheels and rain that is silence, so sfx.gd adds this back.
    """
    rows = []
    for track, (bpm, first, phase, _start, _end, _join) in SONGS.items():
        layers = []
        for name in ("bed", "bass", "drums"):
            x = decode(MUSIC / ("%s_%s.ogg" % (track, name)), SR)
            size = 2 ** int(np.ceil(np.log2(len(x))))
            layers.append(k_weight(np.concatenate((x, np.zeros(size - len(x)))))[:len(x)])
        n, bar, at = min(map(len, layers)), 240 / bpm, first + phase * 60 / bpm
        out = []
        for y, usual in ((layers[0][:n] + layers[1][:n], -17.0), (sum(y[:n] for y in layers), -14.0)):
            steps = [y[secs(at + b * bar):secs(at + (b + 4) * bar)] for b in range(0, int((n / SR - at) / bar), 4)]
            out.append([round(float(np.clip(usual - (2.3 + 10 * np.log10(np.mean(p * p) + 1e-9)), 0.0, 5.0)), 1) for p in steps if len(p) > SR])
        rows.append('\t"%s": [%s, %s],' % (track, out[0], out[1]))
    text = BEATS.read_text().split("## Track -> what each")[0]
    BEATS.write_text(text + "## Track -> what each four bars from the first downbeat fall short of the track's usual level, in dB: bed and bass, then all.\nconst LIFTS: Dictionary = {\n%s\n}\n" % "\n".join(rows))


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
    """Render the scripted 60 s scene in Godot three times (all, music only, voice only) and measure it."""
    outdir = Path(outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    takes = {}
    for stem in ("full", "music", "voice"):
        wav = outdir / ("mix_%s.wav" % stem)
        subprocess.run(["godot", "--headless", "--path", str(GAME), "--script", "res://audio/mix_render.gd"],
                       env={**os.environ, "MIX_STEM": stem, "MIX_OUT": str(wav), "NG_NOSAVE": "1"}, capture_output=True, check=True, timeout=240)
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

def k_weight(x):
    """BS.1770 head and high-pass filters, applied in the frequency domain."""
    f = np.maximum(np.fft.rfftfreq(len(x), 1 / SR), 1e-3)
    z = np.exp(-2j * np.pi * np.minimum(f, 24000) / 48000)
    shelf = (1.53512485958697 - 2.69169618940638 * z + 1.19839281085285 * z ** 2) / (1 - 1.69065929318241 * z + 0.73248077421585 * z ** 2)
    high = (1 - 2 * z + z ** 2) / (1 - 1.99004745483398 * z + 0.99007225036621 * z ** 2)
    return np.fft.irfft(np.fft.rfft(x) * np.abs(shelf * high), len(x))


def loudness(x, loop=False):
    if x.ndim > 1:
        return 10 * np.log10(np.mean([10 ** (loudness(x[:, c], loop) / 10) for c in range(x.shape[1])]))
    y = k_weight(x) if loop else k_weight(np.concatenate((x, np.zeros(SR // 4))))[:len(x)]
    if loop:
        return 10 * np.log10(np.mean(y * y) + 1e-12)
    w = min(len(y), secs(0.1))
    c = np.concatenate(([0.0], np.cumsum(y * y)))
    return 10 * np.log10(np.max(c[w:] - c[:-w]) / w + 1e-12)


def limit(x, loop=False):
    """Look-ahead limiter: the gain dips smoothly round each peak instead of flattening it."""
    reach = secs(0.003)
    need = np.minimum(1.0, CEILING / np.maximum(np.max(np.abs(np.atleast_2d(x.T)), axis=0), 1e-9))
    if np.min(need) >= 1.0:
        return x
    pad = np.pad(need, 2 * reach, mode="wrap" if loop else "edge")
    low = np.min(np.lib.stride_tricks.sliding_window_view(pad, 2 * reach + 1), axis=1)
    kernel = np.hanning(2 * reach + 3)[1:-1]
    gain = np.convolve(low, kernel / np.sum(kernel), "valid")
    return x * (gain if x.ndim == 1 else gain[:, None])


CHIMES = ("money", "combo_tick", "combo_bank", "combo_big", "special_ready", "pickup", "rampage_1", "rampage_2", "rampage_3", "rampage_4",
          "sting_bank", "sting_ko", "sting_win", "mission_start", "mission_win", "mission_fail", "heat_up", "lock_on")


def soften(x, sid):
    """The ear's sorest octave, taken down in what is heard over and over: chimes and grinds. Loudness is set afterwards."""
    if sid.startswith(("grind", "grain")):
        return tilt(dip(x, 3200, 1.5, -8), 6000, 0, -3)
    return dip(x, 3200, 1.5, -6) if sid in CHIMES else x


def master(x, cls, loop, sid=""):
    target = TARGETS[cls]
    x = soften(x, sid)
    if x.ndim > 1:
        x = np.stack([band(x[:, c], 40, 16000, 2) for c in range(x.shape[1])], axis=1)
    elif loop:
        x = band(x, 30, 17000, 2)
    else:
        x = np.concatenate((x, np.zeros(secs(0.02))))
        x = band(np.concatenate((x, np.zeros(SR))), 28, 18000, 2)[:len(x)]
        tail = np.nonzero(np.abs(x) > np.max(np.abs(x)) * 0.002)[0]
        x = x[:min(len(x), tail[-1] + secs(0.01))]
    gain = 10 ** ((target - loudness(x, loop)) / 20)
    for _ in range(8):  # make up what the limiter takes, within reason
        y = limit(x * gain, loop)
        err = target - loudness(y, loop)
        if abs(err) < 0.2:
            break
        gain *= 10 ** (min(err, 3.0) / 20)
    y = y - np.mean(y, axis=0)
    if not loop:
        a, b = secs(0.0005), min(secs(0.012), len(y) // 4)
        y[:a] *= np.linspace(0, 1, a)
        y[-b:] *= np.linspace(1, 0, b)
        y -= np.mean(y) * np.hanning(len(y)) * 2
    return np.clip(y, -CEILING, CEILING)


def write(path, x):
    pcm = np.round(x * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1 if x.ndim == 1 else x.shape[1])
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


def pack(raw, meta):
    """Cut the excerpts that build() used out of the untrimmed downloads, and list them with author and page."""
    info = {}
    for split in ("dev", "eval"):
        info.update(json.loads((Path(meta) / ("%s_clips_info_FSD50K.json" % split)).read_text()))
    SRC.mkdir(parents=True, exist_ok=True)
    (SRC / ".gdignore").write_text("")
    rows, kept = {}, json.loads((SRC / "index.json").read_text())
    for k, (a, b) in sorted(_used.items(), key=lambda kv: int(kv[0])):
        if k not in info:  # came straight from its page (CC0 checked there); keep the excerpt we have
            rows[k] = kept[k]
            continue
        m = info[k]
        if m["license"] != "http://creativecommons.org/publicdomain/zero/1.0/":
            raise SystemExit("not CC0: " + k)
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(Path(raw) / (k + ".wav")), "-af", "atrim=%.4f:%.4f,asetpts=N/SR/TB" % (a, b),
                        "-ac", "1", "-ar", str(SR), "-sample_fmt", "s16", "-bitexact", "-map_metadata", "-1", str(SRC / (k + ".flac"))], check=True)
        rows[k] = {"offset": round(a, 4), "title": m["title"], "author": m["uploader"],
                   "url": "https://freesound.org/people/%s/sounds/%s/" % (m["uploader"], k), "license": "CC0 1.0"}
    for old in SRC.glob("*.flac"):
        if old.stem not in rows:
            old.unlink()
    (SRC / "index.json").write_text(json.dumps(rows, indent=1, ensure_ascii=False) + "\n")
    print("packed %d excerpts" % len(rows))


def build(only=None):
    global rng
    OUT.mkdir(parents=True, exist_ok=True)
    missing = [str(p) for p in ZIPS.values() if not p.exists()]
    if missing:  # going on would write every layered sound without its samples
        raise SystemExit("make_sfx.py needs the Kenney packs: set NG_SAMPLES to the folder that holds kenney-audio/impact.zip, "
                         "kenney-audio/sci-fi.zip and kenney_ui-audio.zip (see audio/CREDITS.txt). Missing: " + ", ".join(missing))
    wanted = names()
    for old in OUT.glob("*.wav"):
        if old.stem not in wanted:
            old.unlink()
            Path(str(old) + ".import").unlink(missing_ok=True)
    for stem, (cls, loop, sid, v) in wanted.items():
        rng = np.random.default_rng(zlib.crc32(stem.encode()))
        if only and sid not in only:
            continue
        fn = globals()[("l_" if loop else "s_") + sid]
        x = fn() if loop else fn(v)
        x = three(x, sid, v) if sid in THREE else x
        write(OUT / (stem + ".wav"), master(crack(x, sid) if sid in CRACK else x, cls, loop, sid))
    print("wrote %d sounds to %s" % (len([1 for w in wanted.values() if not only or w[2] in only]), OUT))


def check():
    bad = []
    worst = {"peak": -99.0, "dc": 0.0, "loud": 0.0, "seam": 0.0}
    wanted = names()
    for stem, (cls, loop, sid, _v) in wanted.items():
        path = OUT / (stem + ".wav")
        if not path.exists():
            bad.append(stem + ": missing")
            continue
        with wave.open(str(path), "rb") as w:
            channels = 2 if sid in STEREO else 1
            if (w.getframerate(), w.getnchannels(), w.getsampwidth()) != (SR, channels, 2):
                bad.append(stem + ": wrong format")
                continue
            raw = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2")
            raw = raw.reshape(-1, 2) if channels == 2 else raw
        x = raw / 32767.0
        peak = 20 * np.log10(np.max(np.abs(x)) + 1e-12)
        dc = abs(np.mean(x))
        off = loudness(x, loop) - TARGETS[cls]
        x = x if x.ndim == 1 else x[:, 0]
        worst["peak"] = max(worst["peak"], peak)
        worst["dc"] = max(worst["dc"], dc)
        worst["loud"] = max(worst["loud"], abs(off))
        if peak > -0.5 or np.count_nonzero(np.abs(raw.astype(int)) >= 32767):
            bad.append("%s: clipping, peak %.2f dBFS" % (stem, peak))
        if dc > 0.003:
            bad.append("%s: DC offset %.4f" % (stem, dc))
        if abs(off) > 2.0:
            bad.append("%s: loudness %+.1f dB from %s target" % (stem, off, cls))
        if loop:
            # The jump across the seam must look like any other sample step, and the levels must meet.
            step = np.abs(np.diff(x))
            seam = abs(x[0] - x[-1]) / (np.percentile(step, 99.5) + 1e-9)
            m = secs(0.1)
            ends = 20 * np.log10((np.std(x[:m]) + 1e-9) / (np.std(x[-m:]) + 1e-9))
            worst["seam"] = max(worst["seam"], seam)
            if seam > 1.5 or abs(ends) > 8.0:
                bad.append("%s: loop seam, step ratio %.2f, end levels %+.1f dB" % (stem, seam, ends))
        elif max(abs(x[0]), abs(x[-1])) > 0.02:
            bad.append(stem + ": starts or ends with a click")
    for track in SONGS:
        if '"%s"' % track not in BEATS.read_text():
            bad.append(track + ": no beat grid")
        frames = set()
        for name in ("bed", "bass", "drums"):
            r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "stream=duration_ts", "-of", "csv=p=0", str(MUSIC / ("%s_%s.ogg" % (track, name)))], capture_output=True, text=True)
            frames.add(r.stdout.strip())
        if len(frames) != 1 or "" in frames:
            bad.append("%s: layers missing or of different length %s" % (track, frames))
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
    if "--music" in sys.argv:  # --music STEMS_DIR
        build_music(sys.argv[sys.argv.index("--music") + 1])
    elif "--pack" in sys.argv:  # --pack RAW_DIR METADATA_DIR
        _raw, metadata = sys.argv[sys.argv.index("--pack") + 1:][:2]
        build()
        pack(_raw, metadata)
    elif "--only" in sys.argv:  # --only id,id
        build(set(sys.argv[sys.argv.index("--only") + 1].split(",")))
    else:
        build()
