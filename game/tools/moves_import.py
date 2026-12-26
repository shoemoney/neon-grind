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
from mocap import (ANKLE, BONES, CANON, PARENT, REST, continuous, crossfade, find_loop, fk, gauss, ground, level_gaze, limit, lock_feet, qarc,
                   qaxis, qinv, qmul, qrot, qslerp, smooth_q, two_bone, unit)
from skate_import import PACKER, Problem, Raw, RestProblem, Source, smoothstep

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(GAME, "assets", "people_bought", "moves")
FPS = 30.0
UP = np.array([0, 1.0, 0])
BACK = 0.17  # how far behind the hips' place on the seat his head may be: the back of the throne is there
SEAT = 0.47  # hips joint of a 1.8 m body above the floor in front of the throne (ai/seat.gd)
CHAIR = 0.47  # the same on the folding chair of the audience (props/chair.res, its seat facing where he looks, its origin 0.1 behind him)
CHAIR_BACK = 0.13  # how far behind that the chest may be before it is in the chair's back
CHAIR_CLEAR = -0.26  # the ankles of one who stands before it, at least this far in front

# id: source take, seconds of it, and what it is. "loop" lets the seam fall anywhere between the first number (shortest
# length) and the ends of the range. "seat" puts the hips on the throne. "pair" face each other so far apart, "side" stand
# beside each other and look the same way. "gaze": degrees his eyes are above level. "hold" stays in its last picture. "touch": [hand of this one, joint of the other]: decides where the other one stands.
# "chair": sits on the folding chair; he may get up from it, and "then" names more seconds of the take that bring him back
# down (the second before the first: played backwards). "solo": made by two, but each is on his own. "wrap": a loop whose feet
# are settled across the seam. "one": made by one man, although its name ends in "-m". The women's takes (bop_b, sway_b) need the female dummy, which lies in another pack.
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
    # the audience on its folding chairs ...
    "fan_sit": dict(take="courtside-rest-m2", t=(9.0, 12.1), loop=2.5, chair=1, wrap=1),
    "fan_tight": dict(take="watchgame_tight", t=(0.3, 4.6), loop=2.6, chair=1, wrap=1),
    "fan_cheer_a": dict(take="courtside-cheer-m2", t=(3.3, 5.8), then=[(4.8, 3.3)], chair=1),
    "fan_cheer_b": dict(take="watchgame_uptop", t=(3.7, 6.7), then=[(5.2, 3.7)], chair=1),
    "fan_dance": dict(take="watchgame_happydancing", t=(5.2, 8.6), then=[(7.2, 5.2)], chair=1),
    "fan_five": dict(take="watchgame_highfive", t=(4.0, 6.7), then=[(5.2, 4.0)], chair=1),
    "fan_shame": dict(take="watchgame_shame", t=(1.6, 5.6), chair=1, gaze=-30),
    "fan_upset": dict(take="watchgame_upset", t=(3.8, 6.6), then=[(8.0, 9.5)], chair=1),
    "fan_lose_a": dict(take="courtside-lose-m1", t=(2.6, 5.1), then=[(4.3, 2.6)], chair=1),
    "fan_lose_b": dict(take="watchgame_pity", t=(5.0, 9.4), chair=1),
    # ... on its feet, and whoever plays the records
    "bop": dict(take="dancetomusic_", t=(0.5, 10.5), loop=4.0, face="hips", solo=1, wrap=1),
    "sway": dict(take="swaytomusic_", t=(0.5, 11.8), loop=4.0, face="hips", solo=1, wrap=1),
    "dj_scratch": dict(take="dj_scratch", t=(0.8, 4.6), loop=2.5, face="hips", wrap=1),
    "dj_perk": dict(take="dj_perkup", t=(6.8, 12.4), loop=3.0, face="hips", wrap=1),
    # riot. "walk": on the spot, -Z is the way he goes, and the index says how fast ("speed"). "release": the hand that
    # lets go, and the index says when ("at").
    "shield_walk": dict(take="duck-walk-shield-loop-m1", t=(1.0, 14.0), loop=2.5, walk=1),
    "shield_creep": dict(take="squat-walk-shield-loop-m1", t=(0.2, 8.2), loop=2.5, walk=1),
    "shield_face": dict(take="confront-shield-m1", t=(1.0, 12.0), loop=4.0, face="hips"),
    "march": dict(take="protest-march-loop-m1", t=(0.2, 9.6), loop=2.0, walk=1),
    "march_sign": dict(take="protest-march-sign-loop-m1", t=(0.2, 9.2), loop=2.0, walk=1),
    "march_fist": dict(take="intense-protest-march-loop-m1", t=(0.3, 12.0), loop=3.0, walk=1, fast=38),
    "clamour": dict(take="clamour-m", t=(1.0, 12.0), loop=4.0, face="hips", one=1, fast=38),
    "protest": dict(take="protest-inplace-loop-m1", t=(1.0, 12.0), loop=4.0, face="hips"),
    "throw_bottle": dict(take="grab-lightup-throw-m", t=(6.2, 7.9), release="hand.R", face="hips", one=1, fast=38),
    "throw_rock": dict(take="pick-throw-m1", t=(0.5, 3.0), release="hand.R", face="hips", fast=38),
    # up again
    "kip_up": dict(take="g1-getup-kip-up", t=(1.9, 4.0), hold=1, fast=38),
    "hand_up": dict(take="g2-getup-handstand-kip-up", t=(1.5, 3.4), hold=1, fast=38),
}


