#!/usr/bin/env python3
"""Turns freely licensed captured fighting (BVH) into clips for assets/mocap_free/, played by player/moves.gd.

  tools/moves_fight.py look TAKE [FROM [TO]]   stick figures of a raw take, 10 a second (needs PIL)
  tools/moves_fight.py build [ID ...]          takes -> clips, index.json and a sheet per clip
  tools/moves_fight.py list                    what is made out of what
Options: --cache DIR (default ~/.cache/moves-fight), --out DIR (none: sheets only), --sheets DIR
A take is NN_NN of the CMU database (fetched one by one from the BVH release) or osu:NAME of the ACCAD motion lab (its
Male2 zip is fetched once). Who made them and under which terms: assets/mocap_free/CREDITS.txt.

The clips have the form of tools/moves_import.py: 30 frames a second, 17 rotations from the parent bone, hips' offset for a
body of 1.8 m, -Z is where the man looks. The index says of each when it touches, how far it reaches and from where it comes."""
import argparse
import glob
import io
import os
import sys
import urllib.request
import zipfile

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mocap
from mocap import (ANKLE, BONES, CANON, PARENT, REST, continuous, crossfade, fk, gauss, ground, level_gaze, limit, lock_feet, qang, qarc,
                   qaxis, qinv, qmul, qrot, qslerp, resample, smooth_q, unit)
import moves_import
from moves_import import BROAD, SLIM, UP, Problem, heading, mean_angle, outside, pack, reach, skim, turned

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(GAME, "assets", "mocap_free")
OSU = "https://accad.osu.edu/sites/accad.osu.edu/files/Male2_bvh.zip"
FPS = 30.0
MIRROR = [0, 1, 2, 3, 4, 8, 9, 10, 5, 6, 7, 14, 15, 16, 11, 12, 13]


