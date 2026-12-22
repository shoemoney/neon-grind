#!/usr/bin/env python3
"""Give the hero ten real fingers, in place in hero.glb: two bones each, and the weights to go with them.

tools/hero_hands.py [in.glb] [out.glb]      Run once, after tools/hero_collar.py.
No vertex moves and no texture changes: skin weights of the hands, 20 joints with their bind matrices, and
five finger nails for the right hand (the left is chrome), tinted from the skin beside them.
Bones: hand_<index|middle|ring|pinky|thumb>_<a|b>.<L|R>. Local +X bends a finger into the palm."""
import json
import struct
import sys
from collections import Counter
from pathlib import Path

import numpy as np

HERO = Path(__file__).resolve().parent.parent / "assets/models/hero.glb"
TYPES = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
FINGERS = ("index", "middle", "ring", "pinky")


def smoothstep(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


class Glb:
    def __init__(self, path):
        raw = Path(path).read_bytes()
        n = struct.unpack("<I", raw[12:16])[0]
        self.doc, self.bin = json.loads(raw[20:20 + n]), bytearray(raw[28 + n:])

    def get(self, index):
        a = self.doc["accessors"][index]
        v = self.doc["bufferViews"][a["bufferView"]]
        t, k = TYPES[a["componentType"]], WIDTH[a["type"]]
        return np.frombuffer(self.bin, t, a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k).copy()

    def add(self, data, component, kind, target=None):
        while len(self.bin) % 4:
            self.bin.append(0)
        raw = np.asarray(data).astype(TYPES[component]).tobytes()
        view = {"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(raw)}
        if target:
            view["target"] = target
        self.doc["bufferViews"].append(view)
        self.bin += raw
        self.doc["accessors"].append({"bufferView": len(self.doc["bufferViews"]) - 1, "componentType": component, "count": len(data), "type": kind})
        return len(self.doc["accessors"]) - 1

    def compact(self):
        """Drop the data nothing points at any more."""
        d = self.doc
        used = {p["indices"] for m in d["meshes"] for p in m["primitives"]} | {a for m in d["meshes"] for p in m["primitives"] for a in p["attributes"].values()}
        used |= {s["inverseBindMatrices"] for s in d["skins"]}
        keep = {d["accessors"][a]["bufferView"] for a in used} | {i["bufferView"] for i in d["images"]}
        a_new = {a: n for n, a in enumerate(sorted(used))}
        v_new = {v: n for n, v in enumerate(sorted(keep))}
        data, views = bytearray(), []
        for v in sorted(keep):
            view = dict(d["bufferViews"][v])
            at = view.get("byteOffset", 0)
            data += b"\0" * (-len(data) % 4)
            view["byteOffset"] = len(data)
            data += self.bin[at:at + view["byteLength"]]
            views.append(view)
        d["accessors"] = [dict(d["accessors"][a], bufferView=v_new[d["accessors"][a]["bufferView"]]) for a in sorted(used)]
        for m in d["meshes"]:
            for p in m["primitives"]:
                p["indices"] = a_new[p["indices"]]
                p["attributes"] = {k: a_new[a] for k, a in p["attributes"].items()}
        for s in d["skins"]:
            s["inverseBindMatrices"] = a_new[s["inverseBindMatrices"]]
        for i in d["images"]:
            i["bufferView"] = v_new[i["bufferView"]]
        d["bufferViews"], self.bin = views, data

    def save(self, path):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.doc["buffers"][0]["byteLength"] = len(self.bin)
        text = json.dumps(self.doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(self.bin)))
            f.write(struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(self.bin), b"BIN\0") + self.bin)


