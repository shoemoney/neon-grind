"""What people on the pavement and the audience carry (Reallusion ActorCore, Audience Props), small enough for a street.

  PEOPLE_SRC=/folder/with/the/packs blender -b --factory-startup --python-exit-code 1 -P tools/people_props.py -- WORK
  godot --headless --path . --script res://tools/people_props.gd -- WORK          (then: assets/people_bought/props/*.res)

Names after WORK convert only those: blender ... -- WORK megaphone flag

Licensed like the people themselves: nothing made from them may be committed (assets/people_bought is git-ignored), and
player/held.gd answers "nothing" where they are missing. Everything else of that pack, and all of the Gift Box pack, was looked at
and left out: docs/notes/cook/neon-grind/assets.csv says why. Of the long banner too: it
is two metres wide, and no clip holds two hands that far apart."""
import glob
import os
import sys

import bpy
from mathutils import Matrix, Vector

SRC = os.environ.get("PEOPLE_SRC", "")
# name: (folder in the pack, where the hand is; picture size; size). The hand is a share of the height, in the middle of the
# box, or a point of the file (metres, z up, its front at -y): a pole or a handle that is not in the middle.
TAKE = {"popcorn": ("popcorn-box-555887", 0.42, 256), "heart": ("round-placard-555880", 0.14, 256),
        "star": ("square-placard-555893", 0.14, 256), "stick": ("light-stick-555883", 0.16, 64), "chair": ("folding-chair-555896", 0.0, 512),
        # the audience (player/held.gd, FAN_KINDS)
        "megaphone": ("megaphone-555886", (0.0, -0.015, 0.0), 128), "flag": ("small-flag-555891", (0.0, 0.0, -0.045), 64),
        "bigflag": ("large-flag-555882", (0.0, 0.0, -0.05), 128, 0.85), "sticks": ("thunder-sticks-555879", (0.0, 0.0, -0.09), 32)}

work = sys.argv[sys.argv.index("--") + 1]
only = sys.argv[sys.argv.index("--") + 2:]
for name, (folder, grip, side, *size) in TAKE.items():
    if only and name not in only:
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    found = glob.glob(os.path.join(SRC, "**", folder + ".fbx"), recursive=True)
    if not found:
        sys.exit("no %s.fbx under PEOPLE_SRC" % folder)
    bpy.ops.import_scene.fbx(filepath=found[0])
    ob = [o for o in bpy.data.objects if o.type == "MESH"]
    assert len(ob) == 1, folder
    ob = ob[0]
    M = ob.matrix_world.copy()
    for o in [o for o in bpy.data.objects if o != ob]:
        bpy.data.objects.remove(o)
    ob.parent = None
    ob.modifiers.clear()
    ob.data.transform(M)
    ob.matrix_world = Matrix()
    pts = [v.co for v in ob.data.vertices]
    lo, hi = (Vector([f(p[i] for p in pts) for i in range(3)]) for f in (min, max))
    at = Vector(grip) if isinstance(grip, tuple) else Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + (hi.z - lo.z) * grip))
    big = size[0] if size else 1.0
    ob.data.transform(Matrix.Scale(big, 4) @ Matrix.Translation(-at))
    picture = bpy.data.images.load(glob.glob(os.path.join(os.path.dirname(found[0]), "*.fbm", "*_Diffuse.jpg"))[0])
    picture.scale(side, side)
    picture.filepath_raw = os.path.join(work, name + ".png")
    picture.file_format = "PNG"
    picture.save()
    m = bpy.data.materials.new(name)
    ob.data.materials.clear()
    ob.data.materials.append(m)
    ob.name = ob.data.name = name
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(work, name + ".glb"), export_materials="NONE", export_animations=False, export_yup=True)
    print("PROP", name, len(ob.data.polygons), [round(v * big, 3) for v in hi - lo])
