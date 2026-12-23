#!/usr/bin/env python3
"""Turns the bought skatepark prop pack into one atlas and one geometry file in assets/props_skate/ (git-ignored).

  PARKS_PROPS_SRC=/folder/with/the/fbx/files tools/parks_props.py

The source is licensed: neither it nor what this writes may be committed. Without the output the parks draw their
own pieces (world/parks/portable.gd); collision and rails are the same either way.
Needs blender, godot and PIL. Pieces are in metres, y up, origin where the FBX has it, riding along +X."""
import glob
import json
import os
import subprocess
import sys
import tempfile

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(GAME, "assets", "props_skate")
SIZE = 4096
# name in the game: (file, atlas x, y, side)
PIECES = {
    "a_frame": ("a-frame", 0, 0, 2048), "funbox": ("funbox-ramp", 2048, 0, 2048), "quarter": ("quarter-pipe", 0, 2048, 2048),
    "pyramid": ("pyramid-538857", 2048, 2048, 1024), "rail": ("rail-03", 3072, 2048, 1024),
    # the cruiser is left out: its deck is a real company's artwork
    "street": ("street-skateboard", 2048, 3072, 1024), "long": ("long-skateboard", 3072, 3072, 1024)}


def our_art(name, im):
    """The pack's boards carry real brands' stickers and lettering. None of that goes into the game: ours goes on, or plain grip."""
    from PIL import Image
    w, h = im.size
    box = lambda a, b, c, d: (round(a * w), round(b * h), round(c * w), round(d * h))
    if name == "street":  # the underside
        r = box(0.215, 0.0, 0.432, 1.0)
        art = Image.open(os.path.join(GAME, "assets", "tex", "deck.png")).convert("RGB")
        if art.width > art.height:
            art = art.rotate(90, expand=True)
        im.paste(art.resize((r[2] - r[0], r[3] - r[1]), Image.LANCZOS), r[:2])
    elif name == "long":  # two panels on the grip
        grip = im.crop(box(0.215, 0.445, 0.455, 0.578))
        for top, bottom in ((0.215, 0.445), (0.575, 0.785)):
            y = round(top * h)
            while y < bottom * h:
                part = grip.crop((0, 0, grip.width, min(grip.height, round(bottom * h) - y)))
                im.paste(part, (round(0.215 * w), y))
                y += grip.height
                grip = grip.transpose(Image.FLIP_TOP_BOTTOM)
    return im


BLENDER = r'''
import bpy, json, sys
src, out = sys.argv[sys.argv.index("--") + 1:]
files = json.loads(src); data = {}
for name, path in files.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=path)
    v, n, uv = [], [], []
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        m = o.data; m.calc_loop_triangles(); w = o.matrix_world; nm = w.to_3x3().inverted().transposed(); lay = m.uv_layers.active.data
        for t in m.loop_triangles:
            for l in (t.loops[0], t.loops[2], t.loops[1]):  # Godot winds the other way
                p = w @ m.vertices[m.loops[l].vertex_index].co; q = (nm @ m.corner_normals[l].vector).normalized(); u = lay[l].uv
                v += [p.x, p.z, -p.y]; n += [q.x, q.z, -q.y]; uv += [u.x, 1.0 - u.y]
    data[name] = {"v": v, "n": n, "uv": uv}
json.dump(data, open(out, "w"))
'''

GODOT = r'''extends SceneTree
func _init() -> void:
	var dir := OS.get_environment("PP_TMP")
	var out := OS.get_environment("PP_OUT")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/pieces.json"))
	var res := Resource.new()
	for name: String in data:
		var d: Dictionary = data[name]
		var v: PackedVector3Array = []
		var n: PackedVector3Array = []
		var uv: PackedVector2Array = []
		for i in (d.v as Array).size() / 3:
			v.append(Vector3(d.v[i * 3], d.v[i * 3 + 1], d.v[i * 3 + 2]))
			n.append(Vector3(d.n[i * 3], d.n[i * 3 + 1], d.n[i * 3 + 2]))
			uv.append(Vector2(d.uv[i * 2], d.uv[i * 2 + 1]))
		res.set_meta(name, {"v": v, "n": n, "uv": uv})
		print("piece %s: %d triangles" % [name, v.size() / 3])
	var bad := ResourceSaver.save(res, out + "/pieces.res", ResourceSaver.FLAG_COMPRESS)
	for t: String in ["albedo", "normal", "orm"]:
		var img := Image.load_from_file("%s/%s.png" % [dir, t])
		img.generate_mipmaps(t == "normal")
		var tex := PortableCompressedTexture2D.new()
		tex.keep_compressed_buffer = true
		tex.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_S3TC, t == "normal")
		bad += ResourceSaver.save(tex, "%s/%s.res" % [out, t])
	print("PACKED" if bad == 0 else "FAILED")
	quit(bad)
'''


