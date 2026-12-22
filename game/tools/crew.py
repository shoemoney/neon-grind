#!/usr/bin/env python3
"""Make the finished sculpts combinable, in place and as often as you like: tools/crew.py

A Razorback is a body of one sculpt with the head of another (player/crew.gd says which). For that this tool
- cuts the head off every sculpt in CUT, gives it a neck that goes down into any collar, and puts them all into
  chars/heads.glb, on the three bones a head hangs on
- marks every vertex of the bodies: vertex colour R how far down the arm it lies (0 no arm, 1 the fingers), G 1 on the head
  that comes off, B how far down the leg, A its depth; second UV its place from the front, in metres. Sleeves,
  gloves, stripes, camouflage and prints are painted by player/character.gdshader from these.
- writes chars/crew.json: where each head sits, and what colour its skin has
- writes chars/grain.png (weave and pores, as relief) and chars/boar.png (the crew's sign)
Nothing here needs Blender."""
import io
import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hero_hands import Glb  # noqa: E402

HERE = Path(__file__).resolve().parent
MODELS = HERE.parent / "assets/models"
CHARS = MODELS / "chars"

# line: above it a point belongs to the head, as (depth, height) from the head joint, front to back;
# chin: height of the chin; down, radius: how far the skin of the neck goes along with the head
CUT = {
    "brawler": ([(-.06, -.135), (0, -.10), (.1, -.035)], -.105, .15, .085),
    "thug": ([(-.08, -.118), (0, -.09), (.1, -.035)], -.11, .15, .075),
    "gunner": ([(-.08, -.10), (0, -.075), (.05, -.06), (.1, -.05)], -.09, .12, .07),
    "rider": ([(-.1, -.032), (0, -.035), (.1, -.03)], -.025, .09, .07),
    "brute": ([(-.22, -.10), (-.12, -.08), (-.05, .0), (0, .03), (.12, .07)], -.09, .05, .09),
    "ped": ([(-.1, -.06), (0, -.06), (.08, -.02)], -.055, .12, .065),
    "ped2": ([(-.15, -.09), (-.05, -.075), (.02, -.045), (.1, .0)], -.085, .09, .08),
    "ped3": ([(-.08, -.083), (0, -.06), (.1, -.035)], -.077, .12, .07),
    "ped4": ([(-.08, -.05), (.0, -.05), (.1, -.03)], -.045, .12, .065),
    "ped5": ([(-.08, -.105), (0, -.08), (.1, -.035)], -.085, .12, .08),
    "ped7": ([(-.08, -.105), (0, -.085), (.1, -.1)], -.09, .11, .065),
    "ped8": ([(-.08, -.065), (.0, -.08), (.1, -.08)], -.06, .12, .065),
    "ped9": ([(-.08, -.09), (0, -.06), (.1, -.022)], -.075, .10, .07),
    "ped13": ([(-.08, -.122), (0, -.09), (.1, -.045)], -.095, .12, .09),
}
LONG = {"gunner": .50, "ped7": .14}  # hair behind the shoulders goes with the head
MASKED = ("ped2", "ped9", "brute")  # their hats and masks count as cloth and belong to the head all the same
# the crew's boar in the gang tag, in its texels
TAG = HERE.parent / "assets/tex/ads/tag_rival.png"


