"""Blender side of skate_import.py. Not run by hand:

  blender -b --factory-startup -P skate_blender.py -- read JOBS.json      FBX -> .npz of world transforms
  blender -b --factory-startup -P skate_blender.py -- fixture OUT_DIR     synthetic takes with known truth

read: JOBS is [[fbx, npz], ...]. Each .npz holds every bone and object that could be a rider or a board:
names, parents, rest and per-frame world rotation (x, y, z, w) and position, box (local mesh size) and rate."""
import json
import os
import re
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

BOARD = re.compile(r"(skate|long)?(board|deck)", re.I)
NOT_BOARD = re.compile(r"key_?board|dash_?board|board_?(ik|ctrl)", re.I)


def is_board(name):
    return bool(BOARD.search(name)) and not NOT_BOARD.search(name)


def split(m):
    """World matrix -> rotation as x, y, z, w and position; scale is dropped."""
    q = m.to_quaternion()
    return [q.x, q.y, q.z, q.w], list(m.translation)


# ------------------------------------------------------------------ reading
def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    try:
        bpy.ops.wm.fbx_import(filepath=path, use_anim=True, ignore_leaf_bones=False, import_subdivision=False)
    except Exception as err:  # ASCII or very old files: the older importer may still take them
        print("fbx_import failed (%s), trying the older importer" % err)
        bpy.ops.import_scene.fbx(filepath=path)


def mesh_box(obj):
    """Size of a mesh along its own axes, in world units."""
    co = np.empty(len(obj.data.vertices) * 3, np.float32)
    obj.data.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3) * np.array(obj.matrix_world.to_scale())
    return co.min(0), co.max(0)


def box_from(obj, frame):
    """Box of a mesh seen from another node's rest frame."""
    co = np.empty(len(obj.data.vertices) * 3, np.float32)
    obj.data.vertices.foreach_get("co", co)
    m = np.array(frame.inverted() @ obj.matrix_world)
    loc, rot, scale = frame.decompose()
    co = (co.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3]) * np.array(scale)
    return co.min(0), co.max(0)


def main_bone(mesh, arm):
    """The bone that carries a skinned board: nearest the root among those with any real weight."""
    total = {}
    for v in mesh.data.vertices:
        for g in v.groups:
            total[g.group] = total.get(g.group, 0.0) + g.weight
    names = [mesh.vertex_groups[g].name for g, w in total.items() if w > 0.05 * sum(total.values())]
    names = [n for n in names if n in arm.data.bones]
    return min(names, key=lambda n: len(arm.data.bones[n].parent_recursive)) if names else None


def read(path, out):
    load(path)
    scene = bpy.context.scene
    objs = list(scene.objects)
    nodes = []  # (name, object, bone or None, parent index, box)
    arms = [o for o in objs if o.type == "ARMATURE"]
    boxes = {}
    for o in objs:
        if o.type != "MESH" or not len(o.data.vertices):
            continue
        arm = next((m.object for m in o.modifiers if m.type == "ARMATURE" and m.object), None)
        named = is_board(o.name) or is_board(o.data.name) or (arm is not None and is_board(arm.name))
        if arm is None:
            boxes[o.name] = (mesh_box(o), named)
        elif named:
            bone = main_bone(o, arm)
            if bone:
                boxes[(arm.name, bone)] = (box_from(o, arm.matrix_world @ arm.data.bones[bone].matrix_local), True)
    for arm in arms:
        base = {}
        for b in arm.data.bones:  # parents come first in this collection
            hit = boxes.get((arm.name, b.name))
            base[b.name] = len(nodes)
            nodes.append((b.name, arm, b.name, base[b.parent.name] if b.parent else -1,
                          hit[0] if hit else None, bool(hit) or is_board(b.name)))
    for o in objs:
        if o.type == "ARMATURE" or (o.type == "MESH" and o.name not in boxes) or o.type in ("CAMERA", "LIGHT"):
            continue
        box, named = boxes.get(o.name, (None, is_board(o.name)))
        if o.type == "EMPTY" and not named:
            continue
        # a bare mesh with no telling name is offered as a candidate: the caller checks its proportions
        nodes.append((o.name, o, None, -1, box, named))
    if not nodes:
        raise SystemExit("nothing to read in " + path)

    # the skin and its shapes only slow the frame loop down
    for o in objs:
        if o.type == "MESH" and o.name not in boxes:
            bpy.data.objects.remove(o)
    actions = {o.animation_data.action for o in scene.objects if o.animation_data and o.animation_data.action}
    if actions:
        first = min(a.frame_range[0] for a in actions)
        last = max(a.frame_range[1] for a in actions)
    else:
        first, last = scene.frame_start, scene.frame_start
    first, last = int(np.floor(first + 1e-3)), int(np.ceil(last - 1e-3))
    scene.frame_set(first)
    bpy.context.view_layer.update()
    rest = [split(o.matrix_world @ o.data.bones[b].matrix_local if b else o.matrix_world) for _, o, b, *_ in nodes]
    n = last - first + 1
    rot = np.zeros((n, len(nodes), 4))
    pos = np.zeros((n, len(nodes), 3))
    for f in range(n):
        scene.frame_set(first + f)
        for i, (_, o, b, *_rest) in enumerate(nodes):
            rot[f, i], pos[f, i] = split(o.matrix_world @ o.pose.bones[b].matrix if b else o.matrix_world)
    nan = np.full((2, 3), np.nan)
    np.savez(out, names=np.array([x[0] for x in nodes]), owner=np.array([x[1].name for x in nodes]),
             parents=np.array([x[3] for x in nodes]), board=np.array([x[5] for x in nodes]),
             box=np.array([nan if x[4] is None else np.array(x[4]) for x in nodes]),
             rest_rot=np.array([r[0] for r in rest]), rest_pos=np.array([r[1] for r in rest]),
             rot=rot, pos=pos, rate=scene.render.fps / scene.render.fps_base,
             takes=len({a.name.split("|")[-2] if "|" in a.name else a.name for a in bpy.data.actions}))
    print("READ", os.path.basename(path), n, "frames", len(nodes), "nodes")