# ------------------------------------------------------------------ fights of two (ai/duet.gd)
# name: the take of the one who does it and of the one it is done to (same clock), the seconds of them that are kept, and
# where the two meet: "hit" [(second of the take, joint)] for blows, "grip" (from, to) for holds and throws, "miss" for a
# blow that is dodged. "rod": what the hand holds reaches that much further. "tags": what a caller may ask for. "holds":
# what the doer may have in his hands ("" nothing). Kicks leave the hands free, so he can hold a board through them.
FREE, KICK, BAT = [""], ["", "board", "bat"], ["bat"]


def duet(a, b, t, tags, holds=FREE, **more):
    return dict(a=a, b=b, t=t, tags=tags, holds=holds, **more)


def named(n, a, b):
    return n + "-attack-" + a, n + "-" + b


DUETS = {
    # punches
    "jaw": duet(*named("f1", "straight-punch01", "fall-to-ground-side-up01"), (0.2, 3.2), ["punch", "takedown"], hit=[(0.87, "hand.R")]),
    "flat": duet(*named("f2", "straight-punch02", "fall-to-ground-face-up01"), (0.2, 3.2), ["punch", "takedown"], hit=[(0.9, "hand.R")]),
    "uppercut": duet(*named("ko1", "uppercut", "fall-to-ground-sprawl"), (1.5, 4.8), ["punch", "takedown"], hit=[(2.43, "hand.L"), (1.93, "hand.R")]),
    "combo": duet(*named("h1", "punches", "hit-punches"), (1.1, 3.6), ["punch", "combo"], hit=[(1.63, "hand.R"), (2.47, "hand.R"), (3.03, "hand.R")]),
    "spar": duet("s1-sparring-punch-m1", "s1-sparring-punch-m2", (1.6, 3.6), ["punch", "combo"], hit=[(2.17, "hand.R"), (2.73, "hand.L")]),
    "floor": duet("p1-standoff-block-and-straight-punch", "p1-standoff-push-and-knockout", (6.4, 9.8), ["punch", "takedown"], hit=[(7.23, "hand.R")]),
    # kicks
    "roundhouse": duet("f3-attack-roundhouse-kick-", "f3-fall-to-ground-tripped-over01", (0.4, 3.5), ["kick", "takedown", "finisher"], KICK, hit=[(1.23, "foot.R")]),
    "sweep": duet(*named("f4", "throw-kick", "fall-to-ground-tripped-over02"), (0.5, 3.9), ["kick", "takedown", "finisher"], KICK, hit=[(1.23, "foot.L")]),
    "boot": duet(*named("g2", "front-kick", "getup-handstand-kip-up"), (0.4, 1.65), ["kick", "takedown", "finisher"], KICK, hit=[(1.07, "foot.R")]),
    "push_kick": duet(*named("g1", "push-kick", "getup-kip-up"), (0.4, 1.9), ["kick", "takedown"], KICK, hit=[(1.0, "foot.R")]),
    "front_kick": duet(*named("b2", "front-kick", "fall-kickout"), (2.6, 5.6), ["kick", "takedown", "finisher"], KICK, hit=[(3.3, "foot.R")]),
    "axel": duet(*named("b3", "reverse-turning-kick", "fall-double-axel-down"), (2.4, 5.2), ["kick", "takedown", "finisher"], KICK, hit=[(3.13, "foot.R")]),
    "hood": duet(*named("ko2", "hood-kicks", "fall-to-ground-axel-down"), (2.6, 5.8), ["kick", "takedown", "finisher"], KICK, hit=[(3.37, "foot.R")]),
    "hammer": duet("ko3-attack-hammer-fist", "ko3-fall-to-ground-side-up02", (2.6, 5.8), ["punch", "takedown"], hit=[(3.73, "hand.R")]),
    # throws: the doer of t1 and t2 is the file that says "hit" or "defense"
    "suplex": duet("t1-hit-suplex", "t1-attack-thrown", (0.9, 5.2), ["throw", "takedown"], grip=(1.0, 3.0)),
    "judo": duet("t2-defense-judo-throw", "t2-fall-wheel-kick", (4.4, 7.1), ["throw", "takedown"], grip=(4.6, 5.4)),
    "shoulder": duet("t3-attack-shoulder-throw", "t3-fall-shoulder-throw", (1.2, 4.4), ["throw", "takedown"], grip=(1.9, 2.9)),
    "slam": duet("t4-attack-knee-strike", "t4-fall-belly-to-back-slam", (3.0, 6.4), ["throw", "takedown"], grip=(3.3, 4.6)),
    "headlock": duet("t5-attack-headlock-takeover", "t5-fall-headlock-takeover", (1.0, 4.2), ["throw", "takedown"], grip=(1.1, 2.4)),
    # blows that find nothing
    "duck": duet(*named("d3", "jump-kick", "dodge-duck"), (1.0, 3.1), ["dodge"], KICK, miss=[(2.13, "foot.L")]),
    "roll_back": duet(*named("d4", "reverse-and-front-snap-kick", "dodge-roll-back"), (0.6, 5.8), ["dodge"], KICK, miss=[(1.33, "foot.R")]),
    "roll_over": duet(*named("d5", "straight-punch-and-elbow", "dodge-roll-over"), (2.3, 5.5), ["dodge"], miss=[(2.9, "foot.R")]),
    "slip": duet("s2-sparring-kicks", "s2-sparring-dodges01", (0.6, 3.0), ["dodge"], KICK, miss=[(1.73, "foot.L"), (1.0, "hand.L")]),
    # guards with their batons, and what comes after
    "beating": duet("takecontrol-baton-hit-m2", "being-hit-fall-m3", (0.2, 4.0), ["baton", "takedown"], BAT, hit=[(0.8, "hand.R")], rod=0.5),
    "cuff": duet("takecontrol-push-down-handcuff-m", "being-push-down-handcuffed-m", (0.4, 7.4), ["arrest"], grip=(1.6, 7.0)),
    "march_off": duet("takecontrol-handcuff-walk-m", "being-handcuffed-walk-m", (2.4, 8.6), ["arrest"], grip=(3.0, 8.4)),
}
# the trunk and limbs of the other one as capsules: (from, to, thickness)
FLESH = (((0, 2), .15), ((3, 4), .11), ((11, 12), .09), ((14, 15), .09), ((12, 13), .06), ((15, 16), .06), ((5, 6), .05), ((8, 9), .05))
FAST = 56.0  # degrees a bone may turn in a thirtieth of a second in a fight (the free ones are held to 65 too)
END = {"hand": .07, "foot": .07}  # from the joint to what touches: knuckles beyond the wrist, instep beyond the ankle


