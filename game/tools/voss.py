"""Baron Voss, the parts that are not in the sculpt: the armoured gauntlet on his right arm.

rig_cast.py calls finish() on the bound body. Every plate is laid over the sculpt's own sleeve and hand and
moves with the bone under it. The engraving is drawn by this file run with an ordinary Python that has cv2:
    python voss.py --engrave OUT_DIR
"""
import math
import os
import subprocess
import sys

import numpy as np

SIZE = 1024
HERE = os.path.dirname(os.path.abspath(__file__))
# atlas cells (u0, v0, u1, v1), v up: sleeve plates, back of the hand, small plates
SLEEVE = (0.0, 0.42, 1.0, 1.0)
HAND = (0.0, 0.0, 0.42, 0.42)
SMALL = (0.42, 0.0, 0.84, 0.42)
PLAIN = (0.86, 0.02, 0.98, 0.40)


# ------------------------------------------------------------------ engraving (system python + cv2)

def engrave(out):
    """Scrollwork cut into gold: colour, normals, and roughness with metalness."""
    import cv2
    n = SIZE * 2
    cut = np.zeros((n, n), np.float32)  # 1 = deepest
    raised = np.zeros((n, n), np.float32)
    rng = np.random.default_rng(5)

    def box(cell):
        u0, v0, u1, v1 = cell
        return int(u0 * n), int((1 - v1) * n), int(u1 * n), int((1 - v0) * n)

    def line(img, pts, width, value=1.0):
        cv2.polylines(img, [np.round(np.asarray(pts) * 16).astype(np.int32)], False, float(value), width, cv2.LINE_AA, 4)

    def scroll(c, r, start, turn, size):
        """One leaf scroll: a spiral that thins out, with leaves on its back."""
        t = np.linspace(0, 1, 60)
        a = start + turn * t * 2 * math.pi * 1.35
        rad = r * (1 - 0.82 * t ** 0.8)
        pts = np.c_[c[0] + np.cos(a) * rad, c[1] + np.sin(a) * rad]
        for i in range(0, 59, 4):
            line(cut, pts[i:i + 5], max(2, int(size * (1 - 0.65 * t[i]))))
        cv2.circle(cut, tuple(int(v) for v in pts[-1]), int(size * 0.8), 1.0, -1, cv2.LINE_AA)
        for i in range(4, 40, 9):
            out_ = (pts[i] - np.array(c)) / max(rad[i], 1)
            along = np.array((-out_[1], out_[0])) * turn
            k = r * 0.42 * (1 - 0.6 * t[i])
            bend = np.array([pts[i] + out_ * k * s * 0.8 + along * k * (s ** 1.7) for s in np.linspace(0, 1, 9)])
            line(cut, bend, max(2, int(size * 0.7)))
            line(cut, np.array([pts[i] + out_ * k * s * 0.5 + along * k * 1.15 * s for s in np.linspace(0, 1, 9)]), max(2, int(size * 0.4)))

    def border(x0, y0, x1, y1, w):
        for inset, thick in ((w, 5), (w * 1.9, 3)):
            cv2.rectangle(cut, (int(x0 + inset), int(y0 + inset)), (int(x1 - inset), int(y1 - inset)), 1.0, thick, cv2.LINE_AA)
        step = w * 0.85
        for x in np.arange(x0 + w * 1.45, x1 - w, step):
            for y in (y0 + w * 1.45, y1 - w * 1.45):
                cv2.circle(raised, (int(x), int(y)), int(w * 0.2), 1.0, -1, cv2.LINE_AA)

    # sleeve: u runs round the arm (0.5 = back of the arm), v from elbow (top) to wrist
    x0, y0, x1, y1 = box(SLEEVE)
    w, h = x1 - x0, y1 - y0
    for row, (a, b) in enumerate(((0.0, 0.2), (0.2, 0.7), (0.7, 0.85), (0.85, 1.0))):
        border(x0 - 40, y0 + a * h, x1 + 40, y0 + b * h, 17)
        if row == 1:
            mid, r = y0 + (a + b) * 0.5 * h, (b - a) * h * 0.21
            pitch = (w * 0.5 - r * 1.25) / 3  # three pairs a side, whole ones all the way round
            for k in range(3):
                for s in (-1, 1):
                    cx = x0 + w * 0.5 + s * (r * 1.25 + pitch * (k + 0.5))
                    scroll((cx, mid - r * 1.02), r, math.pi * 0.5, s, 13)
                    scroll((cx, mid + r * 1.02), r, -math.pi * 0.5, -s, 13)
            # his V on the ridge, one raised letter in a cut outline
            cx, k = x0 + w * 0.5, r * 0.36
            v = np.array([(cx - r * 1.02, mid - r * 1.62), (cx - r * 1.02 + k * 1.5, mid - r * 1.62), (cx, mid + r * 0.62), (cx + r * 1.02 - k * 1.5, mid - r * 1.62),
                          (cx + r * 1.02, mid - r * 1.62), (cx + k * 0.42, mid + r * 1.7), (cx - k * 0.42, mid + r * 1.7)])
            cv2.fillPoly(raised, [np.round(v).astype(np.int32)], 1.0, cv2.LINE_AA)
            cv2.polylines(cut, [np.round(v).astype(np.int32)], True, 1.0, 7, cv2.LINE_AA)
        else:
            mid, r = y0 + (a + b) * 0.5 * h, (b - a) * h * 0.25
            for i, cx in enumerate(np.arange(x0, x1, r * 2.3)):
                scroll((cx, mid), r, 0.0 if i % 2 else math.pi, 1 if i % 2 else -1, 8)

    x0, y0, x1, y1 = box(HAND)
    border(x0, y0, x1, y1, 22)
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) * 0.19
    for sx in (-1, 1):
        for sy in (-1, 1):
            scroll((cx + sx * r * 1.12, cy + sy * r * 1.08), r, math.pi / 2 * sy, sx * sy, 12)
    line(cut, [(cx, y0 + 70), (cx, y1 - 70)], 5)

    x0, y0, x1, y1 = box(SMALL)
    border(x0, y0, x1, y1, 46)
    cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) * 0.17
    scroll((cx - r * 0.95, cy), r, 0.0, 1, 20)
    scroll((cx + r * 0.95, cy), r, math.pi, 1, 20)

    # punched ground round the scrolls, hammer marks, scratches
    near = cv2.GaussianBlur(np.clip(cut, 0, 1), (0, 0), 16)
    dots = np.zeros_like(cut)
    for x, y in rng.integers(0, n, (26000, 2)):
        if 0.10 < near[y, x] and cut[y, x] < 0.1 and raised[y, x] < 0.1:
            cv2.circle(dots, (int(x), int(y)), 3, 0.6, -1, cv2.LINE_AA)
    scratch = np.zeros_like(cut)
    for _ in range(420):
        p, a, l = rng.random(2) * n, rng.normal(0.7, 0.5), rng.gamma(2, 34)
        line(scratch, [p, p + np.array((math.cos(a), math.sin(a))) * l], int(rng.choice((1, 1, 2, 3))), rng.uniform(0.25, 0.9))
    noise = lambda s: cv2.resize(rng.random((int(n / s), int(n / s))).astype(np.float32), (n, n), interpolation=cv2.INTER_CUBIC)
    hammer, blotch, fine = noise(52), noise(150), noise(5)
    groove = np.clip(cv2.GaussianBlur(cut, (0, 0), 1.6) + dots * 0.6, 0, 1)
    height = -groove * 5.2 + cv2.GaussianBlur(raised, (0, 0), 4) * 6.0 - scratch * 1.0 + hammer * 2.4 + fine * 0.25
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    nrm = np.dstack((-gx, gy, np.ones_like(gx) * 1.25))  # +y up
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    # patina sits in the cuts and around them; what sticks out is rubbed bright
    dirt = np.clip(groove * 0.95 + cv2.GaussianBlur(groove, (0, 0), 7) * 0.55 + (blotch - 0.62) * 0.5, 0, 1)
    rub = np.clip(cv2.GaussianBlur(raised, (0, 0), 3) * 0.6 + scratch * 0.5, 0, 1)
    gold = np.array((0.86, 0.60, 0.24))
    col = gold * (0.9 + 0.12 * blotch[..., None]) * (1 - dirt[..., None]) + np.array((0.085, 0.05, 0.03)) * dirt[..., None]
    col = col + (np.array((1.0, 0.80, 0.46)) - col) * rub[..., None] * 0.7
    rough = np.clip(0.34 + 0.16 * (blotch - 0.5) + 0.36 * dirt + 0.10 * (fine - 0.5) + 0.16 * scratch - 0.08 * rub, 0.12, 0.95)
    metal = np.clip(1 - 0.55 * dirt, 0, 1)
    half = lambda a: cv2.resize(a.astype(np.float32), (SIZE, SIZE), interpolation=cv2.INTER_AREA)
    os.makedirs(out, exist_ok=True)
    save = lambda name, a: cv2.imwrite(os.path.join(out, name), np.round(np.clip(half(a), 0, 1) * 255).astype(np.uint8)[:, :, ::-1])
    save("gauntlet_albedo.png", col)
    save("gauntlet_normal.png", nrm * 0.5 + 0.5)
    save("gauntlet_orm.png", np.dstack((np.ones_like(rough), rough, metal)))



