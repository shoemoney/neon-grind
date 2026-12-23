#!/usr/bin/env python3
"""Bake surface detail for the hero from his own maps: leather grain and creases, cloth twill, skin pores.
Everything is generated here, nothing is downloaded. Usage: RIG_SRC=/folder/with/the/originals tools/hero_detail.py body|hand [out folder]
The body also gets its colour: shade in the folds and worn leather (tools/hero_cloth.py). The head is tools/hero_skin.py's now.
Writes assets/models/hero/{body,head}_{normal,orm}.webp, which player/rider_visual.gd puts on the hero."""
import io, json, os, struct, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

from hero_hands import Glb

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/models/hero"
rng = np.random.default_rng(2089)


def images():
    raw = (ROOT / "assets/models/hero.glb").read_bytes()
    n = struct.unpack("<I", raw[12:16])[0]
    doc, data = json.loads(raw[20:20 + n]), raw[28 + n:]
    pics = []
    for i in doc["images"]:
        v = doc["bufferViews"][i["bufferView"]]
        at = v.get("byteOffset", 0)
        pics.append(Image.open(io.BytesIO(data[at:at + v["byteLength"]])).convert("RGB"))
    def source(ref):
        t = doc["textures"][ref["index"]]
        return pics[t["extensions"]["EXT_texture_webp"]["source"]]
    out = {}
    for m in doc["materials"][:2]:
        p = m["pbrMetallicRoughness"]
        out[m["name"]] = [source(m["normalTexture"]), source(p["baseColorTexture"]), source(p["metallicRoughnessTexture"])]
    return out


def blur(a, r):
    lo, hi = float(a.min()), float(a.max())
    if hi - lo < 1e-6:
        return a
    # 32-bit float images cannot be Gaussian blurred by PIL: box filter three times by running sums
    k = max(1, int(r * 1.0))
    for _ in range(3):
        for axis in (0, 1):
            pad = [(0, 0), (0, 0)]
            pad[axis] = (k + 1, k)
            c = np.cumsum(np.pad(a, pad, mode="wrap"), axis=axis, dtype=np.float64)
            n = a.shape[axis]
            hi_i, lo_i = np.arange(2 * k + 1, 2 * k + 1 + n), np.arange(0, n)
            a = ((np.take(c, hi_i, axis) - np.take(c, lo_i, axis)) / (2 * k + 1)).astype(np.float32)
    return a


def unit(a):
    a = a - a.mean()
    return a / (a.std() + 1e-6)


def cells(size, cell):
    """Distance to the nearest of jittered points minus the next: pebbled leather, valleys at 0."""
    n = size // cell
    pts = rng.random((n, n, 2)).astype(np.float32)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / cell
    cx, cy = x.astype(int), y.astype(int)
    a = np.full((size, size), 9.0, np.float32)
    b = a.copy()
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            p = pts[(cy + dy) % n, (cx + dx) % n]
            d = np.hypot(cx + dx + p[..., 0] - x, cy + dy + p[..., 1] - y)
            b = np.where(d < a, a, np.minimum(b, d))
            a = np.minimum(a, d)
    return np.clip((b - a) * 2.2, 0, 1)


def tile(a, size):
    r = size // a.shape[0]
    return np.tile(a, (r, r))


def load(pic, size):
    return np.asarray(pic.resize((size, size), Image.BICUBIC), np.float32) / 255.0


def write(name, normal, height, orm, quality):
    gx = np.roll(height, -1, 1) - np.roll(height, 1, 1)
    gy = np.roll(height, -1, 0) - np.roll(height, 1, 0)
    n = normal * 2.0 - 1.0
    # glTF normals are Y up while image rows run down
    n[..., 0] -= gx
    n[..., 1] += gy
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).round().astype(np.uint8)).save(OUT / f"{name}_normal.webp", quality=quality, method=6)
    Image.fromarray((np.clip(orm, 0, 1) * 255).round().astype(np.uint8)).save(OUT / f"{name}_orm.webp", quality=88, method=6)