def capsule(p, a, b):
    """Nearest point of the segment a-b to p, and how far it is (arrays of points)."""
    d = b - a
    t = np.clip(((p - a) * d).sum(-1) / np.maximum((d * d).sum(-1), 1e-9), 0, 1)
    near = a + d * t[..., None]
    return near, np.linalg.norm(p - near, axis=-1)


def tip(p, f, joint, rod):
    """What of him does the touching at frame f: the joint, or the end of what that hand holds."""
    j = BONES.index(joint)
    at = p[f, j]
    return at + unit(at - p[f, j - 1]) * rod if rod else at


def duet_body(spec, cache):
    """Both as the game will wear them, each from where he stood at the start of the take's window."""
    made = []
    for k, take in enumerate((spec["a"], spec["b"])):
        s = load(cache, take)
        q = rotations(s)
        pos, ankle = joints(s)
        q, pos = stretch(spec, [q, pos])
        q = continuous(q)
        xz = (pos[:, 0] - pos[0, 0]) * [1, 0, 1]
        hips = ground(q, pos - pos[0, 0] * [1, 0, 1], ankle, np.stack([xz[:, 0], xz[:, 2]], 1))
        hips[:, 0], hips[:, 2] = xz[:, 0], xz[:, 2]
        if k == 0:
            skim(q, hips)  # not the one who goes down: legs that fly are not steps
        lock_feet(q, hips, np.zeros((len(q), 3)), hips.copy())
        made.append([continuous(q), hips])
    n = min(len(m[0]) for m in made)
    return [[m[0][:n], m[1][:n]] for m in made]