def smoothstep(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


class Body:
    def __init__(self, kind):
        self.kind, self.glb = kind, Glb(MODELS / f"{kind}.glb")
        g, d = self.glb, self.glb.doc
        self.prim = d["meshes"][0]["primitives"][0]
        at = self.prim["attributes"]
        self.P, self.N, self.UV = (g.get(at[k]).astype(float) for k in ("POSITION", "NORMAL", "TEXCOORD_0"))
        skin = d["skins"][0]
        self.names = [d["nodes"][n]["name"] for n in skin["joints"]]
        self.J = {n: np.linalg.inv(b)[:3, 3] for n, b in zip(self.names, g.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float))}
        W, J = g.get(at["WEIGHTS_0"]).astype(float), g.get(at["JOINTS_0"]).astype(int)
        W /= W.sum(1, keepdims=True)
        self.W = np.zeros((len(self.P), len(self.names)))
        for k in range(4):
            np.add.at(self.W, (np.arange(len(W)), J[:, k]), W[:, k])
        self.T = g.get(self.prim["indices"]).reshape(-1, 3).astype(int)
        self.zone = self.at(np.asarray(Image.open(CHARS / f"{kind}_zones.png").convert("RGB"), np.float32) / 255.0)
        self.colour = self.at(self.picture()) ** 2.2
        self.skin = self.zone[:, 0] > 0.5
        self.hair = (self.zone[:, 1] > 0.5) & (self.zone[:, 2] > 0.5)
        self.cloth = (self.zone[:, 1] > 0.5) & (self.zone[:, 2] < 0.5)

    def picture(self):
        d = self.glb.doc
        t = d["textures"][d["materials"][self.prim["material"]]["pbrMetallicRoughness"]["baseColorTexture"]["index"]]
        i = d["images"][t.get("source", t.get("extensions", {}).get("EXT_texture_webp", {}).get("source"))]
        v = d["bufferViews"][i["bufferView"]]
        at = v.get("byteOffset", 0)
        return np.asarray(Image.open(io.BytesIO(bytes(self.glb.bin[at:at + v["byteLength"]]))).convert("RGB").resize((1024, 1536)), np.float32) / 255.0

    def at(self, picture):
        h, w = picture.shape[:2]
        return picture[np.clip((self.UV[:, 1] * h).astype(int), 0, h - 1), np.clip((self.UV[:, 0] * w).astype(int), 0, w - 1)]

    def weight(self, *starts):
        return self.W[:, [i for i, n in enumerate(self.names) if n.startswith(starts)]].sum(1)

    def big_pieces(self, mask):
        weld = np.unique(self.P.round(4), axis=0, return_inverse=True)[1].ravel()
        T, label = weld[self.T[mask]], np.arange(weld.max() + 1)
        while True:
            new = label.copy()
            np.minimum.at(new, T.ravel(), np.repeat(label[T].min(1), 3))
            new = new[new]
            if (new == label).all():
                break
            label = new
        piece = label[T[:, 0]]
        names, count = np.unique(piece, return_counts=True)
        out = np.zeros(len(mask), bool)
        out[np.where(mask)[0][np.isin(piece, names[count > max(40, 0.01 * mask.sum())])]] = True
        return out

    def head(self, neck):
        line, _chin, down, radius = CUT[self.kind]
        line, h, n = np.array(line), self.J["head"], self.J["neck"]
        y, z = self.P[:, 1] - h[1], self.P[:, 2] - h[2]
        edge = np.interp(z, line[:, 0], line[:, 1])
        limbs = self.weight("upper", "fore", "hand", "curl", "spin", "hips")
        mask = (y > edge) & (limbs < 0.2)
        if self.kind not in MASKED:
            mask &= ~(self.cloth & (y < edge + (0.1 if neck and self.kind != "thug" else 0.05)) & ((np.abs(self.P[:, 0]) > 0.05) | (z > -0.06) | (self.kind != "thug")))
        if not neck:  # nothing of the old beard may stay under the new chin
            mask |= ~self.cloth & (y > edge - 0.04) & (limbs < 0.2) & (np.hypot(self.P[:, 0], z) < 0.155)
            if self.kind == "brawler":
                mask |= (y > -0.175) & (np.abs(self.P[:, 0]) < 0.07) & (z < -0.03)
        if self.kind in LONG:
            mask |= ~self.cloth & (y > -LONG[self.kind]) & (z > 0.035) & ~self.skin & (limbs < 0.35)
            mask |= self.hair & (y > -LONG[self.kind])
        if self.kind == "brute":  # not the wings of his collar
            mask &= np.abs(self.P[:, 0]) < 0.1
        if neck:
            axis = n[2] + (h[2] - n[2]) * np.clip((self.P[:, 1] - n[1]) / (h[1] - n[1]), -2, 1)
            mask |= self.skin & (y > edge - 0.03) & (limbs < 0.2) & (np.hypot(self.P[:, 0], z) < 0.125)
            mask |= self.skin & (y > -down) & (np.hypot(self.P[:, 0], self.P[:, 2] - axis) < radius + 0.01) & (y <= edge)
        return self.big_pieces(mask[self.T].sum(1) >= 2)

    def arm(self):
        """0 off the arms, then from just above 0 at the shoulder over 0.4 at the elbow and 0.8 at the wrist to 1."""
        on, out = self.weight("upper", "fore", "hand", "curl"), np.zeros(len(self.P))
        for side in "LR":
            a, b, c = (self.J[f"{n}.{side}"] for n in ("upper_arm", "forearm", "hand"))
            along = np.full(len(self.P), 0.0)
            for p, q, start in ((a, b, 0.0), (b, c, 0.4)):
                t = (self.P - p) @ (q - p) / ((q - p) @ (q - p))
                along = np.where(t > 0, start + 0.4 * np.clip(t, 0, 1.5 if start else 1.0), along)
            mine = np.sign(self.P[:, 0]) == np.sign(a[0])
            out = np.where(mine & (on > 0.35), np.clip(along, 0.01, 1.0), out)
        return out

    def leg(self):
        hip, foot = self.J["thigh.L"][1], self.J["foot.L"][1]
        return np.where(self.weight("thigh", "shin", "foot") > 0.5, np.clip((hip - self.P[:, 1]) / (hip - foot), 0.0, 1.0), 0.0)


