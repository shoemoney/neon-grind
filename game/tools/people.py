"""Bought people (Reallusion ActorCore: Party People 1 and 2, Catering Staff) onto the skeleton everybody here uses.

Also the gangs and Nova Security out of reallusion-swat-gangsters (FIGHT below).

  PEOPLE_SRC=/folder/with/the/packs blender -b --factory-startup --python-exit-code 1 -P tools/people.py -- WORK [kind ...]
  godot --headless --path . --script res://tools/people_pack.gd -- WORK [kind ...]     (then: the files the game loads)

The first step writes <kind>.json/.bin and pictures to WORK, the second turns them into assets/people_bought/<kind>.scn.
The packs are licensed: neither they nor anything made from them may be committed (assets/people_bought is git-ignored),
and without the folder the street is populated by our own sculpts. player/people.gd says who is who.

What happens to each: his own pictures from his own .fbm folder (every pack calls them Character_Diffuse.jpg), 101 bones
folded into our 17 plus two per hand, fingers half relaxed one by one, the atlas packed again so that face and hands get
two to three times the texels of a trouser leg, and four faces (blink, smile, open mouth, raised brows) as offsets."""
import glob
import hashlib
import json
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

SRC = os.environ.get("PEOPLE_SRC", "")
SIZE = 2048
# kind: (folder in the packs, colours of the maker's id map that are his top and his trousers, what our dye may replace)
CAST = {
    "ped20": ("party-m-0002", "Y", "M"), "ped21": ("party-m-0003", "G", "Y"), "ped22": ("party-m-0004", "G", "B"),
    "ped23": ("party-m-0005", "G", "M"), "ped24": ("party-m-0006", "G", "Y"), "ped25": ("party-m-0007", "G", "C"),
    "ped26": ("party-f-0002", "G", ""), "ped27": ("party-f-0003", "G", ""), "ped28": ("party-f-0004", "G", "B"),
    "ped29": ("party-f-0005", "G", ""), "ped30": ("party-f-0006", "G", ""), "ped31": ("party-f-0007", "G", "Y"),
    "ped32": ("party-f-0008", "G", ""),
    "ped33": ("uniform-f-0005", "B", "C"), "ped34": ("uniform-f-0006", "G", "B"), "ped35": ("uniform-m-0007", "G", "Y"),
    "ped36": ("uniform-m-0008", "G", "Y"), "ped37": ("uniform-m-0009", "G", "B"), "ped38": ("uniform-m-0010", "B", "Y"),
}
# The gangs and Nova Security (reallusion-swat-gangsters): kind: (folder, texture set he wears, set of the second look or None).
# Five sets come with each; 00 is the one in the .fbm. Their clothes are never dyed, so all cloth is one zone.
FIGHT = {
    "gang1": ("casual-m-0199", 0, 3), "gang2": ("casual-m-0200", 1, 0), "gang3": ("casual-m-0202", 0, 2), "gang4": ("casual-m-0201", 0, 1),
    "gang5": ("casual-m-0203", 0, 1), "gang6": ("casual-m-0204", 0, 1), "gang7": ("casual-f-0207", 0, 2),
    "nova1": ("service-m-0012", 0, None), "nova2": ("service-m-0015", 0, None), "nova3": ("service-m-0016", 0, None), "nova4": ("service-f-0012", 0, None),
    "nova5": ("service-m-0013", 0, None), "nova6": ("service-m-0014", 0, None), "nova7": ("service-m-0011", 1, None), "nova8": ("service-f-0011", 1, None),
}
MOST = 18000 # triangles: these come with 20,000 to 22,000, the street's people with less
ID = {"R": (1, 0, 0), "G": (0, 1, 0), "B": (0, 0, 1), "Y": (1, 1, 0), "M": (1, 0, 1), "C": (0, 1, 1)}
FACES = {"blink": {"Eyes_Blink": 1.0}, "smile": {"Mouth_Smile": 1.0, "Cheek_Raise_L": 0.5, "Cheek_Raise_R": 0.5},
         "open": {"Mouth_Open": 0.9}, "brows": {"Brow_Raise_L": 0.0, "Brow_Raise_Left": 1.0, "Brow_Raise_Right": 1.0}}
# Their shapes have other names, and nobody in a fight raises his brows: the fourth face is the one of anger and pain.
FIGHT_FACES = {"blink": {"Eye_Blink_L": 1.0, "Eye_Blink_R": 1.0}, "smile": {"Mouth_Smile_L": 1.0, "Mouth_Smile_R": 1.0, "Cheek_Raise_L": 0.5, "Cheek_Raise_R": 0.5},
               "open": {"Jaw_Open": 0.6, "V_Open": 0.4},
               "brows": {"Brow_Drop_L": 1.0, "Brow_Drop_R": 1.0, "Eye_Squint_L": 0.6, "Eye_Squint_R": 0.6, "Nose_Sneer_L": 0.7, "Nose_Sneer_R": 0.7,
                         "Mouth_Up_Upper_L": 0.5, "Mouth_Up_Upper_R": 0.5, "Mouth_Stretch_L": 0.35, "Mouth_Stretch_R": 0.35}}