def moved(p, v):
    """Joints (frames, 17, 3) turned v[2] about the vertical and shifted by v[0], v[1]."""
    c, s = np.cos(v[2]), np.sin(v[2])
    out = p.copy()
    out[..., 0] = p[..., 0] * c + p[..., 2] * s + v[0]
    out[..., 2] = -p[..., 0] * s + p[..., 2] * c + v[1]
    return out


def meet(spec, pa, pb):
    """Where the second one started, in the first one's take: [x, z, yaw]. The takes are each centred on their own actor,
    so this is found from the motion itself: what touches meets the other's body, and bodies do not pass through."""
    n = len(pa)
    frame = lambda t: int(np.clip(round((t - spec["t"][0]) * FPS), 1, n - 3))
    pick = np.arange(0, n, 3)

    def spread(p, i, j, c):
        u = np.linspace(0, 1, c)[None, :, None]
        return p[:, i][:, None] + (p[:, j] - p[:, i])[:, None] * u

    rad = np.r_[[.15] * 5, [.08] * 8]
    body_of = lambda p: np.concatenate([spread(p, 0, 2, 5), spread(p, 11, 13, 4), spread(p, 14, 16, 4)], 1)
    ours = body_of(pa[pick])
    events = spec.get("hit") or spec.get("miss") or []

    def cost(v):
        w = moved(pb, v)
        d = np.linalg.norm(ours[:, :, None] - body_of(w[pick])[:, None], axis=-1)
        over = np.maximum(rad[:, None] + rad[None] - d, 0).max((1, 2))
        c = .08 * abs(v[2])
        if "grip" in spec:
            g = np.arange(frame(spec["grip"][0]), frame(spec["grip"][1]), 2)
            near = np.full((len(g), 2), 9.0)
            for k, h in enumerate((7, 10)):
                for (i, j), r in FLESH:
                    near[:, k] = np.minimum(near[:, k], np.maximum(capsule(pa[g, h], w[g, i], w[g, j])[1] - r, 0))
            return c + np.sqrt((over ** 2).mean()) + 3 * np.minimum(near.min(1), .8).mean() + np.minimum(near.max(1), .8).mean()
        c += 4 * np.sqrt((over ** 2).mean()) + np.percentile(over, 95)
        for i, (sec, joint) in enumerate(events):
            f = frame(sec)
            rod = spec.get("rod", 0)
            gap = []
            for fo in (f - 1, f, f + 1, f + 2):
                at = tip(pa, fo, joint, rod)
                gap.append(min(capsule(at, w[fo, a], w[fo, b])[1] - r - END[joint[:4]] for (a, b), r in FLESH[:4 if "hit" in spec else 2]))
            want = 0.0 if "hit" in spec else .2
            c += (4.0 if i == 0 else 1.5) * min(abs(min(gap) - want), .6)
        return c

    rng = np.random.default_rng(3)
    start = [(cost(np.array([x, z, 0.0])), x, z) for x in np.arange(-3.0, 3.01, .3) for z in np.arange(-3.0, 3.01, .3)]
    best = (9e9, None)
    for c, x, z in sorted(start)[:6]:
        v = np.array([x, z, 0.0])
        for i in range(220):
            k = 1 - i / 230
            u = v + rng.normal(size=3) * [.15 * k, .15 * k, .12 * k]
            u[2] = np.clip(u[2], -.45, .45)
            cu = cost(u)
            if cu < c:
                c, v = cu, u
        if c < best[0]:
            best = (c, v)
    return best[1]