# ------------------------------------------------------------------ synthetic takes
# Everything below is written in the game's axes (x right, y up, -z forward), metres.
TO_BLENDER = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))
CC = {  # name: (parent, rest position of a 1.86 m Character Creator body in T pose)
    "CC_Base_BoneRoot": (None, (0, 0, 0)),
    "CC_Base_Hip": ("CC_Base_BoneRoot", (0, 1.02, .01)),
    "CC_Base_Pelvis": ("CC_Base_Hip", (0, 1.02, .01)),
    "CC_Base_L_Thigh": ("CC_Base_Pelvis", (-.10, .96, .01)),
    "CC_Base_L_ThighTwist01": ("CC_Base_L_Thigh", (-.10, .75, .01)),
    "CC_Base_L_Calf": ("CC_Base_L_Thigh", (-.105, .53, 0)),
    "CC_Base_L_Foot": ("CC_Base_L_Calf", (-.11, .10, .03)),
    "CC_Base_L_ToeBase": ("CC_Base_L_Foot", (-.12, .02, -.10)),
    "CC_Base_Waist": ("CC_Base_Hip", (0, 1.09, .01)),
    "CC_Base_Spine01": ("CC_Base_Waist", (0, 1.19, .02)),
    "CC_Base_Spine02": ("CC_Base_Spine01", (0, 1.33, .03)),
    "CC_Base_NeckTwist01": ("CC_Base_Spine02", (0, 1.57, .02)),
    "CC_Base_NeckTwist02": ("CC_Base_NeckTwist01", (0, 1.62, .01)),
    "CC_Base_Head": ("CC_Base_NeckTwist02", (0, 1.67, 0)),
    "CC_Base_L_Clavicle": ("CC_Base_Spine02", (-.04, 1.52, .02)),
    "CC_Base_L_Upperarm": ("CC_Base_L_Clavicle", (-.18, 1.53, .03)),
    "CC_Base_L_UpperarmTwist01": ("CC_Base_L_Upperarm", (-.30, 1.53, .03)),
    "CC_Base_L_Forearm": ("CC_Base_L_Upperarm", (-.46, 1.53, .035)),
    "CC_Base_L_ForearmTwist01": ("CC_Base_L_Forearm", (-.58, 1.53, .03)),
    "CC_Base_L_Hand": ("CC_Base_L_Forearm", (-.71, 1.53, .02)),
    "CC_Base_L_Mid1": ("CC_Base_L_Hand", (-.80, 1.53, .015)),
}
for _n, (_p, _at) in list(CC.items()):
    if "_L_" in _n:
        CC[_n.replace("_L_", "_R_")] = (_p.replace("_L_", "_R_"), (-_at[0], _at[1], _at[2]))

