#!/usr/bin/env python3
"""His chrome left arm from the elbow down (one tapering forearm, a slim hand) and the coin blaster folded into it, from our own design.
No outside art.

blender -b --factory-startup --python build.py        (run in this folder: writes blaster.glb and wear.png)

Every part is one object named after the bone that carries it ("gun": the blaster, on the forearm bone, hidden until it fires), its points in that bone's own frame as Godot has it
(y down the bone; hand: +x the palm, +z the thumb; finger: +x the hinge, +z the palm side; forearm: -x the back).
blaster.gd puts them on the skeleton."""
import math
import os
import random

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
random.seed(7)
STEEL, GUN, RUBBER, GOLD, GLOW = "steel", "gunmetal", "rubber", "gold", "glow"
TONE = {STEEL: (0.80, 0.83, 0.88), GUN: (0.075, 0.082, 0.1), RUBBER: (0.045, 0.045, 0.05), GOLD: (0.95, 0.72, 0.28), GLOW: (0.1, 0.7, 1.0)}


def G(x, y, z):
    """Godot bone coordinates to Blender's, which the exporter turns back."""
    return Vector((x, -z, y))


class Part:
    def __init__(self):
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Col")
        self.mats = []

    def slot(self, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def add(self, bm, mat, bevel=0.0, segments=1, wear=1.0):
        """Merge a shape in: bevelled, its bevel faces rubbed bright."""
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        worn = set()
        if bevel > 0.0:
            edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(34)]
            res = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, profile=0.6, affect="EDGES", clamp_overlap=True)
            worn = set(res["faces"])
        bm.verts.ensure_lookup_table()
        at = {v: self.bm.verts.new(v.co) for v in bm.verts}
        slot = self.slot(mat)
        base = TONE[mat]
        for f in bm.faces:
            g = self.bm.faces.new([at[v] for v in f.verts])
            g.material_index = slot
            g.smooth = True
            tone = 1.0 if mat == STEEL else 1.0 + random.uniform(-0.07, 0.05)  # a patchy mirror reads as facets
            edge = f in worn and mat in (STEEL, GUN, GOLD)
            for loop in g.loops:
                c = [min(1.0, k * tone) for k in base]
                if edge and random.random() < 0.8 * wear:
                    lift = random.uniform(0.12, 0.32)
                    c = [k + (0.92 - k) * lift for k in c]
                loop[self.col] = (c[0], c[1], c[2], 1.0)
        bm.free()


def hull(points):
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in points]
    res = bmesh.ops.convex_hull(bm, input=vs)
    bmesh.ops.delete(bm, geom=[v for v in res["geom_interior"] if isinstance(v, bmesh.types.BMVert)], context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(3), verts=bm.verts, edges=bm.edges)
    return bm


def rings(rows):
    """A solid through cross sections [(y, x0, x1, z0, z1, chamfer)], in bone coordinates."""
    pts = []
    for y, x0, x1, z0, z1, c in rows:
        for x, z in ((x0 + c, z0), (x1 - c, z0), (x1, z0 + c), (x1, z1 - c), (x1 - c, z1), (x0 + c, z1), (x0, z1 - c), (x0, z0 + c)):
            pts.append(G(x, y, z))
    return hull(pts)


def tube(a, b, r0, r1=None, sides=12, cap=True):
    bm = bmesh.new()
    a, b = G(*a), G(*b)
    d = b - a
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=sides, radius1=r0, radius2=r0 if r1 is None else r1, depth=d.length,
                          matrix=Matrix.Translation((a + b) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4())
    return bm


def screw(part, at, normal, r=0.0042):
    """A socket-head screw standing proud of a plate: a collar and the dark hex in it."""
    at, n = Vector(at), Vector(normal).normalized()
    part.add(tube(tuple(at - n * 0.001), tuple(at + n * 0.0022), r, r * 0.85, 6), STEEL)
    part.add(tube(tuple(at + n * 0.0018), tuple(at + n * 0.0026), r * 0.45, sides=4), RUBBER)


def arc_band(y0, y1, inner, outer, a0, a1, steps):
    """Part of a ring round the y axis; angle 0 is +x."""
    bm = bmesh.new()
    rows = []
    for i in range(steps + 1):
        a = a0 + (a1 - a0) * i / steps
        rows.append([bm.verts.new(G(math.cos(a) * r, y, math.sin(a) * r)) for r, y in ((inner, y0), (outer, y0), (outer, y1), (inner, y1))])
    for i in range(steps):
        for j in range(4):
            bm.faces.new((rows[i][j], rows[i][(j + 1) % 4], rows[i + 1][(j + 1) % 4], rows[i + 1][j]))
    for end in (rows[0], rows[-1]):
        if abs(a1 - a0) < math.tau - 0.01:
            bm.faces.new(end)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    return bm


