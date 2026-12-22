#!/usr/bin/env python3
"""Turns captured skate tricks (rider + board, FBX or BVH) into game clips in assets/mocap_skate/.

  tools/skate_import.py FOLDER        import every motion in FOLDER: loose files, sub-folders or the zip as downloaded
  tools/skate_import.py FOLDER --dry  read, detect and draw the sheets, write no clips
  tools/skate_import.py --map         what each motion of the purchased pack is for
Options: --only TEXT, --out DIR (clips), --sheets DIR (preview pictures, default ~/.cache/skate-import/sheets)
Keep FOLDER outside the repo: the source files are not ours to publish.

Files belong together by motion name, taken from the file or else its folder. A file that holds rider and board
wins over a motion-only twin; a board in its own file is used when no file holds both.
Needs numpy, blender (FBX only), godot (packs the .res files) and PIL (sheets)."""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import zipfile

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mocap import (ANKLE, BONES, CANON, MIRROR, PARENT, REST, continuous, fk, gauss, qang, qarc, qaxis, qinv, qmul,
                   qrot, qslerp, two_bone, unit)

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO = os.path.dirname(GAME)
OUT = os.path.join(GAME, "assets", "mocap_skate")
SHEETS = os.path.expanduser("~/.cache/skate-import/sheets")
FPS = 60
# player/board.gd: deck height, half length, wheels
DECK_Y, HALF, TRUCK_Z, WHEEL_X = 0.108, 0.40, 0.2, 0.095
SOURCE_G = 9.81
IDENT = np.array([0, 0, 0, 1.0])
UP = np.array([0, 1.0, 0])


class Problem(Exception):
    """Something the person running this has to fix; printed without a traceback."""


class RestProblem(Problem):
    """The file has no usable bind pose; another file of the same character may supply it."""


# ------------------------------------------------------------------ bone names
# After clean(): Character Creator 3/4/5 (with or without CC_Base_), Unreal, Mixamo, and plain BVH spellings.
SIDED = {
    "clavicle": "clavicle shoulder collar",
    "upper_arm": "upperarm arm uparm shoulderjoint",
    "forearm": "forearm lowerarm lowarm elbow",
    "hand": "hand wrist",
    "finger": "mid1 middle1 middle01 handmiddle1 handmid1 index1 index01 handindex1 fingerbase",
    "thigh": "thigh upleg upperleg hip",
    "shin": "calf leg lowleg lowerleg shin knee",
    "foot": "foot ankle",
    "toe": "toebase ball toe toes",
}
CENTRE = {
    "hips": "pelvis hips hip",
    "chest": "spine05 spine04 spine03 spine3 spine02 spine2 chest upperchest spine01 spine1",
    "neck": "necktwist01 neck01 neck neck1 lowerneck",
    "head": "head",
}
OPTIONAL = {"clavicle", "finger", "toe"}
BOARD_WORDS = re.compile(r"(skate|long)?(board|deck)", re.I)
# words in file names that say what a file holds, not which trick it is
FILLER = re.compile(r"(?<![a-z])(skate ?board|board(?! slide)|deck|prop|accessory|motions?|animation|avatar|actor|dummy|male|female|"
                    r"combined?|combination|with|blender|fbx|reallusion|sk)(?![a-z])")


def clean(name):
    n = re.sub(r"\.\d{3}$", "", str(name)).split(":")[-1].lower()
    n = re.sub(r"^(mixamorig\d*|cc_base_|cc_|rl_|bip0*1[ _]?|b_|def[-_])", "", n)
    return re.sub(r"[^a-z0-9]", "", n)


def sided(side, words):
    letter, word = side.lower(), {"L": "left", "R": "right"}[side]
    return [f for w in words.split() for f in (letter + w, w + letter, word + w, w + word)] + \
        [w[:-2] + "0" + w[-1] + letter for w in words.split() if w[-1:].isdigit() and w[-2:-1] != "0"]


def map_bones(names):
    """Role -> joint index. Raises with a full list when one of the 17 has no match."""
    index = {}
    for i, n in enumerate(names):
        index.setdefault(clean(n), i)
    found, missing = {}, []

    def look(role, options):
        for o in options:
            if o in index:
                found[role] = index[o]
                return
        if role.split(".")[0] not in OPTIONAL:
            missing.append(role)

    for role, words in CENTRE.items():
        look(role, words.split())
    for side in "LR":
        for role, words in SIDED.items():
            look(role + "." + side, sided(side, words))
    if missing:
        used = set(found.values())
        rest = [str(n) for i, n in enumerate(names) if i not in used]
        raise Problem("no bone found for: %s\n  bones in the file that were not recognised: %s\n"
                      "  add the right spelling to SIDED or CENTRE at the top of skate_import.py"
                      % (", ".join(missing), ", ".join(rest[:60]) or "none"))
    return found


# ------------------------------------------------------------------ reading
class Raw:
    """Nodes with world transforms, in whatever axes and units the file uses."""

    def __init__(self, names, parents, rest_rot, rest_pos, rot, pos, rate, board=None, box=None, takes=1):
        self.names, self.parents = [str(n) for n in names], np.array(parents)
        self.rest_rot, self.rest_pos, self.rot, self.pos = rest_rot, rest_pos, rot, pos
        self.rate, self.takes = float(rate), int(takes)
        self.board = np.array([bool(BOARD_WORDS.search(n)) for n in self.names]) if board is None else board
        self.box = np.full((len(names), 2, 3), np.nan) if box is None else box

    def rider(self):
        """True when this looks like a person at all, mapped or not."""
        return len([n for n in self.names if re.search(r"thigh|upleg|foot|head|spine|arm", clean(n))]) >= 4


def read_bvh(path):
    with open(path) as f:
        head, motion = f.read().split("MOTION")
    names, parents, offsets, channels, stack, end, cur = [], [], [], [], [], False, -1
    for line in head.split("\n"):
        w = line.split()
        if not w:
            continue
        if w[0] in ("ROOT", "JOINT"):
            names.append(" ".join(w[1:]))
            parents.append(stack[-1] if stack else -1)
            offsets.append([0.0, 0, 0])
            channels.append([])
            cur = len(names) - 1
        elif w[0] == "End":
            end = True
        elif w[0] == "{":
            stack.append(-2 if end else cur)
        elif w[0] == "}":
            if stack.pop() == -2:
                end = False
        elif w[0] == "OFFSET" and not end:
            offsets[cur] = [float(v) for v in w[1:4]]
        elif w[0] == "CHANNELS" and not end:
            channels[cur] = w[2:]
    lines = [l for l in motion.strip().split("\n") if l.strip()]
    data = np.array([l.split() for l in lines[2:]], float)
    n, count = len(data), len(names)
    rot, pos = np.zeros((n, count, 4)), np.zeros((n, count, 3))
    rest_pos = np.zeros((count, 3))
    col = 0
    for j in range(count):
        q, t = np.tile(IDENT, (n, 1)), np.tile(offsets[j], (n, 1))
        for c in channels[j]:
            v = data[:, col]
            col += 1
            axis = "XYZ".index(c[0].upper())
            if c.lower().endswith("position"):
                t[:, axis] = v
            else:
                q = qmul(q, qaxis(np.tile(np.eye(3)[axis], (n, 1)), np.radians(v)))
        p = parents[j]
        if p < 0:
            rot[:, j], pos[:, j], rest_pos[j] = q, t, offsets[j]
        else:
            rot[:, j] = qmul(rot[:, p], q)
            pos[:, j] = pos[:, p] + qrot(rot[:, p], t)
            rest_pos[j] = rest_pos[p] + offsets[j]
    return Raw(names, parents, np.tile(IDENT, (count, 1)), rest_pos, rot, pos, 1.0 / float(lines[1].split()[-1]))


