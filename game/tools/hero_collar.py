"""Seat the hero's stand-up collar and tee neckline on his jacket, in place in hero.glb.

blender -b --factory-startup --python-exit-code 1 --python tools/hero_collar.py -- [in.glb] [out.glb]

soften() needs no Blender; tools/hero_garments.py runs it on the finished file.
Only the three collar surfaces are rebuilt, and the jacket's own torn stand collar is folded away inside
them. Head, body, textures and UVs stay byte for byte the same, so the maps from hero_detail.py still fit.
Run it after tools/rig.py -- hero. Model space here is glTF's: y up, he faces -z.
"""
import json
import os
import struct
import sys

import numpy as np

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AXIS_Z = 0.0191  # centre line of the neck
OPEN = np.radians(35.0)  # half of the opening at the throat
STEPS = 96
TYPES = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def smoothstep(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def smooth(v, passes):
    v = np.array(v, float)
    for _ in range(passes):
        p = np.r_[v[0], v, v[-1]]
        v = p[:-2] * 0.25 + p[1:-1] * 0.5 + p[2:] * 0.25
    return v


class Glb:
    def __init__(self, path):
        raw = open(path, "rb").read()
        n = struct.unpack("<I", raw[12:16])[0]
        self.doc = json.loads(raw[20:20 + n])
        self.bin = bytearray(raw[28 + n:])

    def get(self, index):
        a = self.doc["accessors"][index]
        v = self.doc["bufferViews"][a["bufferView"]]
        t, k = TYPES[a["componentType"]], WIDTH[a["type"]]
        return np.frombuffer(self.bin, t, a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k).copy()

    def set(self, index, data):
        a = self.doc["accessors"][index]
        v = self.doc["bufferViews"][a["bufferView"]]
        raw = data.astype(TYPES[a["componentType"]]).tobytes()
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        self.bin[at:at + len(raw)] = raw
        if "min" in a:
            a["min"], a["max"] = data.min(axis=0).tolist(), data.max(axis=0).tolist()

    def add(self, data, component, kind, target):
        while len(self.bin) % 4:
            self.bin.append(0)
        raw = data.astype(TYPES[component]).tobytes()
        self.doc["bufferViews"].append({"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(raw), "target": target})
        self.bin += raw
        acc = {"bufferView": len(self.doc["bufferViews"]) - 1, "componentType": component, "count": len(data), "type": kind}
        if kind == "VEC3":
            acc["min"], acc["max"] = np.asarray(data, np.float32).min(axis=0).tolist(), np.asarray(data, np.float32).max(axis=0).tolist()
        self.doc["accessors"].append(acc)
        return len(self.doc["accessors"]) - 1

    def save(self, path):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.doc["buffers"][0]["byteLength"] = len(self.bin)
        head = json.dumps(self.doc, separators=(",", ":")).encode()
        head += b" " * (-len(head) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(self.bin)))
            f.write(struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(self.bin), b"BIN\0") + self.bin)


def at(t, r, y):
    """Cylinder round the neck: t = 0 is the throat."""
    return np.stack((np.sin(t) * r, np.broadcast_to(y, np.shape(t)), AXIS_Z - np.cos(t) * r), axis=-1)


def grid(rows, closed_ends=False):
    """Triangles over rows of points (rows x columns x 3), facing away from the neck, with normals."""
    rows = np.array(rows)
    h, w = rows.shape[:2]
    i = np.arange((h - 1) * w).reshape(h - 1, w)[:, :-1].ravel()
    tri = np.concatenate((np.c_[i, i + 1, i + w + 1], np.c_[i, i + w + 1, i + w]))
    pts = rows.reshape(-1, 3)
    n = np.zeros_like(pts)
    f = np.cross(pts[tri[:, 1]] - pts[tri[:, 0]], pts[tri[:, 2]] - pts[tri[:, 0]])
    for k in range(3):
        np.add.at(n, tri[:, k], f)
    return pts, n / np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None], tri


