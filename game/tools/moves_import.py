#!/usr/bin/env python3
"""Turns bought body motion (FBX, one actor per file) into clips for everybody who is not skating, in assets/people_bought/moves/.

  tools/moves_import.py read FOLDER [FOLDER ...]   Blender: every motion in MOVES out of the packs, into the cache
  tools/moves_import.py build [ID ...]             cache -> clips, index.json and a sheet per clip
  tools/moves_import.py list                       what is made out of what
Options: --cache DIR (default ~/.cache/moves-import), --out DIR, --blender PATH, --sheets DIR
The source files and the clips are not ours to publish: keep FOLDER and the cache outside the repo.

A clip is 30 frames a second of 17 bone rotations, each from its parent, and the hips' offset for a body of 1.8 m, in 16
bits, bones in the order of player/humanoid.gd (played by player/moves.gd). -Z is where the person looks: at his partner when he has one. Moves of two share one clock,
and the index says where the second stands seen from the first ("mate": [x, z, yaw]).
Needs numpy, blender (read), godot (packs the .res files) and PIL (sheets)."""
import argparse
import glob
import json
import os
import re
import subprocess
import sys
import tempfile

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mocap import (ANKLE, BONES, CANON, PARENT, REST, continuous, crossfade, find_loop, fk, gauss, ground, level_gaze, lock_feet, qarc,
                   qaxis, qinv, qmul, qrot, qslerp, smooth_q, two_bone, unit)
from skate_import import PACKER, Problem, Raw, RestProblem, Source, smoothstep

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(GAME, "assets", "people_bought", "moves")
FPS = 30.0
UP = np.array([0, 1.0, 0])
BACK = 0.17  # how far behind the hips' place on the seat his head may be: the back of the throne is there
SEAT = 0.47  # hips joint of a 1.8 m body above the floor in front of the throne (ai/seat.gd)

# id: source take, seconds of it, and what it is. "loop" lets the seam fall anywhere between the first number (shortest
# length) and the ends of the range. "seat" puts the hips on the throne. "pair" face each other so far apart, "side" stand
# beside each other and look the same way. "gaze": degrees his eyes are above level. "hold" stays in its last picture. "touch": [hand of this one, joint of the other]: decides where the other one stands.
MOVES = {
    # Voss on his throne: ways of sitting ...
    "sit_wide": dict(take="01-sofa-lean-back-arms-wide", t=(4.7, 8.5), loop=2.6, seat=1),
    "sit_elbows": dict(take="04-sofa-leaning-forward-elbows-on-knees", t=(4.6, 8.4), loop=2.6, seat=1, gaze=-4),
    "sit_fist": dict(take="12-sofa-lean-forward-hand-support-head", t=(5.0, 9.8), loop=3.2, seat=1),
    "sit_lounge": dict(take="10-sofa-right-arm-cushion-legs-open", t=(4.4, 9.4), loop=3.2, seat=1),
    "sit_spread": dict(take="09-relaxed-sit-left-hand-spread", t=(3.9, 8.0), loop=2.8, seat=1),
    "sit_leg_up": dict(take="02-sofa-right-arm-lean-leg-up", t=(4.8, 8.2), loop=2.4, seat=1),
    # ... and what he does in between
    "sit_point": dict(take="watchgame_comment", t=(3.4, 8.8), seat=1),
    "sit_punch": dict(take="watchgame_fantastic", t=(4.6, 9.6), seat=1),
    "sit_mad": dict(take="watchgame_mad", t=(3.6, 9.4), seat=1),
    "sit_pity": dict(take="watchgame_pity", t=(4.4, 9.6), seat=1),
    "sit_dismiss": dict(take="watchgame_ridiculous", t=(3.7, 8.8), seat=1),
    "sit_what": dict(take="watchgame_whatiswrong", t=(3.4, 8.0), seat=1),
    # the crew among themselves
    "argue": dict(take="argue-m", t=(0.7, 7.6), pair=1.15),
    "annoyed": dict(take="annoyed-m", t=(0.6, 6.7), pair=1.3),
    "story": dict(take="interesting-m", t=(4.0, 10.3), pair=1.05),
    "allgood": dict(take="all-good-m", t=(7.0, 14.0), pair=0.95),
    "pat": dict(take="grab-and-pat-m", t=(1.4, 7.6), pair=0.85),
    "watch": dict(take="darts-bullseye-m", t=(1.6, 8.2), loop=3.0, side=0.85),
    "beaten": dict(take="defeated-m", t=(4.2, 12.3), loop=5.0, side=1.0, face="hips"),
    "sink": dict(take="defeated-m1", t=(0.9, 5.2), hold=1),
    # he pulled something off, or he fell
    "wow": dict(take="beer-pong-in-m", t=(4.7, 12.6), side=0.9),
    "roar": dict(take="beer-pong-in-happy-m", t=(3.6, 10.4), side=1.0),
    "ouch": dict(take="beer-pong-fail-m", t=(4.0, 7.5), side=0.9),
    # the street
    "chat": dict(take="friend_chatting_", t=(0.0, 10.1), loop=6.0, pair=0.95),
    "phone": dict(take="cell-phone-watch-m", t=(0.8, 13.2), loop=6.0, side=0.52, face="hips"),
    "greet": dict(take="greeting-gesture-m", t=(1.8, 8.4), pair=1.0, touch=["hand.R", "hand.R"]),
    "hug": dict(take="short-hug-m", t=(3.4, 8.6), pair=0.8, step=0.2, touch=["chest", "chest"]),
    "shake": dict(take="shake-hands-m", t=(2.5, 7.6), pair=1.0, touch=["hand.R", "hand.R"]),
    "laugh_walk": dict(take="walk-and-laugh-m", t=(0.3, 7.5), loop=4.0, side=0.62, upper=1),
}


