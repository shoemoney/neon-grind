"""Rig the raw A-pose character meshes into game-ready GLBs.

blender -b --factory-startup --python-exit-code 1 --python tools/rig.py -- [kind ...] \
    [--src DIR] [--overlay DIR]

Output: assets/models/<kind>.glb facing -Z (Godot), feet at y=0, with the contract skeleton.
Blender space while working: +Z up, +Y forward, character's left = -X.
"""
import colorsys
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.environ.get("RIG_SRC", "")  # the folder with the sculpts and their front pictures

# kind: source file, height (m), triangle budget, texture size, emissive hue range (deg) or None
# (the crowd, the gang and the boss are built by rig_cast.py from the same sculpts at higher quality)
CHARS = {
    "hero": ("hero.glb", 1.80, 90000, 4096, (185, 228)),
    "thug": ("g_thug.glb", 1.85, 18000, 1024, (295, 348)),
    "boss": ("g_boss.glb", 1.95, 36000, 2048, None),
    "enforcer": ("g_enforcer.glb", 1.90, 18000, 1024, (24, 50)),
    "ped": ("g_ped.glb", 1.68, 18000, 1024, None),
    "ped2": ("g_ped2.glb", 1.76, 18000, 1024, None),
}

# Per-character joint overrides, in fractions of height: name -> (x_right, y_forward, z_up).
# None keeps the detected component. "_r" joints are mirrored to "_l" unless "_l" is given.
OVERRIDES: dict = {}

SIDES = (("L", -1.0), ("R", 1.0))


def import_mesh(path: str, height: float):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    for o in list(bpy.data.objects):
        if o != obj:
            bpy.data.objects.remove(o)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    me = obj.data
    me.transform(Matrix.Rotation(math.pi, 4, "Z"))  # raw meshes face -Y
    co = coords(me)
    scale = height / (co[:, 2].max() - co[:, 2].min())
    me.transform(Matrix.Scale(scale, 4))
    co = coords(me)
    zmin = co[:, 2].min()
    # centre on the head and feet, which are symmetric even when a hand is not
    head = co[co[:, 2] > zmin + 0.93 * height]
    cx = (head[:, 0].max() + head[:, 0].min()) * 0.5
    legs = co[(co[:, 2] > zmin + 0.2 * height) & (co[:, 2] < zmin + 0.4 * height)]
    cy = (legs[:, 1].max() + legs[:, 1].min()) * 0.5
    me.transform(Matrix.Translation((-cx, -cy, -zmin)))
    obj.name = "body"
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.00005)
    bpy.ops.object.mode_set(mode="OBJECT")
    if me.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), dtype=bool))
    return obj


def coords(me) -> np.ndarray:
    a = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def intervals(xs: np.ndarray, gap: float) -> list:
    if len(xs) == 0:
        return []
    s = np.sort(xs)
    cut = np.where(np.diff(s) > gap)[0]
    starts = np.r_[s[0], s[cut + 1]]
    ends = np.r_[s[cut], s[-1]]
    return list(zip(starts, ends))


def detect_joints(co: np.ndarray, H: float) -> dict:
    x, y, z = co[:, 0], co[:, 1], co[:, 2]

    def band(level: float, half: float = 0.004) -> np.ndarray:
        return co[np.abs(z - level * H) < half * H]

    def mid(v: np.ndarray) -> float:
        return float((v.min() + v.max()) * 0.5) if len(v) else 0.0

    crotch = 0.47
    for lv in np.arange(0.53, 0.30, -0.004):
        iv = intervals(band(lv)[:, 0], 0.008 * H)
        if any(a[1] < 0.03 * H and b[0] > -0.03 * H and b[0] > a[1] for a, b in zip(iv, iv[1:])):
            crotch = float(lv)
            break
    crotch = min(max(crotch, 0.40), 0.50)

    armpit = 0.73
    for lv in np.arange(0.80, 0.55, -0.004):
        iv = intervals(band(lv)[:, 0], 0.008 * H)
        if len(iv) >= 3:
            armpit = float(lv)
            break
    torso_iv = [i for i in intervals(band(armpit)[:, 0], 0.008 * H) if i[0] < 0.0 < i[1]]
    torso_half = (torso_iv[0][1] - torso_iv[0][0]) * 0.5 if torso_iv else 0.11 * H

    neck_lv, neck_w = 0.855, 9.0
    for lv in np.arange(0.825, 0.885, 0.004):
        iv = [i for i in intervals(band(lv)[:, 0], 0.01 * H) if i[0] < 0.0 < i[1]]
        if iv and iv[0][1] - iv[0][0] < neck_w:
            neck_w, neck_lv = iv[0][1] - iv[0][0], float(lv)

    j: dict = {}
    spine_y = lambda lv: mid(band(lv, 0.012)[np.abs(band(lv, 0.012)[:, 0]) < 0.04 * H][:, 1])
    hips_lv = crotch + 0.055
    for name, lv, back in (("hips", hips_lv, 0.006), ("spine", hips_lv + 0.075, 0.012),
                           ("chest", hips_lv + 0.165, 0.016)):
        j[name] = np.array((0.0, spine_y(lv) - back * H, lv * H))
    j["neck"] = np.array((0.0, spine_y(neck_lv - 0.02) - 0.01 * H, (neck_lv - 0.018) * H))
    j["head"] = np.array((0.0, spine_y(neck_lv + 0.015) - 0.008 * H, (neck_lv + 0.022) * H))
    j["head_end"] = np.array((0.0, j["head"][1], H))

    sh_lv = min(max(armpit + 0.055, 0.785), 0.815)
    sh_x = min(max(torso_half - 0.028 * H, 0.095 * H), 0.118 * H)
    for side, sx in SIDES:
        S = np.array((sx * sh_x, j["chest"][1], sh_lv * H))
        arm = co[(x * sx > sh_x) & (z > 0.30 * H) & (z < sh_lv * H)]
        tip = arm[np.argsort(arm[:, 0] * sx)[-40:]].mean(axis=0)
        axis = tip - S
        L = np.linalg.norm(axis)
        axis /= L
        rel = co - S
        t = rel @ axis / L
        perp = np.linalg.norm(rel - np.outer(t * L, axis), axis=1)
        near = (perp < 0.07 * H) & (x * sx > sh_x * 0.9)

        def section(tc: float):
            m = near & (np.abs(t - tc) < 0.012)
            v = co[m]
            if len(v) < 8:
                return None
            c = (v.min(axis=0) + v.max(axis=0)) * 0.5
            c = c - axis * np.dot(c - (S + axis * tc * L), axis)
            return c, float(np.percentile(np.linalg.norm(v - c, axis=1), 80))

        best, wrist_t = 9.0, 0.76
        for tc in np.arange(0.70, 0.81, 0.01):
            sec = section(float(tc))
            if sec and sec[1] < best:
                best, wrist_t = sec[1], float(tc)
        W = section(wrist_t)
        W = W[0] if W else S + axis * wrist_t * L
        E = section(wrist_t * 0.55)
        E = E[0] if E else S + (W - S) * 0.55
        key = side.lower()
        j["shoulder_" + key] = S
        j["elbow_" + key] = E
        j["wrist_" + key] = W
        j["hand_" + key] = W + (tip - W) * 0.85

        def leg(lv: float):
            v = band(lv, 0.008)
            iv = intervals(v[:, 0] * sx, 0.008 * H)
            v = v[(v[:, 0] * sx > 0.004 * H) & (v[:, 0] * sx < 0.16 * H)]
            return np.array((mid(v[:, 0]), mid(v[:, 1]), lv * H))

        ankle = leg(0.070)
        knee = leg(0.275)
        knee[1] += 0.006 * H
        hip = np.array((sx * 0.055 * H, j["hips"][1], (crotch + 0.038) * H))
        foot = co[(z < 0.04 * H) & (x * sx > 0)]
        toe = np.array((mid(foot[:, 0]), foot[:, 1].max(), 0.02 * H))
        ankle[1] = foot[:, 1].min() + (toe[1] - foot[:, 1].min()) * 0.3
        j["hip_" + key] = hip
        j["knee_" + key] = knee
        j["ankle_" + key] = ankle
        j["toe_" + key] = toe
    return j


def apply_overrides(kind: str, j: dict, H: float) -> None:
    ov = dict(OVERRIDES.get(kind, {}))
    for name in list(ov):
        if name.endswith("_r") and name[:-2] + "_l" not in ov:
            v = ov[name]
            ov[name[:-2] + "_l"] = (None if v[0] is None else -v[0], v[1], v[2])
    for name, v in ov.items():
        for i in range(3):
            if v[i] is not None:
                j[name][i] = v[i] * H


BONES = [
    ("hips", None, "hips", "spine"), ("spine", "hips", "spine", "chest"), ("chest", "spine", "chest", "neck"),
    ("neck", "chest", "neck", "head"), ("head", "neck", "head", "head_end"),
]
for _s, _ in SIDES:
    _k = _s.lower()
    BONES += [
        ("upper_arm." + _s, "chest", "shoulder_" + _k, "elbow_" + _k),
        ("forearm." + _s, "upper_arm." + _s, "elbow_" + _k, "wrist_" + _k),
        ("hand." + _s, "forearm." + _s, "wrist_" + _k, "hand_" + _k),
        ("thigh." + _s, "hips", "hip_" + _k, "knee_" + _k),
        ("shin." + _s, "thigh." + _s, "knee_" + _k, "ankle_" + _k),
        ("foot." + _s, "shin." + _s, "ankle_" + _k, "toe_" + _k),
    ]


