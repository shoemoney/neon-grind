#!/usr/bin/env python3
"""Builds the score of an opening film on the grid of its shot list: assets/music/intro.ogg for the cut "story",
intro_skate.ogg for the cut "skate", intro_flare.ogg for the cut "flare", intro_director.ogg for the cut "director".

    python3 tools/make_intro_score.py STEMS_DIR [--cut skate|flare|director] [--timing FILE] [--out FILE.ogg] [--wav FILE.wav]

90 BPM, E minor, bar 1 at 0.000. The start of every shot, in beats, comes from intro/timing.gd (see TIMES below for
what may stretch). 3 s of tail lie over the menu track, which starts on FIN in the same key.
STEMS_DIR holds Demucs (htdemucs_ft) splits of our own machine-made takes: <take>/{drums,bass,other,vocals}.flac for
punk, voss, western, march, night and menu (see audio/CREDITS.txt). Drones, hits, brass, strings, the held note, the
metal ting and the extra guitar are made here. Needs ffmpeg with rubberband, and numpy, scipy, soundfile and pyloudnorm;
where those are missing it starts itself again through uv, which brings them.
"""
import argparse
import ast
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

try:
    import numpy as np
    import pyloudnorm as pl
    import soundfile as sf
    from scipy.ndimage import maximum_filter1d, uniform_filter1d
    from scipy.signal import butter, fftconvolve, resample_poly, sosfilt, sosfiltfilt
except ImportError as missing:
    uv = shutil.which("uv") or shutil.which("uv", path=str(Path.home() / ".local" / "bin"))
    if not uv or os.environ.get("NG_SCORE_UV"):
        sys.exit("make_intro_score: %s. Install numpy scipy soundfile pyloudnorm, or uv." % missing)
    os.environ["NG_SCORE_UV"] = "1"
    os.execv(uv, [uv, "run", "--no-project", "--quiet", "--with", "numpy", "--with", "scipy", "--with", "soundfile", "--with", "pyloudnorm", "python", *sys.argv])

SR = 48000
BEAT = 2 / 3
GAME = Path(__file__).resolve().parent.parent
ARGS = argparse.ArgumentParser(description="Builds the score of the opening film.")
ARGS.add_argument("stems", type=Path)
ARGS.add_argument("--cut", choices=("story", "skate", "flare", "director"), default="story")
ARGS.add_argument("--timing", type=Path)
ARGS.add_argument("--out", type=Path)
ARGS.add_argument("--wav", type=Path)
ARGS = ARGS.parse_args()
FLARE = ARGS.cut == "flare"
DIRECTOR = ARGS.cut == "director"
SKATE = ARGS.cut in ("skate", "flare", "director")  # they share the names of their files
ARGS.timing = ARGS.timing or GAME / "intro" / ("timing.gd" if not SKATE else "timing_%s.gd" % ARGS.cut)
ARGS.out = ARGS.out or GAME / "assets" / "music" / ("intro.ogg" if not SKATE else "intro_%s.ogg" % ARGS.cut)
STEMS = ARGS.stems

# Shot starts in beats. These are used when there is no timing file.
TIMES = dict(CITY=6, THRONE=14, JAW=20, GANG=22, BRUTE=28, EDGE=30, ABOVE=34, DROP=38, LAP=55, AWAY=60, FIN=66)
SPANS = [(4.47, 8.53), (9.82, 14.25), (14.97, 18.72), (20.2, 22.09), (22.2, 25.27), (38.0, 40.0), (40.15, 42.03)]  # seconds with a voice
# from, to, shortest, longest. The music between these is made to fit; the rest keeps its length.
LENGTHS = [("CITY", "THRONE", 6, 12), ("THRONE", "JAW", 4, 9), ("JAW", "GANG", 2, 2), ("GANG", "BRUTE", 4, 9), ("BRUTE", "EDGE", 2, 2), ("EDGE", "ABOVE", 4, 4),
           ("ABOVE", "DROP", 3, 9), ("DROP", "LAP", 17, 17), ("LAP", "AWAY", 4, 8), ("AWAY", "FIN", 6, 6)]
if SKATE:
    TIMES = dict(RUN=4, THRONE=12, JAW=16, GANG=18, EDGE=24, DROP=26, LAP=36, AWAY=41, TITLE=45, FIN=48)
    SPANS = [(2.8, 6.9), (7.2, 11.6), (12.1, 15.9), (25.33, 27.3), (27.5, 29.4)]
    LENGTHS = [("RUN", "THRONE", 8, 14), ("THRONE", "JAW", 4, 6), ("JAW", "GANG", 2, 2), ("GANG", "EDGE", 4, 9), ("EDGE", "DROP", 2, 2), ("DROP", "LAP", 10, 10), ("LAP", "AWAY", 4, 8), ("AWAY", "TITLE", 4, 4), ("TITLE", "FIN", 3, 3)]
if FLARE:
    TIMES = dict(RUN=6, THRONE=15, JAW=20, GANG=22, EDGE=29, DROP=32, LAP=45, AWAY=50, TITLE=53, FIN=56)
    SPANS = [(4.1, 9.5), (9.8, 14.3), (14.8, 19.4), (19.5, 20.9), (31.3, 33.3), (33.5, 35.1)]
    LENGTHS = [("RUN", "THRONE", 9, 14), *LENGTHS[1:4], ("EDGE", "DROP", 3, 4), ("DROP", "LAP", 13, 13), LENGTHS[6], ("AWAY", "TITLE", 3, 4), LENGTHS[8]]


if DIRECTOR:  # only looked at for the names: retime.py knows what may stretch
    TIMES = dict(COLD=11, BLOWN=13, BLACK=15.5, RAIN=17, PALM=20, EYES=21.5, OUT=23.5, JAW=32, STREET=26.5, LID=29.5, FOG=34, LAMPS=38.5, STILL=41.5, CLACK=44.5, LOOSE=47, HUNT=51, GRIND=62, PARRY=66, LEAP=69.5, ANSWER=74, BLAZE=78, JAM=80, BOOM=84, FRONT=82, TOP=89, OTHER=91.5, PLUNGE=95, HANG=98, TURNS=100.5, KNOWS=103, IMPACT=105.5, CRUSH=106.5, DARK=109.5, TITLE=111, FIN=116)
    SPANS, LENGTHS = [], []


LIT = 24  # flare: the beat on which one of the gang lights his weapon


def read_timing(path):
    if not path.exists():
        print("no %s: the default times" % path.name)
        return TIMES, SPANS
    text = path.read_text()
    found = {k: float(v) for k, v in re.findall(r"^const (\w+) := ([\d.]+)\s*$", text, re.M)}
    spans = re.search(r"^const SPANS\b[^=]*=\s*(\[.*\])\s*$", text, re.M)
    lost = [k for k in TIMES if k not in found] + ([] if spans else ["SPANS"])
    if lost:
        sys.exit("%s has no %s" % (path, ", ".join(lost)))
    t = {k: found[k] for k in TIMES}
    if DIRECTOR:
        return {k: v if v % 1 else int(v) for k, v in t.items()}, [tuple(map(float, x)) for x in ast.literal_eval(spans.group(1))]
    wrong = ["%s is %g: whole beats only" % (k, v) for k, v in t.items() if v != int(v)] + ([] if 4 <= t.get("CITY", 4) <= 8 else ["CITY must start on 4 to 8"])
    wrong += ["%s to %s is %g beats, not %s" % (a, b, t[b] - t[a], lo if lo == hi else "%d to %d" % (lo, hi)) for a, b, lo, hi in LENGTHS if not lo <= t[b] - t[a] <= hi]
    if wrong:
        sys.exit("%s:\n  %s" % (path, "\n  ".join(wrong)))
    global LIT
    LIT = found.get("LIT", LIT)
    return {k: int(v) for k, v in t.items()}, [tuple(map(float, x)) for x in ast.literal_eval(spans.group(1))]


TIMES, SPANS = read_timing(ARGS.timing)
CITY = BRUTE = ABOVE = RUN = TITLE = THRONE = GANG = EDGE = DROP = LAP = AWAY = 0
globals().update(TIMES)
BOX = BOOM if DIRECTOR else 0  # `boom` is an instrument here
LEN = FIN * BEAT + 3.0
rng = np.random.default_rng(2089)
NOTE = {n: i for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}
_ir = {}


def hz(n):
    return 440 * 2 ** ((NOTE[n[:-1]] + 12 * (int(n[-1]) + 1) - 69) / 12)


def n_(sec):
    return int(round(sec * SR))


def env(sec, a, r, curve=1.0):
    n = n_(sec); e = np.ones(n); a, r = max(n_(a), 1), max(n_(r), 1)
    e[:a] = np.linspace(0, 1, a) ** curve
    e[-r:] *= np.linspace(1, 0, r) ** 1.5
    return e


def decay(sec, t60):
    return 10 ** (-3 * np.arange(n_(sec)) / SR / t60)


def filt(x, kind, f, order=2):
    return sosfilt(butter(order, f, kind, fs=SR, output="sos"), x, axis=0)


def sweep(x, cut, order=2, block=256, q_kind="low"):
    """Low-pass whose corner follows cut (Hz per sample)."""
    y = np.empty_like(x); zi = None
    for i in range(0, len(x), block):
        sos = butter(order, float(np.clip(cut[min(i, len(cut) - 1)], 30, 20000)), q_kind, fs=SR, output="sos")
        if zi is None: zi = np.zeros((sos.shape[0], 2) + x.shape[1:])
        y[i:i + block], zi = sosfilt(sos, x[i:i + block], axis=0, zi=zi)
    return y


def saw(f, n, phase=0.0):
    """Band-limited saw (polyBLEP); f in Hz, a number or a curve."""
    f = np.broadcast_to(np.asarray(f, float), n)
    p = (phase + np.cumsum(f) / SR) % 1; dt = f / SR
    y = 2 * p - 1
    a = p < dt; t = p[a] / dt[a]; y[a] -= t + t - t * t - 1
    b = p > 1 - dt; t = (p[b] - 1) / dt[b]; y[b] -= t * t + t + t + 1
    return y


def sine(f, n, phase=0.0):
    return np.sin(2 * np.pi * (phase + np.cumsum(np.broadcast_to(np.asarray(f, float), n)) / SR))


