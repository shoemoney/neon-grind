#!/usr/bin/env python3
"""Replace the hero's right hand, whose fingers were fused to the middle joint, with a sculpted one.

blender -b --factory-startup --python tools/hero_palm.py -- cut <n_hero_hand.glb> <work.npz>
python3 tools/hero_palm.py graft <hero before hero_hands.py> <n_hero_hand.glb> <work.npz> <out.glb>
Then tools/hero_hands.py's bones: graft calls it. Order: hero_collar.py, this, hero_detail.py.
The forearm, the chrome left hand, head and body keep every vertex. The new skin takes the forearm's colour,
shape and shading at the wrist, so there is no line where they meet."""
import io
import json
import struct
import sys

import numpy as np

SIZE = 0.197  # metres from the wrist to the tip of the middle finger
SEAM = -0.012  # along the hand bone: the old skin ends here, under the new
FACES = 11000
LONGER = 0.2  # of the length past the middle joint
WRIST = 0.675  # units of the sculpt from the tip of its middle finger to the crease of the wrist


def cut(src, dst):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    obj = next(o for o in bpy.data.objects if o.type == "MESH")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=1e-5)
    bpy.ops.object.mode_set(mode="OBJECT")
    mod = obj.modifiers.new("d", "DECIMATE")
    mod.ratio = FACES / len(obj.data.polygons)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    me = obj.data
    me.calc_loop_triangles()
    P = np.array([v.co for v in me.vertices])
    N = np.array([v.normal for v in me.vertices])
    loops = np.array([t.loops for t in me.loop_triangles])
    verts = np.array([t.vertices for t in me.loop_triangles])
    UV = np.array([d.uv for d in me.uv_layers[0].data])
    np.savez(dst, P=P, N=N, loops=loops, verts=verts, UV=UV)
    print("cut: %d triangles, %s to %s" % (len(verts), P.min(0).round(3), P.max(0).round(3)))


def smoothstep(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def pictures(path):
    raw = open(path, "rb").read()
    n = struct.unpack("<I", raw[12:16])[0]
    doc, data = json.loads(raw[20:20 + n]), raw[28 + n:]
    from PIL import Image

    def pic(ref):
        t = doc["textures"][ref["index"]]
        i = t.get("extensions", {}).get("EXT_texture_webp", t)["source"]
        v = doc["bufferViews"][doc["images"][i]["bufferView"]]
        return Image.open(io.BytesIO(data[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])).convert("RGB")
    return doc, pic


def sample(art, uv):
    h, w = art.shape[:2]
    return art[np.clip((uv[:, 1] % 1.0 * h).astype(int), 0, h - 1), np.clip((uv[:, 0] % 1.0 * w).astype(int), 0, w - 1)]


def cast(o, d, T):
    """Farthest hit of a ray from inside a limb, per triangle soup T: distance or nan."""
    e1, e2 = T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]
    h = np.cross(d, e2)
    det = (e1 * h).sum(1)
    with np.errstate(divide="ignore", invalid="ignore"):
        f = 1.0 / det
        s = o - T[:, 0]
        u = f * (s * h).sum(1)
        q = np.cross(s, e1)
        v = f * (q @ d)
        t = f * (e2 * q).sum(1)
    ok = (u > -1e-4) & (v > -1e-4) & (u + v < 1.0002) & (t > 0.004) & (t < 0.07)
    return t[ok].max() if ok.any() else np.nan


def texels(P, UV, tris, size):
    where = np.full((size, size, 3), np.nan, np.float32)
    for t in tris:
        q = UV[t] * size - 0.5
        lo, hi = np.maximum(np.floor(q.min(0)).astype(int), 0), np.minimum(np.ceil(q.max(0)).astype(int) + 1, size)
        if (hi - lo).min() <= 0:
            continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        a, b = q[1] - q[0], q[2] - q[0]
        det = a[0] * b[1] - a[1] * b[0]
        if abs(det) < 1e-9:
            continue
        dx, dy = x - q[0, 0], y - q[0, 1]
        u, v = (dx * b[1] - dy * b[0]) / det, (dy * a[0] - dx * a[1]) / det
        ok = (u > -0.15) & (v > -0.15) & (u + v < 1.15)
        where[y[ok], x[ok]] = P[t[0]] + u[ok][:, None] * (P[t[1]] - P[t[0]]) + v[ok][:, None] * (P[t[2]] - P[t[0]])
    return where