def point(row, a, power, lift=0.0):
    """On the superellipse of a loft row (y, centre x, centre z, half x, half z); angle 0 is +x."""
    y, cx, cz, rx, rz = row
    c, s = math.cos(a), math.sin(a)
    return G(cx + (rx + lift) * math.copysign(abs(c) ** (2.0 / power), c), y, cz + (rz + lift) * math.copysign(abs(s) ** (2.0 / power), s))


def loft(rows, sides=32, power=2.0):
    """One smooth skin through rows of (y, cx, cz, rx, rz), closed at both ends."""
    bm = bmesh.new()
    rings_ = [[bm.verts.new(point(row, math.tau * k / sides, power)) for k in range(sides)] for row in rows]
    for a, b in zip(rings_, rings_[1:]):
        for k in range(sides):
            bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    bm.faces.new(rings_[0])
    bm.faces.new(rings_[-1])
    return bm


def at_y(rows, y):
    for a, b in zip(rows, rows[1:]):
        if y <= b[0]:
            k = (y - a[0]) / (b[0] - a[0])
            return (y,) + tuple(a[i] + (b[i] - a[i]) * k for i in range(1, 5))
    return (y,) + rows[-1][1:]


def seam(part, rows, angle, y0, y1, width=0.0016, mat=RUBBER, power=2.0, steps=14):
    """A thin dark line lying on a lofted shell, from y0 to y1, at `angle(k)` for k 0..1."""
    bm = bmesh.new()
    cuts = []
    for i in range(steps + 1):
        k = i / steps
        row = at_y(rows, y0 + (y1 - y0) * k)
        a = angle(k)
        half = width * 0.5 / max(math.hypot(math.sin(a) * row[3], math.cos(a) * row[4]), 0.004)
        cuts.append([bm.verts.new(point(row, a + s * half, power, lift)) for s, lift in ((-1, -0.0008), (-1, 0.0005), (1, 0.0005), (1, -0.0008))])
    for a, b in zip(cuts, cuts[1:]):
        for j in range(4):
            bm.faces.new((a[j], a[(j + 1) % 4], b[(j + 1) % 4], b[j]))
    bm.faces.new(cuts[0])
    bm.faces.new(cuts[-1])
    part.add(bm, mat)


def smooth(rows, cuts=3):
    """More rows along the same curve (Catmull-Rom), so the outline has no corners."""
    out = []
    for i in range(len(rows) - 1):
        a, b, c, d = rows[max(i - 1, 0)], rows[i], rows[i + 1], rows[min(i + 2, len(rows) - 1)]
        for k in range(cuts):
            t = k / cuts
            out.append(tuple(0.5 * (2 * q + (r - p_) * t + (2 * p_ - 5 * q + 4 * r - s_) * t * t + (3 * q - p_ - 3 * r + s_) * t ** 3) for p_, q, r, s_ in zip(a, b, c, d)))
    return out + [rows[-1]]


def round_rows(profile, squash=0.9):
    return [(y, 0.0, 0.0, r * squash, r) for y, r in profile]


