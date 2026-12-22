#!/usr/bin/env python3
"""Bake surface detail for the hero from his own maps: leather grain and creases, cloth twill, skin pores.
Colour is not touched. Everything is generated here, nothing is downloaded. Usage: tools/hero_detail.py
Writes assets/models/hero/{body,head}_{normal,orm}.webp, which player/rider_visual.gd puts on the hero."""
import io, json, struct
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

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


def body(maps):
    size = 4096
    normal, albedo, orm = load(maps[0], size), load(maps[1], size), load(maps[2], size)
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
    write("body", normal, height, np.asarray(orm), 82)


def head(maps):
    size = 2048
    normal, albedo, orm = load(maps[0], size), load(maps[1], size), load(maps[2], size)
    skin = np.asarray(Image.open(ROOT / "assets/models/chars/hero_head_skin.png").convert("L").resize((size, size)), np.float32) / 255.0
    pores = tile(cells(1024, 5), size)
    lines = tile(cells(1024, 11), size)
    luma = albedo.mean(2)
    fine = np.clip((blur(luma, 1) - blur(luma, 7)) * 5.0, -0.5, 0.5)  # creases, lids and stubble from the photo
    height = skin * (pores * 0.09 + lines * 0.05) + fine * 0.8
    oil = tile(unit(blur(rng.standard_normal((1024, 1024)).astype(np.float32), 60)), size)
    orm[..., 1] += skin * ((1 - pores) * 0.09 + oil * 0.04)
    write("head", normal, height, np.asarray(orm), 88)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    maps = images()
    body(maps["hero"])
    head(maps["hero_head"])
    (OUT / "CREDITS.txt").write_text("body_*.webp, head_*.webp: baked by tools/hero_detail.py from this project's own hero maps and procedural noise.\nNo third-party assets.\n")
