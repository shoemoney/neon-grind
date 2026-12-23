# blender -b -P tools/street_props.py -- <polyhaven_dir> <out_dir>
# Bakes Poly Haven (CC0) models down to game weight. Every prop shares one atlas, so the city draws them all
# as one surface per chunk. Out: street_props.glb (one mesh per prop, base at y=0) + street_props_{d,n,m}.png
# m = occlusion-free ORM: g roughness, b metallic.
import bpy, sys, os, math, re
import numpy as np
from mathutils import Matrix, Vector
src, dst = sys.argv[sys.argv.index('--') + 1:][:2]
ATLAS = 4096
# name: (asset, triangle target, atlas cell, name filter for multi-part kits or None)
P = [
    ('covered_car', 'covered_car', 2600, 1024, None), ('cart', 'CoffeeCart_01', 3200, 1024, None),

    ('payphone', 'korean_public_payphone_01', 1500, 1024, None),
    ('aircon', 'exterior_aircon_unit', 1300, 512, 'rusted'), ('hydrant', 'fire_hydrant', 2600, 512, 'aged'),
    ('trashbag', 'trashbag', 420, 512, None), ('trashcan', 'metal_trash_can', 800, 512, 'rust'),
    ('utility_a', 'utility_box_01', 700, 512, None), ('utility_b', 'utility_box_02', 900, 512, None),
    ('carton', 'cardboard_box_01', 220, 512, None),
    ('crate_plastic', 'plastic_crate_02', 700, 512, None), ('propane', 'propane_tank', 600, 512, None),
    ('camera', 'security_camera_01', 600, 512, None), ('tyre', 'old_tyre', 700, 512, None),
    ('walllamp', 'industrial_wall_lamp', 600, 512, None), ('planter', 'planter_box_02', 1200, 512, None),
    ('barrel', 'barrel_03', 600, 512, None), ('barrel_b', 'Barrel_01', 600, 512, None),
    ('crate_wood', 'wooden_crate_02', 700, 512, None), ('crate_army', 'old_military_crate', 1600, 512, r'_a$'),
    ('chair', 'plastic_monobloc_chair_01', 900, 512, None), ('stool', 'metal_stool_01', 600, 512, None),
    ('wetfloor', 'WetFloorSign_01', 200, 512, None), ('chalkboard', 'standing_chalkboard_01', 260, 512, None),
    ('handtruck', 'hand_truck', 800, 512, None), ('generator', 'portable_generator', 3200, 512, None),

    ('rack', 'worn_metal_rack', 900, 512, None),
    ('lpg', 'small_lpg_tank', 600, 512, None),
    ('barrier', 'concrete_road_barrier_02', 500, 512, None),
    ('pipe_run', 'modular_industrial_pipes_01', 300, 512, 'pipe02$'), ('pipe_valve', 'modular_industrial_pipes_01', 500, 512, 'pipe08$'),
    ('pipe_bend', 'modular_industrial_pipes_01', 400, 512, 'pipe03$'), ('boombox', 'boombox', 500, 512, None),
    ('bike', 'street_bike', 2800, 512, None), ('plant', 'potted_plant_04', 1500, 512, None),
]
only = os.environ.get('ONLY', '').split(',') if os.environ.get('ONLY') else None
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'
sc.cycles.samples = 4
sc.cycles.device = 'CPU'
sc.render.bake.use_selected_to_active = True
sc.render.bake.margin = 6
imgs = {k: np.zeros((ATLAS, ATLAS, 4), np.float32) for k in 'dnm'}
imgs['n'][...] = (0.5, 0.5, 1, 1)
imgs['m'][...] = (1, 0.7, 0, 1)
imgs['d'][..., 3] = 1

def cells():
    # 1024 cells fill the first row, 512 cells the rest
    big = iter([(x * 1024, 0) for x in range(4)])
    small = iter([(x * 512, 1024 + y * 512) for y in range(6) for x in range(8)])
    return lambda s: next(big if s == 1024 else small)