def parts(name, spec):
    """[(clip id, take)] of one entry: two of each when the take was made by two."""
    take = spec["take"]
    if take.endswith("-m"):
        return [(name + "_a", take + "1"), (name + "_b", take + "2")]
    if take.endswith("_"):
        return [(name + "_a", take + "m"), (name + "_b", take + "f")]
    return [(name, take)]


def bare(path):
    return re.sub(r"[-_]\d{5,}$", "", os.path.splitext(os.path.basename(path))[0])


# ------------------------------------------------------------------ reading
def read(folders, cache, blender, jobs=5):
    want = {take for n, s in MOVES.items() for _, take in parts(n, s)}
    todo = []
    for folder in folders:
        for f in glob.glob(os.path.join(folder, "**", "*.fbx"), recursive=True):
            if bare(f) in want or bare(f).startswith("motion-dummy"):
                todo.append([f, os.path.join(cache, bare(f) + ".npz")])
                want.discard(bare(f))
    lost = [w for w in want if not os.path.exists(os.path.join(cache, w + ".npz"))]
    if lost:
        raise Problem("not found in these folders: " + ", ".join(sorted(lost)))
    todo = [t for t in todo if not os.path.exists(t[1])]
    os.makedirs(cache, exist_ok=True)
    helper = os.path.join(os.path.dirname(os.path.abspath(__file__)), "skate_blender.py")
    running = []
    for k in range(min(jobs, len(todo))):
        path = os.path.join(cache, "jobs%d.json" % k)
        with open(path, "w") as f:
            json.dump(todo[k::jobs], f)
        running.append(subprocess.Popen([blender, "-b", "--factory-startup", "--python-exit-code", "3", "-P", helper, "--",
                                         "read", path], stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT))
    for p in running:
        p.wait()
    lost = [t[0] for t in todo if not os.path.exists(t[1])]
    if lost:
        raise Problem("blender could not read " + ", ".join(lost))
    print("read %d, cache %s" % (len(todo), cache))


def load(cache, take):
    def raw(n):
        path = os.path.join(cache, n + ".npz")
        if not os.path.exists(path):
            raise Problem("%s is not in the cache: run `read` first" % n)
        z = np.load(path)
        return Raw(z["names"], z["parents"], z["rest_rot"], z["rest_pos"], z["rot"], z["pos"], z["rate"], z["board"],
                   z["box"], z["takes"])
    r = raw(take)
    try:
        return Source(r, None)
    except RestProblem:  # the file starts in the motion: the dummy it was made on knows how it stands at rest
        return Source(r, None, raw("motion-dummy-female" if take.endswith("_f") else "motion-dummy-male"))


