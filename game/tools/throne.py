"""Baron Voss's war throne and the arena's props: generated sculpts cut, fitted and joined with hard-surface
parts made here. blender -b --factory-startup --python-exit-code 1 --python tools/throne.py -- <folder with the sculpts> [throne|props]
Writes assets/models/throne.glb and assets/models/arena_props.glb. Node names: see the lists at the bottom.
Sculpts: seat, boar, pod, hull, coupling, brazier (.glb), made for this game, kept outside the repository."""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

SRC, WHAT = (sys.argv[sys.argv.index("--") + 1:] + ["", ""])[:2]
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models")
rng = np.random.default_rng(84)
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)

# everything below is written in the game's axes (x right, y up, -z ahead) and turned into Blender's here
G = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def g(x, y, z):
    return Vector((x, -z, y))


# ---------------------------------------------------------------- textures

def smooth(a, r):
    f = np.fft.rfft2(a)
    y, x = np.fft.fftfreq(a.shape[0])[:, None], np.fft.rfftfreq(a.shape[1])[None]
    return np.fft.irfft2(f * np.exp(-2 * (np.pi * r) ** 2 * (x * x + y * y)), a.shape)


def noise(n, r):
    a = smooth(rng.standard_normal((n, n)), r)
    return (a - a.mean()) / a.std()


def picture(name, rgb, data=False):
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False, is_data=data)
    px = np.ones((h, w, 4), np.float32)
    px[:, :, :3] = np.clip(rgb, 0, 1)
    img.pixels.foreach_set(px.ravel())
    img.pack()
    return img


