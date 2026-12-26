#!/usr/bin/env python3
"""The second coat on the hero's head: what makes it read as skin under a lamp. Only relief and shine, never colour
and never the mesh: pores and unevenness that break a highlight up, the creases his picture already has pressed in,
stubble and brows with hairs of their own to catch light, and shine by zone (nose, forehead and scalp shinier, cheeks,
lids and beard matt). The eye sockets get back some of the shade that was baked too hard, and the skin round the eyes
loses a trace of metal that drew cyan lines beside his nose.

    tools/hero_face_finish.py

Starts every time from the maps of BASE, so running it twice gives the same files."""
import io
import subprocess

import numpy as np
from PIL import Image

from hero_detail import OUT, ROOT, blur, images, load, places, smoothstep
from hero_hands import Glb
from hero_skin import SIZE, cells, hairs, noise, spread

BASE = "4e39886f"  # the maps as tools/hero_skin.py and its retouch left them


def before(name):
    data = subprocess.check_output(["git", "show", "%s:game/assets/models/hero/%s" % (BASE, name)], cwd=ROOT)
    return np.asarray(Image.open(io.BytesIO(data)).convert("RGB").resize((SIZE, SIZE), Image.BICUBIC), np.float32) / 255.0


def main():
    glb = Glb(ROOT / "assets/models/hero.glb")
    names = [m["name"] for m in glb.doc["materials"]]
    surfaces = [n for n, p in enumerate(glb.doc["meshes"][0]["primitives"]) if names[p["material"]] in ("hero_head", "face_eyes")]
    found = [places(glb, s, SIZE) for s in surfaces]
    rows, cols, p = (np.concatenate([f[k] for f in found]) for k in range(3))
    x, y, z = p.T
    side = np.abs(x)
    picture = load(images()["hero_head"][1], SIZE)
    skin = (np.asarray(Image.open(ROOT / "assets/models/chars/hero_head_skin.png").convert("L").resize((SIZE, SIZE)), np.float32) / 255.0)[rows, cols]
    on = np.zeros((SIZE, SIZE), np.float32)
    on[rows, cols] = 1.0
    luma = picture @ np.array([0.3, 0.59, 0.11], np.float32)
    here = luma[rows, cols]

    def soft(r):
        return blur(luma * on, r) / np.maximum(blur(on, r), 1e-3)

    # where things are on this head (as tools/hero_skin.py has them)
    front = smoothstep(-0.045, -0.08, z)
    eyes = smoothstep(0.062, 0.052, side) * smoothstep(1.655, 1.664, y) * smoothstep(1.718, 1.709, y) * smoothstep(-0.05, -0.062, z)
    ears = smoothstep(0.071, 0.078, side) * smoothstep(1.735, 1.715, y)
    lips = np.exp(-((y - 1.604) / 0.009) ** 2) * smoothstep(0.03, 0.022, side) * front * np.clip((picture[rows, cols, 0] - picture[rows, cols, 1] - 0.13) * 12, 0, 1)
    nose = np.exp(-(side / 0.017) ** 2) * smoothstep(1.625, 1.635, y) * smoothstep(1.68, 1.665, y) * front
    cheek = np.exp(-(((side - 0.046) / 0.02) ** 2 + ((y - 1.638) / 0.022) ** 2)) * smoothstep(-0.03, -0.06, z)
    forehead = smoothstep(1.712, 1.722, y) * smoothstep(1.768, 1.748, y) * smoothstep(0.066, 0.048, side) * front
    scalp = smoothstep(1.742, 1.775, y + 0.25 * np.clip(z + 0.05, 0, 0.1)) * (1 - ears)
    low = y - 0.12 * np.clip(side - 0.03, 0, 1)
    jaw = smoothstep(1.628, 1.598, low) * smoothstep(1.545, 1.565, y) * smoothstep(0.02, -0.02, z) * (1 - lips)
    beard = np.clip((0.42 - here) / 0.18, 0, 1) * smoothstep(1.534, 1.546, y) * smoothstep(1.634, 1.622, y) * smoothstep(0.055, 0.042, side) * front * (1 - lips)
    brows = np.clip((0.42 - here) / 0.18, 0, 1) * smoothstep(1.696, 1.703, y) * smoothstep(1.732, 1.722, y) * smoothstep(0.064, 0.052, side) * smoothstep(0.006, 0.014, side) * front
    free = 1.0 - eyes

    # ---------------------------------------------------------------- relief
    a, _ = cells(p, 0.0017, 80)
    pit = np.exp(-(a / 0.32) ** 2)
    b, _ = cells(p, 0.0015, 82)
    root = np.exp(-(b / 0.30) ** 2)  # where a shaved hair grows
    peel = noise(p, 0.0042, 84) - 0.5
    lumps = noise(p, 0.0085, 85) - 0.5
    h = -skin * pit * (0.13 + 0.22 * np.clip(nose + cheek, 0, 1))
    h += skin * peel * (0.22 + 0.45 * np.clip(nose + cheek * 0.8, 0, 1) + 0.25 * scalp)
    h += skin * lumps * (0.20 + 0.55 * scalp + 0.25 * forehead)
    h += skin * scalp * root * 0.22
    h *= free * (1 - lips)
    # hairs that stand up from the paint and lean: along the jaw and chin downward, in the brows outward
    stubble = np.maximum(hairs(p, 0.00105, 90, np.clip(jaw * 0.75 + beard, 0, 1)), hairs(p, 0.00145, 93, beard))
    across = np.stack([p[:, 1], p[:, 0] * 0.9 + p[:, 1] * 0.5, p[:, 2]], 1)
    brow_hair = hairs(across, 0.0011, 96, np.clip(brows * 1.3, 0, 1))
    h += stubble * (0.30 * jaw * (1 - beard) + 0.35 * beard) * free + brow_hair * brows * 0.75
    height = np.zeros((SIZE, SIZE), np.float32)
    height[rows, cols] = h
    # the creases that are in his picture, pressed into the relief: forehead, between the brows, beside the eyes
    crease = np.clip((soft(14) - soft(2)) * 13.0, 0, 1)
    crows = np.exp(-(((side - 0.058) / 0.012) ** 2 + ((y - 1.686) / 0.012) ** 2)) * smoothstep(-0.03, -0.055, z)
    pressed = np.zeros((SIZE, SIZE), np.float32)
    pressed[rows, cols] = crease[rows, cols] * np.clip(forehead * 1.0 + crows * 0.6, 0, 1) * (1 - np.clip(brows * 2, 0, 1)) * free * skin
    height -= blur(pressed, 1) * 1.1
    height *= blur(on, 2) ** 2  # nothing at the edge of a patch: the seam would show

    normal = before("head_normal.webp") * 2.0 - 1.0
    # glTF normals are Y up while image rows run down
    normal[..., 0] -= np.roll(height, -1, 1) - np.roll(height, 1, 1)
    normal[..., 1] += np.roll(height, -1, 0) - np.roll(height, 1, 0)
    normal /= np.linalg.norm(normal, axis=2, keepdims=True)
    normal = normal * 0.5 + 0.5
    flat = before("head_normal.webp")
    normal[on == 0] = flat[on == 0]
    Image.fromarray((np.clip(normal, 0, 1) * 255).round().astype(np.uint8)).save(OUT / "head_normal.webp", quality=92, method=6)

    # ---------------------------------------------------------------- shine
    orm = before("head_orm.webp")
    r = orm[rows, cols, 1].astype(np.float64)
    breakup = (noise(p, 0.0052, 110) - 0.5) * 0.24 * scalp + (noise(p, 0.0024, 111) - 0.5) * 0.14 * np.clip(scalp + forehead + nose, 0, 1)
    r += -0.05 * nose - 0.06 * forehead - 0.08 * scalp
    r += 0.08 * cheek + 0.09 * eyes + 0.06 * jaw * (1 - beard) + 0.08 * brows  # not the beard: matt, it went black
    r += breakup + pit * scalp * 0.10 + stubble * jaw * (1 - beard) * 0.06
    r = r * (1 - lips) + orm[rows, cols, 1] * lips
    orm[rows, cols, 1] = np.clip(r, 0.3, 0.95)
    # the sockets: the shade baked in there plus the brow's own shadow under the lamps was two black holes
    socket = np.exp(-(((side - 0.032) / 0.024) ** 2 + ((y - 1.688) / 0.018) ** 2)) * front
    ao = orm[rows, cols, 0]
    orm[rows, cols, 0] = ao + np.clip(socket * 1.4, 0, 1) * 0.65 * (1.0 - ao)
    painted = spread(orm, on)
    painted[..., 2] = 0.0  # no metal anywhere in a face
    Image.fromarray((np.clip(painted, 0, 1) * 255).round().astype(np.uint8)).save(OUT / "head_orm.webp", quality=90, method=6)
    print("head_normal.webp head_orm.webp written")


if __name__ == "__main__":
    main()
