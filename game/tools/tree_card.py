# blender -b -P tools/tree_card.py -- <tree.gltf> <out.png> <depth m> : flat-lit cut-out of a Poly Haven (CC0) tree crown for leaf cards.
import bpy, os, sys, numpy as np, math
from mathutils import Matrix
src, out = sys.argv[sys.argv.index('--') + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=src)
o = [q for q in bpy.data.objects if q.type == 'MESH'][0]; sc = bpy.context.scene
a = np.empty(len(o.data.vertices) * 3, np.float32); o.data.vertices.foreach_get('co', a); a = a.reshape(-1, 3) @ np.array(o.matrix_world.to_3x3()).T
lo, hi = a.min(0), a.max(0); print('BOUNDS', lo, hi, [m.name for m in o.data.materials])
cz = lo[2] + (hi[2] - lo[2]) * .66; w = 1.2  # one bough at the crown's edge, so single leaves stay readable
c = bpy.data.cameras.new('c'); c.type = 'ORTHO'; c.ortho_scale = w; c.clip_start = .01; c.clip_end = float(sys.argv[-1]); co = bpy.data.objects.new('c', c); co.location = ((lo[0] + hi[0]) / 2, lo[1] + .55, cz); co.rotation_euler = (math.pi / 2, 0, 0); sc.collection.objects.link(co); sc.camera = co
wd = bpy.data.worlds.new('w'); sc.world = wd; wd.use_nodes = True; wd.node_tree.nodes['Background'].inputs[0].default_value = (.8, .85, 1, 1)
l = bpy.data.lights.new('l', 'SUN'); l.energy = 2.2; lob = bpy.data.objects.new('l', l); lob.rotation_euler = (.5, .2, .3); sc.collection.objects.link(lob)
sc.render.engine = 'CYCLES'; sc.cycles.samples = 48; sc.render.film_transparent = True; sc.view_settings.view_transform = 'Standard'
sc.render.resolution_x = sc.render.resolution_y = 1024; sc.render.image_settings.color_mode = 'RGBA'; tmp = '/var/tmp/leaf_card_tmp.png'; sc.render.filepath = tmp; bpy.ops.render.render(write_still=True)
# round the bough off with a ragged edge and colour the clear texels, so mips and alpha scissor stay clean
im = bpy.data.images.load(tmp); n = im.size[0]; a = np.array(im.pixels[:], np.float32).reshape(n, n, 4)
y, x = np.mgrid[0:n, 0:n] / (n - 1) * 2 - 1
ang = np.arctan2(y, x); edge = .86 + .07 * np.sin(ang * 5 + 1) + .05 * np.sin(ang * 11 + 2)
a[..., 3] *= np.hypot(x, y) < edge
mean = a[a[..., 3] > .8][:, :3].mean(0); a[a[..., 3] < .15, :3] = mean; a[..., :3] = np.clip(a[..., :3] * .9, 0, 1)
os.remove(tmp); im.pixels.foreach_set(a.ravel()); im.scale(512, 512); im.filepath_raw = out; im.file_format = 'WEBP' if out.endswith('.webp') else 'PNG'; im.save()