def main():
    src = os.environ.get("PARKS_PROPS_SRC", "")
    if not os.path.isdir(src):
        sys.exit("Set PARKS_PROPS_SRC to the folder that holds the pack's FBX files.")
    from PIL import Image
    Image.MAX_IMAGE_PIXELS = None
    found = {os.path.basename(p)[:-4]: p for p in glob.glob(src + "/**/*.fbx", recursive=True)}
    missing = [f for f, *_ in PIECES.values() if f not in found]
    if missing:
        sys.exit("Not in PARKS_PROPS_SRC: " + ", ".join(missing))
    with tempfile.TemporaryDirectory() as tmp:
        open(tmp + "/b.py", "w").write(BLENDER)
        subprocess.run(["blender", "-b", "--factory-startup", "-P", tmp + "/b.py", "--", json.dumps({k: found[v[0]] for k, v in PIECES.items()}),
                        tmp + "/pieces.json"], check=True, stdout=subprocess.DEVNULL)
        data = json.load(open(tmp + "/pieces.json"))
        sheets = {t: Image.new("RGB", (SIZE, SIZE), c) for t, c in {"albedo": (60, 60, 60), "normal": (128, 128, 255), "orm": (255, 160, 0)}.items()}
        for name, (f, x, y, s) in PIECES.items():
            home = os.path.dirname(found[f])
            pick = {os.path.basename(p).rsplit("_", 1)[1][:-4].lower(): p for p in glob.glob(home + "/**/*.jpg", recursive=True)}
            load = lambda k, mode: Image.open(pick[k]).convert(mode).resize((s, s), Image.LANCZOS)
            sheets["albedo"].paste(our_art(name, load("diffuse", "RGB")), (x, y))
            sheets["normal"].paste(our_art(name, load("normal", "RGB")) if name == "long" else load("normal", "RGB"), (x, y))
            sheets["orm"].paste(Image.merge("RGB", [load("ao", "L"), load("roughness", "L"), load("metallic", "L")]), (x, y))
            uv = data[name]["uv"]
            if min(uv) < -0.01 or max(uv) > 1.01:
                sys.exit(f"{name}: texture coordinates leave the 0..1 square, an atlas cannot hold it")
            m = 1.5 / s  # stay off the neighbour
            for i in range(0, len(uv), 2):
                uv[i] = (x + min(max(uv[i], m), 1 - m) * s) / SIZE
                uv[i + 1] = (y + min(max(uv[i + 1], m), 1 - m) * s) / SIZE
        json.dump(data, open(tmp + "/pieces.json", "w"))
        if os.environ.get("PARKS_PROPS_SHEET"):
            sheets["albedo"].save(os.environ["PARKS_PROPS_SHEET"], quality=90)
        for t, im in sheets.items():
            im.save(f"{tmp}/{t}.png", compress_level=1)
        os.makedirs(OUT, exist_ok=True)
        open(tmp + "/pack.gd", "w").write(GODOT)
        r = subprocess.run(["godot", "--headless", "--path", GAME, "--script", tmp + "/pack.gd"], env=dict(os.environ, PP_TMP=tmp, PP_OUT=OUT), capture_output=True, text=True)
        print("\n".join(l for l in r.stdout.splitlines() if "piece" in l or "PACKED" in l or "FAILED" in l), r.stderr[-1500:])
        sys.exit(0 if "PACKED" in r.stdout else 1)


if __name__ == "__main__":
    main()