def write_marks(glb, prim, colour, place):
    at = prim["attributes"]
    at["TEXCOORD_1"] = glb.add(place, 5126, "VEC2", 34962)
    at["COLOR_0"] = glb.add((np.clip(colour, 0, 1) * 255).round(), 5121, "VEC4", 34962)
    glb.doc["accessors"][at["COLOR_0"]]["normalized"] = True


def cut_heads(bodies):
    """One mesh per head, all on chest, neck and head."""
    out = Glb.__new__(Glb)
    joints = ["chest", "neck", "head"]
    out.bin = bytearray()
    out.doc = {"asset": {"version": "2.0"}, "scene": 0, "buffers": [{"byteLength": 0}], "bufferViews": [], "accessors": [], "materials": [], "meshes": [],
               "nodes": [{"name": "chest", "children": [1]}, {"name": "neck", "children": [2]}, {"name": "head"}, {"name": "rig", "children": [0]}],
               "scenes": [{"nodes": [3]}], "skins": []}
    out.doc["skins"].append({"joints": [0, 1, 2], "inverseBindMatrices": out.add(np.tile(np.eye(4).ravel(), (3, 1)), 5126, "MAT4")})
    for b in bodies:
        used, T = np.unique(b.T[b.head(True)], return_inverse=True)
        T = T.reshape(-1, 3)
        P, N, UV = b.P[used], b.N[used], b.UV[used]
        W = np.stack([b.weight("chest", "upper", "spine"), b.weight("neck"), b.weight("head", "swing")], 1)[used] + 1e-6
        # a neck of its own, from inside the jaw down into the collar
        chin, h, n = b.J["head"][1] + CUT[b.kind][1], b.J["head"], b.J["neck"]
        skin = np.where(b.skin & (b.P[:, 1] < chin + 0.03) & (b.P[:, 1] > chin - 0.12) & (b.weight("head", "neck") > 0.5))[0]
        if b.kind == "ped2":
            skin = np.where(b.cloth & (np.abs(b.P[:, 1] - chin - 0.03) < 0.02) & (b.weight("head") > 0.5) & (b.P[:, 2] < h[2]))[0]
        if len(skin) < 20:  # a scarf or a beard hides it: the skin of the face will do
            skin = np.where(b.skin & (b.weight("head") > 0.5) & (b.P[:, 2] < h[2]))[0]
        # of the colour of his face, not of the shadow painted under the jaw
        cheeks = np.where(b.skin & (b.weight("head") > 0.5) & (b.P[:, 2] < h[2] - 0.03) & (np.abs(b.P[:, 0]) < 0.07))[0]
        if len(cheeks) > 50 and b.kind != "ped2":
            skin = cheeks
        light = b.colour[skin].mean(1)
        tone = b.UV[skin[np.argsort(light)[int(len(skin) * 0.5)]]]
        # the ragged edge under the jaw goes back to the neck: that closes the underside of the chin
        weld = np.unique(P.round(4), axis=0, return_inverse=True)[1].ravel()
        E = np.sort(np.concatenate([weld[T[:, [0, 1]]], weld[T[:, [1, 2]]], weld[T[:, [2, 0]]]]), axis=1)
        pairs, count = np.unique(E, axis=0, return_counts=True)
        rim = np.isin(weld, pairs[count == 1]) & (P[:, 1] < chin + 0.03) & (P[:, 1] > chin - 0.13)
        shade = np.where(rim, 0.5, 0.0)
        back = np.c_[P[:, 0], P[:, 2] - (n[2] + (h[2] - n[2]) * np.clip((P[:, 1] - n[1]) / (h[1] - n[1]), 0.15, 1.2) - 0.004)]
        reach = np.linalg.norm(back, axis=1)
        k = np.where(rim & (reach < 0.15), CUT[b.kind][3] * 0.86 * 0.97 / np.maximum(reach, 1e-4), 1.0)
        k = np.minimum(k, 1.0)
        P[:, 0] -= back[:, 0] * (1 - k)
        P[:, 2] -= back[:, 1] * (1 - k)
        rings, sides, radius = 5, 20, CUT[b.kind][3] * 0.86
        first = len(P)
        for r in range(rings):
            y = chin + 0.035 - 0.031 * r
            t = np.clip((y - n[1]) / (h[1] - n[1]), 0.15, 1.2)
            turn = np.arange(sides) * 2 * np.pi / sides
            wide = radius * (1.0 + 0.10 * smoothstep(2.0, 4.0, r))
            P = np.r_[P, np.c_[np.cos(turn) * wide, np.full(sides, y), n[2] + (h[2] - n[2]) * t - 0.004 + np.sin(turn) * wide * 1.02]]
            N = np.r_[N, np.c_[np.cos(turn), np.zeros(sides), np.sin(turn)]]
            UV = np.r_[UV, np.tile(tone, (sides, 1))]
            low = smoothstep(1.5, 4.5, r)
            up = 1.0 - smoothstep(0.0, 2.5, r)
            W = np.r_[W, np.tile([low, (1 - low) * (1 - up) + 1e-6, up * (1 - low)], (sides, 1))]
        for r in range(rings - 1):
            for s in range(sides):
                a, c = first + r * sides + s, first + r * sides + (s + 1) % sides
                T = np.r_[T, [[a, c, a + sides], [c, c + sides, a + sides]]]
        W /= W.sum(1, keepdims=True)
        n_ = len(P)
        marks = np.zeros((n_, 4))
        marks[:first, 2] = shade
        marks[first:, 2] = np.repeat([0.5, 0.42, 0.32, 0.24, 0.18], sides)
        prim = {"attributes": {"POSITION": out.add(P, 5126, "VEC3", 34962), "NORMAL": out.add(N, 5126, "VEC3", 34962), "TEXCOORD_0": out.add(UV, 5126, "VEC2", 34962),
                               "JOINTS_0": out.add(np.tile([0, 1, 2, 0], (n_, 1)), 5121, "VEC4", 34962), "WEIGHTS_0": out.add(np.c_[W, np.zeros(n_)], 5126, "VEC4", 34962)},
                "material": len(out.doc["materials"])}
        a = out.doc["accessors"][prim["attributes"]["POSITION"]]
        a["min"], a["max"] = np.float32(P).min(0).tolist(), np.float32(P).max(0).tolist()
        write_marks(out, prim, marks, P[:, :2])
        prim["indices"] = out.add(T.reshape(-1, 1), 5125, "SCALAR", 34963)
        out.doc["materials"].append({"name": "head_" + b.kind, "doubleSided": True})
        out.doc["nodes"].append({"name": "head_" + b.kind, "mesh": len(out.doc["meshes"]), "skin": 0})
        out.doc["meshes"].append({"name": "head_" + b.kind, "primitives": [prim]})
        out.doc["nodes"][3]["children"].append(len(out.doc["nodes"]) - 1)
        print(f"  {b.kind}: head of {len(T)} triangles")
    out.save(CHARS / "heads.glb")


