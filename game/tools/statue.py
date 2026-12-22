"""blender -b -P tools/statue.py : extrude assets/tex/logo.png into assets/models/statue.glb.
Three layers (black diamond, white inlay, glowing blue dollar-S), 5 m tall, base at origin, front = +Z in Godot."""
import os
import numpy as np
import bpy

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
img = bpy.data.images.load(os.path.join(GAME, "assets/tex/logo.png"))
W, H = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)  # row 0 = bottom
r, g, b, a = px[..., 0], px[..., 1], px[..., 2], px[..., 3]
solid = a > 0.93
white = solid & (np.minimum(np.minimum(r, g), b) > 0.86)
blue = solid & (b - r > 0.25) & (b > 0.45)


def contours(mask):
    m = np.pad(mask, 1).astype(np.uint8)
    code = m[:-1, :-1] | (m[:-1, 1:] << 1) | (m[1:, 1:] << 2) | (m[1:, :-1] << 3)
    # edge midpoints of a cell, doubled coordinates
    B, R, T, L = (1, 0), (2, 1), (1, 2), (0, 1)
    table = {1: [(L, B)], 2: [(B, R)], 3: [(L, R)], 4: [(R, T)], 5: [(L, T), (R, B)], 6: [(B, T)], 7: [(L, T)],
             8: [(T, L)], 9: [(T, B)], 10: [(B, L), (T, R)], 11: [(T, R)], 12: [(R, L)], 13: [(R, B)], 14: [(B, L)]}
    nxt = {}
    ys, xs = np.nonzero((code != 0) & (code != 15))
    for y, x in zip(ys.tolist(), xs.tolist()):
        for s, e in table[int(code[y, x])]:
            nxt[(2 * x + s[0], 2 * y + s[1])] = (2 * x + e[0], 2 * y + e[1])
    loops = []
    while nxt:
        start, cur = nxt.popitem()
        loop = [start]
        while cur != start and cur in nxt:
            loop.append(cur)
            cur = nxt.pop(cur)
        loops.append(np.array(loop, dtype=np.float64) / 2.0 - 0.5)
    return loops


def simplify(p, eps=1.3):
    def dp(q):
        if len(q) < 3:
            return q
        d = q[-1] - q[0]
        n = np.hypot(*d)
        v = q - q[0]
        dist = np.abs(d[0] * v[:, 1] - d[1] * v[:, 0]) / n if n > 1e-9 else np.hypot(v[:, 0], v[:, 1])
        i = int(np.argmax(dist))
        if dist[i] <= eps:
            return q[[0, -1]]
        return np.vstack([dp(q[: i + 1])[:-1], dp(q[i:])])

    far = int(np.argmax(((p - p[0]) ** 2).sum(1)))
    return np.vstack([dp(p[: far + 1])[:-1], dp(np.vstack([p[far:], p[:1]]))[:-1]])


def area(p):
    return abs(np.dot(p[:, 0], np.roll(p[:, 1], 1)) - np.dot(p[:, 1], np.roll(p[:, 0], 1))) / 2


ys, xs = np.nonzero(solid)
scale = 5.0 / (ys.max() - ys.min())
cx, y0 = (xs.max() + xs.min()) / 2.0, ys.min()

bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, rgb, metal, rough, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n = m.node_tree.nodes["Principled BSDF"]
    n.inputs["Base Color"].default_value = (*rgb, 1)
    n.inputs["Metallic"].default_value = metal
    n.inputs["Roughness"].default_value = rough
    if emit:
        n.inputs["Emission Color"].default_value = (*rgb, 1)
        n.inputs["Emission Strength"].default_value = emit
    return m


def layer(name, mask, z0, z1, mat, bevel):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "2D"
    cu.fill_mode = "BOTH"
    for loop in contours(mask):
        if area(loop) < 300:
            continue
        p = simplify(loop)
        sp = cu.splines.new("POLY")
        sp.points.add(len(p) - 1)
        for i, (x, y) in enumerate(p):
            sp.points[i].co = ((x - cx) * scale, (y - y0) * scale, 0, 1)
        sp.use_cyclic_u = True
    cu.extrude = (z1 - z0) / 2 - bevel
    cu.bevel_depth = bevel
    cu.offset = -bevel
    cu.bevel_resolution = 1
    ob = bpy.data.objects.new(name, cu)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.convert(target="MESH")
    ob = bpy.context.active_object
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    ob.location.z = (z0 + z1) / 2
    bpy.ops.object.transform_apply(location=True)
    ob.rotation_euler.x = np.pi / 2  # logo stands up, front faces Blender -Y = glTF +Z
    bpy.ops.object.transform_apply(rotation=True)
    ob.select_set(False)
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


tris = layer("diamond", solid, -0.3, 0.26, material("black", (0.008, 0.01, 0.016), 0.85, 0.22), 0.03)
tris += layer("inlay", white, 0.2, 0.34, material("white", (0.6, 0.66, 0.76), 0.2, 0.4, 0.0), 0.015)
tris += layer("dollar", blue, 0.26, 0.5, material("blue", (0.0, 0.13, 0.62), 0.3, 0.25, 0.22), 0.025)


def rim(z, radius, mat):
    """Glowing tube round the silhouette so the black diamond reads at night."""
    cu = bpy.data.curves.new("rim", "CURVE")
    cu.dimensions = "3D"
    for loop in contours(solid):
        if area(loop) < 20000:
            continue
        p = simplify(loop, 1.8)
        sp = cu.splines.new("POLY")
        sp.points.add(len(p) - 1)
        for i, (x, y) in enumerate(p):
            sp.points[i].co = ((x - cx) * scale, (y - y0) * scale, z, 1)
        sp.use_cyclic_u = True
    cu.bevel_depth = radius
    cu.bevel_resolution = 0
    ob = bpy.data.objects.new("rim", cu)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.convert(target="MESH")
    ob = bpy.context.active_object
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    ob.rotation_euler.x = np.pi / 2
    bpy.ops.object.transform_apply(rotation=True)
    ob.select_set(False)
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


glow = material("rim", (0.01, 0.35, 1.0), 0.0, 0.4, 1.4)
tris += rim(0.27, 0.035, glow) + rim(-0.31, 0.035, glow)
print("STATUE TRIS", tris)
bpy.ops.export_scene.gltf(filepath=os.path.join(GAME, "assets/models/statue.glb"), export_format="GLB")
