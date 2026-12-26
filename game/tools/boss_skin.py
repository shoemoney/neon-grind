#!/usr/bin/env python3
"""Baron Voss close by and from across the arena: skin with pores, creases and red where blood is near, combed silver hair,
a heavy damask velvet coat with folds that fall and shade in them, worn at the edges,
hammered and chased gold, a scar. All of it is worked out on his body in metres
(the fields of tools/hero_skin.py and tools/hero_cloth.py), so nothing jumps at the seams of his picture; the features and the
cut of the coat stay as sculpted.   RIG_SRC=/folder/with/the/originals tools/boss_skin.py [out.glb]   (needs Blender for the shade)"""
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image

import hero_detail
sys.modules.setdefault("hero_detail", hero_detail)
from hero_cloth import folds, ridge
from hero_detail import ROOT, blur, places, smoothstep
from hero_hands import Glb
from hero_skin import cells, hairs, noise, put, shade, spread

W, H = 2048, 3072
VELVET, SKIN = np.array([0.65, 0.40, 0.40]), np.array([0.90, 0.765, 0.68])  # of the sculpt's own colours: under the arena's lamps they burnt to pink and white
MODEL = ROOT / "assets/models/boss.glb"


def field(rows, cols, v):
    out = np.zeros((H, W) + np.shape(v)[1:], np.float32)
    out[rows, cols] = v
    return out


