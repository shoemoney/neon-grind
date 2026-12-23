class_name MeshKit
extends RefCounted
## Batching mesh builder: everything added is merged into one ArrayMesh surface per material per chunk.
## Triangles are wound from the wanted normal, so callers never think about winding.

const CHUNK := 125.0

class Batch:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var t := PackedVector2Array()
	var c := PackedColorArray()
	var cur := Color.WHITE

var resolve: Callable ## func(id: String) -> Material
var chunk_size := CHUNK ## huge for distant scenery: one mesh per material
var remap: Callable ## func(id: String) -> [batch_id, Color]: many tints, one draw
var flat_ids: Callable ## func(id: String) -> bool: emissive/decal surfaces that cast no shadow
var _chunks: Dictionary = {} ## Vector2i -> {mat_id: Batch}
var _faces: Dictionary = {} ## Vector2i -> PackedVector3Array (concave collision)
var _boxes: Array = [] ## [Transform3D, Vector3]

func _init(resolver: Callable) -> void:
	resolve = resolver

func _key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / chunk_size + 0.5), floori(p.z / chunk_size + 0.5))

func _batch(mat: String, at: Vector3) -> Batch:
	var k := _key(at)
	if not _chunks.has(k):
		_chunks[k] = {}
	var c: Dictionary = _chunks[k]
	var tint := Color.WHITE
	if remap.is_valid():
		var to: Array = remap.call(mat)
		mat = to[0]
		tint = to[1]
	if not c.has(mat):
		c[mat] = Batch.new()
	var bt: Batch = c[mat]
	bt.cur = tint
	return bt

func _collide(at: Vector3, a: Vector3, b: Vector3, c: Vector3) -> void:
	var k := _key(at)
	if not _faces.has(k):
		_faces[k] = PackedVector3Array()
	var f: PackedVector3Array = _faces[k]
	f.append(a)
	f.append(b)
	f.append(c)
	_faces[k] = f

func _tri(bt: Batch, a: Vector3, b: Vector3, c: Vector3, nrm: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, solid := false) -> void:
	if (b - a).cross(c - a).dot(nrm) > 0.0:
		var p := b
		b = c
		c = p
		var u := ub
		ub = uc
		uc = u
	bt.v.append(a)
	bt.v.append(b)
	bt.v.append(c)
	bt.n.append(nrm)
	bt.n.append(nrm)
	bt.n.append(nrm)
	bt.t.append(ua)
	bt.t.append(ub)
	bt.t.append(uc)
	bt.c.append(bt.cur)
	bt.c.append(bt.cur)
	bt.c.append(bt.cur)
	if solid:
		_collide(a, a, b, c)

## a bottom-left, b bottom-right, c top-right, d top-left, as seen from the front.
func add_quad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, solid := false, uv := Rect2(0, 0, 1, 1)) -> void:
	var nrm := (b - a).cross(d - a)
	if nrm.length_squared() < 1e-10:
		nrm = (c - b).cross(d - b)
	nrm = nrm.normalized()
	var bt := _batch(mat, (a + c) * 0.5)
	var u0 := uv.position + Vector2(0, uv.size.y)
	var u1 := uv.position + uv.size
	var u2 := uv.position + Vector2(uv.size.x, 0)
	var u3 := uv.position
	_tri(bt, a, b, c, nrm, u0, u1, u2, solid)
	_tri(bt, a, c, d, nrm, u0, u2, u3, solid)

