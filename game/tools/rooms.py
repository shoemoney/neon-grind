# blender -b -P tools/rooms.py -- <polyhaven_dir> <models_dir> <out_dir>
# Renders shop interiors for the interior-mapped shopfronts: 16 rooms, two layers each.
# back = the room with everything against the walls; front = counters, stools and people as a cut-out card 1.35 m in.
# The camera stands CAM metres outside the window and the 4.8 x 3.0 m opening fills the frame, which is what
# signs.gd SHADER_ROOM undoes to get parallax back. Sheets are 4 x 4 for a Texture2DArray import.
import bpy, sys, os, math, random
import numpy as np
from mathutils import Matrix, Vector
PH, MODELS, OUT = sys.argv[sys.argv.index('--') + 1:][:3]
W, H, D, CAM = 4.8, 3.0, 4.2, 4.0
RX, RY = 1024, 640
only = os.environ.get('ONLY')
sc = None
front = False
objs = []

def hexc(h, a=1.0):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((v / 12.92) if v < 0.04045 else ((v + 0.055) / 1.055) ** 2.4) for v in c) + (a,)
mats = {}
def mat(h, rough=0.55, metal=0.0, glow=0.0):
    k = (h, rough, metal, glow)
    if k in mats: return mats[k]
    m = bpy.data.materials.new(str(k)); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = hexc(h); b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    if glow:
        b.inputs['Emission Color'].default_value = hexc(h); b.inputs['Emission Strength'].default_value = glow
    mats[k] = m
    return m
def texmat(name, scale=1.0, tint=None):
    k = ('t', name, scale, tint)
    if k in mats: return mats[k]
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']
    co = nt.nodes.new('ShaderNodeTexCoord'); mp = nt.nodes.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (scale,) * 3
    nt.links.new(co.outputs['Object'], mp.inputs[0])
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(os.path.join(PH, '..', 'tx', name + '_d.jpg'), check_existing=True); t.projection = 'BOX'; t.projection_blend = 0.1
    nt.links.new(mp.outputs[0], t.inputs[0])
    if tint:
        mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1
        nt.links.new(t.outputs[0], mx.inputs[6]); mx.inputs[7].default_value = hexc(tint); nt.links.new(mx.outputs[2], b.inputs['Base Color'])
    else:
        nt.links.new(t.outputs[0], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = 0.5
    mats[k] = m
    return m
def reg(o):
    o['front'] = front; objs.append(o); return o
def box(x, y, z, sx, sy, sz, m, bev=0.0, rz=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, y, z), rotation=(0, 0, rz)); o = bpy.context.object
    o.scale = (sx, sy, sz); bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bev:
        md = o.modifiers.new('b', 'BEVEL'); md.width = bev; md.segments = 2
    o.data.materials.append(m if not isinstance(m, str) else mat(m)); return reg(o)
def cyl(x, y, z, r, h, m, r2=None, n=20):
    bpy.ops.mesh.primitive_cone_add(vertices=n, radius1=r, radius2=r if r2 is None else r2, depth=h, location=(x, y, z + h / 2)); o = bpy.context.object
    bpy.ops.object.shade_smooth_by_angle(); o.data.materials.append(m if not isinstance(m, str) else mat(m)); return reg(o)
def light(x, y, z, color, power, size=0.6, sy=None, rot=(0, 0, 0)):
    l = bpy.data.lights.new('l', 'AREA'); l.energy = power; l.color = hexc(color)[:3]; l.size = size
    if sy: l.shape = 'RECTANGLE'; l.size_y = sy
    o = bpy.data.objects.new('l', l); o.location = (x, y, z); o.rotation_euler = rot; sc.collection.objects.link(o); o.visible_camera = False
cache = {}
def ph(asset, x, y, z, rz=0.0, h=None, s=None):
    """Poly Haven model, base at z, centred; h = wanted height."""
    if asset not in cache:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=os.path.join(PH, asset, asset + '.gltf'))
        new = [o for o in bpy.data.objects if o not in before]
        ms = [o for o in new if o.type == 'MESH']
        bpy.ops.object.select_all(action='DESELECT')
        for o in ms: o.select_set(True)
        bpy.context.view_layer.objects.active = ms[0]
        bpy.ops.object.make_single_user(object=True, obdata=True); bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
        if len(ms) > 1: bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active; bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        a = np.empty(len(o.data.vertices) * 3, np.float32); o.data.vertices.foreach_get('co', a); a = a.reshape(-1, 3)
        lo, hi = a.min(0), a.max(0)
        o.data.transform(Matrix.Translation((-(lo[0] + hi[0]) / 2, -(lo[1] + hi[1]) / 2, -lo[2])))
        cache[asset] = (o.data, float(hi[2] - lo[2]))
        o.data.use_fake_user = True
        for q in list(bpy.data.objects):
            if q not in before: bpy.data.objects.remove(q)
    me, hh = cache[asset]
    k = s if s else (h / hh if h else 1.0)
    o = bpy.data.objects.new(asset, me); o.scale = (k, k, k); o.rotation_euler = (0, 0, rz); o.location = (x, y, z)
    sc.collection.objects.link(o); return reg(o)
def person(kind, x, y, rz=0.0, z=0.0, h=1.78):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, kind + '.glb'))
    new = [o for o in bpy.data.objects if o not in before]
    e = bpy.data.objects.new('p', None); sc.collection.objects.link(e)
    for o in new:
        if o.parent is None: o.parent = e
        if o.type == 'MESH': reg(o)
        if o.type == 'ARMATURE': pose(o)
    e.location = (x, y, z); e.rotation_euler = (0, 0, rz + math.pi); e.scale = (h / 1.8,) * 3