def read_fbx(paths, tmp):
    """All FBX files in one Blender run."""
    if not paths:
        return {}
    jobs = [[p, os.path.join(tmp, "%d.npz" % i)] for i, p in enumerate(paths)]
    with open(os.path.join(tmp, "jobs.json"), "w") as f:
        json.dump(jobs, f)
    helper = os.path.join(os.path.dirname(os.path.abspath(__file__)), "skate_blender.py")
    run = subprocess.run(["blender", "-b", "--factory-startup", "--python-exit-code", "3", "-P", helper, "--", "read",
                          os.path.join(tmp, "jobs.json")], capture_output=True, text=True)
    out = {}
    for src, dst in jobs:
        if not os.path.exists(dst):
            raise Problem("blender could not read %s\n%s" % (src, (run.stdout + run.stderr)[-1500:]))
        z = np.load(dst)
        out[src] = Raw(z["names"], z["parents"], z["rest_rot"], z["rest_pos"], z["rot"], z["pos"], z["rate"],
                       z["board"], z["box"], z["takes"])
    return out


def like_a_board(box):
    """Box proportions of a skateboard: about 4 long to 1 wide, and flat."""
    size = np.sort(box[1] - box[0])
    return size[2] > 0 and 2.8 < size[2] / max(size[1], 1e-9) < 6.0 and size[0] < size[1] * 1.05


def board_node(raw):
    """Index of the node that is the board, or None."""
    named = [i for i in range(len(raw.names)) if raw.board[i]]
    sized = [i for i in named if np.isfinite(raw.box[i]).all()]
    if sized:
        # several parts: the deck is the biggest
        return max(sized, key=lambda i: np.ptp(raw.box[i], axis=0).max())
    if named:
        return named[0]
    shaped = [i for i in range(len(raw.names)) if np.isfinite(raw.box[i]).all() and like_a_board(raw.box[i])]
    return shaped[0] if shaped else None


def plain(name):
    """A file or folder name as words, without the ones that do not name the trick."""
    n = re.sub(r"[\s_\-.+]+", " ", re.sub(r"(?<=[a-z])(?=[A-Z])", " ", name)).lower().strip()
    n = re.sub(r" ?\b\d{5,}\b", "", n)  # the shop's item numbers
    n = re.sub(r"\bbs\b", "backside", re.sub(r"\bfs\b", "frontside", n))
    n = re.sub(r"\s+", " ", FILLER.sub(" ", n)).strip()
    return "" if re.fullmatch(r"[\d ]*", n) else n


def squash(name):
    return plain(name).replace(" ", "")


def moves(raw, i):
    return len(raw.pos) > 7 and (np.ptp(raw.pos[:, i], axis=0).max() > 1e-6 or qang(raw.rot[:, i], raw.rot[:1, i]).max() > .5)


def find(folder, tmp):
    """-> [(motion name, rider Raw, board Raw or None)], and every rider Raw by file for lending its rest pose."""
    roots, files = [folder], []
    zips = [folder] if zipfile.is_zipfile(folder) else \
        [os.path.join(b, n) for b, _, names in os.walk(folder) for n in sorted(names) if n.lower().endswith(".zip")]
    for i, z in enumerate(zips):
        roots.append(os.path.join(tmp, "zip%d" % i, os.path.splitext(os.path.basename(z))[0]))
        with zipfile.ZipFile(z) as f:
            f.extractall(roots[-1], [n for n in f.namelist() if n.lower().endswith((".fbx", ".bvh"))])
    names = {}
    for root in roots:
        for base, dirs, here in os.walk(root):
            dirs.sort()
            for n in sorted(here):
                if n.lower().endswith((".fbx", ".bvh")):
                    path = os.path.join(base, n)
                    files.append(path)
                    # the file names the trick, or else the nearest folder that says anything
                    trail = [os.path.splitext(n)[0]] + os.path.relpath(base, os.path.dirname(root)).split(os.sep)[::-1]
                    names[path] = next((t for t in trail if plain(t)), trail[0])
    if not files:
        raise Problem("no .fbx, .bvh or .zip files in " + folder)
    raws = read_fbx([f for f in files if f.lower().endswith(".fbx")], tmp)
    for f in files:
        if f.lower().endswith(".bvh"):
            raws[f] = read_bvh(f)
    groups = {}
    for f in files:
        groups.setdefault(squash(names[f]) or f, []).append(f)
    found = []
    for group in groups.values():
        riders = [f for f in group if raws[f].rider()]
        node = {f: board_node(raws[f]) for f in group}
        boards = [f for f in group if node[f] is not None and moves(raws[f], node[f])]
        both = [f for f in riders if f in boards]
        pick = (both or riders or [None])[0]
        if pick is None:
            print("note: no rider in " + ", ".join(os.path.basename(f) for f in group))
            continue
        board = None if pick in boards or not boards else raws[boards[0]]
        if raws[pick].takes > 1:
            print("note: %s holds %d takes; only the first is read" % (pick, raws[pick].takes))
        found.append((names[pick], raws[pick], board))
    return found, {f: raws[f] for f in files if raws[f].rider()}


# ------------------------------------------------------------------ the pack
# Names as listed on the product gallery page. id, the game trick it serves, and how.
PACK = {
    "Push": ("push", "push", "stroke cycle: replaces skate_push and the IK foot path"),
    "Tic Tac 180": ("tic_tac", "", "slow-speed start and turn on the spot; the game has no tic tac"),
    "Idle Cruise": ("cruise", "ride", "rolling stance: replaces skate_ride (a one second CMU loop)"),
    "Idle Stationary": ("stand", "idle", "standing on the board when stopped"),
    "Mount": ("mount", "", "remount after a bail, mission starts"),
    "Dismount": ("dismount", "", "getting off; also the end of a mission"),
    "Ollie": ("ollie", "ollie", "load, pop, level, land for every plain jump; base layer under grabs"),
    "Backside Ollie 180": ("bs_180", "spin", "body lead and landing of 180 spins; mirrored for frontside"),
    "Switch No Comply 180": ("no_comply", "", "new trick, or a ground flourish"),
    "Boneless": ("boneless", "", "new trick; grab-and-plant start for Melon or Indy at low speed"),
    "Frankenstein": ("frankenstein", "", "new trick: look at the sheet first"),
    "Manual": ("manual", "Manual", "balance on the back truck, in and out"),
    "Nose Manual": ("nose_manual", "Nose Manual", "balance on the front truck, in and out"),
    "Kickflip": ("kickflip", "Kickflip", "whole trick"),
    "Backside Kickflip 180": ("bs_flip", "Kickflip", "Kickflip while spinning 180"),
    "Backside Half-Cab Flip": ("half_cab_flip", "Kickflip", "Kickflip while spinning, from fakie"),
    "Fakie Flip": ("fakie_flip", "Kickflip", "Kickflip in switch or fakie"),
    "Nollie Heel Flip": ("nollie_heel", "Heelflip", "the only heelflip: nose pop. Mirror-reverse it for the pop"),
    "Tre Flip": ("tre_flip", "Tre Flip", "whole trick"),
    "Fakie Tre Flip": ("fakie_tre", "Tre Flip", "Tre Flip in switch or fakie"),
    "Bigflip": ("bigflip", "Tre Flip", "Tre Flip while spinning 180"),
    "Pop Shove It": ("shove", "360 Shove-It", "board turns 180: play the board at double yaw, or rename the trick"),
    "Frontside Pop Shove-It": ("fs_shove", "360 Shove-It", "the other way round, for variety"),
    "Backside BigSpin": ("bigspin", "360 Shove-It", "a true 360 shove with a 180 body: 360 Shove-It while spinning"),
    "Frontside 50-50": ("fs_5050", "50-50", "jump on, hold, jump off"),
    "Frontside Boardslide": ("fs_boardslide", "Boardslide", "jump on, hold, jump off"),
}


def pack_entry(name):
    """-> (name in the pack, its entry, whether the name is exactly that and nothing more)."""
    mine = squash(name)
    # the longest pack name inside the file name: "Dismount" is not "Mount"
    hits = sorted((p for p in PACK if squash(p) in mine), key=lambda p: len(squash(p)))
    return (hits[-1], PACK[hits[-1]], squash(hits[-1]) == mine) if hits else (None, None, False)


