#!/usr/bin/env python3
"""The hero's face from a metre away: pores, creases, stubble, uneven colour and uneven shine, worked out on the head itself
(in metres), so that nothing jumps at the seams of his picture. His features, their places and their sizes are not touched:
lines and hairs that are in his picture already are drawn a little clearer, and the rest is what every skin has.

    RIG_SRC=/folder/with/the/originals tools/hero_skin.py [out folder]

Reads hero_head_front.png (tools/hero_front.py; without it hero_head_albedo.png, his picture as it came with the sculpt) from RIG_SRC. Writes the picture into hero.glb and
hero/head_{normal,orm,thin}.webp (needs Blender for the shade in the hollows and for how thin ear and nose are); the body's maps are hero_detail.py's. Skin round the eyes is left as it is: the lids are a copy."""
import io
import os
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image

from hero_detail import OUT, ROOT, blur, images, load, places, smoothstep
from hero_hands import Glb

SIZE = 2048
PICTURE, BODY = "texture_pbr_20250901.001", "texture_pbr_20250901"
TONE = 0.76  # look/characters.gd SKIN_TONE: it exposes head and hand; the skin of the forearm shares the jacket's material and gets it here


# run by Blender: how much of the sky each vertex sees within reach, and how much flesh lies behind it
RAYS = """
import sys, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
d = np.load(sys.argv[-1] + '/in.npz')
P, N = [Vector(v) for v in d['p'].tolist()], [Vector(v).normalized() for v in d['n'].tolist()]
tree = BVHTree.FromPolygons(P, d['t'].tolist())
rng = np.random.default_rng(7)
way = rng.normal(size=(64, 3)); way /= np.linalg.norm(way, axis=1, keepdims=True)
way = [Vector(v) for v in way.tolist()]
out = np.zeros((len(P), 3))
for i, (p, n) in enumerate(zip(P, N)):
    seen, thick = 0.0, []
    for w in way:
        up = (n + w * 0.98).normalized()
        hit = tree.ray_cast(p + n * 0.0006, up, 0.07)[3]
        seen += 1.0 if hit is None else min(1.0, hit / 0.07) ** 0.7
    for w in way[:12]:
        hit = tree.ray_cast(p - n * 0.0004, (-n + w * 0.5).normalized(), 0.05)[3]
        thick.append(0.05 if hit is None else hit)
    out[i] = seen / len(way), float(np.mean(thick)), 0
np.save(sys.argv[-1] + '/out.npy', out)
"""


def shade(glb, surfaces, reach=0.07):
    """(part of the sky seen, metres of flesh behind) for every vertex of the surfaces."""
    P, N, T, at = [], [], [], [0]
    for s in surfaces:
        prim = glb.doc["meshes"][0]["primitives"][s]
        P.append(glb.get(prim["attributes"]["POSITION"]))
        N.append(glb.get(prim["attributes"]["NORMAL"]))
        T.append(glb.get(prim["indices"]).reshape(-1, 3).astype(int) + at[-1])
        at.append(at[-1] + len(P[-1]))
    with tempfile.TemporaryDirectory() as box:
        np.savez(box + "/in.npz", p=np.concatenate(P), n=np.concatenate(N), t=np.concatenate(T))
        Path(box + "/rays.py").write_text(RAYS.replace("0.07", str(reach)))
        subprocess.run(["blender", "-b", "--factory-startup", "--python-exit-code", "1", "-P", box + "/rays.py", "--", box], check=True, stdout=subprocess.DEVNULL)
        out = np.load(box + "/out.npy")
    return [out[a:b] for a, b in zip(at, at[1:])]


def in_pieces(field):
    """The same numbers, worked out a hundred thousand points at a time: that stays in the cache and is several times faster."""
    def run(p, *rest):
        parts = [field(p[i:i + 100000], *(r[i:i + 100000] if np.ndim(r) else r for r in rest)) for i in range(0, len(p), 100000)]
        return tuple(np.concatenate(k) for k in zip(*parts)) if isinstance(parts[0], tuple) else np.concatenate(parts)
    return run