# ------------------------------------------------------------------ onto our body
def rotations(s):
    """Our 17 rotations: each limb points where the actor's did, whatever the two rest poses are."""
    q = np.zeros((s.n, 17, 4))
    nxt = {5: 6, 6: 7, 8: 9, 9: 10, 11: 12, 12: 13, 14: 15, 15: 16}
    for b, role in enumerate(BONES):
        k = np.array([0, 0, 0, 1.0])
        limb = None
        if b in nxt:
            limb = (s.p0[BONES[nxt[b]]] - s.p0[role], qrot(CANON[b], REST[nxt[b]] - REST[b]))
        elif role.startswith("hand"):
            tip = s.p0.get("finger." + role[-1])
            limb = ((tip if tip is not None else s.p0[role] * 2 - s.p0["forearm." + role[-1]]) - s.p0[role],
                    qrot(CANON[b - 1], REST[b] - REST[b - 1]))
        if limb:
            k = qarc(*limb)
        q[:, b] = qmul(s.q[role], np.broadcast_to(qinv(k), (s.n, 4)))
    return continuous(unit(q))


def joints(s):
    """The actor's joints in our order, metres of our body."""
    leg = sum(np.linalg.norm(s.p0[b + ".L"] - s.p0[a + ".L"]) for a, b in (("thigh", "shin"), ("shin", "foot")))
    ours = np.linalg.norm(REST[12] - REST[11]) + np.linalg.norm(REST[13] - REST[12])
    get = lambda r: s.p[r] if r in s.p else s.p["hips"] * .6 + s.p["chest"] * .4
    pos = np.stack([get(r) for r in BONES], 1) * (ours / leg)
    ankle = (s.p0["foot.L"][1] + s.p0["foot.R"][1]) * .5 * ours / leg
    return pos, ankle


def turned(q, x, yaw):
    """Everything turned by -yaw (one angle, or one per frame) about the vertical through the origin."""
    r = qaxis(np.tile(UP, (len(q), 1)), -np.broadcast_to(yaw, (len(q),)))
    return qmul(np.broadcast_to(r[:, None], q.shape), q), qrot(r, x)


def heading(q, bones):
    v = sum(qrot(q[:, b], np.tile([0, 0, -1.0], (len(q), 1))) for b in bones) * [1, 0, 1]
    return np.arctan2(-v[:, 0], -v[:, 2])


def mean_angle(a):
    return float(np.arctan2(np.sin(a).mean(), np.cos(a).mean()))


ARMS = {"L": (5, 6, 7), "R": (8, 9, 10)}
# torso of a middling body and of a big one, metres on the 1.8 m scale: half width, front, back (assets/models/chars/fit.json)
SLIM = (.205, .150, .150)
BROAD = (.250, .235, .215)


def outside(q, hips, body, margin=.055):
    """Hands and forearms out of the trunk: whatever is inside is moved to the nearest side of it, elbow and shoulder give."""
    q = q.copy()
    n = len(q)
    width, front, back = (v + margin for v in body)
    for side, (a, b, c) in ARMS.items():
        pos = fk(q, hips)
        spine = qslerp(q[:, 1], q[:, 2], np.full((n, 1), .5))
        push = np.zeros((n, 3))
        for share in (1.0, .55):  # the wrist, then the middle of the forearm
            p = pos[:, b] + (pos[:, c] - pos[:, b]) * share
            mid = pos[:, 0] + (pos[:, 2] - pos[:, 0]) * np.clip(((p - pos[:, 0])[:, 1] / np.maximum((pos[:, 2] - pos[:, 0])[:, 1], .1)), -.3, 1.5)[:, None]
            loc = qrot(qinv(spine), p - mid)
            deep = np.where(loc[:, 2] < 0, front, back)
            r = np.sqrt((loc[:, 0] / width) ** 2 + (loc[:, 2] / deep) ** 2)
            rel = (p - pos[:, 0]) @ UP
            on = (r < 1) & (rel > -.12) & (rel < .62)
            out = loc * [1, 0, 1] * (1 / np.maximum(r, .2) - 1)[:, None] * on[:, None]
            d = qrot(spine, out)
            push = np.where((np.linalg.norm(d, axis=1) > np.linalg.norm(push, axis=1))[:, None], d, push)
        push = gauss(push, 1.5)
        for f in np.flatnonzero(np.linalg.norm(push, axis=1) > .004):
            reach(q, hips, f, (a, b, c), pos[f, c] + push[f])
    return continuous(q)