def main(out):
    glb = Glb(MODEL)
    src = {k: np.asarray(Image.open(Path(os.environ["RIG_SRC"]) / f"boss_{k}.png").convert("RGB").resize((W, H), Image.BICUBIC), np.float32) / 255.0 for k in ("albedo", "normal", "orm")}
    surfaces = [0, 1]
    lit = shade(glb, surfaces, 0.09)
    # his picture is half as high again as it is wide: laid out on a square of 3072 and squeezed
    found = [places(glb, s, H) for s in surfaces]
    rays = [places(glb, s, H, value=v)[2] for s, v in zip(surfaces, lit)]
    rows, cols, p = (np.concatenate([f[k] for f in found]) for k in range(3))
    sky = np.clip(np.concatenate(rays)[:, 0], 0, 1)
    keep = np.unique(rows * W + cols * W // H, return_index=True)[1]
    rows, cols, p, sky = rows[keep], cols[keep] * W // H, p[keep], sky[keep]
    on = field(rows, cols, np.ones(len(rows)))
    x, y, z = p.T
    side = np.abs(x)
    col = src["albedo"][rows, cols].astype(np.float64)
    orm = src["orm"][rows, cols].copy()
    luma, sat = col @ np.array([0.3, 0.59, 0.11]), col.max(1) - col.min(1)
    metal = orm[:, 2]

    head = smoothstep(1.64, 1.69, y)
    skin = np.asarray(Image.open(ROOT / "assets/models/chars/boss_skin.png").convert("L").resize((W, H)), np.float32)[rows, cols] / 255.0
    silver = smoothstep(0.10, 0.05, sat) * smoothstep(0.38, 0.5, luma) * head * (1 - np.clip(metal * 2, 0, 1))
    # a painted highlight is as grey as his hair: hair is where there is a lot of it
    much = blur(field(rows, cols, silver), 20) / np.maximum(blur(on, 20), 0.05)
    silver = silver * smoothstep(0.42, 0.68, much[rows, cols])
    skin = np.maximum(skin, smoothstep(0.0, 0.3, blur(field(rows, cols, skin), 20)[rows, cols]) * head * (1 - np.clip(metal * 2, 0, 1)) * smoothstep(0.45, 0.6, luma) * smoothstep(0.12, 0.08, side))
    skin = np.clip(skin - silver, 0, 1)
    gold = np.clip(metal * 2, 0, 1)
    # chips above his brow that the mask had missed: they get the plain colour of the skin round them, below
    chips = np.clip(smoothstep(-0.07, -0.10, z) * smoothstep(1.822, 1.828, y) * smoothstep(1.858, 1.85, y) * smoothstep(0.075, 0.06, side) * (1 - gold) * (1 - silver) - skin, 0, 1)
    red = smoothstep(0.12, 0.25, col[:, 0] - col[:, 1]) * smoothstep(0.42, 0.34, col[:, 1] + 0.3 * col[:, 2]) * (1 - gold) * (1 - head) * (1 - skin)
    black = smoothstep(0.24, 0.17, luma) * smoothstep(0.10, 0.05, sat) * (1 - gold) * (1 - skin) * (1 - silver)
    cloth = np.clip(red + black, 0, 1)

    # ---------------------------------------------------------------- cloth
    # sleeves and trousers fold as the hero's do, he is a head taller; the skirt of the coat hangs in long tubes from the waist
    k = 1.8 / 1.95
    small = folds(p * np.array([0.92, 0.926, 0.95]) + np.array([0.0, -0.02, 0.0]) * k) * 1.0
    n1, n2 = noise(p, 0.09, 201) - 0.5, noise(p, 0.03, 202) - 0.5
    round_ = np.arctan2(x, -z) * 0.22
    skirt = red * smoothstep(1.12, 0.98, y)
    tube = ridge(round_ / 0.135 + n1 * 1.7 + (y - 0.8) * 0.25 * np.sign(x), 1.2)
    long_ = 0.0046 * tube * smoothstep(0.36, 0.62, noise(p * np.array([1.0, 0.55, 1.0]), 0.15, 230)) *  (0.45 + 0.55 * smoothstep(1.05, 0.6, y))
    waist = red * np.exp(-((y - 1.10) / 0.055) ** 2) * (side < 0.27)
    cinch = 0.0045 * ridge((y + 0.10 * side) / 0.040 + n1 * 1.4 + n2 * 0.4)
    chest = red * smoothstep(1.12, 1.2, y) * (side < 0.30)
    drag = 0.0055 * ridge((y - 0.9 * side) / 0.075 + n1 * 1.6, 1.3) * smoothstep(0.35, 0.6, noise(p, 0.11, 204))
    h = small * (1 - skirt) * (1 - 0.6 * waist) + long_ * skirt + cinch * waist + drag * chest
    h = h * cloth
    broad = field(rows, cols, h)
    mean = blur(broad, 26) / np.maximum(blur(on, 26), 0.2)
    deep = np.clip((mean[rows, cols] - h) / 0.0028, 0, 1) * cloth
    proud = np.clip((h - mean[rows, cols]) / 0.0028, 0, 1) * cloth
    nap = noise(p, 0.024, 205) * 0.6 + noise(p, 0.007, 206) * 0.4 - 0.5     # velvet, stroked this way and that
    weave = 0.5 + 0.5 * np.sin((x + y + z) * 2 * np.pi / 0.0022) * np.sin((x - y) * 2 * np.pi / 0.0022)

    # ---------------------------------------------------------------- skin
    a, b = cells(p, 0.0013, 210)
    pit, net = np.exp(-(a / 0.30) ** 2), np.clip((b - a) * 2.0, 0, 1)
    front = smoothstep(-0.06, -0.10, z) * head
    nose = np.exp(-(side / 0.018) ** 2) * smoothstep(1.745, 1.755, y) * smoothstep(1.81, 1.79, y) * front
    cheek = np.exp(-(((side - 0.048) / 0.02) ** 2 + ((y - 1.768) / 0.02) ** 2)) * head
    brow = smoothstep(1.835, 1.85, y) * front
    eyes = smoothstep(0.062, 0.052, side) * smoothstep(1.782, 1.790, y) * smoothstep(1.832, 1.824, y) * front
    ears = smoothstep(0.080, 0.088, side) * head
    hands = (1 - head) * skin
    lined = np.abs(noise(p * np.array([0.10, 1.0, 0.16]) + 0.0012 * noise(p, 0.02, 211)[:, None], 0.0068, 212) - 0.5)
    crease = smoothstep(0.07, 0.0, lined) * (0.30 * brow + 0.35 * cheek + 0.25 * hands + 0.10)
    age = smoothstep(0.74, 0.85, noise(p, 0.0075, 213)) * noise(p, 0.03, 214)
    patch = noise(p, 0.018, 215) * 0.6 + noise(p, 0.006, 216) * 0.4 - 0.5
    hollow = np.clip(1 - sky - 0.08, 0, 1)
    free = skin * (1 - eyes)

    # ---------------------------------------------------------------- hair and beard: strands along the comb of the sculpt
    luma_map = src["albedo"] @ np.array([0.3, 0.59, 0.11], np.float32)
    comb = (luma_map - blur(luma_map * on, 5) / np.maximum(blur(on, 5), 1e-3))[rows, cols]
    flow = p * np.array([1.0, 0.30, 0.30]) + 0.004 * (noise(p, 0.03, 220)[:, None] - 0.5)
    strand = noise(flow, 0.0011, 221) * 0.6 + noise(flow, 0.0028, 222) * 0.4
    beard = silver * smoothstep(1.79, 1.77, y)

    # ---------------------------------------------------------------- colour
    # the sculpt came with its highlights painted in: wax for good, whatever the lamps do. Down to the skin beside them
    flesh = field(rows, cols, skin)
    under = np.stack([blur(field(rows, cols, col[:, c]) * flesh, 34) / np.maximum(blur(flesh, 34), 0.05) for c in range(3)], 2)[rows, cols]
    glare = np.clip(luma / np.maximum(under @ np.array([0.3, 0.59, 0.11]), 0.05) - 1.02, 0, 1)[:, None] * free[:, None]
    col += (under * 1.02 - col) * np.clip(glare * 7, 0, 0.92)
    gain = 1.0 + red * (0.10 * proud - 0.22 * deep + 0.22 * nap) + black * (0.40 * proud - 0.32 * deep + 0.18 * nap)
    gain -= free * (pit * 0.12 + crease * 0.24 + age * 0.13 * (0.4 + brow) - patch * 0.10 + 0.50 * hollow)
    gain += silver * (comb * 5.0 + (strand - 0.5) * 0.75 - 0.10 - 0.18 * beard - 0.55 * hollow)
    col *= np.clip(gain, 0.2, 1.7)[:, None]
    # painted light and dark, or thirty metres away face, hair and fur are one pale patch
    def spot(sx, sy, wx, wy):
        return np.exp(-((side - sx) / wx) ** 2 - ((y - sy) / wy) ** 2) * front
    dark = 0.50 * spot(0.033, 1.810, 0.021, 0.011) + 0.45 * spot(0.034, 1.827, 0.024, 0.0045) + 0.30 * spot(0.060, 1.757, 0.016, 0.022)
    dark += 0.22 * spot(0.021, 1.775, 0.006, 0.016) + 0.35 * spot(0.0, 1.7385, 0.026, 0.0035) + 0.25 * spot(0.0, 1.722, 0.022, 0.006) + 0.28 * smoothstep(0.055, 0.080, side) * head
    col *= 1 + (SKIN - 1) * skin[:, None]
    col *= (1 - np.clip(dark, 0, 0.7) * skin)[:, None]
    col += (under * 0.80 * SKIN * (1 - np.clip(dark, 0, 0.7))[:, None] - col) * chips[:, None]
    col *= 1 + (VELVET - 1) * red[:, None]
    col *= (1 - silver * (0.36 + 0.18 * beard + 0.14 * smoothstep(0.05, 0.085, side)))[:, None]
    warm = free * (0.045 * nose + 0.06 * cheek + 0.12 * ears + 0.05 * hands + (noise(p, 0.012, 217) - 0.5) * 0.06 + 0.16 * hollow)
    col *= np.stack([1 + warm * 0.5, 1 - warm, 1 - warm * 0.9], 1)
    rub = np.clip(noise(p, 0.010, 218) * 1.6 - 0.75, 0, 1) * proud * red
    col += (np.array([0.40, 0.09, 0.10]) - col) * (0.22 * rub)[:, None]
    shadow = cloth * np.clip(1 - sky - 0.15, 0, 1) * 0.55
    col *= (1 - shadow)[:, None]

    # ---------------------------------------------------------------- what reads across the arena
    # gold that has been worked: hammer dimples, a chased lattice, tarnish where the cloth keeps it from being rubbed
    a_, b_ = cells(p, 0.0075, 240)
    dimple = np.clip(a_ / 0.75, 0, 1) ** 2
    u, v = (x + z) / 0.026, y / 0.026
    chase = np.maximum(smoothstep(0.13, 0.04, np.abs((u + v) % 1 - 0.5)), smoothstep(0.13, 0.04, np.abs((u - v) % 1 - 0.5)))
    scratch = smoothstep(0.10, 0.0, np.abs(noise(p * np.array([1.0, 0.12, 1.0]), 0.0035, 241) - 0.5))
    tarnish = np.clip(noise(p, 0.035, 242) * 1.7 - 0.55 + 0.8 * (1 - sky) - 0.15, 0, 1) * gold
    col *= (1 + gold * (0.16 * (1 - dimple) - 0.10 - 0.30 * chase + 0.18 * scratch))[:, None]
    col += (col * np.array([0.34, 0.27, 0.22]) - col) * (0.75 * tarnish)[:, None]
    # a damask woven into the velvet: a V in a diamond, satin on matte, as big as a hand so it reads from the floor
    du, dv = (np.arctan2(x, -z) * 0.19 + 0.3 * z) / 0.13, y / 0.17
    cu, cv = np.abs(du % 1 - 0.5), (dv + 0.5 * (np.floor(du) % 2)) % 1 - 0.5
    ring = smoothstep(0.09, 0.03, np.abs(cu + np.abs(cv) - 0.40))
    mark = smoothstep(0.08, 0.03, np.abs(cv - (cu * 1.1 - 0.16))) * (cu < 0.24)
    damask = np.clip(ring + mark, 0, 1) * red
    col *= (1 + 0.8 * damask - 0.11 * red)[:, None]
    col += (np.array([0.50, 0.20, 0.08]) - col) * (0.32 * damask)[:, None]
    stripe = smoothstep(0.16, 0.05, np.abs((x + 0.15 * z) / 0.021 % 1 - 0.5)) * black * (1 - head) * (y < 1.12)
    col += (np.array([0.20, 0.19, 0.22]) - col) * (0.55 * stripe)[:, None]
    # an old cut through the left brow and down the cheek
    line = x - 0.047 - (y - 1.80) * 0.22 - 0.004 * (noise(p, 0.012, 243) - 0.5)
    scar = np.exp(-(line / 0.0024) ** 2) * smoothstep(1.755, 1.775, y) * smoothstep(1.862, 1.845, y) * front * skin * (1 - eyes)
    col += (np.array([0.80, 0.47, 0.42]) - col) * (0.75 * scar)[:, None]
    col *= (1 - 0.20 * free * crease)[:, None]

    # ---------------------------------------------------------------- relief
    texel = np.median(np.linalg.norm(np.diff(p, axis=0)[np.diff(rows * W + cols) == 1], axis=1))
    print("a texel is %.2f mm" % (texel * 1000))
    fine = free * (net * 0.16 - pit * 0.50 - crease * 0.9) * 0.0004 + silver * ((strand - 0.5) * 0.0011 + comb * 0.002) + cloth * (weave * 0.00010 + nap * 0.0006)
    fine -= free * 0.0005 * (noise(p, 0.012, 219) - 0.5)
    fine += gold * (0.0009 * dimple - 0.0011 * chase - 0.00025 * scratch) + 0.0007 * damask + 0.00035 * stripe + 0.0006 * scar
    fine -= free * (pit * 0.00018 + crease * 0.00045)
    lift = blur(spread(field(rows, cols, h)[..., None], on)[..., 0], 2) + spread(field(rows, cols, fine)[..., None], on)[..., 0]
    n = src["normal"] * 2.0 - 1.0
    n[..., 0] -= (np.roll(lift, -1, 1) - np.roll(lift, 1, 1)) * 0.5 / texel
    n[..., 1] += (np.roll(lift, -1, 0) - np.roll(lift, 1, 0)) * 0.5 / texel
    n /= np.linalg.norm(n, axis=2, keepdims=True)

    # ---------------------------------------------------------------- shine
    r = orm[:, 1]
    face = 0.60 + patch * 0.24 + pit * 0.08 + crease * 0.08 - 0.12 * nose - 0.08 * brow + 0.05 * cheek
    r = r * (1 - free) + face * free
    r = r * (1 - silver) + (0.56 + (0.5 - strand) * 0.3) * silver
    r += red * (0.10 - 0.12 * proud + 0.16 * deep - nap * 0.12) + black * (0.10 * deep - 0.10 * proud)
    r = r * (1 - gold) + (0.24 + 0.30 * chase + 0.34 * tarnish + 0.12 * dimple - 0.10 * scratch) * gold
    r = r * (1 - damask) + 0.34 * damask - 0.20 * stripe
    orm[:, 1] = np.clip(r, 0.22, 0.97)
    orm[:, 0] = np.clip(orm[:, 0] * (1 - 0.35 * gold * np.maximum(chase, tarnish)), 0, 1)
    glb_orm, picture = src["orm"].copy(), src["albedo"].copy()
    glb_orm[rows, cols] = orm
    picture[rows, cols] = np.clip(col, 0, 1)
    lids = Image.open(Path(os.environ["RIG_SRC"]) / "boss_eyes.png")
    a = np.asarray(lids.convert("RGB"), np.float32) / 255.0 * (SKIN * 0.72)  # the skin his lids are made of, as dark as the sockets
    Image.fromarray((a * 255).round().astype(np.uint8)).convert(lids.mode).save(ROOT / "assets/models/chars/boss_eyes.png")
    put(glb, "boss_albedo", spread(picture, on))
    put(glb, "boss_normal", n * 0.5 + 0.5)
    put(glb, "boss_orm", spread(glb_orm, on))
    glb.compact()
    glb.save(out)


if __name__ == "__main__":
    main(Path(sys.argv[1]) if len(sys.argv) > 1 else MODEL)