def touch(spec, a, b, v, notes):
    """The last few centimetres: the fist, foot or baton is taken onto the body it was thrown at, so that nobody falls
    from a blow that stayed in the air."""
    if "hit" not in spec:
        return
    q, hips = a
    w = moved(fk(*b), v)
    n = len(q)
    first = None
    for sec, joint in spec["hit"]:
        f0 = int(np.clip(round((sec - spec["t"][0]) * FPS), 1, n - 3))
        rod, extra = spec.get("rod", 0), END[joint[:4]]
        p = fk(q, hips)
        best = None
        for f in range(max(f0 - 3, 1), min(f0 + 4, n)):
            at = tip(p, f, joint, rod)
            for (i, j), r in FLESH[:4]:
                near, d = capsule(at, w[f, i], w[f, j])
                if best is None or d - r - extra < best[0]:
                    best = (float(d - r - extra), f, (near - at) * max(float(d - r - extra * .6), 0) / max(float(d), 1e-6))
        gap, f, push = best
        first = f if first is None else first
        if gap <= .01:
            continue
        if gap > .45:
            notes.append("%s STAYS %.2f m off at %.2f s" % (joint, gap, f / FPS))
            continue
        side = joint[-1]
        goals = {g: fk(q[g:g + 1], hips[g:g + 1])[0, BONES.index(joint)] + push * max(0.0, 1 - abs(g - f) / 6.0) ** 1.0
                 for g in range(max(f - 5, 0), min(f + 6, n))}
        for g, goal in goals.items():
            if joint.startswith("hand"):
                reach(q, hips, g, ARMS[side], goal)
            else:
                two_bone(q, hips, g, 0 if side == "L" else 1, goal, 1.0)
        after = fk(q, hips)
        left = min(capsule(tip(after, f, joint, rod), w[f, i], w[f, j])[1] - r - extra for (i, j), r in FLESH[:4])
        notes.append("%s %.2f -> %.2f m at %.2f s" % (joint, gap, left, f / FPS))
    a[0] = continuous(q)
    return first


def build_duet(name, spec, cache, sheets):
    notes = []
    made = duet_body(spec, cache)
    if "grip" not in spec:
        for m in made:
            m[0] = outside(m[0], m[1], SLIM)
    for m in made:
        m[0] = calm(m[0], FAST)
    v = meet(spec, fk(*made[0]), fk(*made[1]))
    struck = touch(spec, made[0], made[1], v, notes)
    # the first looks at where the second starts, and the second back: face to face, so far apart
    far = float(np.hypot(v[0], v[1]))
    yaw = float(np.arctan2(-v[0], -v[1]))
    for m, turn in zip(made, (yaw, yaw + np.pi - v[2])):
        m[0], m[1] = turned(m[0], m[1], turn)
        m[0] = continuous(m[0])
    n = len(made[0][0])
    pa, pb = fk(*made[0]), moved(fk(*made[1]), [0, -far, np.pi])
    events = spec.get("hit") or spec.get("miss")
    at = (events[0][0] if events else spec["grip"][0]) - spec["t"][0]
    if struck is not None:
        at = struck / FPS
    f = int(np.clip(round(at * FPS), 1, n - 2))
    hips = made[1][1]
    low = np.flatnonzero((hips[:, 1] + REST[0, 1] < .36) & (np.arange(n) > f))
    ends_down = bool(hips[-1, 1] + REST[0, 1] < .45)
    info = {"kind": "duet", "pair": name, "tags": spec["tags"], "holds": spec["holds"], "at": round(at, 3), "reach": round(far, 3),
            "down": round(low[0] / FPS, 3) if len(low) else None, "ends_down": ends_down, "grip": "grip" in spec, "rod": spec.get("rod", 0),
            "limb": events[0][1] if events else "hand.R", "span": 4.0}
    q_b = made[1][0]
    head = fk(q_b[-1:], made[1][1][-1:])[0]
    head = head[4] - head[0]
    info["lies"] = round(float(np.degrees(np.arctan2(-head[0], -head[2]))))  # degrees, seen from where he began
    info["face_down"] = bool(qrot(q_b[-1, 2], np.array([0, 0, -1.0]))[1] < 0)
    part = BONES.index(events[0][1]) if events else 10
    go = unit(pa[min(f + 1, n - 1), part] - pa[max(f - 3, 0), part])
    info["way"] = [round(float(x), 2) for x in go]
    info["high"] = round(float(pa[f, part, 1]), 2)
    # how much of the distance is the doer's own reach: a narrow man's arm ends sooner, a deep one is met sooner
    info["fore"] = round(float(np.clip(-pa[f, part, 2], 0, far)) if events else far * 0.5, 3)
    clips = {}
    for k, (q, hips) in enumerate(made):
        travel = np.abs(hips[:, [0, 2]]).max()
        if travel > 3.9:
            raise Problem("%s goes %.1f m: more than a clip can say" % (name, travel))
        wide = None
        if not spec.get("grip"):
            big = outside(q, hips, BROAD)
            turn = np.degrees(2 * np.arccos(np.clip(np.abs(np.sum(big * q, -1)), 0, 1))).max()
            wide = calm(big, FAST) if turn > 2 else None
        cid = name + "_" + "ab"[k]
        clips[cid] = (dict(info, role="ab"[k], n=len(q), loop=False, seat=False, upper=False, hold=k == 1 and ends_down,
                           wide=wide is not None, side=False, mate=[0.0, round(-far, 3), round(float(np.pi), 4)] if k == 0 else None),
                      pack(q, hips, wide, 4.0))
    sheet_duet(name, made, far, info, os.path.join(sheets, name + ".png"))
    print("%-10s %.1f s  apart %.2f  at %.2f  down %s  %s" % (name, n / FPS, far, at, info["down"], "; ".join(notes)), flush=True)
    return clips