def arm():
    """The forearm: two shells that follow one taper from under the sleeve to a narrow wrist, seams, nothing standing off."""
    p = Part()
    back = math.pi  # -x is the back of the forearm
    upper = round_rows([(-0.012, 0.034), (0.002, 0.043), (0.022, 0.0465), (0.05, 0.047), (0.08, 0.0442), (0.105, 0.0398), (0.128, 0.0353), (0.1325, 0.0335)])
    lower = round_rows([(0.1355, 0.033), (0.14, 0.0343), (0.163, 0.0296), (0.188, 0.0249), (0.2, 0.0238), (0.204, 0.0222)])
    p.add(loft(smooth(upper), 40), STEEL)
    p.add(loft(smooth(lower), 36), STEEL)
    p.add(loft(round_rows([(0.11, 0.028), (0.16, 0.0235), (0.213, 0.0185)]), 20), GUN)
    # the long seams: one sweeps from the back round to the outer side, one runs down the soft side
    for s in (-1.0, 1.0):
        seam(p, upper, lambda k, s=s: back + s * (1.05 - 0.55 * math.sin(math.pi * k * 0.85)), 0.012, 0.128, 0.0017)
        seam(p, lower, lambda k, s=s: back + s * (0.72 + 0.5 * k), 0.14, 0.198, 0.0015)
    seam(p, upper, lambda k: 0.25 - 0.3 * k, 0.015, 0.128, 0.0015)
    # where the blaster lies: its lid and one small light
    for s in (-1.0, 1.0):
        seam(p, upper, lambda k, s=s: back + s * (0.34 - 0.1 * k), 0.052, 0.12, 0.0013)
    seam(p, upper, lambda k: back - 0.34 + 0.68 * k, 0.052, 0.054, 0.0016, steps=8)
    seam(p, upper, lambda k: back, 0.104, 0.114, 0.0032, GLOW, steps=3)
    # the wrist: two dark joints and a bright band
    p.add(loft(round_rows([(0.204, 0.0205), (0.207, 0.0225), (0.212, 0.0205)]), 24), RUBBER)
    p.add(loft(round_rows([(0.213, 0.0222), (0.216, 0.0246), (0.224, 0.0244), (0.228, 0.0215)]), 32), STEEL)
    p.add(loft(round_rows([(0.228, 0.019), (0.238, 0.0185)]), 20), GUN)
    return p


def hand():
    p = Part()
    p.add(loft(round_rows([(-0.006, 0.0165), (0.002, 0.0195), (0.012, 0.0165)], 0.85), 20), GUN)
    # one shell for the palm, thin, wide only at the knuckles
    palm = [(0.006, 0.001, 0.002, 0.0115, 0.020), (0.018, 0.001, 0.003, 0.0128, 0.027), (0.042, 0.0, 0.0035, 0.012, 0.0335),
            (0.068, -0.001, 0.004, 0.0105, 0.038), (0.082, -0.001, 0.004, 0.009, 0.039), (0.09, -0.001, 0.004, 0.0062, 0.036)]
    p.add(loft(smooth(palm, 2), 32, 2.6), STEEL)
    p.add(loft([(0.008, 0.005, 0.014, 0.007, 0.009), (0.026, 0.006, 0.026, 0.0085, 0.012), (0.046, 0.006, 0.031, 0.006, 0.008), (0.052, 0.005, 0.031, 0.0035, 0.004)], 20), STEEL)
    # the lines of the tendons down the back of it
    for z0, z1 in ((0.010, 0.021), (0.002, 0.005), (-0.006, -0.012), (-0.012, -0.026)):
        seam(p, palm, lambda k, z0=z0, z1=z1: math.pi + (z0 + (z1 - z0) * k) / 0.036, 0.016, 0.082, 0.0013, power=2.6, steps=8)
    return p


def finger(length, width, thick, tip):
    """One joint of a finger: a dark knuckle pin and a slim shell; `tip`: the last one, drawn out to a point."""
    p = Part()
    w, t = width / 2 / 0.88, thick / 2 / 0.88  # the pose squeezes his steel fingers (hero_body.gd)
    p.add(tube((-w * 0.98, 0.0, 0.0), (w * 0.98, 0.0, 0.0), t * 0.6, sides=10), GUN)
    end = length + 0.003 if tip else length - 0.0035
    rows = [(0.0038, 0.66), (0.0075, 0.93), (0.013, 0.9), (end * 0.68, 0.74)]
    rows += [(end - 0.008, 0.74), (end - 0.0025, 0.66), (end, 0.45)] if tip else [(end - 0.006, 0.84), (end - 0.001, 0.8), (end, 0.55)]
    p.add(loft(smooth([(y, 0.0, 0.0, w * k, t * k) for y, k in rows], 2), 14, 2.2), STEEL)  # x the hinge, z the palm side
    return p