def near_mean(at, points, values, reach):
    """Gaussian mean of values around each place."""
    out = np.empty((len(at), values.shape[1]))
    for i in range(0, len(at), 4000):
        d = ((at[i:i + 4000, None] - points[None]) ** 2).sum(2)
        w = np.exp(-(d - d.min(1, keepdims=True)) / (reach * reach))
        out[i:i + 4000] = (w @ values) / w.sum(1, keepdims=True)
    return out


def fingers_of(q, tris, row, palm):
    """(root, knuckle, tip, radius, axis) per finger of a hand with free fingers, as hero_hands.hands()."""
    def pieces(ok):
        parent = np.arange(len(q))

        def find(a):
            while parent[a] != a:
                parent[a] = parent[parent[a]]
                a = parent[a]
            return a
        for t in tris[ok[tris].all(1)]:
            a, b, c = (find(v) for v in t)
            parent[b] = a
            parent[find(c)] = a
        root = np.array([find(v) if ok[v] else -1 for v in range(len(q))])
        ids, n = np.unique(root[ok], return_counts=True)
        return [np.where(root == r)[0] for r in ids[np.argsort(-n)] if (root == r).sum() > 40]
    across = lambda v: -(q[v].mean(0) @ row)
    # middle and ring part last; the outer two are free from further down, which gives a better direction
    free = sorted(pieces(q[:, 1] > SIZE * 0.74)[:4], key=across)
    outer = sorted(pieces(q[:, 1] > SIZE * 0.65), key=across)
    assert len(free) == 4 and len(outer) > 2, "found %d and %d fingers" % (len(free), len(outer))
    free[0], free[3] = outer[0], outer[-1]
    out = {}
    for name, v in zip(("index", "middle", "ring", "pinky"), free):
        p = q[v]
        mid = p.mean(0)
        lo, hi = np.percentile(p[:, 1], (35, 65))
        axis = unit(p[p[:, 1] > hi].mean(0) - p[p[:, 1] < lo].mean(0))
        tip = mid + axis * ((p - mid) @ axis).max()
        root = mid + axis * (({"index": 0.4, "middle": 0.41, "ring": 0.39, "pinky": 0.36}[name] * SIZE - mid[1]) / axis[1])
        off = (p - mid) - np.outer((p - mid) @ axis, axis)
        out[name] = (root, root + (tip - root) * 0.45, tip, float(np.percentile(np.linalg.norm(off, axis=1), 80)), axis)
    far = q[(q @ row) > np.percentile(q @ row, 98.5)].mean(0)
    root = row * 0.022 + np.array((0.0, 0.028, 0.0)) + palm * 0.006
    axis = unit(far - root)
    mine = (q @ row > 0.045) & (q[:, 1] < SIZE * 0.62)
    tip = root + axis * ((q[mine] - root) @ axis).max()
    out["thumb"] = (root, root + (tip - root) * 0.58, tip, 0.0105, axis)
    return out


