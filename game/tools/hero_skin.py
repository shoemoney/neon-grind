#!/usr/bin/env python3
"""The hero's face from a metre away: pores, creases, stubble, uneven colour and uneven shine, worked out on the head itself
(in metres), so that nothing jumps at the seams of his picture. His features, their places and their sizes are not touched:
lines and hairs that are in his picture already are drawn a little clearer, and the rest is what every skin has.

    RIG_SRC=/folder/with/the/originals tools/hero_skin.py [out folder]

Reads hero_head_albedo.png and hero_body_albedo.png (his pictures as they came with the sculpt) from RIG_SRC. Writes the picture into hero.glb and
hero/head_{normal,orm}.webp; the body's maps are hero_detail.py's. Skin round the eyes is left as it is: the lids are a copy."""
import io
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from hero_detail import OUT, ROOT, blur, images, load, places, smoothstep
from hero_hands import Glb

SIZE = 2048
PICTURE, BODY = "texture_pbr_20250901.001", "texture_pbr_20250901"
TONE = 0.76  # look/characters.gd SKIN_TONE: it exposes head and hand; the skin of the forearm shares the jacket's material and gets it here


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
    x, y, z = p.T
    side = np.abs(x)
    picture = np.asarray(Image.open(Path(os.environ["RIG_SRC"]) / "hero_head_albedo.png").convert("RGB"), np.float32) / 255.0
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
    ears = smoothstep(0.071, 0.078, side)
    crown = smoothstep(1.735, 1.77, y)
    # where hair would grow if he let it: round the back and the sides, high above the ears
    shaved = smoothstep(-0.045, -0.02, z) * smoothstep(1.785, 1.755, y) * smoothstep(1.60, 1.63, y) * (1 - ears)
    jaw = smoothstep(1.625, 1.60, y - 0.12 * np.clip(side - 0.03, 0, 1)) * smoothstep(1.545, 1.56, y) * smoothstep(0.02, -0.02, z) * (1 - hair) * (1 - lips)

    a, b = cells(p, 0.00115)
    pit = np.exp(-(a / 0.30) ** 2)                      # pores
    net = np.clip((b - a) * 2.0, 0, 1)                   # the net of fine lines between them
    c, _d = cells(p, 0.0021, 20)
    root = np.exp(-(cells(p, 0.0008, 40)[0] / 0.33) ** 2)  # stubble, hair by hair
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
    calm = np.clip(1.0 - np.maximum(hair, mouth), 0, 1)  # beard and lips are drawn well enough
    gain = 1.0 + free * calm * np.clip(fine * 0.8 + lines * 0.7, -0.09, 0.05) * face / np.maximum(here, 0.35)
    gain *= 1.0 + free * skin * (patchy * 0.085 - pit * (0.03 + 0.06 * open_) - spots * 0.055 * (0.4 + crown))
    gain *= 1.0 - free * (shaved * (0.05 + 0.17 * root) + jaw * (0.05 + 0.20 * root))
    col *= gain[:, None]
    red = free * skin * (np.clip(cheek * 0.8 + nose * 0.75 + ears * 0.9, 0, 1) * 0.03 + blood * 0.045)
    col *= np.stack([1 + red * 0.6, 1 - red, 1 - red * 0.8], 1)
    grey = free * (shaved * 0.05 + jaw * 0.07)
    col *= np.stack([1 - grey, 1 - grey * 0.4, 1 + grey * 0.25], 1)
    out = picture.copy()
    out[rows, cols] = np.clip(col, 0, 1)
    out = spread(out, on)

    # ---------------------------------------------------------------- relief
    height = np.zeros((SIZE, SIZE), np.float32)
    h = skin * (net * 0.20 - pit * (0.18 + 0.42 * open_)) - skin * np.exp(-(c / 0.28) ** 2) * 0.35 * open_ + (shaved + jaw) * root * 0.30
    h = h * (1 - lips) + lips * np.sin(x * 2 * np.pi / 0.0016 + 3 * noise(p, 0.004, 9)) * 0.22
    h += np.clip(lines * 6.5, -0.65, 0.5) * face * calm + np.clip(fine * 6.0, -0.45, 0.5) * face * (1 - mouth)
    height[rows, cols] = h
    write("head", normal, height * blur(on, 2) ** 2, OUT_DIR)

    # ---------------------------------------------------------------- shine
    r = 0.55 + 0.05 * patchy * 2 + pit * 0.12 + (1 - net) * 0.05
    r -= nose * 0.13 + brow * 0.09 + cheek * 0.03
    r += crown * 0.055 + shaved * 0.05 + jaw * 0.06 + ears * 0.04 + hair * 0.27
    r = r * (1 - lips) + lips * 0.36
    keep = eyes[:]
    orm[rows, cols, 1] = np.clip(r * (1 - keep) + 0.52 * keep, 0.3, 0.95)
    orm[..., 1] = spread(orm[..., 1:2], on)[..., 0]
    Image.fromarray((np.clip(orm, 0, 1) * 255).round().astype(np.uint8)).save(OUT_DIR / "head_orm.webp", quality=90, method=6)

    put(glb, PICTURE, out)
    body = np.asarray(Image.open(Path(os.environ["RIG_SRC"]) / "hero_body_albedo.png").convert("RGB"), np.float32) / 255.0
    arm = np.asarray(Image.open(ROOT / "assets/models/chars/hero_skin.png").convert("L").resize(body.shape[1::-1], Image.BICUBIC), np.float32)[..., None] / 255.0
    put(glb, BODY, body * (1 - np.clip(arm, 0, 1) * (1 - TONE ** (1 / 2.2))))
    glb.compact()
    glb.save(MODEL)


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


def write(name, normal, height, folder):
    n = normal * 2.0 - 1.0
    n[..., 0] -= np.roll(height, -1, 1) - np.roll(height, 1, 1)
    n[..., 1] += np.roll(height, -1, 0) - np.roll(height, 1, 0)  # glTF normals are Y up while image rows run down
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).round().astype(np.uint8)).save(folder / f"{name}_normal.webp", quality=90, method=6)


if __name__ == "__main__":
    # with a folder, everything goes there and the game's files stay as they are
    OUT_DIR = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    MODEL = OUT_DIR / "hero.glb" if len(sys.argv) > 1 else ROOT / "assets/models/hero.glb"
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    main()