def blaster():
    """The coin blaster, out: a slim housing with the coins in its side and the barrel over his wrist (forearm bone's
    space, -x the back). blaster.gd keeps it inside the arm until he fires."""
    p = Part()
    IN = 0.011  # it lies close on the shell
    p.add(loft([(0.062, -0.05 + IN, 0.0, 0.004, 0.008), (0.082, -0.058 + IN, 0.0, 0.012, 0.017), (0.11, -0.061 + IN, 0.0, 0.0145, 0.019),
                (0.165, -0.062 + IN, 0.0, 0.013, 0.016), (0.192, -0.064 + IN, 0.0, 0.01, 0.0115), (0.198, -0.065 + IN, 0.0, 0.0085, 0.0095)], 24, 2.6), STEEL)
    for y in (0.085, 0.16):
        p.add(tube((-0.028, y, 0.0), (-0.055 + IN, y, 0.0), 0.0075, sides=10), GUN)
    p.add(tube((-0.066 + IN, 0.19, 0.0), (-0.07 + IN, 0.232, 0.0), 0.0088, sides=16), GUN)
    p.add(tube((-0.0696 + IN, 0.228, 0.0), (-0.0712 + IN, 0.244, 0.0), 0.0115, 0.0108, 20), STEEL, 0.001)
    p.add(tube((-0.0712 + IN, 0.2435, 0.0), (-0.0714 + IN, 0.2455, 0.0), 0.0062, sides=16), RUBBER)
    for s in (-1.0, 1.0):
        for k in range(4):
            y = 0.106 + k * 0.0068
            p.add(tube((-0.061 + IN, y, s * 0.0175), (-0.061 + IN, y, s * 0.0205), 0.0075, 0.007, 14), GOLD)
        p.add(tube((-0.067 + IN, 0.138, s * 0.0158), (-0.067 + IN, 0.176, s * 0.014), 0.0021, sides=8), GLOW)
    return p


def wear():
    """Scratches and grime, tiling: grey = how rough the metal is there."""
    n = 512
    rng = np.random.default_rng(3)

    def cloud(k):
        a = rng.random((k, k))
        t = np.arange(n) * k / n
        i = t.astype(int)
        f = t - i
        f = f * f * (3 - 2 * f)
        r = a[i % k] * (1 - f)[:, None] + a[(i + 1) % k] * f[:, None]
        return r[:, i % k] * (1 - f) + r[:, (i + 1) % k] * f

    img = 0.55 + (cloud(6) - 0.5) * 0.45 + (cloud(31) - 0.5) * 0.25 + (cloud(128) - 0.5) * 0.12
    for _ in range(420):
        x, y = rng.random(2) * n
        a = rng.normal(0.3, 0.5)
        length = rng.random() ** 3 * 90 + 6
        bright = rng.choice([-0.3, -0.24, 0.3])
        for s in range(int(length)):
            img[int(y + math.sin(a) * s) % n, int(x + math.cos(a) * s) % n] += bright * math.sin(math.pi * (s + 0.5) / length)
    out = bpy.data.images.new("wear", n, n, alpha=False)
    v = np.clip(img, 0, 1).astype(np.float32)
    out.pixels = np.dstack([v, v, v, np.ones_like(v)]).ravel()
    out.filepath_raw = os.path.join(HERE, "wear.png")
    out.file_format = "PNG"
    out.save()


bpy.ops.wm.read_factory_settings(use_empty=True)
parts = {"hand.L": hand(), "forearm.L": arm(), "gun": blaster()}
for name, a, b in (("index", (0.0616, 0.018, 0.0174), (0.042, 0.016, 0.0154)), ("middle", (0.067, 0.0184, 0.0178), (0.046, 0.0164, 0.0158)),
                   ("ring", (0.06, 0.0176, 0.017), (0.042, 0.0156, 0.015)), ("pinky", (0.051, 0.0158, 0.0152), (0.035, 0.014, 0.0136)),
                   ("thumb", (0.065, 0.0212, 0.0202), (0.042, 0.0184, 0.0176))):
    parts["hand_%s_a.L" % name] = finger(*a, False)
    parts["hand_%s_b.L" % name] = finger(*b, True)

mats = {}
for name in (STEEL, GUN, RUBBER, GOLD, GLOW):
    m = mats[name] = bpy.data.materials.new(name)
    m.use_nodes = True
total = 0
for bone, p in parts.items():
    me = bpy.data.meshes.new(bone)
    bmesh.ops.triangulate(p.bm, faces=p.bm.faces)
    p.bm.to_mesh(me)
    total += len(me.polygons)
    me.set_sharp_from_angle(angle=math.radians(46))
    for name in p.mats:
        me.materials.append(mats[name])
    me.color_attributes.active_color = me.color_attributes["Col"]
    ob = bpy.data.objects.new("b__" + bone.replace(".L", "_L"), me)
    bpy.context.collection.objects.link(ob)
print("TRIANGLES", total, {k: len(v.bm.faces) for k, v in parts.items()})
assert total <= 12000, total  # tests/test_fx.gd holds it to this
wear()
bpy.ops.export_scene.gltf(filepath=os.path.join(HERE, "blaster.glb"), export_format="GLB", export_apply=True,
                          export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="EXPORT")
