# blender -b -P tools/props.py -- <gen_dir> <out_dir> : decimate prop GLBs to <= 8k tris, 1024 px textures.
import bpy, sys, os
src, dst = sys.argv[sys.argv.index('--') + 1:][:2]
for name in ['prop_vending', 'prop_dumpster', 'prop_ac', 'prop_kiosk']:
    path = os.path.join(src, name + '.glb')
    if not os.path.exists(path):
        print('MISSING', name)
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [o for o in bpy.data.objects if o.type == 'MESH']
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.data.objects):
        if o != ob:
            bpy.data.objects.remove(o)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.remove_doubles(threshold=0.0001)
    bpy.ops.object.mode_set(mode='OBJECT')
    for _ in range(3):
        tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        if tris <= 8000:
            break
        mod = ob.modifiers.new('d', 'DECIMATE')
        mod.ratio = 7800 / tris
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for img in bpy.data.images:
        if img.size[0] > 1024 or img.size[1] > 1024:
            img.scale(1024, 1024)
            img.pack()
    out = os.path.join(dst, name + '.glb')
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_image_format='JPEG', export_jpeg_quality=88)
    print('OK', name, sum(len(p.vertices) - 2 for p in ob.data.polygons), 'dims', tuple(round(v, 2) for v in ob.dimensions))
