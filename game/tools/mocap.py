#!/usr/bin/env python3
"""Builds assets/mocap/ from CMU BVH takes (numpy only; godot packs the .res files).

  tools/mocap.py                 rebuild every clip
  tools/mocap.py ID [ID ...]     rebuild some (the index keeps the rest)
  tools/mocap.py --view TAKE     stick-figure sheet of a raw take (needs PIL), for choosing ranges
BVH cache: $MOCAP_CACHE (default ~/.cache/cmu-mocap)."""
import json
import os
import subprocess
import sys
import tempfile
import urllib.request

import numpy as np

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(GAME, "assets", "mocap")
CACHE = os.environ.get("MOCAP_CACHE", os.path.expanduser("~/.cache/cmu-mocap"))
URL = "https://raw.githubusercontent.com/una-dinosauria/cmu-mocap/master/data/%03d/%s.bvh"
FPS = 30.0

# ------------------------------------------------------------------ our rig (assets/models/hero.glb, 1.8 m)
BONES = ["hips", "spine", "chest", "neck", "head", "upper_arm.L", "forearm.L", "hand.L",
         "upper_arm.R", "forearm.R", "hand.R", "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]
PARENT = [-1, 0, 1, 2, 3, 2, 5, 6, 2, 8, 9, 0, 11, 12, 0, 14, 15]
CMU = ["Hips", "LowerBack", "Spine1", "Neck1", "Head", "LeftArm", "LeftForeArm", "LeftHand",
       "RightArm", "RightForeArm", "RightHand", "LeftUpLeg", "LeftLeg", "LeftFoot",
       "RightUpLeg", "RightLeg", "RightFoot"]
REST = np.array([
    [0, .866, .018], [0, 1.001, .039], [0, 1.163, .057], [0, 1.561, .023], [0, 1.633, .008],
    [-.171, 1.413, .057], [-.365, 1.204, .046], [-.524, 1.051, -.043],
    [.171, 1.413, .057], [.362, 1.209, .045], [.517, 1.059, -.037],
    [-.099, .835, .018], [-.150, .495, 0], [-.165, .126, .018],
    [.099, .835, .018], [.148, .495, 0], [.164, .126, .018]])
# radius of flesh around each joint, for keeping bodies above the floor
RADIUS = np.array([.11, .11, .12, .07, .11, .08, .05, .07, .08, .05, .07, .09, .07, .126, .09, .07, .126])
ANKLE = 0.126
MIRROR = [0, 1, 2, 3, 4, 8, 9, 10, 5, 6, 7, 14, 15, 16, 11, 12, 13]


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


# ------------------------------------------------------------------ quaternions (x, y, z, w), batched
def qmul(a, b):
    ax, ay, az, aw = np.moveaxis(a, -1, 0)
    bx, by, bz, bw = np.moveaxis(b, -1, 0)
    return np.stack([aw * bx + ax * bw + ay * bz - az * by,
                     aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw,
                     aw * bw - ax * bx - ay * by - az * bz], -1)


def qinv(q):
    return q * np.array([-1, -1, -1, 1.0])


def qrot(q, v):
    u = q[..., :3]
    t = 2 * np.cross(u, v)
    return v + q[..., 3:] * t + np.cross(u, t)


def qaxis(axis, angle):
    angle = np.asarray(angle, float)[..., None]
    return np.concatenate([unit(np.asarray(axis, float)) * np.sin(angle / 2), np.cos(angle / 2)], -1)


def qarc(a, b):
    a, b = unit(a), unit(b)
    q = np.concatenate([np.cross(a, b), 1 + np.sum(a * b, -1, keepdims=True)], -1)
    return unit(q)


def qslerp(a, b, t):
    d = np.sum(a * b, -1, keepdims=True)
    b = np.where(d < 0, -b, b)
    d = np.clip(np.abs(d), 0, 1)
    th = np.arccos(d)
    s = np.sin(th)
    t = np.asarray(t, float)
    near = s < 1e-4
    s = np.where(near, 1, s)
    wa = np.where(near, 1 - t, np.sin((1 - t) * th) / s)
    wb = np.where(near, t, np.sin(t * th) / s)
    return unit(a * wa + b * wb)


def qang(a, b):
    return np.degrees(2 * np.arccos(np.clip(np.abs(np.sum(a * b, -1)), 0, 1)))


def continuous(q):
    q = q.copy()
    for i in range(1, len(q)):
        flip = np.sum(q[i] * q[i - 1], -1) < 0
        q[i][flip] *= -1
    return q


def euler_q(x=0.0, y=0.0, z=0.0):
    """Godot's Quaternion.from_euler order (YXZ), degrees."""
    qx = qaxis([1, 0, 0], np.radians(x))
    qy = qaxis([0, 1, 0], np.radians(y))
    qz = qaxis([0, 0, 1], np.radians(z))
    return qmul(qmul(qy, qx), qz)


def canon():
    """rest -> canonical stance, as humanoid.gd builds it (arms hanging)."""
    c = np.tile([0, 0, 0, 1.0], (17, 1))
    for base, sx in ((5, -1.0), (8, 1.0)):
        upper = unit(REST[base + 1] - REST[base])
        fore = unit(REST[base + 2] - REST[base + 1])
        c[base] = qarc(upper, np.array([sx * .13, -1, 0]))
        c[base + 1] = qarc(fore, np.array([sx * .05, -1, -.07]))
        c[base + 2] = c[base + 1]
    return c


CANON = canon()


def fk(q, hips):
    """Joint positions of our rig for model-space deltas q (N,17,4) and hips offsets (N,3)."""
    n = len(q)
    pos = np.zeros((n, 17, 3))
    full = qmul(q, np.broadcast_to(CANON, q.shape))
    for i, p in enumerate(PARENT):
        if p < 0:
            pos[:, i] = REST[i] + hips
        else:
            pos[:, i] = pos[:, p] + qrot(full[:, p], np.broadcast_to(REST[i] - REST[p], (n, 3)))
    return pos


# ------------------------------------------------------------------ BVH
def fetch(take):
    path = os.path.join(CACHE, take + ".bvh")
    if not os.path.exists(path):
        os.makedirs(CACHE, exist_ok=True)
        urllib.request.urlretrieve(URL % (int(take.split("_")[0]), take), path + ".part")
        os.replace(path + ".part", path)
    return path


_takes = {}


def load(take):
    """World rotations and positions per joint, CMU axes turned to ours (-Z forward, +X right)."""
    if take in _takes:
        return _takes[take]
    with open(fetch(take)) as f:
        text = f.read()
    head, motion = text.split("MOTION")
    names, parents, offsets, channels = [], [], [], []
    stack, cur, end = [], -1, False
    for line in head.split("\n"):
        w = line.split()
        if not w:
            continue
        if w[0] in ("ROOT", "JOINT"):
            names.append(w[1])
            parents.append(stack[-1] if stack else -1)
            offsets.append([0, 0, 0])
            channels.append([])
            cur = len(names) - 1
        elif w[0] == "End":
            end = True
        elif w[0] == "{":
            stack.append(-2 if end else cur)
        elif w[0] == "}":
            if stack.pop() == -2:
                end = False
        elif w[0] == "OFFSET" and not end:
            offsets[cur] = [float(v) for v in w[1:4]]
        elif w[0] == "CHANNELS" and not end:
            channels[cur] = w[2:]
    lines = motion.strip().split("\n")
    ftime = float(lines[1].split()[-1])
    data = np.array([l.split() for l in lines[2:] if l.strip()], float)
    data = data[1:]  # frame 0 is the converter's T pose
    n = len(data)
    rot = np.zeros((n, len(names), 4))
    pos = np.zeros((n, len(names), 3))
    offsets = np.array(offsets, float)
    col = 0
    for j, ch in enumerate(channels):
        q = np.tile([0, 0, 0, 1.0], (n, 1))
        t = np.tile(offsets[j], (n, 1))
        for c in ch:
            v = data[:, col]
            col += 1
            if c.endswith("position"):
                t[:, "XYZ".index(c[0])] = v
            else:
                axis = np.eye(3)["XYZ".index(c[0])]
                q = qmul(q, qaxis(np.broadcast_to(axis, (n, 3)), np.radians(v)))
        p = parents[j]
        if p < 0:
            rot[:, j] = q
            pos[:, j] = t
        else:
            rot[:, j] = qmul(rot[:, p], q)
            pos[:, j] = pos[:, p] + qrot(rot[:, p], t)
    turn = np.array([-1.0, 1.0, -1.0])
    rot = rot * np.array([-1.0, 1.0, -1.0, 1.0])
    pos = pos * turn
    offsets = offsets * turn
    idx = {m: i for i, m in enumerate(names)}
    _takes[take] = (rot, pos, offsets, idx, 1.0 / ftime)
    return _takes[take]


class Take:
    """A take retargeted onto our rig at the source rate: q, joint heights and root track."""

    def __init__(self, take):
        rot, pos, off, idx, rate = load(take)
        self.name, self.rate = take, rate
        ids = [idx[n] for n in CMU]
        n = len(rot)
        q = np.zeros((n, 17, 4))
        # rest directions of the source in its own T pose -> our canonical direction
        child = {5: "LeftForeArm", 6: "LeftHand", 7: "LeftFingerBase", 8: "RightForeArm", 9: "RightHand",
                 10: "RightFingerBase", 11: "LeftLeg", 12: "LeftFoot", 14: "RightLeg", 15: "RightFoot"}
        full = qmul(CANON, np.tile([0, 0, 0, 1.0], (17, 1)))
        for b in range(17):
            k = np.array([0, 0, 0, 1.0])
            if b in child:
                src = unit(off[idx[child[b]]])
                anchor = b if b not in (7, 10) else b - 1
                nxt = {5: 6, 6: 7, 8: 9, 9: 10, 11: 12, 12: 13, 14: 15, 15: 16}[anchor]
                dst = unit(qrot(full[anchor], REST[nxt] - REST[anchor]))
                k = qarc(src, dst)
            q[:, b] = qmul(rot[:, ids[b]], np.broadcast_to(qinv(k), (n, 4)))
        # hands are noisy in CMU: keep them near the forearm
        for h in (7, 10):
            q[:, h] = qslerp(q[:, h - 1], q[:, h], 0.2)
        self.q = continuous(q)
        leg = np.linalg.norm(off[idx["LeftLeg"]]) + np.linalg.norm(off[idx["LeftFoot"]])
        ours = np.linalg.norm(REST[12] - REST[11]) + np.linalg.norm(REST[13] - REST[12])
        self.scale = ours / leg
        self.pos = pos[:, ids] * self.scale
        toes = pos[:, [idx["LeftToeBase"], idx["RightToeBase"]]] * self.scale
        self.floor = np.percentile(toes[..., 1].min(1), 2) - 0.02
        self.pos[..., 1] -= self.floor
        # flat feet: the pitch the source foot shows while standing on the floor is our flat foot
        for side, b in enumerate((13, 16)):
            d = toes[:, side] - (self.pos[:, b] + [0, self.floor, 0])
            low = (toes[:, side, 1] - self.floor < 0.05) & (self.pos[:, b, 1] < 0.16)
            if low.sum() > 10:
                zero = unit(off[idx["LeftToeBase" if side == 0 else "RightToeBase"]])
                seen = np.median(np.arcsin(unit(d[low])[:, 1]))
                want = np.arcsin(zero[1])
                # rotate the foot about its own lateral axis so a planted sole reads flat
                fix = qaxis(np.broadcast_to([1.0, 0, 0], (n, 3)), np.full(n, np.clip(want - seen, -0.6, 0.6)))
                self.q[:, b] = qmul(self.q[:, b], fix)
        hipy = self.pos[:, 0, 1]
        self.n = n

    def span(self, t0, t1):
        a = max(int(t0 * self.rate), 0)
        b = self.n if t1 is None else min(int(t1 * self.rate) + 1, self.n)
        return a, b


_done = {}


def take(name):
    if name not in _done:
        _done[name] = Take(name)
    return _done[name]


# ------------------------------------------------------------------ preview
def view(name, t0=0.0, t1=None, step=0.5):
    from PIL import Image, ImageDraw
    t = take(name)
    a, b = t.span(t0, t1)
    frames = list(range(a, b, max(int(step * t.rate), 1)))
    cell, cols = 200, 8
    img = Image.new("RGB", (cell * cols, cell * ((len(frames) + cols - 1) // cols)), (20, 20, 28))
    d = ImageDraw.Draw(img)
    for i, f in enumerate(frames):
        p = t.pos[f]
        ox, oy = (i % cols) * cell + cell / 2, (i // cols) * cell + cell - 20
        # three-quarter view following the hips, heading of the hips removed
        right = unit((p[14] - p[11]) * [1, 0, 1])
        fwd = np.cross([0, 1, 0], right)
        rel = p - p[0] * [1, 0, 1]
        ang = np.radians(55)
        sx = rel @ right * np.cos(ang) + rel @ fwd * np.sin(ang)
        for j, par in enumerate(PARENT):
            if par < 0:
                continue
            col = (80, 180, 255) if j in (5, 6, 7, 11, 12, 13) else (255, 110, 160) if j >= 8 else (230, 230, 230)
            d.line([ox + sx[par] * 90, oy - p[par, 1] * 90, ox + sx[j] * 90, oy - p[j, 1] * 90], fill=col, width=3)
        d.ellipse([ox + sx[4] * 90 - 7, oy - p[4, 1] * 90 - 14, ox + sx[4] * 90 + 7, oy - p[4, 1] * 90], outline=(255, 255, 255))
        d.line([ox - 80, oy + 2, ox + 80, oy + 2], fill=(90, 90, 90))
        d.text(((i % cols) * cell + 4, (i // cols) * cell + 2), "%.1fs y%.2f" % (f / t.rate, p[0, 1]), fill=(200, 200, 120))
    path = os.path.join(tempfile.gettempdir(), "view_%s.png" % name)
    img.save(os.environ.get("VIEW_OUT", path))
    print(name, "%.1fs" % (t.n / t.rate), path)


if __name__ == "__main__" and len(sys.argv) > 2 and sys.argv[1] == "--view":
    args = sys.argv[2:]
    view(args[0], *[float(x) for x in args[1:]])
    sys.exit()

# ------------------------------------------------------------------ clip building
def gauss(x, sigma):
    """Gaussian smoothing along time (edge padded)."""
    if sigma <= 0 or len(x) < 3:
        return x.copy()
    r = max(int(sigma * 3), 1)
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    pad = np.concatenate([np.repeat(x[:1], r, 0), x, np.repeat(x[-1:], r, 0)])
    return np.apply_along_axis(lambda c: np.convolve(c, k, "valid"), 0, pad)


def smooth_q(q, sigma):
    return unit(gauss(continuous(q), sigma))


def resample(x, src, rate, quat=False):
    """x sampled at `rate` -> values at source frame positions `src` (seconds)."""
    f = np.clip(np.asarray(src) * rate, 0, len(x) - 1)
    i = np.floor(f).astype(int)
    j = np.minimum(i + 1, len(x) - 1)
    w = (f - i).reshape((-1,) + (1,) * (x.ndim - 1))
    if quat:
        return qslerp(x[i], x[j], w)
    return x[i] * (1 - w) + x[j] * w


def heading(pos, kind):
    """Yaw (radians, per frame) of the direction that must become -Z."""
    n = len(pos)
    right = unit((pos[:, 14] - pos[:, 11]) * [1, 0, 1])
    body = np.cross([0, 1, 0], right)
    chest = unit((pos[:, 8] - pos[:, 5]) * [1, 0, 1])
    body = unit(body + np.cross([0, 1, 0], chest))
    vel = gauss(np.gradient(pos[:, 0], axis=0) * [1, 0, 1], 6) if n > 2 else body * 0
    if kind == "travel":  # one constant direction
        d = pos[-1, 0] - pos[0, 0]
        v = np.tile(d, (n, 1))
    elif kind == "follow":  # follows curves; held through stops
        w = np.linalg.norm(vel, axis=1, keepdims=True) ** 2
        v = gauss(unit(vel) * w, 9) + 1e-4 * np.sum(unit(vel) * w, 0) / max(w.sum(), 1e-9)
    elif kind == "start":
        v = np.tile(body[:6].mean(0), (n, 1))
    elif kind == "end":
        v = np.tile(body[-6:].mean(0), (n, 1))
    else:  # "body": mean facing
        v = np.tile(body.mean(0), (n, 1))
    return np.arctan2(-v[:, 0], -v[:, 2])


def turn(q, pos, yaw):
    """Turn every frame by -yaw about its own hips; the travel path is rebuilt from the turned steps,
    so a curving take comes out as a straight run down -Z."""
    r = qaxis(np.tile([0.0, 1, 0], (len(yaw), 1)), -yaw)
    root = pos[:, 0] * [1, 0, 1]
    steps = qrot(r, np.diff(root, axis=0, prepend=root[:1]))
    r = np.broadcast_to(r[:, None, :], q.shape)
    path = np.cumsum(steps, axis=0)
    path -= path.mean(0)
    return qmul(r, q), qrot(r, pos - root[:, None, :]) + path[:, None, :]


def level_gaze(q, target):
    """Bring the eyes to `target` degrees of pitch, whichever way the face points."""
    f = qrot(q[:, 4], np.broadcast_to([0.0, 0, -1], (len(q), 3)))
    off = gauss(np.radians(target) - np.arcsin(np.clip(f[:, 1], -1, 1)), 6)
    axis = unit(np.cross(f * [1, 0, 1], [0, 1, 0]))
    for bone, part in ((3, 0.5), (4, 0.9)):
        q[:, bone] = qmul(qaxis(axis, off * part), q[:, bone])
    return q


def our_radius(q):
    """Per frame: an upright sole needs the full ankle height under it, a tipped foot much less."""
    r = np.tile(RADIUS, (len(q), 1))
    for b in (13, 16):
        up = qrot(q[:, b], np.broadcast_to([0.0, 1, 0], (len(q), 3)))[:, 1]
        r[:, b] = 0.08 + (ANKLE - 0.08) * np.clip((up - 0.3) / 0.5, 0, 1)
    return r


def clearance(pos, radius):
    return (pos[..., 1] - radius).min(-1)


def ground(q, src_pos, ankle_src, hips_xz, lift=0.0, air=1.0):
    """Hips offset that puts our lowest joint as far off the floor as the actor's was."""
    n = len(q)
    ours = fk(q, np.zeros((n, 3)))
    need = -clearance(ours, our_radius(q))
    radius = RADIUS.copy()
    radius[[13, 16]] = ankle_src
    actor = np.maximum(clearance(src_pos, radius), 0)
    y = need + gauss(actor, 1.0) * air + lift
    y = np.maximum(gauss(y, 0.8), need)
    off = np.zeros((n, 3))
    off[:, 0] = hips_xz[:, 0] - REST[0, 0]
    off[:, 1] = y
    off[:, 2] = hips_xz[:, 1]
    return off


def two_bone(q, hips, f, leg, target, weight):
    """Rotate thigh and shin of frame f so the ankle moves toward target."""
    t, s, a = (11, 12, 13) if leg == 0 else (14, 15, 16)
    pos = fk(q[f:f + 1], hips[f:f + 1])[0]
    h, k, e = pos[t], pos[s], pos[a]
    target = e + (target - e) * weight
    l1, l2 = np.linalg.norm(k - h), np.linalg.norm(e - k)
    d = np.clip(np.linalg.norm(target - h), abs(l1 - l2) + 1e-3, (l1 + l2) * 0.998)
    now = np.linalg.norm(e - h)
    axis = np.cross(k - h, e - k)
    if np.linalg.norm(axis) < 0.01:
        return
    axis = unit(axis)
    inner = lambda x: np.arccos(np.clip((l1 * l1 + l2 * l2 - x * x) / (2 * l1 * l2), -1, 1))
    bend = qaxis(axis, inner(now) - inner(d))
    e2 = k + qrot(bend, e - k)
    swing = qarc(e2 - h, target - h)
    q[f, t] = qmul(swing, q[f, t])
    q[f, s] = qmul(swing, qmul(bend, q[f, s]))


def lock_feet(q, hips, root, still):
    """Pin planted feet (world space: pose + removed root track) with leg IK. `still` is the hips track
    before authored shoves, so feet stay put while the body is pushed around over them."""
    n = len(q)
    world = fk(q, still) + root[:, None, :]
    before = q.copy()
    for leg, a in enumerate((13, 16)):
        p = world[:, a]
        speed = np.linalg.norm(np.gradient(p, axis=0), axis=1) * FPS
        planted = (p[:, 1] < ANKLE + 0.05) & (speed < 0.3)
        i = 0
        while i < n:
            if not planted[i]:
                i += 1
                continue
            j = i
            while j < n and planted[j]:
                j += 1
            if j - i >= 4:
                anchor = np.median(p[i:j], 0)
                for f in range(max(i - 4, 0), min(j + 4, n)):
                    w = 1.0 if i <= f < j else 1.0 - min(abs(f - i), abs(f - j + 1)) / 5.0
                    two_bone(q, hips, f, leg, anchor - root[f], w)
            i = j
    # smooth the correction, not the motion: the knee solve pops where the leg is nearly straight
    for b in (11, 12, 14, 15):
        fix = smooth_q(qmul(q[:, b], qinv(before[:, b])), 1.3)
        q[:, b] = qmul(fix, before[:, b])


def features(q, hips):
    vel = np.gradient(q, axis=0)
    return q, hips[:, 1], vel


def seam_cost(q, hips, vel, a, b):
    w = np.array([2, 1, 1, .5, .5, 1, .7, .2, 1, .7, .2, 2, 1.5, .5, 2, 1.5, .5])
    return (qang(q[a], q[b]) * w).sum() / w.sum() + 200 * abs(hips[a] - hips[b]) \
        + 120 * (np.linalg.norm(vel[a] - vel[b], axis=-1) * w).sum() / w.sum()


def find_loop(q, hips, lo, hi, starts, fade):
    vel = np.gradient(q, axis=0)
    n = len(q)
    best = None
    for s in starts:
        if s < fade:
            continue
        for e in range(s + lo, min(s + hi + 1, n)):
            c = seam_cost(q, hips[:, 1], vel, s, e)
            # the wrap plays q[s-1] -> q[s]: refuse a start that sits on a pop in the take
            jump = qang(q[s - 1], q[s]) - np.maximum(qang(q[s - 2], q[s - 1]), qang(q[s], q[s + 1]))
            c += 25 * max(jump.max() - 2.0, 0)
            if best is None or c < best[0]:
                best = (c, s, e)
    return best


def crossfade(x, s, e, fade, quat):
    """x[s:e] with the last `fade` frames eased into what preceded x[s]."""
    out = x[s:e].copy()
    n = len(out)
    for k in range(fade):
        w = (k + 1) / fade
        w = w * w * (3 - 2 * w)
        i = n - fade + k
        other = x[s - fade + k]
        out[i] = qslerp(out[i], other, w) if quat else out[i] * (1 - w) + other * w
    return out


def plants(world, a):
    """Frames where a foot comes down: near its floor and no longer swinging."""
    p = world[:, a]
    speed = gauss(np.linalg.norm(np.gradient(p, axis=0), axis=1) * FPS, 0.7)
    y = p[:, 1] - np.percentile(p[:, 1], 5)
    down = (y < 0.06) & (speed < max(0.45 * speed.max(), 0.35))
    out = []
    for i in range(1, len(p)):
        if down[i] and not down[max(i - 5, 0):i].any():
            out.append(i)
    return out


def cyclic_plants(q, hips, root, a):
    """Foot landings in a loop, found on three turns of it so the seam hides nothing."""
    n = len(q)
    q3, h3, r3 = (np.concatenate([x] * 3) for x in (q, hips, root))
    world = fk(q3, h3) + np.cumsum(r3, axis=0)[:, None, :] / FPS
    return [f - n for f in plants(world, a) if n <= f < 2 * n]


def descendants(b):
    out = {b}
    for i, p in enumerate(PARENT):
        if p in out:
            out.add(i)
    return sorted(out)


def author(q, edits, times):
    """Small authored offsets: (bone, (x, y, z) degrees, [(t, weight), ...]). Model space,
    carried down the chain: x>0 lifts a hanging limb forward / leans the torso back,
    y>0 turns left, z>0 leans left."""
    for bone, deg, keys in edits:
        kt, kw = zip(*keys)
        w = np.interp(times, kt, kw)
        w = gauss(w, 1.2)
        rot = euler_q(deg[0] * w, deg[1] * w, deg[2] * w)
        targets = descendants(BONES.index(bone)) if bone != "hips_only" else [0]
        for i in targets:
            q[:, i] = qmul(rot, q[:, i])
    return q


def aim(q, bone, direction, keys, times):
    """Swing a limb segment (and what hangs off it) toward a model-space direction, by the envelope."""
    b = BONES.index(bone)
    kt, kw = zip(*keys)
    w = gauss(np.interp(times, kt, kw), 1.0)
    n = len(q)
    want = np.array([direction(t) for t in times]) if callable(direction) else np.tile(direction, (n, 1))
    now = qrot(qmul(q[:, b], np.broadcast_to(CANON[b], (n, 4))), np.broadcast_to(REST[b + 1] - REST[b], (n, 3)))
    rot = qslerp(np.tile([0, 0, 0, 1.0], (n, 1)), qarc(now, want), w[:, None])
    for i in descendants(b):
        q[:, i] = qmul(rot, q[:, i])
    return q


def limit(q, deg=36.0):
    """No bone turns further than this in one frame (forward and backward, then averaged)."""
    def run(x):
        x = x.copy()
        for i in range(1, len(x)):
            a = qang(x[i - 1], x[i])
            over = a > deg
            if over.any():
                x[i][over] = qslerp(x[i - 1][over], x[i][over], (deg / a[over])[:, None])
        return x
    f = run(q)
    b = run(q[::-1])[::-1]
    return run(qslerp(f, b, 0.5))


def build(cid, c):
    parts = c["take"] if isinstance(c["take"], list) else [(c["take"], c.get("t0", 0.0), c.get("t1"))]
    name, t0, t1 = parts[0]
    t = take(name)
    a, b = t.span(t0, t1)
    speed = c.get("speed", 1.0)
    dur = (b - 1 - a) / t.rate
    times = np.arange(0, dur / speed + 1e-6, 1 / FPS)
    src = a / t.rate + times * speed
    sigma = t.rate / FPS * 0.35
    q = resample(smooth_q(t.q, sigma), src, t.rate, quat=True)
    pos = resample(gauss(t.pos, sigma), src, t.rate)
    if "splice" in c:
        # play up to `cut`, then blend into the take again from `resume`: trims a wind-up out of a fall
        cut, resume, blend = c["splice"]
        rel = np.arange(0, (cut - t0) + (t1 - resume) + 1e-6, 1 / FPS)
        times = rel
        first = np.minimum(t0 + rel, cut)
        later = resume + np.maximum(rel - (cut - t0), 0)
        w = np.clip((rel - (cut - t0)) / blend + 0.5, 0, 1)
        w = w * w * (3 - 2 * w)
        sq, sp = smooth_q(t.q, sigma), gauss(t.pos, sigma)
        q = qslerp(resample(sq, first, t.rate, True), resample(sq, later, t.rate, True), w[:, None, None])
        pos = resample(sp, first, t.rate) * (1 - w[:, None, None]) + resample(sp, later, t.rate) * w[:, None, None]
    yaw = heading(pos, c.get("head", "body")) + np.radians(c.get("yaw", 0.0))
    q, pos = turn(q, pos, yaw)
    q = smooth_q(q, c.get("smooth", 0.55))
    pos = gauss(pos, c.get("smooth", 0.55))
    ankle_src = np.clip(np.percentile(t.pos[:, [13, 16], 1].min(1), 25), 0.05, 0.16)

    # root motion out
    hips_xz = pos[:, 0][:, [0, 2]]
    n = len(q)
    kind = c.get("kind", "one")
    if kind == "gait" or c.get("linear"):
        coef = np.polyfit(np.arange(n), hips_xz, 1)
        track = np.arange(n)[:, None] * coef[0] + coef[1]
    elif c.get("root", 0.6) <= 0:
        track = np.tile(hips_xz.mean(0), (n, 1))
    else:
        track = gauss(hips_xz, c.get("root", 0.6) * FPS)
    residual = hips_xz - track
    root_pos = np.zeros((n, 3))
    root_pos[:, 0], root_pos[:, 2] = track[:, 0], track[:, 1]

    if "gaze" in c:
        # the source actors watch the floor
        q = level_gaze(q, c["gaze"])
    if c.get("edits"):
        q = author(q, c["edits"], times)
    for bone, direction, keys in c.get("aim", []):
        q = aim(q, bone, direction, keys, times)
    if c.get("post"):
        q = author(q, c["post"], times)
    hips = ground(q, pos, ankle_src, residual, c.get("lift", 0.0), c.get("air", 1.0))
    still = hips
    for vec, keys in c.get("move", []):
        kt, kw = zip(*keys)
        hips = hips + np.array(vec) * gauss(np.interp(times, kt, kw), 1.0)[:, None]

    loop = kind in ("loop", "gait")
    if loop:
        fade = 6
        world = fk(q, hips) + root_pos[:, None, :]
        lo, hi = c.get("len", (0.8, 4.0))
        lo, hi = int(lo * FPS), int(hi * FPS)
        starts = range(n)
        if kind == "gait":
            starts = plants(world, 13) or range(n)
        hi = min(hi, n - fade - 1)
        lo = min(lo, hi - 1)
        best = find_loop(q, hips, lo, hi, starts, fade)
        if best is None:
            best = find_loop(q, hips, lo, hi, range(n), fade)
        _, s, e = best
        v = (root_pos[e] - root_pos[s]) * FPS / (e - s)
        q = crossfade(q, s, e, fade, True)
        hips = crossfade(hips, s, e, fade, False)
        still = crossfade(still, s, e, fade, False)
        # standing loops do not travel: a leftover drift would drag locked feet across the wrap
        root = np.tile(v if kind == "gait" or c.get("linear") else v * 0, (e - s, 1))
        first = a / t.rate + s / FPS * speed
        src_range = [round(first, 2), round(first + (e - s) / FPS * speed, 2)]
    else:
        s, e = 0, n
        root = np.gradient(root_pos, axis=0) * FPS
        src_range = [round(a / t.rate, 2), round((b - 1) / t.rate, 2)]
    n0 = len(q)
    if c.get("lock", False):
        # a loop is locked on three turns of itself so a planted foot survives the wrap
        turns = 3 if loop else 1
        q3, h3, s3, r3 = (np.concatenate([x] * turns) for x in (q, hips, still, root))
        lock_feet(q3, h3, np.cumsum(r3, axis=0) / FPS, s3)
        q = q3[n0:2 * n0] if loop else q3
    if c.get("mirror"):
        q = q[:, MIRROR] * np.array([1.0, -1, -1, 1])
        hips = hips * [-1, 1, 1]
        root = root * [-1, 1, 1]
    q = limit(continuous(q), c.get("limit", 36.0))

    n = len(q)
    if kind == "gait":
        # every gait starts as the left foot lands, so consumers can swap gaits mid-stride
        down = cyclic_plants(q, hips, root, 13)
        if down:
            q, hips, root = (np.roll(x, -down[0], axis=0) for x in (q, hips, root))
    sunk = np.maximum(-clearance(fk(q, hips), our_radius(q)), 0)
    hips = hips + np.outer(np.maximum(gauss(sunk, 1.0), sunk), [0, 1, 0])
    length = n / FPS if loop else (n - 1) / FPS
    world = fk(q, hips) + np.cumsum(root, axis=0)[:, None, :] / FPS
    events = events_for(c.get("events", ""), q, hips, world, fk(q, hips))
    if loop and "plants" in c.get("events", ""):
        events = {k: v for k, v in events.items() if not k.startswith("plant_")}
        for a, side in ((13, "l"), (16, "r")):
            for k, f in enumerate(cyclic_plants(q, hips, root, a)):
                events["plant_" + side + (str(k + 1) if k else "")] = round(f / FPS, 3)
    events.update(c.get("at", {}))
    info = {"length": round(length, 4), "loop": loop, "events": events,
            "source": "+".join(p[0] for p in parts) + (" mirrored" if c.get("mirror") else ""),
            "range": src_range, "authored": bool(c.get("edits") or c.get("aim") or c.get("authored")),
            "speed": round(float(np.linalg.norm(root.mean(0))), 2)}
    data = np.concatenate([q.reshape(n, 68), hips, root], 1).astype("<f4")
    return info, data


def events_for(spec, q, hips, world, pose):
    ev = {}
    n = len(q)
    for item in spec.split():
        if item == "plants":
            for a, side in ((13, "l"), (16, "r")):
                for k, f in enumerate(plants(world, a)[:4]):
                    ev["plant_" + side + (str(k + 1) if k else "")] = round(f / FPS, 3)
        elif item.startswith("hit:"):
            # peak reach of that limb away from the chest, forward
            b = BONES.index(item[4:])
            reach = pose[:, 2, 2] - pose[:, b, 2]
            ev["hit" if "hit" not in ev else "hit2"] = round(float(np.argmax(reach)) / FPS, 3)
        elif item == "hits":
            reach = np.maximum(pose[:, 2, 2] - pose[:, 7, 2], pose[:, 2, 2] - pose[:, 10, 2])
            found = [i for i in range(n) if reach[i] == reach[max(i - 6, 0):i + 7].max()
                     and reach[i] > reach.max() - 0.12]
            for k, f in enumerate(found[:4]):
                ev["hit" + (str(k + 1) if k else "")] = round(f / FPS, 3)
        elif item == "impact":
            low = np.where(pose[:, 0, 1] < 0.35)[0]
            if len(low):
                ev["impact"] = round(float(low[0]) / FPS, 3)
        elif item == "jump":
            air = np.where(clearance(pose, RADIUS) > 0.04)[0]
            if len(air):
                ev["pop"] = round(float(air[0]) / FPS, 3)
                ev["land"] = round(float(air[-1] + 1) / FPS, 3)
    return ev


PACK = """extends SceneTree
func _init() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	var out := OS.get_cmdline_user_args()[1]
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".f32"):
			continue
		var res := Resource.new()
		res.set_meta("data", FileAccess.get_file_as_bytes(dir.path_join(file)).to_float32_array())
		var err := ResourceSaver.save(res, out.path_join(file.get_basename() + ".res"), ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			push_error("save failed " + file)
	quit()
"""


def main(wanted):
    os.makedirs(OUT, exist_ok=True)
    index_path = os.path.join(OUT, "index.json")
    index = {}
    if wanted and os.path.exists(index_path):
        with open(index_path) as f:
            index = json.load(f)
    with tempfile.TemporaryDirectory() as tmp:
        data_dir = os.path.join(tmp, "data")
        os.mkdir(data_dir)
        for cid, c in CLIPS.items():
            if wanted and cid not in wanted:
                continue
            info, data = build(cid, c)
            index[cid] = info
            data.tofile(os.path.join(data_dir, cid + ".f32"))
            print("%-12s %5.2fs %s %-22s v=%.2f %s" % (cid, info["length"], "loop" if info["loop"] else "    ",
                  info["source"], info["speed"], info["events"]))
        pack = os.path.join(tmp, "pack.gd")
        with open(pack, "w") as f:
            f.write(PACK)
        subprocess.run(["godot", "--headless", "--path", GAME, "--script", pack, "--", data_dir, OUT],
                       check=True, stdout=subprocess.DEVNULL)
    with open(index_path, "w") as f:
        json.dump({k: index[k] for k in CLIPS if k in index}, f, indent=1)


def C(take_name, t0=0.0, t1=None, **kw):
    return dict(take=take_name, t0=t0, t1=t1, **kw)


# ------------------------------------------------------------------ the clips
# Skate takes are goofy (right foot leads) and are mirrored to the game's regular stance.
SK = dict(head="follow", mirror=True, gaze=-6.0)


def L(lo, hi, **kw):
    return dict(kind="loop", len=(lo, hi), **kw)


def G(**kw):
    return dict(kind="gait", len=kw.pop("len", (0.8, 1.7)), head="travel", events="plants", lock=True, **kw)


def lean(sign):
    """Authored torso roll on top of a carving take (+1 leans toward the left of travel)."""
    held = [(0.0, 1.0), (9.0, 1.0)]
    return [("spine", (0, 0, 11 * sign), held), ("chest", (0, 0, 7 * sign), held)]


def knock(front=0.0, side=0.0, at=0.07, end=0.62):
    """Authored hit reaction on a guard stance. front +1 = struck from ahead, side +1 = struck from the left."""
    k = [(0.0, 0.0), (at, 1.0), (at + 0.1, 0.75), (end, 0.0)]
    late = [(0.0, 0.0), (at + 0.05, 1.0), (at + 0.17, 0.8), (end + 0.05, 0.0)]
    return dict(edits=[
        ("spine", (22 * front, -14 * side, -22 * side), k),
        ("chest", (18 * front, -16 * side, -15 * side), k),
        ("head", (30 * front, -28 * side, -24 * side), late),
        ("upper_arm.L", (34 * abs(front), 0, -40), late),
        ("upper_arm.R", (34 * abs(front), 0, 40), late),
        ("forearm.L", (-18, 0, 0), late),
        ("forearm.R", (-18, 0, 0), late),
    ], move=[((0.2 * side, -0.07, 0.24 * front), k)], lock=True, at={"impact": at})


def guard(**kw):
    up = [("forearm.L", (0.2, 0.75, -0.62), [(0.0, 0.6), (99.0, 0.6)]),
          ("forearm.R", (-0.2, 0.75, -0.62), [(0.0, 0.6), (99.0, 0.6)])]
    kw["aim"] = up + kw.get("aim", [])
    return dict(dict(take="143_23", t0=5.95, t1=6.8, head="start"), **kw)


def strike(*hits):
    """Make punches read: at each (time, side) turn the shoulders in and drive the fist out."""
    edits, aims, move = [], [], []
    for at, side in hits:
        sx = -1.0 if side == "L" else 1.0
        keys = [(at - 0.15, 0.0), (at, 1.0), (at + 0.08, 0.9), (at + 0.28, 0.0)]
        edits.append(("chest", (-5, 17 * sx, 0), keys))
        aims.append(("upper_arm." + side, (-0.2 * sx, -0.04, -1.0), [(t, w * 0.92) for t, w in keys]))
        aims.append(("forearm." + side, (-0.12 * sx, 0.04, -1.0), [(t, w * 0.96) for t, w in keys]))
        move.append(((0.0, -0.03, -0.11), keys))
    return dict(edits=edits, aim=aims, move=move)


def stand(t0=1.0, t1=4.0, **kw):
    """A quiet standing stretch of mocap to author gestures on."""
    return dict(dict(take="137_28", t0=t0, t1=t1, head="start", lock=True, gaze=-4.0), **kw)


def wave_dir(t):
    return (0.15 + 0.5 * np.sin(t * 12.0), 1.0, -0.25)


HELD = [(0.0, 1.0), (99.0, 1.0)]


def pulse(a, b, c, d):
    return [(0.0, 0.0), (a, 1.0), (b, 0.8), (c, 0.0), (d, 0.0)]


CLIPS = {
    "skate_ride": C("134_03", 0.5, 2.4, **L(1.0, 1.6, linear=True), **SK),
    "skate_push": C("134_07", 0.5, 2.5, **L(0.8, 1.4, linear=True, events="plants"), **SK),
    "skate_lean_l": C("134_03", 0.3, 1.8, **L(0.7, 1.2, linear=True, edits=lean(1)), **SK),
    "skate_lean_r": C("134_15", 0.4, 2.0, **L(0.7, 1.2, linear=True, edits=lean(-1)), **SK),
    "skate_duck": C("134_01", 1.3, 2.9, **SK),
    "skate_jump": C("134_05", 1.5, 2.7, events="jump", **SK),
    "skate_start": C("134_10", 0.6, 2.7, events="plants", **SK),
    "skate_stop": C("134_14", 0.3, 2.3, **SK),

    "idle_a": C("137_28", 0.5, 14.0, **L(3.0, 7.0, lock=True)),
    "idle_b": C("18_08", 0.3, 8.0, **L(2.5, 6.0, lock=True)),
    "idle_c": C("137_28", 16.0, 30.5, **L(3.0, 7.0, lock=True)),
    "idle_d": C("139_02", 0.0, None, **L(2.0, 5.0, lock=True, gaze=-5.0)),
    "wait_a": C("40_10", 12.0, 45.0, **L(5.0, 10.0, lock=True)),
    "talk_a": C("18_08", 8.5, 16.0, **L(3.5, 6.5, lock=True)),
    "talk_b": C("19_10", 0.0, 10.5, **L(3.5, 7.0)),
    "laugh": C("13_14", 0.6, 9.0, **L(2.5, 5.0)),
    "point": stand(1.0, 3.6, at={"point": 0.65},
                   edits=[("chest", (0, 12, 0), [(0.2, 0), (0.65, 1), (1.8, 1), (2.4, 0)])],
                   aim=[("upper_arm.R", (0.15, 0.02, -1.0), [(0.2, 0), (0.65, 1), (1.8, 1), (2.4, 0)]),
                        ("forearm.R", (0.05, 0.06, -1.0), [(0.2, 0), (0.65, 1), (1.8, 1), (2.4, 0)])]),
    "wave": stand(1.0, 3.6,
                  aim=[("upper_arm.R", (0.9, 0.25, -0.35), [(0.1, 0), (0.55, 1), (1.9, 1), (2.45, 0)]),
                       ("forearm.R", wave_dir, [(0.1, 0), (0.55, 1), (1.9, 1), (2.45, 0)])]),
    "cheer_a": C("14_19", 4.5, 7.0, **L(0.8, 1.8)),
    "cheer_b": C("56_03", 9.2, 11.1, **L(0.8, 1.8)),
    "dance_a": C("60_01", 8.0, 17.0, **L(3.0, 6.0)),
    "dance_b": C("61_02", 2.0, 11.0, **L(3.0, 6.0)),
    "lean_a": C("22_18", 1.1, 4.4, **L(1.5, 2.8, lock=True)),
    "drink": C("13_09", 0.4, 9.0, lock=True, speed=1.3, at={"sip": 4.3}),
    "phone": stand(1.0, 4.5, **L(2.0, 3.2), edits=[("head", (-4, 0, -9), HELD)],
                   aim=[("upper_arm.R", (0.5, -0.35, -0.8), HELD), ("forearm.R", (-0.52, 0.8, 0.3), HELD)]),

    "walk_a": C("35_01", **G()),
    "walk_b": C("91_23", 0.5, 8.0, **G()),
    "walk_c": C("17_08", 0.5, 6.0, **G(len=(0.9, 1.9))),
    "walk_d": C("91_12", 3.8, 9.0, **dict(G(len=(0.8, 2.0)), head="follow")),
    "walk_f": C("137_38", 0.5, 6.0, **G()),
    "run_a": C("35_17", **G(len=(0.55, 1.0))),
    "run_b": C("143_01", **G(len=(0.5, 1.0))),
    "run_c": C("16_45", **G(len=(0.5, 1.0))),
    "run_stop": C("16_57", 0.0, 1.9, head="travel", root=0.15, events="plants"),

    "box_idle": guard(**L(0.5, 0.8, lock=True)),
    "punch_a": C("143_23", 0.22, 1.0, head="start", speed=1.1, lock=True, at={"hit": 0.3}, **strike((0.3, "L"))),
    "punch_b": C("143_23", 0.85, 1.7, head="start", speed=1.1, lock=True, at={"hit": 0.3}, **strike((0.3, "R"))),
    "punch_c": C("143_23", 5.35, 6.4, head="start", speed=1.1, lock=True, at={"hit": 0.4}, **strike((0.4, "R"))),
    "combo_a": C("143_23", 2.3, 4.0, head="start", speed=1.25, lock=True, at={"hit": 0.27, "hit2": 0.93},
                 **strike((0.27, "R"), (0.93, "L"))),
    "kick_a": C("143_24", 4.5, 6.0, head="start", events="hit:foot.R"),
    "block_a": C("144_07", 0.5, 2.2, head="start", lock=True),
    "taunt_a": C("19_10", 11.2, 13.6, head="start", lock=True),
    "taunt_b": C("56_02", 20.2, 23.4, head="start", lock=True),
    "shoot_a": C("79_96", 1.2, 3.4, head="start", lock=True, at={"fire": 1.0},
                 aim=[("upper_arm.R", (0.05, -0.05, -1.0), [(0.2, 0), (0.6, 1), (1.7, 1), (2.15, 0)]),
                      ("forearm.R", (-0.02, 0.04, -1.0), [(0.2, 0), (0.6, 1), (1.7, 1), (2.15, 0)]),
                      ("upper_arm.L", (0.45, -0.35, -0.82), [(0.2, 0), (0.6, 1), (1.7, 1), (2.15, 0)]),
                      ("forearm.L", (0.72, 0.22, -0.65), [(0.2, 0), (0.6, 1), (1.7, 1), (2.15, 0)])],
                 post=[("upper_arm.R", (14, 0, 0), [(0.97, 0), (1.04, 1), (1.3, 0)]),
                       ("upper_arm.L", (9, 0, 0), [(0.97, 0), (1.04, 1), (1.3, 0)])]),

    "hit_front": guard(**knock(front=1)),
    "hit_left": guard(**knock(side=1)),
    "hit_right": guard(**knock(side=-1)),
    "hit_back": guard(**knock(front=-1)),
    "stagger": C("104_13", 0.3, 2.2, head="start", root=0.2),
    "fall_back": C("90_18", 0.45, 2.2, head="start", root=0.15, events="impact"),
    "fall_front": C("90_16", 1.9, 4.4, head="start", root=0.15, events="impact", splice=(2.15, 3.55, 0.45),
                    air=0.25, authored=True),
    "fall_side": C("90_18", 0.45, 2.2, head="start", root=0.15, events="impact",
                   edits=[("hips", (0, -85, 0), [(0.0, 0.0), (0.15, 0.1), (0.7, 1.0), (9.0, 1.0)])]),
    "getup_back": C("140_08", 1.7, 5.8, head="end", root=0.3, speed=1.7),
    "getup_front": C("140_01", 1.3, 5.0, head="end", root=0.3, speed=1.6),
    "dodge_a": C("77_09", 1.5, 4.3, head="start", speed=1.8, lock=True),
    "dodge_b": guard(edits=[("spine", (4, 8, 22), pulse(0.16, 0.3, 0.62, 9)),
                            ("chest", (-6, 10, 14), pulse(0.16, 0.3, 0.62, 9))],
                     move=[((-0.2, -0.13, 0.04), pulse(0.16, 0.32, 0.66, 9))], lock=True),
    "dive": C("90_16", 2.3, 4.2, head="start", root=0.15, speed=1.15, events="impact", authored=True),
    "flinch": guard(edits=[("spine", (-10, 0, 0), pulse(0.1, 0.3, 0.6, 9)),
                           ("head", (-18, 12, 0), pulse(0.08, 0.3, 0.6, 9)),
                           ("upper_arm.L", (40, 0, 0), pulse(0.1, 0.3, 0.6, 9)),
                           ("upper_arm.R", (40, 0, 0), pulse(0.1, 0.3, 0.6, 9)),
                           ("forearm.L", (30, 0, 0), pulse(0.1, 0.3, 0.6, 9)),
                           ("forearm.R", (30, 0, 0), pulse(0.1, 0.3, 0.6, 9))],
                    move=[((0, -0.08, 0.06), pulse(0.1, 0.3, 0.6, 9))], lock=True),
}


if __name__ == "__main__":
    args = sys.argv[1:]
    unknown = [a for a in args if a not in CLIPS]
    if unknown:
        sys.exit("unknown clips: " + " ".join(unknown))
    main(args)