def pose(a):
    for side, sign in (('.L', 1), ('.R', -1)):
        b = a.pose.bones.get('upper_arm' + side)
        if b:
            # arms down from the sculpt's A-pose, turned about the body's front axis
            at = b.head.copy(); d = (b.tail - b.head).normalized(); axis = d.cross(Vector((0, 0, -1)))
            if a.data.bones[b.name].matrix_local.to_3x3().determinant() and axis.length > .01:
                turn = min(d.angle(Vector((0, 0, -1))) * .8, .7)
                b.matrix = Matrix.Translation(at) @ Matrix.Rotation(turn, 4, axis.normalized()) @ Matrix.Translation(-at) @ b.matrix
                bpy.context.view_layer.update()
    for b in a.pose.bones:
        b.rotation_mode = 'XYZ'
        if b.name.startswith('head'): b.rotation_euler = (random.uniform(-.1, .35), random.uniform(-.4, .4), 0)
        if b.name.startswith('forearm'): b.rotation_euler = (-random.uniform(.3, 1.3), 0, 0)
def goods(x0, x1, y, z, hues, hmax=0.34, glow=0.0, dense=0.1):
    x = x0
    while x < x1:
        w = random.uniform(0.07, 0.2); h = random.uniform(hmax * 0.4, hmax)
        import colorsys
        c = colorsys.hsv_to_rgb((random.choice(hues) + random.uniform(-.03, .03)) % 1, random.uniform(.4, .9), random.uniform(.25, .85))
        m = mat('%02x%02x%02x' % tuple(int(v * 255) for v in c), 0.35, 0, glow)
        n = random.randint(1, 3)
        if random.random() < 0.4: 
            for i in range(n): cyl(x + w / 2 + i * w * .7, y, z, w * 0.3, h, m, n=12)
            w *= 1 + .7 * (n - 1)
        else: box(x + w / 2, y, z + h / 2, w * 0.92, 0.2, h, m, 0.008)
        x += w + random.uniform(0.0, dense)
def shelf(x0, x1, y, zs, m, hues, strip=None, hmax=0.34, glow=0.0):
    for z in zs:
        box((x0 + x1) / 2, y, z, x1 - x0, 0.36, 0.035, m)
        if strip: box((x0 + x1) / 2, y - 0.17, z - 0.028, x1 - x0, 0.015, 0.02, mat(strip, glow=9))
        goods(x0 + .04, x1 - .12, y, z + .02, hues, hmax, glow)
    for x in (x0, x1): box(x, y, (zs[0] + zs[-1] + .4) / 2, 0.04, 0.38, zs[-1] - zs[0] + .5, m)
def shell(floor, wall, ceil, side=None):
    box(0, D / 2, -0.05, W, D, 0.1, floor); box(0, D + .05, H / 2, W, 0.1, H, wall)
    for s in (-1, 1): box(s * (W / 2 + .05), D / 2, H / 2, 0.1, D, H, side or wall)
    box(0, D / 2, H + .05, W, D, 0.1, ceil)
def tubes(color, power, n=2, glow=14):
    for i in range(n):
        y = D * (i + .7) / n * .9
        box(0, y, H - .06, W * .7, .1, .05, mat(color, glow=glow)); light(0, y, H - .12, color, power, W * .7, .3)
def text(s, x, y, z, size, m, rx=math.pi / 2):
    c = bpy.data.curves.new('t', 'FONT'); c.body = s; c.size = size; c.align_x = 'CENTER'; c.extrude = .015
    c.font = bpy.data.fonts.load(os.path.join(MODELS, '..', 'fonts', 'BlackOpsOne-Regular.ttf'), check_existing=True)
    o = bpy.data.objects.new('t', c); o.location = (x, y, z); o.rotation_euler = (rx, 0, 0); o.data.materials.append(m); sc.collection.objects.link(o); return reg(o)
def F(on=True):
    global front; front = on

# Side walls carry the view at a glancing angle, so every room dresses both of them from the window (y 0) to the back.
def side_shelf(s, y0, y1, zs, m, hues, strip=None, hmax=.3):
    x = s * (W / 2 - .2)
    for z in zs:
        box(x, (y0 + y1) / 2, z, .38, y1 - y0, .035, m)
        if strip: box(x - s * .19, (y0 + y1) / 2, z - .028, .015, y1 - y0, .02, mat(strip, glow=9))
        y = y0 + .08
        while y < y1 - .1:
            import colorsys
            w = random.uniform(.09, .22); h = random.uniform(hmax * .45, hmax)
            c = colorsys.hsv_to_rgb((random.choice(hues) + random.uniform(-.03, .03)) % 1, random.uniform(.4, .9), random.uniform(.25, .85))
            m2 = mat('%02x%02x%02x' % tuple(int(v * 255) for v in c), .35)
            if random.random() < .4: cyl(x, y + w / 2, z + .02, w * .42, h, m2, n=12)
            else: box(x, y + w / 2, z + .02 + h / 2, .24, w * .92, h, m2, .008)
            y += w + random.uniform(.01, .07)
    for y in (y0, y1): box(x, y, (zs[0] + zs[-1] + .35) / 2, .4, .04, zs[-1] - zs[0] + .5, m)