place = cells()
keep = []
for name, asset, target, cell, part in P:
    ox, oy = place(cell)
    if only and name not in only:
        continue
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(src, asset, asset + '.gltf'))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == 'MESH' and (part is None or re.search(part, o.name))]
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
    if len(meshes) > 1:
        bpy.ops.object.join()
    hi = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in new:
        if o in meshes[1:]:
            continue
        try:
            if o != hi and o.name in bpy.data.objects:
                bpy.data.objects.remove(o)
        except ReferenceError:
            pass
    co = [v.co for v in hi.data.vertices]
    lo = Vector([min(c[i] for c in co) for i in range(3)]); up = Vector([max(c[i] for c in co) for i in range(3)])
    size = max(up - lo)
    if name == 'payphone':
        k = 0.95 / (up.z - lo.z)
        hi.data.transform(Matrix.Scale(k, 4)); lo *= k; up *= k; size *= k
    # base on the floor, centred
    hi.data.transform(Matrix.Translation(Vector((-(lo.x + up.x) / 2, -(lo.y + up.y) / 2, -lo.z))))
    low = hi.copy(); low.data = hi.data.copy(); low.name = name; low.data.name = name
    sc.collection.objects.link(low)
    bpy.ops.object.select_all(action='DESELECT')
    low.select_set(True); bpy.context.view_layer.objects.active = low
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.remove_doubles(threshold=0.0008); bpy.ops.object.mode_set(mode='OBJECT')
    for _i in range(4):
        tris = sum(len(p.vertices) - 2 for p in low.data.polygons)
        if tris <= target * 1.05:
            break
        m = low.modifiers.new('d', 'DECIMATE'); m.ratio = target / tris; m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m.name)
    low.data.materials.clear()
    while low.data.uv_layers:
        low.data.uv_layers.remove(low.data.uv_layers[0])
    low.data.uv_layers.new(name='UVMap')
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(42))
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.012); bpy.ops.object.mode_set(mode='OBJECT')
    mat = bpy.data.materials.new('bake_' + name); mat.use_nodes = True; low.data.materials.append(mat)
    node = mat.node_tree.nodes.new('ShaderNodeTexImage'); mat.node_tree.nodes.active = node
    sc.render.bake.cage_extrusion = size * 0.02
    sc.render.bake.max_ray_distance = size * 0.06
    out = {}
    def bake(kind, tag, cs):
        im = bpy.data.images.new(name + tag, cell, cell, float_buffer=False); im.colorspace_settings.name = cs
        node.image = im
        bpy.ops.object.select_all(action='DESELECT'); hi.select_set(True); low.select_set(True)
        bpy.context.view_layer.objects.active = low
        if kind == 'DIFFUSE':
            bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'})
        else:
            bpy.ops.object.bake(type=kind)
        a = np.array(im.pixels[:], np.float32).reshape(cell, cell, 4)
        bpy.data.images.remove(im)
        return a
    # metallic surfaces have no diffuse colour: bake base colour and metal through emission instead
    saved = []
    def rewire(socket):
        for ms in hi.material_slots:
            nt = ms.material.node_tree
            bs = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None)
            outn = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')
            em = nt.nodes.get('EMIT_') or nt.nodes.new('ShaderNodeEmission'); em.name = 'EMIT_'
            for l in list(em.inputs['Color'].links): nt.links.remove(l)
            if bs is None:
                continue
            s = bs.inputs[socket]
            if s.links:
                nt.links.new(s.links[0].from_socket, em.inputs['Color'])
            else:
                v = s.default_value
                em.inputs['Color'].default_value = tuple(v) if hasattr(v, '__len__') else (v, v, v, 1)
            nt.links.new(em.outputs[0], outn.inputs['Surface'])
    def restore():
        for ms in hi.material_slots:
            nt = ms.material.node_tree
            bs = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None)
            if bs: nt.links.new(bs.outputs[0], next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL').inputs['Surface'])
    n = bake('NORMAL', '_n', 'Non-Color')
    rewire('Base Color'); d = bake('EMIT', '_d', 'sRGB')
    rewire('Roughness'); r = bake('EMIT', '_r', 'Non-Color')
    rewire('Metallic'); mt = bake('EMIT', '_m', 'Non-Color')
    restore()
    s = np.s_[oy:oy + cell, ox:ox + cell]
    imgs['n'][s] = n; imgs['d'][s] = d
    imgs['m'][s][..., 1] = r[..., 0]; imgs['m'][s][..., 2] = mt[..., 0]
    for l in low.data.uv_layers[0].data:
        l.uv = ((ox + l.uv.x * cell) / ATLAS, (oy + l.uv.y * cell) / ATLAS)
    low.data.materials.clear()
    bpy.data.objects.remove(hi)
    keep.append(low)
    print('OK', name, sum(len(p.vertices) - 2 for p in low.data.polygons), [round(v, 2) for v in low.dimensions], flush=True)
for k, tag in (('d', 'sRGB'), ('n', 'Non-Color'), ('m', 'Non-Color')):
    im = bpy.data.images.new('atlas_' + k, ATLAS, ATLAS); im.colorspace_settings.name = tag
    imgs[k][..., 3] = 1
    im.pixels.foreach_set(imgs[k].ravel())
    im.filepath_raw = os.path.join(dst, 'street_props_%s.png' % k); im.file_format = 'PNG'; im.save()
bpy.ops.object.select_all(action='DESELECT')
for o in keep:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(dst, 'street_props.glb'), export_format='GLB', use_selection=True, export_materials='NONE', export_tangents=True)