UE = {"CC_Base_BoneRoot": "root", "CC_Base_Hip": None, "CC_Base_Pelvis": "pelvis", "CC_Base_Waist": "spine_01",
      "CC_Base_Spine01": "spine_02", "CC_Base_Spine02": "spine_03", "CC_Base_NeckTwist01": "neck_01",
      "CC_Base_NeckTwist02": None, "CC_Base_Head": "head", "Thigh": "thigh", "ThighTwist01": None, "Calf": "calf",
      "Foot": "foot", "ToeBase": "ball", "Clavicle": "clavicle", "Upperarm": "upperarm", "UpperarmTwist01": None,
      "Forearm": "lowerarm", "ForearmTwist01": None, "Hand": "hand", "Mid1": "middle_01"}
MIXAMO = {"CC_Base_BoneRoot": None, "CC_Base_Hip": None, "CC_Base_Pelvis": "Hips", "CC_Base_Waist": "Spine",
          "CC_Base_Spine01": "Spine1", "CC_Base_Spine02": "Spine2", "CC_Base_NeckTwist01": "Neck",
          "CC_Base_NeckTwist02": None, "CC_Base_Head": "Head", "Thigh": "UpLeg", "ThighTwist01": None, "Calf": "Leg",
          "Foot": "Foot", "ToeBase": "ToeBase", "Clavicle": "Shoulder", "Upperarm": "Arm", "UpperarmTwist01": None,
          "Forearm": "ForeArm", "ForearmTwist01": None, "Hand": "Hand", "Mid1": "HandMiddle1"}
STAND = 0.10  # this body's ankle height when the sole is flat
DECK, HALF, WHEEL, TRUCK = 0.108, 0.40, 0.028, 0.2
G = 9.81
RATE = 60


def rename(style):
    out = {}
    for n in CC:
        side = "L" if "_L_" in n else "R" if "_R_" in n else ""
        key = re.sub(r"^CC_Base_[LR]_", "", n) if side else n
        if style == "ue":
            to = UE[key]
            out[n] = to and (to + "_" + side.lower() if side else to)
        elif style == "mixamo":
            to = MIXAMO[key]
            out[n] = to and "mixamorig:" + ({"L": "Left", "R": "Right", "": ""}[side]) + to
        elif style == "broken":
            out[n] = {"CC_Base_L_Calf": "Bone_17", "CC_Base_R_Forearm": "Bone_31"}.get(n, n)
        else:
            out[n] = n
    return out


def sm(t, a, b):
    k = min(max((t - a) / (b - a), 0.0), 1.0)
    return k * k * (3 - 2 * k)


def win(t, a, b, c, d):
    return sm(t, a, b) * (1 - sm(t, c, d))


def R(axis, deg):
    return Quaternion(Vector(axis), np.radians(deg))


def basis(y, z_hint):
    """Rotation whose y column is y and whose z column leans toward z_hint."""
    y = y.normalized()
    x = y.cross(z_hint).normalized()
    return Matrix((x, y, x.cross(y))).transposed().to_quaternion()


TRICKS = {
    # flip and shove are turns about the nose (-z) and up axes for a regular rider: a kickflip drops the heel edge
    "kickflip": dict(flip=-1, shove=0),
    "tre_flip": dict(flip=-1, shove=-1, air=0.62),
    "pop_shove_it": dict(flip=0, shove=-.5),
    "ollie": dict(flip=0, shove=0, stick=True),
    "backside_180": dict(flip=0, shove=0, stick=True, body=-180),
    "boardslide": dict(flip=0, shove=0, stick=True, rail=.34),
    "push": dict(push=True),
}