def picture(g, name, rgb):
    """A PNG into the file, as a texture; its sampler repeats. Returns the texture's number."""
    import io

    from PIL import Image
    raw = io.BytesIO()
    Image.fromarray((np.clip(rgb, 0, 1) * 255).round().astype(np.uint8)).save(raw, "PNG", optimize=True)
    while len(g.bin) % 4:
        g.bin.append(0)
    g.doc["bufferViews"].append({"buffer": 0, "byteOffset": len(g.bin), "byteLength": len(raw.getvalue())})
    g.bin += raw.getvalue()
    g.doc["images"].append({"name": name, "mimeType": "image/png", "bufferView": len(g.doc["bufferViews"]) - 1})
    g.doc["textures"].append({"source": len(g.doc["images"]) - 1})
    return len(g.doc["textures"]) - 1


def bumps(height):
    """Normal map of a tiling height field given in texels."""
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5
    n = np.stack((-gx, gy, np.ones_like(height)), 2)
    return n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5


def cloth_pictures(g, materials):
    """Grain, stitching and a rubbed edge for the collar; fine ribs for the neck of the shirt."""
    rng = np.random.default_rng(7)
    h, w = 512, 256
    grain = rng.random((h // 4, w // 4))
    for axis in (0, 1):
        grain = (grain * 2 + np.roll(grain, 1, axis) + np.roll(grain, -1, axis)) / 4
    grain = np.kron(grain - grain.mean(), np.ones((4, 4)))
    for axis in (0, 1):
        grain = (grain * 2 + np.roll(grain, 2, axis) + np.roll(grain, -2, axis)) / 4
    v = np.linspace(0, 1, h)[:, None] * np.ones((1, w))
    u = np.linspace(0, 1, w, endpoint=False)[None, :] * np.ones((h, 1))
    colour = np.array((0.105, 0.108, 0.125)) * (1 + 0.6 * grain)[..., None]
    height = grain * 3.5
    for row in (0.12, 0.84):
        groove = np.exp(-((v - row) / 0.012) ** 2)
        dash = (np.abs(v - row) < 0.010) & (np.mod(u * 10, 1.0) < 0.68)
        colour[dash] = (0.36, 0.34, 0.31)
        height += dash * 2.0 - groove * 3.0
    rub = smoothstep(0.90, 0.99, v) * smoothstep(-0.03, 0.10, grain)
    colour = colour + (np.array((0.34, 0.33, 0.32)) - colour) * (0.6 * rub)[..., None]
    leather = materials["collar_leather"]
    leather["pbrMetallicRoughness"].update(baseColorFactor=[1.0, 1.0, 1.0, 1.0], roughnessFactor=0.55,
        baseColorTexture={"index": picture(g, "collar_colour", colour)})
    leather["normalTexture"] = {"index": picture(g, "collar_normal", bumps(height))}
    rib = np.ones((8, 1)) * np.cos(2 * np.pi * np.arange(32) / 32)[None, :]
    materials["collar_tee"]["normalTexture"] = {"index": picture(g, "collar_rib", bumps(rib * 3.0))}


def soften(g):
    """The collar as worn leather sits, not as a ring turned on a lathe: points folded open at the throat, a wavy edge
    that sags on one side and soft creases. Its skin weights stay as they are."""
    extras = g.doc["asset"].setdefault("extras", {})
    if extras.get("collar_soft"):
        return
    materials = {m["name"]: m for m in g.doc["materials"]}
    prims = {g.doc["materials"][p["material"]]["name"]: p for p in g.doc["meshes"][0]["primitives"]}
    whole = np.concatenate([g.get(prims[n]["attributes"]["POSITION"]) for n in ("collar_leather", "collar_glow")])

    def turn(p):
        return np.arctan2(p[:, 0], AXIS_Z - p[:, 2])

    bins = np.linspace(-np.pi, np.pi, 49)
    mid = (bins[1:] + bins[:-1]) * 0.5
    t = turn(whole)
    low, high = np.full(48, np.nan), np.full(48, np.nan)
    for i in range(48):
        y = whole[(t >= bins[i]) & (t < bins[i + 1]), 1]
        if len(y):
            low[i], high[i] = y.min(), y.max()
    have = ~np.isnan(low)
    low, high = smooth(np.interp(mid, mid[have], low[have]), 2), smooth(np.interp(mid, mid[have], high[have]), 2)

    def bend(p):
        t = turn(p)
        s = np.clip((p[:, 1] - np.interp(t, mid, low)) / np.maximum(np.interp(t, mid, high - low), 0.02), 0, 1)
        r = np.hypot(p[:, 0], p[:, 2] - AXIS_Z)
        point = np.exp(-((np.abs(t) - 0.70) / 0.34) ** 2) * s ** 1.5
        wave = 0.0055 * np.sin(t * 3 + 0.7) + 0.0028 * np.sin(t * 7 + 2.0)
        y = p[:, 1] + s * wave - 0.024 * point - 0.010 * s * np.maximum(0, np.sin(t)) * (1 - point)
        r = r + 0.024 * point + 0.0045 * s * np.sin(t * 5 + 2.0) + 0.0028 * np.sin(s * 4 * np.pi + t * 3) * 4 * s * (1 - s)
        return np.stack((np.sin(t) * r, y, AXIS_Z - np.cos(t) * r), 1), s, t

    for name in ("collar_leather", "collar_glow", "collar_tee"):
        attr = prims[name]["attributes"]
        p = g.get(attr["POSITION"]).astype(float)
        index = g.get(prims[name]["indices"]).reshape(-1, 3)
        moved, s, t = bend(p) if name != "collar_tee" else (p, np.zeros(len(p)), turn(p))

        def faces(v):
            f = np.cross(v[index[:, 1]] - v[index[:, 0]], v[index[:, 2]] - v[index[:, 0]])
            n = np.zeros_like(v)
            for k in range(3):
                np.add.at(n, index[:, k], f)
            return n / (np.linalg.norm(n, axis=1)[:, None] + 1e-12)

        nrm = g.get(attr["NORMAL"]) + faces(moved) - faces(p)
        nrm /= np.linalg.norm(nrm, axis=1)[:, None] + 1e-9
        attr["POSITION"] = g.add(moved.astype(np.float32), 5126, "VEC3", 34962)
        g.doc["accessors"][attr["POSITION"]].update(min=moved.min(0).tolist(), max=moved.max(0).tolist())
        attr["NORMAL"] = g.add(nrm.astype(np.float32), 5126, "VEC3", 34962)
        arc = t * 0.09
        if name == "collar_leather":
            uv = np.stack((arc / 0.07, s), 1)
        else:
            uv = np.stack((t * 0.065 / 0.0042, p[:, 1] / 0.02), 1)
        attr["TEXCOORD_0"] = g.add(uv.astype(np.float32), 5126, "VEC2", 34962)
    cloth_pictures(g, materials)
    extras["collar_soft"] = 1


def build(path, out):
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree

    g = Glb(path)
    prims = {g.doc["materials"][p["material"]]["name"]: p for p in g.doc["meshes"][0]["primitives"]}
    if g.doc["accessors"][prims["collar_leather"]["indices"]]["count"] > 3000:
        print("already seated: run tools/rig.py -- hero first to start over")
        return
    body = prims["hero"]["attributes"]
    co = g.get(body["POSITION"]).astype(float)
    faces = g.get(prims["hero"]["indices"]).reshape(-1, 3)
    bvh = BVHTree.FromPolygons([Vector(p) for p in co], [tuple(int(i) for i in f) for f in faces])

    def jacket_radius(t, y):
        d = Vector((np.sin(t), 0.0, -np.cos(t)))
        hit = bvh.ray_cast(Vector((0.0, y, AXIS_Z)) + d * 0.5, -d, 0.5)
        return 0.5 - hit[3] if hit[0] is not None else 0.0

    # where the shirt-front of the jacket turns into its stand: the seam the collar grows out of
    ts = np.linspace(OPEN, 2 * np.pi - OPEN, STEPS + 1)
    levels = np.arange(1.440, 1.5455, 0.001)
    profile = np.array([[jacket_radius(t, y) for y in levels] for t in ts])
    seam_r = 0.099 + 0.004 * np.abs(np.sin(ts))
    seam_y = []
    for row, r in zip(profile, seam_r):
        over = np.where(row >= r)[0]
        seam_y.append(levels[over[-1]] if len(over) else levels[0])
    true_y = np.array(seam_y)
    seam_y = smooth(seam_y, 14)
    seam_y = (seam_y + seam_y[::-1]) * 0.5
    print("seam height: throat %.3f, side %.3f, nape %.3f" % (seam_y[0], seam_y[STEPS // 4], seam_y[STEPS // 2]))

    back = (1.0 - np.cos(ts)) * 0.5
    top_r = np.hypot(np.sin(ts) * 0.108, np.cos(ts) * 0.104)
    top_y = 1.525 + (1.606 - 1.525) * back ** 0.6
    outer, rows = [], 13
    for k in range(rows):
        s = k / (rows - 1.0)
        # out of the jacket, a soft turn upward, then the old flare to the old edge
        r = (1 - s) ** 2 * (seam_r + 0.001) + 2 * s * (1 - s) * 0.094 + s * s * top_r
        y = (1 - s) ** 2 * (seam_y - 0.0045) + 2 * s * (1 - s) * (seam_y + 0.014) + s * s * top_y
        outer.append(at(ts, r, y))
    outer = np.array(outer)
    # never inside the jacket once it has left it
    for k in range(2, rows - 3):
        for c in range(STEPS + 1):
            want = jacket_radius(ts[c], float(outer[k, c, 1])) + 0.003
            have = np.hypot(outer[k, c, 0], outer[k, c, 2] - AXIS_Z)
            if have < want < 0.125:
                outer[k, c] = at(ts[c], want, outer[k, c, 1])
    for _ in range(3):
        outer[1:-1, 1:-1] = outer[1:-1, 1:-1] * 0.5 + (outer[1:-1, :-2] + outer[1:-1, 2:]) * 0.25
    # a sewn welt lies on the jacket all along the seam: tailors hide the join the same way
    line = at(ts, seam_r + 0.001, smooth(true_y, 5) + 0.0005)
    ahead_ = np.gradient(line, axis=0)
    ahead_ /= np.linalg.norm(ahead_, axis=1)[:, None]
    out_ = np.cross((0.0, 1.0, 0.0), ahead_)
    out_ /= np.linalg.norm(out_, axis=1)[:, None]
    over_ = np.cross(ahead_, out_)
    fade = np.minimum(1.0, 0.35 + np.minimum(np.arange(STEPS + 1), np.arange(STEPS + 1)[::-1]) / 3.0)[:, None]
    welt = [line + (out_ * np.cos(a) + over_ * np.sin(a)) * 0.0048 * fade for a in np.linspace(2 * np.pi, 0, 13)]
    edge = [outer[-1], at(ts, top_r + 0.003, top_y + 0.006), at(ts, top_r - 0.0035, top_y + 0.0062), at(ts, top_r - 0.007, top_y - 0.001)]
    inner = [edge[-1]]
    for s in (0.25, 0.5, 0.75, 1.0):
        r = (top_r - 0.007) * (1 - s) + 0.078 * s
        inner.append(at(ts, r, (top_y - 0.001) * (1 - s) + (seam_y + 0.016) * s))
    inner += [at(ts, 0.062, seam_y + 0.012), at(ts, 0.05, seam_y + 0.004)]

    # close the two ends at the throat: outer wall to inner wall
    ends = []
    for c in (0, STEPS):
        a = outer[:, c]
        ring = np.array(inner)[::-1][2:, c]
        s = np.linspace(0, 1, len(a))
        b = np.stack([np.interp(s, np.linspace(0, 1, len(ring)), ring[:, i]) for i in range(3)], axis=1)
        pair = (a, b) if c else (b, a)
        ends.append(np.stack(pair, axis=1))  # len x 2 x 3

    # the tee: a ribbed crew neck, then cloth that meets the printed front and hides under the jacket
    tt = np.linspace(-np.pi, np.pi, STEPS * 2 + 1)
    ahead = np.cos(tt)
    tee = [at(tt, 0.055, 1.503), at(tt, 0.0575, 1.517), at(tt, 0.063, 1.5235), at(tt, 0.070, 1.5215), at(tt, 0.0745, 1.514), at(tt, 0.0765, 1.506)]
    for y, off, base in ((1.494, 0.0, 0.080), (1.482, 0.002, 0.0), (1.472, 0.0028, 0.0), (1.463, 0.0028, 0.0), (1.459, 0.0022, 0.0), (1.457, -0.004, 0.0)):
        r = []
        for t in tt:
            under = min(0.072, 0.074)
            if abs(t) > np.radians(80):
                r.append(under)
                continue
            shirt = jacket_radius(t, min(y, 1.4695)) if abs(np.sin(t) * 0.09) < 0.056 else 0.0
            hidden = max(0.06, jacket_radius(t, y) - 0.012)
            r.append(min(base, 0.2) if base and shirt else (shirt + off if shirt else min(hidden, 0.085)))
        tee.append(at(tt, smooth(r, 2), y))

    def write(name, parts):
        pts, nrm, tri, n = [], [], [], 0
        for rows_ in parts:
            p, m, f = grid(rows_)
            pts.append(p)
            nrm.append(m)
            tri.append(f + n)
            n += len(p)
        pts, nrm, tri = np.concatenate(pts), np.concatenate(nrm), np.concatenate(tri)
        prim = prims[name]
        attr = prim["attributes"]
        joints, weights = np.zeros((n, 4), int), np.zeros((n, 4))
        joints[:, 0], weights[:, 0] = chest, 1.0
        attr["POSITION"] = g.add(pts, 5126, "VEC3", 34962)
        attr["NORMAL"] = g.add(nrm, 5126, "VEC3", 34962)
        attr["TEXCOORD_0"] = g.add(np.c_[np.arctan2(pts[:, 0], -pts[:, 2]), pts[:, 1] * 8.0], 5126, "VEC2", 34962)
        attr["JOINTS_0"] = g.add(joints, 5121, "VEC4", 34962)
        attr["WEIGHTS_0"] = g.add(weights, 5126, "VEC4", 34962)
        prim["indices"] = g.add(tri.ravel(), 5123, "SCALAR", 34963)
        print("  %s: %d triangles" % (name, len(tri)))

    skin = g.doc["skins"][0]["joints"]
    chest = next(i for i, node in enumerate(skin) if g.doc["nodes"][node]["name"] == "chest")
    write("collar_leather", [outer, inner, ends[0], ends[1], welt])
    write("collar_glow", [edge])
    write("collar_tee", [tee])

    # fold the torn stand of the jacket away between the two walls
    t = np.mod(np.arctan2(co[:, 0], AXIS_Z - co[:, 2]), 2 * np.pi)
    r = np.hypot(co[:, 0], co[:, 2] - AXIS_Z)
    level, wall = np.interp(t, ts, seam_y), np.interp(t, ts, seam_r)
    around = (co[:, 1] > 1.44) & (r < 0.13)
    torn = around & (co[:, 1] > level + 0.004) & (r < wall + 0.012)
    co[torn, 1] = level[torn] + 0.002 * (1.0 - np.exp(-(co[torn, 1] - level[torn] - 0.004) / 0.01))
    keep = 0.066 + (0.086 - 0.066) * np.clip((r[torn] - 0.066) / (wall[torn] + 0.012 - 0.066), 0, 1)
    scale = np.minimum(1.0, keep / np.maximum(r[torn], 1e-6))
    co[torn, 0] *= scale
    co[torn, 2] = AXIS_Z + (co[torn, 2] - AXIS_Z) * scale
    g.set(body["POSITION"], co)

    # the cloth the collar is sewn to moves with it, or a raised arm pushes the jacket through
    joints, weights = g.get(body["JOINTS_0"]), g.get(body["WEIGHTS_0"]).astype(float)
    stiff = smoothstep(0.2, 0.12, r) * smoothstep(1.3, 1.46, co[:, 1])
    ids = np.where(stiff > 0.001)[0]
    dense = np.zeros((len(ids), len(skin)))
    for k in range(4):
        np.add.at(dense, (np.arange(len(ids)), joints[ids, k]), weights[ids, k])
    dense *= (1.0 - stiff[ids])[:, None]
    dense[:, chest] += stiff[ids]
    order = np.argsort(-dense, axis=1)[:, :4]
    best = np.take_along_axis(dense, order, axis=1)
    joints[ids], weights[ids] = order, best / best.sum(axis=1)[:, None]
    g.set(body["JOINTS_0"], joints)
    g.set(body["WEIGHTS_0"], weights)
    print("  folded %d torn vertices, stiffened %d" % (torn.sum(), len(ids)))
    soften(g)
    g.save(out)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    hero = os.path.join(GAME, "assets", "models", "hero.glb")
    build(args[0] if args else hero, args[1] if len(args) > 1 else hero)