# ------------------------------------------------------------------ geometry
def mat_q(m):
    """Rotation matrix (columns are images of the axes) -> quaternion."""
    m = np.asarray(m, float)
    k = np.array([[m[0, 0] - m[1, 1] - m[2, 2], 0, 0, 0],
                  [m[0, 1] + m[1, 0], m[1, 1] - m[0, 0] - m[2, 2], 0, 0],
                  [m[0, 2] + m[2, 0], m[1, 2] + m[2, 1], m[2, 2] - m[0, 0] - m[1, 1], 0],
                  [m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], m[0, 0] + m[1, 1] + m[2, 2]]]) / 3.0
    w, v = np.linalg.eigh(k)
    return unit(v[:, np.argmax(w)])


def cast(q, v):
    """Rotate one fixed vector by every quaternion."""
    return qrot(q, np.broadcast_to(np.asarray(v, float), q.shape[:-1] + (3,)))


def smoothstep(x, a, b):
    k = np.clip((x - a) / (b - a), 0, 1)
    return k * k * (3 - 2 * k)


def deck_profile(z):
    """How far the grip rises above mid-deck toward the kicks (Board.top_y)."""
    return 0.056 * np.clip((np.abs(z) - 0.27) / (HALF - 0.27), 0, 1.3) ** 1.6


def at_rate(x, rate, quat=False):
    """Resample a track to FPS."""
    if abs(rate - FPS) < 0.01:
        return x
    n = max(int(round((len(x) - 1) / rate * FPS)) + 1, 1)
    f = np.clip(np.arange(n) / FPS * rate, 0, len(x) - 1)
    i = np.floor(f).astype(int)
    j = np.minimum(i + 1, len(x) - 1)
    w = (f - i).reshape((-1,) + (1,) * (x.ndim - 1))
    return qslerp(x[i], x[j], w) if quat else x[i] * (1 - w) + x[j] * w


def runs(mask):
    """[(first, end)] of the true stretches."""
    edge = np.flatnonzero(np.diff(np.concatenate([[0], mask.astype(int), [0]])))
    return list(zip(edge[::2], edge[1::2]))


class Source:
    """A take in our axes and metres: joint rotations from rest, joint positions, and the board."""

    def __init__(self, raw, board_raw, rest_from=None):
        self.notes = []
        m = map_bones(raw.names)
        rest_rot, rest_pos = raw.rest_rot, raw.rest_pos
        if rest_from is not None:
            other = {clean(n): i for i, n in enumerate(rest_from.names)}
            lost = [raw.names[i] for i in m.values() if clean(raw.names[i]) not in other]
            if lost:
                raise Problem("the file lending its rest pose lacks: " + ", ".join(lost))
            rest_rot, rest_pos = rest_rot.copy(), rest_pos.copy()
            for i, n in enumerate(raw.names):
                if clean(n) in other:
                    rest_rot[i], rest_pos[i] = rest_from.rest_rot[other[clean(n)]], rest_from.rest_pos[other[clean(n)]]
        p0 = {r: rest_pos[i] for r, i in m.items()}
        # which way is up, right and forward, from the rest pose alone
        up = p0["head"] - (p0["foot.L"] + p0["foot.R"]) * .5
        height = np.linalg.norm(up)
        axis = np.argmax(np.abs(up))
        if abs(up[axis]) < .97 * height:
            raise RestProblem("the rest pose does not stand upright, so it is not a bind pose")
        up = np.eye(3)[axis] * np.sign(up[axis])
        right = (p0["thigh.R"] - p0["thigh.L"]) + (p0["upper_arm.R"] - p0["upper_arm.L"])
        right = unit(right - up * (right @ up))
        snap = np.eye(3)[np.argmax(np.abs(right))] * np.sign(right[np.argmax(np.abs(right))])
        right = snap if right @ snap > .996 else right
        fwd = np.cross(up, right)
        for side in "LR":
            straight = unit(p0["shin." + side] - p0["thigh." + side]) @ unit(p0["foot." + side] - p0["shin." + side])
            if straight < np.cos(np.radians(25)):
                raise RestProblem("the rest pose has a bent knee, so it is a frame of the motion, not a bind pose. "
                                  "Put a file of the same character with its mesh in the folder")
            if "toe." + side in p0 and (p0["toe." + side] - p0["foot." + side]) @ fwd < 0:
                raise Problem("left and right are swapped in this file (toes point backward). Re-export without mirroring")
        middle = (p0["thigh.L"] + p0["thigh.R"]) * .5
        for role in ("hand", "forearm", "upper_arm", "shin", "foot"):
            l, r = p0[role + ".L"] - middle, p0[role + ".R"] - middle
            if np.linalg.norm(l - (r - 2 * right * (r @ right))) > .05 * height:
                raise RestProblem("the rest pose is not symmetrical (%ss), so it is a frame of the motion, not a bind pose. "
                                  "Put a file of the same character with its mesh in the folder" % role)
        turn = np.array([right, up, -fwd])  # source vector -> ours
        cq = mat_q(turn)
        # metres per unit: whichever makes a person
        self.unit = min((1.0, .1, .01, .001, 10.0, 100.0, .0254, .3048), key=lambda u: abs(np.log(height * u / 1.5)))
        self.height = height * self.unit
        to_m = lambda x: x @ turn.T * self.unit
        conj = lambda q: qmul(qmul(np.broadcast_to(cq, q.shape), q), np.broadcast_to(qinv(cq), q.shape))

        self.p0 = {r: to_m(p) for r, p in p0.items()}
        delta = lambda i: conj(qmul(raw.rot[:, i], np.broadcast_to(qinv(rest_rot[i]), raw.rot[:, i].shape)))
        self.q = {r: at_rate(continuous(unit(delta(i))[:, None])[:, 0], raw.rate, True) for r, i in m.items()}
        self.p = {r: at_rate(to_m(raw.pos[:, i]), raw.rate) for r, i in m.items()}
        # the spine between hips and chest, however many bones it has
        path, j = [], raw.parents[m["chest"]]
        while j >= 0 and j != m["hips"]:
            path.append(j)
            j = raw.parents[j]
        between = [i for i in path if re.search("spine|waist|back|torso", clean(raw.names[i]))]
        parts = [at_rate(continuous(unit(delta(i))[:, None])[:, 0], raw.rate, True) for i in between]
        parts = parts or [self.q["hips"], self.q["chest"]]
        self.q["spine"] = unit(sum(x * np.where(np.sum(x * parts[0], -1, keepdims=True) < 0, -1, 1) for x in parts))
        self.n = len(self.p["hips"])

        # the board, in the same space
        src = board_raw or raw
        i = board_node(src)
        self.has_board = i is not None
        if not self.has_board:
            return
        self.bq = at_rate(continuous(unit(conj(src.rot[:, i]))[:, None])[:, 0], src.rate, True)
        self.bp = at_rate(to_m(src.pos[:, i]), src.rate)
        # node axes in world are bq * node vector, with the node vector turned the same way (conj)
        self.box = src.box[i] * self.unit if np.isfinite(src.box[i]).all() else None
        self.node = turn  # node-local vector -> the axes bq acts on
        if abs(len(self.bp) - self.n) > 2:
            self.notes.append("board has %d frames, rider %d: cut to the shorter" % (len(self.bp), self.n))
        n = min(len(self.bp), self.n)
        self.n = n
        self.bq, self.bp = self.bq[:n], self.bp[:n]
        self.q, self.p = {k: v[:n] for k, v in self.q.items()}, {k: v[:n] for k, v in self.p.items()}


# ------------------------------------------------------------------ the board in our frame
def quiet_frame(height, q):
    """A frame where the board simply rolls: low, level flight, not turning. Early ones win ties."""
    turning = np.concatenate([[0], qang(q[1:], q[:-1])]) * FPS / 90.0
    rate = np.abs(np.gradient(height)) * FPS if len(height) > 2 else height * 0
    cost = gauss(np.abs(height - np.percentile(height, 15)) * 8 + turning + rate, 3)
    return int(np.argmin(cost + np.linspace(0, .15, len(cost))))