def motion(kind, heading=37.0, speed=3.2, mirror=False):
    """Frames of (board centre, board rotation, hips position, {bone: world delta}) and the truth about them."""
    p = dict(flip=0, shove=0, air=0.55, stick=False, body=0, rail=0, push=False)
    p.update(TRICKS[kind])
    pop, T = 0.8, p["air"]
    land = pop + T
    f0, f1 = pop + .07, pop + T * .72
    end = 2.2
    pivot = Vector((0, WHEEL, TRUCK))
    deck0 = Vector((0, DECK, 0))
    lean = 38.6  # degrees at which the tail reaches the ground
    up_deck = pivot + R((1, 0, 0), lean) @ (deck0 - pivot)
    level = p["rail"]
    slide = 0.5
    v = ((DECK + level - up_deck.y) + .5 * G * T * T) / T
    T2 = 0.32  # off the rail
    v2 = (-level + .5 * G * T2 * T2) / T2
    peak = pop + v / G
    truth = dict(pop=pop, land=land, peak=peak, flip_start=f0, flip_end=f1, catch=f1 + .02)
    if p["stick"] or p["push"]:
        truth = dict(pop=pop, peak=peak, land=land) if p["stick"] else {}
    if level:
        truth = dict(pop=pop, peak=peak, lock=land, release=land + slide, land=land + slide + T2)
    frames, foot_gap = [], []
    n = int(end * RATE) + 1
    head = R((0, 1, 0), heading)
    for i in range(n):
        t = i / RATE
        at, tilt = deck0.copy(), Quaternion()
        if not p["push"]:
            pitch = lean * sm(t, pop - .1, pop) * (1 - sm(t, pop, pop + .16))
            tilt = R((1, 0, 0), pitch)
            if t < pop:
                at = pivot + tilt @ (deck0 - pivot)
            elif t < land:
                a = t - pop
                at = Vector((0, up_deck.y + v * a - .5 * G * a * a, up_deck.z * (1 - sm(t, pop, land))))
            elif level and t < land + slide:
                at = Vector((0, DECK + level, 0))
            elif level and t < land + slide + T2:
                a = t - land - slide
                at = Vector((0, DECK + level + v2 * a - .5 * G * a * a, 0))
        spin = sm(t, f0, f1)
        yaw = 360 * p["shove"] * spin + p["body"] * sm(t, pop - .02, land)
        if level:
            yaw += 90 * (sm(t, pop, land) - sm(t, land + slide, land + slide + T2))
        turn = R((0, 1, 0), yaw) @ tilt
        board = turn @ R((0, 0, -1), 360 * p["flip"] * spin)
        ride = Vector((0, 0, -speed * t))

        # the rider: sideways stance, crouch, spring, tuck, absorb
        crouch = .20 * win(t, .3, .62, .72, .84) + .22 * win(t, land - .06, land + .1, land + .15, land + .5) \
            + .16 * win(t, pop + .1, pop + T * .5, pop + T * .6, land)
        body = R((0, 1, 0), -58 + p["body"] * sm(t, pop - .06, land + .04))
        if level:
            body = R((0, 1, 0), 60 * (sm(t, pop, land) - sm(t, land + slide, land + slide + T2))) @ body
        off = 0.0 if p["stick"] or p["push"] else win(t, pop + .05, pop + .13, f1 - .04, f1 + .02)
        ankles = {}
        gap = {}
        for side, z, x in (("L", -.21, -.01), ("R", .27, .0)):
            local = Vector((x, STAND, z))
            foot = body @ R((0, 1, 0), -18)
            if p["push"] and side == "R":
                # one stroke: down beside the board, back along the road, up again
                out = win(t, .5, .62, 1.0, 1.12)
                down = win(t, .58, .7, .92, 1.02)
                spot = Vector((.24, STAND + .07, -.22 + speed * min(max(t - .7, 0), .22) + .0))
                goal = deck0 + local
                goal = goal.lerp(spot, out)
                goal.y = goal.y + (STAND - goal.y) * down
                foot = R((0, 1, 0), -10).slerp(foot, 1 - out)
                world = goal
            else:
                # lifted clear while the board turns, the front one kicked off the heel edge
                kick = Vector((-.16 if side == "L" else .03, .17 if side == "L" else .13, -.05)) * off
                hold = tilt if p["flip"] or p["shove"] else turn
                world = at + hold @ local + kick
                foot = tilt @ foot
            ankles[side] = (world, foot)
            gap[side] = (world - at).length
        mid = (ankles["L"][0] + ankles["R"][0]) * .5
        base = at.y + STAND if not p["push"] else DECK + STAND
        hips = Vector((mid.x - .04, base + .81 - crouch - (.1 if p["push"] else 0) * win(t, .5, .7, .95, 1.1), mid.z * .6 + (at.z * .4)))
        if p["push"]:
            hips.x, hips.z = .02, -.04
        D = {"CC_Base_Hip": body @ R((1, 0, 0), -8), "CC_Base_BoneRoot": Quaternion()}
        D["CC_Base_Pelvis"] = D["CC_Base_Hip"]
        bend = -14 - 90 * crouch
        D["CC_Base_Waist"] = body @ R((1, 0, 0), bend * .5)
        D["CC_Base_Spine01"] = body @ R((0, 1, 0), 10) @ R((1, 0, 0), bend * .8)
        D["CC_Base_Spine02"] = body @ R((0, 1, 0), 18) @ R((1, 0, 0), bend)
        D["CC_Base_NeckTwist01"] = D["CC_Base_NeckTwist02"] = body @ R((0, 1, 0), 34) @ R((1, 0, 0), bend * .4)
        D["CC_Base_Head"] = body @ R((0, 1, 0), 48)
        swing = win(t, pop - .05, pop + .15, pop + T * .6, land + .1)
        for side, sx in (("L", -1), ("R", 1)):
            chest = D["CC_Base_Spine02"]
            D["CC_Base_%s_Clavicle" % side] = chest
            upper = chest @ R((0, 0, 1), sx * (-62 + 50 * swing)) @ R((0, 1, 0), sx * 12)
            fore = upper @ R((0, 1, 0), sx * (24 + 20 * swing))
            for b in ("Upperarm", "UpperarmTwist01"):
                D["CC_Base_%s_%s" % (side, b)] = upper
            for b in ("Forearm", "ForearmTwist01", "Hand", "Mid1"):
                D["CC_Base_%s_%s" % (side, b)] = fore
            # legs by IK, knee pointing where the toes do
            rest = {b: Vector(CC["CC_Base_%s_%s" % (side, b)][1]) for b in ("Thigh", "Calf", "Foot")}
            hip = hips + D["CC_Base_Pelvis"] @ (rest["Thigh"] - Vector(CC["CC_Base_Hip"][1]))
            goal, foot = ankles[side]
            l1, l2 = (rest["Calf"] - rest["Thigh"]).length, (rest["Foot"] - rest["Calf"]).length
            d = goal - hip
            r = min(max(d.length, .2), (l1 + l2) * .999)
            goal = hip + d.normalized() * r
            ankles[side] = (goal, foot)
            along = (r * r + l1 * l1 - l2 * l2) / (2 * r)
            fwd = foot @ Vector((0, 0, -1))
            u = d.normalized()
            fwd = (fwd - u * fwd.dot(u)).normalized()
            knee = hip + u * along + fwd * np.sqrt(max(l1 * l1 - along * along, 0))
            for b, a, c, x0, x1 in (("Thigh", hip, knee, "Thigh", "Calf"), ("Calf", knee, goal, "Calf", "Foot")):
                q = basis(c - a, fwd) @ basis(rest[x1] - rest[x0], Vector((0, 0, -1))).inverted()
                D["CC_Base_%s_%s" % (side, b)] = q
            D["CC_Base_%s_ThighTwist01" % side] = D["CC_Base_%s_Thigh" % side]
            D["CC_Base_%s_Foot" % side] = D["CC_Base_%s_ToeBase" % side] = foot
        frames.append([ride + at, board, ride + hips, D, {s: ride + a[0] for s, a in ankles.items()}, ride.copy()])
    if mirror:
        def mq(q):
            return Quaternion((q.w, q.x, -q.y, -q.z))

        def mv(x):
            return Vector((-x.x, x.y, x.z))

        def swap(n):
            return n.replace("_L_", "_*_").replace("_R_", "_L_").replace("_*_", "_R_")
        frames = [[mv(b), mq(q), mv(h), {swap(k): mq(x) for k, x in D.items()},
                   {"LR"["RL".index(s)]: mv(a) for s, a in A.items()}, mv(r)] for b, q, h, D, A, r in frames]
    out = []
    joints = {}
    for b, q, h, D, A, r in frames:
        # truth in the travel frame, before the take is turned to its heading
        at = {}
        for n, (par, rest) in CC.items():
            if n == "CC_Base_BoneRoot":
                at[n] = Vector((r.x, 0, r.z))
            elif n == "CC_Base_Hip":
                at[n] = h.copy()
            else:
                at[n] = at[par] + D[par] @ (Vector(rest) - Vector(CC[par][1]))
        for n in at:
            joints.setdefault(n, []).append([*(at[n] - r)])
        out.append((head @ b, head @ q, {n: head @ x for n, x in at.items()}, {n: head @ x for n, x in D.items()}))
    info = dict(kind=kind, rate=RATE, mirror=mirror, speed=speed, events={k: float(x) for k, x in truth.items()},
                flip=p["flip"], shove=p["shove"] + p["body"] / 360, body=p["body"], stand=STAND,
                joints=joints, board=[[*(f[0] - f[5])] for f in frames],
                board_rot=[[f[1].x, f[1].y, f[1].z, f[1].w] for f in frames])
    return out, info


