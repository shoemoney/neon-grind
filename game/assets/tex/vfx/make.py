#!/usr/bin/env python3
"""Flipbooks of our own for ai/fx.gd and ai/blast.gd. Run from this folder: python3 make.py
puff.png  8x8: R heat, G/B the side the lump faces (lit smoke), A density. One billow from birth to torn.
flame.png 8x8: R heat, A density. A tongue of burning fuel, 64 frames that loop."""
import numpy as np
from PIL import Image

N, SIDE = 128, 8
rng = np.random.default_rng(2089)
LAT = rng.random((64, 64, 64)).astype(np.float32)


def noise(x, y, z):
    """Value noise, period 64 on every axis."""
    xi, yi, zi = [np.floor(v).astype(np.int32) for v in (x, y, z)]
    fx, fy, fz = [(v - np.floor(v)).astype(np.float32) for v in (x, y, z)]
    fx, fy, fz = [f * f * (3 - 2 * f) for f in (fx, fy, fz)]
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (fx if dx else 1 - fx) * (fy if dy else 1 - fy) * (fz if dz else 1 - fz)
                out = out + w * LAT[(xi + dx) % 64, (yi + dy) % 64, (zi + dz) % 64]
    return out


def fbm(x, y, z, octaves=5):
    out, amp, total = 0.0, 1.0, 0.0
    for o in range(octaves):
        k = 2.0 ** o
        out = out + amp * noise(x * k + 7.3 * o, y * k + 3.1 * o, z * k)
        total += amp
        amp *= 0.55
    return out / total


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(a, times=4):
    for _ in range(times):
        a = (a + np.roll(a, 2, 0) + np.roll(a, -2, 0) + np.roll(a, 2, 1) + np.roll(a, -2, 1)) / 5
    return a


g = (np.arange(N) + 0.5) / N * 2 - 1
X, Y = np.meshgrid(g, g)  # Y down


def puff():
    sheet = np.zeros((N * SIDE, N * SIDE, 4), np.float32)
    for f in range(SIDE * SIDE):
        t = f / (SIDE * SIDE - 1)
        grow = 0.55 + 0.45 * (1 - (1 - t) ** 3)
        x, y = X / grow, Y / grow
        roll = t * 1.6
        # warped domain: the billows curl over on themselves
        wx = fbm(x * 2.2 + 11, y * 2.2 + roll, t * 2.0, 3) - 0.5
        wy = fbm(x * 2.2 + 31, y * 2.2 - roll, t * 2.0 + 9, 3) - 0.5
        px, py = x + wx * 0.9, y + wy * 0.9
        big = fbm(px * 2.6 + 5, py * 2.6, t * 1.7, 5)
        fine = fbm(px * 7.0, py * 7.0 + t, t * 3.0 + 4, 4)
        r = np.sqrt(px * px + py * py)
        body = 0.82 - r + (big - 0.5) * 1.7 + (fine - 0.5) * 0.55
        erode = smooth(0.25, 1.0, t) * (0.25 + (fbm(px * 4 + 2, py * 4, t * 2 + 20, 4)) * 0.9)
        dens = smooth(0.0, 0.32, body - erode * 0.75)
        dens *= smooth(1.0, 0.86, np.sqrt(X * X + Y * Y))
        height = blur(np.clip(body, 0, 1) + (fine - 0.5) * 0.25, 3)
        gy, gx = np.gradient(height)
        nx, ny = np.clip(-gx * 11 + px * 0.45, -1, 1), np.clip(gy * 11 - py * 0.45, -1, 1)
        # hottest in the folds near the middle, cooling from outside in
        heat = np.clip((body * 1.15 + (fbm(px * 5, py * 5, t * 4 + 30, 4) - 0.5) * 1.9) * (1.25 - t * 1.5), 0, 1)
        cell = sheet[f // SIDE * N:(f // SIDE + 1) * N, f % SIDE * N:(f % SIDE + 1) * N]
        cell[..., 0], cell[..., 1], cell[..., 2], cell[..., 3] = heat, nx * 0.5 + 0.5, ny * 0.5 + 0.5, dens
    return sheet


def flame():
    sheet = np.zeros((N * SIDE, N * SIDE, 4), np.float32)
    for f in range(SIDE * SIDE):
        t = f / (SIDE * SIDE)
        up = (1 - Y) * 0.5  # 0 at the foot, 1 at the top
        out = 0.0
        for k, w in ((t, 1 - t), (t - 1.0, t)):  # two passes crossed over, so that it loops
            rise = k * 7.0
            wx = fbm(X * 2.0 + 3, up * 2.0 - rise * 0.8, rise * 0.25, 4) - 0.5
            x = X + wx * 0.85 * up
            lick = fbm(x * 3.2, up * 2.4 - rise, rise * 0.2 + 13, 5)
            width = 0.62 * np.sqrt(np.clip(up * 4.0, 0, 1)) * np.clip(1 - up, 0, 1) ** 0.75 + 0.02
            body = 1 - np.abs(x) / width + (lick - 0.5) * (1.0 + 2.6 * up)
            out = out + w * body
        dens = smooth(0.0, 0.55, out) * smooth(0.0, 0.1, up) * smooth(1.0, 0.82, np.abs(X)) * smooth(1.0, 0.9, up)
        heat = np.clip(out * 0.75 * (1.15 - up), 0, 1)
        cell = sheet[f // SIDE * N:(f // SIDE + 1) * N, f % SIDE * N:(f % SIDE + 1) * N]
        cell[..., 0], cell[..., 1], cell[..., 2], cell[..., 3] = heat, 0.5, 0.5, dens
    return sheet


def hole():
    """A bullet hole in concrete: black bore, a ragged pale spall round it."""
    a = np.arctan2(Y, X)
    r = np.sqrt(X * X + Y * Y)
    n = fbm(X * 3 + 9, Y * 3, X * 0 + 2.0)
    crack = fbm(np.cos(a) * 3 + 20, np.sin(a) * 3, r * 0.6)
    spall = smooth(0.0, 0.08, 0.62 + (n - 0.5) * 1.1 + smooth(0.55, 0.75, crack) * 0.3 - r)
    bore = smooth(0.0, 0.06, 0.24 + (n - 0.5) * 0.3 - r)
    shade = 0.34 + 0.5 * fbm(X * 9, Y * 9, X * 0 + 5.0) - 0.22 * Y
    col = np.clip(shade * (1 - bore) + 0.015 * bore, 0, 1)
    return np.dstack([col, col * 0.97, col * 0.93, np.clip(spall, 0, 1)])


for name, sheet in (("puff", puff()), ("flame", flame()), ("hole", hole())):
    Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(name + ".png")
    print(name, "done")