# ------------------------------------------------------------------ plates (Blender)

def smoothstep(a, b, v):
    t = np.clip((np.asarray(v, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Limb:
    """A stretch of arm, hand or finger as a tube: how far the sculpt reaches out at any angle."""

    def __init__(self, co, tris, a, b, out):
        from mathutils import Vector
        from mathutils.bvhtree import BVHTree
        self.V = Vector
        self.a, self.b = np.asarray(a, float), np.asarray(b, float)
        self.length = float(np.linalg.norm(self.b - self.a))
        self.ax = (self.b - self.a) / self.length
        out = np.asarray(out, float) - self.ax * (np.asarray(out, float) @ self.ax)
        self.out = out / np.linalg.norm(out)
        self.side = np.cross(self.ax, self.out)
        self.tree = BVHTree.FromPolygons([tuple(p) for p in co], tris)

    def ray(self, angle):
        return self.out * math.cos(angle) + self.side * math.sin(angle)

    def radii(self, ts, angles, far):
        """Distance of the skin from the middle line, NaN where there is none."""
        r = np.full((len(ts), len(angles)), np.nan)
        for i, t in enumerate(ts):
            mid = self.a + self.ax * (t * self.length)
            for k, w in enumerate(angles):
                d = self.ray(w)
                hit = self.tree.ray_cast(self.V(mid + d * far), self.V(-d), far)
                if hit[0] is not None:
                    r[i, k] = far - hit[3]
        return r

    def put(self, t, angle, r):
        return self.a + self.ax * (t * self.length) + self.ray(angle) * r


def hull(r, angles, clear, round_=2):
    """A clean form over a lumpy one: low harmonics only, lifted until nothing pokes out."""
    r = np.where(np.isnan(r), np.nanmedian(r, axis=1, keepdims=True), r)
    base = [np.ones_like(angles)] + [f(k * angles) for k in range(1, round_ + 1) for f in (np.cos, np.sin)]
    A = np.stack(base, axis=1)
    fit = (np.linalg.lstsq(A, r.T, rcond=None)[0].T) @ A.T
    fit += np.max(r - fit, axis=1, keepdims=True) * 0.85 + clear
    return fit


class Plates:
    def __init__(self):
        self.v, self.f, self.uv, self.w = [], [], [], []

    def sheet(self, rows, uvs, weights, wrap=False):
        """rows[i][k] points, outside seen with i down the limb and k turning from out toward side."""
        n, m = len(rows), len(rows[0])
        at = len(self.v)
        for i in range(n):
            for k in range(m):
                self.v.append(tuple(rows[i][k]))
                self.w.append(weights[i])
        for i in range(n - 1):
            for k in range(m - 1):
                q = (at + i * m + k, at + i * m + k + 1, at + (i + 1) * m + k + 1, at + (i + 1) * m + k)
                self.f.append(q)
                self.uv.append([uvs[i][k], uvs[i][k + 1], uvs[i + 1][k + 1], uvs[i + 1][k]])

    def plate(self, limb, t0, t1, w0, w1, radius, cell, bone, rows=9, cols=25, thick=0.0045, bead=0.0028, keel=0.0, flare=0.0, point=0.0):
        """One plate from t0 to t1 between two angles, with a rolled edge that turns down to the skin.
        radius(t, angles) gives the form; keel a ridge down the middle; flare opens the upper end;
        point pulls the middle of the lower edge out into a tip."""
        whole = w1 - w0 > 2 * math.pi - 0.02
        angles = np.linspace(w0, w1, cols)
        s = np.linspace(0, 1, rows)
        edge_t = 0.0032 / limb.length
        # across the edge: down inside, up over the bead, onto the plate
        prof = [(-0.2, -thick), (-0.6, bead * 0.2), (-0.1, bead), (0.7, bead * 0.9), (1.35, 0.0)]
        ts = [(t0 + a * edge_t, 0.0, h) for a, h in prof] + [(t0 + (t1 - t0) * x, x, 0.0) for x in s[1:-1]] + [(t1 - a * edge_t, 1.0, h) for a, h in reversed(prof)]
        mid = (w0 + w1) / 2
        lift = np.zeros(cols)
        cols_a = angles.copy()
        if not whole:  # the same roll along the two long edges
            cols_a = np.r_[angles[0], angles[0], angles[0] + 0.02, angles[0] + 0.06, angles[1:-1], angles[-1] - 0.06, angles[-1] - 0.02, angles[-1], angles[-1]]
            lift = np.r_[-thick, bead * 0.5, bead, 0, np.zeros(cols - 2), 0, bead, bead * 0.5, -thick]
        grid, uvs = [], []
        u0, v0, u1, v1 = cell
        for t, x, h in ts:
            r = radius(np.clip(t, t0, t1), cols_a) + np.minimum(lift, h if h < 0 else 1) + np.maximum(h, 0) * (lift >= 0)
            off = cols_a - mid
            r = r + keel * np.exp(-(off / 0.16) ** 2) * math.sin(math.pi * min(max(x, 0.0), 1.0)) ** 0.5
            r = r + flare * (1 - x) ** 2.5
            bow = point * np.cos(np.clip(off / (w1 - w0) * math.pi, -math.pi / 2, math.pi / 2)) ** 1.5 * x
            grid.append([limb.put(t + bow[k], cols_a[k], r[k]) for k in range(len(cols_a))])
            uvs.append([(u0 + (u1 - u0) * float(np.clip((a - w0) / (w1 - w0), 0, 1)), v1 + (v0 - v1) * min(max(x, 0.0), 1.0)) for a in cols_a])
        self.sheet(grid, uvs, [bone] * len(grid))

    def knuckle(self, at, ax, out, side, size, bone):
        """A faceted stud, square at the foot, with a cut top: a knuckleduster, not a ball."""
        rings = [(0.94, 0.94, -1.0), (1.0, 1.0, -0.2), (1.0, 1.0, 0.36), (0.90, 0.88, 0.50), (0.60, 0.22, 0.95), (0.54, 0.14, 1.0)]
        corners = [(-1, -0.45), (-0.55, -1), (0.55, -1), (1, -0.45), (1, 0.45), (0.55, 1), (-0.55, 1), (-1, 0.45)]
        u0, v0, u1, v1 = PLAIN
        point = lambda a, b, h, c: at + ax * (c[0] * a * size[0]) + side * (c[1] * b * size[1]) + out * (h * size[2])
        for (a0, b0, h0), (a1, b1, h1) in zip(rings, rings[1:]):
            for i in range(8):
                c, d = corners[i], corners[(i + 1) % 8]
                self.sheet([[point(a1, b1, h1, c), point(a1, b1, h1, d)], [point(a0, b0, h0, c), point(a0, b0, h0, d)]],
                           [[(u0 + (u1 - u0) * i / 8, v1), (u0 + (u1 - u0) * (i + 1) / 8, v1)], [(u0 + (u1 - u0) * i / 8, v0), (u0 + (u1 - u0) * (i + 1) / 8, v0)]], [bone] * 2)
        a, b, h = rings[-1]
        at_ = len(self.v)
        for c in corners:
            self.v.append(tuple(point(a, b, h, c)))
            self.w.append(bone)
        self.f.append(tuple(at_ + i for i in range(8)))
        self.uv.append([((u0 + u1) / 2, (v0 + v1) / 2)] * 8)


def gauntlet(obj, ao, j, work):
    """Sleeve plates, wrist lames, back of the hand, knuckles and fingers on the right arm."""
    import bpy
    me = obj.data
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    me.calc_loop_triangles()
    tris = np.array([t.vertices for t in me.loop_triangles])
    group = {g.name: g.index for g in obj.vertex_groups}
    W = np.zeros((len(co), len(group)))
    for v in me.vertices:
        for g in v.groups:
            W[v.index, g.group] = g.weight
    of = lambda *names: sum(W[:, group[n]] for n in names)
    part = lambda mask: [tuple(int(i) for i in t) for t in tris[mask[tris].all(axis=1)]]
    elbow, wrist = np.array(j["elbow_r"], float), np.array(j["wrist_r"], float)
    hand = of("hand.R", "curl_a.R", "curl_b.R") > 0.5
    bone = ao.data.bones["curl_a.R"]
    inward = np.array(bone.matrix_local.to_3x3().col[2])  # rolled so that z looks into the palm
    haxis = np.array(bone.head_local) - wrist
    haxis /= np.linalg.norm(haxis)
    out = -(inward - haxis * (inward @ haxis))
    out /= np.linalg.norm(out)
    P = Plates()

    # --- sleeve: the wrist end follows the back of the hand, and the coat keeps its own shape inside
    arm = of("forearm.R", "upper_arm.R", "hand.R") > 0.5
    tube = Limb(co, part(arm), elbow, wrist, out)
    turn = np.linspace(-math.pi, math.pi, 73)
    ts = np.linspace(0.30, 1.06, 20)
    form = hull(tube.radii(ts, turn, 0.2), turn, 0.0045)
    size = form.mean(axis=1)
    line = np.polyval(np.polyfit(ts, size, 2), ts)
    line += max(0.0, float((size - line).max())) * 0.8
    form *= (line / size)[:, None]
    print("  gauntlet: arm %.3f m, radius %s" % (tube.length, np.round(line[::5], 3)))

    def sleeve(extra):
        def radius(t, angles):
            i = int(np.clip(np.searchsorted(ts, t) - 1, 0, len(ts) - 2))
            f = np.clip((t - ts[i]) / (ts[i + 1] - ts[i]), 0, 1)
            row = form[i] * (1 - f) + form[i + 1] * f
            return np.interp(np.mod(angles + math.pi, 2 * math.pi) - math.pi, turn, row) + extra
        return radius

    def cell(a, b):  # a slice of the sleeve picture, elbow at 0
        u0, v0, u1, v1 = SLEEVE
        return u0, v1 + (v0 - v1) * b, u1, v1 + (v0 - v1) * a

    ring = (-math.pi, math.pi)
    P.plate(tube, 0.80, 0.905, *ring, sleeve(0.0005), cell(0.7, 0.85), "forearm.R", rows=6, cols=49)
    P.plate(tube, 0.89, 1.0, *ring, sleeve(-0.0015), cell(0.85, 1.0), "forearm.R", rows=6, cols=49)
    P.plate(tube, 0.42, 0.82, *ring, sleeve(0.004), cell(0.2, 0.7), "forearm.R", rows=16, cols=61, keel=0.011)
    P.plate(tube, 0.29, 0.45, *ring, sleeve(0.0085), cell(0.0, 0.2), "forearm.R", rows=8, cols=49, flare=0.014)

    # --- hand
    t_hand = (co - wrist) @ haxis
    long = float(np.percentile(t_hand[hand], 99.7))
    across = np.cross(haxis, out)

    def pieces(cut):
        """Parts of the hand beyond a cut, by who hangs together."""
        inside = tris[(hand & (t_hand > cut * long))[tris].all(axis=1)]
        root = np.arange(len(co))
        while True:
            low = root[inside].min(axis=1)
            new = root.copy()
            for i in range(3):
                np.minimum.at(new, inside[:, i], low)
            new = new[new]
            if (new == root).all():
                break
            root = new
        names, count = np.unique(root[np.unique(inside)], return_counts=True)
        return [np.isin(root, n) & (t_hand > cut * long) & hand for n in names[count > 25]]

    # the web between the fingers is where the hand first falls into four
    for cut in np.arange(0.5, 0.86, 0.01):
        found = [m for m in pieces(cut) if t_hand[m].max() > 0.82 * long]
        if len(found) == 4:
            break
    else:
        sys.exit("voss: cannot tell his fingers apart")
    found.sort(key=lambda m: float(((co[m] - wrist) @ across).mean()))
    cent = np.array([float(((co[m][t_hand[m] < (cut + 0.06) * long] - wrist) @ across).mean()) for m in found])
    print("  hand %.3f m, fingers part at %.2f, %s" % (long, cut, np.round(cent, 3)))
    # the thumb sits on one side: middle of the back is the middle of the fingers
    mid = wrist + across * float(cent.mean()) * 0.9 - out * 0.004
    back = Limb(co, part(hand), mid, mid + haxis * long, out)
    span = np.linspace(-1.25, 1.25, 41)
    hts = np.linspace(-0.05, 0.62, 16)
    hform = back.radii(hts, span, 0.12)
    for row in hform:
        good = ~np.isnan(row)
        row[:] = np.interp(span, span[good], row[good]) if good.any() else np.nan
    keep = ~np.isnan(hform).any(axis=1)
    hform, hts = hform[keep], hts[keep]
    hform = np.apply_along_axis(lambda r: np.convolve(np.pad(r, 4, mode="edge"), np.ones(9) / 9, "valid"), 1, hform)
    hform = np.apply_along_axis(lambda r: np.convolve(np.pad(r, 1, mode="edge"), np.ones(3) / 3, "valid"), 0, hform)

    def handback(extra):
        def radius(t, angles):
            i = int(np.clip(np.searchsorted(hts, t) - 1, 0, len(hts) - 2))
            f = np.clip((t - hts[i]) / (hts[i + 1] - hts[i]), 0, 1)
            return np.interp(angles, span, hform[i] * (1 - f) + hform[i + 1] * f) + extra
        return radius

    P.plate(back, 0.13, 0.47, -0.98, 0.98, handback(0.0062), HAND, "hand.R", rows=10, cols=25, thick=0.006, bead=0.002, keel=0.003, point=0.03)
    P.plate(back, 0.0, 0.16, -0.92, 0.92, handback(0.0082), SMALL, "hand.R", rows=6, cols=21, thick=0.007, bead=0.002, point=0.03)

    def smooth(ff):
        ff = np.where(np.isnan(ff), np.nanmedian(ff), ff)
        ff = np.minimum(ff, np.nanmedian(ff) * 1.3)
        return np.apply_along_axis(lambda r: np.convolve(np.pad(r, 3, mode="edge"), np.ones(7) / 7, "valid"), 1, ff)

    def finger(ff, fts, w, extra):
        def radius(t, angles):
            i = int(np.clip(np.searchsorted(fts, t) - 1, 0, len(fts) - 2))
            f = np.clip((t - fts[i]) / (fts[i + 1] - fts[i]), 0, 1)
            return np.interp(angles, w, ff[i] * (1 - f) + ff[i + 1] * f) + extra
        return radius

    w = np.linspace(-1.2, 1.2, 25)
    rings = []
    for mine in found:
        pts = co[mine]
        t = (pts - wrist) @ haxis
        t = (t - t.min()) / (t.max() - t.min())
        mids = [pts[(t >= lo) & (t < hi)].mean(axis=0) for lo, hi in ((0.0, 0.25), (0.35, 0.6), (0.72, 1.01))]
        near_ax = (mids[1] - mids[0]) / np.linalg.norm(mids[1] - mids[0])
        far_ax = (mids[2] - mids[1]) / np.linalg.norm(mids[2] - mids[1])
        skin = part(mine)
        # the outer half, bending with the finger tips
        end = mids[1] + far_ax * float(((pts - mids[1]) @ far_ax).max())
        outer = Limb(co, skin, mids[1] - far_ax * 0.004, end, out)
        fts = np.linspace(0.05, 0.85, 9)
        P.plate(outer, 0.0, 0.9, -1.15, 1.15, finger(smooth(outer.radii(fts, w, 0.05)), fts, w, 0.0020), SMALL, "curl_b.R", rows=8, cols=13, thick=0.004, bead=0.0010, point=0.05)
        # the inner half, up to the web
        start = mids[0] - near_ax * float(((mids[0] - pts) @ near_ax).max())
        inner = Limb(co, skin, start, mids[1] + near_ax * 0.003, out)
        fts = np.linspace(0.25, 0.95, 7)
        ff = smooth(inner.radii(fts, w, 0.05))
        P.plate(inner, 0.0, 1.0, -1.2, 1.2, finger(ff, fts, w, 0.0034), SMALL, "curl_a.R", rows=7, cols=13, thick=0.005, bead=0.0012, point=0.06)
        rings.append((mids[0], near_ax, float(np.nanmedian(ff))))

    # his rings are sculpted lumps: over each goes a knuckle block, broad, cut flat, with a ridge
    whole = Limb(co, part(hand), wrist, wrist + haxis, out)
    spots = []
    for base, near_ax, girth in rings:
        way = near_ax - out * (near_ax @ out)
        way = way / np.linalg.norm(way) + haxis
        way /= np.linalg.norm(way)
        s_ = np.linspace(-0.05, 0.0, 51)
        high = []
        for d in s_:
            o = base + way * d + out * 0.05
            hit = whole.tree.ray_cast(whole.V(o), whole.V(-out), 0.09)
            high.append(0.05 - hit[3] if hit[0] is not None else np.nan)
        high = np.array(high)
        good = ~np.isnan(high)
        high = np.interp(s_, s_[good], high[good])
        bump = high - np.polyval(np.polyfit(s_, high, 1), s_)
        at = int(np.argmax(np.where((s_ > -0.044) & (s_ < -0.008), bump, -1)))
        skin_h = (high[max(at - 17, 0)] + high[min(at + 17, 50)]) / 2  # the finger just before and just after it
        spots.append((base + way * (s_[at] - 0.006) + out * (skin_h - girth), way, girth))
        print("  ring %.0f mm before the finger, %.1f mm proud" % (-s_[at] * 1000, bump[at] * 1000))
    for spot, way, girth in spots:  # the rings themselves go down to the thickness of the finger
        rel = co - spot
        along = rel @ way
        away = rel - np.outer(along, way)
        d = np.linalg.norm(away, axis=1)
        fat = hand & (np.abs(along) < 0.021) & (d > girth * 0.92) & (d < 0.026) & (away @ out > -girth)
        co[fat] = spot + np.outer(along[fat], way) + away[fat] * (girth * 0.92 / d[fat])[:, None]
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    for spot, way, girth in spots:
        P.knuckle(spot + out * (girth + 0.0100 - 0.0150), way, out, np.cross(way, out), (0.0180, 0.0146, 0.0150), "curl_a.R")

    glove(obj, of("hand.R", "curl_a.R", "curl_b.R"), tris)
    mesh = bpy.data.meshes.new("Worn_gauntlet")
    mesh.from_pydata(P.v, [], P.f)
    uv = mesh.uv_layers.new(name="UVMap")
    uv.data.foreach_set("uv", np.array([c for f in P.uv for c in f], np.float32).ravel())
    new = bpy.data.objects.new("Worn_gauntlet", mesh)
    bpy.context.scene.collection.objects.link(new)
    for name in sorted(set(P.w)):
        new.vertex_groups.new(name=name).add([i for i, b in enumerate(P.w) if b == name], 1.0, "REPLACE")
    bpy.ops.object.select_all(action="DESELECT")
    new.select_set(True)
    bpy.context.view_layer.objects.active = new
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.00002)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
    new.data.materials.append(gold(work))
    new.parent = ao
    new.matrix_parent_inverse = obj.matrix_parent_inverse.copy()
    mod = new.modifiers.new("Armature", "ARMATURE")
    mod.object = ao
    print("  gauntlet: %d triangles" % sum(len(p.vertices) - 2 for p in new.data.polygons))
    return new


def texels(me, faces, w, h):
    """Mask of the texels under some triangles, with a rim of two."""
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * (w, h) - 0.5
    mask = np.zeros((h, w), bool)
    for t, use in zip(me.loop_triangles, faces):
        if not use:
            continue
        a, b, c = uv[list(t.loops)]
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 1
        x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9:
            continue
        yy, xx = np.mgrid[y0:y1 + 1, x0:x1 + 1]
        u = ((xx - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (yy - a[1])) / det
        v = ((b[0] - a[0]) * (yy - a[1]) - (xx - a[0]) * (b[1] - a[1])) / det
        slack = 1.5 * max(np.linalg.norm(b - a), np.linalg.norm(c - a)) / abs(det)
        ok = (u > -slack) & (v > -slack) & (u + v < 1 + slack)
        mask[np.clip(yy[ok], 0, h - 1), np.clip(xx[ok], 0, w - 1)] = True
    return mask


def glove(obj, hand, tris):
    """Black leather under the plates: what shows between them is glove, not a bare hand."""
    import bpy
    me = obj.data
    me.calc_loop_triangles()
    use = (hand[tris] > 0.5).all(axis=1)
    here = os.path.join(os.path.dirname(HERE), "assets", "models", "chars")
    images = {n.image.name.split(".")[0].rsplit("_", 1)[1]: n.image for n in obj.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE"}
    for name in ("skin", "zones"):
        images[name] = bpy.data.images.load(os.path.join(here, "boss_%s.png" % name))
    for name, img in images.items():
        if name == "normal":
            continue
        w, h = img.size
        a = np.empty(w * h * 4, np.float32)
        img.pixels.foreach_get(a)
        a = a.reshape(h, w, 4)
        m = texels(me, use, w, h)
        if name == "albedo":
            grain = np.random.default_rng(3).random(int(m.sum()))
            a[m, :3] = np.array((0.125, 0.092, 0.085)) * (0.82 + 0.36 * grain[:, None])
        elif name == "orm":
            a[m, 1], a[m, 2] = 0.52, 0.0
        else:
            a[m, :3] = 0.0
        img.pixels.foreach_set(a.ravel())
        if name in ("skin", "zones"):
            img.save()
            bpy.data.images.remove(img)
        else:
            img.pack()
    print("  glove: %d triangles, maps %s" % (use.sum(), sorted(images)))


def gold(work):
    import bpy
    subprocess.run([os.environ["RIG_CV"], os.path.abspath(__file__), "--engrave", work], check=True)
    mat = bpy.data.materials.new("gauntlet")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    def tex(name, data):
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(os.path.join(work, name))
        node.image.colorspace_settings.name = "Non-Color" if data else "sRGB"
        return node.outputs["Color"]

    nt.links.new(tex("gauntlet_albedo.png", False), bsdf.inputs["Base Color"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex("gauntlet_normal.png", True), nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex("gauntlet_orm.png", True), sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    return mat


# ------------------------------------------------------------------ the jaw

# the line between his lips on this sculpt, front view (m): x, z
LIPS = np.array([(-0.0246, 1.7369), (-0.0202, 1.7378), (-0.0167, 1.7384), (-0.0122, 1.7389), (-0.0068, 1.7389), (-0.0008, 1.7388),
                 (0.0053, 1.7392), (0.0109, 1.7394), (0.0158, 1.7390), (0.0195, 1.7385), (0.0241, 1.7378)])
HINGE = np.array((0.0, 0.022, 1.772))


def lip(x):
    return np.interp(x, LIPS[:, 0], LIPS[:, 1])


def cut_mouth(obj):
    """Part the lips along LIPS. Returns the vertices that belong to the lower one."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    f = lambda c: c.z - float(lip(c.x))
    near = lambda c: LIPS[0, 0] < c.x < LIPS[-1, 0] and c.y > 0.10 and abs(f(c)) < 0.02
    on = set()
    for v in bm.verts:
        if near(v.co) and abs(f(v.co)) < 0.0004:
            on.add(v)
    for e in list(bm.edges):
        a, b = e.verts
        fa, fb = f(a.co), f(b.co)
        if a in on or b in on or fa * fb >= 0:
            continue
        t = fa / (fa - fb)
        if near(a.co.lerp(b.co, t)) and near(a.co) | near(b.co):
            _edge, v = bmesh.utils.edge_split(e, a, t)
            on.add(v)
    for face in list(bm.faces):
        mine = [v for v in face.verts if v in on]
        if len(mine) == 2 and not any(set(e.verts) == set(mine) for e in face.edges):
            bmesh.utils.face_split(face, mine[0], mine[1])
    line = [e for e in bm.edges if e.verts[0] in on and e.verts[1] in on]
    bmesh.ops.split_edges(bm, edges=line)
    bmesh.ops.triangulate(bm, faces=[p for p in bm.faces if len(p.verts) > 3])
    bm.verts.index_update()
    lower = set()
    for v in bm.verts:
        if v.link_faces and near(v.co) and abs(f(v.co)) < 0.0006:
            if sum(f(p.calc_center_median()) for p in v.link_faces) < 0:
                lower.add(v.index)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()
    print("  mouth: %d edges parted, %d points on the lower lip" % (len(line), len(lower)))
    return lower


def is_gold(me, co):
    """Vertices of the gold on his face, by the colour under them."""
    img = next(n.image for n in me.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and "albedo" in n.image.name)
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    a = a.reshape(h, w, 4)
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    vi = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", vi)
    c, n = np.zeros((len(co), 3)), np.zeros(len(co))
    np.add.at(c, vi, a[(uv[:, 1] * h).astype(int).clip(0, h - 1), (uv[:, 0] * w).astype(int).clip(0, w - 1), :3])
    np.add.at(n, vi, 1)
    c /= np.maximum(n, 1)[:, None]
    mx, mn = c.max(axis=1), c.min(axis=1)
    d = np.maximum(mx - mn, 1e-5)
    hue = np.where(mx == c[:, 0], (c[:, 1] - c[:, 2]) / d % 6, 9) * 60
    return (hue > 25) & (hue < 58) & (d / np.maximum(mx, 1e-5) > 0.45) & (mx > 0.28)


def jaw(obj, ao, work):
    """A hinge under his ears for everything gold on his face, and a mouth to open."""
    import bpy
    from mathutils import Vector, kdtree
    from mathutils.bvhtree import BVHTree
    me = obj.data
    front = BVHTree.FromPolygons([v.co.copy() for v in me.vertices], [tuple(p.vertices) for p in me.polygons])
    face_y = lambda x, z: front.ray_cast(Vector((x, 0.5, z)), Vector((0, -1, 0)))[0].y
    lower = cut_mouth(obj)
    me = obj.data
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    x, y, z = co.T
    gold_ = is_gold(me, co) & (z > 1.658) & (z < 1.79) & (np.abs(x) < 0.092) & (y > 0.012)
    tree = kdtree.KDTree(int(gold_.sum()))
    for i in np.where(gold_)[0]:
        tree.insert(co[i], int(i))
    tree.balance()
    head = (z > 1.63) & (z < 1.82) & (np.abs(x) < 0.12)
    far = np.full(n, 9.0)
    for i in np.where(head)[0]:
        far[i] = tree.find(co[i])[2]
    w = 1 - smoothstep(0.003, 0.028, far)
    # under or over the line from the hinge to the corner of his mouth
    corner = np.array((face_y(0.024, 1.7375), 1.7373))
    along = corner - HINGE[1:]
    along /= np.linalg.norm(along)
    under = (y - HINGE[1]) * along[1] - (z - HINGE[2]) * along[0]
    lips = np.abs(x) < 0.0243
    under = np.where(lips & (y > 0.09), lip(x) - z, under)
    is_low = under > 0
    is_low[np.where(lips & (np.abs(under) < 0.0006) & (y > 0.09))[0]] = False
    is_low[list(lower)] = True
    w = np.where(is_low & (y > 0.065) & (z > 1.675) & head, 1.0, w)
    w = np.where(~is_low, w * smoothstep(0.022, 0.044, np.abs(x)), w)
    side = np.minimum(np.linalg.norm(co - (0.0241, corner[0], 1.7378), axis=1), np.linalg.norm(co - (-0.0246, corner[0], 1.7369), axis=1))
    w = np.where(is_low, np.minimum(w, 0.25 + 0.75 * smoothstep(0.0, 0.013, side)), w)
    w *= smoothstep(1.80, 1.77, z)
    w[gold_] = 1.0
    edges = np.empty(len(me.edges) * 2, np.int32)
    me.edges.foreach_get("vertices", edges)
    edges = edges.reshape(-1, 2)
    edges = edges[head[edges].all(axis=1)]
    for _ in range(4):
        s, c = w.copy(), np.ones(n)
        for a, b in ((0, 1), (1, 0)):
            np.add.at(s, edges[:, a], w[edges[:, b]])
            np.add.at(c, edges[:, a], 1)
        w = np.where(gold_ | ~head, w, s / c)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    bone = ao.data.edit_bones.new("jaw")
    bone.head, bone.tail = Vector(HINGE), Vector((0.0, 0.12, 1.70))
    bone.parent = ao.data.edit_bones["head"]
    bpy.ops.object.mode_set(mode="OBJECT")
    mine = obj.vertex_groups.new(name="jaw")
    skull, neck = obj.vertex_groups["head"], obj.vertex_groups["neck"]
    # a face turns with the skull alone, or his lips slide off his teeth when he looks aside
    face = np.maximum(w, smoothstep(1.700, 1.732, z) * smoothstep(0.02, 0.06, y) * head)
    for i in np.where((w > 0.01) | (face > 0.01))[0]:
        have = {k.group: k.weight for k in me.vertices[i].groups}
        h = have.get(skull.index, 0.0)
        if h + have.get(neck.index, 0.0) <= 0:
            continue
        for g, k in have.items():  # the neck has up to a third of his lips, the chest a twentieth
            if g != skull.index and k > 0:
                h += k * float(face[i])
                obj.vertex_groups[g].add([int(i)], k * float(1 - face[i]), "REPLACE")
        skull.add([int(i)], h * float(1 - w[i]), "REPLACE")
        mine.add([int(i)], h * float(w[i]), "REPLACE")
    print("  jaw: %d gold points, %d move with it" % (gold_.sum(), (w > 0.01).sum()))
    seam = np.where((np.abs(x) < 0.0247) & (y > 0.10) & (np.abs(lip(x) - z) < 0.0006))[0]
    edge = {}
    for name, ids in (("upper", [i for i in seam if i not in lower]), ("lower", sorted(lower))):
        ids = sorted(ids, key=lambda i: x[i])
        edge[name] = np.c_[co[ids], w[ids]]
    ends = [edge["upper"][0], edge["upper"][-1]]  # the corners belong to both
    edge["lower"] = np.array([ends[0]] + [q for q in edge["lower"] if ends[0][0] < q[0] < ends[1][0]] + [ends[1]])
    inside(obj, ao, face_y, edge)


def inside(obj, ao, face_y, edge):
    """What an open mouth shows: a dark hollow, his own upper teeth and a gold lower row."""
    import bpy
    v, f, weight, mat = [], [], [], []

    def sheet(rows, low, m):
        at, c = len(v), len(rows[0])
        for r, l in zip(rows, low):
            v.extend(r)
            weight.extend(l if isinstance(l, list) else [l] * c)
        for i in range(len(rows) - 1):
            for k in range(c - 1):
                f.append((at + i * c + k, at + i * c + k + 1, at + (i + 1) * c + k + 1, at + (i + 1) * c + k))
                mat.append(m)

    # a little wider than the lips: past the corners it runs on inside the cheek
    xs = np.linspace(LIPS[0, 0] - 0.0045, LIPS[-1, 0] + 0.0045, 29)
    tuck = 0.0032 * smoothstep(0.0225, 0.0262, np.abs(xs))
    ys = np.array([face_y(a, float(lip(a))) for a in xs])
    ys = np.convolve(np.pad(ys, 2, mode="edge"), np.ones(5) / 5, "valid") - tuck
    shut = np.sqrt(np.clip(1 - (xs / 0.0310) ** 2, 0, 1))
    rows, low = [], []
    for deep, up, l in ((0.0006, 0.0, 0.0), (0.006, 0.006, 0.0), (0.016, 0.013, 0.0), (0.034, 0.012, 0.1), (0.044, 0.0, 0.5), (0.034, -0.012, 0.9), (0.016, -0.012, 1.0), (0.006, -0.006, 1.0), (0.0006, 0.0, 1.0)):
        rows.append([(a, b - deep * (0.35 + 0.65 * s), float(lip(a)) + up * s) for a, b, s in zip(xs, ys, shut)])
        # near the corners it opens as little as the lip in front of it
        low.append([float(l * k) for k in 0.27 + 0.73 * smoothstep(0.0243, 0.0115, np.abs(xs))])
    # sewn to the lips themselves, so that no light gets in between
    for row, name in ((0, "upper"), (-1, "lower")):
        e = edge[name]
        for k, a in enumerate(xs):
            if e[0, 0] <= a <= e[-1, 0]:
                rows[row][k] = tuple([a] + [float(np.interp(a, e[:, 0], e[:, c])) for c in (1, 2)])
                low[row][k] = float(np.interp(a, e[:, 0], e[:, 3]))
    sheet(rows, low, 0)
    for k, away in ((0, -0.0015), (len(xs) - 1, 0.0015)):  # cheeks: without them one looks right through his head
        at = len(v)
        ring = [r[k] for r in rows]
        v.append(tuple(np.mean(ring, axis=0) + (away, 0, 0)))
        weight.append(0.13)
        for i in range(len(rows) - 1):
            f.append((at, i * len(xs) + k, (i + 1) * len(xs) + k))
            mat.append(0)
    for top, bottom, deep, l, m, count in ((0.0085, -0.0034, 0.0065, 0.0, 1, 8), (0.0012, -0.0095, 0.0085, 1.0, 2, 9)):
        t = np.linspace(-0.0205, 0.0205, count * 6 + 1)
        cell = np.abs(np.sin(np.linspace(0, count * math.pi, len(t))))
        yy = np.interp(t, xs, ys) - deep - 0.05 * (t / 0.0205) ** 2 * 0.1
        rows = []
        for k, h in ((0.0, top), (0.35, top * 0.6 + bottom * 0.4), (0.8, top * 0.15 + bottom * 0.85), (1.0, bottom)):
            tip = (k if l == 0.0 else 1 - k)
            rows.append([(a, b + 0.0014 * c ** 0.5 - 0.0012 * (tip > 0.95), float(lip(a)) + h + (0.0007 * (1 - c ** 0.4)) * (1 if l == 0.0 else -1) * tip) for a, b, c in zip(t, yy, cell)])
        sheet(rows, [l] * 4, m)
    mesh = bpy.data.meshes.new("Worn_mouth")
    mesh.from_pydata(v, [], f)
    for name, color, rough, metal in (("mouth_dark", (0.035, 0.008, 0.008), 0.55, 0.0), ("mouth_teeth", (0.62, 0.56, 0.46), 0.3, 0.0), ("mouth_gold", (0.83, 0.52, 0.16), 0.28, 1.0)):
        mt = bpy.data.materials.new(name)
        mt.use_nodes = True
        b = next(n for n in mt.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.inputs["Base Color"].default_value = (*color, 1)
        b.inputs["Roughness"].default_value = rough
        b.inputs["Metallic"].default_value = metal
        mt.diffuse_color = (*color, 1)
        mt.use_backface_culling = False
        mesh.materials.append(mt)
    mesh.polygons.foreach_set("material_index", mat)
    new = bpy.data.objects.new("Worn_mouth", mesh)
    bpy.context.scene.collection.objects.link(new)
    a, b = new.vertex_groups.new(name="head"), new.vertex_groups.new(name="jaw")
    for i, l in enumerate(weight):
        if l < 1:
            a.add([i], 1 - l, "REPLACE")
        if l > 0:
            b.add([i], l, "REPLACE")
    bpy.ops.object.select_all(action="DESELECT")
    new.select_set(True)
    bpy.context.view_layer.objects.active = new
    bpy.ops.object.shade_smooth()
    new.parent = ao
    new.matrix_parent_inverse = obj.matrix_parent_inverse.copy()
    new.modifiers.new("Armature", "ARMATURE").object = ao
    print("  mouth: %d triangles inside" % (len(f) * 2))


def finish(obj, ao, j, H, work):
    gauntlet(obj, ao, j, work)
    jaw(obj, ao, work)


# ------------------------------------------------------------------ fur (system python + cv2)

def fur(out):
    """Four tufts side by side, roots at the bottom: fine hairs that taper and part, pale at the tips."""
    import cv2
    big, n = 4, 512
    rng = np.random.default_rng(11)
    w = n // 4 * big
    sheet = np.zeros((n * big, n * big, 2), np.float32)  # shade, cover
    for tuft in range(4):
        shade, cover = np.zeros((n * big, w), np.float32), np.zeros((n * big, w), np.float32)
        order = rng.permutation(np.linspace(0, 1, 64))
        for depth, k in enumerate(order):
            root = w * (0.34 + 0.32 * k)
            long = rng.uniform(0.5, 0.97) * (1 - 0.35 * abs(k - 0.5) ** 1.5 * 2)
            drift = (k - 0.5) * w * 0.55 + rng.normal(0, w * 0.06)
            wave, turn = rng.normal(0, w * 0.022), rng.uniform(0, 6.28)
            t = np.linspace(0, 1, 40)
            x = root + drift * t ** 0.8 + wave * np.sin(turn + t * 5.0) * t
            y = n * big * (1 - rng.uniform(0.0, 0.16) - (long - 0.16) * t * 0.985) - 1
            tone = rng.uniform(0.62, 1.0) * (0.6 + 0.4 * depth / 64)
            for i in range(39):
                wide = max(1, int(round(big * 2.7 * (1 - t[i]) ** 0.7 * rng.uniform(0.9, 1.1))))
                a, b = (int(x[i] * 8), int(y[i] * 8)), (int(x[i + 1] * 8), int(y[i + 1] * 8))
                level = tone * (0.5 + 0.5 * min(1.0, t[i] * long * 1.6))
                cv2.line(shade, a, b, float(level), wide, cv2.LINE_AA, 3)
                cv2.line(cover, a, b, 1.0, wide, cv2.LINE_AA, 3)
        sheet[:, tuft * w:(tuft + 1) * w, 0], sheet[:, tuft * w:(tuft + 1) * w, 1] = shade, cover
    small = cv2.resize(sheet, (n, n), interpolation=cv2.INTER_AREA)
    cover = small[..., 1]
    shade = np.where(cover > 0.02, small[..., 0] / np.maximum(cover, 0.02), 0)
    for _ in range(24):  # the colour runs on under the clear parts, or the edges turn dark in the distance
        spread = cv2.blur((cover > 0.02).astype(np.float32) * shade, (5, 5)) / np.maximum(cv2.blur((cover > 0.02).astype(np.float32), (5, 5)), 1e-3)
        shade = np.where(cover > 0.02, shade, np.where(spread > 0, spread, shade))
        cover = np.where((cover <= 0.02) & (spread > 0), 0.021, cover)
    a = np.clip(np.where(cover <= 0.0211, 0, cover) * 1.25, 0, 1)
    a *= np.clip((n - 1 - np.arange(n)) / (n * 0.2), 0, 1)[:, None] ** 0.7  # no hard foot
    v = np.clip(shade, 0.15, 1)
    cv2.imwrite(out, np.round(np.dstack((v * 1.0, v * 0.985, v * 0.975, a)) * 255).astype(np.uint8))


if __name__ == "__main__" and sys.argv[1:2] == ["--engrave"]:
    engrave(sys.argv[2])
if __name__ == "__main__" and sys.argv[1:2] == ["--fur"]:
    fur(sys.argv[2])