BONES = ["hips", "spine", "chest", "neck", "head", "upper_arm.L", "forearm.L", "hand.L", "thigh.L", "shin.L", "foot.L",
         "upper_arm.R", "forearm.R", "hand.R", "thigh.R", "shin.R", "foot.R", "curl_a.L", "curl_b.L", "curl_a.R", "curl_b.R"]
PARENT = [-1, 0, 1, 2, 3, 2, 5, 6, 0, 8, 9, 2, 11, 12, 0, 14, 15, 7, 17, 13, 19]
# where each of our joints lies on theirs
JOINT = {"hips": "Hip", "spine": "Waist", "chest": "Spine02", "neck": "NeckTwist01", "head": "Head", "upper_arm": "Upperarm",
         "forearm": "Forearm", "hand": "Hand", "thigh": "Thigh", "shin": "Calf", "foot": "Foot"}


def ours(name):
    """Their bone -> [(ours, share)]. Shares where one of theirs lies between two of ours."""
    n = name.replace("CC_Base_", "")
    side = "." + n[0] if n[:2] in ("L_", "R_") else ""
    n = n[2:] if side else n
    if n in ("BoneRoot", "Hip", "Pelvis"):
        return [("hips", 1.0)]
    if n == "Waist":
        return [("spine", 1.0)]
    if n == "Spine01":
        return [("spine", 0.5), ("chest", 0.5)]
    if n in ("Spine02", "RibsTwist", "Breast", "Clavicle"):
        return [("chest", 1.0)]
    if n == "NeckTwist01":
        return [("neck", 1.0)]
    if n == "NeckTwist02":
        return [("neck", 0.7), ("head", 0.3)]
    for key, bone in (("Upperarm", "upper_arm"), ("Forearm", "forearm"), ("Elbow", "forearm"), ("Thigh", "thigh"), ("Calf", "shin"), ("Knee", "shin")):
        if n.startswith(key):
            return [(bone + side, 1.0)]
    if n.startswith("Foot") or "Toe" in n:
        return [("foot" + side, 1.0)]
    if n == "Hand" or n.startswith("Thumb"):
        return [("hand" + side, 1.0)]
    if n[:-1] in ("Index", "Mid", "Ring", "Pinky"):
        return [("curl_a" + side if n[-1] == "1" else "curl_b" + side, 1.0)]
    return [("head", 1.0)]


def take(ob, what, attr, width, kind=np.float32):
    out = np.empty(len(what) * width, kind)
    what.foreach_get(attr, out)
    return out.reshape(-1, width) if width > 1 else out


def thin(ob, most):
    """Fewer triangles everywhere but on the head: the face, its shapes and the eyes stay as they were made."""
    me = ob.data
    me.calc_loop_triangles()
    have = len(me.loop_triangles)
    if have <= most:
        return
    head = {g.index for g in ob.vertex_groups if ours(g.name) == [("head", 1.0)]}
    body = [v.index for v in me.vertices if sum(g.weight for g in v.groups if g.group in head) < 0.3]
    in_body = np.zeros(len(me.vertices), bool)
    in_body[body] = True
    open_ = sum(1 for t in me.loop_triangles if all(in_body[v] for v in t.vertices))
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="VERT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    me.vertices.foreach_set("select", in_body)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="VERT")
    bpy.ops.mesh.decimate(ratio=max(0.5, 1.0 - (have - most) / max(open_, 1)))
    bpy.ops.object.mode_set(mode="OBJECT")
    me.calc_loop_triangles()
    print("  %d triangles thinned to %d" % (have, len(me.loop_triangles)))