## Box centred on xf. bevel > 0 chamfers every edge (catches light like a real object).
func add_box(mat: String, xf: Transform3D, size: Vector3, bevel := 0.0, solid := false) -> void:
	if solid:
		_boxes.append([xf, size])
	var h := size * 0.5
	var bv := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.8)
	var bt := _batch(mat, xf.origin)
	var bs := xf.basis
	for axis in 3:
		var u := (axis + 1) % 3
		var w := (axis + 2) % 3
		for s: float in [-1.0, 1.0]:
			var p: Array[Vector3] = []
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var q := Vector3.ZERO
				q[axis] = s * h[axis]
				q[u] = c.x * (h[u] - bv)
				q[w] = c.y * (h[w] - bv)
				p.append(xf * q)
			var nrm := (bs[axis] * s).normalized()
			_tri(bt, p[0], p[1], p[2], nrm)
			_tri(bt, p[0], p[2], p[3], nrm)
	if bv <= 0.0:
		return
	# 12 edge strips
	for axis in 3:
		var u := (axis + 1) % 3
		var w := (axis + 2) % 3
		for su: float in [-1.0, 1.0]:
			for sw: float in [-1.0, 1.0]:
				var p: Array[Vector3] = []
				for e: float in [-1.0, 1.0]:
					var q := Vector3.ZERO
					q[axis] = e * (h[axis] - bv)
					q[u] = su * h[u]
					q[w] = sw * (h[w] - bv)
					p.append(xf * q)
					q[u] = su * (h[u] - bv)
					q[w] = sw * h[w]
					p.append(xf * q)
				var nrm := (bs[u] * su + bs[w] * sw).normalized()
				_tri(bt, p[0], p[1], p[3], nrm)
				_tri(bt, p[0], p[3], p[2], nrm)
	# 8 corners
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var a := xf * Vector3(sx * h.x, sy * (h.y - bv), sz * (h.z - bv))
				var b := xf * Vector3(sx * (h.x - bv), sy * h.y, sz * (h.z - bv))
				var c := xf * Vector3(sx * (h.x - bv), sy * (h.y - bv), sz * h.z)
				_tri(bt, a, b, c, (bs * Vector3(sx, sy, sz)).normalized())

func add_aabb(mat: String, lo: Vector3, hi: Vector3, bevel := 0.0, solid := false) -> void:
	add_box(mat, Transform3D(Basis.IDENTITY, (lo + hi) * 0.5), hi - lo, bevel, solid)

## Convex polygon footprint (x,z) extruded from y0 to y1.
func add_prism(mat: String, poly: PackedVector2Array, y0: float, y1: float, solid := false) -> void:
	var mid := Vector2.ZERO
	for p in poly:
		mid += p
	mid /= poly.size()
	var centre := Vector3(mid.x, (y0 + y1) * 0.5, mid.y)
	var bt := _batch(mat, centre)
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var e := (b - a).normalized()
		var out := Vector2(e.y, -e.x)
		if out.dot((a + b) * 0.5 - mid) < 0.0:
			out = -out
		var nrm := Vector3(out.x, 0, out.y)
		_tri(bt, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), nrm, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, solid)
		_tri(bt, Vector3(a.x, y0, a.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), nrm, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, solid)
		if i > 0 and i < poly.size() - 1:
			var f := poly[0]
			_tri(bt, Vector3(f.x, y1, f.y), Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3.UP, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, solid)

## Cylinder / cone along xf's Y axis, base at xf.origin.
func add_cyl(mat: String, xf: Transform3D, r0: float, r1: float, height: float, seg := 8, caps := true, solid := false) -> void:
	var bt := _batch(mat, xf.origin)
	var top := xf * Vector3(0, height, 0)
	var up := xf.basis.y.normalized()
	for i in seg:
		var a := TAU * i / seg
		var b := TAU * (i + 1) / seg
		var da := Vector3(cos(a), 0, sin(a))
		var db := Vector3(cos(b), 0, sin(b))
		var p0 := xf * (da * r0)
		var p1 := xf * (db * r0)
		var p2 := xf * (db * r1 + Vector3(0, height, 0))
		var p3 := xf * (da * r1 + Vector3(0, height, 0))
		var nrm := (xf.basis * (da + db)).normalized()
		_tri(bt, p0, p1, p2, nrm, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, solid)
		_tri(bt, p0, p2, p3, nrm, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, solid)
		if caps:
			_tri(bt, top, p3, p2, up)
			_tri(bt, xf.origin, p0, p1, -up)