def graft(hero, sculpt, work, dst):
    import hero_hands as hh
    from PIL import Image
    glb = hh.Glb(hero)
    doc = glb.doc
    old = hh.hands(glb)["R"]
    row, palm = unit(old["row"]), unit(old["palm"])
    down = np.array((0.0, 1.0, 0.0))
    row = unit(row - down * (row @ down))
    palm = unit(palm - down * (palm @ down) - row * (palm @ row))
    prim = doc["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    W, J = glb.get(at["WEIGHTS_0"]).astype(float), glb.get(at["JOINTS_0"]).astype(int)
    names = [doc["nodes"][n]["name"] for n in doc["skins"][0]["joints"]]
    arm = (W * np.isin(J, [names.index("hand.R"), names.index("forearm.R")])).sum(1) > 0.5
    q_old, tri_old = old["local"], glb.get(prim["indices"]).reshape(-1, 3)
    n_old = unit(glb.get(at["NORMAL"]).astype(float) @ np.linalg.inv(old["bind"][:3, :3]))

    # --- the sculpt in the hand's own space: +y to the fingers, row to the thumb
    z = np.load(work)
    P, N, loops, verts, UV = z["P"], z["N"], z["loops"], z["verts"], z["UV"]
    # the sculpt is a left hand: mirrored, it is his right
    P, N = P * (-1, 1, 1), N * (-1, 1, 1)
    loops, verts = loops[:, ::-1], verts[:, ::-1]
    frame = np.stack([row, -down, -palm])  # its x runs to the thumb, y to the elbow, z out of the back
    assert np.sign(np.linalg.det(frame)) > 0, "mirrored hand"
    wrist = P[:, 1].min() + WRIST
    scale = SIZE / (wrist - P[:, 1].min())
    ring = P[abs(P[:, 1] - wrist) < 0.02]
    mid = np.array((ring[:, 0].min() + ring[:, 0].max(), 0, ring[:, 2].min() + ring[:, 2].max())) * 0.5
    r_old = q_old[arm & (abs(q_old[:, 1]) < 0.012)]
    centre = row * ((r_old @ row).min() + (r_old @ row).max()) * 0.5 + palm * ((r_old @ palm).min() + (r_old @ palm).max()) * 0.5
    q = ((P - mid - (0, wrist, 0)) * scale) @ frame + centre
    n = N @ frame
    print("  wrist %.0f mm wide, was %.0f; scale %.3f" % (np.ptp(ring[:, 0]) * scale * 1000, np.ptp(r_old @ row) * 1000, scale))

    # --- fingers less splayed: each swings half way back toward the middle one, round its own knuckle
    F = fingers_of(q, verts, row, palm)
    share = hh.weigh({"local": q, "on": np.arange(len(q)), "fingers": F})
    moved, turned = q.copy(), n.copy()
    for name in ("index", "ring", "pinky"):
        ang = np.arctan2(F[name][4] @ row, F[name][4][1]) - np.arctan2(F["middle"][4] @ row, F["middle"][4][1])
        a = np.sum(share[name], axis=0) * ang * 0.5
        # rotate in the plane of the palm (row, down)
        rel = q - F[name][0]
        u, v = rel @ row, rel[:, 1]
        c, s = np.cos(a), np.sin(a)
        moved += np.outer(u * c - v * s - u, row) + np.outer(u * s + v * c - v, down)
        u, v = n @ row, n[:, 1]
        turned += np.outer(u * c - v * s - u, row) + np.outer(u * s + v * c - v, down)
    # the last two joints a little longer: the sculpt's fingers were short against its palm
    F = fingers_of(moved, verts, row, palm)
    share = hh.weigh({"local": moved, "on": np.arange(len(q)), "fingers": F})
    for name, (_root, knuckle, _tip, _r, axis) in F.items():
        ahead = np.maximum((moved - knuckle) @ axis, 0.0)
        moved = moved + np.outer(ahead * share[name][1] * (0.1 if name == "thumb" else LONGER), axis)
    q, n = moved, unit(turned)

    # --- keep only what is needed of its forearm, and lay the wrist on the old one
    end = SEAM - 0.024
    keep = (q[verts][:, :, 1] > end).any(1)
    verts, loops = verts[keep], loops[keep]
    T = q_old[tri_old[arm[tri_old].all(1)]]
    T = T[(T[:, :, 1] < 0.09).any(1) & (T[:, :, 1] > -0.12).any(1)]
    axis_at = lambda y: centre + down * y - down * centre[1]
    fit = np.where((q[:, 1] < 0.04) & (q[:, 1] > end - 0.03))[0]
    for i in fit:
        y = q[i, 1]
        o = axis_at(y)
        rel = q[i] - o
        r = np.linalg.norm(rel)
        hit = cast(o, rel / r, T)
        if np.isnan(hit):
            continue
        s = smoothstep(0.04, 0.002, y)
        lie = hit + 0.0007 - 0.0035 * smoothstep(SEAM - 0.008, end, y)
        q[i] = o + rel / r * (r + (lie - r) * s)
    wrist_old = np.where(arm & (q_old[:, 1] < 0.03) & (q_old[:, 1] > -0.09))[0]
    tail = np.where(q[:, 1] < 0.03)[0]
    blend = smoothstep(0.03, 0.0, q[tail, 1])[:, None]
    # shading: fresh normals of the moved wrist, then the forearm's own at the seam
    face = np.cross(q[verts[:, 1]] - q[verts[:, 0]], q[verts[:, 2]] - q[verts[:, 0]])
    fresh = np.zeros_like(q)
    for k in range(3):
        np.add.at(fresh, verts[:, k], face)
    n = unit(n + (unit(fresh) - n) * smoothstep(0.06, 0.03, q[:, 1])[:, None])
    n[tail] = unit(n[tail] * (1 - blend) + unit(near_mean(q[tail], q_old[wrist_old], n_old[wrist_old], 0.004)) * blend)

    # --- skin: the sculpt's pores and nails in the forearm's colour
    size = 1024
    _d, pic_old = pictures(hero)
    mat = doc["materials"][prim["material"]]
    art_old = np.asarray(pic_old(mat["pbrMetallicRoughness"]["baseColorTexture"]), float) / 255.0
    d_new, pic_new = pictures(sculpt)
    m_new = d_new["materials"][0]
    tex = [pic_new(r).resize((size, size), Image.LANCZOS) for r in (m_new["pbrMetallicRoughness"]["baseColorTexture"], m_new["normalTexture"], m_new["pbrMetallicRoughness"]["metallicRoughnessTexture"])]
    art = np.asarray(tex[0], float) / 255.0
    uv = np.c_[UV[:, 0], 1.0 - UV[:, 1]]  # blender runs v upward, glTF down
    corner = np.unique(np.c_[loops.ravel(), verts.ravel()], axis=0)
    slot = np.full(len(uv), -1)
    slot[corner[:, 0]] = np.arange(len(corner))
    tris = slot[loops]
    Q, NN, UU = q[corner[:, 1]], n[corner[:, 1]], uv[corner[:, 0]]
    where = texels(Q, UU, tris, size)
    on = ~np.isnan(where[..., 0])
    spot = where[on]
    uv_old = glb.get(at["TEXCOORD_0"])
    # his own skin, texel by texel, on both sides of the seam
    part = tri_old[arm[tri_old].all(1) & (q_old[tri_old][:, :, 1] < 0.03).all(1) & (q_old[tri_old][:, :, 1] > -0.1).all(1)]
    lies = texels(q_old, uv_old, part, 2048)
    has = ~np.isnan(lies[..., 0])
    p_old, c_old = lies[has], np.asarray(Image.fromarray((art_old * 255).astype(np.uint8)).resize((2048, 2048), Image.LANCZOS), float)[has] / 255.0
    good = (c_old.max(1) > 0.35) & (c_old[:, 0] > c_old[:, 2] * 1.1)
    pick = np.random.default_rng(1).permutation(np.where(good)[0])[:9000]
    p_old, c_old = p_old[pick], c_old[pick]
    tone_old = np.median(c_old[p_old[:, 1] < SEAM], axis=0)
    back = art[on]
    tone_new = np.median(back[spot[:, 1] < 0.09], axis=0)
    print("  forearm tone %s, sculpt %s" % (tone_old.round(3), tone_new.round(3)))
    # same middle tone, his contrast kept but calmer: knuckles redder, nails paler
    skin = tone_old * (back / tone_new) ** 0.85
    seam = smoothstep(0.045, SEAM + 0.004, spot[:, 1])[:, None]
    idx = np.where(seam[:, 0] > 0)[0]
    local = near_mean(spot[idx], p_old, c_old, 0.0022)
    skin[idx] = skin[idx] * (1 - seam[idx]) + local * seam[idx]
    out = np.tile(tone_old, (size, size, 1))
    out[on] = np.clip(skin, 0, 1)
    out = unline(out)
    orm = np.asarray(tex[2], float) / 255.0
    rough = orm[..., 1]
    rough = 0.52 + (rough - np.median(rough[on])) * 0.6
    orm = np.stack([np.ones_like(rough), np.clip(rough, 0.3, 0.8), np.zeros_like(rough)], axis=2)
    relief = np.asarray(tex[1], float) / 255.0
    flat = np.zeros((size, size))
    flat[on] = smoothstep(0.02, SEAM + 0.004, spot[:, 1]) * 0.6
    relief = relief * (1 - flat[..., None]) + np.array((0.5, 0.5, 1.0)) * flat[..., None]

    def picture(name, data, quality):
        f = io.BytesIO()
        Image.fromarray((np.clip(data, 0, 1) * 255).round().astype(np.uint8)).save(f, "WEBP", quality=quality, method=6)
        while len(glb.bin) % 4:
            glb.bin.append(0)
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(glb.bin), "byteLength": len(f.getvalue())})
        glb.bin += f.getvalue()
        doc["images"].append({"name": name, "mimeType": "image/webp", "bufferView": len(doc["bufferViews"]) - 1})
        doc["textures"].append({"sampler": 0, "extensions": {"EXT_texture_webp": {"source": len(doc["images"]) - 1}}})
        return {"index": len(doc["textures"]) - 1}
    doc["materials"].append({"name": "hero_hand_skin", "normalTexture": picture("hero_hand_normal", relief, 90),
        "pbrMetallicRoughness": {"baseColorTexture": picture("hero_hand_colour", out, 92), "metallicRoughnessTexture": picture("hero_hand_orm", orm, 85), "metallicFactor": 1.0}})

    # --- weights: the forearm's own at the wrist, the hand bone for the rest; hero_hands adds the fingers
    pair = [names.index("hand.R"), names.index("forearm.R")]
    held = np.stack([(W * (J == b)).sum(1) for b in pair], axis=1)
    w = np.zeros((len(Q), 4))
    w[:, 0] = 1.0
    low = np.where(Q[:, 1] < 0.045)[0]
    ring_old = np.where(arm & (q_old[:, 1] < 0.06) & (q_old[:, 1] > -0.09))[0]
    mix = near_mean(Q[low], q_old[ring_old], held[ring_old], 0.006)
    mix /= mix.sum(1, keepdims=True)
    k = smoothstep(0.045, 0.02, Q[low, 1])[:, None]
    w[low, :2] = mix * k + np.array((1.0, 0.0)) * (1 - k)
    j = np.zeros((len(Q), 4), int)
    j[:, 0], j[:, 1] = pair
    world = np.linalg.inv(old["bind"])
    pos = (np.c_[Q, np.ones(len(Q))] @ world.T)[:, :3]
    nor = unit(NN @ np.linalg.inv(world[:3, :3]))
    where_p = glb.add(pos, 5126, "VEC3", 34962)
    doc["accessors"][where_p]["min"], doc["accessors"][where_p]["max"] = np.float32(pos).min(0).tolist(), np.float32(pos).max(0).tolist()
    doc["meshes"][0]["primitives"].append({"attributes": {"POSITION": where_p, "NORMAL": glb.add(nor, 5126, "VEC3", 34962), "TEXCOORD_0": glb.add(UU, 5126, "VEC2", 34962),
        "JOINTS_0": glb.add(j, 5121, "VEC4", 34962), "WEIGHTS_0": glb.add(w, 5126, "VEC4", 34962)}, "indices": glb.add(tris.reshape(-1, 1), 5123, "SCALAR", 34963), "material": len(doc["materials"]) - 1})
    # the old hand goes: every triangle wholly past the seam
    gone = arm[tri_old].all(1) & (q_old[tri_old][:, :, 1] > SEAM + 0.002).any(1) & (q_old[tri_old][:, :, 1] > SEAM - 0.01).all(1)
    prim["indices"] = glb.add(tri_old[~gone].reshape(-1, 1), 5125, "SCALAR", 34963)
    print("  %d old triangles out, %d in" % (gone.sum(), len(tris)))
    F = fingers_of(Q, tris_welded(Q, tris), row, palm)
    hh.main(glb, dst, {"local": Q, "bone": old["bone"], "bind": old["bind"], "on": np.arange(len(Q)), "tris": tris_welded(Q, tris), "fingers": F, "row": row, "palm": palm, "prim": len(doc["meshes"][0]["primitives"]) - 1})