def side_panel(s, y, z, sy, sz, c, rim='14161c', glow=0., bars=0):
    x = s * (W / 2 - .02)
    box(x, y, z, .03, sy + .08, sz + .08, rim); box(x - s * .025, y, z, .02, sy, sz, mat(c, .35, 0, glow))
    for i in range(bars): box(x - s * .045, y - sy * .08 * (i % 2), z + sz * (.3 - i * .6 / max(1, bars - 1)), .01, sy * (.7 - .16 * (i % 3)), sz * .06, mat('f0f0e8' if not glow else '101418', .5, 0, 0))
def side_dado(s, h, m, rail='c8ccd0'):
    box(s * (W / 2 - .02), D / 2, h / 2, .05, D, h, m); box(s * (W / 2 - .03), D / 2, h, .08, D, .05, rail)
def side_text(s, t, y, z, size, m):
    c = bpy.data.curves.new('t', 'FONT'); c.body = t; c.size = size; c.align_x = 'CENTER'; c.extrude = .015
    c.font = bpy.data.fonts.load(os.path.join(MODELS, '..', 'fonts', 'BlackOpsOne-Regular.ttf'), check_existing=True)
    o = bpy.data.objects.new('t', c); o.location = (s * (W / 2 - .06), y, z); o.rotation_euler = (math.pi / 2, 0, -s * math.pi / 2); o.data.materials.append(m); sc.collection.objects.link(o); reg(o)
def sides(name):
    F(False)
    for s in (-1, 1):
        if name == 'clinic':
            side_dado(s, .95, '7fb0b8', '2effd0'); side_shelf(s, .5, 1.9, [1.2, 1.6, 2.0], 'e8f0f2', [.5, .55, .48, .0], '2effd0')
            side_panel(s, 2.7, 1.75, .9, 1.1, '0a3a48', 'c8d8dc', .8, 5); side_panel(s, 3.6, 1.75, .5, .9, 'ffb0a0', 'c8d8dc', 0, 4)
        elif name == 'market':
            for y in (.35, 1.0): box(s * (W / 2 - .3), y + .1, 1.05, .6, .6, 2.1, mat('20262c', .2), .02); box(s * (W / 2 - .62), y + .1, 1.1, .02, .52, 1.9, mat('bfe8ff', .1, 0, .9)); [box(s * (W / 2 - .64), y + .1, .3 + k * .36, .02, .48, .2, random.choice(['e02838', '30a050', 'f0b020', '2a80d8']), .01) for k in range(5)]
            side_panel(s, 2.3, 2.45, 1.8, .45, 'e02838', 'f0f0f0', .7, 1)
        elif name == 'barber':
            side_dado(s, 1.0, '7a2a22', 'c8963c'); [side_panel(s, .7 + i * .75, 1.75, .5, .7, ['2a4a6a', 'c8963c', 'e8e0d0', '7a2a22', '2a6a5a'][i % 5], '2a1a10', 0, 3) for i in range(5)]
            cyl(s * (W / 2 - .15), .3, 1.3, .08, .8, mat('ff5040', .3, 0, 2)); 
        elif name == 'boots':
            for z in (.7, 1.2, 1.7, 2.2):
                box(s * (W / 2 - .17), 2.1, z, .34, 3.4, .035, 'f4f8ff'); box(s * (W / 2 - .35), 2.1, z - .03, .01, 3.4, .02, mat('19b5ff', glow=10)); [shoe(s * (W / 2 - .2), .6 + i * .33, z + .02) for i in range(10)]
        elif name == 'laundry':
            side_dado(s, 1.0, texmat('square_tiled_wall', .5, 'ffb890'), 'c03020')
            for y in (.8, 1.55, 2.3): box(s * (W / 2 - .33), y, .95, .66, .7, 1.9, mat('d8dce0', .3), .02); [box(s * (W / 2 - .67), y, z, .02, .46, .46, mat(random.choice(['ff9040', '40a0ff', '203040']), .1, 0, .7), .1) for z in (.55, 1.4)]
            side_panel(s, 3.35, 1.75, .9, 1.0, 'c03020', 'f0f0e8', .4, 4)
        elif name == 'lobby':
            for y in (.5, 1.6, 2.7, 3.8): box(s * (W / 2 - .05), y, 1.5, .1, .1, 3, mat('c89038', .2, 1))
            for y in (1.05, 2.15, 3.25): side_panel(s, y, 1.7, .7, 1.1, ['2a3a5a', '8a5a2a', '3a2a2a'][int(y)% 3], 'c89038', 0, 2); box(s * (W / 2 - .1), y, 2.45, .1, .4, .04, mat('ffd890', glow=10))
        elif name == 'plants':
            for z in (.7, 1.3, 1.9): box(s * (W / 2 - .2), 1.9, z, .4, 3.2, .04, '7a5a3a'); [ph(random.choice(['potted_plant_04', 'calathea_orbifolia_01', 'potted_plant_02']), s * (W / 2 - .22), .55 + i * .52, z + .02, random.random() * 6, random.uniform(.3, .48)) for i in range(6)]
        elif name in ('garage', 'servers'):
            c = 'b83a20' if name == 'garage' else '2effd0'
            for y in (.6, 1.3, 2.0, 2.7): box(s * (W / 2 - .22), y, 1.0, .44, .62, 2.0, mat('3a4450' if name == 'garage' else '10181e', .4, .4), .015); [box(s * (W / 2 - .45), y, 1.5 + k * .08, .01, .4, .025, '10141a') for k in range(4)]; box(s * (W / 2 - .45), y + .2, 1.0, .02, .03, .2, mat(c, .4, 0, 3 if name == 'servers' else 0))
            side_panel(s, 3.5, 1.9, .9, .7, c, '14161c', .5, 3)
        else:
            tones = {'ramen': ['c83020', 'e8c890', '1c1010'], 'tea': ['c8963c', '1f6a58', '7a1a14'], 'arcade': ['ff2e88', '19b5ff', 'ffb020'], 'bar': ['c8963c', '7a2030', 'e8d8b0'], 'synth': ['ff2e88', '2effd0', 'e8e0f0'], 'pawn': ['c8963c', '3a5a6a', 'a03a20'], 'gallery': ['c8a060', '8a9ab0', 'a0483a']}[name]
            lit = {'arcade': 1.6, 'synth': .7}.get(name, .25)
            for i in range(4): side_panel(s, .65 + i * .9, 1.75 - .1 * (i % 2), .58, .8, tones[(i + (s > 0)) % 3], '0c0a0a' if name != 'gallery' else 'd8a040', lit, 0 if name == 'gallery' else 3)
            for y in (1.1, 2.9): box(s * (W / 2 - .08), y, 2.45, .12, .16, .2, mat('ffc080', glow=9)); light(s * (W / 2 - .3), y, 2.4, 'ffc890', 9, .2)