def reach(q, hips, f, chain, target):
    """two_bone of mocap.py for an arm: the hand keeps its own turn."""
    a, b, c = chain
    pos = fk(q[f:f + 1], hips[f:f + 1])[0]
    h, k, e = pos[a], pos[b], pos[c]
    l1, l2 = np.linalg.norm(k - h), np.linalg.norm(e - k)
    d = np.clip(np.linalg.norm(target - h), abs(l1 - l2) + 1e-3, (l1 + l2) * .998)
    axis = np.cross(k - h, e - k)
    if np.linalg.norm(axis) < 1e-4:
        return
    axis = unit(axis)
    inner = lambda x: np.arccos(np.clip((l1 * l1 + l2 * l2 - x * x) / (2 * l1 * l2), -1, 1))
    bend = qaxis(axis, inner(np.linalg.norm(e - h)) - inner(d))
    e2 = k + qrot(bend, e - k)
    swing = qarc(e2 - h, target - h)
    q[f, a] = qmul(swing, q[f, a])
    q[f, b] = qmul(swing, qmul(bend, q[f, b]))


def sit(q, hips, height):
    """Hips onto the seat; feet that stood on the floor stay on it."""
    before = fk(q, hips)
    hips = hips.copy()
    # the throne has a high back: whoever leans further back than it allows slides forward on the seat and sits up a little
    for _ in range(3):
        p = fk(q, hips)
        far = np.max([p[:, 2, 2] + .06, p[:, 4, 2]], 0)
        over = gauss(np.maximum(far - BACK, 0), 6)
        hips[:, 2] -= np.minimum(over, .10) * .5
        lean = qaxis(np.tile([1.0, 0, 0], (len(q), 1)), -over * .8)
        q[:, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]] = qmul(np.broadcast_to(lean[:, None], (len(q), 11, 4)), q[:, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]])
    drop = height - (np.median(hips[:, 1]) + REST[0, 1])
    hips[:, 1] += drop
    for leg, a in ((0, 13), (1, 16)):
        down = gauss((before[:, a, 1] < ANKLE + .07).astype(float), 3)
        for f in range(len(q)):
            goal = before[f, a] + np.array([0, drop * (1 - down[f]), 0])
            two_bone(q, hips, f, leg, goal, 1.0)
    return q, hips