def solve_board(s, travel, moving):
    """-> deck centre path and rotation in board axes (nose -z, grip +y), metres, plus the size factor."""
    ref = quiet_frame(s.bp[:, 1], s.bq)
    axes = np.zeros((3, 3))
    for k in range(3):  # the node's own axes, in the world, at ref
        axes[k] = qrot(s.bq[ref], s.node @ np.eye(3)[k])
    feet = s.p["foot.L"][ref] - s.p["foot.R"][ref]
    ahead = travel[ref] if moving else unit(feet * [1, 0, 1])
    size = 1.0
    if s.box is not None and like_a_board(s.box):
        long = int(np.argmax(s.box[1] - s.box[0]))
        length = (s.box[1] - s.box[0])[long]
        if .6 < length < 1.1:
            size = float(2 * HALF / length)
        else:
            s.notes.append("board mesh is %.2f m long: size ignored" % length)
        rest = [k for k in range(3) if k != long]
        thin = max(rest, key=lambda k: abs(axes[k][1]))
        nose, up = axes[long], axes[thin]
        middle = s.node @ ((s.box[0] + s.box[1]) * .5)
        if abs(nose @ ahead) < .9 and moving:
            s.notes.append("board is %.0f degrees off the direction of travel at rest"
                           % np.degrees(np.arccos(min(abs(nose @ unit(ahead)), 1))))
    else:
        # no mesh: exporters keep props square to their node, so take the node axes nearest up and ahead
        near = lambda v: max((a * g for a in axes for g in (-1, 1)), key=lambda a: a @ v)
        up = near(UP)
        up = up if up[1] > np.cos(np.radians(14)) else UP
        nose = near(ahead)
        nose = nose if nose @ unit(ahead) > np.cos(np.radians(14)) else ahead
        middle = np.zeros(3)
    up = up * np.sign(up[1])
    nose = unit(nose - up * (nose @ up)) * (1 if nose @ ahead >= 0 else -1)
    want = mat_q(np.array([np.cross(nose, up), up, -nose]).T)  # board axes -> world at ref
    q = continuous(qmul(s.bq, np.broadcast_to(qmul(qinv(s.bq[ref]), want), s.bq.shape))[:, None])[:, 0]
    centre = s.bp + cast(s.bq, middle)
    # sideways and along, the middle of the box is the middle of the deck; its height comes from the soles later
    return ref, q, centre, size


def ankle_height(s, ref, q, centre):
    """How far the ankles stand above the board node's centre plane while the rider just stands on it."""
    seen, sole = [], []
    for side in "LR":
        loc = cast_inv(q, s.p["foot." + side] - centre)
        rel = np.linalg.norm(np.gradient(loc, axis=0), axis=1) * FPS
        level = cast(q, UP)[:, 1] > .97
        on = level & (np.abs(loc[:, 0]) < .16) & (np.abs(loc[:, 2]) < .5) & (rel < .25) & (loc[:, 1] > -.05) \
            & (loc[:, 1] < .4) & (s.bp[:, 1] < s.bp[ref, 1] + .04)
        if on.sum() > 5:
            seen.append((np.median(loc[on, 1] - deck_profile(loc[on, 2])), on.sum()))
            sole.append(side)
    if not seen:
        near = min(np.linalg.norm(s.p["foot." + a] - centre, axis=1).min() for a in "LR")
        raise Problem("the rider never stands on the board (closest an ankle gets is %.2f m). Rider and board are "
                      "not in the same space, or were exported with different roots or frame ranges" % near)
    return min(seen)[0] if len(seen) < 2 else float(np.average([x[0] for x in seen], weights=[x[1] for x in seen]))


def cast_inv(q, v):
    return qrot(qinv(q), v)


def travel_direction(path):
    """Unit direction of travel per frame, one for the whole take when it runs straight."""
    n = len(path)
    v = np.gradient(path * [1, 0, 1], axis=0) * FPS
    slow = gauss(v, 18)
    speed = np.linalg.norm(slow, axis=1)
    total = path[-1] * [1, 0, 1] - path[0] * [1, 0, 1]
    if np.median(speed) < .35 and np.linalg.norm(total) < .8:
        return np.tile([0, 0, -1.0], (n, 1)), False, 0.0
    main = unit(slow[speed > .5 * speed.max()].sum(0))
    turn = np.degrees(np.arccos(np.clip(unit(slow[speed > .3]) @ main, -1, 1)))
    if np.percentile(turn, 90) < 15:
        return np.tile(main, (n, 1)), True, float(np.median(speed))
    return unit(gauss(slow * speed[:, None], 20) + main * 1e-3), True, float(np.median(speed))


# ------------------------------------------------------------------ what happens when
POINTS = np.array([[x, -DECK_Y, z] for x in (-WHEEL_X, WHEEL_X) for z in (-TRUCK_Z, TRUCK_Z)]
                  + [[0, .044, -HALF], [0, .044, HALF]])