# ---------------------------------------------------------------- rooms
def ramen():
    shell(texmat('japanese_wooden_wall', .5, 'ffffff'), texmat('japanese_wooden_wall', .6, 'ffb070'), '1a0c08', texmat('rounded_square_tiled_wall', .8, 'd04028'))
    shelf(-2.1, 2.1, D - .2, [1.25, 1.75, 2.25], '3a2416', [.03, .08, .58], 'ffb060', .3)
    box(0, 2.6, .5, 4.4, .6, 1.0, texmat('japanese_wooden_wall', .8, 'ff9050')); box(0, 2.6, 1.02, 4.5, .7, .05, 'c9a070')
    for x in (-1.5, -.4, 1.2): cyl(x, 2.7, 1.05, .2, .3, mat('b8bcc4', .25, 1)); 
    person('ped2', -.9, 3.2, 0); person('ped4', 1.7, 3.2, 0)
    for x in (-1.6, -.55, .5, 1.55):
        cyl(x, 1.9, 2.1, .16, .36, mat('ff4a20', .6, 0, 5)); light(x, 1.9, 2.0, 'ff9a5a', 60, .3)
    F(); box(0, 1.25, .52, 4.3, .5, 1.04, texmat('japanese_wooden_wall', .8, 'd8703a')); box(0, 1.2, 1.06, 4.5, .66, .06, 'd8b080')
    for x in (-1.7, -.85, 0, .85, 1.7): ph('metal_stool_01', x, .72, 0, x, .82)
    for x in (-1.4, .1, 1.3): cyl(x, 1.1, 1.09, .07, .09, 'e8e0d8', .11); cyl(x + .3, 1.2, 1.09, .035, .18, 'a02018')
def market():
    shell('b8bcc0', 'dfe6ea', 'e8eef2'); tubes('f0f6ff', 130)
    shelf(-2.2, 2.2, D - .22, [.35, .8, 1.25, 1.7, 2.15], 'd8dce0', [.0, .12, .33, .58, .75, .9], None, .36)
    for s in (-1, 1):
        for z in (.4, .9, 1.4, 1.9):
            box(s * 2.2, 2.4, z, .36, 2.6, .03, 'd8dce0')
            for i in range(11): box(s * 2.15, 1.25 + i * .23, z + .16, .2, .16, random.uniform(.18, .3), random.choice(['e02838', 'f0b020', '2a80d8', '30a050', 'f0f0f0', 'e060a0']), .01)
    box(0, 2.45, 1.0, 2.1, .7, .04, 'c0c4c8')
    for z in (.3, .72, 1.02): goods(-1, .9, 2.25, z, [.05, .15, .4, .6, .95], .3)
    F(); box(1.35, 1.2, .5, 1.6, .55, 1.0, '2a80d8'); box(1.35, 1.2, 1.02, 1.7, .62, .04, 'e8eef2'); ph('CashRegister_01', 1.6, 1.2, 1.04, 0, .42); person('ped', .9, 1.7, 0)
    for z in (.25, .6, .95): box(-1.4, 1.15, z, 1.5, .4, .03, 'c8ccd0'); goods(-2.1, -.8, 1.1, z + .02, [.0, .13, .35, .6, .85], .28)