def unline(art):
    """The sculpt's picture has dark squiggles all over the hand, which read as scratches: a closing takes away what is
    dark and thinner than nine texels, and a quarter of it comes back so the creases of the knuckles stay."""
    from PIL import Image, ImageFilter
    pic = Image.fromarray((np.clip(art, 0, 1) * 255).round().astype(np.uint8))
    shut = np.asarray(pic.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.MinFilter(9)).filter(ImageFilter.GaussianBlur(1.2)), float) / 255.0
    return shut + (art - shut) * 0.25


def unline_model(path):
    """The same on a model that is finished already: tools/hero_palm.py unline [hero.glb]"""
    import hero_hands as hh
    from PIL import Image
    glb = hh.Glb(path)
    i = next(i for i in glb.doc["images"] if i["name"] == "hero_hand_colour")
    v = glb.doc["bufferViews"][i["bufferView"]]
    at = v.get("byteOffset", 0)
    art = np.asarray(Image.open(io.BytesIO(bytes(glb.bin[at:at + v["byteLength"]]))).convert("RGB"), float) / 255.0
    raw = io.BytesIO()
    Image.fromarray((np.clip(unline(art), 0, 1) * 255).round().astype(np.uint8)).save(raw, "WEBP", quality=92, method=6)
    glb.bin += b"\0" * (-len(glb.bin) % 4)
    glb.doc["bufferViews"].append({"buffer": 0, "byteOffset": len(glb.bin), "byteLength": len(raw.getvalue())})
    glb.bin += raw.getvalue()
    i["bufferView"] = len(glb.doc["bufferViews"]) - 1
    glb.compact()
    glb.save(path)