def shake(frames, mm=3.0, deg=0.7):
    """Marker noise on top of a clean take."""
    rng = np.random.default_rng(3)

    def wobble(size):
        x = rng.normal(size=(len(frames) + 8, 3))
        return sum(x[k:len(frames) + k] for k in range(5)) / np.sqrt(5) * size
    where, names = wobble(mm / 1000), list(frames[0][3])
    spin = {n: wobble(np.radians(deg)) for n in names + ["board"]}
    turn = lambda v: Quaternion(Vector(v), Vector(v).length)
    hips = wobble(mm / 1000)
    return [(b + Vector(where[f]), turn(spin["board"][f]) @ q, {n: x + Vector(hips[f]) for n, x in at.items()},
             {n: turn(spin[n][f]) @ x for n, x in D.items()}) for f, (b, q, at, D) in enumerate(frames)]


def build(frames, style, axes=Matrix.Identity(3), node=Matrix.Identity(4), mesh=True):
    """A Blender scene of one take. axes: extra turn of the whole world; node: the board's own odd frame."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = RATE
    scene.frame_start, scene.frame_end = 0, len(frames) - 1
    turn = (axes @ TO_BLENDER)
    tq = turn.to_quaternion()
    names = rename(style)
    arm = bpy.data.objects.new("Rider", bpy.data.armatures.new("Rider"))
    scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    keep = [n for n in CC if names[n]]
    kids = {CC[n][0]: n for n in reversed(list(CC)) if CC[n][0] and "Twist" not in n}
    for n in keep:
        e = arm.data.edit_bones.new(names[n])
        rest = Vector(CC[n][1])
        e.head = turn @ rest
        tail = Vector(CC[kids[n]][1]) if n in kids else rest + Vector((0, .06, 0))
        if (tail - rest).length < .01:
            tail = rest + Vector((0, .05, 0))
        e.tail = turn @ tail
        par = CC[n][0]
        while par and not names[par]:
            par = CC[par][0]
        if par:
            e.parent = arm.data.edit_bones[names[par]]
    bpy.ops.object.mode_set(mode="OBJECT")
    local = {n: arm.data.bones[names[n]].matrix_local.copy() for n in keep}
    parent = {n: arm.data.bones[names[n]].parent for n in keep}
    back = {names[n]: n for n in keep}
    for n in keep:
        arm.pose.bones[names[n]].rotation_mode = "QUATERNION"
    if mesh:
        # a skin, so the file carries a bind pose the way a character export does
        verts, groups = [], []
        for n in keep:
            for d in ((0, 0, 0), (.03, 0, 0), (0, .03, 0)):
                verts.append(turn @ (Vector(CC[n][1]) + Vector(d)))
            groups.append(n)
        me = bpy.data.meshes.new("Body")
        me.from_pydata(verts, [], [(3 * i, 3 * i + 1, 3 * i + 2) for i in range(len(keep))])
        skin = bpy.data.objects.new("CC_Base_Body", me)
        scene.collection.objects.link(skin)
        for i, n in enumerate(keep):
            skin.vertex_groups.new(name=names[n]).add([3 * i, 3 * i + 1, 3 * i + 2], 1.0, "REPLACE")
        skin.parent = arm
        skin.modifiers.new("Armature", "ARMATURE").object = arm
    # the board: a deck, kicks and wheels whose node sits somewhere awkward
    pts = [(x, y, z) for x in (-.1, .1) for y, z in ((0, -.27), (0, .27), (.056, -HALF), (.056, HALF),
                                                     (-DECK, -TRUCK), (-DECK, TRUCK))]
    inv = node.inverted()
    me = bpy.data.meshes.new("Skateboard_00")
    me.from_pydata([inv @ Vector(x) for x in pts], [], [(0, 1, 7, 6), (0, 2, 8, 6), (1, 3, 9, 7), (4, 5, 11, 10)])
    deck = bpy.data.objects.new("Skateboard_00", me)
    scene.collection.objects.link(deck)
    deck.rotation_mode = "QUATERNION"
    last = {}
    for f, (b, q, at, D) in enumerate(frames):
        m = turn.to_4x4() @ Matrix.Translation(b) @ q.to_matrix().to_4x4() @ node
        deck.location, deck.rotation_quaternion = m.translation, m.to_quaternion()
        deck.keyframe_insert("location", frame=f)
        deck.keyframe_insert("rotation_quaternion", frame=f)
        world = {}
        for n in keep:
            r = tq @ D[n] @ tq.inverted()
            world[n] = Matrix.Translation(turn @ at[n]) @ r.to_matrix().to_4x4() @ local[n].to_3x3().to_4x4()
            par = parent[n]
            if par:
                pn = back[par.name]
                basis_m = (local[pn].inverted() @ local[n]).inverted() @ world[pn].inverted() @ world[n]
            else:
                basis_m = local[n].inverted() @ world[n]
            pb = arm.pose.bones[names[n]]
            rq = basis_m.to_quaternion()
            if n in last and last[n].dot(rq) < 0:
                rq.negate()
            last[n] = rq
            pb.rotation_quaternion = rq
            pb.location = basis_m.translation
            pb.keyframe_insert("rotation_quaternion", frame=f)
            if not par or n in ("CC_Base_Hip", "CC_Base_Pelvis"):
                pb.keyframe_insert("location", frame=f)
    return arm, deck


def rig_prop(deck, count):
    """The board's motion moved from the mesh onto the bone of an armature that carries it."""
    scene = bpy.context.scene
    arm = bpy.data.objects.new("Skateboard", bpy.data.armatures.new("Skateboard"))
    scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    root = arm.data.edit_bones.new("RL_BoneRoot")
    root.head, root.tail = (0, 0, 0), (0, 0, .1)
    e = arm.data.edit_bones.new("Prop_01")
    e.head, e.tail, e.parent = (0, 0, 0), (0, .1, 0), root
    bpy.ops.object.mode_set(mode="OBJECT")
    pb = arm.pose.bones["Prop_01"]
    pb.rotation_mode = "QUATERNION"
    rest = arm.data.bones["Prop_01"].matrix_local
    for f in range(count):
        scene.frame_set(f)
        m = rest.inverted() @ deck.matrix_world @ rest
        pb.location, pb.rotation_quaternion = m.translation, m.to_quaternion()
        pb.keyframe_insert("location", frame=f)
        pb.keyframe_insert("rotation_quaternion", frame=f)
    deck.animation_data_clear()
    deck.matrix_world = Matrix.Identity(4)
    deck.name = deck.data.name = "Prop_Mesh"
    deck.vertex_groups.new(name="Prop_01").add(list(range(len(deck.data.vertices))), 1.0, "REPLACE")
    deck.parent = arm
    deck.modifiers.new("Armature", "ARMATURE").object = arm
    return arm