def arcade():
    shell('140c24', '1c1038', '08060f', '2a0c3c')
    for x, c in ((-1.7, 'ff2e88'), (0, '19b5ff'), (1.7, '2effd0')): box(x, D - .02, 2.45, 1.4, .02, .06, mat(c, glow=14)); light(x, D - .5, 2.2, c, 35, 1)
    text('INSERT COIN', 0, D - .06, 2.55, .32, mat('ff2e88', glow=10))
    def cab(x, y, c, g, rz=0.):
        box(x, y, .5, .72, .7, 1.0, c, .02, rz); box(x, y + .12, 1.35, .72, .5, .8, c, .02, rz); box(x, y - .14, 1.38, .58, .03, .46, mat(g, glow=5), 0, rz); box(x, y, 1.85, .74, .62, .2, mat(g, glow=7), 0, rz); box(x, y - .32, .98, .66, .22, .05, '20222a', 0, rz)
    for i, x in enumerate((-1.95, -1.1, -.25, .6, 1.45, 2.05)): cab(x, 3.5, ['3a1050', '10306a', '6a1030'][i % 3], ['19b5ff', 'ffb020', 'ff2e88', '2effd0'][i % 4])
    light(0, 2, 2.9, '9a70ff', 150, 2); person('ped3', -.8, 2.75, math.pi)
    F(); cab(-1.75, 1.35, '10306a', 'ffb020'); cab(1.8, 1.3, '6a1030', '19b5ff'); person('ped4', .35, 1.45, math.pi + .4); light(-1.7, .7, 1.4, 'ffb020', 6, .4); light(1.8, .7, 1.4, '19b5ff', 6, .4)
def barber():
    shell(texmat('square_tiled_wall', .8, 'ffffff'), 'cfe0dc', 'e8eef0', texmat('rounded_square_tiled_wall', 1, 'ffffff')); tubes('fff0dc', 70)
    for x in (-1.5, 0, 1.5):
        box(x, D - .03, 1.65, 1.0, .03, 1.1, mat('c8d8e0', .05, 1)); box(x, D - .2, 1.0, 1.2, .35, .06, '4a2a1a')
        for s in (-1, 1): box(x + s * .56, D - .06, 1.65, .05, .04, 1.1, mat('fff4e0', glow=9))
        goods(x - .4, x + .3, D - .2, 1.03, [.0, .55, .1], .2); ph('BarberShopChair_01', x, 2.7, 0, math.pi, 1.3)
    person('ped2', .75, 3.0, 0)
    F(); ph('modern_arm_chair_01', -1.6, 1.2, 0, .5, .95); ph('potted_plant_01', 2.0, 1.2, 0, 0, 1.4); person('ped4', -.55, 1.5, .3)
def clinic():
    shell('9fb8c0', 'dceef0', 'f0f8fa'); tubes('dffaff', 90)
    box(0, D - .03, 1.7, 3.0, .03, 1.0, mat('0a3a48', .2, 0, .6)); text('NEW ARMS TODAY', 0, D - .06, 1.6, .28, mat('2effd0', glow=9))
    for x in (-1.9, 1.9): shelf(x - .4, x + .4, D - .25, [.8, 1.25, 1.7], 'e8f0f2', [.5, .55, .48], '2effd0', .28)
    ph('BarberShopChair_01', .2, 2.6, 0, .6, 1.35); cyl(.9, 2.5, 0, .03, 1.9, mat('c0c8d0', .2, 1)); cyl(.55, 2.5, 1.75, .28, .12, mat('eaffff', glow=8), .16); person('ped', -.55, 2.7, -.8)
    F(); box(-1.4, 1.2, .5, 1.5, .5, 1.0, 'eef4f6', .03); box(-1.4, .94, .5, 1.5, .02, .06, mat('2effd0', glow=8)); ph('chemistry_set', -1.6, 1.15, 1.0, 0, .45); ph('medical_box', -.95, 1.2, 1.0, .3, .14); box(1.6, 1.3, 1.1, .5, .4, 2.0, 'd8e4e8', .03); box(1.6, 1.08, 1.4, .36, .02, .5, mat('19b5ff', glow=3))