## Skin over a stack of closed rings with the same number of points: tapers, twists, slants, setbacks, curves.
## UV counts window bays and storeys (bay = their size in metres), whole bays per side, so windows never break at a corner.
func add_shell(mat: String, rings: Array[PackedVector3Array], bay := Vector2(3.0, 3.6), cap := true, from := 0.0) -> void:
	var count := rings[0].size()
	var area := 0.0
	for i in count:
		var p := rings[0][i]
		var q := rings[0][(i + 1) % count]
		area += p.x * q.z - q.x * p.z
	var turn := -1.0 if area > 0.0 else 1.0
	var bt := _batch(mat, rings[0][0])
	var u := from
	for i in count:
		var j := (i + 1) % count
		var wide := 0.0
		for ring in rings:
			wide = maxf(wide, ring[i].distance_to(ring[j]))
		if wide < 0.02:
			continue
		var n := maxf(1.0, roundf(wide / bay.x))
		for l in rings.size() - 1:
			var a := rings[l][i]
			var b := rings[l][j]
			var c := rings[l + 1][j]
			var d := rings[l + 1][i]
			var nrm := ((b - a).cross(d - a) + (c - b).cross(d - b)).normalized() * turn
			# u grows to the right as seen from outside, the way the facade shader walks a wall
			var ul := u + (n if turn < 0.0 else 0.0)
			var ur := u + (0.0 if turn < 0.0 else n)
			_tri(bt, a, b, c, nrm, Vector2(ul, a.y / bay.y), Vector2(ur, b.y / bay.y), Vector2(ur, c.y / bay.y))
			_tri(bt, a, c, d, nrm, Vector2(ul, a.y / bay.y), Vector2(ur, c.y / bay.y), Vector2(ul, d.y / bay.y))
		u += n
	if not cap:
		return
	var top := rings[rings.size() - 1]
	var plan := PackedVector2Array()
	for p in top:
		plan.append(Vector2(p.x, p.z))
	var idx := Geometry2D.triangulate_polygon(plan)
	for i in range(0, idx.size(), 3):
		_tri(bt, top[idx[i]], top[idx[i + 1]], top[idx[i + 2]], Vector3.UP)

## Sweeps a 2D profile (x = sideways right of travel, y = up) along a path.
func add_extrude(mat: String, profile: PackedVector2Array, path: PackedVector3Array, closed := false, solid := false) -> void:
	var rings: Array[PackedVector3Array] = []
	var count := path.size()
	for i in count:
		var prev := path[(i - 1 + count) % count] if closed or i > 0 else path[i]
		var next := path[(i + 1) % count] if closed or i < count - 1 else path[i]
		var fwd := (next - prev).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var up := right.cross(fwd)
		var ring := PackedVector3Array()
		for p in profile:
			ring.append(path[i] + right * p.x + up * p.y)
		rings.append(ring)
	var mid := Vector2.ZERO
	for p in profile:
		mid += p
	mid /= profile.size()
	for i in (count if closed else count - 1):
		var r0 := rings[i]
		var r1 := rings[(i + 1) % count]
		var bt := _batch(mat, path[i])
		var fwd := (path[(i + 1) % count] - path[i]).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var up := right.cross(fwd)
		for j in profile.size():
			var k := (j + 1) % profile.size()
			var e := (profile[k] - profile[j]).normalized()
			var out := Vector2(e.y, -e.x)
			if out.dot((profile[k] + profile[j]) * 0.5 - mid) < 0.0:
				out = -out
			var nrm := (right * out.x + up * out.y).normalized()
			_tri(bt, r0[j], r0[k], r1[k], nrm, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, solid)
			_tri(bt, r0[j], r1[k], r1[j], nrm, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, solid)

