#!/usr/bin/env python3
"""Faces that move: lids, eyes, brows, corners of the mouth and a jaw, added to finished models in place.

    tools/faces.py boss|hero [in.glb] [out.glb]
    tools/faces.py --blink kind ...          the crowd: where their eyelids are, into chars/<kind>_zones.png

Nothing moves at rest, so a face that nobody drives looks as it was sculpted. What is added:
- bones under the head: brow.L brow.R mouth.L mouth.R, and for the hero a jaw with a mouth behind his lips
- a second UV on the head, the front view of the face at rest: x to his right, y down, FRAME metres a side
- the skin round the eyes as a surface of its own ("face_eyes"), because these heads use a plain material
- chars/<kind>_eyes.png: the same view of his eyes and lids, which player/eyes.gdshaderinc closes and turns
- chars/faces.json: the shape of the openings and the colours of the eyes, for the same shader
The landmarks in faces.json next to this file were read off a front view of each head with MediaPipe."""
import io
import json
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hero_hands import Glb, smoothstep  # noqa: E402

HERE = Path(__file__).resolve().parent
MODELS = HERE.parent / "assets/models"
FRAME = 0.24
PATCH = (640, 256)  # texels of the picture of both eyes
KINDS = {
    "boss": {"skin": "boss", "middle": 1.755, "hinge": None, "iris": [0.42, 0.24, 0.13]},
    "hero": {"skin": "hero_head", "middle": 1.635, "hinge": (0.0, 1.655, -0.012), "iris": [0.22, 0.32, 0.38]},
}


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


class Head:
    """One head surface of a glb, with its attributes unpacked."""

    def __init__(self, glb, prim):
        self.glb, self.prim = glb, prim
        at = prim["attributes"]
        self.data = {k: glb.get(a).astype(np.float64) for k, a in at.items()}
        self.kind = {k: (glb.doc["accessors"][a]["componentType"], glb.doc["accessors"][a]["type"]) for k, a in at.items()}
        if self.kind["WEIGHTS_0"][0] != 5126:
            self.data["WEIGHTS_0"] /= self.data["WEIGHTS_0"].sum(1, keepdims=True)
            self.kind["WEIGHTS_0"] = (5126, "VEC4")
        self.tris = glb.get(prim["indices"]).reshape(-1, 3).astype(int)

    @property
    def P(self):
        return self.data["POSITION"]

    def grow(self, a, b, t):
        """New points on edges a-b; returns their numbers."""
        first = len(self.P)
        for k, v in self.data.items():
            if k == "JOINTS_0":
                new = v[np.where(t < 0.5, a, b)]
            elif k == "WEIGHTS_0":
                new = v[np.where(t < 0.5, a, b)]
            else:
                new = v[a] * (1 - t)[:, None] + v[b] * t[:, None]
                if k in ("NORMAL",):
                    new = unit(new)
                if k == "TANGENT":
                    new = np.c_[unit(new[:, :3]), v[a][:, 3]]
            self.data[k] = np.r_[v, new]
        return np.arange(first, first + len(t))

    def dense(self, joints):
        W = np.zeros((len(self.P), joints))
        J = self.data["JOINTS_0"].astype(int)
        for k in range(4):
            np.add.at(W, (np.arange(len(W)), J[:, k]), self.data["WEIGHTS_0"][:, k])
        return W

    def pack(self, W):
        top = np.argsort(-W, axis=1)[:, :4]
        w = np.take_along_axis(W, top, axis=1)
        w[w < 1e-4] = 0
        self.data["JOINTS_0"] = np.where(w > 0, top, 0).astype(float)
        self.data["WEIGHTS_0"] = w / w.sum(1, keepdims=True)

    def write(self, prim=None, tris=None):
        """Back into the glb; with `tris` only that part, as a surface of its own."""
        prim = self.prim if prim is None else prim
        tris = self.tris if tris is None else tris
        used, at = np.unique(tris, return_inverse=True)
        prim["attributes"] = {}
        for k, v in self.data.items():
            comp, wide = self.kind[k]
            prim["attributes"][k] = self.glb.add(v[used], comp, wide, 34962)
        a = self.glb.doc["accessors"][prim["attributes"]["POSITION"]]
        p = np.float32(self.P[used])
        a["min"], a["max"] = p.min(0).tolist(), p.max(0).tolist()
        prim["indices"] = self.glb.add(at.reshape(-1, 1), 5125, "SCALAR", 34963)
        return prim


