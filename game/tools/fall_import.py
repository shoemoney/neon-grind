#!/usr/bin/env python3
"""Turns bought falls (FBX, one actor per file) into the hero's bails: assets/mocap_skate/falls.res, played by player/fall.gd.

  tools/fall_import.py FOLDER [FOLDER ...]      every take in CLIPS out of the packs, packed into one file
Options: --cache DIR (default ~/.cache/fall-import), --out DIR, --blender PATH, --sheet PNG (stick figures of what was cut)
The source files and the clip file are not ours to publish: keep FOLDER and the cache outside the repo.

A clip is 60 frames a second: 17 bone rotations, each from its parent, in the order of Humanoid.BONES, then where the hips
are over the man who falls: across, how far his lowest joint is off the floor, along. -Z is the way he goes down. His own
travel is taken out (the skater's speed carries him), and stretches where nothing on him moves are run through quickly."""
import argparse
import os
import subprocess
import sys
import tempfile

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import moves_import as M
from mocap import BONES, PARENT, REST, continuous, fk, gauss, qarc, qaxis, qmul, qrot, qslerp, unit

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(GAME, "assets", "mocap_skate")
FPS = 60
UP = np.array([0, 1.0, 0])
STRIDE = 17 * 4 + 3
# metres of him around each joint, in the order of mocap.BONES (player/fall.gd FLESH is the same in Humanoid's order)
FLESH = np.array([.13, .12, .15, .1, .12, .08, .055, .05, .08, .055, .05, .09, .075, .085, .09, .075, .085])

# Falls after a blow ("blown", "hurled") and in the air ("tossed") stay the plans': a hit has to be read within a quarter of
# a second, and no actor goes down that fast.
# id: take, seconds of it, the fall plans of player/fall.gd it may stand in for, and which way it goes: where his head
# ends up from his hips ("head") or where his hips travel ("travel")
CLIPS = {
    "trip": dict(take="f3-fall-to-ground-tripped-over01", t=(0.92, 2.0), kinds="dive", way="head"),
    "trip_side": dict(take="f1-fall-to-ground-side-up01", t=(0.85, 1.85), kinds="dive hip", way="head"),
    "roll_over": dict(take="d5-dodge-roll-over", t=(3.55, 4.7), kinds="roll", way="travel"),
    "side_down": dict(take="ko3-fall-to-ground-side-up02", t=(3.75, 4.85), kinds="hip", way="head"),
    "thrown_back": dict(take="ko1-fall-to-ground-sprawl", t=(2.55, 3.6), kinds="seat", way="head"),
    "kicked": dict(take="b1-fall-kicked-knockout", t=(3.95, 5.0), kinds="seat", way="head"),
    "buckle": dict(take="being-hit-fall-m1", t=(2.96, 3.85), kinds="knees", way="head"),
    # the proud way up: from his back to his feet
    "kip": dict(take="g1-getup-kip-up", t=(1.85, 3.05), kinds="kip", way="head"),
}


def cut(cache, spec):
    """One take -> (quaternions, joints) of the wanted seconds, turned so that he goes toward -Z, on the floor at y 0."""
    s = M.load(cache, spec["take"])
    q = M.rotations(s)
    pos, _ = M.joints(s)
    a, b = (int(round(t * FPS)) for t in spec["t"])
    floor = np.percentile((pos[:, :, 1] - FLESH).min(1), 5)
    q, pos = q[a:b], pos[a:b].copy()
    pos[:, :, 1] -= floor
    if spec["way"] == "travel":
        v = pos[-1, 0] - pos[0, 0]
    else:  # where the head has got to, seen from the hips, when the trunk is first nearly down
        low = np.flatnonzero(pos[:, 2, 1] < .45)
        f = min((low[0] if len(low) else len(pos) - 1) + 8, len(pos) - 1)
        v = pos[f, 4] - pos[f, 0]
    yaw = float(np.arctan2(-v[0], -v[2]))
    right, back = np.array([np.cos(yaw), 0, -np.sin(yaw)]), np.array([np.sin(yaw), 0, np.cos(yaw)])
    turn = qaxis(np.tile(UP, (len(q), 1)), np.full(len(q), -yaw))
    q = qmul(np.broadcast_to(turn[:, None], q.shape), q)
    rel = pos - pos[0, 0] * [1, 0, 1]
    pos = np.stack([rel @ right, rel[:, :, 1], rel @ back], -1)
    return continuous(q), pos


def retime(q, pos):
    """Where nothing on him moves, run through it: each new frame takes its share of the movement, never less than a quarter."""
    speed = np.linalg.norm(np.diff(pos, axis=0), axis=2).mean(1) * FPS
    share = np.clip(gauss(speed, 3) / 0.9, .25, 1.0)
    at = np.concatenate([[0], np.cumsum(share)])
    want = np.arange(0, at[-1], 1.0)
    f = np.interp(want, at, np.arange(len(at)))
    i = np.floor(f).astype(int)
    j = np.minimum(i + 1, len(q) - 1)
    w = (f - i)[:, None, None]
    near = np.where(np.sum(q[i] * q[j], -1, keepdims=True) < 0, -q[j], q[j])
    return unit(q[i] * (1 - w) + near * w), pos[i] * (1 - w) + pos[j] * w