def body(spec, takes, notes):
    """The takes of one entry -> [(q, hips)] of equal length, and whether they loop."""
    made = []
    a, b = (int(round(x * 60)) for x in spec["t"])
    for s in takes:
        q = rotations(s)
        pos, ankle = joints(s)
        b = min(b, len(q))
        q, pos = q[a:b:2], pos[a:b:2]
        # in place: the middle of the way is the origin, and he looks at -Z
        at = pos[:, 0] * [1, 0, 1]
        if "seat" in spec or spec.get("face") == "hips" or spec.get("hold"):
            y0 = mean_angle(heading(q, (0, 2)))
        elif "side" in spec:  # they stand beside each other, and what they look at first is what it is all about
            y0 = mean_angle(heading(q, (4,))[:None if spec.get("loop") else 20])
        else:
            y0 = mean_angle(heading(q, (2, 4, 4)))
        flat = pos - at.mean(0)
        r = qaxis(np.tile(UP, (len(q), 1)), np.full(len(q), -y0))
        q = continuous(qmul(np.broadcast_to(r[:, None], q.shape), q))
        pos = qrot(np.broadcast_to(r[:, None], q.shape), flat)
        made.append([q, pos, ankle])
    n = min(len(m[0]) for m in made)
    made = [[m[0][:n], m[1][:n], m[2]] for m in made]
    out = []
    for k, (q, pos, ankle) in enumerate(made):
        xz = pos[:, 0] * [1, 0, 1]
        if spec.get("upper"):  # only his upper body is used: he walks with his own legs
            y1 = gauss(np.unwrap(heading(q, (0, 2))), 20)
            q, _ = turned(q, xz, y1)
            xz = xz * 0
        elif not spec.get("loop") and not spec.get("hold"):
            # he ends where he began and as he began: what is left over is spread over all his steps
            w = np.linspace(0, 1, n)
            h = np.unwrap(heading(q, (0, 2)))
            m = 9
            left = h[-m:].mean() - h[:m].mean()
            left = left if abs(left) > .06 else 0.0
            gone = xz[-m:].mean(0) - xz[:m].mean(0)
            notes.append("%s: %.2f m and %.0f degrees spread" % ("ab"[k], np.linalg.norm(gone), np.degrees(left)))
            q, _ = turned(q, xz, left * (w - .5))
            xz = xz - gone * (w - .5)[:, None]
        else:
            w = np.linspace(-.5, .5, n)
            xz = xz - (xz[-6:].mean(0) - xz[:6].mean(0)) * w[:, None]
        q = continuous(q)
        hips = ground(q, pos, ankle, np.stack([xz[:, 0], xz[:, 2]], 1))
        hips[:, 0] = xz[:, 0]
        hips[:, 2] = xz[:, 2]
        if spec.get("seat"):
            hips[:, [0, 2]] -= np.median(hips[:, [0, 2]], 0)
            p = fk(q, hips)
            notes.append("head %.2f chest %.2f behind the seat" % (p[:, 4, 2].max(), p[:, 2, 2].max()))
            q, hips = sit(q, hips, SEAT)
            if "gaze" in spec:  # the actor looks at the floor; he has somebody to look at
                q = level_gaze(q, spec["gaze"])
            p = fk(q, hips)
            notes.append("now %.2f %.2f" % (p[:, 4, 2].max(), p[:, 2, 2].max()))
        out.append([continuous(q), hips])
    if spec.get("loop"):
        fade = 10 if spec.get("seat") else 18
        lo = int(spec["loop"] * FPS)
        both = np.concatenate([m[0] for m in out], 1)
        cost = None
        for s in range(fade, max(fade + 1, n - lo), 2):
            for e in range(s + lo, n, 2):
                c = np.mean([np.degrees(2 * np.arccos(np.clip(np.abs(np.sum(both[s] * both[e], -1)), 0, 1))).mean(),
                             np.degrees(2 * np.arccos(np.clip(np.abs(np.sum(both[s - 4] * both[e - 4], -1)), 0, 1))).mean()]) \
                    + 60 * max(np.linalg.norm(m[1][s] - m[1][e]) for m in out) - .5 * (e - s) / FPS
                if cost is None or c < cost[0]:
                    cost = (c, s, e)
        c, s, e = cost
        notes.append("loop %.1f to %.1f s, seam %.1f" % (spec["t"][0] + s / FPS, spec["t"][0] + e / FPS, c))
        out = [[continuous(crossfade(q, s, e, fade, True)), crossfade(h, s, e, fade, False)] for q, h in out]
    for m in out:
        if not spec.get("upper"):
            skim(m[0], m[1])
            lock_feet(m[0], m[1], np.zeros((len(m[0]), 3)), m[1].copy())
        m[0] = continuous(m[0])
    return out