def build_armature(j: dict):
    arm = bpy.data.armatures.new("rig")
    ao = bpy.data.objects.new("rig", arm)
    bpy.context.scene.collection.objects.link(ao)
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.mode_set(mode="EDIT")
    for name, parent, a, b in BONES:
        bone = arm.edit_bones.new(name)
        bone.head = Vector(j[a])
        bone.tail = Vector(j[b])
        if parent:
            bone.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    return ao


def proxy_weights(obj, ao) -> tuple:
    """Bone-heat weights on a watertight voxel proxy, sampled back onto the real mesh."""
    proxy = obj.copy()
    proxy.data = obj.data.copy()
    proxy.name = "proxy"
    bpy.context.scene.collection.objects.link(proxy)
    bpy.ops.object.select_all(action="DESELECT")
    proxy.select_set(True)
    bpy.context.view_layer.objects.active = proxy
    proxy.data.remesh_voxel_size = 0.011
    bpy.ops.object.voxel_remesh()
    mod = proxy.modifiers.new("d", "DECIMATE")
    mod.ratio = min(1.0, 30000 / max(1, len(proxy.data.polygons) * 2))
    bpy.ops.object.modifier_apply(modifier=mod.name)
    ao.select_set(True)
    bpy.context.view_layer.objects.active = ao
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    names = [b[0] for b in BONES]
    pme = proxy.data
    pme.calc_loop_triangles()
    group_to_bone = {g.index: names.index(g.name) for g in proxy.vertex_groups if g.name in names}
    PW = np.zeros((len(pme.vertices), len(names)))
    for v in pme.vertices:
        for g in v.groups:
            if g.group in group_to_bone:
                PW[v.index, group_to_bone[g.group]] = g.weight
    empty = PW.sum(axis=1) < 1e-6
    if empty.mean() > 0.02:
        raise RuntimeError("bone heat failed on %.1f%% of the proxy" % (empty.mean() * 100))
    pco = coords(pme)
    if empty.any():
        ok = np.where(~empty)[0]
        for i in np.where(empty)[0]:
            PW[i] = PW[ok[np.argmin(((pco[ok] - pco[i]) ** 2).sum(axis=1))]]

    tris = [tuple(t.vertices) for t in pme.loop_triangles]
    bvh = BVHTree.FromPolygons([Vector(p) for p in pco], tris)
    co = coords(obj.data)
    W = np.zeros((len(co), len(names)))
    for i, p in enumerate(co):
        hit, _n, fi, _d = bvh.find_nearest(Vector(p))
        a, b, c = tris[fi]
        v0, v1, v2 = pco[b] - pco[a], pco[c] - pco[a], np.array(hit) - pco[a]
        d00, d01, d11, d20, d21 = v0 @ v0, v0 @ v1, v1 @ v1, v2 @ v0, v2 @ v1
        den = d00 * d11 - d01 * d01
        if abs(den) < 1e-14:
            W[i] = PW[a]
            continue
        v = min(max((d11 * d20 - d01 * d21) / den, 0.0), 1.0)
        w = min(max((d00 * d21 - d01 * d20) / den, 0.0), 1.0 - v)
        W[i] = PW[a] * (1.0 - v - w) + PW[b] * v + PW[c] * w
    bpy.data.objects.remove(proxy)
    return names, W


def smoothstep(a: float, b: float, v: np.ndarray) -> np.ndarray:
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def clean_weights(obj, names: list, W: np.ndarray, j: dict, H: float) -> np.ndarray:
    me = obj.data
    co = coords(me)
    edges = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", edges)
    edges = edges.reshape(-1, 2)
    deg = np.bincount(edges.ravel(), minlength=len(co)).astype(float)
    for _ in range(6 if len(co) < 40000 else 14):
        acc = np.zeros_like(W)
        for k in range(W.shape[1]):
            acc[:, k] = np.bincount(edges[:, 0], W[edges[:, 1], k], len(co)) + np.bincount(edges[:, 1], W[edges[:, 0], k], len(co))
        W = np.where(deg[:, None] > 0, 0.5 * W + 0.5 * acc / np.maximum(deg, 1)[:, None], W)

    idx = {n: i for i, n in enumerate(names)}
    x, z = co[:, 0], co[:, 2]

    def rigid(bone: str, amount: np.ndarray) -> None:
        W[:] *= (1.0 - amount)[:, None]
        W[:, idx[bone]] += amount

    for side, sx in SIDES:
        key = side.lower()
        own = x * sx > 0
        # a limb never follows the opposite side
        other = "R" if side == "L" else "L"
        for part in ("upper_arm.", "forearm.", "hand.", "thigh.", "shin.", "foot."):
            W[x * sx > 0.03 * H, idx[part + other]] = 0.0
        E, Wr = j["elbow_" + key], j["wrist_" + key]
        d = (Wr - E) / np.linalg.norm(Wr - E)
        along = (co - Wr) @ d
        perp = np.linalg.norm((co - Wr) - np.outer(along, d), axis=1)
        hand = smoothstep(-0.008 * H, 0.012 * H, along) * ((perp < 0.075 * H) & own & (along < 0.16 * H) & (np.abs(x) > 0.14 * H))
        rigid("hand." + side, hand)
        ankle = j["ankle_" + key]
        foot = smoothstep(ankle[2] + 0.02 * H, ankle[2] - 0.012 * H, z) * own
        rigid("foot." + side, foot)

    # arm and leg motion must not drag the torso: it bends the printed back and the piping
    for side, sx in SIDES:
        S = j["shoulder_" + side.lower()]
        sh_x, sh_z = abs(S[0]), S[2]
        outward = smoothstep(sh_x - 0.028 * H, sh_x + 0.008 * H, np.abs(x))
        keep = np.where(z < sh_z + 0.02 * H, np.where(z < sh_z - 0.045 * H, smoothstep(sh_x - 0.012 * H, sh_x + 0.012 * H, np.abs(x)), outward), 1.0)
        for part in ("upper_arm.", "forearm.", "hand."):
            k = idx[part + side]
            removed = W[:, k] * (1.0 - keep)
            W[:, k] -= removed
            W[:, idx["chest"]] += removed
    hips_z = j["hips"][2]
    keep = smoothstep(hips_z + 0.05 * H, hips_z - 0.01 * H, z)
    for side, _sx in SIDES:
        k = idx["thigh." + side]
        removed = W[:, k] * (1.0 - keep)
        W[:, k] -= removed
        W[:, idx["hips"]] += removed

    head_z = j["head"][2]
    head = smoothstep(j["neck"][2] + 0.012 * H, head_z + 0.004 * H, z) * (np.abs(x) < 0.1 * H)
    rigid("head", head)

    # 4 influences, normalised
    drop = np.argsort(W, axis=1)[:, :-4]
    np.put_along_axis(W, drop, 0.0, axis=1)
    W[W < 0.01] = 0.0
    s = W.sum(axis=1)
    W[s < 1e-6, idx["hips"]] = 1.0
    return W / W.sum(axis=1)[:, None]


def bind(obj, ao, names: list, W: np.ndarray) -> None:
    obj.vertex_groups.clear()
    for i, n in enumerate(names):
        g = obj.vertex_groups.new(name=n)
        col = np.round(W[:, i], 3)
        for val in np.unique(col[col > 0]):
            g.add(np.where(col == val)[0].tolist(), float(val), "REPLACE")
    obj.parent = ao
    m = obj.modifiers.new("arm", "ARMATURE")
    m.object = ao


def shrink_images(obj) -> None:
    """Only the albedo keeps 4096; normal, roughness/metal and emission go to 2048."""
    for mat in obj.data.materials:
        if mat is None:
            continue
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        links = bsdf.inputs["Base Color"].links
        albedo = links[0].from_node.image if links else None
        for node in mat.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image != albedo and node.image.size[0] > 2048:
                node.image.scale(2048, 2048)
                node.image.pack()


def tri_count(me) -> int:
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def decimate(obj, budget: int, neck_z: float, head_share: float = 0.0) -> None:
    """Decimate, keeping a large share of the budget on the head so faces stay faithful."""
    bpy.context.view_layer.objects.active = obj
    me = obj.data
    total = tri_count(me)
    if total <= budget:
        return
    co = coords(me)

    def run(select_head: bool, ratio: float) -> None:
        sel = coords(obj.data)[:, 2] > neck_z
        if not select_head:
            sel = ~sel
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="DESELECT")
        bpy.ops.mesh.select_mode(type="VERT")
        bpy.ops.object.mode_set(mode="OBJECT")
        obj.data.vertices.foreach_set("select", sel)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_mode(type="VERT")
        bpy.ops.mesh.decimate(ratio=ratio)
        bpy.ops.object.mode_set(mode="OBJECT")

    head_tris = sum(1 for t in me.loop_triangles if co[t.vertices[0], 2] > neck_z)
    head_budget = min(head_tris, int(budget * (head_share or (0.3 if budget > 30000 else 0.18))))
    run(False, (budget - head_budget) / max(1, total - head_tris))
    if head_budget < head_tris:
        run(True, head_budget / head_tris)
    print("  tris %d -> %d (head %d -> ~%d)" % (total, tri_count(obj.data), head_tris, head_budget))


def pixels(img) -> np.ndarray:
    a = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(img.size[1], img.size[0], 4)