def face_front(b, chin):
    """How far forward the lower half of the face comes, 9 across (0.075 m to a side) by 7 up (chin to under the eyes):
    a mask lies on this."""
    grid = []
    on = (b.weight("head") > 0.4) & (b.P[:, 2] < b.J["head"][2] + 0.03)
    for y in np.linspace(chin - 0.004, chin + 0.095, 7):
        row = []
        for x in np.linspace(-0.075, 0.075, 9):
            near = on & (np.hypot(b.P[:, 0] - x, b.P[:, 1] - y) < 0.013)
            row.append(float(b.P[near, 2].min()) if near.any() else float("nan"))
        grid.append(row)
    g = np.array(grid)
    g = np.where(np.isnan(g), np.nanmax(g), g)
    g = np.minimum(g, g[:, ::-1])  # both sides alike
    for _ in range(2):  # a mask spans hollows
        p = np.pad(g, 1, mode="edge")
        g = np.minimum(g, (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:]) / 4)
    return np.round(g, 4).tolist()


def mend_zones(b):
    """Skin that rig_cast.py took for cloth (thug's jaw, brawler's neck) back to skin, or it would be dyed with the shirt."""
    where = {"thug": (0.07, -0.16, -0.045), "brawler": (0.14, -0.33, -0.02), "ped3": (0.06, -0.15, -0.02)}.get(b.kind)
    if where is None:
        return
    path = CHARS / f"{b.kind}_zones.png"
    zones = np.array(Image.open(path).convert("RGBA"))
    h_, w_ = zones.shape[:2]
    art = np.asarray(Image.fromarray((b.picture() * 255).astype(np.uint8)).resize((w_, h_)), np.float32) / 255.0
    lin = art ** 2.2
    flesh = (lin[..., 0] > 1.5 * lin[..., 1]) & (lin[..., 0] > 1.8 * lin[..., 2]) & (lin[..., 0] > 0.02)
    h = b.J["head"]
    ok = (np.abs(b.P[:, 0]) < where[0]) & (b.P[:, 1] > h[1] + where[1]) & (b.P[:, 1] < h[1] + 0.02) & (b.P[:, 2] < h[2] + where[2] + 0.05)
    done, core = np.zeros((h_, w_), bool), np.zeros((h_, w_), bool)
    n = b.J["neck"]
    axis = n[2] + (h[2] - n[2]) * np.clip((b.P[:, 1] - n[1]) / (h[1] - n[1]), -1, 1)
    neck = (np.hypot(b.P[:, 0], b.P[:, 2] - axis) < {"thug": 0.07, "brawler": 0.092, "ped3": 0.066}[b.kind]) | ((np.abs(b.P[:, 0]) < 0.06) & (b.P[:, 1] > h[1] - 0.14) & (b.P[:, 2] < h[2] - 0.03))
    neck &= b.P[:, 1] > h[1] - {"thug": 0.16, "brawler": 0.2, "ped3": 0.13}[b.kind]
    for t in b.T[ok[b.T].all(1)]:
        q = b.UV[t] * (w_, h_) - 0.5
        x0, y0 = np.floor(q.min(0)).astype(int) - 1
        x1, y1 = np.ceil(q.max(0)).astype(int) + 1
        e0, e1 = q[1] - q[0], q[2] - q[0]
        det = e0[0] * e1[1] - e0[1] * e1[0]
        if abs(det) < 1e-9 or max(x1 - x0, y1 - y0) > 200:
            continue
        yy, xx = np.mgrid[max(y0, 0):min(y1 + 1, h_), max(x0, 0):min(x1 + 1, w_)]
        u = ((xx - q[0, 0]) * e1[1] - (yy - q[0, 1]) * e1[0]) / det
        v = ((yy - q[0, 1]) * e0[0] - (xx - q[0, 0]) * e0[1]) / det
        on = (u > -0.1) & (v > -0.1) & (u + v < 1.1)
        done[yy[on], xx[on]] = True
        core[yy[on], xx[on]] |= neck[t].all()
    zones[done & flesh & (zones[..., 1] > 40)] = (255, 0, 0, 255)
    zones[core & ~flesh & (zones[..., 1] > 40) & (zones[..., 2] < 40)] = (0, 0, 0, 255)  # beard and shadow: nobody's dye
    Image.fromarray(zones).save(path)
    b.zone = b.at(zones[..., :3].astype(np.float32) / 255.0)
    b.skin, b.cloth = b.zone[:, 0] > 0.5, (b.zone[:, 1] > 0.5) & (b.zone[:, 2] < 0.5)
    print(f"  {b.kind}: {int((done & flesh).sum())} texels of skin")


