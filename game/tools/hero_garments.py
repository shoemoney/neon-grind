#!/usr/bin/env python3
"""The hero's clothes, close enough to touch: seams and stitching, a zip, ribbed hem and ankles, twill trousers, worn
leather, rubber soles with scuffs, rain that beads on leather, soaks into cloth and sits flat on rubber, and legs that
bunch over the shoes. All of it is placed in metres on his body (no tiling picture, so nothing turns at a UV edge) and
baked into his own maps, so it costs no frame time and the mipmaps keep it still at a distance.

    RIG_SRC=/folder/with/the/originals python3 tools/hero_garments.py

Runs tools/hero_detail.py's body bake first and lays the clothes on top, so it can be run again at any time, also after
somebody else has changed his skin. Writes assets/models/hero/body_{normal,orm}.webp and the colour and trouser legs in
hero.glb, and softens his collar (tools/hero_collar.py). His head and hands are not touched.
"""
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hero_detail  # noqa: E402
import hero_skin  # noqa: E402
from hero_collar import soften  # noqa: E402
from hero_detail import smoothstep  # noqa: E402

HIP, KNEE, ANKLE = np.array((0.099, 0.835, 0.018)), np.array((0.150, 0.495, 0.0)), np.array((0.165, 0.126, 0.018))
ELBOW, SHOULDER, HAND = np.array((0.365, 1.204, 0.046)), np.array((0.171, 1.413, 0.057)), np.array((0.524, 1.051, -0.043))
HEM = (0.952, 1.008)  # the ribbed band at the foot of the jacket
ZIP_X = 0.074
SIZE = 4096
noise = hero_skin.noise


def unit(v):
    return v / (np.linalg.norm(v) + 1e-9)


def window(v, lo, hi, soft):
    return smoothstep(lo - soft, lo + soft, v) * smoothstep(hi + soft, hi - soft, v)


def around(q, a, b, toward):
    """Cylinder round the piece of limb a..b: (metres along it, angle from `toward`, distance from the axis)."""
    way = unit(b - a)
    r = q - a
    t = r @ way
    r = r - t[:, None] * way
    zero = unit(toward - way * (toward @ way))
    side = np.cross(way, zero)
    return t, np.arctan2(r @ side, r @ zero), np.linalg.norm(r, axis=1)


class Cloth:
    """What is laid on the texels, layer by layer: height in metres, colour, shine and metal."""

    def __init__(self, colour, rough, metal):
        self.h = np.zeros(len(rough), np.float32)
        self.colour, self.rough, self.metal = colour.copy(), rough.copy(), metal.copy()

    def paint(self, mask, colour, amount=1.0):
        k = np.clip(mask * amount, 0, 1)[:, None]
        self.colour += (np.asarray(colour, np.float32) - self.colour) * k

    def shine(self, mask, rough):
        self.rough += (rough - self.rough) * np.clip(mask, 0, 1)

    def seam(self, d, s, mask, thread, rows=(0.0045,), welt=0.0011, pale=0.0):
        """A sewn join `d` metres away, `s` metres along: a groove, a rolled welt beside it, rows of stitches."""
        d = np.abs(d)
        near = mask * (d < 0.016)
        self.h += near * (welt * np.exp(-((d - 0.0028) / 0.0022) ** 2) - 1.5 * welt * np.exp(-(d / 0.0012) ** 2))
        self.paint(near * np.exp(-(d / 0.0013) ** 2), (0.0, 0.0, 0.0), 0.7)
        if pale:  # the dye goes first where it stands proud
            chip = smoothstep(0.35, 0.65, noise(np.stack([s, d, 0 * d], 1), 0.009, 201))
            self.paint(near * np.exp(-((d - 0.0028) / 0.0022) ** 2) * chip, (0.36, 0.34, 0.33), pale)
        for row in rows:
            dash = near * window(d, row - 0.0009, row + 0.0009, 0.0003) * window(np.mod(s, 0.0075), 0.0008, 0.0056, 0.0005)
            self.paint(dash, thread, 0.9)
            self.h += dash * 0.0006
            self.h -= near * 0.0004 * np.exp(-((d - row) / 0.0016) ** 2)
            self.shine(dash, 0.55)


