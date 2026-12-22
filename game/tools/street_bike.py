# blender -b -P tools/street_bike.py -- <out.gltf> : our own parked e-moped, modelled in code. street_props.py bakes it into the prop atlas.
import bpy, sys, math
from mathutils import Vector
out = sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
def mat(n, c, r=.4, m=0.):
    q = bpy.data.materials.new(n); q.use_nodes = True; b = q.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*c, 1); b.inputs['Roughness'].default_value = r; b.inputs['Metallic'].default_value = m; return q
RUB = mat('rubber', (.012, .012, .014), .85); STEEL = mat('steel', (.45, .47, .5), .28, 1); PAINT = mat('paint', (.55, .06, .04), .25); DARK = mat('dark', (.03, .032, .04), .5); SEAT = mat('seat', (.05, .03, .02), .7); LAMP = mat('lamp', (.95, .9, .75), .1); RED = mat('tail', (.9, .03, .03), .2)
def fin(m, sub=0, bev=0.):
    o = bpy.context.object; o.data.materials.append(m)
    if bev: q = o.modifiers.new('b', 'BEVEL'); q.width = bev; q.segments = 3
    if sub: q = o.modifiers.new('s', 'SUBSURF'); q.levels = q.render_levels = sub
    for q in list(o.modifiers): bpy.ops.object.modifier_apply(modifier=q.name)
    bpy.ops.object.shade_smooth_by_angle(angle=.7); return o
def torus(x, z, R, r, m, sq=1.):
    bpy.ops.mesh.primitive_torus_add(location=(x, 0, z), rotation=(math.pi / 2, 0, 0), major_radius=R, minor_radius=r, major_segments=36, minor_segments=12); bpy.context.object.scale = (1, 1, sq); return fin(m)
def rod(a, b, r, m, n=12):
    a, b = Vector(a), Vector(b); d = b - a
    bpy.ops.mesh.primitive_cylinder_add(vertices=n, radius=r, depth=d.length, location=(a + b) / 2, rotation=d.to_track_quat('Z', 'Y').to_euler()); return fin(m)
def block(x, z, sx, sy, sz, m, rot=0., bev=.03, sub=1):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, 0, z), rotation=(0, rot, 0)); o = bpy.context.object; o.scale = (sx, sy, sz); bpy.ops.object.transform_apply(location=False, rotation=False); return fin(m, sub, bev)
for x in (-.62, .64):
    torus(x, .29, .235, .055, RUB, 1.25); torus(x, .29, .175, .018, STEEL); rod((x, -.06, .29), (x, .06, .29), .05, STEEL)
    for i in range(6):
        a = i * math.pi / 3 + .3; rod((x, 0, .29), (x + math.cos(a) * .18, 0, .29 + math.sin(a) * .18), .012, STEEL, 6)
    rod((x, -.045, .29), (x, -.035, .29), .1, STEEL, 24)
for s in (-1, 1):
    rod((.64, s * .085, .29), (.46, s * .085, .9), .02, STEEL); rod((-.62, s * .085, .29), (-.2, s * .085, .36), .022, DARK); rod((-.55, s * .1, .34), (-.42, s * .1, .66), .026, PAINT)
    rod((.45, s * .02, .99), (.36, s * .34, 1.03), .014, STEEL); rod((.37, s * .24, 1.027), (.35, s * .37, 1.035), .02, RUB); rod((.4, s * .2, 1.02), (.42, s * .27, 1.22), .006, STEEL, 6)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=.055, location=(.42, s * .29, 1.25), segments=14, ring_count=8); bpy.context.object.scale = (.25, 1, .7); fin(DARK)
    rod((-.1, s * .13, .3), (.0, s * .2, .3), .014, RUB)
block(-.02, .33, .78, .24, .16, DARK, 0, .04); block(-.05, .43, .7, .26, .1, PAINT, 0, .04)
block(-.4, .62, .56, .25, .24, PAINT, -.08, .06, 2); block(-.36, .775, .62, .25, .09, SEAT, -.04, .035, 2)
block(.42, .68, .13, .3, .55, PAINT, -.3, .05, 2); block(.47, .97, .16, .2, .15, PAINT, -.2, .05, 2)
bpy.ops.mesh.primitive_uv_sphere_add(radius=.075, location=(.555, 0, .97), segments=20, ring_count=10); bpy.context.object.scale = (.5, 1, 1); fin(LAMP)
torus(.55, .97, .078, .01, STEEL).rotation_euler = (0, math.pi / 2, 0)
block(.64, .555, .34, .13, .035, PAINT, 0, .015); block(-.68, .6, .2, .15, .03, PAINT, -.3, .012); block(-.7, .68, .03, .16, .05, RED, 0, .01)
block(-.72, .47, .015, .16, .1, STEEL, .2, .004, 0); block(-.78, .82, .26, .3, .24, DARK, 0, .03); rod((-.1, .14, .3), (-.2, .24, .02), .012, STEEL)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLTF_SEPARATE')