def tone(b, mask):
    return [round(float(v), 4) for v in np.median(b.colour[mask], axis=0)] if mask.sum() > 50 else []


def grain(size=512):
    """R G relief of woven cloth, B A relief of skin: pores and the fine net of lines between them. Tiles."""
    rng = np.random.default_rng(7)
    y, x = np.mgrid[0:size, 0:size] / size
    warp = np.sin(x * 2 * np.pi * 64) * (np.sin(y * 2 * np.pi * 64) > 0) + np.sin(y * 2 * np.pi * 64) * (np.sin(x * 2 * np.pi * 64) > 0)

    def noise(cells):
        g = rng.random((cells, cells))
        f, i = np.modf(np.stack([y, x]) * cells)
        f, i = f * f * (3 - 2 * f), i.astype(int)
        q = lambda a, c: g[(i[0] + a) % cells, (i[1] + c) % cells]
        return (q(0, 0) * (1 - f[1]) + q(0, 1) * f[1]) * (1 - f[0]) + (q(1, 0) * (1 - f[1]) + q(1, 1) * f[1]) * f[0]

    cloth = warp * 0.5 + noise(128) * 0.9 + noise(24) * 1.6
    n = 44
    pts = rng.random((n, n, 2))
    near, next_ = np.full((size, size), 9.0), np.full((size, size), 9.0)
    cy, cx = (y * n).astype(int), (x * n).astype(int)
    for a in (-1, 0, 1):
        for c in (-1, 0, 1):
            p = pts[(cy + a) % n, (cx + c) % n]
            d = np.hypot(cx + c + p[..., 0] - x * n, cy + a + p[..., 1] - y * n)
            next_ = np.where(d < near, near, np.minimum(next_, d))
            near = np.minimum(near, d)
    skin = np.clip((next_ - near) * 2.0, 0, 1) * 0.8 - np.exp(-(near / 0.16) ** 2) * 1.4 + noise(16) * 1.2
    out = []
    for h, k in ((cloth, 1.0), (skin, 1.0)):
        out += [0.5 - (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * k, 0.5 - (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * k]
    Image.fromarray((np.clip(np.stack(out, 2), 0, 1) * 255).round().astype(np.uint8), "RGBA").save(CHARS / "grain.png")


def boar():
    outline = np.array(eval(re.search(r"^BOAR = (\(\(.*?\)\))$", (HERE / "rig.py").read_text(), re.M | re.S).group(1)), float)
    a = np.asarray(Image.open(TAG).convert("RGBA"), np.float32)[:310, :212] / 255.0
    yy, xx = np.mgrid[0:310, 0:212]
    inside = np.zeros(xx.shape, bool)
    for (x0, y0), (x1, y1) in zip(outline, np.roll(outline, -1, 0)):
        inside ^= ((y0 > yy) != (y1 > yy)) & (xx < (x1 - x0) * (yy - y0) / ((y1 - y0) or 1) + x0)
    ink = smoothstep(0.25, 0.6, a[..., 0]) * a[..., 3] * inside
    full = np.zeros((320, 224), np.float32)
    full[5:315, 6:218] = ink
    Image.fromarray((full * 255).astype(np.uint8)).resize((180, 256), Image.LANCZOS).save(CHARS / "boar.png")


def main():
    bodies = [Body(k) for k in CUT]
    facts = {}
    for b in bodies:
        mend_zones(b)
    cut_heads(bodies)
    for b in bodies:
        off, arm, leg = np.zeros(len(b.P)), b.arm(), b.leg()
        off[np.unique(b.T[b.head(False)])] = 1.0
        write_marks(b.glb, b.prim, np.c_[arm, off, leg, b.P[:, 2] + 0.5], b.P[:, :2])
        b.glb.compact()
        b.glb.save(MODELS / f"{b.kind}.glb")
        chin = b.J["head"][1] + CUT[b.kind][1]
        face = b.skin & (b.weight("head") > 0.5) & (b.P[:, 2] < b.J["head"][2]) & (np.abs(b.P[:, 0]) < 0.07)
        mid = np.abs(b.P[:, 0]) < 0.02
        lips = mid & (np.abs(b.P[:, 1] - chin - 0.045) < 0.012) & (b.weight("head") > 0.5)
        facts[b.kind] = {"chin": round(float(chin), 4), "depth": round(float(b.J["head"][2]), 4), "face": tone(b, face), "arms": tone(b, b.skin & (arm > 0.05) & (arm < 0.95)),
                         "mask": face_front(b, chin),
                         "mouth": round(float(b.P[lips, 2].min()), 4) if lips.any() else round(float(b.J["head"][2]) - 0.1, 4)}
        print(b.kind, facts[b.kind])
    (CHARS / "crew.json").write_text(json.dumps(facts, separators=(",", ":")) + "\n")
    grain()
    boar()


if __name__ == "__main__":
    main()