ARMS = ((5, 6, 7), (8, 9, 10))
LEGS = ((11, 12, 13), (14, 15, 16))


def swing(q, bones, have, want, weight):
    """Turn a limb so that the direction `have` goes `weight` of the way to `want`."""
    half = qslerp(np.broadcast_to(np.array([0, 0, 0, 1.0]), (len(q), 4)), qarc(have, want), weight[:, None])
    q[:, list(bones)] = qmul(np.broadcast_to(half[:, None], (len(q), len(bones), 4)), q[:, list(bones)])


def tidy(q, hips):
    """What the game may not show and a tired actor does all the time: lying like a frog, or as a plank, or with both arms
    out like wings, or face in the road. Weighted by how far down he is, so a man on his feet is left as he was."""
    angle = lambda a, b: np.arccos(np.clip(np.sum(a * b, -1), -1, 1))
    for again in range(2):
        pos = fk(q, hips)
        trunk = unit(pos[:, 2] - pos[:, 0])
        low = gauss(np.clip((.8 - np.abs(trunk[:, 1])) / .2, 0, 1), 3)
        thigh = [unit(pos[:, k] - pos[:, h]) for h, k, _ in LEGS]
        mid = unit(thigh[0] + thigh[1])
        apart = angle(*thigh)
        over = np.clip((apart - np.radians(15)) / np.maximum(apart, 1e-3), 0, 1) * low
        for i, chain in enumerate(LEGS):
            swing(q, chain, thigh[i], mid, gauss(over, 2))
        # one knee stays drawn up: both straight and flat on the road reads as a plank
        pos = fk(q, hips)
        bend = [angle(unit(pos[:, k] - pos[:, h]), unit(pos[:, f] - pos[:, k])) for h, k, f in LEGS]
        need = np.clip(np.radians(55) - np.maximum(*bend), 0, None) * gauss(np.clip((.55 - np.abs(trunk[:, 1])) / .2, 0, 1), 3)
        h, k, f = LEGS[1]
        shin = unit(pos[:, f] - pos[:, k])
        axis = unit(qrot(q[:, h], np.tile([1.0, 0, 0], (len(q), 1))))
        turn = qaxis(axis, -need)
        q[:, [k, f]] = qmul(np.broadcast_to(turn[:, None], (len(q), 2, 4)), q[:, [k, f]])
        # arms: never both straight out to the sides
        pos = fk(q, hips)
        across = unit(pos[:, 8] - pos[:, 5])
        ahead = unit(qrot(q[:, 2], np.tile([0, 0, -1.0], (len(q), 1))))
        reach = [unit(pos[:, c] - pos[:, a]) for a, _, c in ARMS]
        wide = [np.clip((np.abs(np.sum(r * across, -1)) - .55) / .3, 0, 1) for r in reach]
        both = gauss(np.minimum(*wide), 2) * low
        for i, chain in enumerate(ARMS):
            swing(q, chain, reach[i], ahead, np.clip(both * 1.3, 0, .85))
        # no arm is left standing in the air over a man who is down
        pos = fk(q, hips)
        flat_down = gauss(np.clip((.45 - np.abs(trunk[:, 1])) / .2, 0, 1) * (pos[:, 2, 1] < .45), 3)
        for chain in ARMS:
            pos = fk(q, hips)
            a, _, c = chain
            reach = unit(pos[:, c] - pos[:, a])
            level = unit(reach * [1, 0, 1] - [0, .25, 0])
            swing(q, chain, reach, level, flat_down * np.clip((pos[:, c, 1] - .25) / .2, 0, 1))
        # nobody's face goes into the road while his neck can help it
        pos = fk(q, hips)
        sunk = np.clip(.2 - pos[:, 4, 1], 0, None) * low
        tilt = unit(np.cross(unit(pos[:, 4] - pos[:, 2]), np.tile(UP, (len(q), 1))))
        lift = qaxis(tilt, gauss(np.clip(sunk * 6.0, 0, .8), 2))
        q[:, [3, 4]] = qmul(np.broadcast_to(lift[:, None], (len(q), 2, 4)), q[:, [3, 4]])
    return continuous(unit(q))