def chrome(path, bigger=1.08):
    """The left hand as it came was a lump of fused plates. In its place: the right hand, mirrored, in steel, with a dark
    plates painted on it (a black gap at every joint) and a sleeve over the wrist. tools/hero_palm.py chrome [hero.glb]     Once, after graft."""
    import hero_hands as hh
    from PIL import Image
    from hero_skin import spread
    glb = hh.Glb(path)
    doc = glb.doc
    # not "hero_...": humanoid.gd paints over the colour of anything so named
    if any(m["name"] == "chrome" for m in doc["materials"]):
        sys.exit("this file has the chrome hand already")
    skin = doc["skins"][0]
    names = [doc["nodes"][n]["name"] for n in skin["joints"]]
    binds = glb.get(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    node = {n: doc["nodes"][j] for n, j in zip(names, skin["joints"])}
    right, left = names.index("hand.R"), names.index("hand.L")
    M = np.diag((-1.0, 1.0, 1.0, 1.0))  # across the hand, in the hand's own space
    grow = np.diag((bigger, bigger, bigger, 1.0))

    # --- the finger bones of the left hand, as the right one's in a mirror
    for name in ("index", "middle", "ring", "pinky", "thumb"):
        for part in "ab":
            r = np.array(node["hand_%s_%s.R" % (name, part)]["matrix"]).reshape(4, 4).T
            m = M @ r @ M
            m[:3, 3] *= bigger
            node["hand_%s_%s.L" % (name, part)]["matrix"] = m.T.ravel().round(7).tolist()
        up = binds[left]
        for part in "ab":
            i = names.index("hand_%s_%s.L" % (name, part))
            up = np.linalg.inv(np.array(doc["nodes"][skin["joints"][i]]["matrix"]).reshape(4, 4).T) @ up
            binds[i] = up

    # --- the old hand goes: every triangle wholly past the wrist
    body = next(p for p in doc["meshes"][0]["primitives"] if doc["materials"][p["material"]]["name"] == "hero")
    W, J = glb.get(body["attributes"]["WEIGHTS_0"]).astype(float), glb.get(body["attributes"]["JOINTS_0"]).astype(int)
    P = glb.get(body["attributes"]["POSITION"]).astype(float)
    mine = [i for i, n in enumerate(names) if n in ("hand.L", "forearm.L") or (n.startswith("hand_") and n.endswith(".L"))]
    arm = (W * np.isin(J, mine)).sum(1) > 0.5
    local = (np.c_[P, np.ones(len(P))] @ binds[left].T)[:, :3]
    tris = glb.get(body["indices"]).reshape(-1, 3).astype(int)
    gone = arm[tris].all(1) & (local[tris][:, :, 1] > SEAM + 0.002).any(1) & (local[tris][:, :, 1] > SEAM - 0.01).all(1)
    body["indices"] = glb.add(tris[~gone].reshape(-1, 1), 5125, "SCALAR", 34963)

    # --- the right hand, mirrored over
    src = next(p for p in doc["meshes"][0]["primitives"] if doc["materials"][p["material"]]["name"] == "hero_hand_skin")
    at = src["attributes"]
    Q = glb.get(at["POSITION"]).astype(float)
    N = glb.get(at["NORMAL"]).astype(float)
    T = glb.get(src["indices"]).reshape(-1, 3).astype(int)[:, ::-1]
    jj, ww = glb.get(at["JOINTS_0"]).astype(int), glb.get(at["WEIGHTS_0"]).astype(float)
    over = np.linalg.inv(binds[left]) @ grow @ M @ binds[right]
    Q = (np.c_[Q, np.ones(len(Q))] @ over.T)[:, :3]
    N = unit(N @ over[:3, :3].T)
    other = {i: names.index(n[:-1] + "L") if n.endswith(".R") else i for i, n in enumerate(names)}
    jj = np.vectorize(other.get)(jj)

    parts = {"chrome": [(Q, N, T, jj, ww)], "chrome_joint": []}

    q = (np.c_[Q, np.ones(len(Q))] @ binds[left].T)[:, :3]
    # his skin's picture does not fit steel: one of its own, painted on the hand itself
    size = 1024
    uv = glb.get(at["TEXCOORD_0"]).astype(float)
    where = texels(q, uv, T, size)
    on = ~np.isnan(where[..., 0])
    spot = where[on].astype(float)
    face_ = unit(texels(unit(N @ binds[left][:3, :3].T), uv, T, size)[on].astype(float))
    tone = np.ones(len(spot))
    fingerish = np.zeros(len(spot))
    for name in ("index", "middle", "ring", "pinky", "thumb"):
        a, b = ["hand_%s_%s.L" % (name, part) for part in "ab"]
        held = sum((ww * (jj == names.index(n))).sum(1) for n in (a, b)) > 0.6
        ia, ib = [binds[left] @ np.linalg.inv(binds[names.index(n)]) for n in (a, b)]  # bone -> hand
        axis = unit(ib[:3, 1])
        first, second = ia[:3, 3], ib[:3, 3]
        long = ((q[held] - second) @ axis).max()
        stations = [(b, second, 1.0), (b, second + axis * long * 0.52, 0.7)]
        if name != "thumb":
            stations.append((a, first + axis * np.linalg.norm(second - first) * 0.3, 1.0))
        t = (spot - first) @ axis
        d = np.linalg.norm((spot - first) - np.outer(t, axis), axis=1)
        mine_ = (t > 0.0) & (d < 0.013)  # this finger's own texels: along its line from the knuckle on
        fingerish[mine_] = 1.0
        for _bone, c, wide in stations:
            along = (spot - c) @ axis
            here = mine_ & (d < 0.012)
            tone[here & (abs(along) < 0.0058 * wide)] = 2.1  # the rim of each plate catches the light
            tone[here & (abs(along) < 0.003 * wide)] = 0.06  # and the joint between two is a black gap
    # the wrist: a cuff over the join, as wide as the steel arm is there
    # fingers that touch stay two fingers: their flanks are dark, their backs bright; the palm is rubber
    row_, palm_ = unit(np.array((-0.68, 0.0, 0.73))), unit(np.array((-0.73, 0.0, -0.68)))
    tone *= 1.0 - 0.82 * smoothstep(0.55, 0.85, abs(face_ @ row_)) * fingerish
    tone *= 1.0 - 0.7 * smoothstep(0.35, 0.75, face_ @ palm_)
    tone *= 1.0 + 0.45 * smoothstep(0.5, 0.9, -(face_ @ palm_))
    steel = np.array((0.46, 0.5, 0.58))
    art = np.tile(steel, (size, size, 1))
    art[on] = np.clip(steel * tone[:, None], 0, 1)
    art = spread(art ** (1 / 2.2), on.astype(float))
    raw = io.BytesIO()
    Image.fromarray((np.clip(art, 0, 1) * 255).round().astype(np.uint8)).save(raw, "WEBP", quality=92, method=6)
    glb.bin += b"\0" * (-len(glb.bin) % 4)
    doc["bufferViews"].append({"buffer": 0, "byteOffset": len(glb.bin), "byteLength": len(raw.getvalue())})
    glb.bin += raw.getvalue()
    doc["images"].append({"name": "chrome_hand_colour", "mimeType": "image/webp", "bufferView": len(doc["bufferViews"]) - 1})
    doc["textures"].append({"sampler": 0, "extensions": {"EXT_texture_webp": {"source": len(doc["images"]) - 1}}})
    painted = len(doc["textures"]) - 1
    parts["chrome"] = [(Q, N, T, jj, ww, uv)]
    # the wrist: a sleeve from well up the arm to the heel of the hand, as wide as what it covers, so nothing floats
    all_ = np.r_[local[arm], q]
    heights, around = (-0.068, -0.06, -0.04, -0.015, 0.008, 0.014), 20
    angle = np.arange(around) / around * 2 * np.pi
    rings = []
    for k, y in enumerate(heights):
        band = all_[abs(all_[:, 1] - y) < 0.007]
        lo, hi = np.percentile(band, 4, 0), np.percentile(band, 96, 0)
        middle = np.array(((lo[0] + hi[0]) * 0.5, y, (lo[2] + hi[2]) * 0.5))
        half = (hi - lo) * 0.5 * (0.86 if k in (0, len(heights) - 1) else 1.04)  # the ends tuck in
        rings.append(middle + np.stack([np.cos(angle) * half[0], np.zeros(around), np.sin(angle) * half[2]], 1))
    p = np.concatenate(rings)
    t = []
    for k in range(len(heights) - 1):
        for i in range(around):
            a, b = k * around + i, k * around + (i + 1) % around
            t += [(a, b, b + around), (a, b + around, a + around)]
    t = np.array(t)
    out_ = np.stack([np.cos(angle), np.zeros(around), np.sin(angle)], 1)
    n = np.tile(out_, (len(heights), 1))
    face = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
    flip = (face * n[t[:, 0]]).sum(1) < 0
    t[flip] = t[flip][:, ::-1]
    world = np.linalg.inv(binds[left])
    p = (np.c_[p, np.ones(len(p))] @ world.T)[:, :3]
    j, w = np.zeros((len(p), 4), int), np.zeros((len(p), 4))
    j[:, 0], w[:, 0] = names.index("hand.L"), 1.0
    j[:2 * around, 0] = names.index("forearm.L")  # the far end stays with the arm when the wrist bends
    parts["chrome_joint"].append((p, unit(n @ world[:3, :3].T), t, j, w))

    for title, colour, rough in (("chrome", (0.2, 0.22, 0.27), 0.34), ("chrome_joint", (0.1, 0.11, 0.14), 0.45)):
        doc["materials"].append({"name": title, "doubleSided": False, "pbrMetallicRoughness": {"baseColorFactor": [*colour, 1.0], "metallicFactor": 1.0, "roughnessFactor": rough}})
        if title == "chrome":
            doc["materials"][-1]["pbrMetallicRoughness"].update(baseColorFactor=[1.0, 1.0, 1.0, 1.0], baseColorTexture={"index": painted})
        base, got = 0, [[], [], [], [], [], []]
        for piece in parts[title]:
            p, n, t, j, w = piece[:5]
            for k, v in enumerate((p, n, t + base, j, w, piece[5] if len(piece) > 5 else np.zeros((len(p), 2)))):
                got[k].append(v)
            base += len(p)
        p, n, t, j, w, st = [np.concatenate(v) for v in got]
        where = glb.add(p, 5126, "VEC3", 34962)
        doc["accessors"][where]["min"], doc["accessors"][where]["max"] = np.float32(p).min(0).tolist(), np.float32(p).max(0).tolist()
        doc["meshes"][0]["primitives"].append({"attributes": {"POSITION": where, "NORMAL": glb.add(n, 5126, "VEC3", 34962), "TEXCOORD_0": glb.add(st, 5126, "VEC2", 34962),
            "JOINTS_0": glb.add(j, 5121, "VEC4", 34962), "WEIGHTS_0": glb.add(w, 5126, "VEC4", 34962)}, "indices": glb.add(t.reshape(-1, 1), 5123, "SCALAR", 34963), "material": len(doc["materials"]) - 1})
        print(title, len(t), "triangles")
    skin["inverseBindMatrices"] = glb.add(binds.transpose(0, 2, 1).reshape(-1, 16), 5126, "MAT4")
    print("old hand: %d triangles out" % gone.sum())
    glb.compact()
    glb.save(path)


def tris_welded(Q, tris):
    first = np.unique(Q.round(6), axis=0, return_index=True, return_inverse=True)
    return first[1][first[2].ravel()][tris]


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    {"cut": cut, "graft": graft, "unline": unline_model, "chrome": chrome}[a[0]](*a[1:])