def beads(p, cell, seed, share):
    """Drops of rain: (dome 0..1, inside 0..1). One in `share` cells holds one, of its own size."""
    q = p / cell + 500.0
    i = np.floor(q).astype(np.int64)
    best = np.full(len(p), 9.0, np.float32)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                c = i + np.array((dx, dy, dz))
                have = hero_skin.scramble(c, seed) < share
                at = c + np.stack([hero_skin.scramble(c, seed + n) for n in (1, 2, 3)], 1)
                size = 0.18 + 0.42 * hero_skin.scramble(c, seed + 4) ** 2
                d = np.linalg.norm(q - at, axis=1) / size
                best = np.where(have, np.minimum(best, d), best)
    return np.sqrt(np.clip(1 - best ** 2, 0, 1)).astype(np.float32), smoothstep(1.05, 0.8, best)


def some_beads(p, where, cell, seed, share):
    pick = np.nonzero(where > 0.01)[0]
    dome, on = np.zeros(len(p), np.float32), np.zeros(len(p), np.float32)
    for part in np.array_split(pick, max(1, len(pick) // 500000)):
        dome[part], on[part] = beads(p[part], cell, seed, share)
    return dome, on


def lay(at, up, base):
    """at: points (m), up: how far each surface faces the sky, base: colour, rough, metal, and the masks of the materials."""
    colour, rough, metal, leather, cotton, shoe = base
    c = Cloth(colour, rough, metal)
    p = at.astype(np.float64)
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    q = p.copy()
    q[:, 0] = np.abs(x)
    ax = q[:, 0]
    front, back = smoothstep(0.0, -0.025, z - 0.018), smoothstep(0.0, 0.025, z - 0.018)
    steel = smoothstep(0.35, 0.6, metal)
    jacket = np.clip(leather + cotton, 0, 1) * smoothstep(HEM[0] - 0.004, HEM[0] + 0.004, y) * (1 - steel)
    tee = jacket * smoothstep(ZIP_X - 0.006, ZIP_X - 0.012, ax) * front * window(y, HEM[0], 1.46, 0.006)
    jacket = jacket * (1 - tee)
    trousers = np.clip(leather + cotton, 0, 1) * smoothstep(HEM[0], HEM[0] - 0.008, y) * smoothstep(0.165, 0.180, y) * (ax < 0.34) * (1 - steel)
    thread_jacket, thread_jeans = (0.43, 0.40, 0.37), (0.40, 0.33, 0.23)

    # --- jacket ----------------------------------------------------------------
    sleeve = smoothstep(0.03, 0.055, (q - SHOULDER) @ unit(ELBOW - SHOULDER)) * smoothstep(0.17, 0.21, ax)
    body = jacket * (1 - sleeve)
    # round the armhole, down the sleeve behind, and along the top of the shoulder
    way = unit(ELBOW - SHOULDER)
    t, angle, far = around(q, SHOULDER, ELBOW, np.array((0.0, 0.0, 1.0)))
    c.seam(t - 0.028, angle * np.maximum(far, 0.03), jacket * (far < 0.13) * smoothstep(1.27, 1.31, y), thread_jacket, pale=0.55)
    c.seam((angle - 0.35) * far, t, jacket * sleeve * (far < 0.1) * (t > 0.028), thread_jacket, pale=0.4)
    t2, angle2, far2 = around(q, ELBOW, HAND, np.array((0.0, 0.0, 1.0)))
    cuff = jacket * sleeve * window(t2, 0.012, 0.075, 0.006) * (far2 < 0.09)  # the sleeve is pushed up into a thick rib
    c.h += cuff * 0.0011 * np.cos(2 * np.pi * angle2 * 0.05 / 0.0085)
    c.paint(cuff * (0.5 + 0.5 * np.cos(2 * np.pi * angle2 * 0.05 / 0.0085)), (0.0, 0.0, 0.0), 0.35)
    c.seam(t2 - 0.012, angle2 * 0.05, jacket * sleeve * (far2 < 0.09), thread_jacket)
    c.seam(z - 0.040, ax, body * smoothstep(1.40, 1.43, y) * window(ax, 0.07, 0.19, 0.004) * (up > 0.3), thread_jacket, pale=0.5)
    # the yoke across his back, the panels under it, and the side seams
    c.seam(y - 1.352 + 0.10 * ax * ax, x, body * back * (ax < 0.2), thread_jacket, rows=(0.0045, -0.0), pale=0.5)
    c.seam(ax - 0.118 - 0.10 * (y - 1.18), y, body * back * window(y, 1.01, 1.33, 0.004), thread_jacket, pale=0.35)
    c.seam(z - 0.028, y, body * (np.abs(x) > 0.12) * window(y, 1.01, 1.29, 0.004), thread_jacket, pale=0.3)
    # welted pockets, slanting
    slant = (ax - 0.128) * 0.90 - (y - 1.09) * 0.42
    c.seam(slant, y, body * front * window(y, 1.04, 1.16, 0.003), thread_jacket, rows=(0.0055,), welt=0.0024, pale=0.5)
    # the ribbed band at the foot of it
    band = jacket * window(y, HEM[0], HEM[1], 0.003)
    turn = np.arctan2(x, -(z - 0.018)) * 0.15
    rib = np.cos(2 * np.pi * turn / 0.0085)
    c.h += band * 0.0012 * rib
    c.paint(band * (0.5 - 0.5 * rib), (0.0, 0.0, 0.0), 0.5)
    c.shine(band, 0.72)
    c.seam(y - HEM[1], turn, jacket, thread_jacket, pale=0.6)
    # the zip: two tapes of metal teeth down both fronts, a pull on his left
    zipper = jacket * front * window(y, HEM[0] + 0.004, 1.455, 0.004)
    d = np.abs(ax - ZIP_X)
    c.paint(zipper * window(d, -0.01, 0.0085, 0.001), (0.035, 0.037, 0.042))
    tooth = zipper * window(d, 0.0008, 0.0045, 0.0006) * window(np.mod(y + (x > 0) * 0.0025, 0.005), 0.0008, 0.0034, 0.0005)
    c.paint(tooth, (0.62, 0.64, 0.68))
    c.metal = c.metal + (1.0 - c.metal) * tooth
    c.shine(tooth, 0.34)
    c.h += tooth * 0.0012
    c.seam(d - 0.0095, y, zipper, thread_jacket, rows=(0.004,))
    pull = jacket * front * window(y, 1.075, 1.115, 0.002) * window(x, ZIP_X - 0.006, ZIP_X + 0.006, 0.001)
    c.paint(pull, (0.70, 0.72, 0.75))
    c.metal = c.metal + (1.0 - c.metal) * pull
    c.shine(pull, 0.28)
    c.h += pull * 0.0025
    # years of use: grey along the cuffs, hem, zip and tops of the shoulders, and the odd long scratch
    edge = np.maximum.reduce([np.exp(-((y - HEM[1] - 0.008) / 0.012) ** 2), np.exp(-((d - 0.017) / 0.008) ** 2) * front,
                              smoothstep(0.5, 0.9, up) * smoothstep(1.38, 1.44, y)])
    rub = 0.6 * noise(p, 0.009, 210) + 0.4 * noise(p, 0.003, 211)
    worn = jacket * edge * smoothstep(0.50, 0.68, rub)
    c.paint(worn, (0.33, 0.31, 0.30), 0.6)
    c.shine(worn, 0.62)
    scratch = smoothstep(0.022, 0.0, np.abs(noise(p * np.array([0.35, 1.0, 0.35]), 0.005, 212) - 0.5)) * smoothstep(0.62, 0.78, noise(p, 0.05, 213))
    c.paint(jacket * scratch, (0.40, 0.38, 0.36), 0.5)
    c.shine(jacket * scratch, 0.6)
    broad = hero_cloth_folds(p)
    c.h += jacket * broad * 0.6

    # --- the shirt: a knit with fine ribs ----------------------------------------
    knit = np.cos(2 * np.pi * x / 0.0042)
    c.h += tee * 0.00035 * knit * window(y, HEM[0], 1.19, 0.01)
    c.paint(tee * (0.5 - 0.5 * knit), (0.0, 0.0, 0.0), 0.18)

    # --- trousers: dark twill that has been washed and worn ----------------------
    thigh, shin = around(q, HIP, KNEE, np.array((1.0, 0.0, 0.0))), around(q, KNEE, ANKLE, np.array((1.0, 0.0, 0.0)))
    low = y < KNEE[1]
    angle = np.where(low, shin[1], thigh[1])  # 0 on the outside of the leg
    radius = np.where(low, shin[2], thigh[2])
    wale = np.cos(2 * np.pi * (angle * 0.072 + y * 1.0 + 0.002 * noise(p, 0.02, 220)) / 0.0052)
    slub = noise(p * np.array([4.0, 1.0, 4.0]), 0.011, 221) - 0.5
    cross = noise(p * np.array([1.0, 4.0, 1.0]), 0.009, 222) - 0.5
    mottle = noise(p, 0.05, 223) - 0.5
    denim = np.array((0.135, 0.150, 0.190), np.float32)
    grey = c.colour.mean(1)
    body_colour = denim[None, :] * np.clip(0.55 + grey * 3.2, 0.6, 1.5)[:, None]
    c.colour += (body_colour - c.colour) * (trousers * 0.85)[:, None]
    c.colour *= (1 + trousers * (0.11 * wale + 0.30 * slub + 0.20 * cross + 0.22 * mottle))[:, None]
    c.h += trousers * (0.00040 * wale + 0.00035 * slub)
    c.shine(trousers, 0.80)
    front_leg = smoothstep(0.0, -0.05, z - 0.01)
    faded = trousers * front_leg * np.maximum(np.exp(-((y - 0.68) / 0.11) ** 2), np.exp(-((y - KNEE[1]) / 0.065) ** 2))
    faded = faded * smoothstep(0.2, 0.75, 0.5 * noise(p, 0.018, 224) + 0.5 * noise(p * np.array([1.0, 6.0, 1.0]), 0.02, 225))
    c.paint(faded, (0.26, 0.29, 0.35), 0.65)
    # whiskers at the hips and behind the knees, pale on the crest
    crest = trousers * smoothstep(0.0011, 0.0032, broad)
    c.paint(crest, (0.24, 0.27, 0.33), 0.45)
    c.h += trousers * broad * 0.7
    along = y
    c.seam((angle - 0.06) * radius, along, trousers * (radius < 0.13) * (np.abs(angle) < 1.4) * (y < 0.90), thread_jeans, rows=(0.004, 0.0095), pale=0.3)
    c.seam((np.abs(angle) - np.pi) * radius, along, trousers * (radius < 0.13) * (np.abs(angle) > 1.8) * (y < 0.74), thread_jeans)
    c.seam(x, y, trousers * window(y, 0.74, HEM[0], 0.004) * (ax < 0.04), thread_jeans, rows=(0.0045,))
    c.seam(ax - 0.022 - 0.012 * smoothstep(0.83, 0.87, y), y, trousers * front * window(y, 0.83, 0.95, 0.003), thread_jeans, rows=(0.004,))
    for h, lean in ((0.568, 0.10), (0.418, -0.14)):  # panels sewn across over and under the knee
        c.seam(y - h - lean * (ax - 0.15), x, trousers * front_leg * (radius < 0.12), thread_jeans, rows=(0.004, 0.009))
    # back pockets: a shield sewn on
    px, py = ax - 0.092, y - 0.815
    inside = np.maximum(np.abs(px) - 0.052, np.maximum(py - 0.055, -py - 0.055 - 0.018 * (1 - np.abs(px) / 0.052)))
    c.h += trousers * back * 0.0014 * smoothstep(0.003, -0.003, inside)
    c.seam(inside + 0.003, px + py, trousers * back, thread_jeans, rows=(0.0045,))
    # ribbed cuffs at the ankle
    ankle = trousers * window(y, 0.170, 0.222, 0.003)
    rib = np.cos(2 * np.pi * angle * 0.055 / 0.0085)
    c.h += ankle * 0.0013 * rib
    c.paint(ankle * (0.5 - 0.5 * rib), (0.0, 0.0, 0.0), 0.5)
    c.seam(y - 0.222, angle * 0.06, trousers, thread_jeans)
    grime = trousers * smoothstep(0.42, 0.17, y) * smoothstep(0.35, 0.75, noise(p, 0.022, 226))
    c.paint(grime, (0.10, 0.085, 0.065), 0.4)

    # --- shoes: a rubber cup sole, sewn suede uppers ------------------------------
    foot = shoe * smoothstep(0.20, 0.185, y) * (1 - steel)
    tf, af, rf = around(q, np.array((0.170, 0.0, -0.01)), np.array((0.170, 1.0, -0.01)), np.array((0.0, 0.0, -1.0)))
    round_ = af * 0.09
    sole = foot * smoothstep(0.047, 0.042, y)
    upper = foot - sole
    c.paint(sole * 0.55, (0.66, 0.64, 0.58))
    c.shine(sole, 0.62)
    groove = window(np.mod(round_, 0.011), 0.0, 0.0035, 0.0008) * window(y, -0.01, 0.022, 0.002)
    c.h -= sole * groove * 0.0022
    c.paint(sole * groove, (0.06, 0.055, 0.05), 0.75)
    for h, depth in ((0.031, 0.0014), (0.043, 0.0018)):  # the lines round the foxing
        line = sole * np.exp(-((y - h) / 0.0016) ** 2)
        c.h -= line * depth
        c.paint(line, (0.05, 0.09, 0.2), 0.8)
    dirt = sole * np.clip(smoothstep(0.022, 0.0, y) + smoothstep(0.45, 0.75, noise(p, 0.007, 230)) * 0.7, 0, 1)
    c.paint(dirt, (0.12, 0.10, 0.08), 0.55)
    scuff = smoothstep(0.035, 0.0, np.abs(noise(p * np.array([0.3, 1.5, 0.3]), 0.008, 231) - 0.5)) * smoothstep(0.45, 0.65, noise(p, 0.03, 232))
    c.paint(sole * scuff, (0.05, 0.045, 0.045), 0.8)
    c.shine(sole * scuff, 0.85)
    c.seam(y - 0.050, round_, foot, (0.68, 0.70, 0.76), rows=(0.006,), welt=0.0018)
    c.seam(y - 0.092 - 0.25 * np.clip(z + 0.01, -0.1, 0.1), round_, upper, (0.64, 0.68, 0.78), rows=(0.0045, 0.0095))
    c.seam(z - 0.045, y, upper * window(y, 0.05, 0.16, 0.003), (0.64, 0.68, 0.78))
    c.seam(y - 0.163, round_, upper, (0.6, 0.64, 0.72), welt=0.002)
    nap = noise(p, 0.0022, 233) - 0.5
    c.h += upper * 0.00035 * nap
    c.colour *= (1 + upper * (0.22 * nap + 0.18 * (noise(p, 0.02, 234) - 0.5)))[:, None]
    hole = upper * window(z, -0.17, -0.085, 0.004) * smoothstep(0.3, 0.6, up)
    cells = np.hypot(np.mod(x, 0.009) - 0.0045, np.mod(z, 0.009) - 0.0045)
    c.paint(hole * smoothstep(0.0022, 0.0012, cells), (0.02, 0.03, 0.08), 0.85)
    c.h -= hole * 0.0009 * smoothstep(0.0022, 0.0012, cells)
    c.paint(upper * smoothstep(0.10, 0.05, y) * smoothstep(0.55, 0.8, noise(p, 0.015, 235)), (0.14, 0.12, 0.10), 0.35)

    # --- rain ---------------------------------------------------------------------
    sky = smoothstep(-0.15, 0.55, up)
    # leather sheds it: round beads, hard little lights, a film on top of the shoulders
    wet = leather * jacket * (1 - band) * (0.25 + 0.75 * sky)
    dome, on = some_beads(p, wet, 0.0085, 300, 0.42)
    c.h += wet * dome * 0.0016
    c.shine(wet * on, 0.06)
    c.shine(wet * sky * smoothstep(0.45, 0.7, noise(p, 0.05, 301)) * 0.7, 0.17)
    # cotton drinks it: darker patches, no sparkle
    soak = np.clip(trousers + tee + band, 0, 1) * smoothstep(0.42, 0.68, noise(p, 0.055, 302) * 0.7 + noise(p, 0.015, 303) * 0.3 + 0.22 * (up - 0.2))
    c.colour *= (1 - 0.32 * soak)[:, None]
    c.shine(soak * 0.6, 0.58)
    # rubber and toe: a few broad flat drops
    dome, on = some_beads(p, foot, 0.012, 310, 0.3)
    drops = foot * (0.3 + 0.7 * sky)
    c.h += drops * dome * 0.0009
    c.shine(drops * on, 0.07)
    return c


def hero_cloth_folds(p):
    from hero_cloth import folds
    return folds(p).astype(np.float32)


def bunch(glb, colour):
    """The legs of the trousers stack up on the shoes and break behind the knee: rings pushed out of the cloth itself."""
    extras = glb.doc["asset"].setdefault("extras", {})
    if extras.get("garments"):
        return
    attr = glb.doc["meshes"][0]["primitives"][0]["attributes"]
    pos, nor, uv = glb.get(attr["POSITION"]), glb.get(attr["NORMAL"]), glb.get(attr["TEXCOORD_0"])
    tris = glb.get(glb.doc["meshes"][0]["primitives"][0]["indices"]).reshape(-1, 3)
    texel = np.clip((uv * colour.shape[0]).astype(int), 0, colour.shape[0] - 1)
    dark = colour[texel[:, 1], texel[:, 0]].mean(1) < 0.3
    p = pos.astype(np.float64)
    q = p.copy()
    q[:, 0] = np.abs(q[:, 0])
    # points doubled along the UV cuts must move together
    _, weld = np.unique(np.round(p, 4), axis=0, return_inverse=True)
    weld = weld.ravel()

    def mean(v):
        total = np.zeros((weld.max() + 1,) + v.shape[1:])
        np.add.at(total, weld, v)
        return total[weld] / np.bincount(weld).reshape((-1,) + (1,) * (v.ndim - 1))[weld]

    t, angle, radius = around(q, KNEE, ANKLE, np.array((1.0, 0.0, 0.0)))
    left = (p[:, 0] < 0) * 0.37
    wob = noise(p, 0.045, 401) - 0.5
    y = p[:, 1]
    rings = 0.5 + 0.5 * np.cos(2 * np.pi * (y / 0.046 + 0.34 * np.sin(angle * 1.0 + 1.3) + wob * 0.9 + left))
    push = 0.0105 * window(y, 0.215, 0.315, 0.035) * rings ** 1.6
    push += 0.006 * window(y, 0.228, 0.245, 0.012)  # the cloth hangs over the elastic
    back_knee = smoothstep(-0.02, 0.04, p[:, 2])
    push += 0.0055 * np.exp(-((y - KNEE[1]) / 0.055) ** 2) * back_knee * (0.5 + 0.5 * np.cos(2 * np.pi * (y / 0.040 + wob)))
    push = push * (radius < 0.14) * (q[:, 0] < 0.3)
    push = mean(push * dark)
    out = mean(nor.astype(np.float64))
    out /= np.linalg.norm(out, axis=1)[:, None] + 1e-9
    moved = (p + out * push[:, None]).astype(np.float32)

    def normals(v):
        face = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
        n = np.zeros((weld.max() + 1, 3))
        for k in range(3):
            np.add.at(n, weld[tris[:, k]], face)
        n = n[weld]
        return n / (np.linalg.norm(n, axis=1)[:, None] + 1e-12)

    changed = push > 0.0004
    bent = nor + (normals(moved.astype(np.float64)) - normals(p))
    bent /= np.linalg.norm(bent, axis=1)[:, None] + 1e-9
    nor = np.where(changed[:, None], bent, nor).astype(np.float32)
    attr["POSITION"] = glb.add(moved, 5126, "VEC3", 34962)
    attr["NORMAL"] = glb.add(nor, 5126, "VEC3", 34962)
    glb.doc["accessors"][attr["POSITION"]].update(min=moved.min(0).tolist(), max=moved.max(0).tolist())
    extras["garments"] = 1
    print("bunched %d vertices" % changed.sum())


def build(cache=None):
    root = hero_detail.ROOT
    model = root / "assets/models/hero.glb"
    got = {}
    if cache and Path(cache).exists():
        got = dict(np.load(cache))
    else:
        hero_detail.MODEL = model
        keep_write, keep_put, keep_save = hero_detail.write, hero_skin.put, hero_detail.Glb.save
        hero_detail.write = lambda name, normal, height, orm, quality: got.update(normal=normal, height=height, orm=np.asarray(orm).copy())
        hero_skin.put = lambda glb, name, picture: got.update(colour=picture.astype(np.float32))
        hero_detail.Glb.save = lambda self, path: None
        try:
            hero_detail.body(hero_detail.images()["hero"])
        finally:
            hero_detail.write, hero_skin.put, hero_detail.Glb.save = keep_write, keep_put, keep_save
        if cache:
            np.savez(cache, **got)
    glb = hero_detail.Glb(model)
    rows, cols, at = hero_detail.places(glb, 0, SIZE)
    nor = glb.get(glb.doc["meshes"][0]["primitives"][0]["attributes"]["NORMAL"])
    up = hero_detail.places(glb, 0, SIZE, value=nor)[2][:, 1]
    on = np.zeros((SIZE, SIZE), np.float32)
    on[rows, cols] = 1

    normal, height, orm, painted = got["normal"], got["height"], got["orm"].copy(), got["colour"]
    pics = hero_detail.images()["hero"]
    albedo = hero_detail.load(Image.open(Path(os.environ["RIG_SRC"]) / "hero_body_albedo.png").convert("RGB"), SIZE)
    first = hero_detail.load(pics[2], SIZE)
    skin = hero_detail.load(Image.open(root / "assets/models/chars/hero_skin.png").convert("L"), SIZE)
    luma = albedo.mean(2)
    metal = first[..., 2]
    dark = np.clip((0.34 - luma) / 0.1, 0, 1) * (1 - np.clip(metal * 2, 0, 1)) * (1 - skin)
    leather = hero_detail.blur(np.clip((0.62 - first[..., 1]) / 0.12, 0, 1), 3) * dark
    cloth = np.clip(dark - leather, 0, 1)
    shoe = (1 - skin) * (1 - np.clip(metal * 2, 0, 1))
    pick = lambda a: a[rows, cols]  # noqa: E731
    base = (pick(painted), pick(orm[..., 1]), pick(metal), pick(leather), pick(cloth), pick(shoe))
    # below the knee everything dark is trouser cloth; the sculpt calls some of it leather
    y = at[:, 1]
    base = base[:3] + (base[3] * smoothstep(0.93, 0.97, y), np.clip(base[4] + base[3] * smoothstep(0.97, 0.93, y), 0, 1), base[5])
    c = lay(at, up, base)

    texel = np.median(np.linalg.norm(np.diff(at, axis=0)[np.diff(cols) == 1], axis=1))
    broad = np.zeros((SIZE, SIZE, 1), np.float32)
    broad[rows, cols, 0] = c.h / texel
    broad = hero_skin.spread(broad, on)[..., 0]
    normal = normal * 2.0 - 1.0
    normal[..., 0] -= (np.roll(broad, -1, 1) - np.roll(broad, 1, 1)) * 0.5
    normal[..., 1] += (np.roll(broad, -1, 0) - np.roll(broad, 1, 0)) * 0.5
    normal = normal / np.linalg.norm(normal, axis=2, keepdims=True) * 0.5 + 0.5
    painted = painted.copy()
    painted[rows, cols] = c.colour
    painted = hero_skin.spread(painted, on)
    orm[rows, cols, 1] = np.clip(c.rough, 0.04, 1)
    orm[rows, cols, 2] = c.metal
    orm = hero_skin.spread(orm, on)

    hero_detail.write("body", normal, height, orm, 86)
    hero_skin.put(glb, hero_skin.BODY, painted)
    bunch(glb, albedo)
    soften(glb)
    glb.compact()
    glb.save(model)


if __name__ == "__main__":
    build(sys.argv[1] if len(sys.argv) > 1 else None)