def uv_mask(me, select: np.ndarray, size: int) -> np.ndarray:
    """Rasterise the UV triangles of the selected faces."""
    out = np.zeros((size, size), dtype=bool)
    uv = np.empty(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * size
    me.calc_loop_triangles()
    for i, t in enumerate(me.loop_triangles):
        if not select[i]:
            continue
        p = uv[list(t.loops)]
        lo = np.clip(np.floor(p.min(axis=0)).astype(int) - 1, 0, size - 1)
        hi = np.clip(np.ceil(p.max(axis=0)).astype(int) + 1, 0, size - 1)
        gx, gy = np.meshgrid(np.arange(lo[0], hi[0] + 1) + 0.5, np.arange(lo[1], hi[1] + 1) + 0.5)
        a, b, c = p
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-9:
            continue
        w0 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / den
        w1 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / den
        inside = (w0 > -0.15) & (w1 > -0.15) & (w0 + w1 < 1.15)
        out[lo[1]:hi[1] + 1, lo[0]:hi[0] + 1] |= inside
    return out


# The generated albedo smears the hero's face (tone seam, washed eyes) and chest logo, so the sharp
# front-view concept art is projected back onto those texels. Geometry is never touched.
# Each region maps landmarks seen on the rigged model to the same landmarks in the concept image:
#   model (x, z) = ((mx0 - px) * m, z0 - (py - 400) * m), concept px = origin + uv / 2
RETOUCH = (
    {"name": "face", "mx0": 376.0, "m": 0.00045, "z0": 1.647, "origin": (696.0, 60.0), "points": (
        ((311, 306), (320, 345)), ((449, 306), (479, 345)), ((377, 285), (400, 315)), ((377, 402), (400, 455)),
        ((342, 387), (360, 448)), ((416, 387), (443, 448)), ((316, 466), (335, 533)), ((440, 464), (466, 533)),
        ((375, 460), (400, 531)), ((377, 585), (400, 668)), ((377, 60), (400, 72)),
        ((580, 282), (610, 340)), ((170, 282), (190, 340)), ((545, 412), (590, 488)), ((208, 412), (210, 488)),
        ((235, 465), (248, 520)), ((526, 465), (553, 520)), ((248, 545), (258, 645)), ((511, 545), (543, 645)),
        ((215, 290), (222, 335)), ((545, 290), (578, 335)), ((215, 180), (213, 215)), ((545, 180), (587, 215)))},
    {"name": "logo", "mx0": 380.8, "m": 0.0005625, "z0": 1.314, "origin": (696.0, 500.0), "points": (
        ((388, 150), (403, 108)), ((466, 166), (519, 128)), ((266, 320), (236, 320)), ((345, 496), (335, 535)),
        ((420, 516), (430, 543)), ((486, 420), (540, 440)), ((372, 325), (378, 345)), ((515, 352), (580, 357)),
        ((285, 110), (262, 70)), ((480, 110), (540, 70)), ((232, 600), (240, 640)), ((525, 600), (575, 640)))},
)


def tps(src: np.ndarray, dst: np.ndarray):
    """Thin plate spline taking src points to dst points."""
    def kernel(a, b):
        r2 = ((a[:, None, :] - b[None, :, :]) ** 2).sum(axis=2)
        return r2 * np.log(np.maximum(r2, 1e-12)) * 0.5

    n = len(src)
    P = np.c_[np.ones(n), src]
    A = np.zeros((n + 3, n + 3))
    A[:n, :n] = kernel(src, src) + np.eye(n) * 30.0
    A[:n, n:] = P
    A[n:, :n] = P.T
    coef = np.linalg.solve(A, np.r_[dst, np.zeros((3, 2))])

    def apply(q: np.ndarray) -> np.ndarray:
        out = np.empty((len(q), 2))
        for i in range(0, len(q), 20000):
            c = q[i:i + 20000]
            out[i:i + 20000] = kernel(c, src) @ coef[:n] + np.c_[np.ones(len(c)), c] @ coef[n:]
        return out

    return apply


def texel_surface(me, faces: np.ndarray, size: int) -> tuple:
    """Model-space position and normal of every texel covered by the given loop triangles."""
    uv = np.empty(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * size
    co = coords(me)
    no = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("normal", no)
    no = no.reshape(-1, 3)
    pos = np.zeros((size, size, 3))
    nrm = np.zeros((size, size, 3))
    hit = np.zeros((size, size), dtype=bool)
    for i in faces:
        t = me.loop_triangles[i]
        a, b, c = uv[list(t.loops)]
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-9:
            continue
        lo = np.clip(np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 1, 0, size - 1)
        hi = np.clip(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1, 0, size - 1)
        gx, gy = np.meshgrid(np.arange(lo[0], hi[0] + 1) + 0.5, np.arange(lo[1], hi[1] + 1) + 0.5)
        w0 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / den
        w1 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / den
        w = np.stack((w0, w1, 1.0 - w0 - w1), axis=2)
        inside = w.min(axis=2) > -0.001
        near = (w.min(axis=2) > -0.6) & ~hit[lo[1]:hi[1] + 1, lo[0]:hi[0] + 1]  # pad past UV seams
        m = inside | near
        ids = list(t.vertices)
        yy, xx = gy[m].astype(int), gx[m].astype(int)
        pos[yy, xx] = w[m] @ co[ids]
        nrm[yy, xx] = w[m] @ no[ids]
        hit[yy, xx] = True
    return pos, nrm, hit


def sample(img: np.ndarray, p: np.ndarray) -> np.ndarray:
    """Bilinear lookup; p is (x, y) with y down, img is Blender's bottom-up pixel array."""
    h, w = img.shape[:2]
    x = np.clip(p[:, 0], 0, w - 1.001)
    y = np.clip(h - 1 - p[:, 1], 0, h - 1.001)
    x0, y0 = x.astype(int), y.astype(int)
    fx, fy = (x - x0)[:, None], (y - y0)[:, None]
    return (img[y0, x0, :3] * (1 - fx) * (1 - fy) + img[y0, x0 + 1, :3] * fx * (1 - fy)
            + img[y0 + 1, x0, :3] * (1 - fx) * fy + img[y0 + 1, x0 + 1, :3] * fx * fy)


def retouch_hero(obj, base, concept_path: str) -> None:
    if not os.path.exists(concept_path):
        print("  retouch skipped, no " + concept_path)
        return
    me = obj.data
    me.calc_loop_triangles()
    co = coords(me)
    cen = np.array([co[list(t.vertices)].mean(axis=0) for t in me.loop_triangles])
    src_img = bpy.data.images.load(concept_path)
    art = pixels(src_img)
    px = pixels(base)
    size = base.size[0]
    for region in RETOUCH:
        if region["name"] == "face" and os.path.exists(os.path.join(os.path.dirname(concept_path), HEAD_FILE)):
            continue
        m, mx0, z0 = region["m"], region["mx0"], region["z0"]
        model_px = np.array([p[0] for p in region["points"]], dtype=float)
        art_px = np.array([p[1] for p in region["points"]], dtype=float) * 0.5 + region["origin"]
        warp = tps(model_px, art_px)
        face = region["name"] == "face"
        if face:
            faces = np.where((cen[:, 2] > 1.47) & (np.abs(cen[:, 0]) < 0.15))[0]
        else:
            faces = np.where((np.abs(cen[:, 0]) < 0.12) & (cen[:, 2] > 1.17) & (cen[:, 2] < 1.50) & (cen[:, 1] > 0.0))[0]
        pos, nrm, hit = texel_surface(me, faces, size)
        yy, xx = np.where(hit)
        p, n = pos[yy, xx], nrm[yy, xx]
        q = np.c_[mx0 - p[:, 0] / m, 400.0 + (z0 - p[:, 2]) / m]
        col = sample(art, warp(q))
        weight = smoothstep(0.08, 0.45, n[:, 1])
        if face:
            background = smoothstep(0.02, 0.09, np.abs(col - 0.8).max(axis=1))
            weight *= background * smoothstep(1.49, 1.53, p[:, 2])
            # tint the skin the projection cannot reach so the sides of the head match
            old = px[yy, xx, :3]
            both = (weight > 0.9) & (p[:, 2] > 1.6)
            gain = np.clip(np.median(col[both], axis=0) / np.maximum(np.median(old[both], axis=0), 0.02), 0.8, 1.3)
            skin = (old[:, 0] > old[:, 2] * 1.1) & (p[:, 2] > 1.49)
            px[yy[skin], xx[skin], :3] = np.clip(old[skin] * gain, 0, 1)
        else:
            # only the shirt between the jacket's inner piping
            t = (q[:, 1] - 100.0) / 500.0
            left, right = 285.0 - 53.0 * t, 480.0 + 45.0 * t
            weight *= smoothstep(-2.0, 8.0, q[:, 0] - left) * smoothstep(-2.0, 8.0, right - q[:, 0])
            weight *= smoothstep(115.0, 140.0, q[:, 1]) * (1.0 - smoothstep(560.0, 600.0, q[:, 1]))
        old = px[yy, xx, :3]
        px[yy, xx, :3] = old + (col - old) * weight[:, None]
        print("  retouched %s: %d texels" % (region["name"], int((weight > 0.5).sum())))
    bpy.data.images.remove(src_img)
    # the same seam runs through the normal and roughness maps: make bare skin smooth and matte
    skin_faces = np.where((cen[:, 2] > 1.49) & (np.abs(cen[:, 0]) < 0.15))[0]
    for node in obj.data.materials[0].node_tree.nodes:
        if node.type != "TEX_IMAGE" or node.image == base:
            continue
        img = node.image
        _pos, _nrm, hit = texel_surface(me, skin_faces, img.size[0])
        data = pixels(img)
        tone = pixels(base)
        if tone.shape == data.shape:
            hit &= (tone[:, :, 0] > tone[:, :, 2] * 1.12) & (tone[:, :, 0] > 0.16)  # skin, not collar
        if "normal" in img.name:
            data[hit, :3] = (0.5, 0.5, 1.0)
        elif "rough" in img.name:
            data[hit, 1] = 0.62
            data[hit, 2] = 0.0
        img.pixels.foreach_set(data.ravel())
        img.pack()
    base.pixels.foreach_set(px.ravel())
    base.pack()


def load_art(path: str) -> np.ndarray:
    """RGBA rows top-down, cropped to the opaque area."""
    img = bpy.data.images.load(path)
    a = pixels(img)[::-1].copy()
    bpy.data.images.remove(img)
    ys, xs = np.where(a[:, :, 3] > 0.5)
    return a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def spread(mask: np.ndarray, radius: int) -> np.ndarray:
    out = mask.copy()
    for _ in range(radius):
        grown = out.copy()
        grown[1:] |= out[:-1]
        grown[:-1] |= out[1:]
        grown[:, 1:] |= out[:, :-1]
        grown[:, :-1] |= out[:, 1:]
        out = grown
    return out


def hero_badge() -> tuple:
    """The diamond-dollar-S as albedo, emission and coverage, outlined so the black diamond reads on black."""
    a = load_art(os.path.join(GAME, "assets", "tex", "logo.png"))
    a = np.pad(a, ((40, 40), (40, 40), (0, 0)))
    rgb, alpha = a[:, :, :3], a[:, :, 3] > 0.5
    mx, mn = rgb.max(axis=2), rgb.min(axis=2)
    blue = alpha & (rgb[:, :, 2] > rgb[:, :, 0] + 0.2)
    white = alpha & (mn > 0.8)
    ring = spread(alpha, max(6, a.shape[1] // 34)) & ~alpha
    col = np.where(ring[:, :, None], np.array((0.1, 0.71, 1.0)), rgb)
    glow = np.zeros_like(rgb)
    # a flat saturated S holds its shape at gameplay size where the logo's gloss washed out
    col[blue] = (0.01, 0.36, 0.92)
    glow[blue] = (0.0, 0.12, 0.32)
    glow[white] = 0.05
    col[white] *= 0.5
    glow[ring] = (0.07, 0.6, 1.0)
    return col, glow, (alpha | ring).astype(float)


# outline of the skull inside the tag, in tag pixels, so no lettering comes with it
BOAR = ((42, 28), (75, 55), (110, 45), (150, 48), (198, 38), (196, 120), (208, 160), (196, 222), (180, 250),
        (150, 297), (80, 300), (30, 270), (0, 228), (0, 158), (22, 152), (55, 105), (40, 60))


def boar_badge() -> tuple:
    """The Razorback boar skull cut out of the gang tag."""
    img = bpy.data.images.load(os.path.join(GAME, "assets", "tex", "ads", "tag_rival.png"))
    a = pixels(img)[::-1].copy()[:310, :212]
    bpy.data.images.remove(img)
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    inside = np.zeros(xx.shape, dtype=bool)
    for (x0, y0), (x1, y1) in zip(BOAR, BOAR[1:] + BOAR[:1]):
        crosses = (y0 > yy) != (y1 > yy)
        inside ^= crosses & (xx < (x1 - x0) * (yy - y0) / ((y1 - y0) or 1) + x0)
    rgb = a[:, :, :3]
    bright = np.clip((rgb[:, :, 0] - 0.25) * 2.0, 0.0, 1.0)
    return rgb, rgb * bright[:, :, None] * 0.75, a[:, :, 3] * inside


def stamp(badge: tuple, p: np.ndarray, centre_z: float, width: float, facing: np.ndarray) -> tuple:
    """Planar projection onto the back: image right is +X, which is screen right seen from behind."""
    col, glow, alpha = badge
    h, w = alpha.shape
    u = (p[:, 0] / width + 0.5) * (w - 1)
    v = ((centre_z - p[:, 2]) / (width * h / w) + 0.5) * (h - 1)
    inside = (u >= 0) & (u <= w - 1) & (v >= 0) & (v <= h - 1)
    ui, vi = np.clip(u.astype(int), 0, w - 1), np.clip(v.astype(int), 0, h - 1)
    weight = alpha[vi, ui] * inside * facing
    return col[vi, ui], glow[vi, ui], weight


def noise3(p: np.ndarray, scale: float) -> np.ndarray:
    q = p * scale
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3 - 2 * f)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                n = ((i[:, 0] + dx) * 73856093) ^ ((i[:, 1] + dy) * 19349663) ^ ((i[:, 2] + dz) * 83492791)
                val = (n % 1009) / 1008.0
                out = out + val * (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
    return out


def segment_distance(q: np.ndarray, a, b) -> np.ndarray:
    a, b = np.array(a, dtype=float), np.array(b, dtype=float)
    d = b - a
    t = np.clip((q - a) @ d / (d @ d), 0.0, 1.0)
    return np.linalg.norm(q - a - t[:, None] * d, axis=1)


# half of the back piping in metres (x, z) on a 1.8 m body; mirrored
BACK_PIPING = (((0.0, 1.425), (0.085, 1.45)), ((0.085, 1.45), (0.2, 1.47)), ((0.085, 1.45), (0.17, 1.37)),
               ((0.17, 1.37), (0.165, 1.2)), ((0.165, 1.2), (0.125, 1.08)), ((0.125, 1.08), (0.125, 0.99)),
               ((0.0, 1.035), (0.125, 1.035)))


def dress_back(obj, kind: str, j: dict, H: float, base) -> tuple:
    """Gang colours on the back, the side the chase camera sees. Returns (emission overlay, texel mask)."""
    me = obj.data
    me.calc_loop_triangles()
    co = coords(me)
    cen = np.array([co[list(t.vertices)].mean(axis=0) for t in me.loop_triangles])
    size = base.size[0]
    faces = np.where((cen[:, 2] > 0.5 * H) & (cen[:, 2] < 0.87 * H) & (np.abs(cen[:, 0]) < 0.27 * H))[0]
    pos, nrm, hit = texel_surface(me, faces, size)
    yy, xx = np.where(hit)
    p, n = pos[yy, xx], nrm[yy, xx]
    px = pixels(base)
    col = px[yy, xx, :3].astype(float)
    glow = np.zeros_like(col)
    backward = smoothstep(0.08, 0.34, -n[:, 1])
    torso = (np.abs(p[:, 0]) < 0.13 * H) & (p[:, 2] > 0.53 * H) & (p[:, 2] < 0.85 * H)

    if kind == "hero":
        skin = (col[:, 0] > col[:, 2] * 1.12) & (col[:, 0] > 0.2)
        shirt = (n[:, 1] > 0.0) & (np.abs(p[:, 0]) < 0.075 * H)
        arms = []
        for side, sx in SIDES:
            S, E = j["shoulder_" + side.lower()], j["elbow_" + side.lower()]
            arms.append((sx, S, E, (segment_distance(p, S, E) < 0.06 * H) & (p[:, 0] * sx > 0.095 * H)))
        jacket = (torso | arms[0][3] | arms[1][3]) & ~skin & ~shirt
        # leather: lift it off pure black and vary the sheen so the folds catch light
        dark = jacket & (col.max(axis=1) < 0.32)
        grain = noise3(p, 90.0)
        col[dark] = col[dark] * 1.3 + 0.028 + (grain[dark, None] - 0.5) * 0.018
        blue = np.array((0.1, 0.62, 1.0))
        flat = p[:, [0, 2]] / (H / 1.8)
        dist = np.full(len(p), 9.0)
        for a, b in BACK_PIPING:
            for sx in (1.0, -1.0):
                dist = np.minimum(dist, segment_distance(flat, (a[0] * sx, a[1]), (b[0] * sx, b[1])))
        line = (1.0 - smoothstep(0.0035, 0.0065, dist)) * backward * (torso & ~skin)
        for sx, S, E, mask in arms:
            axis = (E - S) / np.linalg.norm(E - S)
            want = np.array((sx * 0.55, -1.0, 0.45))
            want -= axis * (want @ axis)
            want /= np.linalg.norm(want)
            t = (p - S) @ axis / np.linalg.norm(E - S)
            radial = p - S - np.outer((p - S) @ axis, axis)
            radius = np.maximum(np.linalg.norm(radial, axis=1), 1e-4)
            arc = np.arccos(np.clip(radial @ want / radius, -1.0, 1.0)) * radius
            stripe = (1.0 - smoothstep(0.004, 0.0075, arc)) * mask * ~skin * (t > 0.02) * (t < 0.93)
            line = np.maximum(line, stripe)
        col += (blue - col) * line[:, None]
        glow = np.maximum(glow, blue * line[:, None] * 0.8)
        badge, centre, width = hero_badge(), 0.708 * H, 0.168 * H
        rough_value = 0.58 + (noise3(p, 34.0) - 0.5) * 0.3 + (grain - 0.5) * 0.12
    else:
        jacket = np.zeros(len(p), dtype=bool)
        badge, centre, width = boar_badge(), 0.71 * H, 0.14 * H
        rough_value = None

    art_col, art_glow, weight = stamp(badge, p, centre, width, backward * torso)
    col += (art_col - col) * weight[:, None]
    glow = glow * (1.0 - weight[:, None]) + art_glow * weight[:, None]
    px[yy, xx, :3] = np.clip(col, 0, 1)
    base.pixels.foreach_set(px.ravel())
    base.pack()

    if rough_value is not None:
        for node in obj.data.materials[0].node_tree.nodes:
            if node.type == "TEX_IMAGE" and "rough" in node.image.name and node.image.size[0] == size:
                data = pixels(node.image)
                leather = jacket & (col.max(axis=1) < 0.45) & (weight < 0.5)
                data[yy[leather], xx[leather], 1] = rough_value[leather]
                data[yy[leather], xx[leather], 2] = 0.05
                node.image.pixels.foreach_set(data.ravel())
                node.image.pack()

    overlay_glow = np.zeros((size, size, 3))
    overlay_glow[yy, xx] = glow
    covered = np.zeros((size, size), dtype=bool)
    covered[yy, xx] = (weight > 0.05) | (glow.max(axis=1) > 0.02)
    print("  back art: %d texels" % int((weight > 0.5).sum()))
    # which texels are recolourable glow (piping and outline) and which are printed art
    piping = np.zeros((size, size), dtype=bool)
    piping[yy, xx] = glow.max(axis=1) > 0.45
    badge_art = np.zeros((size, size), dtype=bool)
    badge_art[yy, xx] = weight > 0.4
    return overlay_glow, covered, piping, badge_art


# ---------------------------------------------------------------- the hero's dedicated head

HEAD_FILE = "hero_head.glb"
HEAD_TRIS = 40000
HEAD_SCALE = 0.000305  # metres per milli-unit of the generated bust (chin to crown = 0.236 m)
EYE_Z = 1.689
# landmarks: flat front render of the bust (1 px = 1 mm of model) -> the same point in bust.jpg (2048)
HEAD_POINTS = (
    ((545, 42), (1024, 61)), ((453, 405), (843, 727)), ((646, 404), (1212, 727)), ((440, 367), (816, 657)),
    ((660, 367), (1251, 657)), ((549, 520), (1034, 965)), ((497, 535), (938, 1002)), ((606, 535), (1134, 1002)),
    ((468, 638), (890, 1187)), ((628, 638), (1171, 1187)), ((550, 820), (1034, 1526)), ((265, 430), (500, 774)),
    ((838, 430), (1553, 774)), ((340, 565), (625, 1034)), ((765, 565), (1426, 1034)), ((348, 640), (641, 1177)),
    ((752, 640), (1415, 1177)), ((380, 790), (710, 1378)), ((722, 790), (1357, 1378)), ((314, 240), (594, 413)),
    ((776, 240), (1447, 413)),
)


def vertex_colors(obj, base) -> np.ndarray:
    me = obj.data
    px = pixels(base)
    size = px.shape[0]
    uv = np.empty(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    idx = np.empty(len(me.loops), dtype=np.int64)
    me.loops.foreach_get("vertex_index", idx)
    ij = np.clip((uv * size).astype(int), 0, size - 1)
    col = np.zeros((len(me.vertices), 3))
    col[idx] = px[ij[:, 1], ij[:, 0], :3]
    return col


def smooth_hand(obj, j: dict, H: float) -> None:
    """Taubin smoothing of the flesh hand: takes the lumps out without shrinking the fingers."""
    me = obj.data
    co = coords(me)
    E, W = j["elbow_r"], j["wrist_r"]
    axis = (W - E) / np.linalg.norm(W - E)
    move = (((co - W) @ axis) > -0.01) & (co[:, 0] > 0.14 * H) & (np.linalg.norm(co - W, axis=1) < 0.22)
    edges = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", edges)
    edges = edges.reshape(-1, 2)
    deg = np.maximum(np.bincount(edges.ravel(), minlength=len(co)), 1)[:, None]
    for n in range(8):
        total = np.stack([np.bincount(edges[:, 0], co[edges[:, 1], k], len(co)) + np.bincount(edges[:, 1], co[edges[:, 0], k], len(co)) for k in range(3)], axis=1)
        step = 0.5 if n % 2 == 0 else -0.52
        co[move] += step * (total / deg - co)[move]
    me.vertices.foreach_set("co", co.astype(np.float32).ravel())
    me.update()


def head_region(obj, j: dict) -> np.ndarray:
    """Vertices of the body's own head and bare neck; the jacket collar stays."""
    mat = obj.data.materials[0]
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    col = vertex_colors(obj, bsdf.inputs["Base Color"].links[0].from_node.image)
    co = coords(obj.data)
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    near = np.hypot(x, y - float(j["neck"][1])) < 0.088
    skin = (col[:, 0] > col[:, 2] * 1.12) & (col[:, 0] > 0.2) & (np.abs(x) < 0.1) & (z > 1.45)
    # the old chin and goatee hang forward of the neck: all of the throat goes, whatever its colour
    throat = (z > 1.4721) & (np.abs(x) < 0.0619) & (y > float(j["neck"][1]) - 0.02)
    return ((z > 1.548) & near) | ((z > 1.6) & (np.abs(x) < 0.15)) | skin | throat


def cut_head(obj, j: dict) -> tuple:
    """Remove the body's own head and bare neck. Returns where the nose tip was."""
    co = coords(obj.data)
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    face = (np.abs(x) < 0.08) & (z > 1.6) & (z < 1.69)
    nose = (float(y[face].max()), float(y[(np.abs(x) < 0.1) & (z > 1.68)].min()))
    bpy.context.view_layer.objects.active = obj
    # slice first, so the deleted throat ends on straight edges
    for point, normal in (((0, 0, 1.472), (0, 0, 1)), ((-0.062, 0, 0), (1, 0, 0)), ((0.062, 0, 0), (1, 0, 0))):
        me = obj.data
        c = coords(me)
        near_cut = (c[:, 2] > 1.44) & (c[:, 2] < 1.56) & (np.abs(c[:, 0]) < 0.085) & (c[:, 1] > float(j["neck"][1]) - 0.02)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="DESELECT")
        bpy.ops.mesh.select_mode(type="VERT")
        bpy.ops.object.mode_set(mode="OBJECT")
        me.vertices.foreach_set("select", near_cut)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.bisect(plane_co=point, plane_no=normal)
        bpy.ops.object.mode_set(mode="OBJECT")
    kill = head_region(obj, j)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.mesh.select_mode(type="VERT")
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.data.vertices.foreach_set("select", kill)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="VERT")
    bpy.ops.object.mode_set(mode="OBJECT")
    print("  cut old head: %d verts" % kill.sum())
    return nose


def build_head(body, j: dict, src: str, nose: tuple):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(src, HEAD_FILE))
    head = next(o for o in bpy.data.objects if o not in before and o.type == "MESH")
    bpy.ops.object.select_all(action="DESELECT")
    head.select_set(True)
    bpy.context.view_layer.objects.active = head
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.data.objects):
        if o not in before and o != head:
            bpy.data.objects.remove(o)
    me = head.data
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.00005)
    bpy.ops.object.mode_set(mode="OBJECT")
    if me.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    ratio = HEAD_TRIS / tri_count(me)
    mod = head.modifiers.new("d", "DECIMATE")
    mod.ratio = min(ratio, 1.0)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    me = head.data
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), dtype=bool))
    me.update()
    raw = coords(me)  # faces -Y; the front-render pixel of a vertex is (550 + 1000 x, 1058 - 1000 z)
    no = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("normal", no)
    head_uv_space = {"raw": raw, "facing": -no.reshape(-1, 3)[:, 1]}
    retouch_head(head, src, head_uv_space)
    shape_head(head)

    # fit: eye line and width to the body, nose tip where the old nose tip was
    eye_z_raw = 1.058 - 0.4045
    me.transform(Matrix.Rotation(math.pi, 4, "Z"))
    me.transform(Matrix.Scale(HEAD_SCALE * 1000.0, 4))
    co = coords(me)
    nose_raw = co[(np.abs(co[:, 0]) < 0.03) & (np.abs(co[:, 2] - (1.058 - 0.52) * HEAD_SCALE * 1000.0) < 0.03), 1].max()
    me.transform(Matrix.Translation((0.0, nose[0] - nose_raw - 0.004, EYE_Z - eye_z_raw * HEAD_SCALE * 1000.0)))
    # the bust's shoulders go: keep a neck that sits inside the collar
    co = coords(me)
    axis_y = float(j["neck"][1])
    radius = np.hypot(co[:, 0], co[:, 1] - axis_y)
    low = smoothstep(1.578, 1.55, co[:, 2])
    limit = 0.06
    squeeze = np.where(radius > limit, 1.0 - low * (1.0 - limit / np.maximum(radius, 1e-5)), 1.0)
    co[:, 0] *= squeeze
    co[:, 1] = axis_y + (co[:, 1] - axis_y) * squeeze
    me.vertices.foreach_set("co", co.astype(np.float32).ravel())
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.bisect(plane_co=(0, 0, 1.5), plane_no=(0, 0, 1), clear_inner=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    me.materials[0].name = "hero_head"
    me.uv_layers[0].name = body.data.uv_layers[0].name
    print("  new head: %d tris" % tri_count(me))
    return head


def shape_head(head) -> None:
    """Raw bust space (faces -Y, crown near z = 1.015): round off the pointed crown, take the ears in."""
    me = head.data
    co = coords(me)
    x, y, z = co[:, 0].copy(), co[:, 1].copy(), co[:, 2].copy()
    top = z.max()
    mid_y = float(np.median(y[(z > 0.75) & (z < 0.9)]))
    t = np.clip((z - 0.70) / (top - 0.70), 0.0, 1.0)
    fill = np.sin(np.pi * np.clip(t, 0.0, 1.0) * 0.92) * smoothstep(0.0, 0.35, t) * t ** 0.5
    co[:, 0] = x * (1.0 + 0.075 * fill)
    co[:, 1] = mid_y + (y - mid_y) * (1.0 + 0.03 * fill)
    near_apex = np.clip(1.0 - np.hypot(x, y - mid_y) / 0.3, 0.0, 1.0)
    co[:, 2] = z - 0.011 * near_apex ** 1.5 * smoothstep(0.7, 1.0, t)
    ear = smoothstep(0.197, 0.232, np.abs(x)) * smoothstep(0.44, 0.49, z) * smoothstep(0.73, 0.68, z)
    if ear.max() > 0:
        root_y = float(np.median(y[ear > 0.5]))
        k = 1.0 - 0.13 * ear
        co[:, 0] = np.sign(x) * np.where(ear > 0, 0.205 + (np.abs(co[:, 0]) - 0.205) * k, np.abs(co[:, 0]))
        co[:, 1] = np.where(ear > 0, root_y + (co[:, 1] - root_y) * k, co[:, 1])
        co[:, 2] = np.where(ear > 0, 0.59 + (co[:, 2] - 0.59) * k, co[:, 2])
    me.vertices.foreach_set("co", co.astype(np.float32).ravel())
    me.update()


def retouch_head(head, src: str, space: dict) -> None:
    """Project the sharp bust photo on the front, even out the baked-in darkness of the sides and
    back, and give the skin pores, a forehead sheen and glossy eyes."""
    obj = head
    mat = obj.data.materials[0]
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    base = bsdf.inputs["Base Color"].links[0].from_node.image
    for node in mat.node_tree.nodes:
        if node.type == "TEX_IMAGE":
            node.image.scale(2048, 2048)
            node.image.file_format = "PNG"
    size = 2048
    me = obj.data
    me.calc_loop_triangles()
    pos, nrm, hit = texel_surface(me, np.arange(len(me.loop_triangles)), size)
    yy, xx = np.where(hit)
    p, n = pos[yy, xx], nrm[yy, xx]
    facing = -n[:, 1] / np.maximum(np.linalg.norm(n, axis=1), 1e-5)
    q = np.c_[550.0 + 1000.0 * p[:, 0], 1058.0 - 1000.0 * p[:, 2]]
    warp = tps(np.array([a for a, _b in HEAD_POINTS], dtype=float), np.array([b for _a, b in HEAD_POINTS], dtype=float))
    img = bpy.data.images.load(os.path.join(src, "bust.jpg"))
    art = pixels(img)
    at = warp(q)
    proj = sample(art, at)
    bpy.data.images.remove(img)
    background = np.abs(proj - proj.max(axis=1, keepdims=True)).max(axis=1) < 0.025
    background &= np.abs(proj.mean(axis=1) - 0.74) < 0.07
    weight = smoothstep(0.35, 0.78, facing) * (~background) * smoothstep(1020.0, 900.0, q[:, 1])

    px = pixels(base).copy()
    old = px[yy, xx, :3].copy()
    lum = old.mean(axis=1)
    # local brightness on a 3 cm lattice, interpolated: dark regions are lifted toward the lit cheek
    g = p / 0.03 + 64.0
    cell = np.floor(g).astype(np.int64)
    f = g - cell
    total = np.zeros((128, 128, 128, 4))
    corners = [(dx, dy, dz) for dx in (0, 1) for dy in (0, 1) for dz in (0, 1)]
    share = [np.abs(1 - np.array(c) - f).prod(axis=1) for c in corners]
    for c, w in zip(corners, share):
        at_c = tuple((cell + c).T)
        np.add.at(total, at_c, np.c_[old * w[:, None], w])
    mean_rgb = np.zeros((len(p), 3))
    for c, w in zip(corners, share):
        v = total[tuple((cell + c).T)]
        mean_rgb += v[:, :3] / np.maximum(v[:, 3:], 1e-6) * w[:, None]
    lit = (weight > 0.9) & (p[:, 2] > 0.6) & (lum > 0.3)
    target = np.median(proj[lit], axis=0)
    gain = np.clip(target * 0.86 / np.maximum(mean_rgb, 0.03), 0.8, 3.6)
    gain = 1.0 + (gain - 1.0) * np.where(mean_rgb.mean(axis=1) > 0.12, 1.0, 0.5)[:, None]
    evened = np.clip(old * gain, 0, 1)
    evened = evened * 0.55 + np.clip(target * (0.76 + 0.2 * noise3(p, 260.0))[:, None], 0, 1) * 0.45
    col = evened + (proj - evened) * weight[:, None]
    px[yy, xx, :3] = col
    base.pixels.foreach_set(px.astype(np.float32).ravel())
    base.pack()

    eyes = np.zeros(len(p), dtype=bool)
    for ex in (453, 646):
        eyes |= (np.hypot(q[:, 0] - ex, (q[:, 1] - 405) * 1.7) < 34) & (facing > 0.3)
    hair = (col.mean(axis=1) < 0.24) & ~eyes
    sheen = smoothstep(120.0, 40.0, np.abs(q[:, 0] - 549)) * smoothstep(90.0, 30.0, np.abs(q[:, 1] - 255)) * (facing > 0.2)
    for node in mat.node_tree.nodes:
        if node.type != "TEX_IMAGE" or node.image == base:
            continue
        data = pixels(node.image)
        if "rough" in node.image.name:
            rough = 0.49 - 0.07 * sheen + (noise3(p, 90.0) - 0.5) * 0.05 + 0.12 * hair
            rough[eyes] = 0.06
            data[yy, xx, 1] = np.clip(rough, 0.04, 1.0)
            data[yy, xx, 2] = 0.0
        elif "normal" in node.image.name:
            # pores
            pits = np.zeros((size, size), dtype=np.float32)
            pits[yy, xx] = np.where(eyes, 0.0, np.maximum(0.0, 0.55 - noise3(p, 800.0)) * 0.9 + noise3(p, 1700.0) * 0.25)
            flat = data[:, :, :3] * 2.0 - 1.0
            flat[:, :, 0] -= (np.roll(pits, -1, axis=1) - np.roll(pits, 1, axis=1)) * 0.45
            flat[:, :, 1] -= (np.roll(pits, -1, axis=0) - np.roll(pits, 1, axis=0)) * 0.45
            ex, ey = np.where(eyes)[0], None
            flat[yy[ex], xx[ex]] = (0.0, 0.0, 1.0)
            flat /= np.maximum(np.linalg.norm(flat, axis=2, keepdims=True), 1e-4)
            data[:, :, :3] = flat * 0.5 + 0.5
        node.image.pixels.foreach_set(data.ravel())
        node.image.pack()
    sss = np.zeros((size, size), dtype=np.float32)
    sss[yy, xx] = np.where(eyes, 0.0, np.where(hair, 0.35, 1.0))
    save_mask("hero_head_skin", sss)
    print("  head photo projected on %d texels" % int((weight > 0.5).sum()))


def flat_material(name: str, color: tuple, roughness: float, glow: tuple = None):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    if glow:
        bsdf.inputs["Emission Color"].default_value = (*glow, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 1.2
    mat.use_backface_culling = False
    return mat


def popped_collar(j: dict):
    """A stand-up jacket collar with a lit edge. It hides where the new neck meets the body."""
    axis_y = float(j["neck"][1]) + 0.004
    steps = 56
    verts, faces, mats = [], [], []

    def ring(radius_x: float, radius_y: float, z_back: float, z_front: float):
        start = len(verts)
        for i in range(steps + 1):
            # open at the front: from the left lapel, round the back, to the right one
            t = math.radians(34.0) + (math.pi * 2 - math.radians(68.0)) * i / steps
            back = (1.0 - math.cos(t)) * 0.5
            verts.append((math.sin(t) * radius_x, axis_y + math.cos(t) * radius_y, z_front + (z_back - z_front) * back ** 0.6))
        return start

    def band(a: int, b: int, mat: int):
        for i in range(steps):
            faces.append((a + i, a + i + 1, b + i + 1, b + i))
            mats.append(mat)

    # yoke from the shoulders in to the foot of the collar, the collar itself, then its lit edge
    yoke = ring(0.142, 0.118, 1.478, 1.45)
    foot = ring(0.09, 0.084, 1.53, 1.48)
    top = ring(0.108, 0.104, 1.606, 1.525)
    edge = ring(0.111, 0.107, 1.612, 1.531)
    inner = ring(0.098, 0.094, 1.602, 1.523)
    root = ring(0.056, 0.058, 1.512, 1.49)
    band(yoke, foot, 0)
    band(foot, top, 0)
    band(top, edge, 1)
    band(edge, inner, 0)
    band(inner, root, 0)

    # the tee's ribbed neckline runs all the way round and covers the cut edge at the throat
    def loop(radius: float, z: float) -> int:
        start = len(verts)
        for i in range(steps + 1):
            t = math.pi * 2 * i / steps
            verts.append((math.sin(t) * radius, axis_y + math.cos(t) * radius * 1.02, z))
        return start

    rib = [loop(*ring_at) for ring_at in ((0.056, 1.505), (0.058, 1.519), (0.064, 1.5245), (0.071, 1.522), (0.075, 1.515), (0.083, 1.488), (0.084, 1.43))]
    for a, b in zip(rib, rib[1:]):
        band(a, b, 2)
    me = bpy.data.meshes.new("collar")
    me.from_pydata(verts, [], faces)
    me.materials.append(flat_material("collar_leather", (0.012, 0.013, 0.016), 0.55))
    me.materials.append(flat_material("collar_glow", (0.01, 0.1, 0.2), 0.4, (0.1, 0.62, 1.0)))
    me.materials.append(flat_material("collar_tee", (0.035, 0.037, 0.044), 0.85))
    for poly, m in zip(me.polygons, mats):
        poly.material_index = m
        poly.use_smooth = True
    obj = bpy.data.objects.new("collar", me)
    bpy.context.scene.collection.objects.link(obj)
    obj.vertex_groups.new(name="chest").add(list(range(len(verts))), 1.0, "REPLACE")
    return obj


def material_image(obj, word: str, size: int):
    for node in obj.data.materials[0].node_tree.nodes:
        if node.type == "TEX_IMAGE" and word in node.image.name and node.image.size[0] == size:
            return node.image
    return None


def save_mask(name: str, mask: np.ndarray, size: int = 1024) -> None:
    """A greyscale texture the game loads next to the model (assets/models/chars/)."""
    full = mask.shape[0]
    small = mask.reshape(size, full // size, size, full // size).mean(axis=(1, 3))
    out = np.ones((size, size, 4), dtype=np.float32)
    out[:, :, :3] = small[:, :, None]
    img = bpy.data.images.new(name, size, size, alpha=True)
    img.pixels.foreach_set(out.ravel())
    img.filepath_raw = os.path.join(GAME, "assets", "models", "chars", name + ".png")
    img.file_format = "PNG"
    os.makedirs(os.path.dirname(img.filepath_raw), exist_ok=True)
    img.save()
    bpy.data.images.remove(img)


def bake_relief(normal_img, hmap: np.ndarray, pos: np.ndarray, hit: np.ndarray, strength: float = 1.1) -> None:
    """Add the slopes of a texel height map to a tangent-space normal map."""
    data = pixels(normal_img)
    du = (np.roll(hmap, -1, axis=1) - np.roll(hmap, 1, axis=1)) * 0.5
    dv = (np.roll(hmap, -1, axis=0) - np.roll(hmap, 1, axis=0)) * 0.5
    # no slopes across UV island borders
    flat = pos.astype(np.float32)
    same = hit.copy()
    for axis_i in (0, 1):
        for step_i in (-1, 1):
            gap = np.abs(np.roll(flat, step_i, axis=axis_i) - flat).max(axis=2)
            same &= np.roll(hit, step_i, axis=axis_i) & (gap < 0.006 * 4096 / hmap.shape[0])
    n = data[:, :, :3] * 2.0 - 1.0
    n[:, :, 0] -= np.where(same, du, 0.0) * strength
    n[:, :, 1] -= np.where(same, dv, 0.0) * strength
    n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-4)
    data[:, :, :3] = n * 0.5 + 0.5
    normal_img.pixels.foreach_set(data.ravel())
    normal_img.pack()


def surface_detail(obj, kind: str, j: dict, H: float, base) -> np.ndarray:
    """Weave, grain and seams that the generated textures lack, baked into the normal, roughness and
    albedo maps by region. Returns extra emission (chrome-arm LEDs)."""
    size = base.size[0]
    normal_img = material_image(obj, "normal", size)
    rough_img = material_image(obj, "rough", size)
    me = obj.data
    me.calc_loop_triangles()
    pos, _nrm, hit = texel_surface(me, np.arange(len(me.loop_triangles)), size)
    yy, xx = np.where(hit)
    p = pos[yy, xx]
    px = pixels(base).copy()
    col = px[yy, xx, :3].copy()
    mx, mn = col.max(axis=1), col.min(axis=1)
    sat = (mx - mn) / np.maximum(mx, 1e-5)
    z = p[:, 2] / H

    skin = (col[:, 0] > col[:, 2] * 1.12) & (col[:, 0] >= col[:, 1]) & (sat > 0.18) & (sat < 0.72) & (mx > 0.22) & (z > 0.42)
    shoes = z < 0.085
    height = np.zeros(len(p), dtype=np.float32)
    rough = np.full(len(p), np.nan, dtype=np.float32)
    metal = np.full(len(p), np.nan, dtype=np.float32)
    extra_glow = np.zeros((size, size))

    fine = noise3(p, 900.0)
    pore = noise3(p, 420.0)
    grain = noise3(p, 210.0)
    broad = noise3(p, 30.0)
    # a diagonal twill / grid in model space stays put however the UVs are cut
    a = p[:, 0] + p[:, 1] * 0.7
    b = p[:, 2] + p[:, 1] * 0.7

    def put(mask, h, r):
        height[mask] = h[mask]
        rough[mask] = r[mask]

    chrome = np.zeros(len(p), dtype=bool)
    if kind == "hero":
        E, W = j["elbow_l"], j["wrist_l"]
        axis = (W - E) / np.linalg.norm(W - E)
        near = (segment_distance(p, E, W + axis * 0.2) < 0.075 * H) & (p[:, 0] < -0.14 * H)
        chrome = near & (sat < 0.3) & (mx > 0.16) & ~skin
    torso = (z > 0.52) & (z < 0.87)
    shirt = (np.abs(p[:, 0]) < 0.075 * H) & (p[:, 1] > 0.02) & torso
    jacket = torso & ~skin & ~shirt & ~chrome
    legs = (z >= 0.085) & (z <= 0.52) & ~skin & ~chrome

    # leather: pebbled grain, glossy on the high spots
    put(jacket, np.abs(grain - 0.5) * 0.7 + pore * 0.2, 0.42 + (broad - 0.5) * 0.34 + (grain - 0.5) * 0.14)
    # ripstop: a fine square grid on matte cloth
    grid = np.maximum(np.abs(np.sin(a * np.pi / 0.0065)), np.abs(np.sin(b * np.pi / 0.0065))) ** 10
    put(legs, grid * 0.9 + fine * 0.35, 0.86 + (broad - 0.5) * 0.12 - grid * 0.08)
    # knit: ribbed rows
    knit = np.abs(np.sin(a * np.pi / 0.0042)) * 0.7 + np.abs(np.sin(b * np.pi / 0.0026)) * 0.5
    put(shirt & ~skin, knit, 0.82 + (broad - 0.5) * 0.1)
    # shoes: rubber low down, suede above
    put(shoes, fine * 0.8 + grain * 0.4, np.where(z < 0.03, 0.55, 0.85) + (fine - 0.5) * 0.15)
    # skin: pores, with a sheen on forehead and nose
    put(skin, np.maximum(0.0, 0.55 - pore) * 0.9 + fine * 0.2, 0.52 + (broad - 0.5) * 0.08)

    if chrome.any():
        along = (p - E) @ axis
        radial = p - E - np.outer(along, axis)
        angle = np.arctan2(radial[:, 1], radial[:, 0])
        ring = np.abs(np.mod(along + 0.011, 0.047) - 0.0235) < 0.0016
        seam = np.abs(np.mod(angle + 0.6, np.pi * 2 / 3) - np.pi / 3) * np.linalg.norm(radial, axis=1) < 0.0016
        groove = chrome & (ring | seam)
        lum = col.mean(axis=1)
        col[chrome] = np.clip(0.42 + lum[chrome, None] * 0.75, 0, 0.92) * np.array((0.96, 0.98, 1.0))
        col[groove] *= 0.22
        put(chrome, fine * 0.15 - groove * 2.0, 0.2 + (broad - 0.5) * 0.16 + groove * 0.4)
        metal[chrome] = 1.0
        # little blue status lights down the outer side of the forearm
        outer = np.abs(np.arctan2(np.sin(angle - np.pi), np.cos(angle - np.pi))) < 0.2
        led = chrome & outer & (np.abs(np.mod(along, 0.047) - 0.0235) < 0.0045) & (along > 0.02) & (along < np.linalg.norm(W - E) - 0.02)
        col[led] = (0.2, 0.7, 1.0)
        extra_glow[yy[led], xx[led]] = 1.0
    if kind == "hero":
        E, W = j["elbow_r"], j["wrist_r"]
        axis = (W - E) / np.linalg.norm(W - E)
        along = (p - W) @ axis
        hand = skin & (p[:, 0] > 0.14 * H) & (along > 0.0) & (along < 0.2)
        knuckle = np.exp(-((along - 0.088) / 0.008) ** 2) * (0.5 + 0.5 * np.cos((p[:, 1] - W[1]) * 2 * np.pi / 0.022))
        crease = sum(np.exp(-((along - d) / 0.0016) ** 2) for d in (0.082, 0.094, 0.118, 0.124, 0.146))
        height[hand] += (knuckle * 2.6 - crease * 1.1)[hand]
    if kind == "boss":
        hue_deg = 60.0 * (col[:, 1] - col[:, 2]) / np.maximum(col[:, 0] - col[:, 2], 1e-5)
        gold = (col[:, 0] >= col[:, 1]) & (col[:, 1] > col[:, 2]) & (hue_deg > 31) & (hue_deg < 56) & (sat > 0.45) & (mx > 0.3)
        col[gold] = np.clip(col[gold] * np.array((1.45, 1.4, 1.05)) + np.array((0.08, 0.05, 0.0)), 0, 1)
        put(gold, fine * 0.2, 0.24 + (broad - 0.5) * 0.12)
        metal[gold] = 1.0

    px[yy, xx, :3] = col
    base.pixels.foreach_set(px.astype(np.float32).ravel())
    base.pack()

    hmap = np.zeros((size, size), dtype=np.float32)
    hmap[yy, xx] = height
    if normal_img:
        bake_relief(normal_img, hmap, pos, hit)
    if rough_img:
        data = pixels(rough_img)
        for channel, values, mix in ((1, rough, 0.75), (2, metal, 1.0)):
            m = ~np.isnan(values)
            old = data[yy[m], xx[m], channel]
            data[yy[m], xx[m], channel] = np.clip(old * (1 - mix) + values[m] * mix, 0, 1)
        cloth = (jacket | legs | shirt | shoes) & np.isnan(metal)
        data[yy[cloth], xx[cloth], 2] *= 0.3
        rough_img.pixels.foreach_set(data.ravel())
        rough_img.pack()
    sss = np.zeros((size, size), dtype=np.float32)
    sss[yy[skin], xx[skin]] = 1.0
    save_mask(kind + "_skin", sss)
    print("  detail: skin %d, chrome %d texels" % (skin.sum(), chrome.sum()))
    return extra_glow


def textures(obj, kind: str, size: int, hue, H: float, src: str, j: dict) -> None:
    mat = obj.data.materials[0]
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    base = bsdf.inputs["Base Color"].links[0].from_node.image
    for n in nt.nodes:
        if n.type == "TEX_IMAGE":
            img = n.image
            if img.size[0] > size:
                img.scale(size, size)
            img.file_format = "PNG"
            img.pack()
    mat.name = kind
    if kind == "hero":
        retouch_hero(obj, base, os.path.join(src, "hero.png"))
    if hue is None:
        if kind == "boss":
            surface_detail(obj, kind, j, H, base)
        return
    px = pixels(base).copy()
    rgb = px[:, :, :3]
    mx, mn = rgb.max(axis=2), rgb.min(axis=2)
    d = np.maximum(mx - mn, 1e-5)
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    h = np.where(mx == r, (g - b) / d % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60.0
    sat = d / np.maximum(mx, 1e-5)
    mask = (h >= hue[0]) & (h <= hue[1]) & (sat > 0.55) & (mx > 0.42)
    # glow belongs on clothing: not on shoes, the face, or the hero's printed chest logo
    me = obj.data
    me.calc_loop_triangles()
    co = coords(me)
    cen = np.array([co[list(t.vertices)].mean(axis=0) for t in me.loop_triangles])
    skip = (cen[:, 2] < 0.14 * H) | ((kind != "enforcer") & (cen[:, 2] > 0.88 * H))
    if kind == "hero":
        skip |= (np.abs(cen[:, 0]) < 0.072 * H) & (cen[:, 1] > 0.02) & (cen[:, 2] > 0.66 * H) & (cen[:, 2] < 0.81 * H)
    mask &= ~uv_mask(me, skip, base.size[0])
    out = np.zeros_like(px)
    level = 0.55 if kind == "hero" else 1.0
    out[:, :, :3] = np.where(mask[:, :, None], rgb / np.maximum(mx, 1e-5)[:, :, None] * level, 0.0)
    out[:, :, 3] = 1.0
    covered_art = None
    if kind in ("hero", "thug"):
        back_glow, covered, piping, badge_art = dress_back(obj, kind, j, H, base)
        covered_art = (piping, badge_art)
        out[:, :, :3] = np.where(covered[:, :, None], back_glow, out[:, :, :3])
    if kind == "hero":
        out[:, :, :3] = np.maximum(out[:, :, :3], surface_detail(obj, kind, j, H, base)[:, :, None])
    emit = bpy.data.images.new(kind + "_emit", base.size[0], base.size[1], alpha=True)
    emit.pixels.foreach_set(out.astype(np.float32).ravel())
    emit.file_format = "PNG"
    emit.pack()
    if kind in ("hero", "thug"):
        # a grey mask: the glow colour is chosen at run time (Humanoid.set_glow), so the lit
        # piping underneath goes neutral; the printed logos keep their own colour
        out[:, :, :3] = out[:, :, :3].max(axis=2)[:, :, None]
        px = pixels(base).copy()
        neutral = mask & (out[:, :, 0] > 0.05)
        if covered_art is not None:
            neutral = (neutral | (covered_art[0] & ~covered_art[1]))
        lum = px[:, :, :3].max(axis=2)[:, :, None]
        px[:, :, :3] = np.where(neutral[:, :, None], lum * 0.16, px[:, :, :3])
        base.pixels.foreach_set(px.ravel())
        base.pack()
        emit.pixels.foreach_set(out.astype(np.float32).ravel())
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = emit
    nt.links.new(node.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.6
    print("  emissive texels: %.2f%%" % (mask.mean() * 100))


def write_import(dst: str, close_up: bool) -> None:
    """Keep textures inside the imported scene instead of spraying PNGs next to the GLB."""
    path = dst + ".import"
    if os.path.exists(path):
        return
    with open(path, "w") as f:
        f.write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\n[params]\n\n'
                'gltf/embedded_image_handling=2\nanimation/import=false\n'
                + ("meshes/generate_lods=false\n" if close_up else ""))


def overlay(obj, j: dict, H: float, out: str, kind: str) -> None:
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x = sc.render.resolution_y = 900
    sc.render.film_transparent = False
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = H * 1.08
    shots = []
    for tag, pos, h_axis, h_sign in (("front", (0, 5, H / 2), 0, -1.0), ("side", (5, 0, H / 2), 1, 1.0)):
        cam.location = pos
        d = Vector((0, 0, H / 2)) - Vector(pos)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        path = os.path.join(out, "%s_%s.png" % (kind, tag))
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(path)
        px = pixels(img)
        S = 900
        for _n, _p, a, b in BONES:
            for t in np.linspace(0, 1, 300):
                p = j[a] * (1 - t) + j[b] * t
                u = int(S / 2 + h_sign * p[h_axis] / (H * 1.08) * S)
                v = int(S / 2 + (p[2] - H / 2) / (H * 1.08) * S)
                r = 5 if t < 0.02 or t > 0.98 else 1
                px[max(v - r, 0):v + r + 1, max(u - r, 0):u + r + 1] = (1.0, 0.1, 0.1, 1.0) if r == 1 else (0.1, 1.0, 0.1, 1.0)
        shots.append(px.copy())
        bpy.data.images.remove(img)
        os.remove(path)
    both = np.concatenate(shots, axis=1)
    res = bpy.data.images.new("ov", both.shape[1], both.shape[0], alpha=True)
    res.pixels.foreach_set(both.ravel().astype(np.float32))
    res.filepath_raw = os.path.join(out, kind + "_joints.png")
    res.file_format = "PNG"
    res.save()


def rig(kind: str, src: str, overlay_dir: str) -> None:
    fname, H, budget, tex, hue = CHARS[kind]
    path = os.path.join(src, fname)
    print("== %s <- %s" % (kind, path))
    obj = import_mesh(path, H)
    j = detect_joints(coords(obj.data), H)
    apply_overrides(kind, j, H)
    if kind == "hero":
        smooth_hand(obj, j, H)
    transplant = kind == "hero" and os.path.exists(os.path.join(src, HEAD_FILE))
    nose = cut_head(obj, j) if transplant else None
    decimate(obj, budget, j["neck"][2])
    if overlay_dir:
        overlay(obj, j, H, overlay_dir, kind)
        for o in list(bpy.data.objects):
            if o.type == "CAMERA":
                bpy.data.objects.remove(o)
    textures(obj, kind, tex, hue, H, src, j)
    if transplant:
        head = build_head(obj, j, src, nose)
        bpy.ops.object.select_all(action="DESELECT")
        head.select_set(True)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.join()
    ao = build_armature(j)
    names, W = proxy_weights(obj, ao)
    W = clean_weights(obj, names, W, j, H)
    bind(obj, ao, names, W)
    shrink_images(obj)
    if transplant:
        collar = popped_collar(j)
        bpy.ops.object.select_all(action="DESELECT")
        collar.select_set(True)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.join()
    dst = os.path.join(GAME, "assets", "models", kind + ".glb")
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_yup=True, export_animations=False,
                              export_skins=True, export_image_format="WEBP", export_image_quality=92, export_normals=True)
    write_import(dst, kind in ("hero", "boss"))  # auto LODs smear the printed art
    print("  wrote %s (%.1f MB, %d tris)" % (dst, os.path.getsize(dst) / 1e6, tri_count(obj.data)))


def main() -> None:
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    src, ov, kinds = SRC, "", []
    i = 0
    while i < len(args):
        if args[i] == "--src":
            src = args[i + 1]
            i += 2
        elif args[i] == "--overlay":
            ov = args[i + 1]
            i += 2
        else:
            kinds.append(args[i])
            i += 1
    for kind in kinds or list(CHARS):
        if not os.path.exists(os.path.join(src, CHARS[kind][0])):
            print("== %s: source missing, skipped" % kind)
            continue
        rig(kind, src, ov)


if __name__ == "__main__":
    main()