def hands(glb, which="LR"):
    """Per side: the hand's bind matrix, its vertices, and each finger as (root, knuckle, tip, radius) in the
    hand bone's space, with the direction of the palm."""
    prim = glb.doc["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    P, J, W = glb.get(at["POSITION"]).astype(float), glb.get(at["JOINTS_0"]), glb.get(at["WEIGHTS_0"])
    tris = glb.get(prim["indices"]).reshape(-1, 3)
    skin = glb.doc["skins"][0]
    names = [glb.doc["nodes"][n]["name"] for n in skin["joints"]]
    binds = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    weld = np.unique(P.round(5), axis=0, return_inverse=True)[1].ravel()
    out = {}
    for side in which:
        k = names.index("hand." + side)
        mine = [i for i, n in enumerate(names) if n == "hand." + side or (n.startswith("hand_") and n.endswith(side))]
        held = (W * np.isin(J, mine)).sum(1)
        local = (np.c_[P, np.ones(len(P))] @ binds[k].T)[:, :3]
        on = held > 0.5

        def pieces(ok):
            parent = {}

            def find(a):
                while parent.setdefault(a, a) != a:
                    parent[a] = parent[parent[a]]
                    a = parent[a]
                return a
            for t in tris[ok[tris].all(1)]:
                a, b, c = (find(int(weld[v])) for v in t)
                parent[a] = b
                parent[find(b)] = find(c)
            root = np.array([find(int(weld[v])) if ok[v] else -1 for v in range(len(P))])
            return [np.where(root == r)[0] for r, n in Counter(root[ok]).most_common() if n > 60]

        sx = 1.0 if side == "L" else -1.0
        row = np.array((0.68 * sx, 0.0, 0.73))  # across the knuckles, toward the thumb
        palm = np.array((0.73 * sx, 0.0, -0.68))
        tips = sorted(pieces(on & (local[:, 1] > 0.158))[:4], key=lambda v: -(local[v].mean(0) @ row))
        assert len(tips) == 4, "fingers of hand %s not found" % side
        fingers = {}
        for name, v in zip(FINGERS, tips):
            q = local[v]
            mid = q.mean(0)
            axis = np.linalg.eigh(np.cov((q - mid).T))[1][:, 2]
            axis *= np.sign(axis[1])
            # a short stub gives a shaky direction: lean it on the hand's own
            axis = axis * 0.6 + np.array((mid[0] * 0.5, mid[1], mid[2] * 0.5)) / np.linalg.norm(mid) * 0.4
            axis /= np.linalg.norm(axis)
            tip = mid + axis * ((q - mid) @ axis).max()
            root = mid + axis * ((0.108 - mid[1]) / axis[1])
            off = (q - mid) - np.outer((q - mid) @ axis, axis)
            fingers[name] = (root, root + (tip - root) * 0.47, tip, float(np.percentile(np.linalg.norm(off, axis=1), 80)), axis)
        thumb = np.where(on & (local @ row > 0.058) & (local[:, 1] < 0.125))[0]
        q = local[thumb]
        far = q[q @ row > np.percentile(q @ row, 85)].mean(0)
        root = q[q[:, 1] < np.percentile(q[:, 1], 25)].mean(0) * 0.6 + np.array((0.0, 0.03, 0.0)) * 0.4
        axis = (far - root) / np.linalg.norm(far - root)
        tip = root + axis * ((q - root) @ axis).max()
        fingers["thumb"] = (root, root + (tip - root) * 0.55, tip, 0.011, axis)
        out[side] = {"bone": k, "bind": binds[k], "on": np.where(on)[0], "local": local, "held": held, "fingers": fingers, "palm": palm, "row": row}
    return out


def weigh(hand):
    """Share of every hand vertex per finger and joint: {name: (a, b)} arrays over hand["on"]."""
    q = hand["local"][hand["on"]]
    names = list(hand["fingers"])
    dist, along = [], []
    for n in names:
        root, _k, tip, r, axis = hand["fingers"][n]
        t = (q - root) @ axis
        off = np.linalg.norm(q - root - np.outer(np.clip(t, 0.0, np.linalg.norm(tip - root)), axis), axis=1)
        dist.append(off - (0.002 if n == "thumb" else 0.0))
        along.append(t)
    dist = np.array(dist)
    near = np.exp(-((dist - dist.min(0)) / 0.0038) ** 2)
    near /= near.sum(0)
    out = {}
    for i, n in enumerate(names):
        root, knuckle, tip, r, axis = hand["fingers"][n]
        reach = 0.014 if n != "thumb" else 0.018
        a = smoothstep(-0.008, reach, along[i]) * near[i]
        if n == "thumb":
            a = a * smoothstep(0.034, 0.022, dist[i])
        b = smoothstep(-0.008, 0.008, (q - knuckle) @ axis)
        out[n] = (a * (1 - b), a * b)
    if "tris" in hand:  # spread every bend over a centimetre of skin, so knuckles round instead of folding
        t = hand["tris"]
        used, at = np.unique(t, return_inverse=True)
        e = at.reshape(-1, 3)
        e = np.unique(np.sort(np.r_[e[:, :2], e[:, 1:], e[:, ::2]], axis=1), axis=0)
        degree = np.bincount(e.ravel(), minlength=len(used)) + 1.0
        # points split by a texture seam share the weights of their twin
        twin = np.unique(hand["local"].round(6), axis=0, return_inverse=True)[1].ravel()
        slot = np.zeros(twin.max() + 1, int)
        slot[twin[used]] = np.arange(len(used))
        for n in names:
            soft = []
            for v in out[n]:
                v = v[used]
                for _ in range(9):
                    v = (v + np.bincount(e[:, 0], v[e[:, 1]], len(used)) + np.bincount(e[:, 1], v[e[:, 0]], len(used))) / degree
                soft.append(v[slot[twin]])
            out[n] = tuple(soft)
    return out


def nails(glb, hand, joint_of):
    """Five thin plates on the backs of the finger tips, laid on the real surface."""
    prim = glb.doc["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    P = hand["local"]
    tris = glb.get(prim["indices"]).reshape(-1, 3)
    mine = np.zeros(len(P), bool)
    mine[hand["on"]] = True
    T = P[tris[mine[tris].all(1)]]
    UV = glb.get(at["TEXCOORD_0"])
    pos, nor, idx, joints, uvs = [], [], [], [], []
    back = -hand["palm"]
    for name, (root, knuckle, tip, radius, axis) in hand["fingers"].items():
        d = back if name != "thumb" else back * 0.45 + hand["row"] * 0.9
        d = d - axis * (d @ axis)
        d /= np.linalg.norm(d)
        across = np.cross(axis, d)
        long = np.linalg.norm(tip - root)
        size = {"thumb": 1.2, "pinky": 0.82}.get(name, 1.0)
        rows, cols = 7, 9
        grid = np.full((rows, cols, 3), np.nan)
        for i in range(rows):
            v = i / (rows - 1) * 2 - 1
            t = long - 0.0085 * size + v * 0.0062 * size
            for k in range(cols):
                u = k / (cols - 1) * 2 - 1
                # rounded at the root and the free edge
                w = (1 - abs(v) ** 4 * 0.55) ** 0.5
                a = u * w * 0.86
                o = root + axis * (t if v < 0.99 else t) + axis * (-(u * u) * 0.0012 * size * np.sign(v))
                ray = d * np.cos(a) + across * np.sin(a)
                e1, e2 = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]
                h = np.cross(ray, e2)
                det = (e1 * h).sum(1)
                with np.errstate(divide="ignore", invalid="ignore"):
                    f = 1 / det
                    s_ = o - T[:, 0]
                    bu = f * (s_ * h).sum(1)
                    q = np.cross(s_, e1)
                    bv = f * (q @ ray)
                    far = f * (e2 * q).sum(1)
                ok = (bu >= -1e-4) & (bv >= -1e-4) & (bu + bv <= 1.0002) & (far > 0.002) & (far < 0.02)
                if ok.any():
                    grid[i, k] = o + ray * far[ok].min()
        if np.isnan(grid[1:-1]).any():
            print("  no nail on the", name)
            continue
        for i, k in np.argwhere(np.isnan(grid[..., 0])):
            grid[i, k] = grid[1 if i == 0 else -2, k]
        for _ in range(2):  # a nail is smooth whatever is below it
            pad = np.pad(grid, ((1, 1), (1, 1), (0, 0)), mode="edge")
            grid = grid * 0.5 + (pad[:-2, 1:-1] + pad[2:, 1:-1] + pad[1:-1, :-2] + pad[1:-1, 2:]) * 0.125
        n = np.cross(np.gradient(grid, axis=0), np.gradient(grid, axis=1))
        n /= np.linalg.norm(n, axis=2, keepdims=True)
        n *= np.sign((n @ d).mean())
        rim = np.zeros((rows, cols))
        rim[1:-1, 1:-1] = 1
        lift = grid + n * (rim * 0.00055 - (1 - rim) * 0.0004)[..., None]
        lift[-1] += axis * 0.0009 * size + n[-1] * 0.0006  # the free edge stands clear
        base = sum(len(p) for p in pos)
        world = np.linalg.inv(hand["bind"])
        pos.append((np.c_[lift.reshape(-1, 3), np.ones(rows * cols)] @ world.T)[:, :3])
        nw = n.reshape(-1, 3) @ np.linalg.inv(world[:3, :3])
        nor.append(nw / np.linalg.norm(nw, axis=1, keepdims=True))
        joints.append(np.full(rows * cols, joint_of[name]))
        near = ((P[hand["on"]][:, None] - grid.reshape(-1, 3)[::5][None]) ** 2).sum(2).argmin(0)
        uvs.append(UV[hand["on"]][near])
        for i in range(rows - 1):
            for k in range(cols - 1):
                a, b, c, e = (base + i * cols + k, base + i * cols + k + 1, base + (i + 1) * cols + k + 1, base + (i + 1) * cols + k)
                idx += [a, b, c, a, c, e]
    pos, nor, joints = np.concatenate(pos), np.concatenate(nor), np.concatenate(joints)
    idx = np.array(idx).reshape(-1, 3)
    face = np.cross(pos[idx[:, 1]] - pos[idx[:, 0]], pos[idx[:, 2]] - pos[idx[:, 0]])
    turn = (face * nor[idx[:, 0]]).sum(1) < 0
    idx[turn] = idx[turn][:, ::-1]
    # the colour of the skin around them, a touch lighter
    import io
    from PIL import Image
    doc = glb.doc
    tex = doc["textures"][doc["materials"][prim["material"]]["pbrMetallicRoughness"]["baseColorTexture"]["index"]]
    image = doc["images"][tex.get("extensions", {}).get("EXT_texture_webp", tex)["source"]]
    v = doc["bufferViews"][image["bufferView"]]
    art = np.asarray(Image.open(io.BytesIO(bytes(glb.bin[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]))).convert("RGB")).astype(float) / 255
    uv = np.concatenate(uvs)
    tone = np.median(art[(uv[:, 1] * art.shape[0]).astype(int) % art.shape[0], (uv[:, 0] * art.shape[1]).astype(int) % art.shape[1]], axis=0) ** 2.2
    print("  nails: %d faces, skin beside them %s" % (len(idx), tone.round(3)))
    doc["materials"].append({"name": "hero_nail", "doubleSided": True, "pbrMetallicRoughness": {"baseColorFactor": [*np.clip(tone * 1.18 + 0.02, 0, 1).round(4).tolist(), 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.32}})
    J, W = np.zeros((len(pos), 4), int), np.zeros((len(pos), 4))
    J[:, 0], W[:, 0] = joints, 1.0
    where = glb.add(pos, 5126, "VEC3", 34962)
    doc["accessors"][where]["min"], doc["accessors"][where]["max"] = np.float32(pos).min(0).tolist(), np.float32(pos).max(0).tolist()
    doc["meshes"][0]["primitives"].append({"attributes": {"POSITION": where, "NORMAL": glb.add(nor, 5126, "VEC3", 34962), "TEXCOORD_0": glb.add(np.zeros((len(pos), 2)), 5126, "VEC2", 34962),
        "JOINTS_0": glb.add(J, 5121, "VEC4", 34962), "WEIGHTS_0": glb.add(W, 5126, "VEC4", 34962)}, "indices": glb.add(idx.reshape(-1, 1), 5123, "SCALAR", 34963), "material": len(doc["materials"]) - 1})


def main(src, dst, right=None):
    """`right` is a hand of its own mesh from hero_palm.py: {local, fingers, row, palm, prim}."""
    glb = Glb(src) if not isinstance(src, Glb) else src
    if any(n.get("name", "").startswith("hand_") for n in glb.doc["nodes"]):
        sys.exit("this file already has fingers: start again from the one before")
    doc = glb.doc
    skin = doc["skins"][0]
    binds = list(glb.get(skin["inverseBindMatrices"]))
    first = len(skin["joints"])
    sides = hands(glb, "L" if right else "LR")
    if right:
        sides["R"] = right
    prims = {side: hand.get("prim", 0) for side, hand in sides.items()}
    was, sheets = {}, {}
    for k in set(prims.values()):
        at = doc["meshes"][0]["primitives"][k]["attributes"]
        was[k] = glb.get(at["JOINTS_0"]).astype(int), glb.get(at["WEIGHTS_0"]).astype(float)
        sheets[k] = np.zeros((len(was[k][0]), first + 20))
        np.add.at(sheets[k], (np.arange(len(was[k][0]))[:, None], was[k][0]), was[k][1])
    joint = first
    ends = {}
    for side, hand in sides.items():
        sheet = sheets[prims[side]]
        share = weigh(hand)
        parent_node = skin["joints"][hand["bone"]]
        own = sheet[hand["on"], hand["bone"]].copy()
        for name, (root, knuckle, tip, _r, axis) in hand["fingers"].items():
            toward = hand["palm"] if name != "thumb" else hand["palm"] * 0.55 - hand["row"] * 0.85
            if "tris" in hand:  # every finger of a fist points at the root of the thumb
                toward = toward + hand["row"] * {"index": -0.1, "ring": 0.25, "pinky": 0.5}.get(name, 0.0)
            x = np.cross(axis, toward)
            x /= np.linalg.norm(x)
            basis = np.stack([x, axis, np.cross(x, axis)], axis=1)
            up = np.eye(4)
            node = parent_node
            for part, at_ in (("a", root), ("b", knuckle)):
                here = np.eye(4)
                here[:3, :3], here[:3, 3] = basis, at_
                rest = np.linalg.inv(up) @ here
                doc["nodes"].append({"name": "hand_%s_%s.%s" % (name, part, side), "matrix": rest.T.ravel().round(7).tolist()})
                fresh = len(doc["nodes"]) - 1
                doc["nodes"][node].setdefault("children", []).append(fresh)
                skin["joints"].append(fresh)
                binds.append((np.linalg.inv(here) @ hand["bind"]).T.ravel())
                amount = share[name][0 if part == "a" else 1] * own
                sheet[hand["on"], joint] += amount
                sheet[hand["on"], hand["bone"]] -= amount
                ends[side, name] = joint
                joint += 1
                node, up = fresh, here
        print(side, {n: "%.0f mm" % (np.linalg.norm(f[2] - f[0]) * 1000) for n, f in hand["fingers"].items()})
    changed = 0
    for k, sheet in sheets.items():
        sheet = np.clip(sheet, 0, None)
        top = np.argsort(-sheet, axis=1)[:, :4]
        w = np.take_along_axis(sheet, top, axis=1)
        w /= w.sum(1, keepdims=True)
        top[w <= 0] = 0
        # vertices that belong to no hand keep their weights to the bit
        J, W = was[k]
        for side, hand in sides.items():
            if prims[side] == k:
                J[hand["on"]], W[hand["on"]] = top[hand["on"]], w[hand["on"]]
                changed += len(hand["on"])
        at = doc["meshes"][0]["primitives"][k]["attributes"]
        at["JOINTS_0"] = glb.add(J, 5121, "VEC4", 34962)
        at["WEIGHTS_0"] = glb.add(W, 5126, "VEC4", 34962)
    skin["inverseBindMatrices"] = glb.add(np.array(binds), 5126, "MAT4")
    if not right:
        nails(glb, sides["R"], {n: ends["R", n] for n in sides["R"]["fingers"]})
    glb.compact()
    glb.save(dst)
    print("%d vertices reweighted, %d joints" % (changed, len(skin["joints"])))


if __name__ == "__main__":
    a = sys.argv[1:] + [str(HERO), str(HERO)]
    main(a[0], a[1] if len(sys.argv) > 2 else a[0])