def skim(q, hips):
    """A foot on its way somewhere clears the floor: a step that brushes it reads as sliding, and player/humanoid.gd takes a
    foot within 4.5 cm of the floor for one that stands."""
    p, before = fk(q, hips), q.copy()
    for leg, a in ((0, 13), (1, 16)):
        speed = gauss(np.linalg.norm(np.gradient(p[:, a] * [1, 0, 1], axis=0), axis=1) * FPS, 2.0)
        lift = gauss(np.maximum(ANKLE + .075 * smoothstep(speed, .2, .6) - p[:, a, 1], 0), 1.0)
        for f in np.flatnonzero(lift > .003):
            two_bone(q, hips, f, leg, p[f, a] + [0, lift[f], 0], 1.0)
    for b in (11, 12, 14, 15):  # as in lock_feet: the knee pops where the leg is nearly straight
        q[:, b] = qmul(smooth_q(qmul(q[:, b], qinv(before[:, b])), 1.3), before[:, b])


# ------------------------------------------------------------------ two people
def seg_gap(a0, a1, b0, b1):
    """Shortest distance between two segments, sampled: good to a centimetre at this size."""
    u = np.linspace(0, 1, 5)
    a = a0[:, None] + (a1 - a0)[:, None] * u[None, :, None]
    b = b0[:, None] + (b1 - b0)[:, None] * u[None, :, None]
    return np.linalg.norm(a[:, :, None] - b[:, None], axis=-1).min((1, 2))


def place(spec, a, b, notes):
    """Where the second one stands, seen from the first: [x, z, yaw]. Hands that meet, meet; bodies never do."""
    if "side" in spec:
        start = np.array([spec["side"], 0.0, 0.0])
    else:
        start = np.array([0.0, -spec["pair"], np.pi])
    pa, pb = fk(*a), fk(*b)
    n = len(pa)
    pick = np.arange(0, n, 4)
    touch = spec.get("touch")
    if touch:
        ia, ib = BONES.index(touch[0]), BONES.index(touch[1])
        far = (-(pa[:, ia, 2] - pa[:, 0, 2]) - (pb[:, ib, 2] - pb[:, 0, 2])) if touch[0] != "chest" else \
            sum(-(p[:, h, 2] - p[:, 0, 2]) for p in (pa, pb) for h in (7, 10))
        when = np.flatnonzero(far > np.percentile(far, 86))

    def moved(v):
        r = qaxis(np.tile(UP, (n * 17, 1)), np.full(n * 17, v[2])).reshape(n, 17, 4)
        return qrot(r, pb) + [v[0], 0, v[1]]

    def cost(v):
        w = moved(v)
        A, B = pa[pick], w[pick]
        c = 0.0
        for (i, j), (k, l), least in (((0, 2), (0, 2), .36), ((3, 4), (3, 4), .24), ((9, 10), (0, 2), .21), ((6, 7), (0, 2), .21),
                                      ((0, 2), (9, 10), .21), ((0, 2), (6, 7), .21), ((11, 12), (14, 15), .13), ((14, 15), (11, 12), .13),
                                      ((11, 12), (11, 12), .13), ((14, 15), (14, 15), .13), ((9, 10), (3, 4), .17), ((3, 4), (9, 10), .17)):
            c += 3.0 * (np.maximum(least - seg_gap(A[:, i], A[:, j], B[:, k], B[:, l]), 0) ** 2).mean() ** .5
        if touch:
            d = np.linalg.norm(pa[when, ia] - w[when, ib], axis=1)
            c += np.maximum(d - (.11 if touch[0] != "chest" else .40), 0).mean() * 1.6
        c += .12 * np.linalg.norm(v[:2] - start[:2]) + .10 * abs(v[2] - start[2])
        return c

    best, v = cost(start), start.copy()
    rng = np.random.default_rng(7)
    step = np.array([.25, .25, .5])
    for i in range(700):
        w = v + rng.normal(size=3) * step * (1 - i / 760.0)
        c = cost(w)
        if c < best:
            best, v = c, w
    w = moved(v)
    gap = seg_gap(pa[pick, 0], pa[pick, 2], w[pick, 0], w[pick, 2]).min()
    say = "second at %.2f, %.2f turned %.0f; trunks %.2f m apart at least" % (v[0], v[1], np.degrees(v[2]), gap)
    if touch:
        d = np.linalg.norm(pa[:, ia] - w[:, ib], axis=1)
        say += "; %s to %s %.2f m at %.1f s" % (touch[0], touch[1], d.min(), d.argmin() / FPS)
    notes.append(say)
    return [round(float(x), 3) for x in v]