def pick(*objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def fbx(path, *objs, **kw):
    pick(*objs)
    opts = dict(use_selection=True, add_leaf_bones=False, bake_anim=True, bake_anim_simplify_factor=0.0,
                bake_anim_use_all_actions=False, bake_anim_use_nla_strips=False)
    opts.update(kw)
    bpy.ops.export_scene.fbx(filepath=path, **opts)


def bvh(path, arm, scale, frames):
    pick(arm)
    bpy.ops.export_anim.bvh(filepath=path, global_scale=scale, frame_start=0, frame_end=frames - 1,
                            rotate_mode="ZXY", root_transform_only=False)


def board_bvh(path, frames, axes, scale):
    """The board alone as a one-joint BVH."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = RATE
    turn = axes @ TO_BLENDER
    arm = bpy.data.objects.new("Skateboard", bpy.data.armatures.new("Skateboard"))
    scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    e = arm.data.edit_bones.new("Skateboard")
    e.head, e.tail = (0, 0, 0), turn @ Vector((0, 0, -.3))
    bpy.ops.object.mode_set(mode="OBJECT")
    pb = arm.pose.bones[0]
    pb.rotation_mode = "QUATERNION"
    rest = arm.data.bones[0].matrix_local.copy()
    tq = turn.to_quaternion()
    for f, (b, q, _, _) in enumerate(frames):
        m = Matrix.Translation(turn @ b) @ (tq @ q @ tq.inverted()).to_matrix().to_4x4() @ rest.to_3x3().to_4x4()
        m = rest.inverted() @ m
        pb.location, pb.rotation_quaternion = m.translation, m.to_quaternion()
        pb.keyframe_insert("location", frame=f)
        pb.keyframe_insert("rotation_quaternion", frame=f)
    bvh(path, arm, scale, len(frames))


def fixture(out):
    """Folders of takes, one per way a pack may be exported, and truth.json."""
    truth = {}
    odd = Matrix.Translation((.03, -.05, .02)) @ (R((0, 1, 0), 90) @ R((1, 0, 0), 90)).to_matrix().to_4x4()
    y_up = TO_BLENDER.inverted()  # leaves the take in y-up coordinates when written raw

    def note(name, info, **extra):
        truth[name] = dict(info, **extra)

    good = os.path.join(out, "good")
    os.makedirs(good, exist_ok=True)
    at = lambda *p: os.path.join(good, *p)

    # one FBX with rider and board, y up in the file, centimetres
    frames, info = motion("kickflip")
    arm, deck = build(frames, "cc", node=odd)
    fbx(at("Kickflip.fbx"), arm, deck, *arm.children)
    note("kickflip", info)
    # the same take as BVH: rider and board in two files, centimetres, z up
    bvh(at("Kickflip Zup.bvh"), arm, 100.0, len(frames))
    note("kickflip_zup", info)
    board_bvh(at("Kickflip Zup_Skateboard.bvh"), frames, Matrix.Identity(3), 100.0)
    # and y up in metres
    arm, deck = build(frames, "cc", axes=y_up)
    bvh(at("Kickflip Yup.bvh"), arm, 1.0, len(frames))
    note("kickflip_yup", info)
    board_bvh(at("Kickflip Yup_Skateboard.bvh"), frames, y_up, 1.0)

    # a goofy rider, metres, z up in the file, Mixamo names
    frames, info = motion("kickflip", heading=-120.0, mirror=True)
    arm, deck = build(frames, "mixamo", node=odd)
    fbx(at("Goofy Kickflip.fbx"), arm, deck, *arm.children, axis_forward="Y", axis_up="Z",
        global_scale=0.01, apply_unit_scale=False)
    note("goofy_kickflip", info)

    # Unreal names, rider and board as separate files in a folder of their own
    frames, info = motion("tre_flip", heading=190.0)
    arm, deck = build(frames, "ue", node=odd)
    os.makedirs(at("Tre Flip"), exist_ok=True)
    fbx(at("Tre Flip", "Avatar.fbx"), arm, *arm.children)
    fbx(at("Tre Flip", "Prop_00.fbx"), deck)
    note("tre_flip", info)

    for kind, file in (("pop_shove_it", "Pop Shove It"), ("ollie", "Ollie"), ("backside_180", "Backside Ollie 180"),
                       ("boardslide", "Frontside Boardslide"), ("push", "Push")):
        frames, info = motion(kind, heading=-20.0)
        arm, deck = build(frames, "cc", node=odd)
        fbx(at(file + ".fbx"), arm, deck, *arm.children)
        note(file.lower().replace(" ", "_"), info)

    for kind in ("kickflip", "boardslide"):
        frames, info = motion(kind, heading=75.0)
        arm, deck = build(shake(frames), "cc", node=odd)
        fbx(at("Rough %s.fbx" % kind.title()), arm, deck, *arm.children)
        note("rough_" + kind, info)

    bad = os.path.join(out, "bad")
    os.makedirs(bad, exist_ok=True)
    frames, _ = motion("ollie")
    arm, deck = build(frames[:20], "broken")
    fbx(os.path.join(bad, "Broken Names.fbx"), arm, deck, *arm.children)
    arm, deck = build(frames[:20], "cc")
    fbx(os.path.join(bad, "No Board.fbx"), arm, *arm.children)
    # the ActorCore download: a folder per motion with actor, motion and prop in one file, and the motion alone.
    # The prop is a skeleton of its own with the mesh skinned to it.
    shop = os.path.join(out, "shop", "Skateboard_Blender")
    for file, kind in (("BS Ollie 180", "backside_180"), ("Tre Flip", "tre_flip")):
        os.makedirs(os.path.join(shop, file), exist_ok=True)
        frames, info = motion(kind, heading=15.0)
        arm, deck = build(frames, "cc", node=odd)
        prop = rig_prop(deck, len(frames))
        fbx(os.path.join(shop, file, "Motion_Dummy_Male_%s.fbx" % file), arm, prop, *arm.children, *prop.children)
        note("shop_" + kind, info)
        arm, deck = build(frames, "cc", mesh=False)
        bpy.context.scene.frame_set(48)
        fbx(os.path.join(shop, file, file + "_Motion.fbx"), arm)
    # without a skin there is no bind pose. Alone that is refused; beside another file of the character it is lent one
    frames, info = motion("kickflip")
    arm, deck = build(frames, "cc", mesh=False)
    bpy.context.scene.frame_set(48)
    for folder in ("bare", "lent"):
        os.makedirs(os.path.join(out, folder), exist_ok=True)
        fbx(os.path.join(out, folder, "Kickflip.fbx"), arm, deck)
    arm, deck = build(motion("ollie")[0], "cc", node=odd)
    fbx(os.path.join(out, "lent", "Ollie.fbx"), arm, deck, *arm.children)
    with open(os.path.join(out, "truth.json"), "w") as f:
        json.dump(truth, f)
    print("FIXTURE", len(truth))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    if args[0] == "read":
        with open(args[1]) as f:
            jobs = json.load(f)
        for src, dst in jobs:
            read(src, dst)
    else:
        fixture(args[1])
