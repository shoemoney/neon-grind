#!/usr/bin/env python3
"""The hero's face as sharp as the portrait he was sculpted from. The picture that came with the sculpt is that same portrait,
baked at half its detail: brows, lashes and beard are smears in it. Here the portrait is laid over the front view of the head,
moved into register by optical flow, and its detail goes back into the picture. Nothing moves and no feature changes: only
what is finer than about a centimetre is taken, on skin that looks forward.

    RIG_SRC=/folder/with/the/originals tools/hero_front.py          (needs opencv: uv run --with opencv-python-headless,numpy,pillow)

Reads bust.jpg and hero_head_albedo.png from RIG_SRC, writes hero_head_front.png beside them, which tools/hero_skin.py takes from
then on, and chars/hero_eyes.png (the lids, a copy of the same skin)."""
import json
import os
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

from faces import FRAME, MODELS, PATCH, Head, view
from hero_detail import places
from hero_hands import Glb, smoothstep

SRC = Path(os.environ["RIG_SRC"])
BOX = (-0.095, 0.095, 1.535, 1.815)
MM = 5  # texels of the front view to a millimetre


def soft(a, r):
    return cv2.GaussianBlur(a, (0, 0), r)


def front(heads, art, box, size):
    out, deep = None, None
    for h in heads:
        pic, z = view(h, art, box, size)
        if out is None:
            out, deep = pic, z
        else:
            near = z < deep
            out[near], deep[near] = pic[near], z[near]
    return out, deep


def main():
    glb = Glb(MODELS / "hero.glb")
    names = [m["name"] for m in glb.doc["materials"]]
    prims = glb.doc["meshes"][0]["primitives"]
    which = [n for n, p in enumerate(prims) if names[p["material"]] in ("hero_head", "face_eyes")]
    heads = [Head(glb, prims[n]) for n in which]
    art = np.asarray(Image.open(SRC / "hero_head_albedo.png").convert("RGB"), np.float32) / 255.0
    size = (round((BOX[1] - BOX[0]) * 1000 * MM), round((BOX[3] - BOX[2]) * 1000 * MM))
    now, deep = front(heads, art, BOX, size)
    there = (deep < 1.0).astype(np.float32)
    bust = np.asarray(Image.open(SRC / "bust.jpg").convert("RGB"), np.float32) / 255.0

    # three landmarks bring them roughly together, the flow does the rest
    book = json.loads((MODELS / "chars/faces.json").read_text())["hero"]
    at = lambda x, y: [(BOX[1] - x) * 1000 * MM, (BOX[3] - y) * 1000 * MM]
    irises = [e["iris"] for e in book["eyes"]]
    k = bust.shape[0] / 1932.0
    here = np.float32([at(*irises[0][:2]), at(*irises[1][:2]), at(0.0, 1.604)])
    his = np.float32([[798 * k, 684 * k], [1145 * k, 684 * k], [980 * k, 1122 * k]])
    M = cv2.getAffineTransform(here, his)
    grid = np.stack(np.meshgrid(np.arange(size[0]), np.arange(size[1])), -1).astype(np.float32)
    way = (grid @ M[:, :2].T + M[:, 2]).astype(np.float32)

    def grey(a):  # evened out, so that the light of either picture plays no part
        g = cv2.cvtColor(a, cv2.COLOR_RGB2GRAY)
        g = g - soft(g, 40)
        return np.clip(128 + 60 * g / np.sqrt(soft(g * g, 60) + 1e-4), 0, 255).astype(np.uint8)

    flow = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
    flow.setFinestScale(1)
    for r in (30, 18, 14):
        laid = cv2.remap(bust, way, None, cv2.INTER_AREA if r > 20 else cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
        step = flow.calc(grey(soft(now, 1.5)), grey(soft(laid, 1.5)), None)
        step = np.dstack([soft(step[..., c] * there, r) / np.maximum(soft(there, r), 0.05) for c in (0, 1)])
        print("moved by %.2f mm (99 of 100 texels under %.2f)" % (np.abs(step[there > 0]).mean() / MM, np.percentile(np.abs(step[there > 0]), 99) / MM))
        way = cv2.remap(way, grid + step, None, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    laid = cv2.remap(bust, way, None, cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)
    wide = 11 * MM
    ground = lambda a: np.dstack([soft(a[..., c] * there, wide) / np.maximum(soft(there, wide), 0.05) for c in range(3)])
    sharp = np.clip(laid / np.maximum(ground(laid), 0.03), 0.12, 2.2) * ground(now)

    # back into his picture, where the skin faces forward and nothing stands before it
    out = art.copy()
    n_ = art.shape[0]
    for n in which:
        rows, cols, p = places(glb, n, n_)
        facing = places(glb, n, n_, value=glb.get(prims[n]["attributes"]["NORMAL"]))[2]
        facing = -facing[:, 2] / np.maximum(np.linalg.norm(facing, axis=1), 1e-6)
        u, v = [np.float32(q).reshape(-1, 1) for q in ((BOX[1] - p[:, 0]) * 1000 * MM - 0.5, (BOX[3] - p[:, 1]) * 1000 * MM - 0.5)]
        pick = lambda a: np.concatenate([cv2.remap(a, u[i:i + 30000], v[i:i + 30000], cv2.INTER_LINEAR) for i in range(0, len(u), 30000)])
        first = pick(np.float32(deep)).reshape(-1)
        take = smoothstep(0.30, 0.62, facing) * (np.abs(p[:, 2] - first) < 0.004)
        # brows, lids and forehead; moustache, mouth and chin. At the wings of the nose, the temples and the jaw the two
        # pictures see different skin and nothing fits
        x, y = np.abs(p[:, 0]), p[:, 1]
        over = smoothstep(1.662, 1.670, y) * smoothstep(1.758, 1.735, y) * smoothstep(0.066, 0.056, x + 1.2 * np.clip(y - 1.725, 0, 1)) * smoothstep(0.004, 0.016, x + 2.0 * np.clip(y - 1.695, 0, 1))
        under = smoothstep(1.558, 1.568, y) * smoothstep(1.630, 1.622, y) * smoothstep(0.0, 0.008, 0.044 + 0.011 * smoothstep(1.580, 1.590, y) - x) * smoothstep(-0.058, -0.072, p[:, 2])
        take = take * np.maximum(over, under)
        new = pick(np.float32(sharp)).reshape(-1, 3)
        out[rows, cols] += take[:, None] * (new - out[rows, cols])
    Image.fromarray((np.clip(out, 0, 1) * 255).round().astype(np.uint8)).save(SRC / "hero_head_front.png")
    x, y, w, h = book["patch"]
    box = (-(x + w - 0.5) * FRAME, -(x - 0.5) * FRAME, book["middle"] - (y + h - 0.5) * FRAME, book["middle"] - (y - 0.5) * FRAME)
    lids, _z = front(heads, out, box, PATCH)
    Image.fromarray((np.clip(lids, 0, 1) * 255).round().astype(np.uint8)).save(MODELS / "chars/hero_eyes.png")
    if "SHEET" in os.environ:
        Image.fromarray((np.clip(np.hstack([now, laid, sharp, front(heads, out, BOX, size)[0]]), 0, 1) * 255).astype(np.uint8)).save(os.environ["SHEET"])


if __name__ == "__main__":
    main()