def read(path, shapes=FACES, most=0):
    """One mesh of everything he is made of, in metres, facing -y, z up."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path)
    if most:
        for o in [o for o in bpy.data.objects if o.type == "MESH"]:
            thin(o, most)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    M = np.array(arm.matrix_world)
    heads = {b.name: (M @ np.append(np.array(b.head_local), 1.0))[:3] for b in arm.data.bones}
    names = [b.name for b in arm.data.bones]
    parents = {b.name: b.parent.name if b.parent else None for b in arm.data.bones}
    parts, bodies, cloth = [], [], []
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        if "Tongue" in o.name:
            continue
        me = o.data
        if "Teeth" in o.name or "Base_Eye" in o.name: # 3,400 triangles nobody can count
            o.shape_key_clear()
            for m in [m for m in o.modifiers if m.type == "ARMATURE"]:
                o.modifiers.remove(m)
            d = o.modifiers.new("less", "DECIMATE")
            d.ratio = 0.3 if "Teeth" in o.name else 0.6
            keep = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
            me = bpy.data.meshes.new_from_object(keep)
        me.calc_loop_triangles()
        W = np.array(o.matrix_world)
        nm = np.linalg.inv(W[:3, :3]).T
        co = take(me, me.vertices, "co", 3) @ W[:3, :3].T + W[:3, 3]
        tri = take(me, me.loop_triangles, "vertices", 3, np.int32)
        loops = take(me, me.loop_triangles, "loops", 3, np.int32)
        normals = take(me, me.corner_normals, "vector", 3)[loops.ravel()] @ nm.T
        normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-9)
        uv = take(me, me.uv_layers[0].data, "uv", 2)[loops.ravel()]
        w = np.zeros((len(co), len(names)), np.float32)
        group = [names.index(g.name) if g.name in names else -1 for g in o.vertex_groups]
        for v in me.vertices:
            for g in v.groups:
                if group[g.group] >= 0:
                    w[v.index, group[g.group]] += g.weight
        faces = np.zeros((len(co), len(shapes), 3), np.float32)
        keys = me.shape_keys.key_blocks if me.shape_keys else []
        if len(keys) > 5:
            flat = take(me, keys[0].data, "co", 3)
            for f, mix in enumerate(shapes.values()):
                for key, amount in mix.items():
                    if key in keys and amount:
                        faces[:, f] += (take(me, keys[key].data, "co", 3) - flat) @ W[:3, :3].T * amount
        if "Game_Body" in o.name:
            bodies.append(len(parts))
        elif "Base_" not in o.name and not o.name.startswith(("Male", "Female", "Bow", "CC_")):
            cloth.append(len(parts))
        parts.append((o.name, co, tri, normals, uv, w, faces))
    for b in bodies:  # what lies under the clothes goes: it pokes through as soon as he moves, and nobody sees it otherwise
        name, co, tri, normals, uv, w, faces = parts[b]
        tree = [BVHTree.FromPolygons(parts[c][1].tolist(), parts[c][2].tolist()) for c in cloth]
        out = np.zeros((len(co), 3))
        np.add.at(out, tri.ravel(), normals)
        out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)
        under = np.array([any(t.ray_cast(Vector(c - n * 0.012), Vector(n), 0.024)[0] is not None for t in tree) for c, n in zip(co, out)], bool)
        stay = ~under[tri].all(axis=1)
        print("  %s: %d of %d triangles under the clothes" % (name, (~stay).sum(), len(tri)))
        three = np.repeat(stay, 3)
        parts[b] = (name, co, tri[stay], normals[three], uv[three], w, faces)
    base = 0
    out = [[] for _ in range(6)]
    for _n, co, tri, normals, uv, w, faces in parts:
        for i, a in enumerate((co, tri + base, normals, uv, w, faces)):
            out[i].append(a)
        base += len(co)
    co, tri, normals, uv, w, faces = [np.concatenate(a) for a in out]
    total = w.sum(axis=1, keepdims=True)
    w = np.where(total > 1e-6, w / np.maximum(total, 1e-6), np.eye(len(names))[names.index("CC_Base_Head")])
    return co.astype(float), tri, normals.astype(float), uv.astype(float), w.astype(float), faces.astype(float), names, parents, heads


def relax(co, tri, normals, w, names, parents, heads, apart):
    """A hand at rest: every finger bent a little more than the one before it, and the thumb turned in. The game adds to that.
    And feet a little apart and turned out (`apart` in degrees at the hip): they were scanned standing to attention."""
    turns = {n: np.eye(4) for n in names}
    for side, s in (("L", 1.0), ("R", -1.0)):  # his left is +x, he faces -y
        out = Matrix.Rotation(np.radians(-apart * s), 4, "Y")
        turns["CC_Base_%s_Thigh" % side] = np.array(out)
        turns["CC_Base_%s_Foot" % side] = np.array(out.inverted() @ Matrix.Rotation(np.radians(5.0 * s), 4, "Z"))
    for side in ("L", "R"):
        b = lambda n: heads["CC_Base_%s_%s" % (side, n)]
        along = b("Mid1") - b("Hand")
        along /= np.linalg.norm(along)
        across = b("Index1") - b("Pinky1")
        across -= along * (across @ along)
        across /= np.linalg.norm(across)
        palm = np.cross(across, along) * (1.0 if side == "R" else -1.0)
        if palm[2] > 0: # palms look down and in as they stand
            palm = -palm
        hinge = np.cross(along, palm)
        for f, (finger, bend) in enumerate((("Index", 5), ("Mid", 9), ("Ring", 13), ("Pinky", 15))):
            for k, more in enumerate((1.0, 1.5, 0.9)):
                turns["CC_Base_%s_%s%d" % (side, finger, k + 1)] = np.array(Matrix.Rotation(np.radians(bend * more), 4, hinge))
        turns["CC_Base_%s_Thumb1" % side] = np.array(Matrix.Rotation(np.radians(10), 4, hinge) @ Matrix.Rotation(np.radians(-10 if side == "L" else 10), 4, palm))
        turns["CC_Base_%s_Thumb2" % side] = np.array(Matrix.Rotation(np.radians(8), 4, hinge))
    full = {}

    def world(n):
        if n not in full:
            p = parents[n]
            up = world(p) if p in turns else np.eye(4)
            at, back = np.eye(4), np.eye(4)
            at[:3, 3], back[:3, 3] = heads[n], -heads[n]
            full[n] = up @ at @ turns[n] @ back
        return full[n]
    T = np.stack([world(n) for n in names])
    V = np.einsum("vb,bij->vij", w, T)
    moved = np.einsum("vij,vj->vi", V[:, :3, :3], co) + V[:, :3, 3]
    n2 = np.einsum("vij,vj->vi", V[tri.ravel()][:, :3, :3], normals)
    n2 /= np.linalg.norm(n2, axis=1, keepdims=True)
    h2 = {n: (world(parents[n]) if parents[n] in turns else np.eye(4))[:3] @ np.append(p, 1.0) for n, p in heads.items()}
    return moved, n2, h2


def islands(tri, uv):
    """Which piece of the atlas each triangle belongs to."""
    key = {}
    up = list(range(len(tri)))

    def root(a):
        while up[a] != a:
            up[a] = up[up[a]]
            a = up[a]
        return a
    quant = np.round(uv * 8192).astype(int).tolist()
    corners = tri.ravel().tolist()
    for i, (v, q) in enumerate(zip(corners, quant)):
        k = (v, q[0], q[1])
        t = i // 3
        if k in key:
            up[root(t)] = root(key[k])
        else:
            key[k] = t
    label = np.array([root(t) for t in range(len(tri))])
    return np.unique(label, return_inverse=True)[1]


def bake_scene(co, tri, uv_old, want):
    """Their triangles as a mesh with two sets of UV: where the picture is, and where it goes. Returns the new corners."""
    me = bpy.data.meshes.new("one")
    me.from_pydata(co.tolist(), [], tri.tolist())  # shared points: that is how the packer knows what belongs together
    old = me.uv_layers.new(name="old")
    old.data.foreach_set("uv", uv_old.ravel())
    new = me.uv_layers.new(name="new")
    new.data.foreach_set("uv", want.ravel())
    me.uv_layers.active = new
    new.active_render = True
    ob = bpy.data.objects.new("one", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(udim_source="CLOSEST_UDIM", rotate=False, scale=True, merge_overlap=False, margin_method="FRACTION", margin=0.0022, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    out = np.empty(len(tri) * 6, np.float32)
    me.uv_layers["new"].data.foreach_get("uv", out)
    return ob, out.reshape(-1, 2).astype(float)


def bake(ob, name, size, inputs, path, colour):
    """inputs: one picture, or three whose grey goes to red, green and blue."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "old"
    glow = nt.nodes.new("ShaderNodeEmission")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(glow.outputs[0], out.inputs[0])
    join = None
    if len(inputs) > 1:
        join = nt.nodes.new("ShaderNodeCombineColor")
        nt.links.new(join.outputs[0], glow.inputs["Color"])
    for i, img in enumerate(inputs):
        if isinstance(img, float):
            join.inputs[i].default_value = img
            continue
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        img.colorspace_settings.name = "sRGB" if colour else "Non-Color"
        nt.links.new(uv.outputs[0], t.inputs[0])
        nt.links.new(t.outputs[0], join.inputs[i] if join else glow.inputs["Color"])
    target = bpy.data.images.new(name, size, size, alpha=False)
    target.colorspace_settings.name = "sRGB" if colour else "Non-Color"
    node = nt.nodes.new("ShaderNodeTexImage")
    node.image = target
    nt.nodes.active = node
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 6
    sc.cycles.use_denoising = False
    sc.render.bake.margin = 10
    sc.render.bake.margin_type = "EXTEND"
    bpy.ops.object.bake(type="EMIT")
    target.filepath_raw = path
    target.file_format = "PNG"
    target.save()
    got = np.empty(size * size * 4, np.float32)
    target.pixels.foreach_get(got)
    bpy.data.images.remove(target)
    return got.reshape(size, size, 4)