def pawn():
    shell('3a2c20', texmat('damaged_plaster', .5, 'b09070'), '2a2018', texmat('mixed_brick_wall', .6)); light(0, 2, 2.9, 'ffc070', 120, 1.6)
    for z in (1.0, 1.55, 2.1): box(0, D - .25, z, 4.4, .45, .04, '5a3a22')
    for i, (a, h) in enumerate((('Television_01', .42), ('boombox', .4), ('television_02', .4), ('vintage_microwave', .36), ('ClassicConsole_01', .4), ('bull_head', .4), ('wall_clock', .32), ('boombox', .4), ('Television_01', .42), ('CashRegister_01', .4), ('katana_stand_01', .35), ('vintage_microwave', .34))): ph(a, -1.85 + (i % 6) * .74, D - .3, [1.02, 1.57][i // 6], 0, h)
    for i in range(6): ph('Ukulele_01', -1.7 + i * .66, D - .3, 2.13, 0, .62)
    text('CA$H', 0, D - .1, 2.72, .24, mat('ffb020', glow=10)); person('ped3', .5, 2.9, 0)
    F(); box(0, 1.35, .45, 4.2, .5, .9, mat('4a2c18', .4), .02); box(0, 1.35, 1.0, 4.2, .52, .22, mat('d0e0e8', .05), .01); goods(-1.9, 1.8, 1.3, 1.12, [.12, .1, .14], .16); ph('CashRegister_01', 1.4, 1.35, 1.11, 0, .5); box(-1.3, 1.1, .92, 1.3, .02, .03, mat('ffd080', glow=8)); light(0, .9, 1.9, 'ffc070', 14, 1)
def garage():
    shell('4a4c50', texmat('worn_corrugated_iron', .5, 'c8d0d8'), '30343a', texmat('concrete_wall_008', .5, 'a0a4a8')); tubes('fff4e0', 80)
    for i in range(7): ph('old_tyre', -2.0, 3.7, .02 + i * .18, 0, None, 1.0).rotation_euler = (math.pi / 2, 0, i)
    box(1.2, D - .06, 1.7, 2.0, .04, 1.1, 'b83a20'); 
    for i in range(12): box(.4 + (i % 6) * .31, D - .1, 1.4 + (i // 6) * .5, .05, .03, random.uniform(.2, .4), mat('b0b8c0', .25, 1))
    ph('metal_tool_chest', .4, 3.7, .8, 0, .5); box(1.0, 3.7, .4, 2.2, .6, .8, '8a2018', .02); ph('portable_generator', 1.6, 3.6, .8, .2, .55); ph('worn_metal_rack', -1.1, 3.8, 0, 0, 1.9); person('ped4', -.2, 3.0, .5)
    F(); ph('tool_cart', -1.6, 1.3, 0, .3, .95); ph('Barrel_01', 2.0, 1.4, 0, 0, .9); ph('Barrel_02', 1.45, 1.6, 0, 0, .9)
    box(.4, 1.5, .55, .9, .35, .3, mat('12151c', .3, .8), .08); cyl(-.05, 1.5, .02, .3, .12, '08090c').rotation_euler = (math.pi / 2, 0, 0); cyl(.85, 1.5, .02, .3, .12, '08090c').rotation_euler = (math.pi / 2, 0, 0); box(.4, 1.5, .8, .5, .24, .1, '19b5ff', .04)
def tea():
    shell(texmat('japanese_wooden_wall', .5, 'c07040'), texmat('square_tiled_wall', .6, '40a088'), '160a08', '6a1410'); light(0, 2.2, 2.6, 'ffb878', 260, 1.2)
    ph('chinese_cabinet', -1.5, D - .4, 0, 0, 2.6); ph('chinese_cabinet', 1.5, D - .4, 0, 0, 2.6); shelf(-.7, .7, D - .2, [1.1, 1.6, 2.1], '5a1a10', [.02, .1, .4], 'ffb060', .28)
    for x in (-1.0, 1.0): ph('lantern_chandelier_01', x, 2.3, 1.9, 0, 1.0); light(x, 2.3, 1.9, 'ff9040', 30, .3)
    person('ped2', 0, 3.2, 0)
    F()
    for x in (-1.4, 1.2): cyl(x, 1.4, 0, .06, .72, '3a1810'); cyl(x, 1.4, .72, .5, .05, '7a3018'); cyl(x, 1.4, .77, .07, .1, 'e8e0d0'); ph('metal_stool_02', x - .75, 1.4, 0, 0, .46); ph('metal_stool_02', x + .75, 1.4, 0, 1, .46)
    person('ped3', .0, 1.7, 2.6)
def gallery():
    shell(mat('0c0c0f', .12), mat('17161a', .3), '0a0a0c', mat('1c1a1c', .3)); 
    for s in (-1, 1): box(s * 1.2, D - .02, 1.5, .03, .03, 3, mat('d8a040', .2, 1)); box(s * 2.36, 2, 1.5, .02, .03, 3, mat('d8a040', .2, 1))
    box(0, D - .03, 2.7, 4.4, .03, .04, mat('ffd890', glow=12))
    for x, a, h in ((-1.6, 'marble_bust_01', .75), (0, 'horse_statue_01', .6), (1.6, 'marble_bust_01', .75)): box(x, 3.3, .5, .55, .55, 1.0, mat('e8e4dc', .25), .01); ph(a, x, 3.3, 1.0, .2, h); light(x, 2.7, 2.9, 'fff0d0', 55, .25, None, (-.2, 0, 0))
    F(); ph('modern_arm_chair_01', -1.5, 1.4, 0, .5, .95); box(1.5, 1.4, .5, .6, .6, 1.0, mat('d8a040', .2, 1), .01); ph('marble_bust_01', 1.5, 1.4, 1.0, 0, .7); person('ped', .45, 1.7, 2.8); light(1.5, .8, 2.8, 'fff0d0', 25, .3)
def lobby():
    shell(mat('2a2826', .1), texmat('marble_01', .4, 'fff4e0'), 'e8dcc8', texmat('marble_01', .4, 'd8c8a8')); tubes('ffe8c0', 100, 2, 8)
    for x in (-1.8, -1.35, 1.35, 1.8): box(x, D - .05, 1.5, .07, .06, 3, mat('c89038', .2, 1))
    box(0, 3.3, .55, 2.4, .6, 1.1, mat('18161a', .15), .02); box(0, 2.98, .2, 2.4, .02, .04, mat('ffd080', glow=10)); text('VOSS TRUST', 0, D - .06, 2.05, .3, mat('ffd080', glow=6)); person('ped2', 0, 3.7, 0)
    F(); ph('modern_arm_chair_01', -1.5, 1.4, 0, .7, .95); ph('modern_arm_chair_01', 1.4, 1.5, 0, -.7, .95); ph('potted_plant_01', 2.05, 1.7, 0, 0, 1.5); ph('potted_plant_01', -2.1, 1.8, 0, 1, 1.5)
def bar():
    shell('1a1014', '1c1220', '0c0810', texmat('dark_brick_wall', .7, 'c09090')); 
    box(0, D - .03, 1.75, 3.8, .02, 1.7, mat('ff9a40', glow=1.6))
    for z in (1.1, 1.6, 2.1):
        box(0, D - .18, z, 3.9, .3, .03, mat('d8e8f0', .1)); 
        for i in range(24): cyl(-1.85 + i * .16 + random.uniform(-.03, .03), D - .2, z + .02, .036, random.uniform(.2, .32), mat(random.choice(['2a5a20', '8a4010', 'c08020', '601020', '205a70']), .1), .016, 10)
    box(0, 2.7, .55, 4.2, .5, 1.1, '2c1610', .02); box(0, 2.6, 1.13, 4.4, .7, .06, mat('6a3418', .15)); box(0, 2.42, .16, 4.2, .02, .05, mat('ff2e88', glow=10)); person('ped3', -.7, 3.2, 0)
    for x in (-1.5, 0, 1.5): ph('hanging_industrial_lamp', x, 2.4, 1.9, 0, 1.1); light(x, 2.4, 1.95, 'ffb060', 28, .25)
    F()
    for x in (-1.6, -.7, .4, 1.4): ph('bar_chair_round_01', x, 1.7, 0, 0, .78)
    person('ped4', .4, 1.35, math.pi, .0); cyl(-1.7, 1.0, 0, .04, 1.05, mat('808890', .3, 1)); cyl(-1.7, 1.0, 1.05, .32, .04, '3a2014'); cyl(-1.6, 1.0, 1.09, .035, .25, mat('8a4010', .1), .015)
def servers():
    shell('0c1218', '10181e', '080c10', texmat('metal_plate_02', .6, '80a0a8')); 
    for i in range(5):
        x = -1.92 + i * .96; box(x, 3.7, 1.1, .8, .7, 2.2, mat('0c1014', .35, .5), .01)
        for k in range(18): box(x, 3.34, .25 + k * .11, .66, .02, .05, '182028'); [box(x - .28 + j * .07, 3.325, .25 + k * .11, .025, .01, .02, mat(random.choice(['2effd0', '2effd0', '19b5ff', 'ffb020']), glow=14)) for j in range(9) if random.random() < .5]
    light(0, 2.4, 2.9, '70ffd8', 150, 2.4); light(0, 2.6, .4, '19b5ff', 25, 2)
    F(); box(-1.1, 1.4, .72, 1.9, .6, .05, '28343c'); [box(-1.8 + i * .7, 1.5, 1.1, .6, .04, .4, mat(c, glow=3)) for i, c in enumerate(('2effd0', '19b5ff', '2effd0'))]; ph('steel_frame_shelves_03', 1.6, 1.7, 0, 0, 2.2); person('ped', .3, 1.7, 2.6)
def plants():
    shell(texmat('concrete_wall_008', .5), texmat('whitewashed_brick', .5), 'd8e8e0', texmat('whitewashed_brick', .5)); tubes('ffd8ff', 60); light(0, 2.8, 2.7, 'ff90e0', 45, 2)
    for z in (.6, 1.25, 1.9): box(0, D - .25, z, 4.4, .45, .04, '7a5a3a'); [ph(random.choice(['potted_plant_04', 'calathea_orbifolia_01', 'potted_plant_02', 'anthurium_botany_01']), -1.9 + i * .62, D - .3, z + .02, random.random() * 6, random.uniform(.32, .5)) for i in range(7)]
    ph('pachira_aquatica_01', -1.7, 2.9, 0, 0, 2.2); ph('potted_plant_01', 1.6, 2.8, 0, 0, 1.7); person('ped4', .3, 3.2, .2)
    F(); [ph(a, x, y, 0, r, h) for a, x, y, r, h in (('potted_plant_01', -1.9, 1.2, 0, 1.5), ('calathea_orbifolia_01', -1.1, 1.0, 1, .7), ('potted_plant_02', 1.0, 1.1, 0, .8), ('potted_plant_01', 1.9, 1.5, 2, 1.7))]; light(0, .8, 2.8, 'fff0e0', 25, 1.5)
def boots():
    shell('2a3a58', 'e8eef8', 'f0f4ff', texmat('box_profile_metal_sheet', .5, '4080ff')); tubes('eaf4ff', 90)
    for z in (.7, 1.2, 1.7, 2.2):
        box(0, D - .2, z, 4.2, .34, .035, 'f4f8ff'); box(0, D - .38, z - .03, 4.2, .01, .02, mat('19b5ff', glow=10))
        for i in range(13): shoe(-1.9 + i * .31, D - .25, z + .02)
    text('FRESH SOLES', 0, D - .06, 2.62, .22, mat('19b5ff', glow=10)); person('ped3', 1.2, 3.0, .4)
    F(); box(-1.1, 1.4, .3, 1.8, .7, .6, 'f4f8ff', .02); [shoe(-1.7 + i * .4, 1.3, .6, 1.5) for i in range(4)]; box(1.6, 1.4, .5, .5, .5, 1.0, mat('19b5ff', .3, 0, .5), .02); shoe(1.6, 1.3, 1.0, 2.2); box(.45, 1.7, .22, 1.0, .45, .44, '303a50', .05)
def shoe(x, y, z, k=1.0):
    c = random.choice(['f4f4f4', '19b5ff', 'ff2e88', '16181e', 'ffb020', 'e03030', '2effd0'])
    box(x, y, z + .02 * k, .1 * k, .26 * k, .035 * k, 'ffffff', .01); box(x, y - .04 * k, z + .065 * k, .09 * k, .19 * k, .06 * k, c, .02); box(x, y + .07 * k, z + .1 * k, .085 * k, .1 * k, .12 * k, c, .02)
def laundry():
    shell(texmat('square_tiled_wall', .5, 'ffffff'), 'f0d8a0', 'f0f0e8', 'e8c890'); tubes('fff4e0', 80)
    for r in range(2):
        for i in range(6):
            x = -1.95 + i * .78; z = .45 + r * .9; box(x, 3.75, z, .72, .7, .86, mat('d8dce0', .3), .02); o = cyl(x, 3.42, z, .25, .06, mat('808890', .2, 1)); o.rotation_euler = (math.pi / 2, 0, 0); o.location = (x, 3.4, z); o = cyl(x, 3.38, z, .19, .06, mat(random.choice(['ff9040', '40a0ff', '203040', 'ff60a0']), .1, 0, .8)); o.rotation_euler = (math.pi / 2, 0, 0); o.location = (x, 3.37, z)
    text('WASH 24H', 0, D - .06, 2.35, .36, mat('ff5a30', glow=8)); person('ped2', -1.1, 2.8, math.pi)
    F(); [ph('plastic_monobloc_chair_01', x, 1.4, 0, math.pi + .1, .88) for x in (-1.7, -1.0, -.3)]; ph('industrial_pastic_container', 1.0, 1.3, 0, .3, .5); box(1.8, 1.4, .95, .7, .6, 1.9, 'c03020', .03); box(1.8, 1.09, 1.2, .5, .02, .8, mat('fff0c0', glow=3)); person('ped4', .5, 1.7, .4)
def synth():
    shell('201828', texmat('painted_brick', .5, 'ff90c0'), '141018', texmat('dark_brick_wall', .6)); light(0, 2, 2.8, 'ff90c0', 170, 1.6); light(-1.6, 2.5, 2.5, '40c0ff', 40, .8)
    for i in range(5): x = -1.8 + i * .9; ph('Ukulele_01', x, D - .1, 1.55, 0, 1.05)
    for x in (-1.6, -.5, .6, 1.7): box(x, 3.6, .55, .9, .5, 1.1, mat('101014', .5), .02); [setattr(cyl(x, 3.33, .3 + k * .5, .2, .03, mat('282830', .3)), 'rotation_euler', (math.pi / 2, 0, 0)) for k in range(2)]
    text('LOUD', 0, D - .06, 2.6, .34, mat('2effd0', glow=10))
    F(); [ph('boombox', x, 1.4, .92, 0, .42) for x in (-1.7, -.8)]; box(-1.2, 1.4, .45, 2.0, .5, .9, '3a1830', .02); box(-1.2, 1.14, .85, 2.0, .01, .03, mat('ff2e88', glow=9)); person('ped3', 1.2, 1.5, 2.9); ph('stool' if False else 'metal_stool_02', .3, 1.3, 0, 0, .46)
ROOMS = [ramen, market, arcade, barber, clinic, pawn, garage, tea, gallery, lobby, bar, servers, plants, boots, laundry, synth]

def render(path, show_front):
    for o in objs:
        o.visible_camera = bool(o['front']) == show_front
    sc.render.film_transparent = True
    sc.render.filepath = path; bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(path); a = np.array(im.pixels[:], np.float32).reshape(RY, RX, 4); bpy.data.images.remove(im)
    return a
back = np.zeros((RY * 4, RX * 4, 4), np.float32); fr = np.zeros((RY * 4, RX * 4, 4), np.float32)
for i, fn in enumerate(ROOMS):
    if only and fn.__name__ not in only.split(','): continue
    bpy.ops.wm.read_factory_settings(use_empty=True); mats = {}; cache = {}; objs = []; front = False; random.seed(i + 5)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.samples = 40; sc.cycles.use_denoising = True; sc.cycles.max_bounces = 5
    p = bpy.context.preferences.addons['cycles'].preferences
    try:
        p.compute_device_type = 'OPTIX'; p.get_devices(); [setattr(d, 'use', True) for d in p.devices]; sc.cycles.device = 'GPU'
    except Exception: pass
    sc.render.resolution_x, sc.render.resolution_y = RX, RY; sc.view_settings.view_transform = 'AgX'; sc.view_settings.look = 'AgX - Punchy'
    sc.render.image_settings.color_mode = 'RGBA'
    c = bpy.data.cameras.new('c'); c.sensor_width = 36; c.lens = 36 * CAM / W; co = bpy.data.objects.new('c', c); co.location = (0, -CAM, H / 2); co.rotation_euler = (math.pi / 2, 0, 0); sc.collection.objects.link(co); sc.camera = co
    fn()
    sides(fn.__name__)
    light(0, -.9, 2.3, 'e8ecff', {'ramen': 60, 'tea': 70, 'arcade': 45, 'servers': 45, 'synth': 45, 'bar': 60, 'gallery': 60, 'pawn': 45, 'garage': 50}.get(fn.__name__, 25), 4, 1.4, (1.15, 0, 0))
    y = (3 - i // 4) * RY; x = (i % 4) * RX
    back[y:y + RY, x:x + RX] = render(os.path.join(OUT, 'room_%s_b.png' % fn.__name__), False)
    fr[y:y + RY, x:x + RX] = render(os.path.join(OUT, 'room_%s_f.png' % fn.__name__), True)
    print('ROOM', fn.__name__, flush=True)
if not only:
    for n, a in (('rooms_back', back), ('rooms_front', fr)):
        if n == 'rooms_back': a[..., 3] = 1
        im = bpy.data.images.new(n, RX * 4, RY * 4, alpha=True); im.pixels.foreach_set(a.ravel()); im.filepath_raw = os.path.join(OUT, n + '.png'); im.file_format = 'PNG'; im.save()