def pixels(img):
    a = np.empty(img.size[0] * img.size[1] * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(img.size[1], img.size[0], 4)[:, :, :3]


def shrink(a, n):
    while a.shape[0] > n:
        a = (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) / 4
    return a


def material(name, base, normal, orm, glow=None, strength=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t = m.node_tree
    b = t.nodes["Principled BSDF"]
    def tex(img):
        n = t.nodes.new("ShaderNodeTexImage")
        n.image = img
        return n
    t.links.new(tex(base).outputs[0], b.inputs["Base Color"])
    if normal:
        k = t.nodes.new("ShaderNodeNormalMap")
        t.links.new(tex(normal).outputs[0], k.inputs["Color"])
        t.links.new(k.outputs[0], b.inputs["Normal"])
    if orm:
        s = t.nodes.new("ShaderNodeSeparateColor")
        t.links.new(tex(orm).outputs[0], s.inputs[0])
        t.links.new(s.outputs[1], b.inputs["Roughness"])
        t.links.new(s.outputs[2], b.inputs["Metallic"])
    if glow:
        t.links.new(tex(glow).outputs[0], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = strength
    return m


def lamp_material(name, color, strength):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[c * 0.3 for c in color], 1)
    b.inputs["Roughness"].default_value = 0.4
    b.inputs["Emission Color"].default_value = (*color, 1)
    b.inputs["Emission Strength"].default_value = strength
    return m


def trim_sheet():
    """Two tiling metals for what is modelled here: [worn gold, dark forged iron]."""
    n = 1024
    out = []
    for gold in (True, False):
        broad, mid, fine = noise(n, 70), noise(n, 10), noise(n, 1.3)
        scratch = np.zeros((n, n))
        for _ in range(170 if gold else 110):
            x, y, a, long = rng.integers(n), rng.integers(n), rng.normal(0.6, 0.5), int(rng.uniform(10, 90))
            t = np.arange(long)
            scratch[(y + t * math.sin(a)).astype(int) % n, (x + t * math.cos(a)).astype(int) % n] = rng.uniform(0.2, 1)
        scratch = np.clip(smooth(scratch, 0.6) * 2.0, 0, 1)
        dents = np.clip(-noise(n, 26) - 0.9, 0, 1.5)
        pits = np.clip(mid - 1.7, 0, 1)
        dirt = np.clip(0.4 + broad * 0.3 + mid * 0.1 + dents * 0.3, 0, 1)
        if gold:
            base = np.array((0.9, 0.57, 0.18)) * (1 - 0.5 * dirt[..., None]) * (1 - 0.6 * pits[..., None]) + scratch[..., None] * 0.08
            rough, metal = 0.25 + 0.3 * dirt + 0.3 * pits, 1 - 0.6 * pits
        else:
            base = np.array((0.05, 0.047, 0.056)) * (1 + 0.22 * broad[..., None] + 0.08 * fine[..., None]) + scratch[..., None] * 0.07
            rough, metal = 0.44 + 0.12 * dirt - 0.12 * scratch + 0.03 * fine, np.full((n, n), 0.8)
        h = -pits * 1.2 - scratch * 0.5 + fine * 0.07 + mid * 0.2 - dents * 2.5
        gx, gy = np.roll(h, -1, 1) - np.roll(h, 1, 1), np.roll(h, -1, 0) - np.roll(h, 1, 0)
        nrm = np.dstack([-gx * 0.4, -gy * 0.4, np.ones_like(h)])
        nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
        t = "gold" if gold else "iron"
        out.append(material("throne_" + t, picture(t + "_base", np.clip(base, 0, 1) ** (1 / 2.2)), picture(t + "_normal", nrm * 0.5 + 0.5, True),
                            picture(t + "_orm", np.dstack([np.ones_like(rough), rough, metal]), True)))
    return out


# ---------------------------------------------------------------- shapes

def mesh_object(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat if not isinstance(mat, list) else mat[0])
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def finish(ob, mat, half, bevel=0.012, scale=0.8):
    """Bevelled edges with clean normals, box-mapped. `mat` is a lamp, or the pair of metals: gold 0, iron 1."""
    if isinstance(mat, list):
        ob.data.materials[0] = mat[half]
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bmesh_clean(ob)
    if bevel:
        m = ob.modifiers.new("b", "BEVEL")
        m.width, m.segments, m.limit_method, m.angle_limit = bevel, 2, "ANGLE", math.radians(35)
        bpy.ops.object.modifier_apply(modifier="b")
    w = ob.modifiers.new("w", "WEIGHTED_NORMAL")
    w.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier="w")
    uv = ob.data.uv_layers.new(name="UVMap").data
    off = rng.uniform(0, 1, 2)
    for p in ob.data.polygons:
        a = max(range(3), key=lambda k: abs(p.normal[k]))
        i, k = [q for q in range(3) if q != a]
        for l in p.loop_indices:
            v = ob.data.vertices[ob.data.loops[l].vertex_index].co
            uv[l].uv = (v[i] * scale + off[0], v[k] * scale + off[1])
    return ob


def bmesh_clean(ob):
    """Discs are rings with no hole: weld their middles."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    for p in ob.data.polygons:
        p.use_smooth = True


def slab(name, outline, z, thick, mat, half, bevel=0.012, taper=1.0):
    """A plate: outline in x, y at depth z (its front), `thick` toward the back."""
    bm = bmesh.new()
    front = [bm.verts.new(g(x, y, z)) for x, y in outline]
    cx, cy = np.mean([p[0] for p in outline]), np.mean([p[1] for p in outline])
    back = [bm.verts.new(g(cx + (x - cx) * taper, cy + (y - cy) * taper, z + thick)) for x, y in outline]
    n = len(outline)
    bm.faces.new(front)
    bm.faces.new(back[::-1])
    for i in range(n):
        bm.faces.new((front[i], back[i], back[(i + 1) % n], front[(i + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(mesh_object(name, bm, mat), mat, half, bevel)


def tube(name, points, radius, mat, half, sides=10):
    pts = [np.array(p, float) for p in points]
    # a soft curve through the points
    fine = []
    for i in range(len(pts) - 1):
        a, b, c, d = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for t in np.linspace(0, 1, 7)[:-1]:
            fine.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    fine.append(pts[-1])
    bm = bmesh.new()
    rows = []
    for i, p in enumerate(fine):
        d = fine[min(i + 1, len(fine) - 1)] - fine[max(i - 1, 0)]
        d /= np.linalg.norm(d)
        x = np.cross(d, (0, 0, 1.0) if abs(d[2]) < 0.9 else (1.0, 0, 0))
        x /= np.linalg.norm(x)
        y = np.cross(d, x)
        r = radius * (1.0 + 0.16 * (i % 2))  # corrugated hose
        rows.append([bm.verts.new(g(*(p + (x * math.cos(a) + y * math.sin(a)) * r))) for a in np.linspace(0, 2 * math.pi, sides, endpoint=False)])
    for a, b in zip(rows, rows[1:]):
        for k in range(sides):
            bm.faces.new((a[k], b[k], b[(k + 1) % sides], a[(k + 1) % sides]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(mesh_object(name, bm, mat), mat, half, 0)


def ring(name, r, w, h, mat, half, teeth=0, axis="y", sides=48, bevel=0.006):
    """A flat band: inner radius r, width w, height h; every other segment thicker when it has teeth."""
    bm = bmesh.new()
    rows = []
    for i in range(sides):
        a = 2 * math.pi * i / sides
        out = r + w * (1.35 if teeth and (i * teeth // sides) % 2 else 1.0)
        rows.append([])
        for rad, y in ((r, -h / 2), (out, -h / 2), (out, h / 2), (r, h / 2)):
            p = (rad * math.cos(a), y, rad * math.sin(a)) if axis == "y" else (rad * math.cos(a), rad * math.sin(a), y)
            rows[-1].append(bm.verts.new(g(*p)))
    for i in range(sides):
        a, b = rows[i], rows[(i + 1) % sides]
        for k in range(4):
            bm.faces.new((a[k], b[k], b[(k + 1) % 4], a[(k + 1) % 4]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(mesh_object(name, bm, mat), mat, half, bevel)


def move(ob, at=(0, 0, 0), scale=(1, 1, 1), yaw=0.0, pitch=0.0, roll=0.0):
    """Bake a placement into the vertices, in game axes: scale, roll, pitch, yaw, then shift."""
    s = Matrix.Diagonal((*scale, 1))
    r = Matrix.Rotation(yaw, 4, "Y") @ Matrix.Rotation(pitch, 4, "X") @ Matrix.Rotation(roll, 4, "Z")
    m = G @ Matrix.Translation(Vector(at)) @ r @ s @ G.inverted()
    ob.data.transform(m)
    if m.determinant() < 0:
        ob.data.flip_normals()
    ob.data.update()
    return ob


def join(name, parts, origin=(0, 0, 0), parent=None):
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    ob = parts[0]
    ob.name = ob.data.name = name
    o = g(*origin)
    ob.data.transform(Matrix.Translation(-o))
    ob.location = o
    if parent:
        ob.parent = parent
        ob.location = o - parent.location
    return ob


def empty(name, at, pitch=0.0, parent=None):
    ob = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(ob)
    ob.matrix_world = G @ Matrix.Translation(Vector(at)) @ Matrix.Rotation(pitch, 4, "X") @ G.inverted()
    if parent:
        ob.parent = parent
        ob.location = ob.location - parent.location
    return ob


# ---------------------------------------------------------------- the sculpts

def sculpt(name, tris, size, hot=None, strength=2.2):
    """Import, thin out, shrink the maps, light what is painted as glowing. Faces -z, stands on y 0."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    ob = next(o for o in new if o.type == "MESH")
    ob.data.transform(ob.matrix_world)
    ob.parent = None
    ob.matrix_world = Matrix.Identity(4)
    for o in new:
        if o != ob:
            bpy.data.objects.remove(o)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    nodes = ob.data.materials[0].node_tree.nodes
    b = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")

    def source(socket):
        n = b.inputs[socket].links[0].from_node
        while n.type != "TEX_IMAGE":
            n = next(i for i in n.inputs if i.links).links[0].from_node
        return pixels(n.image)
    base, normal, orm = source("Base Color"), source("Normal"), source("Roughness")
    base, orm = shrink(base, size), shrink(orm, size)
    normal = shrink(normal, size)
    mx, mn = base.max(2), base.min(2)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    r_, g_, b_ = base[..., 0], base[..., 1], base[..., 2]
    if hot == "orange":
        lit = np.clip((sat - 0.68) / 0.12, 0, 1) * np.clip((r_ - 0.62) / 0.15, 0, 1) * (r_ > g_ * 1.35)
    elif hot == "cyan":
        lit = np.clip((mx - 0.62) / 0.12, 0, 1) * np.clip((g_ - r_ * 1.1) / 0.05, 0, 1)
    else:
        lit = None
    glow = None
    if lit is not None:
        lit = smooth(lit, 1.0)
        tint = np.array((1.0, 0.36, 0.06)) if hot == "orange" else np.array((0.2, 0.75, 1.0))
        glow = picture(name + "_glow", shrink((base * 0.35 + tint * 0.65) * np.clip(lit, 0, 1)[..., None], size // 2))
        print("  %s: %.2f%% of the skin glows" % (name, lit.mean() * 100))
    orm[..., 0] = 1.0
    # the generator leaves lacquer and iron mirror smooth: weather has been at them
    orm[..., 1] = np.clip(orm[..., 1] * 0.85 + 0.16, 0.22, 1.0)
    ob.data.materials.clear()
    ob.data.materials.append(material(name, picture(name + "_base", base), picture(name + "_normal", normal, True), picture(name + "_orm", orm, True), glow, strength))
    m = ob.modifiers.new("d", "DECIMATE")
    m.ratio = tris / len(ob.data.polygons)
    bpy.ops.object.modifier_apply(modifier="d")
    for p in ob.data.polygons:
        p.use_smooth = True
    print("  %s: %d tris, maps %d" % (name, len(ob.data.polygons), size))
    # the generator faces +z of glTF; the game's ahead is -z
    ob.data.transform(Matrix.Rotation(math.pi, 4, "Z"))
    ob.data.update()
    return ob


def coords(ob):
    a = np.empty(len(ob.data.vertices) * 3)
    ob.data.vertices.foreach_get("co", a)
    a = a.reshape(-1, 3)
    return np.stack([a[:, 0], a[:, 2], -a[:, 1]], axis=1)  # game axes


def cut(ob, gone):
    """Drop the vertices for which gone(x, y, z) holds."""
    p = coords(ob)
    kill = gone(p[:, 0], p[:, 1], p[:, 2])
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in np.where(kill)[0]], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def copy(ob):
    c = ob.copy()
    c.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(c)
    return c


def drop_onto(ob, x, z, top=9.0):
    """Height of the surface under a point."""
    dg = bpy.context.evaluated_depsgraph_get()
    hit = BVHTree.FromObject(ob, dg).ray_cast(g(x, top, z), Vector((0, 0, -1)))
    return hit[0].z if hit[0] else None


# ---------------------------------------------------------------- the throne

def throne():
    trim = trim_sheet()
    lamp = lamp_material("throne_glow", (1.0, 0.34, 0.05), 3.0)
    seat = sculpt("seat", 26000, 2048, "orange")
    boar = sculpt("boar", 16000, 2048, "orange", 3.0)
    pod = sculpt("pod", 17000, 2048, "orange")
    hull = sculpt("hull", 24000, 2048, "orange")

    # the seat: its cushion lands where the old box was, 0.73 above the deck's middle
    p = coords(seat)
    cushion = drop_onto(seat, 0.0, 0.5 * (p[:, 2].min() + p[:, 2].max()) - 0.06)
    k = (0.73 - 0.12) / cushion
    print("  cushion %.3f, scale %.2f, back top %.2f, width %.2f" % (cushion, k, 0.12 + p[:, 1].max() * k, np.ptp(p[:, 0]) * k))
    move(seat, (-(p[:, 0].min() + p[:, 0].max()) * 0.5 * k, 0.12, 1.02 - p[:, 2].max() * k), (k, k, k))
    # Voss is a big man: the back rises over his head, above the armrests only
    v = np.empty(len(seat.data.vertices) * 3)
    seat.data.vertices.foreach_get("co", v)
    v = v.reshape(-1, 3)
    v[:, 2] = np.where(v[:, 2] > 1.3, 1.3 + (v[:, 2] - 1.3) * 1.55, v[:, 2])
    seat.data.vertices.foreach_set("co", v.ravel())
    seat.data.update()
    back_top = float(v[:, 2].max())

    # the deck, flattened so that it clears the floor when he rams; its own spike goes, the boar takes the prow
    p = coords(hull)
    deck = p[p[:, 1] > p[:, 1].max() - 0.03]
    edge = float(deck[:, 2].min())
    cut(hull, lambda x, y, z: z < edge - 0.01)
    k = 2.76 / np.ptp(deck[:, 0])
    top = float(np.percentile(deck[:, 1], 90))
    tall = 0.5
    move(hull, (-(deck[:, 0].min() + deck[:, 0].max()) * 0.5 * k, 0.13 - top * k * tall, 0.12 - (deck[:, 2].min() + deck[:, 2].max()) * 0.5 * k), (k, k * tall, k))
    front = float(coords(hull)[:, 2].min())
    print("  deck front %.2f, belly %.2f" % (front, coords(hull)[:, 1].min()))
    parts = [hull]
    # engine cradle and hoses under and behind the seat
    parts.append(slab("cradle", [(-0.78, 0.1), (0.78, 0.1), (0.66, 0.34), (-0.66, 0.34)], 0.98, 0.26, trim, 1, 0.02, 0.86))
    for s in (-1, 1):
        parts.append(tube("hose", [(s * 0.5, 1.5, 1.05), (s * 0.95, 1.25, 1.3), (s * 1.25, 0.5, 1.15), (s * 1.5, 0.12, 0.85)], 0.045, trim, 1))
        parts.append(tube("hose", [(s * 0.35, 1.1, 1.05), (s * 0.8, 0.8, 1.34), (s * 1.2, 0.25, 1.2), (s * 1.52, 0.0, 0.7)], 0.032, trim, 0))
        parts.append(tube("hose", [(s * 0.3, -0.05, front + 0.35), (s * 0.7, -0.24, -1.0), (s * 1.25, -0.2, -0.55), (s * 1.5, -0.12, -0.15)], 0.035, trim, 1))
        # stub wing carrying the engine
        parts.append(slab("pylon", [(s * 1.0, 0.06), (s * 1.62, 0.02), (s * 1.62, -0.16), (s * 1.0, -0.2)], -0.12, 0.62, trim, 1, 0.025))
        parts.append(slab("pylon", [(s * 1.05, 0.09), (s * 1.5, 0.05), (s * 1.5, -0.0), (s * 1.05, 0.02)], -0.16, 0.7, trim, 0, 0.015))
    parts.append(slab("neck", [(-0.36, 0.1), (0.36, 0.1), (0.3, -0.32), (-0.3, -0.32)], front - 0.16, 0.5, trim, 1, 0.03))
    parts.append(move(ring("belly", 0.54, 0.035, 0.05, lamp, 0, 0), (0, -0.25, 0.1)))
    parts.append(move(ring("belly", 0.44, 0.095, 0.09, trim, 1, 0, bevel=0.02), (0, -0.25, 0.1)))
    parts.append(move(ring("belly", 0.58, 0.12, 0.11, trim, 1, 18, bevel=0.012), (0, -0.25, 0.1)))
    join("hull", parts)
    join("seat", [seat])

    # boar heads: a big one on the prow, two on the shoulders of the back
    p = coords(boar)
    mid = (0.5 * (p[:, 0].min() + p[:, 0].max()), 0.5 * (p[:, 1].min() + p[:, 1].max()), p[:, 2].max())
    move(boar, (-mid[0], -mid[1], -mid[2]))
    small = copy(boar)
    m = small.modifiers.new("d", "DECIMATE")
    m.ratio = 0.4
    bpy.context.view_layer.objects.active = small
    bpy.ops.object.modifier_apply(modifier="d")
    other = copy(small)
    join("head_F", [move(boar, (0, -0.04, front + 0.02), (0.86, 0.8, 0.82))], (0, -0.04, front))
    for ob, s, n in ((small, -1, "head_L"), (other, 1, "head_R")):
        at = (s * 0.6, back_top - 0.18, 0.86)
        join(n, [move(ob, at, (0.5, 0.5, 0.42), yaw=-s * 0.32)], at)

    # engines
    p = coords(pod)
    cx, cy = 0.5 * (p[:, 0].min() + p[:, 0].max()), None
    barrel = p[np.abs(p[:, 0] - cx) < 0.12]
    cy = 0.5 * (barrel[:, 1].min() + barrel[:, 1].max())
    move(pod, (-cx, -cy, -0.5 * (p[:, 2].min() + p[:, 2].max())))
    p = coords(pod)
    arm = p[np.abs(p[:, 0]) > 0.24]
    arm = (float(np.median(arm[:, 1][np.abs(arm[:, 0]) < 0.3])), float(np.median(arm[:, 2])))
    cut(pod, lambda x, y, z: (np.abs(x) > 0.212))  # the generator hung a pylon on both flanks
    k = 1.86
    nose = float(p[:, 2].min()) * k
    tail = float(p[:, 2].max()) * k
    for s, n in ((-1, "L"), (1, "R")):
        at = (s * 1.74, -0.06, 0.2)
        body = move(copy(pod), at, (k * -s, k, k))
        glow = move(ring("fire", 0.0, 0.2, 0.05, lamp, 0, 0, "z", 24, 0), (at[0], at[1], at[2] + tail - 0.1))
        band = move(ring("band", 0.352, 0.03, 0.08, trim, 0, 12, "z", 48), (at[0], at[1], at[2] - 0.34))
        band2 = move(ring("band", 0.335, 0.03, 0.05, trim, 0, 0, "z", 48), (at[0], at[1], at[2] + 0.48))
        caps = [glow, band, band2]
        for q in (-1, 1):  # bearing caps where the generator's pylons were
            for r1, wide, out_, half in ((0.0, 0.15, 0.06, 1), (0.105, 0.03, 0.09, 0), (0.0, 0.05, 0.1, 0)):
                caps.append(move(ring("cap", r1, wide, out_, trim, half, 0, "z", 28, 0.01), (at[0] + q * 0.385, at[1] + arm[0] * k, at[2] + arm[1] * k), yaw=math.pi / 2))
        body = join("pod_" + n, [body] + caps, at)
        blades = []
        for i in range(13):
            a = 2 * math.pi * i / 13
            b = slab("blade", [(-0.018, 0.05), (0.03, 0.05), (0.052, 0.235), (-0.03, 0.235)], -0.01, 0.02, trim, 1, 0.004)
            blades.append(move(move(b, yaw=0.62), (at[0], at[1], at[2] + nose + 0.1), roll=a))
        hub = move(ring("hub", 0.0, 0.07, 0.12, trim, 0, 0, "z", 20, 0.02), (at[0], at[1], at[2] + nose + 0.07))
        join("fan_" + n, blades + [hub], (at[0], at[1], at[2] + nose + 0.1), body)
        empty("jet_" + n, (at[0], at[1], at[2] + tail - 0.05), 0.0, body)  # not turned: fire leaves toward +z
    bpy.data.objects.remove(pod)

    # blade fans behind the back: forged pinions, gold edge on black iron
    for s, n in ((-1, "L"), (1, "R")):
        parts = []
        for i, (long, lean) in enumerate(((2.75, 0.24), (2.35, 0.5), (1.85, 0.78), (1.35, 1.07))):
            w = 0.15 - i * 0.012
            edge_ = [(-w, 0.0), (w * 0.8, 0.0), (w * 1.15, long * 0.55), (w * 0.35, long * 0.93), (-w * 0.25, long), (-w * 0.9, long * 0.62)]
            core = [(x * 0.62, 0.1 + y * 0.86) for x, y in edge_]
            b1 = slab("pinion", edge_, 0.0, 0.05, trim, 0, 0.014, 0.9)
            b2 = slab("pinion", core, -0.022, 0.06, trim, 1, 0.01, 0.94)
            line = slab("pinion", [(-0.012, long * 0.2), (0.012, long * 0.2), (0.008, long * 0.78), (-0.008, long * 0.78)], -0.03, 0.02, lamp, 0, 0.002)
            rib = slab("pinion", [(-0.03, 0.05), (0.03, 0.05), (0.014, long * 0.86), (-0.014, long * 0.86)], 0.045, 0.03, trim, 1, 0.008)
            for b in (b1, b2, line, rib):
                parts.append(move(move(b, scale=(s, 1, 1)), (s * (0.5 + i * 0.12), 0.75 - i * 0.12, 1.1 + i * 0.05), roll=-s * lean, pitch=0.06))
        parts.append(move(ring("boss", 0.0, 0.2, 0.12, trim, 0, 10, "z", 40, 0.02), (s * 0.62, 0.72, 1.2)))
        join("wing_" + n, parts, (s * 0.62, 0.72, 1.12))

    # the V: a slab with a gold frame, engraved and lit, on two struts bolted to the back
    outer = [(-0.74, 1.3), (-0.4, 1.3), (0.0, 0.42), (0.4, 1.3), (0.74, 1.3), (0.16, 0.0), (-0.16, 0.0)]
    inner = [(-0.63, 1.235), (-0.445, 1.235), (0.0, 0.26), (0.445, 1.235), (0.63, 1.235), (0.115, 0.065), (-0.115, 0.065)]
    line = [(-0.565, 1.19), (-0.515, 1.19), (0.0, 0.15), (0.515, 1.19), (0.565, 1.19), (0.035, 0.105), (-0.035, 0.105)]
    parts = [slab("v", outer, 0.0, 0.17, trim, 0, 0.022), slab("v", inner, -0.02, 0.1, trim, 1, 0.012), slab("v", line, -0.032, 0.06, lamp, 0, 0.003)]
    for s in (-1, 1):
        for t in np.linspace(0.04, 0.96, 9):
            x, y = 0.155 + (0.7 - 0.155) * t, 0.04 + 1.23 * t
            parts.append(move(ring("rivet", 0.0, 0.014, 0.03, trim, 0, 0, "z", 8, 0.003), (s * x, y, 0.0)))
    parts.append(slab("v", [(-0.6, 1.2), (-0.44, 1.2), (0.0, 0.25), (0.44, 1.2), (0.6, 1.2), (0.1, 0.09), (-0.1, 0.09)], 0.14, 0.05, trim, 1, 0.012))
    for o in parts:
        move(o, (0, back_top - 0.02, 0.94))
    for s in (-1, 1):
        parts.append(slab("strut", [(s * 0.1, back_top - 0.55), (s * 0.24, back_top - 0.55), (s * 0.3, back_top + 0.42), (s * 0.2, back_top + 0.42)], 1.06, 0.07, trim, 1, 0.012))
        parts.append(move(ring("bolt", 0.0, 0.035, 0.05, trim, 0, 0, "z", 6, 0.006), (s * 0.17, back_top - 0.42, 1.15)))
    join("crest", parts, (0, back_top, 1.0))
    empty("lamp_belly", (0, -0.75, 0))


# ---------------------------------------------------------------- the arena

def props():
    trim = trim_sheet()
    blue = lamp_material("coupling_glow", (0.1, 0.62, 1.0), 3.0)
    gold = lamp_material("arena_glow", (1.0, 0.62, 0.12), 2.0)
    c = sculpt("coupling", 9000, 1024, "cyan")
    p = coords(c)
    k = 1.72
    ring_ = p[p[:, 1] > 0.5 * p[:, 1].max()]
    gap = 0.8 * p[:, 1].max()
    move(c, (-(ring_[:, 0].min() + ring_[:, 0].max()) * 0.5 * k, 1.15 - gap * k, -(ring_[:, 2].min() + ring_[:, 2].max()) * 0.5 * k), (k, k, k))
    base = join("coupling", [c])
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.2)
    core = mesh_object("core", bm, blue)
    for q in core.data.polygons:
        q.use_smooth = False
    core.data.transform(Matrix.Diagonal((1, 1, 1.75, 1)))
    core.data.transform(Matrix.Translation(g(0, 1.15, 0)))
    join("coupling_core", [core], (0, 1.15, 0), base)
    for i, r in enumerate((0.6, 0.8)):
        a = ring("r", r, 0.035, 0.05, trim, 1, 16, "y", 64, 0.005)
        b = ring("r", r - 0.012, 0.012, 0.022, blue, 0, 0, "y", 64, 0)
        for q in (a, b):
            q.data.transform(Matrix.Translation(g(0, 1.15, 0)))
        join("coupling_ring%d" % i, [a, b], (0, 1.15, 0), base)

    z = sculpt("brazier", 6000, 1024, "orange", 2.6)
    p = coords(z)
    k = 0.6 / p[:, 1].max()
    move(z, (0, 0, 0), (k, k, k))
    join("brazier", [z])

    parts = [ring("coin", 0.0, 0.31, 0.07, trim, 0, 0, "y", 48, 0.004), ring("rim", 0.285, 0.055, 0.1, trim, 0, 48, "y", 96, 0.004)]
    v = [(-0.19, 0.17), (-0.1, 0.17), (0.0, -0.06), (0.1, 0.17), (0.19, 0.17), (0.045, -0.18), (-0.045, -0.18)]
    for up in (0, math.pi):
        parts.append(move(slab("v", v, -0.05, 0.03, gold, 0, 0.005), pitch=math.pi / 2 + up))
    join("coin", parts)

    parts = [slab("shaft", [(-0.5, 0.2), (0.5, 0.2), (0.42, 3.3), (-0.42, 3.3)], -0.46, 0.92, trim, 1, 0.05)]
    for y, w, h in ((0.0, 0.65, 0.24), (3.24, 0.58, 0.22), (1.62, 0.54, 0.1)):
        parts.append(slab("band", [(-w, y), (w, y), (w, y + h), (-w, y + h)], -w, w * 2, trim, 0, 0.03))
        parts.append(slab("line", [(-w - 0.006, y + h * 0.42), (w + 0.006, y + h * 0.42), (w + 0.006, y + h * 0.58), (-w - 0.006, y + h * 0.58)], -w - 0.006, w * 2 + 0.012, gold, 0, 0))
    for side in range(4):
        parts.append(move(slab("v", [(x * 1.5, y * 1.7) for x, y in v], 0.0, 0.08, trim, 0, 0.012), (0.49 * math.sin(side * math.pi / 2), 2.5, 0.49 * math.cos(side * math.pi / 2)), yaw=side * math.pi / 2 + math.pi))
    join("pillar", parts)


def export(name):
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.data.validate(clean_customdata=False)
    count = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_animations=False, export_image_format="WEBP", export_image_quality=88, export_tangents=False)
    print("wrote %s: %d faces, %.1f MB, nodes %s" % (path, count, os.path.getsize(path) / 1e6, sorted(o.name for o in bpy.data.objects)))


if WHAT != "props":
    throne()
    export("throne")
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
if WHAT != "throne":
    props()
    export("arena_props")