def zones(maps, spec, folder):
    """Red skin, green top, blue trousers, green+blue hair, as everywhere here; the wet eye is black in a fourth picture."""
    pick = {}
    for name in ("ColorID", "RGBMask"):
        img = bpy.data.images.load(maps[name], check_existing=False)
        img.colorspace_settings.name = "Non-Color"
        img.scale(SIZE, SIZE)
        a = np.empty(SIZE * SIZE * 4, np.float32)
        img.pixels.foreach_get(a)
        pick[name] = a.reshape(SIZE, SIZE, 4)[:, :, :3]
        bpy.data.images.remove(img)
    bits = pick["ColorID"] > 0.5
    is_ = lambda letters: np.any([np.all(bits == np.array(ID[c], bool), axis=2) for c in letters], axis=0) if letters else np.zeros(bits.shape[:2], bool)
    mask = pick["RGBMask"]
    top, legs = is_(spec[1]), is_(spec[2])
    eye = is_("R")
    cloth = bits.any(axis=2)
    skin = np.where(cloth, 0.0, mask[:, :, 0]) * (1.0 - np.clip(mask[:, :, 1], 0, 1))
    hair = np.where(cloth, 0.0, mask[:, :, 1])
    # the hem of a dress is marked as skin here and there: what has not the colour of skin is none
    px = bpy.data.images.load(maps["diffuse"], check_existing=False)
    px.scale(SIZE, SIZE)
    a = np.empty(SIZE * SIZE * 4, np.float32)
    px.pixels.foreach_get(a)
    bpy.data.images.remove(px)
    a = a.reshape(SIZE, SIZE, 4)[:, :, :3]
    hi, lo = a.max(axis=2), a.min(axis=2)
    warm = np.where(a[:, :, 0] >= hi - 1e-4, (a[:, :, 1] - a[:, :, 2]) / np.maximum(hi - lo, 1e-4), -9.0)  # hue: 0 red, 1 yellow, below 0 pink
    skin = skin * ((warm > -0.3) & (warm < 0.8) & (hi - lo < 0.8 * hi))
    out = np.ones((SIZE, SIZE, 4), np.float32)
    out[:, :, 0] = skin
    out[:, :, 1] = np.maximum(top, hair)
    out[:, :, 2] = np.maximum(legs, hair)
    for _ in range(2):  # the id map has hard edges
        out[:, :, :3] = (out[:, :, :3] * 2 + np.roll(out[:, :, :3], 1, 0) + np.roll(out[:, :, :3], -1, 0) + np.roll(out[:, :, :3], 1, 1) + np.roll(out[:, :, :3], -1, 1)) / 6
    img = bpy.data.images.new("zones", SIZE, SIZE, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(out.ravel())
    # packed, so that the renderer sees it
    img.filepath_raw = os.path.join(folder, "zones_src.png")
    img.file_format = "PNG"
    img.save()
    return bpy.data.images.load(img.filepath_raw, check_existing=False), eye, pick


def game(p):
    """Blender (faces -y, z up) to the game (faces -z, y up)."""
    p = np.asarray(p, float)
    return np.stack([-p[..., 0], p[..., 2], p[..., 1]], axis=-1)


def frame(along, hinge):
    y = along / np.linalg.norm(along)
    x = hinge - y * (hinge @ y)
    x /= np.linalg.norm(x)
    return np.stack([x, y, np.cross(x, y)], axis=1)


def skeleton(heads):
    """Our joints and axes: y along the bone, and x of a finger turns it into the palm."""
    at = {}
    for ours_, theirs in JOINT.items():
        if ours_ in ("hips", "spine", "chest", "neck", "head"):
            at[ours_] = game(heads["CC_Base_" + theirs])
        else:
            for s in "LR":
                at["%s.%s" % (ours_, s)] = game(heads["CC_Base_%s_%s" % (s, theirs)])
    up = np.array((0.0, 1.0, 0.0))
    right = np.array((1.0, 0.0, 0.0))
    basis = {"hips": frame(at["spine"] - at["hips"], right), "spine": frame(at["chest"] - at["spine"], right), "chest": frame(at["neck"] - at["chest"], right),
             "neck": frame(at["head"] - at["neck"], right), "head": frame(up, right)}
    for s in "LR":
        g = lambda n: game(heads["CC_Base_%s_%s" % (s, n)])
        four = ("Index", "Mid", "Ring", "Pinky")
        at["curl_a." + s] = np.mean([g(f + "1") for f in four], axis=0)
        at["curl_b." + s] = np.mean([g(f + "2") for f in four], axis=0)
        tip = np.mean([g(f + "3") for f in four], axis=0)
        across = g("Index1") - g("Pinky1")
        along = g("Mid1") - g("Hand")
        palm = np.cross(across, along)
        palm *= -np.sign(palm[1])  # as he stands, the palm looks down
        hinge = np.cross(along, palm)  # a positive turn about it takes `along` toward `palm`
        basis["upper_arm." + s] = frame(at["forearm." + s] - at["upper_arm." + s], np.array((0, 0, -1.0)))
        basis["forearm." + s] = frame(at["hand." + s] - at["forearm." + s], np.array((0, 0, -1.0)))
        basis["hand." + s] = frame(along, hinge)
        basis["curl_a." + s] = frame(at["curl_b." + s] - at["curl_a." + s], hinge)
        basis["curl_b." + s] = frame(tip - at["curl_b." + s], hinge)
        basis["thigh." + s] = frame(at["shin." + s] - at["thigh." + s], right)
        basis["shin." + s] = frame(at["foot." + s] - at["shin." + s], right)
        basis["foot." + s] = frame(g("ToeBase") - at["foot." + s], right)
    return at, basis


def marks(co, W, at):
    """As tools/crew.py marks our own sculpts: how far down the arm (0 none .. 1 wrist), 1 on the head, how far down the leg, depth + 0.5."""
    out = np.zeros((len(co), 4), np.float32)
    col = lambda *n: W[:, [BONES.index(b) for b in n]].sum(axis=1)
    for s in "LR":
        a, b, c = at["upper_arm." + s], at["forearm." + s], at["hand." + s]
        l1, l2 = np.linalg.norm(b - a), np.linalg.norm(c - b)
        t1 = np.clip((co - a) @ (b - a) / l1 ** 2, 0, 1) * l1
        t2 = np.clip((co - b) @ (c - b) / l2 ** 2, 0, 1.3) * l2
        t = np.where(t2 > 0, l1 + t2, t1) / (l1 + l2) * 0.8
        on = col("upper_arm." + s, "forearm." + s, "hand." + s, "curl_a." + s, "curl_b." + s)
        out[:, 0] = np.where(on > 0.5, np.maximum(t, 0.01), out[:, 0])
        hip, knee, ankle = at["thigh." + s], at["shin." + s], at["foot." + s]
        d = np.clip((hip[1] - co[:, 1]) / (hip[1] - ankle[1]), 0, 1)
        out[:, 2] = np.where(col("thigh." + s, "shin." + s, "foot." + s) > 0.5, np.maximum(d, 0.01), out[:, 2])
    out[:, 1] = np.clip(col("head") + 0.6 * col("neck"), 0, 1)
    out[:, 3] = np.clip(co[:, 2] + 0.5, 0, 1)
    return out


def atlas(home):
    """The maker files one picture per person under every garment, eye and tongue: up to ten copies of the same atlas. Ours is the
    copy filed under the body, and it stops here if one of the others is a picture of its own after all."""
    maps = {}
    for want in ("ColorID", "RGBMask", "roughness", "metallic", "_ao"):
        found = sorted(p for p in glob.glob(os.path.join(home, "textures", "**", "*.*"), recursive=True) if want in os.path.basename(p))
        if not found:
            sys.exit("%s: no %s picture" % (home, want))
        same = {hashlib.md5(open(p, "rb").read()).hexdigest() for p in found}
        if len(same) > 1:
            sys.exit("%s: %d different %s pictures, say which one belongs to what" % (home, len(same), want))
        maps[want] = next((p for p in found if "_Body" in p), found[0])
    return maps


def convert(kind, work):
    fight = FIGHT.get(kind)
    folder, *_rest = spec = (fight[0], "GBYMC", "") if fight else CAST[kind]
    shapes, small = (FIGHT_FACES, SIZE // 4) if fight else (FACES, SIZE // 2)
    found = glob.glob(os.path.join(SRC, "**", "raw", "Actor", folder, folder + ".fbx"), recursive=True)
    if not found:
        sys.exit("%s: no %s.fbx under PEOPLE_SRC" % (kind, folder))
    home = os.path.dirname(found[0])
    fbm = os.path.join(home, folder + ".fbm")
    maps = {"diffuse": os.path.join(fbm, "Character_Diffuse.jpg"), "normal": os.path.join(fbm, "Character_Normal.jpg")}
    maps.update(atlas(home))
    other = None
    if fight:
        sets = os.path.join(os.path.dirname(os.path.dirname(home)), "Texture sets", "Actor", folder)
        maps["diffuse"] = os.path.join(sets, "%02d" % fight[1], "Diffuse.jpg")
        if fight[2] is not None:
            other = os.path.join(sets, "%02d" % fight[2], "Diffuse.jpg")
    co, tri, normals, uv, w, faces, names, parents, heads = read(found[0], shapes, MOST if fight else 0)
    see = bpy.data.images.load(os.path.join(fbm, "Character_Opacity.jpg"), check_existing=False)
    if see.size[0] > 128:  # lashes on see-through cards: as solid cards they are black rings round the eyes
        side = see.size[0]
        px = np.empty(side * side * 4, np.float32)
        see.pixels.foreach_get(px)
        px = px.reshape(side, side, 4)[:, :, 0]
        t = uv.reshape(-1, 3, 2)
        spots = [t.mean(axis=1)] + [t[:, i] * 0.7 + t.mean(axis=1) * 0.3 for i in range(3)]
        solid = np.mean([px[np.clip((q[:, 1] % 1 * side).astype(int), 0, side - 1), np.clip((q[:, 0] % 1 * side).astype(int), 0, side - 1)] for q in spots], axis=0) > 0.6
        if fight and folder != "casual-f-0207":  # her hair is cards; on the others only the lashes may go: caps have mesh panels and
            # see-through rims in this picture, and left out they show the scalp in hard triangles
            eye_, mid = heads["CC_Base_L_Eye"], co[tri].mean(axis=1)
            solid |= ~((np.abs(mid[:, 2] - eye_[2]) < 0.022) & (mid[:, 1] < eye_[1] + 0.02) & (np.abs(mid[:, 0]) < 0.07))
        print("  %d see-through triangles left out" % (~solid).sum())
        tri, normals, uv = tri[solid], normals[np.repeat(solid, 3)], uv[np.repeat(solid, 3)]
    if fight:  # the scalp and the hair under a cap: on the coarser meshes they come through it in hard triangles
        P = co[tri]
        n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
        n *= np.where((n * normals.reshape(-1, 3, 3).sum(axis=1)).sum(axis=1) < 0, -1.0, 1.0)[:, None]
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        tree = BVHTree.FromPolygons(co.tolist(), tri.tolist())
        brow = float(heads["CC_Base_L_Eye"][2]) + 0.03
        keep = np.ones(len(tri), bool)
        for i in np.nonzero(P[:, :, 2].min(axis=1) > brow)[0]:
            mid = P[i].mean(axis=0)
            spots = [mid] + [P[i][k] * 0.7 + mid * 0.3 for k in range(3)]
            keep[i] = not all(tree.ray_cast(Vector(q + n[i] * 0.0015), Vector(n[i]), 0.035)[0] is not None for q in spots)
        print("  %d triangles under a cap or a helmet left out" % (~keep).sum())
        tri, normals, uv = tri[keep], normals[np.repeat(keep, 3)], uv[np.repeat(keep, 3)]
    bpy.data.images.remove(see)
    co, normals, heads = relax(co, tri, normals, w, names, parents, heads, 4.0 if "-m-" in folder else 1.8)
    W = np.zeros((len(co), len(BONES)))
    for i, n in enumerate(names):
        for bone, share in ours(n):
            W[:, BONES.index(bone)] += w[:, i] * share
    print("%s %s: %d points, %d triangles" % (kind, folder, len(co), len(tri)))

    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    zone_img, eye, pick = zones(maps, spec, work)
    # texels: a face is worth three times its area in cloth
    part = islands(tri, uv)
    count = part.max() + 1
    P = co[tri]
    area = np.linalg.norm(np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]), axis=1) / 2
    U = uv.reshape(-1, 3, 2)
    a, b = U[:, 1] - U[:, 0], U[:, 2] - U[:, 0]
    flat = np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]) / 2
    centre = np.clip((U.mean(axis=1) % 1.0 * SIZE).astype(int), 0, SIZE - 1)
    here = lambda m: m[centre[:, 1], centre[:, 0]]
    flesh, locks, iris = here(pick["RGBMask"][:, :, 0]), here(pick["RGBMask"][:, :, 1]), here(eye.astype(float))
    on = lambda *b: W[tri].mean(axis=1)[:, [BONES.index(n) for n in b]].sum(axis=1)
    hand = on("hand.L", "hand.R", "curl_a.L", "curl_a.R", "curl_b.L", "curl_b.R")
    front = np.zeros(count)
    want = np.empty_like(U)
    for k in range(count):
        m = part == k
        s3, s2 = area[m].sum(), flat[m].sum()
        mean = lambda v: float((v[m] * area[m]).sum() / max(s3, 1e-12))
        value = 1.0
        if mean(on("head")) > 0.5:
            value = 1.35 if mean(locks) > 0.5 else 3.2
            if mean(iris) > 0.5:
                value = 2.0
            elif mean(flesh) < 0.3 and mean(locks) < 0.3:
                value = 0.7  # inside of the mouth
        elif mean(hand) > 0.5:
            value = 1.9
        elif mean(on("foot.L", "foot.R")) > 0.5:
            value = 0.85
        elif mean(flesh) > 0.5:
            value = 0.8
        front[k] = value
        scale = value * np.sqrt(s3 / max(s2, 1e-10))
        want[m] = U[m] * min(scale, 40.0)
    ob, uv2 = bake_scene(co, tri, uv, want.reshape(-1, 2) * 0.1)
    load = lambda key: bpy.data.images.load(maps[key], check_existing=False)
    base = os.path.join(work, kind)
    albedo = bake(ob, "albedo", SIZE, [load("diffuse")], base + "_albedo.png", True)
    if other:
        bake(ob, "alt", SIZE // 2, [bpy.data.images.load(other, check_existing=False)], base + "_alt.png", True)
    elif os.path.exists(base + "_alt.png"):
        os.remove(base + "_alt.png")
    bake(ob, "normal", SIZE, [load("normal")], base + "_normal.png", False)
    bake(ob, "orm", small, [load("_ao"), load("roughness"), load("metallic")], base + "_orm.png", False)
    zone = bake(ob, "zones", small, [zone_img], base + "_zones.png", False)
    lum = albedo[::SIZE // small, ::SIZE // small, :3]
    lum = np.where(lum <= 0.04045, lum / 12.92, ((lum + 0.055) / 1.055) ** 2.4) @ np.array((0.2126, 0.7152, 0.0722))
    r, g, b_ = zone[:, :, 0] > 0.5, zone[:, :, 1] > 0.5, zone[:, :, 2] > 0.5
    mean = {k: round(float(lum[m].mean()), 4) if m.sum() > 60 else 0.1 for k, m in (("top", g & ~b_), ("legs", b_ & ~g), ("hair", g & b_), ("skin", r))}

    at, basis = skeleton(heads)
    p = game(co)
    floor = p[:, 1].min()
    p[:, 1] -= floor
    for v in at.values():
        v[1] -= floor
    H = float(p[:, 1].max())
    # one vertex per corner that differs
    corner = tri.ravel()
    rows = np.c_[corner, np.round(game(normals) * 512).astype(int), np.round(uv2 * 16384).astype(int)]
    _u, first, index = np.unique(rows, axis=0, return_index=True, return_inverse=True)
    index = index.ravel()
    v = corner[first]
    order = np.argsort(-W[v], axis=1)[:, :4]
    ww = np.take_along_axis(W[v], order, axis=1)
    ww /= ww.sum(axis=1, keepdims=True)
    # wet eyes: 1 on the eyeball
    wet = np.zeros(len(corner))
    wet[np.repeat(iris > 0.5, 3)] = 1.0
    arrays = [("pos", p[v], "f4"), ("nrm", game(normals)[first], "f4"), ("uv", np.c_[uv2[first, 0], 1.0 - uv2[first, 1]], "f4"),
              ("bones", order, "i4"), ("weights", ww, "f4"), ("marks", marks(p, W, at)[v], "f4"), ("wet", wet[first], "f4")]
    for f, name in enumerate(shapes):
        arrays.append((name, game(faces[v, f]), "f4"))
    arrays.append(("index", index.reshape(-1, 3)[:, ::-1], "i4"))  # Godot wants the other way round
    offs, blob = {}, b""
    for name, arr, dt in arrays:
        raw = np.ascontiguousarray(arr, dt).tobytes()
        offs[name] = [len(blob), len(raw)]
        blob += raw
    open(base + ".bin", "wb").write(blob)
    rest = [{"name": n, "parent": PARENT[i], "at": at[n].tolist(), "basis": basis[n].T.tolist()} for i, n in enumerate(BONES)]

    # sizes a bag, a scarf or a hat is made to: the same measuring as for our own cast
    import rig_cast
    rig_cast.Vector, rig_cast.BVHTree = Vector, BVHTree
    back = np.stack([-co[:, 0], -co[:, 1], co[:, 2] - floor], axis=1)
    old = lambda q: np.array((q[0], -q[2], q[1]))
    j = {"head": old(at["head"]), "shoulder_l": old(at["upper_arm.L"]), "elbow_l": old(at["forearm.L"]), "eye": float(heads["CC_Base_L_Eye"][2] - floor)}
    weigh = W
    if fight:  # thinned arms have too few points in a band for its measuring: the middles of the triangles count too
        back, weigh = np.concatenate([back, back[tri].mean(axis=1)]), np.concatenate([W, W[tri].mean(axis=1)])
    fit = rig_cast.save_fit(kind, back, tri.tolist(), j, H, mean, BONES, weigh, keep=False)
    json.dump({"kind": kind, "from": folder, "height": round(H, 4), "at": offs, "count": len(v), "bones": rest, "fit": fit}, open(base + ".json", "w"))
    print("%s done: %d vertices, %.3f m, %s" % (kind, len(v), H, mean))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    if not SRC or not args:
        sys.exit(__doc__)
    os.makedirs(args[0], exist_ok=True)
    for one in args[1:] or list(CAST) + list(FIGHT):
        convert(one, args[0])
