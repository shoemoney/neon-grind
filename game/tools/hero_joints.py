#!/usr/bin/env python3
"""Knees, hips, elbows and shoulders that keep their volume: tools/hero_joints.py [out.glb]

Two bones that share a vertex half and half flatten it when the joint closes: at 130 degrees the middle of a knee keeps
four tenths of its thickness. So every one of these joints gets a third bone at the same place, bend_<child>, which
player/joints.gd turns half as far as the joint. What the two shared goes to it, and no vertex ever lies between bones
more than half the angle apart: nine tenths of the thickness stay. The weights round each joint are evened out first,
by distance and not by the net of triangles, so pockets and seams go with the cloth they sit on.
Runs once: on a file that has the bones already it does nothing."""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hero_hands import Glb  # noqa: E402

MODEL = Path(__file__).resolve().parent.parent / "assets/models/hero.glb"
# parent, child, how far round the joint the weights are evened out (m), how sharply the joint sits (1 = as it was)
JOINTS = [("thigh", "shin", 0.17, 1.25), ("hips", "thigh", 0.17, 1.0), ("upper_arm", "forearm", 0.12, 1.3), ("chest", "upper_arm", 0.09, 1.0)]


def smoothstep(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def nearest(p, k):
    far, idx = np.empty((len(p), k)), np.empty((len(p), k), int)
    for i in range(0, len(p), 1000):
        d = ((p[i:i + 1000, None] - p[None]) ** 2).sum(2)
        idx[i:i + 1000] = np.argpartition(d, k, axis=1)[:, :k]
        far[i:i + 1000] = np.sqrt(np.take_along_axis(d, idx[i:i + 1000], axis=1))
    return far, idx


def collar(out):
    """The stand-up collar sat on the chest like a pipe and cut through his chin when he looked down over his shoulder. Its rim
    goes most of the way with the neck now, its foot stays on the jacket. The light along the rim goes with it."""
    glb = Glb(MODEL)
    d = glb.doc
    names = [d["nodes"][n]["name"] for n in d["skins"][0]["joints"]]
    chest, neck = names.index("chest"), names.index("neck")
    for prim in d["meshes"][0]["primitives"]:
        if d["materials"][prim["material"]]["name"] in ("collar_leather", "collar_glow"):
            a = prim["attributes"]
            y = glb.get(a["POSITION"])[:, 1].astype(float)
            w = 0.8 * smoothstep(1.49, 1.585, y)
            a["JOINTS_0"] = glb.add(np.tile(np.array([chest, neck, 0, 0]), (len(y), 1)), 5121, "VEC4", 34962)
            a["WEIGHTS_0"] = glb.add(np.stack([1 - w, w, 0 * w, 0 * w], 1), 5126, "VEC4", 34962)
    glb.compact()
    glb.save(out)


def main(out):
    glb = Glb(MODEL)
    d = glb.doc
    skin = d["skins"][0]
    names = [d["nodes"][n]["name"] for n in skin["joints"]]
    if "bend_shin.L" in names:
        print("bends are in already")
        return
    binds = glb.get(skin["inverseBindMatrices"]).reshape(-1, 16)
    at = {n: np.linalg.inv(b.reshape(4, 4).T.astype(float))[:3, 3] for n, b in zip(names, binds)}
    node = {d["nodes"][n]["name"]: n for n in skin["joints"]}
    pairs = []
    for parent, child, reach, sharp in JOINTS:
        for side in ("L", "R"):
            p, c = parent if parent in names else f"{parent}.{side}", f"{child}.{side}"
            twin = {k: v for k, v in d["nodes"][node[c]].items() if k in ("translation", "rotation", "scale", "matrix")}
            twin["name"] = "bend_" + c
            d["nodes"].append(twin)
            d["nodes"][node[p]].setdefault("children", []).append(len(d["nodes"]) - 1)
            skin["joints"].append(len(d["nodes"]) - 1)
            binds = np.r_[binds, binds[names.index(c)][None]]
            names.append("bend_" + c)
            pairs.append((names.index(p), names.index(c), len(names) - 1, at[c], reach, sharp))
    skin["inverseBindMatrices"] = glb.add(binds, 5126, "MAT4")

    prim = d["meshes"][0]["primitives"][0]  # clothes and arms; head, hands and collar bend nowhere here
    a = prim["attributes"]
    P = glb.get(a["POSITION"]).astype(float)
    W0, J0 = glb.get(a["WEIGHTS_0"]).astype(float), glb.get(a["JOINTS_0"]).astype(int)
    W0 /= W0.sum(1, keepdims=True)
    W = np.zeros((len(P), len(names)))
    for k in range(4):
        np.add.at(W, (np.arange(len(P)), J0[:, k]), W0[:, k])
    # metal keeps its edges: his left forearm is a machine
    metal = (P[:, 0] < -0.33) & (W[:, names.index("forearm.L")] + W[:, names.index("hand.L")] > 0.995)
    for pa, ch, be, joint, reach, sharp in pairs:
        near = np.where((np.linalg.norm(P - joint, axis=1) < reach * 1.35) & ~metal & (W[:, pa] + W[:, ch] > 0.02))[0]
        far, idx = nearest(P[near].astype(np.float32), 24)
        kernel = np.exp(-(far / 0.011) ** 2)
        kernel /= kernel.sum(1, keepdims=True)
        amount = smoothstep(reach * 1.35, reach * 0.8, np.linalg.norm(P[near] - joint, axis=1))[:, None]
        w = W[near]
        for _ in range(14):
            w = w * (1 - amount) + (w[idx] * kernel[..., None]).sum(1) * amount
        W[near] = w / w.sum(1, keepdims=True)
    for pa, ch, be, joint, reach, sharp in pairs:
        both = W[:, pa] + W[:, ch]
        mine = (both > 1e-4) & (W[:, ch] > 1e-4) & (np.linalg.norm(P - joint, axis=1) < 0.3) & ~metal
        share = np.clip((W[:, ch] / np.maximum(both, 1e-9) - 0.5) * sharp + 0.5, 0, 1)
        # the side of the jacket hangs from the arm a long way down: there it stays with the two bones it had, or it spreads like a wing
        much = smoothstep(0.17, 0.1, np.linalg.norm(P - joint, axis=1)) if names[ch].startswith("upper_arm") else np.ones(len(P))
        for bone, new in ((be, 1 - np.abs(2 * share - 1)), (pa, np.clip(1 - 2 * share, 0, 1)), (ch, np.clip(2 * share - 1, 0, 1))):
            W[mine, bone] = (W[:, bone] * (1 - much) + both * new * much)[mine]
    order = np.argsort(-W, axis=1)[:, :4]
    w = np.take_along_axis(W, order, axis=1)
    print("lost by keeping four bones: %.3f at worst, %.5f on average" % (1 - w.sum(1).min(), 1 - w.sum(1).mean()))
    w[w < 1e-3] = 0
    a["JOINTS_0"] = glb.add(np.where(w > 0, order, 0), 5121, "VEC4", 34962)
    a["WEIGHTS_0"] = glb.add(w / w.sum(1, keepdims=True), 5126, "VEC4", 34962)
    glb.compact()
    glb.save(out)
    for pa, ch, be, *_ in pairs:
        print(f"  {names[be]}: {(W[:, be] > 0.05).sum()} vertices")


if __name__ == "__main__":
    target = Path(sys.argv[1]) if len(sys.argv) > 1 else MODEL
    main(target)
    if target == MODEL:
        collar(target)