@in_pieces
def noise(p, cell, seed=0):
    """Smooth value noise, 0..1, cells of `cell` metres."""
    q = p / cell + 1000.0
    i, out = np.floor(q).astype(np.int64), 0.0
    f = q - i
    f = f * f * (3 - 2 * f)
    for k in range(8):
        d = np.array([k & 1, k >> 1 & 1, k >> 2])
        n = scramble(i + d, seed)
        out = out + n * np.prod(np.where(d, f, 1 - f), 1)
    return out.astype(np.float32)


def scramble(i, seed):
    h = (i[:, 0] * 73856093) ^ (i[:, 1] * 19349663) ^ (i[:, 2] * 83492791) ^ (seed * 7919 + 13)
    h = (h ^ (h >> 13)) * 1274126177 & 0x7FFFFFFF
    return ((h ^ (h >> 16)) % 65521) / 65520.0


@in_pieces
def cells(p, cell, seed=0):
    """Distance to the nearest and to the second nearest of points strewn one to a cell, in cells."""
    q = (p / cell + 1000.0).astype(np.float64)
    i = np.floor(q).astype(np.int64)
    a = np.full(len(p), 9.0, np.float32)
    b = a.copy()
    for k in range(27):
        j = i + np.array([k % 3 - 1, k // 3 % 3 - 1, k // 9 - 1])
        at = j + np.stack([scramble(j, seed + n) for n in (1, 2, 3)], 1)
        d = np.linalg.norm(at - q, axis=1).astype(np.float32)
        b = np.where(d < a, a, np.minimum(b, d))
        a = np.minimum(a, d)
    return a, b


@in_pieces
def hairs(p, cell, seed, density):
    """1 on a hair cut short: strokes that lean back and down, one to a cell where `density` (0..1) says so."""
    q = np.stack([p[:, 0], (p[:, 1] + 0.35 * p[:, 2]) * 0.42, p[:, 2]], 1) / cell + 1000.0
    i = np.floor(q).astype(np.int64)
    best = np.zeros(len(p), np.float32)
    for k in range(27):
        j = i + np.array([k % 3 - 1, k // 3 % 3 - 1, k // 9 - 1])
        at = j + np.stack([scramble(j, seed + n) for n in (1, 2, 3)], 1)
        d = np.linalg.norm(at - q, axis=1)
        there = np.clip((density - scramble(j, seed + 4)) * 6, 0, 1) * (0.55 + 0.45 * scramble(j, seed + 5))
        best = np.maximum(best, np.exp(-(d / 0.34) ** 2) * there)
    return best.astype(np.float32)


def surroundings(p, value, use, cell=0.012):
    """Mean of value within about three centimetres on the head itself, whatever patch of the picture it comes from."""
    size = 40
    q = (p - np.array([0.0, 1.65, 0.0])) / cell + size / 2
    total, count = np.zeros((size,) * 3), np.zeros((size,) * 3)
    i = tuple(np.clip(np.round(q[use]).astype(int), 0, size - 1).T)
    np.add.at(total, i, value[use])
    np.add.at(count, i, 1.0)
    for _ in range(4):
        for axis in range(3):
            total = total + 0.5 * (np.roll(total, 1, axis) + np.roll(total, -1, axis))
            count = count + 0.5 * (np.roll(count, 1, axis) + np.roll(count, -1, axis))
    mean = total / np.maximum(count, 1e-6)
    f = np.floor(np.clip(q, 0, size - 1.01)).astype(int)
    t, out = np.clip(q, 0, size - 1.01) - f, 0.0
    for k in range(8):
        d = np.array([k & 1, k >> 1 & 1, k >> 2])
        out = out + mean[tuple((f + d).T)] * np.prod(np.where(d, t, 1 - t), 1)
    return out


def main():
    glb = Glb(ROOT / "assets/models/hero.glb")
    names = [m["name"] for m in glb.doc["materials"]]
    surfaces = [n for n, p in enumerate(glb.doc["meshes"][0]["primitives"]) if names[p["material"]] in ("hero_head", "face_eyes")]
    found = [places(glb, s, SIZE) for s in surfaces]
    rows, cols, p = (np.concatenate([f[k] for f in found]) for k in range(3))
    rays = np.concatenate([places(glb, s, SIZE, value=v)[2] for s, v in zip(surfaces, shade(glb, surfaces))])
    sky, flesh = np.clip(rays[:, 0], 0, 1), np.maximum(rays[:, 1], 0)
    x, y, z = p.T
    side = np.abs(x)
    sharp = Path(os.environ["RIG_SRC"]) / "hero_head_front.png"
    if not sharp.exists():
        print("no hero_head_front.png: run tools/hero_front.py first, or his brows and beard go soft again")
        sharp = sharp.with_name("hero_head_albedo.png")
    picture = np.asarray(Image.open(sharp).convert("RGB"), np.float32) / 255.0
    normal, _a, orm = (load(i, SIZE) for i in images()["hero_head"])
    skin = (np.asarray(Image.open(ROOT / "assets/models/chars/hero_head_skin.png").convert("L").resize((SIZE, SIZE)), np.float32) / 255.0)[rows, cols]
    on = np.zeros((SIZE, SIZE), np.float32)
    on[rows, cols] = 1.0
    luma = picture @ np.array([0.3, 0.59, 0.11], np.float32)

    def soft(r):  # of the head only: what lies between the patches does not bleed in
        return blur(luma * on, r) / np.maximum(blur(on, r), 1e-3)

    fine = (luma - soft(3))[rows, cols]      # hairs, pores, lashes
    lines = (soft(1) - soft(12))[rows, cols]  # creases and folds
    here = luma[rows, cols]

    # where things are on this head
    front = smoothstep(-0.045, -0.08, z)
    face = smoothstep(-0.03, -0.06, z) * smoothstep(1.55, 1.57, y)
    eyes = smoothstep(0.062, 0.052, side) * smoothstep(1.655, 1.664, y) * smoothstep(1.718, 1.709, y) * smoothstep(-0.05, -0.062, z)
    free = 1.0 - eyes
    hair = np.clip((0.36 - here) / 0.14, 0, 1) * face      # beard and brows
    lips = np.exp(-((y - 1.604) / 0.009) ** 2) * smoothstep(0.03, 0.022, side) * front * np.clip((picture[rows, cols, 0] - picture[rows, cols, 1] - 0.13) * 12, 0, 1)
    mouth = np.exp(-((y - 1.604) / 0.014) ** 2) * smoothstep(0.036, 0.028, side) * front
    nose = np.exp(-(side / 0.017) ** 2) * smoothstep(1.625, 1.635, y) * smoothstep(1.68, 1.665, y) * front
    cheek = np.exp(-(((side - 0.046) / 0.02) ** 2 + ((y - 1.638) / 0.02) ** 2)) * smoothstep(-0.03, -0.06, z)
    brow = smoothstep(1.705, 1.72, y) * smoothstep(1.765, 1.745, y) * smoothstep(0.06, 0.04, side) * front
    ears = smoothstep(0.071, 0.078, side) * smoothstep(1.735, 1.715, y)  # above them the skull is as wide
    crown = smoothstep(1.735, 1.77, y)
    # where hair would grow if he let it: round the back and the sides; the hairline wanders, and goes back at the temples
    line = y - 1.742 - 0.012 * (noise(p, 0.022, 31) - 0.5) - 0.006 * (noise(p, 0.006, 32) - 0.5)
    back = z + 0.040 + 0.012 * (noise(p, 0.02, 33) - 0.5) + 0.5 * np.clip(y - 1.70, 0, 1)
    shaved = smoothstep(-0.012, 0.012, back) * smoothstep(0.030, -0.014, line) * smoothstep(1.585, 1.625, y) * (1 - ears)
    fuzz = np.clip(shaved + 0.30 * smoothstep(1.70, 1.74, y) * smoothstep(-0.07, -0.03, z) * (1 - ears), 0, 1)  # a few on the top as well
    low = y - 0.12 * np.clip(side - 0.03, 0, 1)
    burn = smoothstep(0.058, 0.066, side) * smoothstep(-0.052, -0.036, z) * smoothstep(-0.008, -0.022, z) * smoothstep(1.70, 1.68, y) * smoothstep(1.60, 1.62, y) * (1 - ears)
    jaw = np.maximum(smoothstep(1.628, 1.598, low) * smoothstep(1.545, 1.565, y) * smoothstep(0.02, -0.02, z), burn * 0.9) * (1 - hair) * (1 - lips)
    jaw = np.clip(jaw * (0.65 + 0.7 * noise(p, 0.012, 34)), 0, 1)

    a, b = cells(p, 0.00115)
    pit = np.exp(-(a / 0.30) ** 2)                      # pores
    net = np.clip((b - a) * 2.0, 0, 1)                   # the net of fine lines between them
    c, _d = cells(p, 0.0021, 20)
    root = np.maximum(hairs(p, 0.00085, 40, np.maximum(jaw * 0.95, fuzz * 0.8)), hairs(p, 0.00115, 50, np.maximum(jaw * 0.55, fuzz * 0.5)))  # stubble, hair by hair
    spots = smoothstep(0.80, 0.9, noise(p, 0.0045, 5)) * noise(p, 0.02, 6)
    patchy = noise(p, 0.016, 1) * 0.6 + noise(p, 0.0055, 2) * 0.4 - 0.5
    blood = noise(p, 0.011, 3) - 0.5
    open_ = np.clip(nose + cheek * 0.9 + brow * 0.45, 0, 1)

    # ---------------------------------------------------------------- colour
    col = picture[rows, cols].astype(np.float64)
    # his picture is a patchwork, and beside the face the patches do not match: bring each to the mean of its surroundings
    level = smoothstep(0.048, 0.062, side) + smoothstep(1.575, 1.555, y) + smoothstep(1.735, 1.75, y) + smoothstep(-0.03, -0.01, z)
    level = level + 0.45 * np.exp(-((side - 0.015) / 0.008) ** 2) * smoothstep(1.63, 1.64, y) * smoothstep(1.685, 1.675, y) * front
    level = np.clip(level, 0, 1) * (1 - np.clip(hair * 2, 0, 1)) * (1 - ears) * free
    plain = level * skin > 0.3
    for k in range(3):
        channel = picture[..., k]
        patch = (blur(channel * on, 10) / np.maximum(blur(on, 10), 1e-3))[rows, cols]
        around = surroundings(p, patch, plain)
        col[:, k] *= 1 + level * skin * np.clip(around / np.maximum(patch, 0.05) - 1, -0.45, 0.45)
        # on the bald part nothing is drawn but the edges of those patches: there the surroundings are the picture
        bald = smoothstep(1.728, 1.748, y + 0.25 * np.clip(z + 0.05, 0, 0.1)) * (1 - ears) * (1 - np.clip(hair * 2, 0, 1)) * free * skin
        col[:, k] += bald * 0.85 * (around * (1 + 0.5 * np.clip(fine, -0.05, 0.05)) - col[:, k])
    calm = np.clip(1.0 - np.maximum(hair, mouth), 0, 1)  # beard and lips are drawn well enough
    gain = 1.0 + free * calm * np.clip(fine * 0.8 + lines * 0.7, -0.09, 0.05) * face / np.maximum(here, 0.35)
    gain *= 1.0 + free * skin * (patchy * 0.055 - pit * (0.03 + 0.06 * open_) - spots * 0.03 * (0.4 + crown))
    gain *= 1.0 - free * np.clip(shaved * 0.19 + jaw * 0.15 + root * (0.19 + 0.20 * jaw), 0, 0.65)
    # brows and beard: a head is ninety pixels high in play, and there they were as pale as the skin round them
    brows = hair * smoothstep(1.706, 1.712, y)
    gain *= 1.0 - np.maximum(brows * 0.42, free * hair * smoothstep(1.66, 1.64, y) * 0.30)
    # the hollows: under the brow, beside the nose, under lip and jaw, in the ear. This is what holds a face together when it is forty pixels high
    hollow = np.clip(1.0 - sky, 0, 1)
    gain *= 1.0 - free * np.clip(hollow - 0.10, 0, 1) * 0.42
    col *= gain[:, None]
    red = free * skin * (np.clip(cheek * 0.8 + nose * 0.75 + ears * 0.9, 0, 1) * 0.03 + blood * 0.045)
    col *= np.stack([1 + red * 0.6, 1 - red, 1 - red * 0.8], 1)
    grey = free * (shaved * 0.10 + jaw * 0.10)
    warm = free * skin * np.clip(hollow - 0.10, 0, 1) * 0.16  # shade on skin is red, not black
    col *= np.stack([1 + warm, 1 - warm * 0.2, 1 - warm * 0.5], 1)
    col *= np.stack([1 - grey, 1 - grey * 0.4, 1 + grey * 0.25], 1)
    out = picture.copy()
    out[rows, cols] = np.clip(col, 0, 1)
    out = spread(out, on)

    # ---------------------------------------------------------------- relief
    height = np.zeros((SIZE, SIZE), np.float32)
    h = skin * (net * 0.20 - pit * (0.18 + 0.42 * open_)) - skin * np.exp(-(c / 0.28) ** 2) * 0.35 * open_ + root * 0.45
    h = h * (1 - lips) + lips * np.sin(x * 2 * np.pi / 0.0016 + 3 * noise(p, 0.004, 9)) * 0.22
    h += np.clip(lines * 6.5, -0.65, 0.5) * face * calm + np.clip(fine * 6.0, -0.45, 0.5) * face * (1 - mouth)
    height[rows, cols] = h
    # and what is wider than a pore: a skull is not a billiard ball. Metres; folds at the nape, veins at the temple, the dents of the crown
    bump = 0.0011 * (noise(p, 0.030, 60) - 0.5) + 0.00042 * (noise(p, 0.009, 61) - 0.5)
    nape = smoothstep(0.03, 0.06, z) * smoothstep(1.66, 1.63, y) * smoothstep(0.06, 0.03, side)
    fold = np.abs(((y + 0.004 * noise(p, 0.02, 62)) / 0.019) % 1.0 - 0.5) * 2
    bump = bump - nape * 0.0011 * smoothstep(0.22, 0.0, fold)
    vein = np.abs(noise(p * np.array([1.0, 0.6, 1.0]), 0.024, 63) - 0.5)
    bump = bump + 0.00028 * smoothstep(0.045, 0.0, vein) * smoothstep(0.35, 0.65, noise(p, 0.03, 64)) * smoothstep(0.055, 0.065, side) * smoothstep(1.69, 1.71, y) * smoothstep(1.765, 1.745, y) * (1 - ears)
    bump *= skin * free * (1 - np.clip(hair + mouth, 0, 1)) * (1 - 0.6 * face)
    texel = np.median(np.linalg.norm(np.diff(p, axis=0)[np.diff(cols) == 1], axis=1))
    print("a texel is %.2f mm" % (texel * 1000))
    broad = np.zeros((SIZE, SIZE, 1), np.float32)
    broad[rows, cols, 0] = bump / texel
    broad = spread(broad, on)[..., 0]
    write("head", normal, height * blur(on, 2) ** 2, OUT_DIR, broad)

    # ---------------------------------------------------------------- shine
    # grease where the glands are, dry cheeks, and never the same over two centimetres: a highlight has to break up
    sweat = noise(p, 0.013, 70) * 0.6 + noise(p, 0.0045, 71) * 0.4 - 0.5
    r = 0.585 + sweat * 0.27 + pit * 0.12 + (1 - net) * 0.06
    r -= nose * 0.18 + brow * 0.15  - crown * 0.05
    r += cheek * 0.06 + shaved * 0.09 + root * 0.10 + jaw * 0.08 + ears * 0.04 + hair * 0.27
    r = r * (1 - lips) + lips * 0.36
    keep = eyes[:]
    orm[rows, cols, 1] = np.clip(r * (1 - keep) + 0.52 * keep, 0.3, 0.95)
    orm[rows, cols, 0] = np.clip(0.25 + 0.75 * sky ** 0.8 / np.percentile(sky ** 0.8, 80), 0, 1)
    orm = spread(orm, on)
    # light through ear and nostril: what is thinner than a centimetre glows red
    thin = np.zeros((SIZE, SIZE, 3), np.float32)
    through = np.exp(-(flesh / 0.0075) ** 1.5) * np.clip(ears + nose * 0.22, 0, 1)
    thin[rows, cols] = through[:, None] * np.array([0.50, 0.13, 0.07])
    thin = spread(thin, on).reshape(512, SIZE // 512, 512, SIZE // 512, 3).mean((1, 3))
    Image.fromarray((np.clip(thin, 0, 1) * 255).round().astype(np.uint8)).save(OUT_DIR / "head_thin.webp", quality=90, method=6)
    Image.fromarray((np.clip(orm, 0, 1) * 255).round().astype(np.uint8)).save(OUT_DIR / "head_orm.webp", quality=90, method=6)

    put(glb, PICTURE, out)
    glb.compact()
    glb.save(MODEL)


def retouch(path, orm_path=OUT / "head_orm.webp"):
    """What the title showed of the finished head: brows a black bar over black sockets, one orange-brown all over.
    Brows thinner and lighter, less shade baked round the eyes, redder nose, cheeks and ears, a paler scalp.
    tools/hero_skin.py retouch [hero.glb]     Once, on a finished model (no originals needed)."""
    glb = Glb(path)
    if glb.doc["asset"].get("extras", {}).get("retouched"):
        sys.exit("this file is retouched already")
    names = [m["name"] for m in glb.doc["materials"]]
    surfaces = [n for n, p in enumerate(glb.doc["meshes"][0]["primitives"]) if names[p["material"]] in ("hero_head", "face_eyes")]
    found = [places(glb, s, SIZE) for s in surfaces]
    rows, cols, p = (np.concatenate([f[k] for f in found]) for k in range(3))
    x, y, z = p.T
    side = np.abs(x)
    image = next(i for i in glb.doc["images"] if i["name"] == PICTURE)
    view = glb.doc["bufferViews"][image["bufferView"]]
    at = view.get("byteOffset", 0)
    picture = np.asarray(Image.open(io.BytesIO(bytes(glb.bin[at:at + view["byteLength"]]))).convert("RGB").resize((SIZE, SIZE)), np.float32) / 255.0
    col = picture[rows, cols].astype(np.float64)
    weights = np.array((0.3, 0.59, 0.11))
    front = smoothstep(-0.045, -0.075, z)
    brow = smoothstep(1.694, 1.699, y) * smoothstep(1.728, 1.718, y) * smoothstep(0.066, 0.056, side) * smoothstep(0.006, 0.014, side) * front
    skin = np.median(col[(y > 1.735) & (y < 1.75) & (side < 0.04) & (z < -0.07)], axis=0)
    dark = np.clip((skin @ weights - col @ weights) / (skin @ weights), 0, 1)
    # the lower edge goes furthest: that is what makes them thinner and gets them off the eyes
    lift = brow * smoothstep(0.08, 0.3, dark) * (0.26 + 0.42 * smoothstep(1.705, 1.699, y))
    col += lift[:, None] * (skin * 0.94 - col)
    socket = np.exp(-(((side - 0.033) / 0.024) ** 2 + ((y - 1.690) / 0.017) ** 2)) * front
    col *= (1 + 0.16 * socket * (1 - brow))[:, None]
    nose = np.exp(-(side / 0.019) ** 2) * smoothstep(1.625, 1.638, y) * smoothstep(1.672, 1.652, y) * front
    cheek = np.exp(-(((side - 0.048) / 0.022) ** 2 + ((y - 1.642) / 0.022) ** 2)) * smoothstep(-0.03, -0.06, z)
    ears = smoothstep(0.071, 0.078, side) * smoothstep(1.735, 1.715, y)
    red = np.clip(nose + ears, 0, 1)  # his cheeks are pink enough in the picture
    col *= 1 + red[:, None] * np.array((0.015, -0.03, -0.022))
    scalp = smoothstep(1.728, 1.768, y)
    col += (scalp * 0.22)[:, None] * ((col @ weights)[:, None] - col)
    col *= (1 + 0.05 * scalp)[:, None]
    out = picture.copy()
    out[rows, cols] = np.clip(col, 0, 1)
    on = np.zeros((SIZE, SIZE), np.float32)
    on[rows, cols] = 1.0
    put(glb, PICTURE, spread(out, on))
    orm = np.asarray(Image.open(orm_path).convert("RGB"), np.float32).copy() / 255.0
    r = rows * orm.shape[0] // SIZE, cols * orm.shape[1] // SIZE
    open_ = np.clip(socket * 1.3 + brow, 0, 1) * 0.75
    orm[r[0], r[1], 0] += open_ * (1.0 - orm[r[0], r[1], 0])
    Image.fromarray((orm * 255).round().astype(np.uint8)).save(orm_path, quality=90, method=6)
    glb.doc["asset"].setdefault("extras", {})["retouched"] = True
    glb.compact()
    glb.save(path)


def put(glb, name, picture):
    raw = io.BytesIO()
    Image.fromarray((np.clip(picture, 0, 1) * 255).round().astype(np.uint8)).save(raw, "WEBP", quality=93, method=6)
    while len(glb.bin) % 4:
        glb.bin.append(0)
    glb.doc["bufferViews"].append({"buffer": 0, "byteOffset": len(glb.bin), "byteLength": len(raw.getvalue())})
    glb.bin += raw.getvalue()
    next(i for i in glb.doc["images"] if i["name"] == name)["bufferView"] = len(glb.doc["bufferViews"]) - 1


def spread(a, on):
    """Carry the edge of every patch a few texels outward, so nothing foreign is filtered in."""
    a, on = a.copy(), on.copy()
    for _ in range(6):
        total, count = np.zeros_like(a), np.zeros_like(on)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            total += np.roll(a * on[..., None], (dy, dx), (0, 1))
            count += np.roll(on, (dy, dx), (0, 1))
        new = (on == 0) & (count > 0)
        a[new] = total[new] / count[new][:, None]
        on[new] = 1
    return a


def write(name, normal, height, folder, broad=0.0):
    n = normal * 2.0 - 1.0
    if np.ndim(broad):  # a real height, in texels
        n[..., 0] -= (np.roll(broad, -1, 1) - np.roll(broad, 1, 1)) * 0.5
        n[..., 1] += (np.roll(broad, -1, 0) - np.roll(broad, 1, 0)) * 0.5
    n[..., 0] -= np.roll(height, -1, 1) - np.roll(height, 1, 1)
    n[..., 1] += np.roll(height, -1, 0) - np.roll(height, 1, 0)  # glTF normals are Y up while image rows run down
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).round().astype(np.uint8)).save(folder / f"{name}_normal.webp", quality=90, method=6)


if __name__ == "__main__":
    if sys.argv[1:2] == ["retouch"]:
        retouch(sys.argv[2] if len(sys.argv) > 2 else ROOT / "assets/models/hero.glb")
        sys.exit()
    # with a folder, everything goes there and the game's files stay as they are
    OUT_DIR = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    MODEL = OUT_DIR / "hero.glb" if len(sys.argv) > 1 else ROOT / "assets/models/hero.glb"
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    main()