def pan(x, p):
    a = (p + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)], 1) * 1.414


def unison(f, n, voices=7, cents=12, width=0.9, vib=0.0):
    out = np.zeros((n, 2)); t = np.arange(n) / SR
    for i in range(voices):
        k = 0 if voices == 1 else 2 * i / (voices - 1) - 1
        lfo = 1 + vib * np.sin(2 * np.pi * (4.6 + 0.5 * k) * t + i) * np.minimum(t / 0.8, 1)
        out += pan(saw(np.asarray(f) * 2 ** (k * cents / 1200) * lfo, n, rng.random()), k * width)
    return out / np.sqrt(voices)


def noise(n):
    return rng.standard_normal((n, 2))


def room(x, sec=3.2, wet=0.3, dark=5000, pre=0.012):
    """Hall made of decaying noise; the top dies first."""
    key = (sec, dark)
    if key not in _ir:
        r = np.random.default_rng(7); n = n_(sec); t = np.arange(n) / SR; ir = np.zeros((n, 2))
        for lo, hi, k in ((60, 250, 0.9), (250, 1000, 1.0), (1000, 4000, 0.7), (4000, 12000, 0.35)):
            b = sosfilt(butter(2, (lo, hi), "band", fs=SR, output="sos"), r.standard_normal((n, 2)), axis=0)
            ir += b * (10 ** (-3 * t / (sec * k)))[:, None]
        ir = filt(ir, "low", dark); ir[:n_(0.004)] *= np.linspace(0, 1, n_(0.004))[:, None]
        _ir[key] = ir / np.sqrt((ir ** 2).sum(0).mean())
    w = fftconvolve(x, _ir[key], axes=0)
    out = np.zeros((len(w) + n_(pre), 2)); out[n_(pre):] = w * wet; out[:len(x)] += x
    return out


def pad(notes, sec, a=1.2, r=1.5, lo=300, hi=1100, cents=11, vib=0.0):
    n = n_(sec); x = sum(unison(hz(q), n, 7, cents, vib=vib) for q in notes) / np.sqrt(len(notes))
    c = lo + (hi - lo) * np.sin(np.linspace(0, np.pi, n)) ** 2
    return sweep(x, c) * env(sec, a, r)[:, None] * 0.35


def braam(notes, sec, bright=1800, a=0.012, fall=0.0, drive=2.2):
    n = n_(sec); t = np.arange(n) / SR; x = 0
    for q in notes:
        f = hz(q) * (1 - 0.012 * np.exp(-t / 0.05)) * 2 ** (-fall * (t / sec) ** 2 / 12)
        x = x + unison(f, n, 5, 14, 0.8)
    c = 140 + bright * np.exp(-t / (sec * 0.33)) * np.minimum(t / 0.05 + 0.35, 1)
    x = sweep(x, c); x = np.tanh(drive * x) / drive
    # a brass-like honk around 500 Hz
    x = x + 0.7 * filt(x, "band", (380, 720), 1)
    return x * env(sec, a, sec * 0.45)[:, None] * 0.6


def sub(f0, f1, sec, drop=0.12):
    n = n_(sec); t = np.arange(n) / SR; f = f1 + (f0 - f1) * np.exp(-t / drop)
    x = np.tanh(1.5 * sine(f, n, 0.0) * decay(sec, sec * 1.1)) * 0.8
    x[-n_(0.02):] *= np.linspace(1, 0, n_(0.02)); return pan(x, 0)


def boom(sec=2.6, size=1.0):
    n = n_(sec); t = np.arange(n) / SR
    body = sine(38 + 120 * np.exp(-t / 0.028), n) * decay(sec, 1.5 * size)
    skin = filt(noise(n), "low", 420) * (decay(sec, 0.5 * size))[:, None] * 1.6
    snap = filt(noise(n), "band", (900, 6000)) * decay(sec, 0.09)[:, None] * 0.5
    return room(np.tanh(1.6 * (pan(body, 0) + skin + snap)) * 0.7, 3.4, 0.35, 3000)


def taiko(f=62, sec=1.2, p=0.0, hard=1.0):
    n = n_(sec); t = np.arange(n) / SR
    b = sine(f * (1 + 0.7 * np.exp(-t / 0.018)), n) * decay(sec, 0.75) + 0.35 * sine(f * 1.59, n) * decay(sec, 0.4)
    s = filt(rng.standard_normal(n), "band", (200, 2200)) * decay(sec, 0.12) * 0.55 * hard
    return room(pan(np.tanh(1.5 * (b + s)) * 0.7, p), 1.8, 0.22, 3500)


def snare(sec=0.8):
    n = n_(sec); t = np.arange(n) / SR
    tone = (sine(182 + 60 * np.exp(-t / 0.01), n) + 0.6 * sine(331, n)) * decay(sec, 0.22)
    ns = filt(filt(noise(n), "high", 900), "low", 9500) * decay(sec, 0.32)[:, None]
    return room(np.tanh(1.8 * (pan(tone, 0) * 0.7 + ns * 0.55)) * 0.7, 1.3, 0.35, 7000)


def ting(f=5274.0, sec=2.2, p=0.35):
    n = n_(sec); x = sum(sine(f * r, n) * decay(sec, t60) * g for r, t60, g in ((1, 1.9, 1), (1.004, 1.7, .5), (1.52, 1.1, .5), (2.37, .7, .35), (3.1, .3, .25)))
    x[:24] *= np.linspace(0, 1, 24); return room(pan(x * 0.16, p), 2.6, 0.3, 14000)


def gtr(root, sec, mute=False, p=0.0):
    """Power chord through a clipped amp and a cabinet curve."""
    n = n_(sec); out = np.zeros((n, 2)); t = np.arange(n) / SR
    for side in (-1, 1):
        x = 0
        for st, a in ((0, 1), (7, .9), (12, .7)):
            f = hz(root) * 2 ** (st / 12) * (1 + side * .0016)
            x = x + saw(f, n, rng.random()) * a
        x = x * (decay(sec, .16) if mute else decay(sec, max(2.5, sec * 2)))
        x = np.tanh(6 * filt(x, "high", 110)); x = filt(filt(x, "low", 4300, 4), "high", 90)
        x = x + .5 * filt(x, "band", (90, 200), 1) - .45 * filt(x, "band", (1100, 2600), 1)
        out += pan(x, side * .85)
    return out * env(sec, .002, min(.05, sec / 3))[:, None] * .3


def swell(sec, top=6000, stop=0.03):
    n = n_(sec); u = np.linspace(0, 1, n); x = sweep(noise(n) * .3, 200 + top * u ** 2.5) * (u ** 3)[:, None]
    x[-n_(stop):] *= np.linspace(1, 0, n_(stop))[:, None]; return x


def strings_up(notes, sec, stop=.06):
    """The long rise as a string section: bowed tremolo climbing a scale, sliding into every note, over a low pedal."""
    n = n_(sec); u = np.linspace(0, 1, n); t = np.arange(n) / SR; k = len(notes); st = np.array([12 * np.log2(hz(q) / hz("E3")) for q in notes])
    pos = np.clip(u ** .92 * k, 0, k - 1e-6); i = pos.astype(int); fr = pos - i; nxt = st[np.minimum(i + 1, k - 1)]
    s = st[i] + (nxt - st[i]) * np.clip((fr - .8) / .2, 0, 1) ** 2; f = hz("E3") * 2 ** (s / 12); x = np.zeros((n, 2))
    for o, g in ((.5, .7 * np.ones(n)), (1, .8 * np.ones(n)), (2, .15 + .6 * u ** 1.6), (4, .22 * u ** 2.5)):
        x += unison(f * o, n, 7, 13, .9, .005) * g[:, None]
    bow = .62 + .38 * np.abs(sine(4.5, n)) ** .6 * (.7 + .3 * rng.random()); x = x * bow[:, None]
    x = sweep(x, 500 + 3800 * u ** 1.8); x = x + .8 * filt(x, "band", (260, 620), 1) - .35 * filt(x, "band", (1300, 2600), 1)
    x += unison(hz("E2"), n, 5, 8, .5) * .25 * (1 - .4 * u)[:, None] * 0 + pan(sine(hz("E1"), n), 0) * (.25 + .35 * u)[:, None]
    x *= (.12 + .88 * u ** 1.9)[:, None]; y = room(x * env(sec, .35, .01)[:, None] * .3, 3.0, .45, 7000)[:n]; y[-n_(stop):] *= np.linspace(1, 0, n_(stop))[:, None]
    return y


def ring(T, beat, db=-10, take=.5, sec=3.0, dark=3500):
    """What the hall keeps after a hard stop."""
    i = n_(beat * BEAT); x = T.x[i - n_(take):i].copy(); w = room(x, sec, 1.0, dark, .001); w = w[len(x):]; w[:n_(.003)] *= np.linspace(0, 1, n_(.003))[:, None]
    T.x[i:i + len(w)] += w[:len(T.x) - i] * 10 ** (db / 20)


def wall(T, beat, fade=.012):
    """Everything stops here."""
    i = n_(beat * BEAT); f = n_(fade)
    T.x[i - f:i] *= np.linspace(1, 0, f)[:, None]; T.x[i:] = 0


class Track:
    def __init__(self, sec=LEN): self.x = np.zeros((n_(sec), 2))
    def add(self, y, at, db=0.0):
        i = n_(at); y = y[:max(0, len(self.x) - i)]; self.x[i:i + len(y)] += y * 10 ** (db / 20); return self


# ---------------------------------------------------------------- cuts from the takes

SHIFT = dict(western=-1, punk=2, voss=2, march=0, night=-5, menu=0)
PHASE = dict(western=.073, punk=.079, voss=.072, march=.062, night=.075, menu=.077)  # first beat of each file
_c = {}
def stem(song, part, semi=None):
    semi = SHIFT[song] if semi is None else semi
    if part == "drums": semi = 0
    k = (song, part, semi)
    if k not in _c:
        af = ["-af", f"rubberband=pitch={2 ** (semi / 12)}:pitchq=quality:formant=shifted:channels=together"] if semi else []
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(STEMS / song / (part + ".flac")), *af, "-ar", str(SR), "-ac", "2", "-f", "f32le", "-"], check=True, capture_output=True).stdout
        _c[k] = np.frombuffer(raw, "<f4").reshape(-1, 2).astype(float)
    return _c[k]