def sheet_duet(name, made, far, info, path, cols=12):
    try:
        from PIL import Image, ImageDraw
    except ImportError:
        return
    W, H, scale = 170, 200, 80.0
    img = Image.new("RGB", (W * cols, H + 16), (20, 22, 30))
    d = ImageDraw.Draw(img)
    pa, pb = fk(*made[0]), moved(fk(*made[1]), [0, -far, np.pi])
    frames = sorted(set([int(x) for x in np.linspace(0, len(pa) - 1, cols - 1)] + [int(round(info["at"] * FPS))]))
    for c, f in enumerate(frames[:cols]):
        mid = (pa[f, 0] + pb[f, 0]) / 2 * [1, 0, 1]
        x0 = c * W + W / 2
        for k, p in enumerate((pa, pb)):
            flat = lambda x: (x0 - (x - mid)[2] * scale, H - 14 - (x[1] + (x - mid)[0] * .18) * scale)
            tones = [((90, 170, 255), (255, 200, 90)), ((120, 230, 140), (255, 130, 180))][k]
            for j, par in enumerate(PARENT):
                if par >= 0:
                    d.line([flat(p[f, par]), flat(p[f, j])], fill=tones[1] if BONES[j].endswith(".R") else tones[0], width=4 if j < 5 else 3)
            x, y = flat(p[f, 4])
            d.ellipse([x - 6, y - 14, x + 6, y], outline=tones[0], width=2)
        hit = f == int(round(info["at"] * FPS))
        d.text((c * W + 3, H), "%.2f%s" % (f / FPS, " <<" if hit else ""), fill=(255, 90, 90) if hit else (150, 150, 160))
    d.text((3, 2), name, fill=(255, 220, 120))
    img.save(path)


def parts(name, spec):
    """[(clip id, take)] of one entry: two of each when the take was made by two."""
    take = spec["take"]
    if spec.get("one"):  # "-m" in the riot pack only says that it is a man
        return [(name, take)]
    if take.endswith("-m"):
        return [(name + "_a", take + "1"), (name + "_b", take + "2")]
    if take.endswith("_"):
        return [(name + "_a", take + "m"), (name + "_b", take + "f")]
    return [(name, take)]


def bare(path):
    return re.sub(r"[-_]\d{5,}$", "", os.path.splitext(os.path.basename(path))[0])


# ------------------------------------------------------------------ reading
def read(folders, cache, blender, jobs=5):
    want = {take for n, s in MOVES.items() for _, take in parts(n, s)} | {s[k] for s in DUETS.values() for k in "ab"}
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


ARMS = {"L": (5, 6, 7), "R": (8, 9, 10)}  # the bones of each arm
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


def stretch(spec, x):
    """The pictures of one entry, 30 a second: "t", and whatever "then" adds to it, run into each other over 0.4 s."""
    out = None
    for t0, t1 in [spec["t"]] + spec.get("then", []):
        a, b = int(round(t0 * 60)), int(round(t1 * 60))
        part = [v[min(a, len(v) - 1):b:2] if b > a else v[min(a, len(v) - 1):b:-2] for v in x]
        if out is None:
            out = part
            continue
        n = min(12, len(part[0]), len(out[0]))
        w = smoothstep(np.linspace(0, 1, n + 2)[1:-1], 0, 1)
        mixed = [qslerp(out[0][-n:], part[0][:n], np.tile(w[:, None, None], (1, 17, 1))),
                 out[1][-n:] + (part[1][:n] - out[1][-n:]) * w[:, None, None]]
        out = [np.concatenate([o[:-n], m, p[n:]]) for o, m, p in zip(out, mixed, part)]
    return out