# ------------------------------------------------------------------ sources
class Osu:
    """A take of the ACCAD lab in the form of mocap.Take. Its bones have no usable rest pose, so the man standing still in
    his first take is the measure: arms down there is arms down here."""
    names = ["Hips", "Spine", "Spine1", "Neck", "Head", "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm",
             "RightHand", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]
    ref = None

    def __init__(self, folder, name):
        mocap.fetch = lambda take: os.path.join(folder, "Male2_" + take + ".bvh")
        if Osu.ref is None:
            Osu.ref = self.read("A1_Stand", None)
        self.q, self.pos, self.rate = self.read(name, Osu.ref)
        self.n, self.name = len(self.q), name

    def read(self, name, ref):
        rot, pos, off, idx, rate = mocap.load(name)
        ids = [idx[n] for n in self.names]
        r, p = rot[:, ids], pos[:, ids]
        toes = pos[:, [idx["LeftToeBase"], idx["RightToeBase"]]]
        if ref is None:
            n = len(r)
            k = slice(n // 3, n // 3 + 12)
            r0 = unit(continuous(r[k]).mean(0))
            p0, t0 = p[k].mean(0), toes[k].mean(0)
            right = unit((p0[14] - p0[11]) * [1, 0, 1])
            back = qaxis(UP, -np.arctan2(-np.cross(UP, right)[0], -np.cross(UP, right)[2]))
            leg = sum(np.linalg.norm(p0[b] - p0[a]) for a, b in ((11, 12), (12, 13)))
            ours = np.linalg.norm(REST[12] - REST[11]) + np.linalg.norm(REST[13] - REST[12])
            return r0, qrot(np.tile(back, (17, 1)), p0), qrot(np.tile(back, (2, 1)), t0), back, ours / leg, min(t0[:, 1])
        r0, p0, t0, back, scale, sole = ref
        q = np.zeros((len(r), 17, 4))
        nxt = {5: 6, 6: 7, 8: 9, 9: 10, 11: 12, 12: 13, 14: 15, 15: 16}
        for b in range(17):
            fix = np.array([0, 0, 0, 1.0])
            if b in nxt:  # what the still man's limb misses of hanging straight down is not motion
                fix = qarc(qrot(CANON[b], REST[nxt[b]] - REST[b]), p0[nxt[b]] - p0[b])
            m = qmul(qinv(r0[b]), qmul(qinv(back), fix))
            q[:, b] = qmul(r[:, b], np.broadcast_to(m, (len(r), 4)))
        p = p * scale
        p[..., 1] -= sole * scale - .02
        return continuous(unit(q)), p, rate


_sources = {}


def source(take, cache):
    if take not in _sources:
        if take.startswith("osu:"):
            folder = os.path.join(cache, "osu")
            if not os.path.exists(os.path.join(folder, "Male2_A1_Stand.bvh")):
                os.makedirs(folder, exist_ok=True)
                with zipfile.ZipFile(io.BytesIO(urllib.request.urlopen(OSU, timeout=120).read())) as z:
                    for f in z.namelist():
                        if f.endswith(".bvh"):
                            with open(os.path.join(folder, os.path.basename(f).replace(" ", "_")), "wb") as out:
                                out.write(z.read(f))
            _sources[take] = Osu(folder, take[4:])
        else:
            mocap.CACHE = os.path.join(cache, "cmu")
            mocap.fetch = _fetch
            _sources[take] = mocap.Take(take)
    return _sources[take]


_fetch = mocap.fetch


# ------------------------------------------------------------------ looking
def draw(frames, path, cols=16, label="", angle=55, cell=(130, 170), scale=66.0):
    """frames: [(17 points, tip of the pipe or None, text)], each seen from the front and one side."""
    try:
        from PIL import Image, ImageDraw
    except ImportError:  # the clips do not need the sheets
        return
    W, H = cell
    rows = -(-len(frames) // cols)
    img = Image.new("RGB", (W * cols, H * rows + 16), (20, 22, 30))
    d = ImageDraw.Draw(img)
    a = np.radians(angle)
    side = np.array([np.cos(a), 0, np.sin(a)])
    for i, (p, tip, text) in enumerate(frames):
        x0, y0 = i % cols * W + W / 2, 16 + (i // cols + 1) * H - 14
        flat = lambda v: (x0 + v @ side * scale, y0 - v[1] * scale)
        d.line([(x0 - W / 2, y0), (x0 + W / 2, y0)], fill=(60, 62, 74))
        for j, par in enumerate(PARENT):
            if par >= 0:
                right = BONES[j].endswith(".R")
                d.line([flat(p[par]), flat(p[j])], fill=(255, 200, 90) if right else ((90, 170, 255) if BONES[j].endswith(".L") else (220, 220, 220)), width=3)
        x, y = flat(p[4])
        d.ellipse([x - 6, y - 14, x + 6, y], outline=(220, 220, 220), width=2)
        if tip is not None:
            d.line([flat(p[10]), flat(tip)], fill=(255, 80, 80), width=3)
        d.text((x0 - W / 2 + 3, y0 + 1), text, fill=(150, 150, 160))
    d.text((3, 2), label, fill=(255, 220, 120))
    img.save(path)


def look(take, t0, t1, cache, path, every=.1, angle=55):
    s = source(take, cache)
    a, b = int((t0 or 0) * s.rate), min(int((t1 or 1e9) * s.rate), s.n)
    rows = []
    face = mean_angle(heading(s.q[a:a + 5], (0, 2, 2)))
    r = qaxis(np.tile(UP, (17, 1)), np.full(17, -face))
    for f in range(a, b, max(1, int(round(every * s.rate)))):
        p = fk(s.q[f:f + 1], np.zeros((1, 3)))[0] + (s.pos[f, 0] - REST[0]) * [0, 1, 0]
        rows.append((qrot(r, p), None, "%.1f" % (f / s.rate)))
    draw(rows[:160], path, label="%s  %.1f s" % (take, s.n / s.rate), angle=angle)


# ------------------------------------------------------------------ the clips
# take, t: seconds of it. "speed": how much faster than he did it (most of these men were showing, not fighting).
# "face": what points at the other man: his head all along, or his chest and head as he begins ("start") or ends ("end").
# "hit": the joint that touches (tip: the end of the pipe); "at": the second of the take at which it does, when the furthest
# reach is not it. "two": both hands on the pipe, until that second of the take. "still": he stays on the spot, his way is
# left to the game. "settle": from this to that second of the clip he goes over into how another one ends (the actor kept his
# legs in the air). "push": degrees his spine, chest and head give more than the actor's did. "straight": how much of the pipe's slant to the side stays. "loop": shortest length.
CLIPS = {
    # with a pipe: from his right with both hands, from above with both, and one-handed from either side
    "bat_right": dict(kind="bat", take="124_07", t=(2.3, 3.6), face="head", hit="tip", at=2.9, two=3.45),
    "bat_over": dict(kind="bat", take="79_01", t=(2.2, 3.5), face="head", hit="tip", at=2.9, two=9, straight=0),
    "bat_left": dict(kind="bat", take="02_09", t=(3.45, 5.0), speed=1.5, face="start", hit="tip", at=4.25),
    "bat_low": dict(kind="bat", take="02_08", t=(6.0, 7.8), speed=1.7, face="head", hit="tip", at=6.97),
    "jab": dict(kind="punch", take="osu:E1_JabLeft", t=(0.78, 1.9), speed=1.1, hit="hand.L"),
    "cross": dict(kind="punch", take="osu:E4_CrossRight", t=(0.35, 1.7), speed=1.1, hit="hand.R"),
    "hook": dict(kind="punch", take="osu:E6_HookRight", t=(0.72, 1.75), speed=1.1, hit="hand.R"),
    "uppercut": dict(kind="punch", take="osu:E8_UppercutRight", t=(0.1, 1.5), speed=1.1, hit="hand.R"),
    "kick_push": dict(kind="kick", take="osu:G17_PushKickLeft", t=(2.0, 3.75), speed=1.35, hit="foot.L"),
    "kick_round": dict(kind="kick", take="osu:G15_RoundhouseBodyRight", t=(0.3, 2.3), speed=1.15, hit="foot.R"),
    "shove": dict(kind="shove", take="80_21", t=(1.1, 2.75), speed=1.35, face="head", hit="hand.R"),
    # struck: he is hit in the first picture
    "hit_front": dict(kind="hit", take="osu:E20_DodgeRight", t=(0.62, 2.05), speed=1.5, way="front"),
    "hit_right": dict(kind="hit", take="osu:E19_DodgeLeft", t=(0.62, 2.1), speed=1.5, way="right"),
    "hit_left": dict(kind="hit", take="osu:E22_DuckRight", t=(0.45, 1.75), speed=1.25, way="left"),
    "hit_back": dict(kind="hit", take="19_05", t=(1.3, 2.5), speed=1.35, way="back", push=(-16, -10, 22)),
    "hit_belly": dict(kind="hit", take="osu:E18_BlockMiddleLow", t=(0.62, 2.35), speed=1.5, way="belly", push=(-20, -16, -10)),
    # down
    "fall_slip": dict(kind="fall", take="90_17", t=(2.72, 4.6), way="back", still=.15, settle=("fall_rug", .95, 1.5)),
    "fall_face": dict(kind="fall", take="90_16", t=(2.85, 4.3), way="front", still=.15),
    "fall_rug": dict(kind="fall", take="90_18", t=(0.45, 2.3), way="back", still=.15),
    # and up again
    "up_front": dict(kind="getup", take="139_16", t=(1.2, 4.1), speed=1.5, face="end", still=.3),
    "up_back": dict(kind="getup", take="139_18", t=(1.0, 4.9), speed=1.8, face="end", still=.3),
    "up_side": dict(kind="getup", take="140_03", t=(1.5, 6.2), speed=1.9, face="end", still=.3),
    "feint_lunge": dict(kind="feint", take="76_02", t=(7.2, 8.4), speed=1.2, face="head"),
    "feint_switch": dict(kind="feint", take="osu:D15_SwitchStance", t=(1.0, 2.3), speed=1.2),
    "guard": dict(kind="guard", take="osu:E8_Bounce", t=(1.5, 6.5), loop=1.6),
    "guard_low": dict(kind="guard", take="osu:G17_PushKickLeft", t=(0.2, 2.0), loop=1.0),
    "guard_bat": dict(kind="guard", take="124_07", t=(6.1, 8.2), loop=1.0, face="head", two=9),
}
PIPE = .8  # metres of it beyond the hand (ai/gear.gd)
GRIP = .11  # between the two fists on it


def swing(q, hips, bar, weight, two):
    """Turns his right hand until the pipe in it points along `bar`, as far as a wrist goes, and brings the left one onto it."""
    q = q.copy()
    p = fk(q, hips)
    fore = unit(p[:, 10] - p[:, 9])
    down = np.array([0, -1.0, 0])
    away = np.arccos(np.clip(np.sum(fore * bar, -1), -1, 1))
    most = np.radians(80)
    bar = np.where((away > most)[:, None], unit(qrot(qslerp(np.tile([0, 0, 0, 1.0], (len(q), 1)), qarc(fore, bar), most / np.maximum(away, 1e-3)[:, None]), fore)), bar)
    now = qrot(qmul(q[:, 9], np.broadcast_to(CANON[10], (len(q), 4))), np.tile(down, (len(q), 1)))
    aimed = qmul(qarc(now, bar), q[:, 9])
    q[:, 10] = smooth_q(qslerp(q[:, 10], aimed, weight[:, None]), .6)
    bar = qrot(qmul(q[:, 10], np.broadcast_to(CANON[10], (len(q), 4))), np.tile(down, (len(q), 1)))
    for f in np.flatnonzero(two > .01):
        goal = p[f, 10] - bar[f] * GRIP
        reach(q, hips, f, (5, 6, 7), p[f, 7] + (goal - p[f, 7]) * two[f])
    left = qmul(qarc(now, bar), q[:, 9])
    q[:, 7] = qslerp(q[:, 7], left, two[:, None])
    return continuous(q), bar


def make(name, c, cache, notes):
    s = source(c["take"], cache)
    speed = c.get("speed", 1.0)
    a, b = c["t"][0], min(c["t"][1], (s.n - 2) / s.rate)
    src = np.arange(a, b + 1e-6, speed / FPS)
    sigma = max(s.rate / FPS * speed * .3, .3)
    q = resample(smooth_q(s.q, sigma), src, s.rate, quat=True)
    pos = resample(gauss(s.pos, sigma), src, s.rate)
    ankle = float(np.clip(np.percentile(s.pos[:, [13, 16], 1].min(1), 25), .05, .16))
    if c.get("mirror"):
        q = q[:, MIRROR] * np.array([1.0, -1, -1, 1])
        pos = pos[:, MIRROR] * [-1, 1, 1]
    n = len(q)
    clock = lambda t: (t - a) / speed * FPS  # a second of the take -> frame
    face = c.get("face", "start")
    if face == "head":
        yaw = mean_angle(heading(q[:int(clock(c["at"])) + 1 if "at" in c else n], (4,)))
    else:
        yaw = mean_angle(heading(q[-6:] if face == "end" else q[:6], (4, 4, 2)))
    q, pos = turned(q, pos.transpose(1, 0, 2), yaw)
    pos = pos.transpose(1, 0, 2)
    q = continuous(q)
    xz = pos[:, 0] * [1, 0, 1]
    if "still" in c:
        xz = xz - gauss(xz, c["still"] * FPS)
    else:
        xz = xz - xz[0]
    # how high he flies is the game's business, and nobody hovers while he gets up
    hips = ground(q, pos, ankle, np.stack([xz[:, 0], xz[:, 2]], 1), air={"fall": .25, "getup": 0}.get(c["kind"], 1.0))
    hips[:, 0], hips[:, 2] = xz[:, 0], xz[:, 2]

    if c.get("loop"):
        lo, fade, best = int(c["loop"] * FPS), 8, None
        drift = (xz[-1] - xz[0]) / (n - 1)
        hips = hips - np.arange(n)[:, None] * drift
        for u in range(fade, n - lo - 1):
            for v in range(u + lo, n):
                cost = qang(q[u], q[v]).mean() + qang(q[u - 3], q[v - 3]).mean() + 80 * np.linalg.norm(hips[u] - hips[v]) - .4 * (v - u) / FPS
                if best is None or cost < best[0]:
                    best = (cost, u, v)
        _, u, v = best
        notes.append("loop %.2f to %.2f, seam %.1f" % (src[u], src[v], best[0]))
        bar_src = src[u:v]
        q, hips = continuous(crossfade(q, u, v, fade, True)), crossfade(hips, u, v, fade, False)
        hips = hips - hips.mean(0) * [1, 0, 1]
        n = len(q)
        pos = pos[u:v]
    else:
        bar_src = src

    if "settle" in c:
        other, t0, t1 = c["settle"]
        oq, oh, _, _ = make(other, CLIPS[other], cache, [])
        side = lambda x, h: float(np.arctan2(*(-(fk(x[-1:], h[-1:])[0][4] - fk(x[-1:], h[-1:])[0][0])[[0, 2]])))
        oq, oh = turned(oq[-1:], oh[-1:], side(oq, oh) - side(q, hips))
        w = np.clip((np.arange(n) / FPS - t0) / (t1 - t0), 0, 1)
        w = w * w * (3 - 2 * w)
        q = continuous(qslerp(q, np.broadcast_to(oq, q.shape), w[:, None, None]))
        hips = hips * (1 - w)[:, None] + np.stack([hips[:, 0], np.full(n, oh[0, 1]), hips[:, 2]], 1) * w[:, None]
    # the moment it lands
    p = fk(q, hips)
    hit = c.get("hit")
    at = None
    if hit and "at" in c:
        at = int(round(clock(c["at"])))
    elif hit:
        j = BONES.index(hit)
        far = gauss(np.linalg.norm((p[:, j] - p[:, 0]) * [1, 0, 1], axis=1) * (p[:, j, 2] < p[:, 0, 2]), .7)
        at = int(np.flatnonzero(far > far.max() * .94)[0])
    if not c.get("loop") and "still" not in c:
        # he goes back to where he stood, all but the step that player/humanoid.gd makes by itself as he goes on to something
        # else: the way back is spread over the time after the blow
        k = at if at is not None else (n // 3)
        w = np.clip((np.arange(n) - k) / max(n - 1 - k, 1), 0, 1)
        w = w * w * (3 - 2 * w) * max(0, 1 - .28 / max(np.linalg.norm(xz[-1]), 1e-3))
        notes.append("%.2f m back" % np.linalg.norm(xz[-1]))
        hips[:, 0] -= xz[-1, 0] * w
        hips[:, 2] -= xz[-1, 2] * w
    if "push" in c:
        env = [(0, 0), (.1, 1), (.28, .9), (.8, 0), (9, 0)]
        late = [(t + .04 * (t > 0), w) for t, w in env]
        q = mocap.author(q, [("spine", (c["push"][0], 0, 0), env), ("chest", (c["push"][1], 0, 0), env), ("head", (c["push"][2], 0, 0), late)], np.arange(n) / FPS)
    if c["kind"] not in ("fall", "getup"):
        skim(q, hips)
        lock_feet(q, hips, np.zeros((n, 3)), hips.copy())
        q = continuous(q)
    if c["kind"] not in ("fall", "getup"):
        q = outside(q, hips, SLIM)
    bar = None
    if c["kind"] == "bat" or "two" in c:
        f = np.arange(n)
        if "two" in c:
            # what he held shows in his hands: it runs from the left fist through the right one
            line = unit(unit(gauss(pos[:, 10] - pos[:, 7], 1.2)) * [c.get("straight", 1.0), 1, 1])
            hold = 1 - np.clip((bar_src - c["two"]) / .15, 0, 1)
            free = unit(fk(q, hips)[:, 10] - fk(q, hips)[:, 9])
            line = unit(line * hold[:, None] + free * (1 - hold)[:, None])
        else:
            # one hand: the pipe trails the fist, catches up as it lands and runs ahead after it
            pp = fk(q, hips)
            v = unit(gauss(np.gradient(pp[:, 10], axis=0), 1.5))
            lag = np.interp(f, [at - 9, at - 4, at, at + 4, at + 12], [.5, 1.1, .1, -.7, -.1])
            line = unit(unit(pp[:, 10] - pp[:, 9]) + UP * np.interp(f, [at - 6, at, at + 8], [.6, .1, .3])[:, None] - v * lag[:, None])
            hold = np.zeros(n)
        q, bar = swing(q, hips, line, np.ones(n), hold)
    q = limit(continuous(q), 48.0)
    if hit:  # whoever he looks at, the blow goes straight ahead
        p = fk(q, hips)
        end = p[at, 10] + bar[at] * PIPE if hit == "tip" else p[at, BONES.index(hit)]
        yaw = float(np.clip(np.arctan2(-end[0], -end[2]), -.8, .8))
        notes.append("turned %.0f" % np.degrees(yaw))
        q, hips = turned(q, hips, yaw)
        q = continuous(q)
        if bar is not None:
            bar = turned(q, bar, yaw)[1]
    # nobody ends below the floor
    low = np.maximum(-mocap.clearance(fk(q, hips), mocap.our_radius(q)), 0)
    hips = hips + np.outer(np.maximum(gauss(low, 1.0), low), UP)

    p = fk(q, hips)
    info = {"kind": c["kind"], "from": c.get("way", ""), "two": "two" in c}
    if hit:
        end = p[:, 10] + bar * PIPE if hit == "tip" else p[:, BONES.index(hit)] + (0 if hit.startswith("foot") else unit(p[:, BONES.index(hit)] - p[:, BONES.index(hit) - 1]) * .09)
        go = unit(gauss(np.gradient(end, axis=0), .8))[at]
        info["reach"] = round(float(-end[at, 2]), 2)
        info["high"] = round(float(end[at, 1]), 2)
        info["way"] = [round(float(x), 2) for x in go]
        speed_ = np.linalg.norm(np.gradient(end, axis=0), axis=1) * FPS
        notes.append("at %.2f s: %.2f m ahead, %.2f to his right, %.2f high, %.0f m/s (fastest %.0f at %.2f), going %s" % (at / FPS, -end[at, 2], end[at, 0], end[at, 1], speed_[at], speed_.max(), speed_.argmax() / FPS, info["way"]))
    elif c["kind"] == "fall":
        at = int(np.flatnonzero(p[:, 0, 1] < .36)[0])
        head = p[-1, 4] - p[-1, 0]  # how he lies when it is over
        info["lies"] = round(float(np.degrees(np.arctan2(-head[0], -head[2]))))
        up = qrot(q[:, 1], np.tile(UP, (n, 1)))[:, 1]
        info["onset"] = round(max(0.0, float(np.argmax((up < .92) | (hips[:, 1] < -.12))) / FPS - .1), 3)
        info["face_down"] = bool(qrot(q[-1, 2], np.array([0, 0, -1.0]))[1] < 0)
    elif c["kind"] == "getup":
        at = int(np.flatnonzero(p[:, 0, 1] < .78)[-1]) if (p[:, 0, 1] < .78).any() else n - 1
    elif c["kind"] == "hit":
        lean = np.linalg.norm((p[:, 4] - p[:1, 4]), axis=1)
        at = int(np.flatnonzero(lean > lean.max() * .9)[0])
    elif c["kind"] == "feint":
        lean = -(p[:, 4, 2] - p[0, 4, 2])
        at = int(lean.argmax())
    info["at"] = round((at or 0) / FPS, 3)
    return q, hips, bar, info


def build(only, cache, out, sheets):
    done = {}
    for name, c in CLIPS.items():
        if only and name not in only:
            continue
        notes = []
        q, hips, bar, info = make(name, c, cache, notes)
        n = len(q)
        wide = None
        if c["kind"] not in ("fall", "getup") and "two" not in c:
            big = outside(q, hips, BROAD)
            wide = big if qang(big, q).max() > 2 else None
        loop = bool(c.get("loop"))
        info.update({"n": n, "loop": loop, "seat": False, "upper": False, "hold": c["kind"] == "fall", "wide": wide is not None, "mate": None,
                     "side": False, "source": c["take"]})
        done[name] = (info, pack(q, hips, wide))
        p = fk(q, hips)
        rows = [(p[f], p[f, 10] + bar[f] * PIPE if bar is not None else None, "%.2f%s" % (f / FPS, " <<" if f == round(info["at"] * FPS) else "")) for f in range(0, n, 2)]
        if round(info["at"] * FPS) % 2:
            f = int(round(info["at"] * FPS))
            rows.insert(f // 2 + 1, (p[f], p[f, 10] + bar[f] * PIPE if bar is not None else None, "%.2f <<" % (f / FPS)))
        for angle, end in ((80, "side"), (0, "front")):
            draw(rows, os.path.join(sheets, "%s_%s.png" % (name, end)), cols=22, label="%s (%s) %s" % (name, end, c["take"]), angle=angle)
        print("%-11s %.2f s  at %.2f  %s" % (name, n / FPS, info["at"], "; ".join(notes)), flush=True)
    if out == "none":  # only looking
        return
    moves_import.write(done, out)
    size = sum(os.path.getsize(f) for f in glob.glob(os.path.join(out, "*")))
    print("%d clips, %.0f KB in %s" % (len(done), size / 1024, out))


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("what", choices=["look", "build", "list"])
    p.add_argument("names", nargs="*")
    p.add_argument("--cache", default=os.path.expanduser("~/.cache/moves-fight"))
    p.add_argument("--out", default=OUT)
    p.add_argument("--sheets", default="")
    p.add_argument("--every", type=float, default=.1)
    o = p.parse_args()
    sheets = o.sheets or os.path.join(o.cache, "sheets")
    os.makedirs(sheets, exist_ok=True)
    if o.what == "look":
        t = [float(x) for x in o.names[1:3]] + [None, None]
        look(o.names[0], t[0], t[1], o.cache, os.path.join(sheets, "look_" + o.names[0].replace("osu:", "") + ".png"), o.every)
    elif o.what == "build":
        lost = [n for n in o.names if n not in CLIPS]
        if lost:
            sys.exit("no such clip: %s. There are: %s" % (", ".join(lost), ", ".join(CLIPS)))
        try:
            build(o.names, o.cache, o.out, sheets)
        except Problem as err:
            sys.exit("moves_fight: %s" % err)
    else:
        for n, c in CLIPS.items():
            print("%-11s %-6s %-30s %5.2f to %5.2f s" % (n, c["kind"], c["take"], *c["t"]))