def supported(centre, q, rail):
    """-> on something (floor or a raised level), height of each frame's support, lowest point of the board."""
    n = len(centre)
    low = np.min([centre[:, 1] + cast(q, p)[:, 1] for p in POINTS], 0)
    y = centre[:, 1]
    held = low < .02
    level = np.zeros(n)
    # a rail or ledge: the deck runs dead straight for a while, which nothing does in flight
    # (over 11 frames a falling body strays 18 mm from a straight line)
    w, soft = 11, gauss(y, 1.2)
    x = np.arange(w) - w // 2
    raised = np.zeros(n, bool)
    for i in range(n - w + 1 if rail else 0):  # (a foot can draw the board up just as straight: flat tricks skip this)
        seg = soft[i:i + w]
        slope = (x @ seg) / (x @ x)
        if seg.min() > DECK_Y + .1 and np.abs(seg - seg.mean() - slope * x).max() < .008 and abs(slope) * FPS < .8:
            raised[i:i + w] = True
    for a, b in runs(~raised):  # one shaky moment does not end a slide
        if a > 0 and b < n and b - a < 9 and np.ptp(soft[a - 1:b + 1]) < .05:
            raised[a:b] = True
    for a, b in runs(raised):
        mid = np.arange(a + (b - a) // 4, b - (b - a) // 4)
        line = np.polyval(np.polyfit(mid, soft[mid], 1), np.arange(n))
        slack = max(.008, 2.5 * np.std(y[mid] - line[mid]))
        near = np.abs(y - line) < slack
        a, b = int(mid[0]), int(mid[-1]) + 1
        while a > 0 and near[max(a - 3, 0):a].any():
            a -= 1
        while b < n and near[b:b + 3].any():
            b += 1
        while not near[a]:
            a += 1
        while not near[b - 1]:
            b -= 1
        held[a:b] = True
        level[a:b] = line[a:b] - DECK_Y
    return held, level, low


def turns_of(q, air):
    """Cumulative turns about the nose axis (flip) and about vertical (shove), per frame."""
    n = len(q)
    step = qmul(q[1:], qinv(q[:-1]))
    step = step * np.where(step[:, 3:] < 0, -1, 1)
    ang = 2 * np.arctan2(np.linalg.norm(step[:, :3], axis=1), step[:, 3])
    spin = unit(step[:, :3]) * ang[:, None]
    nose = unit(cast(q[1:], [0, 0, -1]) + cast(q[:-1], [0, 0, -1]))
    roll = np.sum(spin * nose, 1)
    flat = nose * [1, 0, 1]
    here = cast(q, [0, 0, -1])
    az = np.arctan2(-here[:, 0], -here[:, 2])
    yaw = (np.diff(az) + np.pi) % (2 * np.pi) - np.pi
    yaw[np.linalg.norm(flat, axis=1) < .15] = 0  # nose straight up or down: no heading to speak of
    return np.concatenate([[0], np.cumsum(roll)]) / (2 * np.pi), np.concatenate([[0], np.cumsum(yaw)]) / (2 * np.pi)


def whole(x, parts=1):
    """Turns made, in whole or half turns; anything well short of one is not a turn."""
    return float(np.sign(x) * np.floor(abs(x) * parts + .3) / parts)


def detect(centre, q, soles, heights, hip_yaw, rail):
    """Events in seconds, flip counts, the flight arc and each foot's contact, from board and feet alone.

    centre: deck centre with the floor at 0; soles: per foot, sole position in board axes (y 0 = standing);
    heights: per foot, sole above the floor."""
    n = len(centre)
    held, level, low = supported(centre, q, rail)
    airs = [(a, b) for a, b in runs(~held) if (b - a) / FPS > .1 and low[a:b].max() > .045]
    roll, yaw = turns_of(q, airs)
    upright = cast(q, UP)[:, 1]
    touch = {}
    for side, p in soles.items():
        over = (np.abs(p[:, 0]) < .2) & (np.abs(p[:, 2]) < HALF + .06)
        touch[side] = over & (np.abs(p[:, 1] - deck_profile(p[:, 2])) < .035) & (upright > .35)
    ev, lift = {}, np.zeros(n)
    count = dict(flip=0.0, shove=0.0, body=0.0)

    def put(name, frame):
        key, k = name, 2
        while key in ev:
            key, k = name + str(k), k + 1
        ev[key] = round(float(np.clip(frame, 0, n - 1)) / FPS, 4)

    lift[:] = level
    for a, b in airs:
        from_y = level[a - 1] if a > 0 else 0.0
        to_y = level[b] if b < n else 0.0
        # the clearing threshold is passed a little after the real pop: run the line back to contact
        base = low if from_y == 0 else centre[:, 1] - DECK_Y - from_y
        rise = max(base[a + 1] - base[a], 1e-6) if a + 1 < n else 1.0
        start = float(np.clip(a - base[a] / rise, a - 2.0, a)) if a > 0 else 0.0
        base = low if to_y == 0 else centre[:, 1] - DECK_Y - to_y
        fall = max(base[b - 2] - base[b - 1], 1e-6)
        stop = min(b - 1 + base[b - 1] / fall, b + 1.0) if b < n else float(n - 1)
        put("release" if from_y > .05 else "pop", start)
        y = centre[a:b, 1]
        top = int(np.argmax(y))
        bend = 0.0
        if 0 < top < len(y) - 1:
            d = y[top - 1] - 2 * y[top] + y[top + 1]
            bend = .5 * (y[top - 1] - y[top + 1]) / d if abs(d) > 1e-9 else 0.0
        put("peak", a + top + bend)
        # turning may begin with the scoop, just before the pop, and end just after touchdown
        i, j = max(a - 5, 0), min(b + 3, n - 1)
        made = (roll[j] - roll[i], yaw[j] - yaw[i])
        # the shoulders open before the pop and close after the landing
        body = (hip_yaw[min(b + 20, n - 1)] - hip_yaw[max(a - 24, 0)]) / 360.0
        flips, shoves = whole(made[0]), whole(made[1], 2)
        count["flip"] += flips
        count["shove"] += shoves
        count["body"] += whole(body, 2)
        # a turn the feet ride through (a plain 180, a boardslide) is a spin, not a flip
        apart = [r for r in runs(~(touch["L"] | touch["R"])[a:b]) if r[1] - r[0] > 3]
        if (flips or shoves) and apart:
            rate = gauss(np.abs(np.gradient(roll[i:j + 1])) * bool(flips)
                         + np.abs(np.gradient(yaw[i:j + 1])) * bool(shoves), .6)
            total = np.abs(roll - roll[i]) * bool(flips) + np.abs(yaw - yaw[i]) * bool(shoves)
            share = total[i:j + 1] / total[i:j + 1].max()
            turning = np.flatnonzero((rate > .1 * rate.max()) & (share > .01) & (share < .97))
            put("flip_start", max(i + turning[0], start))
            put("flip_end", min(i + turning[-1] + 1, stop))
            back = [f for f in range(a, min(b + 2, n)) if share[min(f - i, len(share) - 1)] > .85 and upright[f] > .8
                    and (touch["L"][f] or touch["R"][f])]
            put("catch", back[0] if back else stop)
        put("lock" if to_y > .05 else "land", stop)
        u = np.clip((np.arange(n) - start) / max(stop - start, 1), 0, 1)
        T = (stop - start) / FPS
        span = slice(max(int(np.ceil(start)), 0), min(int(np.floor(stop)) + 1, n))
        lift[span] = (from_y + (to_y - from_y) * u + .5 * SOURCE_G * T * T * u * (1 - u))[span]

    pitch = np.degrees(np.arcsin(np.clip(cast(q, [0, 0, -1])[:, 1], -1, 1)))
    tipped = held & (np.abs(gauss(pitch, 1.5)) > 7)
    for a, b in runs(~tipped):  # a dab of the other wheels does not end a manual
        if a > 0 and b < n and (b - a) / FPS < .4 and pitch[a - 1] * pitch[b] > 0 and held[a:b].all():
            tipped[a:b] = True
    for a, b in runs(tipped):
        if (b - a) / FPS > .35:
            put("manual_on", a)
            put("manual_off", b - 1)
    for side in "LR":
        down = (gauss(heights[side], 1.0) < .035) & ~touch[side]
        for a, b in runs(down):
            if (b - a) / FPS > .06:
                put("plant_" + side.lower(), a)
                put("lift_" + side.lower(), b)
    order = sorted(ev.items(), key=lambda kv: kv[1])
    return dict(order), count, lift, touch, airs


# ------------------------------------------------------------------ one clip
def retarget(s, name, stance_hint=None):
    """Source -> (info, frames x 74 body floats, frames x 10 board floats, extras for the sheet)."""
    n = s.n
    if n < 8:
        raise Problem("only %d frame(s): the file holds no motion" % n)
    if not s.has_board:
        raise Problem("no skateboard found (no node named board or deck, none shaped like one, no second file). "
                      "Download the motion with its linked prop")
    leg = np.linalg.norm(s.p0["shin.L"] - s.p0["thigh.L"]) + np.linalg.norm(s.p0["foot.L"] - s.p0["shin.L"])
    ours = np.linalg.norm(REST[12] - REST[11]) + np.linalg.norm(REST[13] - REST[12])
    body = float(ours / leg)
    travel, moving, speed = travel_direction(s.bp)
    ref, bq, centre, size = solve_board(s, travel, moving)
    centre_floor = None
    if s.box is not None and size != 1.0:
        corners = np.array([[x, y, z] for x in s.box[:, 0] for y in s.box[:, 1] for z in s.box[:, 2]]) @ s.node.T
        centre_floor = float((s.bp[ref] + qrot(np.tile(s.bq[ref], (8, 1)), corners))[:, 1].min())
    if not moving:
        ahead = qrot(bq[ref], np.array([0, 0, -1.0]))
        travel = np.tile(unit(ahead * [1, 0, 1]), (n, 1))
    stand = ankle_height(s, ref, bq, centre)  # source ankle above the box middle
    # deck surface: the plane the soles stand on, one ankle height of this body lower (toe joints sit ~2 cm up)
    sole = .02 + np.mean([s.p0["foot." + a][1] - s.p0.get("toe." + a, s.p0["foot." + a] - .08)[1] for a in "LR"])
    sole = sole if .05 < sole < .2 else .1
    centre = centre + cast(bq, [0, stand - sole, 0])
    # everything about the board at board scale, floor where a rolling deck puts it
    ground = centre[ref, 1] - DECK_Y / size
    anchor = np.array([0, ground, 0])
    # his board may stand lower than ours: the road is where his wheels are
    road = ground - centre_floor if centre_floor is not None else 0.0
    feet_src = {a: s.p["foot." + a] - anchor for a in "LR"}
    centre = (centre - anchor) * size

    # which foot leads
    lead = "L" if (s.p["foot.L"][ref] - s.p["foot.R"][ref]) @ travel[ref] > 0 else "R"
    sure = moving
    if not moving and stance_hint and lead != stance_hint:
        lead, travel, bq = stance_hint, -travel, qmul(bq, np.broadcast_to([0, 1.0, 0, 0], bq.shape))
    mirror = lead == "R"

    # feet: over the deck they keep their true place on it, off it they shrink with the body
    target, standing = {}, {}
    nose = cast(bq, [0, 0, -1]) * [1, 0, 1]
    nose = unit(gauss(nose, 1.0) + travel * 1e-3)
    for a in "LR":
        loc = cast_inv(bq, feet_src[a] - centre / size) * size
        loc[:, 1] -= sole * size  # sole height above the deck plane
        # beside the board is judged from above, so a deck on its edge under him does not count, nor does a high foot
        d = feet_src[a] * size - centre
        along, across = np.abs(np.sum(d * nose, 1)), np.abs(np.sum(d * np.cross(nose, UP), 1))
        off = smoothstep(np.maximum(across - .14, along - HALF), .02, .2)
        off = np.maximum(off, smoothstep(-loc[:, 1], .03, .075) * (cast(bq, UP)[:, 1] > .8) * (across > .06))
        off = off * (1 - smoothstep(feet_src[a][:, 1] * size, .3, .5))
        upright = cast(bq, UP)
        on_deck = loc.copy()
        tall = ANKLE + on_deck[:, 1]
        near = smoothstep(-on_deck[:, 1], -.2, -.03) * (upright[:, 1] > .3) * (1 - off)
        # a sole well below the grip is on its way down to the road, close beside the board
        near = near * smoothstep(on_deck[:, 1], -.075, -.03)
        # a sole may not sink into the grip
        tall = np.where(near > .5, np.maximum(tall, ANKLE + deck_profile(loc[:, 2]) * (1 - off) - .004), tall)
        base = centre + cast(bq, np.stack([loc[:, 0], loc[:, 1] * 0, loc[:, 2]], 1))
        # the extra ankle height our shoes need goes along the deck when on it, straight up when not
        lean = unit(upright * near[:, None] + UP * (1 - near[:, None]))
        above = cast(bq, np.stack([loc[:, 0] * 0, loc[:, 1], loc[:, 0] * 0], 1))
        riding = base + above + lean * ANKLE + upright * (tall - ANKLE - loc[:, 1])[:, None] * near[:, None]
        walk = feet_src[a] * size
        walk = centre + (walk - centre) * [body, 1, body]
        walk[:, 1] = np.maximum(feet_src[a][:, 1] + road - sole, -.02) * body + ANKLE
        target[a] = riding * (1 - off[:, None]) + walk * off[:, None]
        standing[a] = near

    # rotations: each limb must point where the actor's did, whatever the two rest poses are
    q = np.zeros((n, 17, 4))
    nxt = {5: 6, 6: 7, 8: 9, 9: 10, 11: 12, 12: 13, 14: 15, 15: 16}
    for b, role in enumerate(BONES):
        k = IDENT
        limb = None  # (its direction in the source's rest pose, its direction in ours)
        if b in nxt:
            limb = (s.p0[BONES[nxt[b]]] - s.p0[role], qrot(CANON[b], REST[nxt[b]] - REST[b]))
        elif role.startswith("hand"):
            tip = s.p0.get("finger." + role[-1])
            limb = ((tip if tip is not None else s.p0[role] * 2 - s.p0["forearm." + role[-1]]) - s.p0[role],
                    qrot(CANON[b - 1], REST[b] - REST[b - 1]))
        if limb:
            k = qarc(limb[0], limb[1])
        q[:, b] = qmul(s.q[role], np.broadcast_to(qinv(k), (n, 4)))
    q = continuous(unit(q))

    # a tipped shoe may still poke its toe into the grip: raise it by what is missing
    SOLE = ([0, -ANKLE, -.15], [0, -ANKLE, .05])  # ball of the foot, heel
    under = {}
    for a, b in (("L", 13), ("R", 16)):
        deep = np.zeros(n)
        for point in SOLE:
            loc = cast_inv(bq, target[a] + cast(q[:, b], point) - centre)
            over = (np.abs(loc[:, 0]) < .11) & (np.abs(loc[:, 2]) < HALF)
            deep = np.maximum(deep, (deck_profile(loc[:, 2]) - loc[:, 1]) * over * (loc[:, 1] > -.06))
        target[a] = target[a] + cast(bq, UP) * (np.maximum(gauss(deep, 1.5), 0) * standing[a])[:, None]
        # and how far the lowest of the shoe is off the floor, for telling when it pushes
        under[a] = np.min([(target[a] + cast(q[:, b], point))[:, 1] for point in SOLE], 0)

    # hips: the actor's crouch at our leg length, over the feet as they are now
    mid = (target["L"] + target["R"]) * .5
    mid_src = (feet_src["L"] + feet_src["R"]) * .5
    socket_src = (s.p["thigh.L"] + s.p["thigh.R"]) * .5 - anchor
    socket = mid + (socket_src - mid_src) * body
    hips = socket + cast(q[:, 0], REST[0] - (REST[11] + REST[14]) * .5)
    # our legs are shorter than his: where a foot is out of reach, the hips give way, not the foot
    give = np.zeros((n, 3))
    for _ in range(8):
        for a, t in (("L", 11), ("R", 14)):
            to = target[a] - (hips + give + cast(q[:, 0], REST[t] - REST[0]))
            far = np.linalg.norm(to, axis=1)
            give += to / far[:, None] * np.maximum(far - .99 * ours, 0)[:, None] * .7
    hips = hips + unit(give) * np.maximum(gauss(np.linalg.norm(give, axis=1), 2), np.linalg.norm(give, axis=1))[:, None]

    # travel frame: along the way the board goes, straight through the air like the game's body does
    soles = {}
    for a in "LR":
        loc = cast_inv(bq, target[a] - centre)
        loc[:, 1] -= ANKLE
        soles[a] = loc
    facing = cast(q[:, 0], [0, 0, -1])
    hip_yaw = np.degrees(np.unwrap(np.arctan2(-facing[:, 0], -facing[:, 2])))
    yaw = np.unwrap(np.arctan2(-travel[:, 0], -travel[:, 2]))
    back = qaxis(np.tile(UP, (n, 1)), -yaw)
    hip_yaw = hip_yaw - np.degrees(yaw)
    bq_t = qmul(back, bq)
    heights = under
    if mirror:
        flip_x = np.array([-1.0, 1, 1])
        swap = lambda x: x * np.array([1.0, -1, -1, 1])
        soles = {"L": soles["R"] * flip_x, "R": soles["L"] * flip_x}
        heights = {"L": heights["R"], "R": heights["L"]}
        seen_q, hip_yaw = swap(bq_t), -hip_yaw
    else:
        seen_q = bq_t
    events, count, lift, touch, airs = detect(centre, continuous(seen_q[:, None])[:, 0], soles, heights, hip_yaw,
                                            bool(re.search("grind|slide|50 ?50|stall|rail", plain(name))))

    on = touch["L"] | touch["R"]
    for a, b in airs:
        on[a:b] = True
    away = gauss((~on).astype(float), 6)[:, None]
    path = centre * [1, 0, 1]
    for a, b in airs:
        i, j = max(a - 6, 0), min(b + 3, n - 1)
        path[i:j + 1] = path[i] + (path[j] - path[i]) * np.linspace(0, 1, j - i + 1)[:, None]
    path = path * (1 - away) + mid * [1, 0, 1] * away
    path = gauss(path, 5) if n > 40 else path
    # smoothing drags the ends of a moving path inward: carry them on in a straight line instead
    if moving and n > 40:
        for part, inner in ((slice(0, 15), 15), (slice(n - 15, n), n - 16)):
            v = (path[inner + 5] - path[inner - 5]) / 10.0
            path[part] = path[inner] + (np.arange(n)[part] - inner)[:, None] * v
    origin = path + np.outer(lift, UP)

    # legs reach the feet (thigh and shin only: sole angle stays the actor's)
    ik = [q.copy(), hips - REST[0]]
    for f in range(n):
        two_bone(ik[0], ik[1], f, 0, target["L"][f], 1.0)
        two_bone(ik[0], ik[1], f, 1, target["R"][f], 1.0)
    q = ik[0]
    reach = fk(q, hips - REST[0])
    short = np.maximum(np.linalg.norm(reach[:, 13] - target["L"], axis=1), np.linalg.norm(reach[:, 16] - target["R"], axis=1))
    if short.max() > .03:
        s.notes.append("a leg falls %.0f cm short of its foot at worst, at %.2f s" % (short.max() * 100, short.argmax() / FPS))

    # into the travel frame
    q = qmul(np.broadcast_to(back[:, None], q.shape), q)
    hips = qrot(back, hips - origin) - REST[0]
    at = qrot(back, centre - origin)
    root = qrot(back, np.gradient(path, axis=0) * FPS)
    bq = bq_t
    if mirror:
        q = q[:, MIRROR] * np.array([1.0, -1, -1, 1])
        hips, at, root = (x * [-1, 1, 1] for x in (hips, at, root))
        bq = bq * np.array([1.0, -1, -1, 1])
    q, bq = continuous(q), continuous(bq[:, None])[:, 0]
    contact = np.stack([gauss(touch[a].astype(float), 1.0) for a in "LR"], 1)

    hit, entry, _ = pack_entry(name)
    word = re.search(r"fakie|nollie|switch|half.?cab", name.lower())
    info = {
        "name": name, "pack": hit or "", "trick": entry[1] if entry else "", "length": round((n - 1) / FPS, 4),
        "fps": FPS, "loop": False, "events": events, "stance": "regular",
        "approach": word.group(0) if word else "", "source_lead": lead, "mirrored": bool(mirror), "moving": bool(sure),
        "speed": round(speed * size, 2), "flip": count["flip"], "shove": count["shove"], "body": count["body"],
        "air": round(sum(b - a for a, b in airs) / FPS, 3), "scale": [round(body, 3), round(size, 3)],
        "notes": s.notes,
    }
    flat = np.concatenate([q.reshape(n, 68), hips, root], 1)
    extra = np.concatenate([at, bq, lift[:, None], contact], 1)
    if not np.isfinite(flat).all() or not np.isfinite(extra).all():
        raise Problem("the result holds invalid numbers; the source has broken frames")
    return info, flat.astype("<f4"), extra.astype("<f4")


# ------------------------------------------------------------------ preview
def sheet(info, flat, extra, path):
    """Ten poses of a clip with its board, seen from the front quarter, and a time line of the events."""
    from PIL import Image, ImageDraw
    n = len(flat)
    q, hips = flat[:, :68].reshape(n, 17, 4).astype(float), flat[:, 68:71].astype(float)
    at, bq, lift = extra[:, :3].astype(float), extra[:, 3:7].astype(float), extra[:, 7].astype(float)
    body = fk(q, hips)
    ev = info["events"]
    first, last = 0.0, info["length"]
    ends = [v for k, v in ev.items() if re.match("pop|land|manual|plant|lift", k)]
    if ends:
        first, last = max(first, min(ends) - .35), min(last, max(ends) + .35)
    times = np.linspace(first, last, 10)
    if "pop" in ev and "land" in ev and ev["land"] - ev["pop"] < 1.0:
        air = np.linspace(ev["pop"], ev["land"], 7)
        times = np.concatenate([[max(ev["pop"] - .3, 0), max(ev["pop"] - .1, 0)], air, [min(ev["land"] + .2, info["length"])]])
    marks = [k for k in ("pop", "peak", "catch", "land") if k in ev]
    for k in marks:  # show the moments that matter exactly
        times[np.argmin(np.abs(times - ev[k]))] = ev[k]
    cell, tall, scale = 190, 330, 118.0
    img = Image.new("RGB", (cell * 10, tall + 64), (18, 20, 28))
    d = ImageDraw.Draw(img)
    depth = np.array([.88, 0, -.47])  # toward the camera: on the toe side, a little ahead
    side = np.cross(UP, depth)

    def flatten(p, col):
        p = np.asarray(p)
        return (col * cell + cell / 2 + p @ side * scale, tall - 34 - (p[1] - (p @ depth) * .22) * scale)

    shape = np.array([[-.1, 0, -.27], [-.06, .045, -.4], [.06, .045, -.4], [.1, 0, -.27], [.1, 0, .27], [.06, .045, .4],
                      [-.06, .045, .4], [-.1, 0, .27]])
    for c, t in enumerate(sorted(times)):
        f = min(int(round(t * FPS)), n - 1)
        up = np.array([0, lift[f], 0])
        d.line([flatten([0, 0, -.6], c), flatten([0, 0, .6], c)], fill=(70, 74, 90), width=1)
        deck = [flatten(at[f] + up + qrot(bq[f], p), c) for p in shape]
        grip = qrot(bq[f], UP) @ (depth + UP * .22) > 0
        d.polygon(deck, fill=(70, 78, 96) if grip else (214, 120, 40), outline=(230, 230, 230))
        d.line([deck[1], deck[2]], fill=(90, 230, 140), width=4)  # nose
        p = body[f] + up
        for j, par in enumerate(PARENT):
            if par >= 0:
                tone = (90, 180, 255) if j in (5, 6, 7, 11, 12, 13) else (255, 110, 160) if j >= 8 else (232, 232, 232)
                d.line([flatten(p[par], c), flatten(p[j], c)], fill=tone, width=4)
        for b in (13, 16):
            for toe in ([0, -ANKLE, -.17], [0, -ANKLE, .06]):
                d.line([flatten(p[b], c), flatten(p[b] + qrot(q[f, b], np.array(toe)), c)], fill=(150, 150, 165), width=2)
        x, y = flatten(p[4], c)
        d.ellipse([x - 9, y - 20, x + 9, y - 1], outline=(255, 255, 255), width=2)
        near = [k for k, v in ev.items() if abs(v - t) < .009]
        d.text((c * cell + 6, 5), "%.2fs %s" % (t, " ".join(near)), fill=(255, 220, 120) if near else (150, 155, 170))
    left, right = 20, cell * 10 - 20
    d.line([left, tall + 30, right, tall + 30], fill=(90, 95, 110), width=2)
    row = 0
    for k, v in sorted(ev.items(), key=lambda kv: kv[1]):
        x = left + (right - left) * v / max(info["length"], .01)
        d.line([x, tall + 22, x, tall + 38], fill=(255, 220, 120), width=2)
        d.text((min(x + 3, right - 90), tall + (8 if row % 2 else 40)), "%s %.3f" % (k, v), fill=(200, 205, 215))
        row += 1
    d.text((left, tall - 14), "%s   flip %+g  shove %+g  body %+g   %s%s   %.1f m/s   blue = left, orange = underside, "
           "green = nose" % (info["name"], info["flip"], info["shove"], info["body"], "mirrored to " if info["mirrored"]
                             else "", info["stance"], info["speed"]), fill=(150, 155, 170))
    img.save(path)


# ------------------------------------------------------------------ writing
PACKER = """extends SceneTree
func _init() -> void:
	var dir := OS.get_cmdline_user_args()[0]
	var out := OS.get_cmdline_user_args()[1]
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".body"):
			continue
		var res := Resource.new()
		res.set_meta("data", FileAccess.get_file_as_bytes(dir.path_join(file)).to_float32_array())
		res.set_meta("board", FileAccess.get_file_as_bytes(dir.path_join(file.get_basename() + ".board")).to_float32_array())
		var err := ResourceSaver.save(res, out.path_join(file.get_basename() + ".res"), ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			push_error("save failed " + file)
			quit(1)
			return
	quit()
"""
# Nothing that comes out of a purchased pack is committed by accident. Delete the first two rules to publish clips.
IGNORE = "*.res\nindex.json\n*.fbx\n*.bvh\n*.iMotion*\n*.npz\n*.png\n"


def write(clips, out):
    os.makedirs(out, exist_ok=True)
    guard = os.path.join(out, ".gitignore")
    if os.path.abspath(out).startswith(REPO + os.sep) and not os.path.exists(guard):
        with open(guard, "w") as f:
            f.write(IGNORE)
    index_path = os.path.join(out, "index.json")
    index = {}
    if os.path.exists(index_path):
        with open(index_path) as f:
            index = json.load(f)
    with tempfile.TemporaryDirectory() as tmp:
        for cid, (info, flat, extra) in clips.items():
            flat.tofile(os.path.join(tmp, cid + ".body"))
            extra.tofile(os.path.join(tmp, cid + ".board"))
            index[cid] = info
        script = os.path.join(tmp, "pack.gd")
        with open(script, "w") as f:
            f.write(PACKER)
        run = subprocess.run(["godot", "--headless", "--path", GAME, "--script", script, "--", tmp, os.path.abspath(out)],
                             capture_output=True, text=True)
        lost = [c for c in clips if not os.path.exists(os.path.join(out, c + ".res"))]
        if run.returncode or lost:
            raise Problem("godot did not write %s\n%s" % (", ".join(lost), (run.stdout + run.stderr)[-1500:]))
    with open(index_path, "w") as f:
        json.dump(index, f, indent=1)


# These also get a seamless "<id>_loop" twin: allowed length in seconds.
LOOPS = {"push": (.7, 2.6), "cruise": (1.6, 6.0), "stand": (4.0, 9.0), "manual": (1.2, 4.0), "nose_manual": (.8, 4.0)}
FADE = 9


def loop_of(cid, clip):
    """The stretch that ends most like it began, with its tail eased into what came before its head."""
    info, flat, extra = clip
    n, ev = len(flat), info["events"]
    lo, hi = (int(x * FPS) for x in LOOPS[cid])
    first, last = FADE, n - 1
    if "manual_on" in ev:
        first, last = int(ev["manual_on"] * FPS) + 12 + FADE, int(ev["manual_off"] * FPS) - 12
    strokes = [(ev[k] * FPS, ev[k.replace("plant", "lift")] * FPS) for k in ev if k.startswith("plant_r")]
    weight = np.repeat([2, 1, 1, .5, .5, 1, .7, .2, 1, .7, .2, 2, 1.5, .5, 2, 1.5, .5], 4)
    pose = np.concatenate([flat[:, :68] * weight, flat[:, 68:71] * 4, extra[:, :3] * 4, extra[:, 3:7] * 3], 1)
    track = np.concatenate([pose, np.gradient(pose, axis=0) * 6], 1)
    best = None
    for s in range(first, last - lo):
        ends = np.arange(s + lo, min(s + hi, last) + 1)
        if cid == "push":  # starts with the foot in the air, then one whole stroke or more, down and up again
            if any(d - 6 < s < u + 3 for d, u in strokes):
                continue
            whole_ones = [(d, u) for d, u in strokes if d >= s + 6]
            ends = ends[[bool(whole_ones) and e > whole_ones[0][1] + 3 and not any(d - 3 < e < u + 3 for d, u in strokes)
                         for e in ends]]
        if len(ends):
            cost = np.linalg.norm(track[ends] - track[s], axis=1)
            k = int(np.argmin(cost))
            if best is None or cost[k] < best[0]:
                best = (float(cost[k]), s, int(ends[k]))
    if best is None:
        return None
    cost, s, e = best
    out = []
    for x, quats in ((flat, range(0, 68, 4)), (extra, (3,))):
        y = x[s:e].astype(float)
        w = smoothstep(np.arange(1, FADE + 1) / FADE, 0, 1)[:, None]
        before = x[s - FADE:s].astype(float)
        for q in quats:  # nearest signs first: a blend of q and -q goes the long way round
            c = slice(q, q + 4)
            before[:, c] *= np.where(np.sum(before[:, c] * y[-FADE:, c], 1, keepdims=True) < 0, -1, 1)
        y[-FADE:] = y[-FADE:] * (1 - w) + before * w
        for q in quats:
            y[:, q:q + 4] = unit(y[:, q:q + 4])
        out.append(y.astype("<f4"))
    n = e - s
    events = {}
    for k, v in ev.items():
        if s <= v * FPS < e and not k.startswith("manual"):
            base = re.sub(r"\d$", "", k)
            events[base if base not in events else k] = round(v - s / FPS, 4)
    looped = dict(info, name=info["name"] + " (loop)", loop=True, length=round(n / FPS, 4), events=events,
                  cycle=[round(s / FPS, 3), round(e / FPS, 3)], seam=round(cost, 2))
    return looped, out[0], out[1]


def slug(name):
    _, entry, exact = pack_entry(name)
    return entry[0] if exact else re.sub(r"[^a-z0-9]+", "_", (plain(name) or name).lower()).strip("_")


def source(raw, board, riders):
    """A take, with the bind pose borrowed from another file of the same character if it has none of its own."""
    try:
        return Source(raw, board)
    except RestProblem as err:
        for path, other in riders.items():
            if other is raw:
                continue
            try:
                Source(other, None)
                s = Source(raw, board, other)
            except Problem:
                continue
            s.notes.append("no bind pose of its own: used the one in " + os.path.basename(path))
            return s
        raise err


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder", nargs="?")
    ap.add_argument("--only", default="")
    ap.add_argument("--out", default=OUT)
    ap.add_argument("--sheets", default=SHEETS)
    ap.add_argument("--dry", action="store_true")
    ap.add_argument("--map", action="store_true")
    a = ap.parse_args()
    if a.map:
        for name, (cid, trick, use) in PACK.items():
            print("%-24s %-14s %-13s %s" % (name, cid, trick or "-", use))
        return 0
    if not a.folder:
        ap.error("give the folder of exported files")
    folder = os.path.realpath(a.folder)
    if not os.path.exists(folder):
        raise Problem("no such folder or zip: " + folder)
    if (folder + os.sep).startswith(REPO + os.sep):
        raise Problem("%s is inside the public repo. Move the raw files outside it, for example ~/skate-pack" % folder)
    with tempfile.TemporaryDirectory() as tmp:
        takes, riders = find(folder, tmp)
    takes = [t for t in takes if a.only.lower() in t[0].lower()]
    done, failed, later = {}, [], []
    leads = []
    for name, raw, board in takes:
        try:
            result = retarget(source(raw, board, riders), name)
            if not result[0]["moving"]:
                later.append((name, raw, board))
            elif not result[0]["approach"]:
                leads.append(result[0]["source_lead"])
            done[slug(name)] = result
        except Problem as err:
            failed.append((name, err))
    # a take that goes nowhere cannot say which foot leads: use the one the rest of the pack leads with
    usual = max(set(leads), key=leads.count) if leads else None
    for name, raw, board in later:
        if usual:
            done[slug(name)] = retarget(source(raw, board, riders), name, usual)
    if len(done) + len(failed) < len(takes):
        print("note: two files share a clip name; the later one won")
    for cid in [c for c in done if c in LOOPS]:
        looped = loop_of(cid, done[cid])
        if looped:
            done[cid + "_loop"] = looped
        else:
            done[cid][0]["notes"].append("no stretch of it loops")
    if done:
        if not a.dry:
            write(done, a.out)
        os.makedirs(a.sheets, exist_ok=True)
        for cid, (info, flat, extra) in done.items():
            sheet(info, flat, extra, os.path.join(a.sheets, cid + ".png"))
            print("%-16s %5.2fs flip %+g shove %+g body %+g  %s%s" % (
                cid, info["length"], info["flip"], info["shove"], info["body"],
                " ".join("%s=%.3f" % kv for kv in info["events"].items()),
                "".join("\n                 note: " + x for x in info["notes"])))
        print("%d clips%s, sheets in %s" % (len(done), " (dry run)" if a.dry else " in " + a.out, a.sheets))
    lost = [p for p in PACK if p not in {info["pack"] for info, _, _ in done.values()}]
    if not a.only and len(lost) < len(PACK) // 2 and lost:
        print("not found from the pack: " + ", ".join(lost))
    for name, err in failed:
        print("FAILED %s: %s" % (name, err))
    if usual is None and later:
        print("note: only standing takes here, so the leading foot is a guess")
    return 1 if failed else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Problem as err:
        sys.exit("skate_import: %s" % err)
