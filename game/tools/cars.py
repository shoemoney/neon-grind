# Blender headless: blender -b -noaudio -P tools/cars.py -- <src_dir> [names...]
# Decimates the generated vehicle meshes, sizes them in metres, puts the nose on Godot -Z,
# wheels on the ground, and bakes the bright light strips into an emission map.
import bpy, sys, os, math, mathutils, tempfile
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "models", "cars")
# name: (length m, max triangles, sits on ground, height squash, glow strength, metallic, roughness).
# Sources face Blender -Y.
SPECS = {
    "car_muscle": (4.6, 15000, True, 1.0, 3.0, 0.4, 0.3),
    "car_van": (5.6, 15000, True, 0.78, 0.8, 0.4, 0.3),
    "car_cop": (4.8, 15000, True, 1.0, 3.0, 0.4, 0.3),
    # the limo has no light strips and must stay deep crimson under blue moonlight
    "car_lux": (6.2, 15000, True, 1.0, 0.0, 0.4, 0.3),
    "drone": (1.7, 9000, False, 1.0, 3.0, 0.4, 0.3),
}
argv = sys.argv[sys.argv.index("--") + 1:]
src_dir = argv[0]
names = argv[1:] or list(SPECS)


TMP = tempfile.mkdtemp(prefix="ng_cars_")


def as_png(img):
    """Round-trip through a real PNG file so the exporter embeds exactly these pixels (Godot rejects Blender's JPEGs)."""
    path = os.path.join(TMP, img.name + ".png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return bpy.data.images.load(path)


def emission_from(img):
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(-1, 4)
    rgb = px[:, :3]
    mx = rgb.max(axis=1)
    mn = rgb.min(axis=1)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    mask = np.clip((sat - 0.75) * 8.0, 0, 1) * np.clip((mx - 0.55) * 6.0, 0, 1)
    em = np.ones((w * h, 4), dtype=np.float32)
    em[:, :3] = rgb * mask[:, None]
    out = bpy.data.images.new(name + "_em", w, h, alpha=True)
    out.pixels.foreach_set(em.ravel())
    return as_png(out)


for name in names:
    src = os.path.join(src_dir, name + ".glb")
    if not os.path.exists(src):
        print("MISSING", src)
        continue
    length, max_tris, grounded, squash, glow, metal, rough = SPECS[name]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    if tris > max_tris:
        mod = ob.modifiers.new("dec", "DECIMATE")
        mod.ratio = max_tris / tris * 0.99
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier="dec")

    co = np.array([v.co[:] for v in ob.data.vertices])
    mn, mx = co.min(axis=0), co.max(axis=0)
    size = mx - mn
    s = length / max(size[0], size[1])
    c = (mn + mx) / 2
    z0 = mn[2] if grounded else c[2]
    # turn 180 degrees about Z so the nose is +Y in Blender, which exports as -Z
    for v in ob.data.vertices:
        v.co = mathutils.Vector((-(v.co.x - c[0]) * s, -(v.co.y - c[1]) * s, (v.co.z - z0) * s * squash))
    ob.data.update()
    ob.name = name

    for mat in ob.data.materials:
        nt = mat.node_tree
        bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            continue
        # drop normal / rough-metal maps: cars are lit by neon and seen at speed
        base = None
        link = bsdf.inputs["Base Color"].links
        if link and link[0].from_node.type == "TEX_IMAGE":
            base = link[0].from_node.image
        for sock in ("Normal", "Metallic", "Roughness"):
            for l in list(bsdf.inputs[sock].links):
                nt.links.remove(l)
        bsdf.inputs["Metallic"].default_value = metal
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Specular IOR Level"].default_value = 0.5
        bsdf.inputs["Specular Tint"].default_value = (1.0, 1.0, 1.0, 1.0)
        if base is None:
            continue
        if max(base.size) > 1024:
            base.scale(1024, 1024)
        if name == "car_lux":
            # pull the pale trim down to old gold and the paint toward crimson
            px = np.empty(base.size[0] * base.size[1] * 4, dtype=np.float32)
            base.pixels.foreach_get(px)
            px = px.reshape(-1, 4)
            px[:, :3] = np.minimum(px[:, :3], 0.5) * np.array([1.0, 0.72, 0.7], dtype=np.float32)
            base.pixels.foreach_set(px.ravel())
        base.name = name + "_base"
        base = as_png(base)
        link[0].from_node.image = base
        if glow <= 0.0:
            continue
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = emission_from(base)
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = glow

    dst = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="AUTO", export_yup=True)
    co = np.array([v.co[:] for v in ob.data.vertices])
    print("CAR", name, "tris", sum(len(p.vertices) - 2 for p in ob.data.polygons), "size", (co.max(axis=0) - co.min(axis=0)).round(2), os.path.getsize(dst) // 1024, "KB")