def smoothstep(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def places(glb, surface, size, keep=None, value=None):
    """Which point of the body each texel lies on: (rows, columns, positions). `keep` limits it to triangles
    whose vertices it holds for. With `value`, three numbers to a vertex, those instead of the point."""
    prim = glb.doc["meshes"][0]["primitives"][surface]
    P, UV = glb.get(prim["attributes"]["POSITION"]), glb.get(prim["attributes"]["TEXCOORD_0"])
    tris = glb.get(prim["indices"]).reshape(-1, 3)
    if keep is not None:
        tris = tris[keep[tris].all(1)]
    if value is not None:
        P = value
    hit = np.zeros((size, size), np.float32)
    where = np.zeros((size, size, 3), np.float32)
    for t in tris:
        q = UV[t] * size - 0.5
        lo, hi = np.floor(q.min(0)).astype(int), np.ceil(q.max(0)).astype(int) + 1
        lo, hi = np.maximum(lo, 0), np.minimum(hi, size)
        if (hi - lo).min() <= 0 or (hi - lo).max() > 700:
            continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        e0, e1 = q[1] - q[0], q[2] - q[0]
        det = e0[0] * e1[1] - e0[1] * e1[0]
        if abs(det) < 1e-9:
            continue
        dx, dy = x - q[0, 0], y - q[0, 1]
        b = (dx * e1[1] - dy * e1[0]) / det
        c = (dy * e0[0] - dx * e0[1]) / det
        ok = (b > -0.03) & (c > -0.03) & (b + c < 1.03)
        where[y[ok], x[ok]] = P[t[0]] + b[ok][:, None] * (P[t[1]] - P[t[0]]) + c[ok][:, None] * (P[t[2]] - P[t[0]])
        hit[y[ok], x[ok]] = 1
    rows, cols = np.where(hit > 0)
    return rows, cols, where[rows, cols]


def body(maps):
    from hero_cloth import arm, folds, wear
    from hero_skin import BODY, TONE, noise, put, spread
    size = 4096
    source = Image.open(Path(os.environ["RIG_SRC"]) / "hero_body_albedo.png").convert("RGB")
    normal, albedo, orm = load(maps[0], size), load(source, size), load(maps[2], size)
    skin = np.asarray(Image.open(ROOT / "assets/models/chars/hero_skin.png").convert("L").resize((size, size)), np.float32) / 255.0
    luma = albedo.mean(2)
    metal = orm[..., 2]
    dark = np.clip((0.34 - luma) / 0.1, 0, 1) * (1 - np.clip(metal * 2, 0, 1)) * (1 - skin)
    leather = blur(np.clip((0.62 - orm[..., 1]) / 0.12, 0, 1), 3) * dark
    cloth = np.clip(dark - leather, 0, 1)
    shoes = (1 - np.clip((0.34 - luma) / 0.1, 0, 1)) * (1 - np.clip(metal * 2, 0, 1)) * (1 - skin)
    grain = tile(cells(1024, 8), size)            # about 5 mm pebbles
    warp = tile(unit(blur(rng.standard_normal((2048, 2048)).astype(np.float32), 14)), size)
    crease = np.abs(warp)                          # ridged: fine wandering creases a couple of cm apart
    crease = np.clip(crease / 0.35, 0, 1)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    twill = 0.5 + 0.5 * np.sin((x + y) * 2 * np.pi / 8.0)
    twill *= 0.75 + 0.25 * np.sin((x - y) * 2 * np.pi / 5.0)
    pores = tile(cells(1024, 6), size)
    # the folds are painted into the colour but were missing from the relief: put them back
    soft = blur(luma, 5)
    fold = np.clip((soft - blur(luma, 40)) * 14.0, -1, 1) * (1 - np.clip(blur(np.abs(albedo.max(2) - albedo.min(2)), 6) * 6, 0, 1))
    height = leather * (grain * 0.20 + crease * 0.17) + cloth * twill * 0.16 + skin * pores * 0.10 + shoes * grain * 0.10
    height += (leather + cloth) * fold * 1.3
    worn = tile(unit(blur(rng.standard_normal((2048, 2048)).astype(np.float32), 40)), size)
    orm[..., 1] += leather * ((1 - grain) * 0.14 + (1 - crease) * 0.10 + worn * 0.05) + cloth * ((twill - 0.5) * 0.06 + worn * 0.02)
    orm[..., 1] += skin * ((1 - pores) * 0.10 + worn * 0.03)
    height += skin * tile(cells(1024, 11), size) * 0.05
    # his forearm came pebbled like orange peel: keep a third of it (the right hand has maps of its own)
    calm = (skin * 0.65)[..., None]
    normal = normal * (1 - calm) + np.array((0.5, 0.5, 1.0), np.float32) * calm
    # folds where he bends, in metres, and what years of that did to the leather
    glb = Glb(MODEL)
    rows, cols, at = places(glb, 0, size)
    on = np.zeros((size, size), np.float32)
    on[rows, cols] = 1
    part = {"leather": blur(leather, 2)[rows, cols], "cloth": blur(cloth, 2)[rows, cols]}
    h = folds(at)
    texel = np.median(np.linalg.norm(np.diff(at, axis=0)[np.diff(cols) == 1], axis=1))
    print("a texel is %.2f mm" % (texel * 1000))
    broad = np.zeros((size, size, 1), np.float32)
    flesh = skin[rows, cols] * (np.abs(at[:, 0]) > 0.3)
    dark, red, bumps, dull = arm(at * np.array([-1.0, 1.0, 1.0]) if at[flesh > 0.5][:, 0].mean() < 0 else at)
    broad[rows, cols, 0] = (h * np.clip(part["leather"] + part["cloth"], 0, 1) + bumps * flesh) / texel
    broad = blur(spread(broad, on)[..., 0], 1)
    normal = normal * 2.0 - 1.0
    normal[..., 0] -= (np.roll(broad, -1, 1) - np.roll(broad, 1, 1)) * 0.5
    normal[..., 1] += (np.roll(broad, -1, 0) - np.roll(broad, 1, 0)) * 0.5
    normal = normal / np.linalg.norm(normal, axis=2, keepdims=True) * 0.5 + 0.5
    worn_ = wear(at, h) * part["leather"]
    hollow = (blur(broad, 14) / np.maximum(blur(on, 14), 0.2) - broad)[rows, cols] * texel  # lower than the cloth round it
    deep = np.clip(hollow / 0.0011, 0, 1) * np.clip(part["leather"] * 0.7 + part["cloth"], 0, 1)
    colour = albedo[rows, cols] * (1 - 0.30 * deep[:, None])
    colour += (np.array((0.33, 0.31, 0.30), np.float32) - colour) * (worn_ * 0.26)[:, None]
    fade = part["cloth"] * np.clip(h / 0.0034, 0, 1) # washed cloth is paler where it rubs
    colour *= (1 + 0.28 * fade)[:, None]
    colour *= (1 - 0.85 * dark * flesh)[:, None] * (1 + np.stack([red * 0.05, -red * 0.06, -red * 0.07], 1) * flesh[:, None])
    # the steel arm has been in fights: grease in the joints, dull patches, scratches along it
    steel = np.clip(metal[rows, cols] * 1.4 - 0.2, 0, 1) * (at[:, 0] < -0.3)
    grease = noise(at, 0.013, 160) * 0.6 + noise(at, 0.0045, 161) * 0.4 - 0.5
    scratch = smoothstep(0.035, 0.0, np.abs(noise(at * np.array([1.0, 0.35, 1.0]), 0.0032, 162) - 0.5)) * smoothstep(0.45, 0.7, noise(at, 0.02, 163))
    colour *= (1 - steel * np.clip(0.30 + 0.75 * grease - 0.25 * scratch, 0, 0.6))[:, None] * (1 + steel[:, None] * np.array((-0.05, -0.01, 0.04), np.float32))
    painted = albedo.copy()
    painted[rows, cols] = colour
    painted = spread(painted, on)
    orm[rows, cols, 1] += worn_ * 0.13 + deep * 0.03 + dull * flesh * 0.12 + steel * (0.10 + 0.45 * grease + 0.12 * scratch)
    write("body", normal, height, np.asarray(orm), 82)
    put(glb, BODY, painted * (1 - np.clip(skin, 0, 1)[..., None] * (1 - TONE ** (1 / 2.2))))
    glb.compact()
    glb.save(OUT / "hero.glb" if len(sys.argv) > 2 else MODEL)


def hand():
    """His right hand: the skin of the forearm goes on, with shade between the fingers, red knuckles and tips, and lines in the palm."""
    from hero_cloth import HAND, arm
    from hero_skin import cells as strewn, noise, put, shade, spread
    glb = Glb(OUT / "hero.glb" if len(sys.argv) > 2 else MODEL)
    names = [m["name"] for m in glb.doc["materials"]]
    surface = next(n for n, p in enumerate(glb.doc["meshes"][0]["primitives"]) if names[p["material"]] == "hero_hand_skin")
    source = {k: Image.open(Path(os.environ["RIG_SRC"]) / f"hero_hand_{k}.png").convert("RGB") for k in ("colour", "normal", "orm")}
    size = 1024
    rows, cols, at = places(glb, surface, size)
    rays = places(glb, surface, size, value=shade(glb, [surface], 0.025)[0])[2]
    on = np.zeros((size, size), np.float32)
    on[rows, cols] = 1
    p = at * np.array([np.sign(at[:, 0].mean()), 1.0, 1.0])
    down = smoothstep(0.0, 0.05, np.linalg.norm(p - np.array(HAND), axis=1)) # 0 at the wrist, where it meets the arm
    dark, red, bumps, dull = arm(p)
    hollow = np.clip(1 - rays[:, 0], 0, 1) * down
    tips = smoothstep(0.13, 0.17, np.linalg.norm(p - np.array(HAND), axis=1))
    line = smoothstep(0.045, 0.0, np.abs(noise(p * np.array([1.0, 1.6, 1.0]), 0.013, 150) - 0.5)) * down * 0.18  # more than a hint of it is a scribble
    # skin over joints: fine folds across the fingers, a net of lines everywhere, pores between
    way = np.array(HAND) - np.array((0.365, 1.204, 0.046))
    way = way / np.linalg.norm(way)
    reach = (p - np.array(HAND)) @ way
    across = p - np.array(HAND) - reach[:, None] * way
    fold = smoothstep(0.10, 0.0, np.abs(noise(across * 0.22 + reach[:, None] * way, 0.0036, 151) - 0.5)) * smoothstep(0.35, 0.65, noise(p, 0.012, 152)) * down
    a, b = strewn(p, 0.0016, 153)
    net = np.clip((b - a) * 2.2, 0, 1)
    line = np.maximum(line, fold)
    picture = load(source["colour"], size)
    c = picture[rows, cols] * (1 - 0.85 * dark * (1 - 0.35 * down) - 0.62 * hollow - 0.17 * line - 0.07 * (1 - net) * down)[:, None]
    warm = red * 0.05 + 0.05 * tips + 0.10 * hollow
    picture[rows, cols] = np.clip(c * np.stack([1 + warm, 1 - warm * 1.2, 1 - warm * 1.3], 1), 0, 1)
    put(glb, "hero_hand_colour", spread(picture, on))
    texel = np.median(np.linalg.norm(np.diff(at, axis=0)[np.diff(cols) == 1], axis=1))
    lift = np.zeros((size, size, 1), np.float32)
    lift[rows, cols, 0] = (net * 0.00011 - line * 0.00030 + bumps * 0.8) * (0.3 + 0.7 * down) / texel
    lift = spread(lift, on)[..., 0]
    n = load(source["normal"], size) * 2 - 1
    n[..., 0] -= (np.roll(lift, -1, 1) - np.roll(lift, 1, 1)) * 0.5
    n[..., 1] += (np.roll(lift, -1, 0) - np.roll(lift, 1, 0)) * 0.5
    put(glb, "hero_hand_normal", n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5)
    shine = load(source["orm"], size)
    shine[rows, cols, 1] = np.clip(shine[rows, cols, 1] + 0.06 + dull * 0.12 + (1 - net) * 0.08 + line * 0.10, 0.3, 0.9)
    put(glb, "hero_hand_orm", spread(shine, on))
    glb.compact()
    glb.save(OUT / "hero.glb" if len(sys.argv) > 2 else MODEL)


if __name__ == "__main__":
    sys.modules["hero_detail"] = sys.modules["__main__"]
    MODEL = ROOT / "assets/models/hero.glb"
    if len(sys.argv) > 2:
        OUT = Path(sys.argv[2])
    OUT.mkdir(parents=True, exist_ok=True)
    if "hand" not in sys.argv[1]:
        body(images()["hero"])
    hand()
    (OUT / "CREDITS.txt").write_text("body_*.webp baked by tools/hero_detail.py, head_*.webp by tools/hero_skin.py, from this project's own hero maps and procedural noise.\nNo third-party assets.\n")