def build(cache, name, spec):
    q, pos = cut(cache, spec)
    if name != "kip":
        q, pos = retime(q, pos)
    q = tidy(q, pos[:, 0] - REST[0])
    pos = fk(q, pos[:, 0] - REST[0])
    n = len(q)
    hips = pos[:, 0].copy()
    hips[:, [0, 2]] -= np.linspace(0, 1, n)[:, None] * hips[-1, [0, 2]]  # the skater does the travelling
    air = np.clip((pos[:, :, 1] - FLESH).min(1), 0.0, .03)  # a skater already has the road's speed: no man hangs over it
    down = np.flatnonzero((pos[:, 0, 1] < .34) | (pos[:, 2, 1] < .34) | (pos[:, 4, 1] < .2))
    hit = (down[0] if len(down) else n // 2) / FPS
    k = min(int(hit * FPS) + 6, n - 1)
    side = 1 if pos[k, 8, 1] < pos[k, 5, 1] else -1  # which shoulder is under
    nose = qrot(q[-1:, 2], np.array([[0, 0, -1.0]]))[0]
    upright = unit(pos[-1, 2] - pos[-1, 0])[1]
    if upright > .55:
        rest = "kneel" if pos[-1, 0, 1] > .22 else "sit"
    else:
        rest = "back" if nose[1] > .5 else "prone" if nose[1] < -.5 else "side"
    data = np.concatenate([M.local(q).reshape(n, 68), np.stack([hips[:, 0], air, hips[:, 2]], 1)], 1).astype("<f4")
    info = dict(kinds=spec["kinds"], hit=round(float(hit), 3), side=side, rest=rest, length=round((n - 1) / FPS, 3))
    return info, data, pos


PACKER = """extends SceneTree
func _init() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	var out := OS.get_cmdline_user_args()[1]
	var res := Resource.new()
	var clips := {}
	for line in FileAccess.get_file_as_string(dir.path_join("index")).split("\\n", false):
		var f := line.split(" | ")
		clips[f[0]] = {"kinds": f[1], "hit": float(f[2]), "side": float(f[3]), "rest": f[4], "length": float(f[5]),
				"data": FileAccess.get_file_as_bytes(dir.path_join(f[0])).to_float32_array()}
	res.set_meta("clips", clips)
	quit(ResourceSaver.save(res, out, ResourceSaver.FLAG_COMPRESS))
"""


def sheet(made, path, cols=14):
    from PIL import Image, ImageDraw
    w, h, scale = 130, 160, 70.0
    img = Image.new("RGB", (w * cols, h * len(made)), (20, 22, 30))
    d = ImageDraw.Draw(img)
    for row, (name, (info, _, pos)) in enumerate(made.items()):
        for c in range(cols):
            f = int(round(c * (len(pos) - 1) / (cols - 1)))
            mid = pos[f, 0] * [1, 0, 1]
            flat = lambda v: (c * w + w / 2 - (v - mid)[2] * scale, row * h + h - 16 - v[1] * scale)
            for j, par in enumerate(PARENT):
                if par >= 0:
                    d.line([flat(pos[f, par]), flat(pos[f, j])], fill=(255, 130, 180) if BONES[j].endswith(".R") else (90, 170, 255), width=3)
            x, y = flat(pos[f, 4])
            d.ellipse([x - 6, y - 12, x + 6, y], outline=(255, 220, 120), width=2)
            d.line([(c * w, row * h + h - 16), (c * w + w, row * h + h - 16)], fill=(80, 80, 90))
            d.text((c * w + 3, row * h + h - 12), "%.2f" % (f / FPS), fill=(150, 150, 160))
        d.text((3, row * h + 2), "%s  hit %.2f  side %d  %s" % (name, info["hit"], info["side"], info["rest"]), fill=(255, 220, 120))
    img.save(path)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folders", nargs="+")
    ap.add_argument("--cache", default=os.path.expanduser("~/.cache/fall-import"))
    ap.add_argument("--out", default=OUT)
    ap.add_argument("--blender", default="blender")
    ap.add_argument("--sheet")
    a = ap.parse_args()
    # moves_import's reader, asked for our takes instead of its own
    M.MOVES = {spec["take"]: {"take": spec["take"]} for spec in CLIPS.values()}
    M.MOVES["dummy"] = {"take": "motion-dummy-male"}
    M.parts = lambda name, spec: [(name, spec["take"])]
    M.read(a.folders, a.cache, a.blender)
    made = {name: build(a.cache, name, spec) for name, spec in CLIPS.items()}
    os.makedirs(a.out, exist_ok=True)
    guard = os.path.join(a.out, ".gitignore")
    if not os.path.exists(guard):
        with open(guard, "w") as f:
            f.write("*.res\nindex.json\n*.fbx\n*.npz\n*.png\n")
    out = os.path.abspath(os.path.join(a.out, "falls.res"))
    with tempfile.TemporaryDirectory() as tmp:
        with open(os.path.join(tmp, "index"), "w") as f:
            for name, (info, data, _) in made.items():
                data.tofile(os.path.join(tmp, name))
                f.write(" | ".join(str(v) for v in (name, info["kinds"], info["hit"], info["side"], info["rest"], info["length"])) + "\n")
                print("%-12s %.2f s  hit %.2f  side %2d  rests %s" % (name, info["length"], info["hit"], info["side"], info["rest"]))
        script = os.path.join(tmp, "pack.gd")
        with open(script, "w") as f:
            f.write(PACKER)
        run = subprocess.run(["godot", "--headless", "--script", script, "--", tmp, out], capture_output=True, text=True, cwd=GAME)
        if run.returncode or not os.path.exists(out):
            raise SystemExit("godot could not pack:\n" + run.stdout + run.stderr)
    print("wrote", out, os.path.getsize(out) // 1024, "KB")
    if a.sheet:
        sheet(made, a.sheet)


if __name__ == "__main__":
    main()
