#!/usr/bin/env python3
"""Make assets/sfx_bought from the bought recordings. Needs numpy and ffmpeg.

    python3 tools/sfx_bought.py <folder that holds boom-skate/raw and audiohero/raw>

The folder is not part of the repo and neither is what comes out of it: assets/sfx_bought is ignored by git, the game plays its
own sounds (assets/sfx) without it. Levels, classes and the blows' snap are make_sfx's, so the mix stays the mix it was.
"""
import csv
import glob
import os
import subprocess
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_sfx import (CRACK, GAME, SR, band, convolve, crack, dip, master, mix, secs, seamless, sub_drop, texture, tilt,
                      unit, write)

OUT = GAME / "assets" / "sfx_bought"
PUBLIC = GAME / "assets" / "sfx"
SRC = Path(".")
_cache = {}
rng = np.random.default_rng(11)


def load(path, channels=1):
    key = (str(path), channels)
    if key not in _cache:
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", str(channels), "-ar", str(SR), "-f", "f32le", "-"],
                             capture_output=True, check=True).stdout
        x = np.frombuffer(raw, dtype="<f4").astype(float)
        _cache[key] = x if channels == 1 else x.reshape(-1, channels)
    return _cache[key]


def source(key, channels=1):
    """A number is an AudioHero track id, a name a BOOM skateboard recording."""
    pattern = "audiohero/raw/%s_*.wav" % key if isinstance(key, int) else "boom-skate/raw/SPRTSkate_%s_B00M_MBSB.wav" % key
    found = glob.glob(str(SRC / pattern))
    if len(found) != 1:
        sys.exit("missing recording: %s" % (SRC / pattern))
    return load(found[0], channels)


def events(key, gap=0.15):
    """The takes of a recording: (start, end) in samples, split at silences."""
    x = source(key)
    hop = SR // 100
    n = len(x) // hop
    level = 20 * np.log10(np.sqrt((x[:n * hop].reshape(n, hop) ** 2).mean(1)) + 1e-9)
    peak = level.max()
    on = np.where(level > max(-45.0, peak - 38.0, np.percentile(level, 10) + 10.0))[0]
    out = []
    start = last = on[0]
    for i in on[1:]:
        if i - last > gap * 100:
            out.append((start, last))
            start = i
        last = i
    out.append((start, last))
    return [(a * hop, (b + 1) * hop) for a, b in out if b - a >= 4 and level[a:b + 1].max() > peak - 24.0]