# ------------------------------------------------------------------ looking
def sheet(name, made, mate, info, path, cols=14):
    try:
        from PIL import Image, ImageDraw
    except ImportError:  # the clips do not need them
        return
    W, H, scale = 140, 190, 78.0
    img = Image.new("RGB", (W * cols, H + 14), (20, 22, 30))
    d = ImageDraw.Draw(img)
    cam = unit(np.array([.75, 0, -.66] if len(made) < 2 or "side" in MOVES[name] else [1.0, 0, -.12]))
    side = np.cross(UP, cam)
    ps = []
    for k, (q, h) in enumerate(made):
        p = fk(q, h)
        if k:
            r = qaxis(np.tile(UP, (len(p) * 17, 1)), np.full(len(p) * 17, mate[2])).reshape(len(p), 17, 4)
            p = qrot(r, p) + [mate[0], 0, mate[1]]
        ps.append(p)
    mid = np.mean([p[:, 0].mean(0) for p in ps], 0) * [1, 0, 1]
    for c in range(cols):
        f = int(round(c * (len(ps[0]) - 1) / (cols - 1)))
        x0 = c * W + W / 2
        d.line([(c * W, H - 14), (c * W + W, H - 14)], fill=(60, 62, 74))
        for k, p in enumerate(ps):
            flat = lambda v: (x0 + (v - mid) @ side * scale, H - 14 - (v[1] - ((v - mid) @ cam) * .12) * scale)
            tones = [((90, 170, 255), (255, 200, 90)), ((120, 230, 140), (255, 130, 180))][k]
            for j, par in enumerate(PARENT):
                if par >= 0:
                    d.line([flat(p[f, par]), flat(p[f, j])], fill=tones[1] if BONES[j].endswith(".R") else tones[0], width=4 if j < 5 else 3)
            x, y = flat(p[f, 4])
            d.ellipse([x - 6, y - 14, x + 6, y], outline=tones[0], width=2)
        d.text((c * W + 3, H), "%.1f" % (f / FPS), fill=(150, 150, 160))
    d.text((3, 2), "%s  %s" % (name, info), fill=(255, 220, 120))
    img.save(path)


# ------------------------------------------------------------------ writing
GAME_ORDER = [0, 1, 2, 3, 4, 5, 6, 7, 11, 12, 13, 8, 9, 10, 14, 15, 16]  # our bone k is the clip bone GAME_ORDER[k] (Humanoid.BONES)


def local(q):
    """Each bone from its parent, in the order player/humanoid.gd keeps its bones: nothing left to work out while playing."""
    out = q.copy()
    for i, p in enumerate(PARENT):
        if p >= 0:
            out[:, i] = qmul(qinv(q[:, p]), q[:, i])
    return continuous(unit(out[:, GAME_ORDER]))


def pack(q, hips, wide):
    """17 quaternions, hips and (only where they differ) both arms of a broad body, as 16-bit whole numbers."""
    n = len(q)
    flat = np.concatenate([local(q).reshape(n, 68), hips / 2.0], 1)
    if wide is not None:
        flat = np.concatenate([flat, local(wide)[:, [5, 6, 7, 11, 12, 13]].reshape(n, 24)], 1)
    return np.clip(np.round(flat * 32767), -32767, 32767).astype("<i2")


PACK = PACKER.replace(".to_float32_array()", "").replace('\t\tres.set_meta("board", FileAccess.get_file_as_bytes(dir.path_join(file.get_basename() + ".board")))\n', "")