def sit_down(q, hips, seated, notes):
    """sit() for one who may get up from his folding chair: only what is sitting comes down (or up) to the seat."""
    before = fk(q, hips)
    hips = hips.copy()
    # its back is in the way of one who throws himself back: he slides forward and sits up a little, as on the throne
    for _ in range(3):
        over = gauss(np.maximum(fk(q, hips)[:, 2, 2] - CHAIR_BACK, 0) * seated, 4)
        hips[:, 2] -= np.minimum(over, .10) * .5
        lean = qaxis(np.tile([1.0, 0, 0], (len(q), 1)), -over * 1.2)
        q[:, :11] = qmul(np.broadcast_to(lean[:, None], (len(q), 11, 4)), q[:, :11])
    # on his feet he stands clear of the seat in front of him, where his feet were while he sat
    up, ahead = seated < .2, np.zeros(len(q))
    if up.any():
        behind = np.percentile(before[up][:, [13, 16], 2].max(1), 75)
        ahead = max(behind - CHAIR_CLEAR, 0) * gauss(1 - seated, 5)
        hips[:, 2] -= ahead
    drop = (CHAIR - (np.median(hips[seated > .5, 1]) + REST[0, 1])) * seated
    hips[:, 1] += drop
    for leg, a in ((0, 13), (1, 16)):
        down = gauss((before[:, a, 1] < ANKLE + .07).astype(float), 3)
        for f in range(len(q)):
            two_bone(q, hips, f, leg, before[f, a] + np.array([0, drop[f] * (1 - down[f]), -ahead[f]]), 1.0)
    p = fk(q, hips)
    on = seated > .5
    notes.append("seated %.0f%%, head %.2f chest %.2f behind the seat, hands %.2f and up, feet %.2f to %.2f behind it" %
                 (100 * on.mean(), p[on, 4, 2].max(), p[on, 2, 2].max(), p[:, [7, 10], 1].min(), p[:, [13, 16], 2].min(), p[:, [13, 16], 2].max()))
    return q, hips


def body(spec, takes, notes):
    """The takes of one entry -> [(q, hips)] of equal length, and whether they loop."""
    made = []
    for s in takes:
        q = rotations(s)
        pos, ankle = joints(s)
        q, pos = stretch(spec, [q, pos])
        q = continuous(q)
        # 1 while he sits, 0 while he stands (hips joint of a seated man is at about half a metre)
        seated = 1 - smoothstep(pos[:, 0, 1], .58, .74) if "chair" in spec else np.ones(len(q))
        # in place: the middle of the way is the origin, and he looks at -Z
        at = pos[:, 0] * [1, 0, 1]
        if "chair" in spec:
            at = at[seated > .5]
            y0 = mean_angle(heading(q, (0, 2))[seated > .5])
        elif spec.get("walk"):
            y0 = 0.0  # the take goes down -Z, whatever he does with his shoulders
        elif "seat" in spec or spec.get("face") == "hips" or spec.get("hold"):
            y0 = mean_angle(heading(q, (0, 2)))
        elif "side" in spec:  # they stand beside each other, and what they look at first is what it is all about
            y0 = mean_angle(heading(q, (4,))[:None if spec.get("loop") else 20])
        else:
            y0 = mean_angle(heading(q, (2, 4, 4)))
        flat = pos - at.mean(0)
        r = qaxis(np.tile(UP, (len(q), 1)), np.full(len(q), -y0))
        q = continuous(qmul(np.broadcast_to(r[:, None], q.shape), q))
        pos = qrot(np.broadcast_to(r[:, None], q.shape), flat)
        made.append([q, pos, ankle, seated])
    n = min(len(m[0]) for m in made)
    made = [[m[0][:n], m[1][:n], m[2], m[3][:n]] for m in made]
    out = []
    for k, (q, pos, ankle, seated) in enumerate(made):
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
            gone = xz[-6:].mean(0) - xz[:6].mean(0)
            if spec.get("walk"):
                spec["speed"] = round(float(np.linalg.norm(gone) * FPS / max(n - 6, 1)), 2)
            xz = xz - gone * w[:, None]
        q = continuous(q)
        hips = ground(q, pos, ankle, np.stack([xz[:, 0], xz[:, 2]], 1))
        hips[:, 0] = xz[:, 0]
        hips[:, 2] = xz[:, 2]
        if spec.get("chair"):
            hips[:, [0, 2]] -= np.median(hips[seated > .5][:, [0, 2]], 0)
            q, hips = sit_down(q, hips, seated, notes)
            if "gaze" in spec:
                q = level_gaze(q, spec["gaze"])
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
        fade = 10 if spec.get("seat") or spec.get("chair") else 18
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
            # "wrap": the feet are settled with the loop's other end beside them, or a leg jumps at the seam
            pad = min(30, len(m[0])) if spec.get("wrap") else 0
            q, h = (np.concatenate([v[len(v) - pad:], v, v[:pad]]) for v in m)
            skim(q, h)
            lock_feet(q, h, np.zeros((len(q), 3)), h.copy())
            m[0], m[1] = q[pad:len(q) - pad], h[pad:len(h) - pad]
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