## Append a ready-made indexed surface (TextMesh and friends). Winding is kept as authored.
func add_arrays(mat: String, arr: Array, xf: Transform3D) -> void:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var bt := _batch(mat, xf.origin)
	var wv := xf * verts
	var wn := Transform3D(xf.basis.orthonormalized(), Vector3.ZERO) * norms
	for i in idx:
		bt.v.append(wv[i])
		bt.n.append(wn[i])
		bt.t.append(Vector2.ZERO)
		bt.c.append(bt.cur)

func box_count() -> int:
	return _boxes.size()

## Takes back the collider boxes added since box_count() was `from`, as bounds in `frame`.
func take_boxes(from: int, frame: Transform3D) -> AABB:
	var out := AABB()
	var inv := frame.affine_inverse()
	for i in range(from, _boxes.size()):
		var size: Vector3 = _boxes[i][1]
		var part := inv * (_boxes[i][0] as Transform3D) * AABB(-size * 0.5, size)
		out = part if i == from else out.merge(part)
	_boxes.resize(from)
	return out

func add_collider_box(xf: Transform3D, size: Vector3) -> void:
	_boxes.append([xf, size])

## A material with little to it all over the city is one mesh, not one for every chunk that has a scrap of it.
const FEW := 9000 ## corners

func _gather() -> void:
	var total: Dictionary = {} # material -> [corners, chunk with the most, its corners, chunks]
	for k: Vector2i in _chunks:
		for mat: String in _chunks[k]:
			var n: int = (_chunks[k][mat] as Batch).v.size()
			var t: Array = total.get_or_add(mat, [0, k, 0, 0])
			t[0] += n
			t[3] += 1
			if n > int(t[2]):
				t[1] = k
				t[2] = n
	for mat: String in total:
		var t: Array = total[mat]
		if int(t[3]) < 2 or int(t[0]) > FEW or mat in ["glass", "puddle"]: # those two are sorted by where their mesh stands
			continue
		var into: Batch = _chunks[t[1]][mat]
		for k: Vector2i in _chunks:
			if k == t[1] or not (_chunks[k] as Dictionary).has(mat):
				continue
			var from: Batch = _chunks[k][mat]
			into.v.append_array(from.v)
			into.n.append_array(from.n)
			into.t.append_array(from.t)
			into.c.append_array(from.c)
			(_chunks[k] as Dictionary).erase(mat)

func commit(parent: Node3D, collide := true) -> void:
	_gather()
	for k: Vector2i in _chunks:
		var meshes: Array[ArrayMesh] = [ArrayMesh.new(), ArrayMesh.new()]
		var c: Dictionary = _chunks[k]
		for mat: String in c:
			var bt: Batch = c[mat]
			if bt.v.is_empty():
				continue
			var arr: Array = []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = bt.v
			arr[Mesh.ARRAY_NORMAL] = bt.n
			arr[Mesh.ARRAY_TEX_UV] = bt.t
			arr[Mesh.ARRAY_COLOR] = bt.c
			var flat := 1 if flat_ids.is_valid() and flat_ids.call(mat) else 0
			var mesh := meshes[flat]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_material(mesh.get_surface_count() - 1, resolve.call(mat))
		for flat in 2:
			if meshes[flat].get_surface_count() == 0:
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = meshes[flat]
			mi.name = "chunk_%d_%d_%d" % [k.x, k.y, flat]
			if flat == 1:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
	_chunks.clear()
	if not collide:
		return
	for k: Vector2i in _faces:
		var body := _body(parent)
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(_faces[k])
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
	_faces.clear()
	if _boxes.is_empty():
		return
	var solids := _body(parent)
	for b: Array in _boxes:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = b[1]
		cs.shape = shape
		cs.transform = b[0]
		solids.add_child(cs)
	_boxes.clear()

func _body(parent: Node3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	parent.add_child(body)
	return body