def take(key, i=0, length=None, pitch=1.0, skip=0.0, fade=0.03, ring=False):
    """Take number i (counted round), from its first edge, at most length seconds of it. ring: its tail runs on past the quiet."""
    x = source(key)
    found = events(key)
    a, b = found[i % len(found)]
    part = x[a:b]
    edge = np.nonzero(np.abs(part) > 0.06 * np.max(np.abs(part)))[0]
    a += max(0, edge[0] - secs(0.003)) + secs(skip)
    y = x[a:len(x) if ring else max(b, a + secs(0.05))].copy()
    if length:
        y = y[:secs(length * pitch)]
    if pitch != 1.0:
        y = np.interp(np.arange(0, len(y) - 1, pitch), np.arange(len(y)), y)
    f = min(secs(fade), len(y) // 3)
    y[-f:] *= np.linspace(1, 0, f) ** 2
    return unit(y)


def takes(key):
    return len(events(key))


def ranked(key, lo_hz=0, hi_hz=20000, longest=1.0):
    """Take numbers of a long recording whose colour lies between lo and hi, loudest first."""
    x = source(key)
    out = []
    for i, (a, b) in enumerate(events(key)):
        part = x[a:min(b, a + secs(0.5))]
        s = np.abs(np.fft.rfft(part)) ** 2
        colour = float((s * np.fft.rfftfreq(len(part), 1 / SR)).sum() / (s.sum() + 1e-12))
        if lo_hz <= colour < hi_hz and (b - a) / SR <= longest:
            out.append((-np.max(np.abs(part)), i))
    return [i for _, i in sorted(out)]


def steady(key, seconds, channels=1):
    """The evenest stretch of a long recording that is still busy: what a loop is made from."""
    x = source(key, channels)
    mono = x if x.ndim == 1 else x.mean(1)
    hop = SR // 10
    n = len(mono) // hop
    level = 20 * np.log10(np.sqrt((mono[:n * hop].reshape(n, hop) ** 2).mean(1)) + 1e-9)
    width = int(seconds * 10)
    if n <= width:
        return x
    floor = np.percentile(level, 50)
    best = min(range(n - width), key=lambda i: level[i:i + width].std() + max(0.0, floor - level[i:i + width].mean()) * 2)
    return x[best * hop:best * hop + secs(seconds)]


def loop_of(key, dur=11.0, lo=40.0, hi=15000.0, channels=1):
    x = steady(key, dur + 1.2, channels)
    if len(x) < secs(dur + 1.0):
        dur = len(x) / SR - 1.1
    if x.ndim == 1:
        return seamless(band(x, lo, hi, 2), dur)
    return np.stack([seamless(band(x[:, c], lo, hi, 2), dur) for c in range(x.shape[1])], axis=1)


def level(y, keep=0.2, window=0.12):
    """Turns, hops and joints pulled most of the way to the usual level, round the loop so that no seam comes of it."""
    k = np.hanning(secs(window) | 1)
    pad = len(k)
    power = np.convolve(np.concatenate((y[-pad:], y, y[:pad])) ** 2, k / np.sum(k), "same")[pad:-pad]
    rms = np.sqrt(np.maximum(power, 1e-12))
    return y * np.clip((np.median(rms) / rms) ** (1.0 - keep), 0.2, 3.0)


def roll(key, *args):
    return level(loop_of(key, *args))


def grains(keys, dur, lo, hi):
    """Endless scrape out of the short grinds: their middles, laid over each other."""
    parts = []
    for key in keys:
        for i in range(takes(key)):
            t = take(key, i, skip=0.08, fade=0.08)
            if len(t) > secs(0.2):
                parts.append(t / (np.sqrt(np.mean(t ** 2)) + 1e-9))
    return texture(band(np.concatenate(parts), lo, hi, 2), dur, 0.3, 0.7)


def city_echo(x, v, wet=1.0):
    """Walls across the street: a few late slaps and a short wet tail."""
    ir = np.zeros(secs(0.9))
    ir[0] = 1.0
    for at, gain in [(0.062 + 0.007 * v, 0.28), (0.135 + 0.011 * v, 0.19), (0.26 - 0.009 * v, 0.11), (0.41, 0.06)]:
        ir[secs(at)] += gain * wet
    tail = rng.standard_normal(secs(0.7)) * np.exp(-np.arange(secs(0.7)) / SR / 0.19)
    ir[secs(0.05):secs(0.05) + len(tail)] += band(tail, 200, 3500, 2) * 0.012 * wet
    return convolve(x, ir)


def public(name):
    return load(PUBLIC / (name + ".wav"))


# ---------------------------------------------------------------- the table

def table():
    """game sound -> (class, is a loop, [(recipe, sources), ...] one per variant). Class None: as make_sfx has it."""
    t = {}

    def add(sid, cls, makes, loop=False):
        t[sid] = (cls, loop, makes)

    def each(n, make):
        return [(lambda v=v: make(v)) for v in range(n)]

    # ---- the board (BOOM Skate)
    pop_still, pop_roll = "Trick Construction Pop Tail Ollie Standing Still", "Trick Construction Pop Tail While Rolling"
    add("ollie", "action", each(7, lambda v: take(pop_still if v < 4 else pop_roll, v, 0.35)))
    add("flip", "foley", each(5, lambda v: take("Handling Flip Over", v, 0.4)))
    add("catch", "action", each(6, lambda v: take("Handling Kick Up Board", v, 0.3)))
    add("land", "action", each(7, lambda v: take("Land Asphalt Street" if v < 4 else "Land Concrete Indoor Park", v, 0.3)))
    add("land_hard", "big", each(8, lambda v: mix((take("Land Concrete Indoor Park", v, 0.45, 0.94 if v < 6 else 0.86), 0, 1.0),
                                                  (take("Land Asphalt Street", v + 2, 0.25, 0.9), 0.004, 0.45), (sub_drop(0.16, 150 + 8 * v, 55), 0, 0.5))))
    add("land_wood", "action", each(4, lambda v: take("Land Wood Ramp Indoor Park", v, 0.32)))
    add("land_hard_wood", "big", each(6, lambda v: mix((take("Land Wood Ramp Indoor Park", v, 0.5, 0.88), 0, 1.0), (sub_drop(0.18, 140 + 9 * v, 52), 0, 0.45))))
    add("land_metal", "action", each(4, lambda v: take("Land Container Center", v, 0.45)))
    add("land_hard_metal", "big", each(6, lambda v: mix((take("Land Container Edge", v, 0.6, 0.9), 0, 1.0), (take("Land Container Center", v + 3, 0.4), 0.003, 0.5),
                                                        (sub_drop(0.16, 140, 55), 0, 0.4))))
    add("push", "foley", each(6, lambda v: take("Skate Start Asphalt", v, 0.55, fade=0.2)))
    add("powerslide", "action", each(4, lambda v: take("Skate Powerslide", v, 1.0, fade=0.3)))
    add("board_drop", "impact", each(6, lambda v: take("Handling Lay Down Board", v, 0.4)))
    add("break_wood", "impact", each(6, lambda v: take("Bail Break Board", v, 0.6)))
    add("grind_start", "impact", each(7, lambda v: take("Land Rail Both Trucks" if v < 4 else "Land Rail Single Truck", v, 0.28)))
    add("grind_end", "action", each(6, lambda v: take("Land Rail Single Truck", v + 2, 0.22, 1.08)))
    add("grind_ledge_start", "impact", each(6, lambda v: take("Obstacle Ledge Grind", v, 0.22, fade=0.1)))
    add("grind_ledge_end", "action", each(4, lambda v: take("Obstacle Ledge Slide", v, 0.22, skip=0.4, fade=0.12)))
    add("grind_wood_start", "impact", each(5, lambda v: take("Land Wood Ramp Indoor Park", v + 1, 0.16, 1.1)))
    add("grain_rail", "foley", each(10, lambda v: take("Obstacle Rail Grind 01" if v < 5 else "Obstacle Rail Grind 02", v, 0.22, skip=0.1 + 0.02 * (v % 3), fade=0.08)))
    add("grain_ledge", "foley", each(10, lambda v: take("Obstacle Ledge Grind", v, 0.24, skip=0.35 + 0.19 * (v % 5), fade=0.08)))
    add("grain_wood", "foley", each(8, lambda v: take("Obstacle Ledge Slide", v, 0.22, skip=0.12 + 0.07 * (v % 4), fade=0.08)))
    add("grind", "scrape", [lambda: level(grains(["Obstacle Rail Grind 01", "Obstacle Rail Grind 02"], 11.0, 250, 9000), 0.35)], True)
    add("grind_ledge", "scrape", [lambda: level(grains(["Obstacle Ledge Grind"], 11.0, 120, 7000), 0.35)], True)
    add("grind_wood", "scrape", [lambda: level(grains(["Obstacle Ledge Slide"], 11.0, 90, 5000), 0.35)], True)
    add("slide", "scrape", [lambda: grains(["Skate Stop Slide", "Skate Powerslide"], 8.0, 150, 8000)], True)
    add("roll_asphalt", "loop", [lambda: roll("Skate Sequence POV Asphalt With Turn")], True)
    add("roll_concrete", "loop", [lambda: roll("Skate Sequence POV Concrete With Ramp Turn")], True)
    add("roll_wood", "loop", [lambda: roll("Skate Sequence POV Indoor Park 01")], True)
    add("roll_tile", "loop", [lambda: roll("Skate Sequence POV Brick With Turn")], True)
    add("roll_spin", "loop", [lambda: loop_of("Wheels Spin Multiple Sequence 01", 9.0, 200)], True)

    # ---- bodies (AudioHero)
    subs = [14707668, 14707666, 14707664]
    thick = [14707597, 14707596, 14707594, 14707589]
    many = 30014971  # punches, kicks and blocks, one after the other
    snap = ranked(many, 300, 5000, 0.6)
    deep = ranked(many, 0, 300, 0.9)

    def sub(v, length=0.3):
        return take(subs[v % 3], 0, length, 1.0 + 0.06 * (v // 3))

    jabs = [lambda v=v: take(many, snap[v], 0.22, 1.08) for v in range(6)] + [lambda v=v: take(thick[v], 0, 0.2, 1.18) for v in range(4)]
    add("punch_light", "action", jabs)

    def heavy_fist(v):
        fist = take(thick[v % 4], 0, 0.3, 0.94 + 0.05 * (v // 4)) if v % 2 == 0 else take(many, deep[v % len(deep)], 0.35)
        return mix((fist, 0, 1.0), (sub(v), 0, 0.75), (take(30014856, v, 0.2), 0.004, 0.35 if v % 3 == 0 else 0.0),
                   (take(14653352, 0, 0.25, 1.0 + 0.04 * v), 0.002, 0.45 if v % 3 == 1 else 0.0))

    add("punch_heavy", "big", each(10, heavy_fist))
    add("punch_arm", "big", each(9, lambda v: mix((take(14582573 if v % 2 else 14582844, 0, 0.28, 1.2 + 0.06 * (v % 4)), 0, 0.55),
                                                  (take(many, snap[(v + 3) % len(snap)], 0.3, 0.9), 0.001, 1.0), (sub(v + 1), 0, 0.7))))
    add("ko", "big", each(9, lambda v: mix((heavy_fist(v + 1), 0, 1.0), (take(14653352, 0, 0.45, 0.72 + 0.03 * v), 0, 0.8), (sub(v, 0.5), 0.003, 0.8),
                                           (take([14707357, 14646734, 14707362][v % 3], 0, 0.5, 0.92), 0.36 + 0.025 * v, 0.6))))
    add("hit", "impact", each(8, lambda v: mix((take([14707572, 14707569, 30014989][v % 3], 0, 0.3, 0.92 + 0.05 * (v // 3)), 0, 1.0),
                                               (take(30014916, v, 0.25), 0.002, 0.6))))
    add("bash", "impact", each(8, lambda v: mix((take(14617279, 0, 0.12, 1.0 + 0.05 * v), 0, 0.3), (take(pop_still, v, 0.2, 0.72), 0.08, 1.0),
                                                (take(many, deep[(v + 2) % len(deep)], 0.3), 0.082, 0.9), (sub(v), 0.08, 0.5))))
    add("bat_hit", "impact", each(6, lambda v: take([14707572, 14707569, 30014989][v % 3], 0, 0.4, 0.9 + 0.1 * (v // 3))))
    add("whoosh", "foley", [lambda: take(14617279, 0, 0.35)] + each(6, lambda v: take(14617777, v, 0.3, 1.15, fade=0.1)))

    falls = [(14707362, 0), (14707361, 0), (14707357, 0), (14707353, 0), (14707348, 0), (14646734, 0)]
    add("fall_body", "big", each(6, lambda v: take(falls[v][0], 0, 0.55)))
    add("heavy_fall", "big", each(6, lambda v: mix((take(falls[(v + 2) % 6][0], 0, 0.6, 0.88), 0, 1.0), (sub(v, 0.4), 0, 0.6))))
    add("body_wall", "big", each(8, lambda v: mix((take(falls[v % 6][0], 0, 0.4, 0.96 + 0.08 * (v // 6)), 0, 1.0), (take(many, deep[(v + 4) % len(deep)], 0.3), 0, 0.7),
                                                  (sub(v + 2), 0, 0.4))))
    add("body_container", "big", each(7, lambda v: mix((take(falls[(v + 1) % 6][0], 0, 0.5), 0, 1.0), (take(14582573, 0, 0.7, 0.55 + 0.04 * v), 0.002, 0.55),
                                                       (sub(v), 0, 0.5))))
    add("fall_knees", "impact", each(5, lambda v: band(take(falls[v][0], 0, 0.22, 1.1), 50, 2500, 2)))
    add("fall_hands", "action", each(6, lambda v: band(take(14707353, v + 1, 0.15, 0.9 + 0.08 * (v // 2)) if v < 3 else take(14707348, v - 2, 0.2, 1.1), 120, 8000, 2)))
    add("fall_drag", "action", each(5, lambda v: mix((take(14617777, v + 1, 0.5, 0.85, fade=0.15), 0, 0.7), (take(14707348, 1, 0.4, 0.9 + 0.05 * v, fade=0.15), 0.02, 0.7))))

    # ---- iron (AudioHero)
    plates = [14707178, 14707179, 14582844, 14582573]
    add("shield_clang", "impact", each(9, lambda v: dip(mix((take(plates[v % 4], 0, 0.7, [1.0, 0.86, 1.12][v // 4 if v < 12 else 0], fade=0.2), 0, 1.0),
                                                        (take(many, deep[v % len(deep)], 0.15), 0, 0.25)), 3200, 1.5, 4)))
    pipes = [14673355, 14673440]
    add("iron_body", "impact", each(9, lambda v: mix((take(pipes[v % 2], 0, 0.45, 0.85 + 0.07 * (v // 2), fade=0.2), 0, 0.85),
                                                     (take(14707572 if v % 3 else 14707569, 0, 0.25), 0, 0.9), (sub(v), 0.002, 0.4))))
    add("armor_hit", "big", each(9, lambda v: mix((take(14640591, v, 0.35, 0.7 + 0.04 * v, fade=0.15), 0, 0.8), (take(pipes[v % 2], 0, 0.5, 0.62 + 0.03 * v, fade=0.2), 0.002, 0.55),
                                                  (heavy_fist(v + 3), 0, 0.9))))
    add("armor_guard", "impact", each(9, lambda v: mix((take(14640591, v + 2, 0.3, 1.0 + 0.05 * (v % 4), fade=0.12), 0, 1.0), (take(plates[v % 4], 0, 0.35, 1.25), 0, 0.5))))

    # ---- guns, glass and fire (AudioHero). The blaster keeps its own voice and gets a real shot's body under it.
    pistols = [14615513, 14615454, 14703438, 14703542]
    add("gunshot", "impact", each(4, lambda v: city_echo(dip(take(pistols[v], 0, 0.8, fade=0.35, ring=True), 3200, 1.5, 5), v)))
    add("rifle", "impact", each(4, lambda v: city_echo(take([14665258, 14665257, 14665093, 14665258][v], 0, 1.6, 1.0 if v < 3 else 0.9, fade=0.8, ring=True), v, 0.7)))
    add("coin_shot", "action", each(9, lambda v: mix((unit(public("coin_shot_%d" % (v + 1))), 0, 1.0),
                                                     (band(take(pistols[v % 4], 0, 0.22, 0.95 + 0.06 * (v // 4), fade=0.1), 90, 6000, 2), 0, 0.6))))
    add("coin_hit", "action", each(9, lambda v: mix((unit(public("coin_hit_%d" % (v + 1))), 0, 1.0),
                                                    (take([14615780, 14615011][v % 2], 0, 0.25, 0.9 + 0.07 * (v // 2)), 0, 0.55))))
    impacts = [14615780, 14615011, 14615561, 14615191]
    add("bullet_hit", "action", each(4, lambda v: take(impacts[v], 0, 0.5, fade=0.15)))
    casings = [14550420, 14550415, 14550444]
    add("shell_casing", "foley", each(4, lambda v: take(casings[v % 3], 0, 0.8, 1.0 if v < 3 else 1.12, fade=0.2)))
    add("break_glass", "impact", each(5, lambda v: take(14588723, v * 2, 0.8, fade=0.2)))
    add("glass", "impact", [lambda: take(29984521, 0, 1.3, fade=0.4), lambda: take(29984518, 0, 1.3, fade=0.4), lambda: take(29984768, 0, 1.5, fade=0.4),
                            lambda: take(14648479, 0, 1.2, fade=0.3), lambda: take(14588723, 5, 0.9, fade=0.3)])
    add("fire_bottle", "impact", [lambda: take(14654000, 0, 2.2, fade=0.8),
                                  lambda: mix((take(14631405, 0, 0.7), 0, 1.0), (take(29988816, 0, 1.3, 0.8, fade=0.5), 0.05, 0.8)),
                                  lambda: mix((take(14588723, 1, 0.5), 0, 0.8), (take(14631405, 0, 0.7, 0.85), 0.02, 1.0), (take(29988816, 0, 1.3, 0.65, fade=0.6), 0.08, 0.9)),
                                  lambda: mix((take(14648479, 0, 0.5), 0, 0.9), (take(14654000, 0, 1.8, 0.92, skip=0.55, fade=0.7), 0.04, 1.0))])
    near = [14539601, 14539598, 14539599, 14553449]
    add("explosion", "big", each(4, lambda v: mix((take(near[v], 0, 3.2, 0.92, fade=1.2, ring=True), 0, 1.0), (sub_drop(0.35, 110, 36), 0, 0.5))))
    far = [14510855, 14510851, 14543224]
    add("explosion_far", "impact", each(4, lambda v: take(far[v % 3], 0, 3.0, 1.0 if v < 3 else 0.86, fade=1.4, ring=True)))

    # ---- people and the city (AudioHero)
    add("crowd_gasp", "crowd", each(4, lambda v: take([14530220, 14530219][v % 2], 0, 1.3, [1.0, 1.0, 0.92, 1.07][v], fade=0.3)))
    add("crowd_cheer", "crowd", [lambda: take(14506562, 0, 2.4, fade=0.8), lambda: take(14629957, 0, 2.4, fade=0.8), lambda: take(14629957, 0, 2.2, skip=2.4, fade=0.8),
                                 lambda: take(14506562, 0, 2.0, 1.06, skip=0.9, fade=0.8)])
    add("thunder", "impact", [lambda: take(14682936, 0, 3.5, fade=1.2, ring=True), lambda: take(14683019, 0, 4.0, fade=1.5, ring=True), lambda: take(14622797, 0, 4.0, fade=1.5, ring=True),
                              lambda: take(14682936, 1, 3.0, fade=1.0)])
    add("arrest", "cue", each(4, lambda v: mix((unit(public("siren_blip_%d" % (v % 3 + 1))), 0, 0.55), (take(29982065, 0, 0.5, 1.0 + 0.04 * v), 0.18, 0.8),
                                               (take(14524995, v % 2, 0.35), 0.52 + 0.04 * v, 1.0))))
    add("riot_crowd", "ambient", [lambda: loop_of(14528759, 18.0, 120, 9000)], True)
    add("rain", "ambient", [lambda: loop_of(14584564, 12.0, 80, 14000, 2)], True)
    add("rain_drops", "ambient", [lambda: loop_of(14682888, 8.0, 200, 15000, 2)], True)
    add("city", "ambient", [lambda: loop_of(14698211, 20.0, 40, 9000, 2)], True)
    add("siren", "ambient", [lambda: loop_of(14697265, 16.0, 200, 8000)], True)
    return t


def used(recipe):
    """Which recordings a recipe read, for the table."""
    seen = []
    real = globals()["source"]

    def watch(key, channels=1):
        name = "AudioHero %d" % key if isinstance(key, int) else "BOOM " + key
        if name not in seen:
            seen.append(name)
        return real(key, channels)

    globals()["source"] = watch
    try:
        return recipe(), seen
    finally:
        globals()["source"] = real


def main():
    global SRC
    if len(sys.argv) != 2 or not (Path(sys.argv[1]) / "audiohero" / "raw").is_dir():
        sys.exit(__doc__)
    SRC = Path(sys.argv[1])
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("*.wav*"):
        old.unlink()
    rows = []
    for sid, (cls, loop, makes) in sorted(table().items()):
        for v, make in enumerate(makes):
            x, seen = used(make)
            if sid in CRACK and sid != "coin_hit":
                x = crack(x, sid)
            y = master(x, cls, loop, sid)
            stem = sid if len(makes) == 1 else "%s_%d" % (sid, v + 1)
            write(OUT / (stem + ".wav"), y)
            rows.append([sid, stem + ".wav", "%.2f" % (len(y) / SR), "; ".join(seen)])
    with open(OUT / "table.csv", "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(["game sound", "bought file", "seconds", "made from"])
        w.writerows(rows)
    size = sum(p.stat().st_size for p in OUT.glob("*.wav")) / 1e6
    print("%d sounds, %d files, %.1f MB" % (len({r[0] for r in rows}), len(rows), size))
    assert size < 60


if __name__ == "__main__":
    main()