def calm(q, deg):
    """No bone turns further against its parent than this from one picture to the next: the takes are fast enough to snap."""
    own = q.copy()
    for i, p in enumerate(PARENT):
        if p >= 0:
            own[:, i] = qmul(qinv(q[:, p]), q[:, i])
    own = limit(continuous(own), deg)
    out = own.copy()
    for i, p in enumerate(PARENT):
        if p >= 0:
            out[:, i] = qmul(out[:, p], own[:, i])
    return continuous(unit(out))


def pack(q, hips, wide, span=2.0):
    """17 quaternions, hips and (only where they differ) both arms of a broad body, as 16-bit whole numbers. `span` metres
    is the most the hips can be off: 2, or what the index says."""
    n = len(q)
    flat = np.concatenate([local(q).reshape(n, 68), hips / span], 1)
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
        spec = dict(spec)  # body() notes what it finds
        made = body(spec, [load(cache, take) for _, take in ids], notes)
        sits = bool(spec.get("seat") or spec.get("chair"))
        for m in made:
            m[0] = outside(m[0], m[1], SLIM) if not sits else outside(m[0], m[1], SLIM, .03)
        mate = place(spec, made[0], made[1], notes) if len(made) > 1 and not spec.get("solo") else None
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
            if not sits:
                big = outside(q, hips, BROAD)
                turn = np.degrees(2 * np.arccos(np.clip(np.abs(np.sum(big * q, -1)), 0, 1))).max()
                wide = big if turn > 2 else None
            info = {"n": len(q), "loop": bool(spec.get("loop")), "seat": sits, "upper": bool(spec.get("upper")), "hold": bool(spec.get("hold")),
                    "wide": wide is not None, "mate": (mate if k == 0 else None), "side": "side" in spec}
            if "speed" in spec:
                info["speed"] = spec["speed"]
            if "release" in spec:
                hand = fk(q, hips)[:, BONES.index(spec["release"])]
                info["at"] = round(float(gauss(np.linalg.norm(np.gradient(hand, axis=0), axis=1), 1.0).argmax()) / FPS, 3)
                notes.append("lets go at %.2f s" % info["at"])
            if "fast" in spec:
                q, hips = calm(q, spec["fast"]), gauss(hips, 1.2)
                wide = None if wide is None else calm(wide, spec["fast"])
                if not spec.get("loop") and not spec.get("hold"):  # where he began is where he ends
                    hips[:, [0, 2]] -= np.outer(np.linspace(0, 1, len(q)), hips[-1, [0, 2]] - hips[0, [0, 2]])
            clips[cid] = (info, pack(q, hips, wide))
        sheet(name, made, mate or ([1.0, 0, 0] if len(made) > 1 else None), "%.1f s %s" % (len(made[0][0]) / FPS, "loop" if spec.get("loop") else ""), os.path.join(sheets, name + ".png"))
        print("%-10s %.1f s  %s" % (name, len(made[0][0]) / FPS, "; ".join(notes)), flush=True)
    for name, spec in DUETS.items():
        if not only or name in only:
            clips.update(build_duet(name, spec, cache, sheets))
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
            lost = [n for n in o.names if n not in MOVES and n not in DUETS]
            if lost:
                raise Problem("no such move: %s. There are: %s" % (", ".join(lost), ", ".join(MOVES)))
            build(o.names, o.cache, o.out, o.sheets or os.path.join(o.cache, "sheets"))
        else:
            for n, s in MOVES.items():
                print("%-11s %-42s %4.1f to %4.1f s  %s" % (n, s["take"], *s["t"], "loop" if s.get("loop") else ""))
            for n, s in DUETS.items():
                print("%-11s %-42s %4.1f to %4.1f s  %s with %s" % (n, s["a"], *s["t"], " ".join(s["tags"]), s["b"]))
    except Problem as err:
        sys.exit("moves_import: %s" % err)


if __name__ == "__main__":
    main()