def picture(glb, prim):
    from PIL import Image
    d = glb.doc
    t = d["textures"][d["materials"][prim["material"]]["pbrMetallicRoughness"]["baseColorTexture"]["index"]]
    i = d["images"][t.get("source", t.get("extensions", {}).get("EXT_texture_webp", {}).get("source"))]
    v = d["bufferViews"][i["bufferView"]]
    at = v.get("byteOffset", 0)
    return np.asarray(Image.open(io.BytesIO(bytes(glb.bin[at:at + v["byteLength"]]))).convert("RGB"), np.float32) / 255.0


def view(head, art, box, size):
    """The front view of the skin inside box (x0, x1, y0, y1 in metres), his right on the left. Also the depth."""
    x0, x1, y0, y1 = box
    w, h = size
    P, U, T = head.P, head.data["TEXCOORD_0"], head.tris
    sx, sy = (x1 - P[:, 0]) / (x1 - x0) * w - 0.5, (y1 - P[:, 1]) / (y1 - y0) * h - 0.5
    deep = np.full((h, w), 9.0)
    out = np.zeros((h, w, 3), np.float32)
    ok = (P[T][:, :, 2] < 0.0).all(1) & (sx[T].max(1) > 0) & (sx[T].min(1) < w) & (sy[T].max(1) > 0) & (sy[T].min(1) < h)
    for t in T[ok]:
        x, y = sx[t], sy[t]
        ax, bx = max(int(math.floor(x.min())), 0), min(int(math.ceil(x.max())), w - 1)
        ay, by = max(int(math.floor(y.min())), 0), min(int(math.ceil(y.max())), h - 1)
        det = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0])
        if bx < ax or by < ay or abs(det) < 1e-9:
            continue
        yy, xx = np.mgrid[ay:by + 1, ax:bx + 1]
        b = ((xx - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (yy - y[0])) / det
        c = ((x[1] - x[0]) * (yy - y[0]) - (xx - x[0]) * (y[1] - y[0])) / det
        z = P[t[0], 2] * (1 - b - c) + P[t[1], 2] * b + P[t[2], 2] * c
        hit = (b > -0.002) & (c > -0.002) & (b + c < 1.002) & (z < deep[yy, xx])
        if not hit.any():
            continue
        uv = U[t[0]] * (1 - b - c)[..., None] + U[t[1]] * b[..., None] + U[t[2]] * c[..., None]
        px = uv[hit] * (art.shape[1], art.shape[0]) - 0.5
        i = np.clip(np.floor(px).astype(int), 0, np.array((art.shape[1], art.shape[0])) - 2)
        f = np.clip(px - i, 0, 1)[:, :, None]
        a = art[i[:, 1], i[:, 0]] * (1 - f[:, 0]) + art[i[:, 1], i[:, 0] + 1] * f[:, 0]
        e = art[i[:, 1] + 1, i[:, 0]] * (1 - f[:, 0]) + art[i[:, 1] + 1, i[:, 0] + 1] * f[:, 0]
        out[yy[hit], xx[hit]] = a * (1 - f[:, 1]) + e * f[:, 1]
        deep[yy[hit], xx[hit]] = z[hit]
    return out, deep


# ------------------------------------------------------------------ eyes

def lid_curve(points, c, a):
    """Height of a lid over the line through the corners: (1 - s^2)(k0 + k1 s + k2 s^2), s = -1..1 across the eye."""
    p = np.asarray(points)
    s = (p[:, 0] - c[0]) / a
    y = p[:, 1] - c[1]
    keep = np.abs(s) < 0.97
    s, y = s[keep], y[keep]
    A = (1 - s ** 2)[:, None] * np.c_[np.ones_like(s), s, s ** 2]
    return np.linalg.lstsq(A, y, rcond=None)[0]


def eyes(kind, head, art, marks, middle):
    from PIL import Image
    out = {"eyes": []}
    xs = np.array(marks["eye_r_up"] + marks["eye_l_up"])
    mid_y = float(xs[:, 1].mean())
    half = max(abs(xs[:, 0]).max() + 0.012, 0.05)
    tall = 2 * half * PATCH[1] / PATCH[0]
    box = (-half, half, mid_y - tall * 0.5, mid_y + tall * 0.5)
    pic, deep = view(head, art, box, PATCH)
    yy, xx = np.mgrid[0:PATCH[1], 0:PATCH[0]]
    X = box[1] - (xx + 0.5) / PATCH[0] * (box[1] - box[0])
    Y = box[3] - (yy + 0.5) / PATCH[1] * (box[3] - box[2])
    for side in "rl":
        up, low = np.array(marks["eye_%s_up" % side]), np.array(marks["eye_%s_low" % side])
        c = (up[0] + up[-1]) / 2
        a = abs(up[0, 0] - up[-1, 0]) / 2
        tilt = (up[-1, 1] - up[0, 1]) / (up[-1, 0] - up[0, 0])
        flat = lambda q: np.c_[q[:, 0], q[:, 1] - (q[:, 0] - c[0]) * tilt]
        ku, kl = lid_curve(flat(up), c, a), lid_curve(flat(low), c, a)
        iris = np.array(marks["iris_" + side])
        r = float(np.linalg.norm(iris[1:] - iris[0], axis=1).mean())
        s = (X - c[0]) / a
        y = Y - c[1] - (X - c[0]) * tilt
        bell = np.clip(1 - s ** 2, 0, 1)
        U, L = bell * (ku[0] + ku[1] * s + ku[2] * s * s), bell * (kl[0] + kl[1] * s + kl[2] * s * s)
        inside = (np.abs(s) < 0.93) & (y < U - 0.0006) & (y > L + 0.0004)
        d = np.hypot(X - iris[0, 0], Y - iris[0, 1]) / r
        ring, white = inside & (d > 0.5) & (d < 0.88), inside & (d > 1.2)
        tone = lambda m, q: np.percentile(pic[m], q, axis=0) if m.sum() > 12 else np.array((0.4, 0.36, 0.34))
        out["eyes"].append({"middle": [*np.round(c, 5).tolist()], "half": round(a, 5), "tilt": round(float(tilt), 4),
            "up": np.round(ku, 6).tolist(), "low": np.round(kl, 6).tolist(), "iris": [*np.round(iris[0], 5).tolist(), round(r, 5)],
            "iris_colour": [round(float(v), 3) for v in tone(ring, 55)], "white": [round(float(v), 3) for v in tone(white, 70)]})
        print("  eye %s: %.1f mm wide, %.1f mm open, iris %.1f mm %s, white %s" % (side, a * 2000, (ku[0] - kl[0]) * 1000, r * 1000, out["eyes"][-1]["iris_colour"], out["eyes"][-1]["white"]))
    Image.fromarray((np.clip(pic, 0, 1) * 255).round().astype(np.uint8)).save(MODELS / "chars" / (kind + "_eyes.png"))
    out["patch"] = [round((-box[1]) / FRAME + 0.5, 6), round((middle - box[3]) / FRAME + 0.5, 6), round((box[1] - box[0]) / FRAME, 6), round((box[3] - box[2]) / FRAME, 6)]
    out["middle"], out["frame"] = middle, FRAME
    out["colour"], out["white"] = KINDS[kind]["iris"], max((e["white"] for e in out["eyes"]), key=sum)
    for e in out["eyes"]:
        e.pop("iris_colour", None), e.pop("white")
    return out


# ------------------------------------------------------------------ the mouth

def part_lips(head, line):
    """Cut the skin along his lips. The points of the cut exist twice; returns those of the lower one."""
    lip = lambda x: np.interp(x, line[:, 0], line[:, 1])
    lo, hi = line[0, 0], line[-1, 0]
    f = head.P[:, 1] - lip(head.P[:, 0])
    f = np.where(np.abs(f) < 1e-5, 1e-5, f)
    front = head.P[:, 2] < head.P[np.abs(f) < 0.01][:, 2].min() + 0.03
    keep, made, lower, cuts = [], [], [], 0
    sides = {}
    for n, t in enumerate(head.tris):
        s = f[t] > 0
        if s.all() or not s.any() or not front[t].all():
            keep.append(t)
            continue
        k = int(np.where(s == (s.sum() == 1))[0][0])  # the one alone on its side
        a, b, c = t[k], t[(k + 1) % 3], t[(k + 2) % 3]
        tb, tc = f[a] / (f[a] - f[b]), f[a] / (f[a] - f[c])
        xb, xc = head.P[a, 0] + (head.P[b, 0] - head.P[a, 0]) * tb, head.P[a, 0] + (head.P[c, 0] - head.P[a, 0]) * tc
        if min(xb, xc) < lo or max(xb, xc) > hi or abs(f[[a, b, c]]).max() > 0.03:
            keep.append(t)
            continue
        made.append((a, b, c, tb, tc, bool(s[k])))
        cuts += 1
    pair_a, pair_b, share, tag = [], [], [], []

    def point(a, b, t, up):
        key = (a, b, up)
        if key not in sides:
            sides[key] = len(pair_a)
            pair_a.append(a), pair_b.append(b), share.append(t), tag.append(up)
        return sides[key]

    new = []
    base = len(head.P)
    for a, b, c, tb, tc, up in made:
        pb, pc = base + point(a, b, tb, up), base + point(a, c, tc, up)
        qb, qc = base + point(a, b, tb, not up), base + point(a, c, tc, not up)
        new += [(a, pb, pc), (qb, b, c), (qb, c, qc)]
    head.grow(np.array(pair_a), np.array(pair_b), np.array(share))
    head.tris = np.array(keep + new)
    tag = np.array(tag)
    print("  lips: %d triangles cut" % cuts)
    return base + np.where(~tag)[0], base + np.where(tag)[0]


def jaw_share(head, line, lower, upper, hinge, chin, corner_y):
    """How far each point follows the jaw."""
    lip = lambda x: np.interp(x, line[:, 0], line[:, 1])
    P = head.P
    x, y, z = P.T
    lo, hi = line[0, 0], line[-1, 0]
    mouth_z = float(np.interp(0, [0], [P[upper][:, 2].min()]))
    # below a line from the hinge to the corners of the mouth, and in front of the throat
    corner = np.array((mouth_z + 0.012, corner_y))
    along = corner - np.array((hinge[2], hinge[1]))
    along /= np.linalg.norm(along)
    under = -((y - hinge[1]) * -along[0] + (z - hinge[2]) * along[1]) * -1
    under = (hinge[1] + (z - hinge[2]) / (corner[0] - hinge[2]) * (corner_y - hinge[1])) - y
    w = smoothstep(-0.004, 0.022, under)
    w *= smoothstep(hinge[2] + 0.004, hinge[2] - 0.028, z)
    # the throat stays: under the chin it fades out
    w *= smoothstep(chin - 0.012, chin + 0.004, y - np.clip(z - mouth_z - 0.022, 0, 1) * 0.35)
    between = (x > lo) & (x < hi) & (z < mouth_z + 0.03)
    side = np.minimum(np.hypot(x - lo, y - lip(lo)), np.hypot(x - hi, y - lip(hi)))
    full = 0.3 + 0.7 * smoothstep(0.0, 0.0075, side)
    d = y - lip(x)
    w = np.where(between & (d < 0), np.maximum(w, full), w)
    w = np.where(between & (d >= 0), np.minimum(w, 0.3 * smoothstep(0.012, 0.0, side)), w)
    w[lower], w[upper] = full[lower], (0.3 * smoothstep(0.012, 0.0, side))[upper]
    # soften, but not across the cut
    e = np.concatenate([head.tris[:, [0, 1]], head.tris[:, [1, 2]], head.tris[:, [2, 0]]])
    _u, first, inv = np.unique(np.c_[P.round(6), np.isin(np.arange(len(P)), lower)], axis=0, return_index=True, return_inverse=True)
    inv = inv.ravel()
    v = np.zeros(len(first))
    n = np.zeros(len(first))
    np.add.at(v, inv, w)
    np.add.at(n, inv, 1)
    v /= n
    e = inv[e]
    hold = np.zeros(len(first), bool)
    hold[inv[lower]] = hold[inv[upper]] = True
    for _ in range(8):
        s, c = v.copy(), np.ones(len(v))
        for a, b in ((0, 1), (1, 0)):
            np.add.at(s, e[:, a], v[e[:, b]])
            np.add.at(c, e[:, a], 1)
        v = np.where(hold, v, s / c)
    return v[inv]


def inside(glb, head, line, lower, upper, share, names, mesh):
    """What an open mouth shows: a dark hollow sewn to the lips, two rows of teeth and a tongue."""
    lip = lambda x: np.interp(x, line[:, 0], line[:, 1])
    parts = {"mouth_dark": ([], [], []), "mouth_teeth": ([], [], []), "mouth_tongue": ([], [], [])}

    def edge(ids):
        ids = ids[np.argsort(head.P[ids, 0])]
        return np.c_[head.P[ids], share[ids]]

    U, L = edge(upper), edge(lower)
    ends = U[[0, -1]]
    L = np.r_[ends[:1], L[(L[:, 0] > ends[0, 0]) & (L[:, 0] < ends[1, 0])], ends[1:]]
    follow = lambda E, x, k: np.interp(x, E[:, 0], E[:, k])

    def sheet(name, rows, low):
        v, f, w = parts[name]
        at, c = len(v), len(rows[0])
        for r, l in zip(rows, low):
            v.extend(r)
            w.extend(l if isinstance(l, (list, np.ndarray)) else [l] * c)
        for i in range(len(rows) - 1):
            for k in range(c - 1):
                f.append((at + i * c + k, at + (i + 1) * c + k, at + i * c + k + 1))
                f.append((at + i * c + k + 1, at + (i + 1) * c + k, at + (i + 1) * c + k + 1))

    xs = np.linspace(ends[0, 0], ends[1, 0], 31)
    half = (ends[1, 0] - ends[0, 0]) / 2
    mid = (ends[1, 0] + ends[0, 0]) / 2
    s = (xs - mid) / half
    front = np.array([min(follow(U, a, 2), follow(L, a, 2)) for a in xs])
    front = np.convolve(np.pad(front, 2, mode="edge"), np.ones(5) / 5, "valid")
    bow = np.sqrt(np.clip(1 - s ** 2, 0, 1))
    calm = 0.3 + 0.7 * smoothstep(1.0, 0.45, np.abs(s))
    rows, low = [], []
    for deep, up, l in ((None, "U", 0.0), (0.0045, 0.0045, 0.0), (0.014, 0.0125, 0.0), (0.032, 0.014, 0.1), (0.044, 0.0, 0.5), (0.032, -0.013, 0.9), (0.0135, -0.0125, 1.0), (0.0045, -0.0025, 1.0), (None, "L", 1.0)):
        if deep is None:
            E = U if up == "U" else L
            rows.append([(a, follow(E, a, 1), follow(E, a, 2)) for a in xs])
            low.append([float(follow(E, a, 3)) for a in xs])
        else:
            rows.append([(mid + (a - mid) * (1.0 + 0.10 * (1 - b)), float(lip(a)) + up * (0.5 + 0.5 * b), z + deep * (0.45 + 0.55 * b)) for a, b, z in zip(xs, bow, front)])
            low.append([float(l * k + 0.3 * (1 - bow[i]) * (1 - l)) for i, k in enumerate(calm)])
    sheet("mouth_dark", rows, low)
    # teeth: each a little pillow, the middle ones wide, on an arch
    wide = {0.0: (4.3, 3.4, 3.9, 3.3), 1.0: (2.7, 2.9, 2.6)}
    even = np.polynomial.Polynomial.fit(xs - mid, front, 2)  # the lips are uneven, a row of teeth is not
    for top, bottom, deep, l in ((0.0085, -0.0050, 0.0050, 0.0), (0.0022, -0.0042, 0.0108, 1.0)):
        cuts = np.cumsum([0] + list(wide[l])) * 1e-3
        cuts = np.r_[-cuts[:0:-1], cuts] + mid
        t = np.concatenate([np.linspace(a, b, 7)[:-1] for a, b in zip(cuts, cuts[1:])] + [cuts[-1:]])
        cell = np.concatenate([np.sin(np.linspace(0, math.pi, 7))[:-1] for _ in cuts[1:]] + [[0.0]])
        arch = even(np.clip(t - mid, -half, half)) + deep + ((t - mid) / 0.016) ** 2 * 0.0045
        rows = []
        for h, tip in ((top, 0.0), (top * 0.55 + bottom * 0.45, 0.35), (top * 0.12 + bottom * 0.88, 0.85), (bottom, 1.0)):
            if l == 1.0:
                tip = 1 - tip
            rows.append([(a, float(lip(mid)) + h * (1.0 if l == 0.0 else 1 - 0.45 * min(1.0, abs(a - mid) / 0.012) ** 2) + 0.0007 * (1 - c ** 0.5) * tip * (1 if l == 0.0 else -1), z - 0.0013 * c ** 0.6 + 0.0014 * (tip > 0.95)) for a, c, z in zip(t, cell, arch)])
        sheet("mouth_teeth", rows, [l] * 4)
    t = np.linspace(-1, 1, 11)
    rows = [[(mid + a * 0.0125 * w_, float(lip(mid)) - 0.0065 + 0.0035 * (1 - a * a) * h - 0.001 * abs(a), float(front.min()) + z) for a in t] for z, w_, h in ((0.0125, 0.55, 0.2), (0.0145, 0.9, 1.0), (0.022, 1.0, 1.5), (0.034, 1.0, 1.2))]
    sheet("mouth_tongue", rows, [1.0] * 4)
    looks = {"mouth_dark": ((0.012, 0.003, 0.003), 0.9), "mouth_teeth": ((0.58, 0.53, 0.45), 0.3), "mouth_tongue": ((0.30, 0.09, 0.08), 0.42)}
    for name, (v, f, w) in parts.items():
        v, f, w = np.array(v), np.array(f), np.array(w)
        n = np.zeros_like(v)
        face = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
        for k in range(3):
            np.add.at(n, f[:, k], face)
        n = unit(n)
        if (n[:, 2].mean() > 0) != (name == "mouth_dark"):  # teeth face us, the hollow does too, from behind
            n, f = -n, f[:, ::-1]
        if name == "mouth_teeth":  # small and shiny: lit as one arch with a hint of each tooth, or every one has its own colour
            n = unit(n * 0.3 + unit(np.c_[(v[:, 0] - mid) / 0.03, np.zeros(len(v)), -np.ones(len(v))]))
        glb.doc["materials"].append({"name": name, "doubleSided": True, "pbrMetallicRoughness": {"baseColorFactor": [*looks[name][0], 1.0], "roughnessFactor": looks[name][1], "metallicFactor": 0.0}})
        W = np.zeros((len(v), len(names)))
        W[:, names.index("jaw")], W[:, names.index("head")] = w, 1 - w
        prim = {"attributes": {}, "material": len(glb.doc["materials"]) - 1}
        part = Head.__new__(Head)
        part.glb, part.prim, part.tris = glb, prim, f
        part.data = {"POSITION": v, "NORMAL": n, "JOINTS_0": None, "WEIGHTS_0": None}
        part.kind = {"POSITION": (5126, "VEC3"), "NORMAL": (5126, "VEC3"), "JOINTS_0": (5121, "VEC4"), "WEIGHTS_0": (5126, "VEC4")}
        part.pack(W)
        part.dark = name == "mouth_dark"
        mesh["primitives"].append(prim)
        yield part


# ------------------------------------------------------------------ bones

def add_bone(glb, name, at, parent="head"):
    """A bone whose rest is only a place, turned as the model is. Returns its joint number."""
    d = glb.doc
    skin = d["skins"][0]
    names = [d["nodes"][n]["name"] for n in skin["joints"]]
    bind = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    world = np.eye(4)
    world[:3, 3] = at
    local = bind[names.index(parent)] @ world
    m = local[:3, :3]
    size = np.linalg.norm(m, axis=0)
    m = m / size
    w = math.sqrt(max(0.0, 1 + m[0, 0] + m[1, 1] + m[2, 2])) / 2
    if w > 0.05:
        q = [(m[2, 1] - m[1, 2]) / (4 * w), (m[0, 2] - m[2, 0]) / (4 * w), (m[1, 0] - m[0, 1]) / (4 * w), w]
    else:  # turned right round: the largest axis first
        i = int(np.argmax(np.diag(m)))
        j, k = (i + 1) % 3, (i + 2) % 3
        r = math.sqrt(1 + m[i, i] - m[j, j] - m[k, k])
        q = [0.0] * 4
        q[i], q[j], q[k], q[3] = r / 2, (m[j, i] + m[i, j]) / (2 * r), (m[k, i] + m[i, k]) / (2 * r), (m[k, j] - m[j, k]) / (2 * r)
    d["nodes"].append({"name": name, "translation": local[:3, 3].tolist(), "rotation": [float(v) for v in q]})
    node = len(d["nodes"]) - 1
    d["nodes"][skin["joints"][names.index(parent)]].setdefault("children", []).append(node)
    skin["joints"].append(node)
    bind = np.concatenate([bind, np.linalg.inv(world)[None]]).transpose(0, 2, 1).reshape(-1, 16)
    skin["inverseBindMatrices"] = glb.add(bind, 5126, "MAT4")
    return len(skin["joints"]) - 1


def fall(P, at, rx_out, rx_in, up, down, sign):
    """A soft oval round a point, 1 in the middle."""
    dx = (P[:, 0] - at[0]) * sign  # + outward
    dy = P[:, 1] - at[1]
    d = np.hypot(np.where(dx > 0, dx / rx_out, dx / rx_in), np.where(dy > 0, dy / up, dy / down))
    return smoothstep(1.0, 0.12, d)


def build(kind, src, dst):
    spec, marks = KINDS[kind], json.loads((HERE / "faces.json").read_text())[kind]
    glb = Glb(src)
    d = glb.doc
    if "brow.L" in [n.get("name") for n in d["nodes"]]:
        sys.exit("%s has a face already: start from the model without one" % src)
    mesh = next(m for m in d["meshes"] if any(d["materials"][p["material"]]["name"] == spec["skin"] for p in m["primitives"]))
    prim = next(p for p in mesh["primitives"] if d["materials"][p["material"]]["name"] == spec["skin"])
    head = Head(glb, prim)
    art = picture(glb, prim)
    look = eyes(kind, head, art, marks, spec["middle"])
    front = lambda x, y: float(head.P[np.argsort(np.hypot(head.P[:, 0] - x, head.P[:, 1] - y) + (head.P[:, 2] > -0.03) * 9)[:4], 2].mean())

    # the front view of the face, as a second UV; what does not face forward is put out of its reach
    def frame(P, N):
        behind = (P[:, 2] > -0.02) | (N[:, 2] > 0.35)
        return np.c_[0.5 - P[:, 0] / FRAME, 0.5 - (P[:, 1] - spec["middle"]) / FRAME + 1.5 * behind]

    parts = [head]
    line = np.array(sorted(marks["lips"]))
    if spec["hinge"]:
        add_bone(glb, "jaw", spec["hinge"])
        names = [d["nodes"][n]["name"] for n in d["skins"][0]["joints"]]
        lower, upper = part_lips(head, line)
        share = jaw_share(head, line, lower, upper, spec["hinge"], marks["chin"][0][1], float(np.mean([p[1] for p in marks["mouth"]])))
        W = head.dense(len(names))
        # the mouth and all round it turns with the skull alone
        skull = np.maximum(share, smoothstep(marks["chin"][0][1] + 0.01, marks["chin"][0][1] + 0.03, head.P[:, 1]) * smoothstep(-0.03, -0.06, head.P[:, 2]))
        h = names.index("head")
        own = W[:, h].copy()
        other = 1 - own
        W *= (1 - skull)[:, None]
        W[:, h] = own + other * skull
        W[:, names.index("jaw")] = W[:, h] * share
        W[:, h] *= 1 - share
        head.pack(W)
        print("  jaw: %d points follow it" % (share > 0.02).sum())
        parts += list(inside(glb, head, line, lower, upper, share, names, mesh))
    for other in d["meshes"]:
        for p in other["primitives"]:
            if kind == "boss" and d["materials"][p["material"]]["name"] == "mouth_dark":
                part = Head(glb, p)
                part.dark = True
                parts.append(part)

    # brows and corners of the mouth: each takes a share of whatever moved the point before
    spots = {}
    for side, sign in (("L", -1.0), ("R", 1.0)):
        brow = np.array(marks["brow_" + side.lower()]).mean(axis=0)
        x = marks["mouth"][0 if side == "R" else 1]
        spots["brow." + side] = (brow, sign)
        spots["mouth." + side] = (np.array(x), sign)
    for name, (at, _s) in spots.items():
        add_bone(glb, name, (at[0], at[1], front(*at)))
    names = [d["nodes"][n]["name"] for n in d["skins"][0]["joints"]]
    lid = {s: max(p[1] for p in marks["eye_%s_up" % s.lower()]) for s in "LR"}
    for part in parts:
        if part is not head and not getattr(part, "dark", False):
            part.write()
            continue
        P = part.P
        W = part.dense(len(names))
        ahead = smoothstep(-0.02, -0.055, P[:, 2])
        for name, (at, sign) in spots.items():
            if name.startswith("brow"):
                if part is not head:
                    continue
                k = fall(P, at, 0.034, 0.034, 0.034, max(at[1] - lid[name[-1]] + 0.002, 0.008), sign)
            else:
                k = fall(P, at, 0.030, 0.019, 0.026, 0.024, sign) * 0.8
                if part is not head:  # deep inside nothing smiles
                    lips_z = np.interp(P[:, 0], *zip(*sorted((v[0], v[2]) for v in head.P[np.abs(head.P[:, 1] - np.interp(head.P[:, 0], line[:, 0], line[:, 1])) < 0.0015] if line[0, 0] - 0.004 < v[0] < line[-1, 0] + 0.004 and v[2] < -0.05)))
                    k = k * smoothstep(0.012, 0.0, P[:, 2] - lips_z)
            k = k * ahead
            W *= (1 - k)[:, None]
            W[:, names.index(name)] += k
        part.pack(W)
        if part is not head:
            part.write()
    P, N = head.P, head.data["NORMAL"]
    head.data["TEXCOORD_1"] = frame(P, N)
    head.kind["TEXCOORD_1"] = (5126, "VEC2")
    # every triangle the eyelids can reach becomes a surface of its own
    reach = np.zeros(len(P), bool)
    for e in look["eyes"]:
        reach |= (np.abs(P[:, 0] - e["middle"][0]) < e["half"] + 0.007) & (P[:, 1] > e["middle"][1] - 0.012) & (P[:, 1] < e["middle"][1] + 0.019)
    reach &= head.data["TEXCOORD_1"][:, 1] < 1.2
    mine = reach[head.tris].any(1)
    m = json.loads(json.dumps(d["materials"][prim["material"]]))
    m["name"] = "face_eyes"
    d["materials"].append(m)
    extra = {"attributes": {}, "material": len(d["materials"]) - 1}
    mesh["primitives"].append(head.write(extra, head.tris[mine]))
    head.write(prim, head.tris[~mine])
    print("  eyes: %d triangles of their own" % mine.sum())
    glb.compact()
    glb.save(dst)
    path = MODELS / "chars/faces.json"
    book = json.loads(path.read_text()) if path.exists() else {}
    book[kind] = look
    path.write_text(json.dumps(book, separators=(",", ":"), sort_keys=True).replace('},"', '},\n"') + "\n")
    print("  wrote %s, %.2f MB" % (dst, Path(dst).stat().st_size / 1e6))


def blink(kind, rings=None):
    """Writes the opening of both eyes into the alpha of <kind>_zones.png, and the colour of his lids into fit.json."""
    from PIL import Image
    rings = rings or json.loads((HERE / "faces.json").read_text()).get("blink", {}).get(kind)
    if not rings:
        print("  %s: no eyes on record" % kind)
        return
    glb = Glb(MODELS / (kind + ".glb"))
    prim = next(p for m in glb.doc["meshes"] for p in m["primitives"] if glb.doc["materials"][p["material"]]["name"] == kind)
    head = Head(glb, prim)
    art = picture(glb, prim)
    path = MODELS / "chars" / (kind + "_zones.png")
    zones = np.array(Image.open(path).convert("RGBA"))
    zones[:, :, 3] = 255
    h, w = zones.shape[:2]
    P, U = head.P, head.data["TEXCOORD_0"] * (w, h) - 0.5
    lids, count = [], 0
    for ring in rings:
        ring = np.array(ring)
        lo, hi = ring.min(0), ring.max(0)
        c = P[head.tris]
        near = (c[:, :, 0].max(1) > lo[0]) & (c[:, :, 0].min(1) < hi[0]) & (c[:, :, 1].max(1) > lo[1]) & (c[:, :, 1].min(1) < hi[1]) & (head.data["NORMAL"][head.tris][:, :, 2].mean(1) < -0.1) & (c[:, :, 2].max(1) < -0.02)
        for t in head.tris[near]:
            q = U[t]
            x0, y0 = np.floor(q.min(0)).astype(int) - 1
            x1, y1 = np.ceil(q.max(0)).astype(int) + 1
            e0, e1 = q[1] - q[0], q[2] - q[0]
            det = e0[0] * e1[1] - e0[1] * e1[0]
            if abs(det) < 1e-9 or max(x1 - x0, y1 - y0) > 300:
                continue
            yy, xx = np.mgrid[max(y0, 0):min(y1 + 1, h), max(x0, 0):min(x1 + 1, w)]
            b = ((xx - q[0, 0]) * e1[1] - (yy - q[0, 1]) * e1[0]) / det
            k = ((yy - q[0, 1]) * e0[0] - (xx - q[0, 0]) * e0[1]) / det
            on = (b > -0.05) & (k > -0.05) & (b + k < 1.05)
            p = P[t[0], :2] + b[on][:, None] * (P[t[1], :2] - P[t[0], :2]) + k[on][:, None] * (P[t[2], :2] - P[t[0], :2])
            # the outline crossed by the upright through each texel
            top, bottom = np.full(len(p), -9.0), np.full(len(p), 9.0)
            for a_, b_ in zip(ring, np.roll(ring, -1, axis=0)):
                if a_[0] == b_[0]:
                    continue
                s = (p[:, 0] - a_[0]) / (b_[0] - a_[0])
                y = a_[1] + (b_[1] - a_[1]) * s
                ok = (s >= 0) & (s <= 1)
                top, bottom = np.where(ok, np.maximum(top, y), top), np.where(ok, np.minimum(bottom, y), bottom)
            grow = 0.0012
            inside = (p[:, 1] < top + grow) & (p[:, 1] > bottom - grow) & (top > bottom)
            height = np.clip((p[:, 1] - bottom) / np.maximum(top - bottom, 1e-5), 0, 1)
            r_, c_ = yy[on][inside], xx[on][inside]
            zones[r_, c_, 3] = np.round(height[inside] * 204).astype(np.uint8)
            count += int(inside.sum())
        # his lid: the skin just over the eye
        over = (np.abs(P[:, 0] - ring[:, 0].mean()) < 0.008) & (P[:, 1] > hi[1] + 0.001) & (P[:, 1] < hi[1] + 0.007) & (P[:, 2] < -0.02)
        px = np.clip((head.data["TEXCOORD_0"][over] * (art.shape[1], art.shape[0])).astype(int), 0, np.array((art.shape[1], art.shape[0])) - 1)
        if len(px):
            lids.append(np.median(art[px[:, 1], px[:, 0]], axis=0))
    Image.fromarray(zones).save(path)
    book = json.loads((MODELS / "chars/fit.json").read_text())
    tone = np.mean(lids, axis=0) if lids else np.array((0.4, 0.3, 0.25))
    book[kind]["lid"] = [round(float(v), 3) for v in tone]
    (MODELS / "chars/fit.json").write_text(json.dumps(book, sort_keys=True))
    print("  %s: %d texels of eyes, lids %s" % (kind, count, book[kind]["lid"]))


if __name__ == "__main__" and sys.argv[1:2] == ["--blink"]:
    if sys.argv[3:4] and sys.argv[3].endswith(".json"):  # straight from a build: rings in metres
        blink(sys.argv[2], json.loads(Path(sys.argv[3]).read_text()))
    else:
        for one in sys.argv[2:]:
            blink(one)
elif __name__ == "__main__":
    a = sys.argv[1:]
    build(a[0], a[1] if len(a) > 1 else MODELS / (a[0] + ".glb"), a[2] if len(a) > 2 else MODELS / (a[0] + ".glb"))