def write(clips, out):
    os.makedirs(out, exist_ok=True)
    index_path = os.path.join(out, "index.json")
    index = json.load(open(index_path)) if os.path.exists(index_path) else {}
    with tempfile.TemporaryDirectory() as tmp:
        for cid, (info, data) in clips.items():
            data.tofile(os.path.join(tmp, cid + ".body"))
            index[cid] = info
        script = os.path.join(tmp, "pack.gd")
        with open(script, "w") as f:
            f.write(PACK)
        run = subprocess.run(["godot", "--headless", "--path", tmp, "--script", script, "--", tmp, os.path.abspath(out)],
                             capture_output=True, text=True)
        lost = [c for c in clips if not os.path.exists(os.path.join(out, c + ".res"))]
        if run.returncode or lost:
            raise Problem("godot did not write %s\n%s" % (", ".join(lost), (run.stdout + run.stderr)[-1500:]))
    with open(index_path, "w") as f:
        json.dump(index, f, separators=(",", ":"), sort_keys=True)


def build(only, cache, out, sheets):
    clips = {}
    os.makedirs(sheets, exist_ok=True)
    for name, spec in MOVES.items():
        if only and name not in only:
            continue
        notes = []
        ids = parts(name, spec)
        made = body(spec, [load(cache, take) for _, take in ids], notes)
        for m in made:
            m[0] = outside(m[0], m[1], SLIM) if not spec.get("seat") else outside(m[0], m[1], SLIM, .03)
        mate = place(spec, made[0], made[1], notes) if len(made) > 1 else None
        if spec.get("step"):  # they meet in the middle: a step in before it, a step back after it
            t = np.arange(len(made[0][0])) / FPS
            near = (1 - smoothstep(np.minimum(t, 9), 1.9, 3.1)) * smoothstep(t, 0, .55)
            for m in made:
                m[1] = m[1] + np.outer(near, [0, 0, -spec["step"]])
                lock_feet(m[0], m[1], np.zeros((len(t), 3)), m[1].copy())
                m[0] = continuous(m[0])
            mate = [round(mate[0] + np.sin(mate[2]) * spec["step"], 3), round(mate[1] - spec["step"] + np.cos(mate[2]) * spec["step"], 3), mate[2]]
        for k, ((cid, _), (q, hips)) in enumerate(zip(ids, made)):
            wide = None
            if not spec.get("seat"):
                big = outside(q, hips, BROAD)
                turn = np.degrees(2 * np.arccos(np.clip(np.abs(np.sum(big * q, -1)), 0, 1))).max()
                wide = big if turn > 2 else None
            clips[cid] = ({"n": len(q), "loop": bool(spec.get("loop")), "seat": bool(spec.get("seat")), "upper": bool(spec.get("upper")), "hold": bool(spec.get("hold")),
                           "wide": wide is not None, "mate": (mate if k == 0 else None), "side": "side" in spec}, pack(q, hips, wide))
        sheet(name, made, mate, "%.1f s %s" % (len(made[0][0]) / FPS, "loop" if spec.get("loop") else ""), os.path.join(sheets, name + ".png"))
        print("%-10s %.1f s  %s" % (name, len(made[0][0]) / FPS, "; ".join(notes)), flush=True)
    write(clips, out)
    size = sum(os.path.getsize(f) for f in glob.glob(os.path.join(out, "*")))
    print("%d clips, %.0f KB in %s" % (len(clips), size / 1024, out))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("what", choices=["read", "build", "list"])
    p.add_argument("names", nargs="*")
    p.add_argument("--cache", default=os.path.expanduser("~/.cache/moves-import"))
    p.add_argument("--out", default=OUT)
    p.add_argument("--sheets", default="")
    p.add_argument("--blender", default="blender")
    o = p.parse_args()
    try:
        if o.what == "read":
            read(o.names, o.cache, o.blender)
        elif o.what == "build":
            lost = [n for n in o.names if n not in MOVES]
            if lost:
                raise Problem("no such move: %s. There are: %s" % (", ".join(lost), ", ".join(MOVES)))
            build(o.names, o.cache, o.out, o.sheets or os.path.join(o.cache, "sheets"))
        else:
            for n, s in MOVES.items():
                print("%-11s %-42s %4.1f to %4.1f s  %s" % (n, s["take"], *s["t"], "loop" if s.get("loop") else ""))
    except Problem as err:
        sys.exit("moves_import: %s" % err)


if __name__ == "__main__":
    main()