def clip(song, parts, beat, beats, fade_in=.004, fade_out=.03, semi=None, tail=0.0, nudge=0.0):
    """beats of a take from beat number `beat` (0 = first downbeat of the file); starts a hair early so the attack is whole."""
    a = max(0, n_(PHASE[song] + beat * BEAT + nudge)); b = a + n_(beats * BEAT + tail)
    x = sum(stem(song, p, semi)[a:b] for p in parts.split("+")).copy()
    i, o = max(n_(fade_in), 1), max(n_(fade_out), 1)
    x[:i] *= np.linspace(0, 1, i)[:, None]; x[-o:] *= (np.linspace(1, 0, o) ** 1.5)[:, None]
    return x


# ---------------------------------------------------------------- the score, shot by shot

B = lambda b: b * BEAT
A = "drums+bass+other+vocals"
NOTES = ["E3", "F#3", "G3", "A3", "B3", "C4", "D4", "E4"]
def droop(x, semis):
    """The pitch sinks while the note dies."""
    v = 2 ** (-semis / 12 * np.linspace(0, 1, len(x)) ** 1.6); p = np.cumsum(v)
    return np.stack([np.interp(p, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1)
def harp(beat, beats, tail=.0, hp=420): return filt(clip("voss", "other", beat, beats, .003, .06, tail=tail, nudge=-.004), "high", hp, 3)
# The state of the generator above at the drop, so that everything after it is the same however long the talking is.
FROM_DROP = 25380316463880911908330977874625524625


def build():
    bed, hit, band, air = Track(), Track(), Track(), Track()
    # 1 card: a low E that swells into the city
    bed.add(filt(pad(["E1", "B1", "E2"], B(CITY), .6 * B(CITY), .1, 90, 420), "high", 28), 0, -9)
    bed.add(room(clip("night", "other+bass", 0, CITY, .9, .3), 3, .25)[:n_(B(CITY) + .27)] * np.linspace(.25, 1, n_(B(CITY) + .27))[:, None], 0, -10); air.add(swell(2.4, 3500), B(CITY) - 2.4, -15)
    bed.add(clip("menu", "bass+other", 0, CITY, .5, .1), 0, -9)
    # 2 city: wide and cold, the menu's guitar far away in it. E minor, then C for the last bar or less
    n = THRONE - CITY; two = 4 if n >= 8 else n - 4; one = n - two; c, m = CITY, CITY + one
    hit.add(boom(2.6, .9), B(c), -8); bed.add(room(pad(["E2", "B2", "E3", "G3", "F#4", "B4"], B(one) + .3, .02, 1.0, 420, 1500), 3.2, .45), B(c), -9); bed.add(room(pad(["C2", "G2", "E3", "G3", "D4", "B4"], B(two), .25, .3, 420, 1500), 3.2, .45), B(m), -9); hit.add(sub(75, 41.2, 2.6), B(c), -7)
    if one > 4: bed.add(room(clip("menu", "bass+other", 28 - one, one - 4, .004, .1), 2.8, .3), B(c), -3)
    bed.add(room(clip("menu", "bass+other", 28, 4, .004, .1), 2.8, .3), B(m - 4), -3); bed.add(room(clip("menu", "bass+other", 24, two, .02, .1), 2.8, .3), B(m), -3)
    bed.add(clip("night", "other", 28, one, .004, .25, tail=.2), B(c), -13); bed.add(clip("night", "other", 48, two, .02, .12), B(m), -13)
    for k in range(4 * n):  # a neon tube of an arpeggio, far back
        q = (("E4", "B3", "G4", "D4") if k < 4 * one else ("C4", "G3", "E4", "B3"))[k % 4]
        bed.add(room(pan(sweep(saw(hz(q), n_(.3)), 260 + 900 * np.exp(-np.arange(n_(.3)) / SR / .05) * (.4 + .6 * np.sin(np.pi * k / (4 * n)))) * decay(.3, .35), .5 * (-1) ** k), 2.4, .5, 5000), B(c + k / 4), -21)
    air.add(swell(1.2, 3500), B(THRONE) - 1.2, -17)
    # 3 Voss: one heavy chord, his harpsichord walking about on top of it. The phrase is six beats and must end on the jaw:
    # a longer shot holds the chord first, a shorter one joins the phrase later
    n = JAW - THRONE; own = min(n, 6)
    hit.add(boom(3), B(THRONE), -11); hit.add(braam(["E1", "E2", "B2"], min(3.4, B(n) - .3), 1000), B(THRONE), -12)
    bed.add(clip("voss", A, 120, 2 + n - own, .003, 1.0, tail=.6), B(THRONE), -4); bed.add(clip("voss", A, 30 - own, own, .003, .04), B(JAW - own), 1); bed.add(harp(30 - own, own), B(JAW - own), 3)
    for b, d in ((4, -9), (2, -8), (1, -10), (.5, -8)): hit.add(taiko(54, p=.15), B(JAW - b), d)
    # 4 jaw: his phrase ends on the metal
    bed.add(filt(pad(["C1", "C2", "G2", "B2"], B(2), .01, .06, 160, 500), "low", 900), B(JAW), -7); hit.add(taiko(48, hard=.4), B(JAW), -7); bed.add(room(harp(30, 1.6), 2.4, .5, 6000), B(JAW), 2); hit.add(ting(), B(JAW + 1), -5)
    # 5 gang: the band, held back; a boot on every beat
    n = BRUTE - GANG
    band.add(clip("punk", A, 152, n, .003, .02), B(GANG), 0); bed.add(clip("march", "bass+other", 24, min(n, 8), .02, .05), B(GANG), -4)
    for i in range(n): hit.add(taiko(50, p=(-.25, .25)[i % 2]), B(GANG + i), -8 + i * .4)
    # 6 the neck
    hit.add(boom(1.3, .7), B(BRUTE), -6); hit.add(braam(["E1", "E2", "A#2", "E3"], B(3.2), 1700, fall=-1), B(BRUTE), -8); band.add(clip("punk", "drums+bass+other", 166, 2.2, .003, .03), B(BRUTE), -1); band.add(gtr("E2", B(2.4)), B(BRUTE), -8); air.add(swell(B(2.05), 6000, .01), B(BRUTE), -13)
    for t in (bed, hit, air, band): wall(t, EDGE)
    for t in (bed, hit, band): ring(t, EDGE, -21, .35, 2.4)
    # 7 nothing, 8 one held note, and the guitar breathing in
    n = DROP - ABOVE; breath = min(2.4, B(n) - .1)
    hit.add(taiko(41, hard=.1), B(EDGE), -24)
    bed.add(filt(pad(["E1", "E2"], B(n) - .1, .02, .08, 120, 380, 7, .003), "high", 28), B(ABOVE), -5); hit.add(taiko(41, hard=.1), B(ABOVE), -10)
    air.add(clip("night", "other", 4, n, min(3.5, B(n) * .65), .06), B(ABOVE), -13); air.add(swell(breath, 8000, .02), B(DROP) - .06 - breath, -10)
    back = room(gtr("E2", 1.6), 2.2, .5, 5000)[:n_(min(2.6, B(n) - .06))][::-1]; back = back * (np.linspace(0, 1, len(back)) ** 2.2)[:, None]; back[-n_(.03):] *= np.linspace(1, 0, n_(.03))[:, None]; air.add(back, B(DROP) - .06 - len(back) / SR, -9)
    # from here to the end nothing depends on what came before, not even the random phases
    rng.bit_generator.state = {**rng.bit_generator.state, "state": {**rng.bit_generator.state["state"], "state": FROM_DROP}}
    # 9 the drop
    hit.add(boom(3), B(DROP), -5); hit.add(sub(115, 41.2, 2.0), B(DROP), -8)
    band.add(clip("punk", A, 8, 6, .003, .02), B(DROP), 0); band.add(gtr("E2", B(1)), B(DROP), -5)
    # 10 his chin: the same riff, heard from his chair, far off and coming closer, with his low brass under it
    a, b = n_(B(DROP + 4)), n_(B(DROP + 6)); far = np.concatenate([band.x[a - n_(.3):a], band.x[a:b]]); u = np.linspace(0, 1, len(far))
    band.x[a:b] = room(sweep(far, 900 + 2600 * u ** 2, 2), 1.6, .3, 4000)[n_(.3):n_(.3) + b - a]
    band.x[a - n_(.006):a] *= np.linspace(1, .5, n_(.006))[:, None]
    hit.add(braam(["E1", "E2", "B2"], 2.0, 1000), B(DROP + 4), -9); hit.add(boom(1.6, .8), B(DROP + 4), -11); air.add(swell(B(2), 5000, .02), B(DROP + 4), -14)
    for t in (band, hit): wall(t, DROP + 6)
    # 11 the floor goes; his guitar goes up with him, strings only behind it
    hang = room(gtr("E2", B(6)) * decay(B(6), 3.2)[:, None], 3.2, .8, 4500)[:n_(B(6) - .06)]; band.add(hang, B(DROP + 6), -5)
    hit.add(sub(95, 27, 2.0, .35), B(DROP + 6), -4); hit.add(boom(2.2, .8), B(DROP + 6), -8); air.add(strings_up(NOTES, B(6)), B(DROP + 6), -9)
    lift = clip("western", "other", 42, 6, 1.0, .05); lift = room(lift, 3, .6)[:n_(B(6) - .06)] * np.linspace(.35, 1.1, n_(B(6) - .06))[:, None]; air.add(lift, B(DROP + 6), 6)
    for k, q in enumerate(("E2", "G2", "A2", "B2")): band.add(room(gtr(q, B(1) - (.06 if k == 3 else 0)), 2.4, .5, 5000)[:n_(B(5.92 - 2 - k))], B(DROP + 8 + k), -15 + 2.5 * k)
    for b, d in ((DROP + 7, -16), (DROP + 8, -14), (DROP + 9, -12), (DROP + 10, -10), (DROP + 10.5, -11), (DROP + 11, -8), (DROP + 11.25, -10), (DROP + 11.5, -7), (DROP + 11.75, -8)): hit.add(taiko(46, hard=.3), B(b), d)
    # 12 everything, his world and the band's at once
    hit.add(boom(2.6), B(DROP + 12), -5); band.add(clip("punk", A, 104, 4, .003, .02), B(DROP + 12), .5); band.add(clip("voss", "other+vocals", 144, 4, .003, .02), B(DROP + 12), -3)
    for k in range(4): hit.add(snare(), B(DROP + 14.5 + k / 4), -10 + 2 * k)
    wall(band, DROP + 15.5); wall(hit, DROP + 15.5); ring(band, DROP + 15.5, -14, .2, 1.2)
    # 13 the biggest hit
    hit.add(boom(3.4, 1.3), B(DROP + 16), 1); hit.add(sub(140, 41.2, 1.4), B(DROP + 16), -5); hit.add(braam(["E1", "E2", "B2", "E3", "B3"], 1.5, 3400), B(DROP + 16), 0)
    band.add(gtr("E2", 1.34), B(DROP + 16), 0); band.add(clip("punk", "drums", 104, .7, .002, .2), B(DROP + 16), 3); band.add(clip("voss", A, 144, 2, .003, .02), B(DROP + 16), 3)
    for t in (band, hit, air): wall(t, DROP + 18)
    ring(band, DROP + 18, -23, .2, 1.4)
    # his phrase again, alone, in a hurry, and it does not hold its pitch. Then his line has the room to itself
    for b, src, n, d in ((DROP + 18, 28.51, .30, 0), (DROP + 18.25, 29.26, .30, 0), (DROP + 18.5, 30.0, 1.3, 1.6)):
        x = harp(src, n); bed.add(room(droop(x, d) if d else x, 1.8, .45, 6000), B(b), -4)
    # 14 home: C, D and the chord the menu starts on; band, harpsichord and the menu's own guitar
    for b, src in ((AWAY, 226), (AWAY + 2, 230)): band.add(clip("western", "bass+other", src, 2, .004, .06), B(b), -4); hit.add(taiko(52), B(b), -7)
    band.add(clip("punk", "drums", 110, 3.95, .003, .05), B(AWAY), -8); air.add(swell(B(2), 6000, .02), B(AWAY + 2), -11)
    band.add(gtr("C2", B(2)), B(AWAY), -8); band.add(gtr("D2", B(2) - .05), B(AWAY + 2), -7)
    hit.add(boom(3.4, 1.1), B(AWAY + 4), -4); hit.add(sub(90, 41.2, 3), B(AWAY + 4), -9); band.add(clip("western", A, 48, 1.8, .003, 1.0, tail=.2), B(AWAY + 4), -5); band.add(clip("punk", "drums", 104, .8, .002, .4), B(AWAY + 4), -3)
    bed.add(clip("menu", "other", 32, 6, .01, 2.5), B(AWAY + 4), 0); band.add(room(gtr("E2", 3.2) * decay(3.2, 4)[:, None], 3, .4), B(AWAY + 4), -7)
    bed.add(room(pad(["E2", "B2", "E3", "G3", "F#4", "B4"], 4.0, .01, 3.3, 600, 1400), 3, .4), B(AWAY + 4), -5)
    return {"bed": bed.x, "hit": hit.x, "band": band.x, "air": air.x}


def voss_on(bed, hit):
    """His chord, his harpsichord on top of it, and the metal: the shots of the throne and the jaw."""
    n = JAW - THRONE; own = min(n, 6)
    hit.add(boom(3), B(THRONE), -9); hit.add(braam(["E1", "E2", "B2"], min(3.4, B(n) - .3), 1000), B(THRONE), -10)
    bed.add(clip("voss", A, 120, 2 + n - own, .003, 1.0, tail=.6), B(THRONE), -4); bed.add(clip("voss", A, 30 - own, own, .003, .04), B(JAW - own), 1); bed.add(harp(30 - own, own), B(JAW - own), 3)
    for b, d in ((2, -8), (1, -10), (.5, -8)): hit.add(taiko(54, p=.15), B(JAW - b), d)
    bed.add(filt(pad(["C1", "C2", "G2", "B2"], B(2), .01, .06, 160, 500), "low", 900), B(JAW), -7); hit.add(taiko(48, hard=.4), B(JAW), -7); bed.add(room(harp(30, 1.6), 2.4, .5, 6000), B(JAW), 2); hit.add(ting(), B(JAW + 1), -5)


def build_skate():
    """The band is there from the first frame, stops for Voss, and has the ramp to itself."""
    bed, hit, band, air = Track(), Track(), Track(), Track()
    # the card: the riff from under the street, coming up through it
    far = clip("punk", A, 40, RUN, .003, .004); u = np.linspace(0, 1, len(far))
    band.add(sweep(far, 260 + 1500 * u ** 1.6) * (.6 + .5 * u)[:, None], 0); hit.add(boom(2.2, .8), 0, -9); hit.add(sub(70, 41.2, 2.2), 0, -10); air.add(swell(1.6, 5000), B(RUN) - 1.6, -12)
    # the city: all of it
    band.add(clip("punk", A, 40 + RUN, THRONE - RUN, .003, .02), B(RUN)); band.add(gtr("E2", B(1.5)), B(RUN), -7); hit.add(boom(2.6), B(RUN), -7); hit.add(sub(110, 41.2, 1.6), B(RUN), -9)
    for b in range(RUN + 2, THRONE, 2): hit.add(taiko(46, p=(-.2, .2)[b // 2 % 2]), B(b), -9)
    air.add(swell(1.2, 5000), B(THRONE) - 1.2, -13)
    for t in (band, hit): wall(t, THRONE)
    ring(band, THRONE, -13, .3, 2.0)
    voss_on(bed, hit)
    # the Razorbacks: the band again, held back, waiting
    n = EDGE - GANG
    band.add(clip("punk", A, 152, n, .003, .02), B(GANG), 0); bed.add(clip("march", "bass+other", 24, min(n, 8), .02, .05), B(GANG), -4); hit.add(boom(1.6, .7), B(GANG), -10)
    for i in range(n): hit.add(taiko(50, p=(-.25, .25)[i % 2]), B(GANG + i), -8 + i * .5)
    hit.add(ting(2637.0, 1.6, -.3), B(EDGE - 2), -9); air.add(swell(B(2), 6000, .01), B(EDGE - 2), -13)
    for t in (bed, hit, air, band): wall(t, EDGE)
    for t in (bed, hit, band): ring(t, EDGE, -19, .35, 2.4)
    # nothing, and somebody breathing in
    hit.add(taiko(41, hard=.1), B(EDGE), -16); hit.add(taiko(41, hard=.1), B(EDGE + 1), -14); bed.add(filt(pad(["E1", "E2"], B(2) - .08, .02, .06, 120, 380, 7, .003), "high", 28), B(EDGE), -9)
    air.add(swell(1.0, 8000, .02), B(DROP) - 1.06, -10); back = room(gtr("E2", 1.2), 2.2, .5, 5000)[:n_(1.1)][::-1]; back = back * (np.linspace(0, 1, len(back)) ** 2.2)[:, None]; back[-n_(.03):] *= np.linspace(1, 0, n_(.03))[:, None]; air.add(back, B(DROP) - .06 - len(back) / SR, -9)
    # the drop
    hit.add(boom(3), B(DROP), -3); hit.add(sub(115, 41.2, 2.0), B(DROP), -6); band.add(clip("punk", A, 8, 6, .003, .02), B(DROP), 0); band.add(gtr("E2", B(1)), B(DROP), -5)
    for b in (1, 2, 3): hit.add(taiko(48, p=(-.2, .2)[b % 2]), B(DROP + b), -7)
    # the catch: the world goes under water for one beat, and what comes out of it is louder
    a, b = n_(B(DROP + 4)), n_(B(DROP + 5)); u = np.linspace(0, 1, b - a); band.x[a:b] = room(sweep(band.x[a:b], 420 + 500 * u ** 2, 2), 2.2, .5, 3000)[:b - a]; hit.add(sub(95, 30, 1.2, .3), B(DROP + 4), -6); wall(hit, DROP + 5)
    band.add(gtr("B2", B(1)), B(DROP + 5), -7)
    for k in range(4): hit.add(snare(), B(DROP + 5 + k / 4), -13 + 2 * k)
    # on the horn: his world and the band's at once
    hit.add(boom(2.6), B(DROP + 6), -3); band.add(clip("punk", A, 104, 4, .003, .02), B(DROP + 6), 1); band.add(clip("voss", "other+vocals", 144, 4, .003, .02), B(DROP + 6), -3); hit.add(taiko(48), B(DROP + 7), -6)
    hit.add(boom(1.6, .8), B(DROP + 8.5), -4); hit.add(ting(3520.0, 1.2, .2), B(DROP + 8.5), -4)
    for t in (band, hit): wall(t, DROP + 9.25); ring(t, DROP + 9.25, -14, .2, 1.2)
    # wheels on wood
    hit.add(boom(3.0, 1.3), B(DROP + 9.5), 1); hit.add(sub(140, 41.2, 1.2), B(DROP + 9.5), -5); hit.add(braam(["E1", "E2", "B2", "E3", "B3"], 1.0, 3400), B(DROP + 9.5), 0); band.add(gtr("E2", .5), B(DROP + 9.5), 0); band.add(clip("punk", "drums", 104, .5, .002, .1), B(DROP + 9.5), 3)
    for t in (band, hit, air): wall(t, LAP)
    ring(hit, LAP, -14, .3, 1.8); ring(band, LAP, -20, .2, 1.4)
    # his phrase again, alone, in a hurry, and it does not hold its pitch
    for b, src, n, d in ((LAP, 28.51, .30, 0), (LAP + .25, 29.26, .30, 0), (LAP + .5, 30.0, 1.3, 1.6)):
        x = harp(src, n); bed.add(room(droop(x, d) if d else x, 1.8, .45, 6000), B(b), -4)
    # home, with the band this time
    band.add(clip("punk", A, 104, 4, .003, .02), B(AWAY), -5); band.add(gtr("C2", B(2)), B(AWAY), -7); band.add(gtr("D2", B(2) - .05), B(AWAY + 2), -6); air.add(swell(B(2), 7000, .02), B(AWAY + 2), -9)
    for k in range(4): hit.add(snare(), B(TITLE - 1 + k / 4), -12 + 2 * k)
    for t in (band, hit): wall(t, TITLE - .12)
    hit.add(boom(3.4, 1.2), B(TITLE), -1); hit.add(sub(90, 41.2, 3), B(TITLE), -7); band.add(clip("western", A, 48, 1.8, .003, 1.0, tail=.2), B(TITLE), -5); band.add(clip("punk", "drums", 104, .8, .002, .4), B(TITLE), 0)
    bed.add(clip("menu", "other", 32, 6, .01, 2.5), B(TITLE), 0); band.add(room(gtr("E2", 3.2) * decay(3.2, 4)[:, None], 3, .4), B(TITLE), -5)
    bed.add(room(pad(["E2", "B2", "E3", "G3", "F#4", "B4"], 4.0, .01, 3.3, 600, 1400), 3, .4), B(TITLE), -5)
    return {"bed": bed.x, "hit": hit.x, "band": band.x, "air": air.x}


def build_flare():
    """As the cut "skate", with more under it: every piece of the name has its blow, the flip its breath, there is a hole before
    the jump and one long rise over it, and the title falls in two."""
    bed, hit, band, air = Track(), Track(), Track(), Track()
    # the card: the riff under the street; the puddle, the diamond, three blows, and all of it goes up
    far = clip("punk", A, 40, RUN, .003, .004); u = np.linspace(0, 1, len(far))
    band.add(sweep(far, 240 + 1100 * u ** 1.5) * (.6 + .4 * u)[:, None], 0); hit.add(sub(70, 41.2, 1.4), 0, -12)
    hit.add(boom(2.0, .8), B(1), -6); air.add(swell(B(.5), 7000, .01), B(1), -10); hit.add(ting(3520.0, 1.6, 0), B(1.5), -4); hit.add(sub(110, 55, .8), B(1.5), -8)
    hit.add(taiko(60, p=-.2), B(2), -3); hit.add(taiko(66, p=.2), B(4), -2); hit.add(boom(1.4, .6), B(4), -8)
    hit.add(boom(2.6, 1.1), B(3), -1); hit.add(braam(["E1", "E2", "B2", "E3"], B(1.7), 3000), B(3), -4); hit.add(sub(120, 41.2, 1.4), B(3), -5)
    air.add(swell(B(1.4), 8000, .01), B(RUN - 1.9), -9); hit.add(snare(), B(RUN - .5), -4)
    # the city: all of it, and a blow for every second frame of light
    band.add(clip("punk", A, 44, THRONE - RUN, .003, .02), B(RUN)); band.add(gtr("E2", B(1.5)), B(RUN), -6); hit.add(boom(2.8, 1.1), B(RUN), -4); hit.add(sub(120, 41.2, 1.6), B(RUN), -7)
    for b in range(RUN + 1, THRONE - 3): hit.add(taiko(46, p=(-.2, .2)[b % 2]), B(b), -10 + (b % 2) * 2)
    hit.add(ting(2637.0, 1.4, .3), B(RUN + 4.42), -7)
    # the flip: the band goes under for as long as he hangs there, and comes up where he lands
    a, b = n_(B(THRONE - 3) + .36), n_(B(THRONE - 1)); u = np.linspace(0, 1, b - a); pre = n_(.2)
    band.x[a:b] = room(sweep(band.x[a - pre:b], np.concatenate([np.full(pre, 3000.0), 300 + 500 * u ** 3]), 2), 2.0, .45, 3000)[pre:pre + b - a]
    air.add(swell(b / SR - a / SR, 9000, .01), a / SR, -8); hit.add(boom(2.0, .9), B(THRONE - 1), -3); band.add(gtr("B2", B(1)), B(THRONE - 1), -7)
    air.add(swell(B(1), 8000, .01), B(THRONE - 1), -8)
    for t in (band, hit): wall(t, THRONE)
    ring(band, THRONE, -13, .3, 2.0)
    voss_on(bed, hit)
    hit.add(sub(100, 32.7, 2.4), B(THRONE), -6); hit.add(boom(2.4, 1.0), B(JAW), -5); hit.add(braam(["C1", "C2", "G2"], 1.2, 2200), B(JAW), -8)  # the word
    for k in (1, 2): hit.add(boom(1.4, .5), B(THRONE + k), -16)
    # the Razorbacks: boots and iron first, then the band under them
    n = EDGE - GANG
    band.add(clip("punk", A, 152, n, .003, .02), B(GANG), 0); bed.add(clip("march", "bass+other", 24, min(n, 8), .02, .05), B(GANG), -3); hit.add(boom(1.6, .7), B(GANG), -8)
    a, b = n_(B(GANG)), n_(B(GANG + 2)); u = np.linspace(0, 1, b - a); band.x[a:b] = sweep(band.x[a:b], 500 + 2500 * u ** 2)
    for i in range(n): hit.add(taiko(50, p=(-.25, .25)[i % 2]), B(GANG + i), -8 + i * .6)
    hit.add(ting(2637.0, 1.6, -.3), B(LIT), -7); air.add(swell(B(2), 6000, .01), B(EDGE - 2), -12)
    for t in (bed, hit, air, band): wall(t, EDGE)
    for t in (bed, hit, band): ring(t, EDGE, -19, .35, 2.4)
    # nothing, and somebody breathing in
    hit.add(taiko(41, hard=.1), B(EDGE), -16); hit.add(taiko(41, hard=.1), B(DROP - 1), -14); bed.add(filt(pad(["E1", "E2"], B(DROP - EDGE) - .08, .02, .06, 120, 380, 7, .003), "high", 28), B(EDGE), -9)
    air.add(swell(1.0, 8000, .02), B(DROP) - 1.06, -10); back = room(gtr("E2", 1.2), 2.2, .5, 5000)[:n_(1.1)][::-1]; back = back * (np.linspace(0, 1, len(back)) ** 2.2)[:, None]; back[-n_(.03):] *= np.linspace(1, 0, n_(.03))[:, None]; air.add(back, B(DROP) - .06 - len(back) / SR, -9)
    # the drop: two bars' worth of band in two and a half beats, pushing
    hit.add(boom(3), B(DROP), -2); hit.add(sub(115, 41.2, 1.6), B(DROP), -5); band.add(clip("punk", A, 8, 2.5, .003, .006), B(DROP), 0); band.add(gtr("E2", B(1)), B(DROP), -4); band.add(gtr("G2", B(1)), B(DROP + 1), -6); band.add(gtr("A2", B(.5)), B(DROP + 2), -5)
    for k in range(10): hit.add(taiko(48 + 2 * k, p=(-.25, .25)[k % 2]), B(DROP + k / 4), -13 + k * .9)
    for k in range(4): hit.add(snare(), B(DROP + 1.5 + k / 4), -12 + 2 * k)
    # and out: a beat of nothing but wheels, and the tail of the board
    for t in (band, hit, air, bed): wall(t, DROP + 2.5, .006)
    ring(band, DROP + 2.5, -22, .25, 1.6)
    # he hangs there: a floor that falls away, strings going up with him, a drum like a heart, then not like a heart
    up = DROP + 3.4; rise = B(DROP + 8 - up) - .05
    hit.add(sub(90, 27, 2.4, .4), B(up), -4); air.add(strings_up(NOTES, rise), B(up), -5); lift = room(clip("western", "other", 42, 4.6, .8, .05), 3, .6)[:n_(rise)]; air.add(lift * np.linspace(.3, 1.2, len(lift))[:, None], B(up), 5)
    for b, d in ((4, -11), (4.33, -15), (5, -10), (5.33, -14), (6, -9), (6.5, -9), (7, -7), (7.25, -8), (7.5, -6), (7.75, -5)): hit.add(taiko(44, hard=.4), B(DROP + b), d)
    for k in range(8): hit.add(snare(), B(DROP + 7 + k / 8), -17 + 1.6 * k)
    for q, b in (("E2", 5), ("G2", 6), ("B2", 7)): band.add(room(gtr(q, B(1) - (.05 if b == 7 else 0)), 2.4, .5, 5000)[:n_(B(8 - b) - .05)], B(DROP + b), -16 + 3 * (b - 5))
    air.add(swell(B(1) - .04, 9000, .01), B(DROP + 7), -7)
    for t in (band, hit, air): wall(t, DROP + 7.94, .01)
    # on the horn: everything there is
    hit.add(boom(3.0, 1.2), B(DROP + 8), 0); hit.add(sub(130, 41.2, 1.6), B(DROP + 8), -4); band.add(clip("punk", A, 104, 4, .003, .02), B(DROP + 8), 2); band.add(clip("voss", "other+vocals", 144, 4, .003, .02), B(DROP + 8), -2); band.add(gtr("E2", B(1)), B(DROP + 8), -3); band.add(gtr("G2", B(1)), B(DROP + 9), -4); band.add(gtr("A2", B(.5)), B(DROP + 10), -3)
    for k in range(5): hit.add(taiko(48, p=(-.2, .2)[k % 2]), B(DROP + 8.5 + k / 2), -7 + k)
    # it goes: the light, and a hole behind it
    hit.add(boom(3.2, 1.3), B(DROP + 10.5), 2); hit.add(braam(["E1", "E2", "B2", "E3"], 1.3, 4200), B(DROP + 10.5), 0); hit.add(ting(3520.0, 1.4, .2), B(DROP + 10.5), -2); hit.add(snare(1.0), B(DROP + 10.5), -2)
    for t in (band,): wall(t, DROP + 11.25)
    air.add(swell(B(.7), 9000, .01), B(DROP + 11.25), -8)
    # wheels on wood
    hit.add(boom(3.2, 1.3), B(DROP + 12), 2); hit.add(sub(140, 41.2, 1.2), B(DROP + 12), -4); hit.add(braam(["E1", "E2", "B2", "E3", "B3"], 1.0, 3400), B(DROP + 12), 0); band.add(gtr("E2", .65), B(DROP + 12), 1); band.add(clip("punk", "drums", 104, .95, .002, .06), B(DROP + 12), 3)
    for t in (band, hit, air): wall(t, LAP)
    ring(hit, LAP, -14, .3, 1.8); ring(band, LAP, -20, .2, 1.4)
    # his phrase again, alone, in a hurry, and it does not hold its pitch
    for b, src, n, d in ((LAP, 28.51, .30, 0), (LAP + .25, 29.26, .30, 0), (LAP + .5, 30.0, 1.3, 1.6)):
        x = harp(src, n); bed.add(room(droop(x, d) if d else x, 1.8, .45, 6000), B(b), -4)
    # home, with the band, and a run-up to the name
    n = TITLE - AWAY; band.add(clip("punk", A, 104, n, .003, .02), B(AWAY), -4); band.add(gtr("C2", B(2)), B(AWAY), -6); band.add(gtr("D2", B(n - 2) - .05), B(AWAY + 2), -5); air.add(swell(B(2), 8000, .02), B(TITLE - 2), -8)
    for k in range(4): hit.add(snare(), B(TITLE - 1 + k / 4), -11 + 2 * k)
    for t in (band, hit): wall(t, TITLE - .25)
    # SHOEMONEY. NEON GRIND. And the board
    hit.add(boom(3.0, 1.2), B(TITLE), 0); hit.add(sub(110, 41.2, 1.2), B(TITLE), -5); hit.add(braam(["E1", "E2", "B2"], 1.0, 2600), B(TITLE), -5); band.add(gtr("E2", B(1) - .02), B(TITLE), -2); band.add(clip("punk", "drums", 104, .95, .002, .05), B(TITLE), 1)
    hit.add(boom(3.6, 1.4), B(TITLE + 1), 3); hit.add(sub(130, 41.2, 2.6), B(TITLE + 1), -3); hit.add(braam(["E1", "E2", "B2", "E3", "B3"], 1.6, 3800), B(TITLE + 1), -2); band.add(clip("western", A, 48, 1.8, .003, 1.0, tail=.2), B(TITLE + 1), -4); band.add(room(gtr("E2", 3.2) * decay(3.2, 4)[:, None], 3, .4), B(TITLE + 1), -3); band.add(clip("punk", "drums", 104, .8, .002, .4), B(TITLE + 1), 2)
    bed.add(clip("menu", "other", 32, 6, .01, 2.5), B(TITLE), 0); hit.add(taiko(60, hard=1.2), B(TITLE + 2), -3)
    bed.add(room(pad(["E2", "B2", "E3", "G3", "F#4", "B4"], 4.0, .01, 3.3, 600, 1400), 3, .4), B(TITLE + 1), -5)
    return {"bed": bed.x, "hit": hit.x, "band": band.x, "air": air.x}


def heart(size=1.0, far=0.0):
    """Two beats of a heart from inside the chest."""
    n = n_(.75); x = np.zeros(n)
    for at, f, g, t60 in ((0, 46, 1.0, .20), (.21, 58, .62, .15)):
        i = n_(at); m = n - i; t = np.arange(m) / SR
        x[i:] += g * sine(f * (1 + .8 * np.exp(-t / .012)), m) * 10 ** (-3 * t / t60) * np.minimum(t / .004, 1)
    x = np.tanh(2.2 * size * x) * .8; x = filt(x, "low", 420 - 260 * far)
    return room(pan(x, 0), 1.2, .10 + .3 * far, 700)


def iron(f=190, sec=1.6, hard=1.0, p=0.0):
    """A blow on something made of iron: not tuned to anything."""
    n = n_(sec); t = np.arange(n) / SR
    x = sum(g * sine(f * q, n, .13 * k) * decay(sec, t60) for k, (q, g, t60) in enumerate(((1, 1, 1.1), (1.483, .8, .9), (2.09, .7, .7), (2.76, .55, .5), (3.41, .5, .4), (4.87, .4, .25), (6.3, .3, .16), (8.9, .25, .1))))
    x = np.tanh(1.8 * hard * x * .5) + filt(rng.standard_normal(n), "band", (700, 7000)) * decay(sec, .05) * .6 * hard
    return room(pan(x * .5, p), 2.2, .28, 6500)


def engine_note(sec, f0=38, f1=52):
    """The truck, as the music has it: a low saw that leans on you."""
    n = n_(sec); f = np.linspace(f0, f1, n) * (1 + .02 * np.sin(np.arange(n) / SR * 2 * np.pi * 7)); x = unison(f, n, 5, 22, .7) + .6 * unison(f * 2.01, n, 3, 14, .9)
    return np.tanh(1.8 * sweep(x, np.linspace(180, 900, n))) * .4


def fall(sec, f0=1500, f1=60):
    """Everything goes down at once."""
    n = n_(sec); u = np.linspace(0, 1, n); f = f0 * (f1 / f0) ** (u ** .7)
    return sweep(unison(f, n, 7, 30, 1.0), f * 5 + 200) * (env(sec, .01, .05) * (1 - .5 * u))[:, None] * .35


def build_director():
    """A heart, a hunt, two silences. The first eleven beats belong to the logo and can be played alone (intro/studio.tscn)."""
    bed, hit, band, air = Track(), Track(), Track(), Track()
    # the logo: steel moving in the dark, a lamp that wakes, and both halves lock
    bed.add(filt(pad(["E1", "B1"], B(6), 1.6, .05, 60, 260), "high", 28), 0, -10); air.add(room(clip("night", "other", 2, 6, 1.5, .05), 3, .5)[:n_(B(6))], 0, -20)
    for b, f, d, q in ((.0, 71, -13, -.6), (1.1, 83, -15, .5), (2.0, 64, -11, 0), (3.2, 92, -16, .6), (4.0, 58, -8, -.2)): hit.add(filt(iron(f, 2.2, .5, q), "low", 900), B(b), d)
    n = n_(B(1.9)); lamp = pan(sine(np.linspace(110, 220, n), n) * np.linspace(0, 1, n) ** 2, 0) + .4 * unison(np.linspace(110, 220, n), n, 5, 9) * (np.linspace(0, 1, n) ** 3)[:, None]; bed.add(lamp * env(B(1.9), .1, .1)[:, None], B(2), -17)
    air.add(swell(B(2) - .02, 7000, .008), B(4), -5); bed.add(strings_up(["E3", "F3", "G3", "G#3"], B(2) - .02), B(4), -8)
    for t in (bed, air): wall(t, 5.92, .004)
    hit.add(boom(3.6, 1.5), B(6), 3); hit.add(iron(98, 3.2, 1.6), B(6), 3); hit.add(iron(147, 2.6, 1.3, .3), B(6) + .035, -3); hit.add(sub(140, 32.7, 2.6), B(6), -1); hit.add(braam(["E1", "E2", "B2", "E3"], 2.6, 3000), B(6), -3)
    bed.add(room(pad(["E2", "B2", "E3", "F#3", "B3"], B(4.2), .02, 1.6, 500, 1500), 3, .5), B(6), -9)
    for k in range(3): hit.add(iron(330 + 55 * k, .9, .5, (k - 1) * .4), B(7.5 + .25 * k), -13)
    # the first beat of the film is the last sound of the logo
    for t in (bed, air, band): wall(t, 10, .6)
    hit.add(heart(1.2), B(10), 0)
    # a cold open at full force, and the wall it runs into
    n = BLACK - COLD
    band.add(clip("punk", A, 40, n, .003, .003), B(COLD), 1); band.add(gtr("E2", B(BLOWN - COLD)), B(COLD), -5); band.add(gtr("B2", B(BLACK - BLOWN)), B(BLOWN), -4); hit.add(braam(["E1", "E2", "B2", "E3"], 1.8, 3400), B(COLD), 0); hit.add(boom(2.6, 1.3), B(COLD), 2); hit.add(boom(2.0, 1.0), B(BLOWN), 0)
    for k in range(int(n * 4)): hit.add(taiko(48 if k % 8 in (0, 3, 6) else 80, hard=1.2, p=(-.35, .35)[k % 2]), B(COLD + k / 4), -5 if k % 8 in (0, 3, 6) else -11)
    bed.add(engine_note(B(BLOWN - COLD), 48, 84), B(COLD), -7); air.add(swell(B(BLACK - BLOWN) - .004, 11000, .003), B(BLOWN), -3)
    for t in (band, bed, hit, air): wall(t, BLACK, .003)
    # rain: nothing but him
    hit.add(heart(1.2), B(BLACK + .75), -2); hit.add(heart(1.0, .3), B(RAIN + 1), -3)
    n = n_(B(PALM + .5 - RAIN)); u = np.linspace(0, 1, n); bed.add(pan(sine(np.linspace(1900, 620, n), n) * u ** 2 * .3, 0) * env(n / SR, .3, .01)[:, None], B(RAIN), -20)
    drop = B(PALM + .5); hit.add(room(ting(1318.5, 2.6, 0), 4.0, .6), drop, 1); hit.add(sub(70, 41.2, 1.8), drop, -6)
    bed.add(filt(pad(["E1", "E2"], B(OUT - PALM), .4, .4, 90, 300, 7, .002), "high", 28), B(PALM + .5), -9)
    hit.add(ting(2637, 1.8, -.2), B(EYES + 1), -7); hit.add(heart(1.3), B(EYES + 1), 0); air.add(swell(B(1.5) - .03, 5000, .01), B(OUT - 1.5), -9)
    # the city goes out, a tower on every beat
    n = STREET - OUT
    bed.add(room(pad(["E1", "E2", "B2", "G3"], B(n), .5, .6, 200, 800), 3.4, .5), B(OUT), -9); bed.add(room(clip("night", "other+bass", 28, n, .8, .5), 3, .4), B(OUT), -12); hit.add(boom(2.2, .8), B(OUT), -8)
    for k in np.arange(0, n - .6, .5): k = int(k * 2); hit.add(room(filt(iron(52 + 6 * (k * 5 % 4), 1.4, .7, (-.6, .5, -.2, .7)[k % 4]), "low", 700), 2.6, .5), B(OUT + .5 + k / 2), -6 + .3 * k)
    air.add(swell(B(1.5), 6000, .01), B(STREET - 1.5), -11)
    # his streets on the drum, his sky like a lid, his jaw
    hit.add(boom(2.6, 1.0), B(STREET), -3); hit.add(braam(["E1", "E2", "B2"], 2.0, 1300), B(STREET), -7)
    for k in range(int((JAW - STREET) * 2)): hit.add(taiko(56 if k % 2 == 0 else 74, p=(-.4, .4)[k % 2]), B(STREET + k / 2), -7 + .25 * k); hit.add(iron(240, .5, .6, (.5, -.5)[k % 2]), B(STREET + k / 2), -17 + .3 * k)
    bed.add(clip("voss", "bass+other", 30 - (JAW - STREET), JAW - STREET, .01, .05), B(STREET), -5); bed.add(engine_note(B(JAW - LID), 41, 62), B(LID), -9); air.add(swell(B(JAW - LID) - .02, 9000, .008), B(LID), -5)
    for t in (bed, hit, air): wall(t, JAW)
    hit.add(boom(3.2, 1.3), B(JAW), 2); hit.add(iron(110, 3.0, 1.5), B(JAW), 0); hit.add(sub(130, 32.7, 2.4), B(JAW), -3); hit.add(ting(5274, 2.2, .1), B(JAW) + .02, -5)
    # out of the fog: boots, iron on the ground, and then the lamps
    n = STILL - FOG
    for k in range(int(n)): hit.add(taiko(47, p=(-.25, .25)[k % 2]), B(FOG + k), -8 + .5 * k); hit.add(filt(iron(70, .5, .4), "low", 500), B(FOG + k) + .02, -13 + .4 * k)
    bed.add(engine_note(B(n), 34, 46), B(FOG), -12); bed.add(clip("march", "bass+other", 24, min(n, 8), .3, .05), B(FOG), -6); band.add(sweep(clip("punk", "bass+drums", 152, n, .01, .01), np.linspace(160, 1200, n_(B(n)))), B(FOG), -7)
    hit.add(braam(["E1", "E2", "A#2"], 2.6, 2400), B(LAMPS), -1); hit.add(boom(2.6, 1.1), B(LAMPS), -2); air.add(swell(B(2) - .01, 9000, .006), B(STILL - 2), -4)
    for t in (bed, hit, air, band): wall(t, STILL, .005)
    # the first silence. One foot on the board
    hit.add(heart(1.1, .2), B(CLACK - .25), -6)
    hit.add(boom(2.0, .9), B(LOOSE - 1), 0); hit.add(iron(82, 2.0, 1.4), B(LOOSE - 1), 0); hit.add(taiko(50), B(LOOSE - .5), -3); hit.add(taiko(50), B(LOOSE - .25), -1)
    # drums: a hunt
    for b in np.arange(LOOSE, BLAZE + .01, .25):
        k = int(round((b - LOOSE) * 4)); big = k % 8 in (0, 3, 6)
        hit.add(taiko(48 if big else 82, hard=1.2 if big else .8, p=(-.35, .35, -.1, .5)[k % 4]), B(b), (-4 if big else -13) + 1.2 * (b - LOOSE) / (BLAZE - LOOSE) * 2)
        if k % 8 == 4: hit.add(snare(), B(b), -8)
        if k % 16 in (7, 13): hit.add(iron(210, .6, .9, .4), B(b), -12)
    n = GRIND - LOOSE
    bed.add(engine_note(B(4), 36, 55), B(LOOSE), -9); bed.add(engine_note(B(n - 4), 41, 58), B(HUNT), -13); hit.add(boom(3, 1.2), B(LOOSE), 1); hit.add(sub(120, 41.2, 1.6), B(LOOSE), -4)
    band.add(clip("punk", "bass+other", 40, 4, .003, .02), B(LOOSE), -4); band.add(clip("punk", A, 44, GRIND - HUNT, .003, .02), B(HUNT), -2); band.add(clip("punk", A, 104, 4, .003, .02), B(GRIND), 0); band.add(clip("punk", A, 8, 12, .003, .02), B(PARRY), 0)
    for b, q in ((HUNT, "E2"), (HUNT + 4, "G2"), (HUNT + 8, "A2"), (GRIND, "B2"), (PARRY, "E2"), (LEAP, "G2"), (ANSWER, "B2")): band.add(gtr(q, B(1.4)), B(b), -7); hit.add(boom(2.0, .8), B(b), -5)
    hit.add(iron(300, 2.0, 1.6), B(PARRY + 2), 1); hit.add(taiko(60, hard=1.4), B(LEAP + 2.5), 1); hit.add(iron(160, 1.6, 1.6), B(ANSWER + 2), 2); hit.add(boom(2.4, 1.1), B(ANSWER + 2), 1); [hit.add(boom(1.4, .7), B(b), -4) for b in (LOOSE + 1, LOOSE + 2, LOOSE + 3, HUNT + 3, HUNT + 4, GRIND + 2.5)]; hit.add(fall(B(.9)), B(HUNT + 6.6), -10)
    air.add(swell(B(2) - .02, 8000, .01), B(BLAZE - 2), -8)
    # he rides on; it goes up behind him
    n = BOX - BLAZE; hit.add(boom(2.4, 1.0), B(BLAZE), -2); hit.add(iron(180, 1.8, 1.7), B(JAM), 0); hit.add(boom(1.8, .9), B(JAM), -2); air.add(filt(swell(B(BOX - JAM) - .02, 12000, .01), 'high', 2500), B(JAM), -9); band.add(sweep(clip("punk", A, 152, n, .003, .02), np.linspace(700, 5000, n_(B(n)))), B(BLAZE), -3); bed.add(engine_note(B(n), 48, 30), B(BLAZE), -10); air.add(fall(B(1.4), 900, 90), B(BOX - 1.5), -8); air.add(swell(B(1.5) - .02, 9000, .008), B(BOX - 1.5), -6)
    for t in (band, bed, hit, air): wall(t, BOX, .006)
    hit.add(boom(4.0, 1.7), B(BOX), 4); hit.add(sub(150, 30, 3.0), B(BOX), 0); hit.add(iron(74, 3.0, 1.8), B(BOX), 0); hit.add(braam(["E1", "E2", "B2", "E3", "B3"], 2.4, 3800), B(BOX), 1); band.add(gtr("E2", B(3)), B(BOX), -3); bed.add(room(pad(["E2", "B2", "E3", "G3"], B(4), .02, 1.4, 700, 1800), 3, .5), B(BOX), -8)
    for t in (band, bed, air): wall(t, TOP, .5)
    # the ramp: the heart again, and it hurries
    n = PLUNGE - TOP; at, step = float(TOP), 1.0
    while at < PLUNGE - .1:
        hit.add(heart(1.1 + .06 * (at - TOP)), B(at), -4 + .6 * (at - TOP)); at += step; step = max(.5, step * .9)
    bed.add(filt(pad(["E1", "E2", "F2"], B(n), 1.0, .03, 120, 700, 9, .004), "high", 28), B(TOP), -10); air.add(strings_up(NOTES[:6], B(3.5) - .03), B(PLUNGE - 3.5), -7); air.add(swell(B(2.5) - .03, 8000, .01), B(PLUNGE - 2.5), -7)
    for t in (bed, hit, air): wall(t, PLUNGE)
    # down
    hit.add(boom(3.2, 1.4), B(PLUNGE), 2); hit.add(sub(130, 30, 2.0), B(PLUNGE), -2); band.add(clip("punk", A, 104, 3, .003, .004), B(PLUNGE), 1); band.add(gtr("E2", B(3)), B(PLUNGE), -4); air.add(strings_up(NOTES, B(3) - .01), B(PLUNGE), -4); air.add(swell(B(3) - .01, 10000, .006), B(PLUNGE), -2)
    for b in np.arange(PLUNGE, HANG, .25): hit.add(taiko(50 + 6 * (b - PLUNGE), p=(-.3, .3)[int(b * 4) % 2]), B(b), -7 + 2 * (b - PLUNGE)); hit.add(snare(), B(b), -20 + 4 * (b - PLUNGE))
    # off the lip on the bass, all the way round on three of them
    for t in (band, bed, hit, air): wall(t, HANG, .006)
    n = TURNS - HANG
    for k, b in enumerate((0, 1, 2)): hit.add(boom(2.2, 1.2), B(HANG + b), 2); hit.add(sub((110, 98, 130)[k], 30, 1.4), B(HANG + b), 0); hit.add(taiko(46, hard=1.3), B(HANG + b + .5), -3); hit.add(snare(), B(HANG + b + .5), -9)
    band.add(clip("punk", A, 40, n, .003, .004), B(HANG), 1); band.add(gtr("E2", B(n)), B(HANG), -4); air.add(swell(B(1.4) - .01, 9000, .006), B(TURNS - 1.4), -5)
    # the second silence is the sky: a bell from very far away and no floor
    for t in (band, bed, hit, air): wall(t, TURNS, .006)
    ring(band, TURNS, -18, .3, 3.0)
    bed.add(room(clip("western", "other", 42, 5, 1.2, .8), 4, .8)[:n_(B(KNOWS - TURNS))], B(TURNS), -14)
    hit.add(heart(1.5), B(KNOWS + 1.5), 2)
    air.add(swell(B(CRUSH + 1 - IMPACT + .5) - .01, 11000, .005), B(IMPACT - .5), 0); bed.add(strings_up(NOTES[:6], B(CRUSH + 1 - IMPACT) - .02), B(IMPACT), -5)
    for t in (band, bed, air, hit): wall(t, CRUSH + 1, .004)
    # his fist in the gold: the hit of the film, and what is left of it rings and falls down the steps
    x = CRUSH + 1
    hit.add(boom(4.0, 1.8), B(x), 5); hit.add(sub(160, 30, 2.6), B(x), 1); hit.add(iron(147, 3.0, 2.0), B(x), 2); hit.add(iron(221, 2.4, 1.6, .3), B(x) + .02, -1); hit.add(braam(["E1", "E2", "B2", "E3", "G#3"], 2.2, 4200), B(x), 1); band.add(gtr("E2", B(2.5)), B(x), -2)
    for k, (d, f) in enumerate(((.55, 1568), (.8, 1318.5), (1.0, 1976), (1.35, 1174.7), (1.75, 1568))): hit.add(ting(f, .9, (-.5, .4, -.2, .6, 0)[k]), B(x + d), -7 - k)
    # cut to black
    for t in (band, bed, air, hit): wall(t, DARK, .004)
    # nothing. Then the name, once
    hit.add(boom(4.2, 1.8), B(TITLE), 4); hit.add(iron(98, 3.6, 1.8), B(TITLE), 1); hit.add(sub(150, 30, 3.2), B(TITLE), 0); hit.add(braam(["E1", "E2", "B2", "E3", "B3"], 1.6, 3600), B(TITLE), 1); band.add(gtr("E2", 1.0) * decay(1.0, 1.6)[:, None], B(TITLE), -2)
    bed.add(clip("menu", "other", 32, 6, 1.2, 2.5), B(TITLE + 1.4), -6); bed.add(room(pad(["E2", "B2", "E3", "G3", "F#4", "B4"], 4.6, 1.6, 2.6, 500, 1200), 3, .4), B(TITLE + 1.4), -9)
    return {"bed": bed.x, "hit": hit.x, "band": band.x, "air": air.x}


# ---------------------------------------------------------------- levels

# picture cut -> loudness of that shot (RMS dBFS). This is the shape of the film.
# shot start in beats, loudness, and how many beats of it are measured (0: all of it)
SHAPE = [(0, -32, 0), (CITY, -20.5, 0), (THRONE, -19.5, 0), (JAW, -22, 0), (GANG, -20.5, 0), (BRUTE, -17.5, 0), (EDGE, -42, 0), (ABOVE, -27.1, 2), (DROP, -14.5, 0), (DROP + 4, -16, 0), (DROP + 6, -20.5, 0),
         (DROP + 12, -14.2, 0), (DROP + 15.5, -31, 0), (DROP + 16, -10.5, 0), (DROP + 18, -30, 4), (AWAY, -24.5, 0), (AWAY + 4, -18.5, 0)]
if SKATE:
    SHAPE = [(0, -21, 0), (RUN, -16.5, 0), (THRONE, -19.5, 0), (JAW, -22, 0), (GANG, -20, 0), (EDGE, -34, 0), (DROP, -13.8, 0), (DROP + 4, -20.5, 0), (DROP + 5, -15, 0), (DROP + 6, -13.2, 0), (DROP + 9.25, -28, 0), (DROP + 9.5, -10.5, 0),
             (LAP, -29, 4), (AWAY, -19, 0), (TITLE, -16.5, 0)]
if FLARE:
    SHAPE = [(0, -22, 0), (3, -17, 0), (RUN, -15.5, 0), (THRONE - 2.4, -21, 0), (THRONE - 1, -16, 0), (THRONE, -19, 0), (JAW, -19, 0), (GANG, -21.5, 0), (GANG + 2, -19, 0), (EDGE, -34, 0), (DROP, -13.2, 0), (DROP + 2.5, -44, 0),
             (DROP + 3.4, -24, 0), (DROP + 5, -20, 0), (DROP + 6, -17.5, 0), (DROP + 7, -15, 0), (DROP + 7.94, -40, 0), (DROP + 8, -11.8, 0), (DROP + 10.5, -10.8, 0), (DROP + 11.25, -26, 0), (DROP + 12, -10.2, 0),
             (LAP, -29, 4), (AWAY, -18, 0), (TITLE - .25, -40, 0), (TITLE, -13, 0), (TITLE + 1, -12.5, 2)]
if DIRECTOR:
    SHAPE = [(0, -24, 0), (4, -17.5, 0), (6, -9.5, 1.5), (10, -26, 1), (COLD, -11, 0), (BLACK, -60, 0), (BLACK + .75, -31, 0), (RAIN + 1, -30, 0), (PALM + .5, -29, 0), (OUT, -23, 0), (STREET, -18, 0), (LID, -16.5, 0), (JAW, -14.5, 1), (FOG, -21, 0), (LAMPS, -17, 0), (STILL, -60, 0), (CLACK - .25, -30, 1), (LOOSE - 1, -15, 0), (LOOSE, -13.5, 0),
             (HUNT, -15, 0), (GRIND, -13, 0), (PARRY, -12.5, 0), (BLAZE, -15.5, 0), (BOX, -11, 1), (TOP, -24, 0), (OTHER, -20, 0), (PLUNGE, -12.5, 0), (HANG, -10.5, 0), (TURNS, -36, 0), (KNOWS, -60, 0), (KNOWS + 1.5, -19, .5), (IMPACT - .5, -16, 0), (CRUSH + 1, -9.5, 1), (DARK, -90, 0), (TITLE, -11.5, 1), (TITLE + 1.4, -27, 0)]
f = lambda z: 20 * np.log10(np.sqrt((z ** 2).mean()) + 1e-9)
def shape(x):
    g = np.ones(len(x)); r = n_(.008); prev = None; info = []
    for i, (a, want, part) in enumerate(SHAPE):
        i0 = n_(a * BEAT); i1 = n_(SHAPE[i + 1][0] * BEAT) if i + 1 < len(SHAPE) else len(x)
        if DIRECTOR and want <= -60: k = prev or 1.0; prev = k; g[i0:i1] = k; continue
        k = 10 ** ((want - f(x[i0:min(i1, i0 + n_(part * BEAT)) if part else i1])) / 20); g[i0:i1] = k; info.append("%g:%+.0f" % (a * BEAT, 20 * np.log10(k)))
        if prev: g[i0 - r:i0] = np.linspace(prev, k, r)
        prev = k
    print("   shot gain", " ".join(info)); return x * g[:, None]


def master(x, target=-14.5, dip=7, thr=.80):
    x = filt(x[:n_(LEN)], "high", 26)
    g = np.zeros(len(x))
    for a, b in SPANS: g[n_(a):n_(b)] = 1
    k = n_(.12); g = np.convolve(np.pad(g, k), np.hanning(k) / np.hanning(k).sum(), "same")[k:-k]
    band = sosfiltfilt(butter(1, (1000, 3000), "band", fs=SR, output="sos"), x, axis=0)
    x = x - band * (g * (1 - 10 ** (-dip / 20)))[:, None]
    m = pl.Meter(SR); shelf = .62
    gain = 1.0
    for _ in range(6):
        y = x * gain; a = np.abs(y); y = np.where(a > shelf, np.sign(y) * (shelf + (1 - shelf) * np.tanh((a - shelf) / (1 - shelf))), y)  # soft knee before the limiter
        # look-ahead limiter on 4x peaks
        pk = np.abs(resample_poly(y, 4, 1, axis=0)).max(1)[:len(y) * 4].reshape(-1, 4).max(1)
        r = np.minimum(1, thr / np.maximum(pk, 1e-9)); w = n_(.006)
        r = -maximum_filter1d(-r, 2 * w + 1); r = uniform_filter1d(r, w)
        # slower release
        rel = np.minimum(r, uniform_filter1d(-maximum_filter1d(-r, n_(.05)), n_(.05))); y = y * rel[:, None]
        l = m.integrated_loudness(y); gain *= 10 ** ((target - l) / 20)
        if abs(target - l) < .1: break
    f = n_(.6); y[-f:] *= (np.linspace(1, 0, f) ** 1.5)[:, None]
    print("LUFS %.1f, limiter max %.1f dB, makeup %.1f dB" % (l, -20 * np.log10(rel.min()), 20 * np.log10(gain)))
    i = int(rel.argmin()); print("   deepest limiting at %.2f s, over 3 dB for %.2f s in all" % (i / SR, (rel < .708).sum() / SR)); return y


PARTS = [(song, part) for song, parts in (("punk", "drums bass other vocals"), ("voss", "drums bass other vocals"), ("western", "drums bass other vocals"), ("march", "bass other"),
                                          ("night", "bass other"), ("menu", "bass other")) for part in parts.split()]


def main():
    missing = [str(STEMS / a / (b + ".flac")) for a, b in PARTS if not (STEMS / a / (b + ".flac")).exists()]
    if missing:
        sys.exit("missing stems:\n  " + "\n  ".join(missing))
    with ThreadPoolExecutor(6) as pool:
        list(pool.map(lambda p: stem(*p), PARTS))
    x = sum((build_director() if DIRECTOR else build_flare() if FLARE else build_skate() if SKATE else build()).values())
    y = master(shape(x + .09 * (room(x, 2.4, 1, 4500)[:len(x)] - x)), -17 if FLARE else -16)  # flare: his own voice is on top of it, and the sum has to stay under -1 dBTP
    if ARGS.wav:
        sf.write(str(ARGS.wav), y, SR, "PCM_24")
    new = ARGS.out.with_name(ARGS.out.stem + ".new.ogg")  # the old file stays whole until the new one is
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "-", "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "6", str(new)],
                   input=y.astype("<f4").tobytes(), check=True)
    new.replace(ARGS.out)
    if DIRECTOR:
        print("wrote %s, %.3f s: %s" % (ARGS.out.name, len(y) / SR, ", ".join("%s %.3f" % (n.lower(), b * BEAT) for n, b in TIMES.items())))
        return
    cues = (("puddle", 1), ("diamond", 1.5), ("BIG", 3), ("break", RUN - .5), ("city", RUN), ("lands", THRONE - 1), ("throne", THRONE), ("jaw", JAW), ("gang", GANG), ("stop", EDGE), ("DROP", DROP), ("hole", DROP + 2.5), ("rise", DROP + 3.4), ("horns", DROP + 8), ("snap", DROP + 10.5), ("HIT", DROP + 12), ("sag", LAP), ("home", AWAY), ("title", TITLE), ("second", TITLE + 1), ("menu", FIN)) if FLARE else (("city", RUN), ("throne", THRONE), ("jaw", JAW), ("gang", GANG), ("stop", EDGE), ("DROP", DROP), ("under", DROP + 4), ("horns", DROP + 6), ("HIT", DROP + 9.5), ("sag", LAP), ("home", AWAY), ("title", TITLE), ("menu", FIN)) if SKATE else (
        ("stop", EDGE), ("held note", ABOVE), ("DROP", DROP), ("muffled", DROP + 4), ("floor", DROP + 6), ("horns", DROP + 12), ("HIT", DROP + 16), ("sag", DROP + 18), ("resolve", AWAY), ("title", AWAY + 4), ("menu", FIN))
    print("wrote %s, %.3f s: %s" % (ARGS.out.name, len(y) / SR, ", ".join("%s %.3f" % (n, b * BEAT) for n, b in cues)))


if __name__ == "__main__":
    main()
