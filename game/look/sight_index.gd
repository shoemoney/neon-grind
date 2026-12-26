extends RefCounted
## What is DRAWN between two points. The camera's sweeps only know colliders, and awnings, shutters, sign boxes, beams
## and leaves mostly have none. Here every solid-looking triangle of the city can be asked, moving things left out.
## Big merged meshes are asked as they are; the thousands of small kit instances are welded into one mesh per cell.
## Building costs about a second in all, so build() does a few milliseconds of it a call, nearest first.

const CELL := 12.0 ## the side of a welded cell
const PIECE := 2.8 ## metres: an advert board is 2.5 wide, the narrowest wall of a building more than 5
const SQUARE := 8.0 ## and of the squares everything is filed under, to be found again
const HIDDEN_SHADERS: PackedStringArray = ["blend_add", "blend_mix", "blend_mul"] ## light, glass and dirt: seen through


class Part:
	var box: AABB
	var into := Transform3D.IDENTITY ## world to the mesh's own space
	var tri: TriangleMesh
	var node: MeshInstance3D ## null: a welded cell
	var cut := false ## the see-through hole opens it
	var wall := false ## part of a building
	var made_of: Array = [] ## a cell not yet welded: [triangles, transform]
	var asked := 0


var city: Node
var hit_part := "" ## and what it is part of
var hit_normal := Vector3.UP ## the way the surface first() last found is facing
var _squares := {} ## Vector2i -> Array[Part]
var _todo: Array[Part] = []
var _faces := {} ## Mesh -> its triangles
var _asked := 0


func setup(city_: Node) -> void:
	city = city_
	_squares.clear()
	_todo.clear()
	_faces.clear()
	var cells := {} # Vector3i (x, z, cut and wall) -> Part
	for n: Node in city.find_children("*", "GeometryInstance3D", true, false):
		if _moves(n):
			continue
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null or mi.visibility_range_begin > 10.0 or not solid(mi.get_active_material(0)):
				continue
			var part := Part.new()
			part.box = mi.global_transform * mi.get_aabb()
			if part.box.size.y < 0.05:
				continue
			part.into = mi.global_transform.affine_inverse()
			part.node = mi
			part.cut = cut(mi.get_active_material(0))
			part.wall = wall(mi.get_active_material(0))
			_todo.append(part)
		elif n is MultiMeshInstance3D:
			var many := n as MultiMeshInstance3D
			var mm := many.multimesh
			if mm == null or mm.mesh == null or many.visibility_range_begin > 10.0 or mm.buffer.is_empty(): # (headless keeps none)
				continue
			var m: Material = many.material_override
			if m == null:
				m = mm.mesh.surface_get_material(0)
			if not solid(m):
				continue
			var opens := cut(m)
			var built := wall(m)
			var faces: PackedVector3Array = _faces.get(mm.mesh, PackedVector3Array())
			if faces.is_empty():
				faces = mm.mesh.get_faces()
				_faces[mm.mesh] = faces
			var home := many.global_transform
			var local := mm.mesh.get_aabb()
			for i in mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count:
				var t := home * mm.get_instance_transform(i)
				var box := t * local
				var key := Vector3i(floori(box.get_center().x / CELL), floori(box.get_center().z / CELL), int(opens) + 2 * int(built and (room(m) or not piece(t.basis))))
				var part: Part = cells.get(key)
				if part == null:
					part = Part.new()
					part.box = box
					part.cut = opens
					part.wall = built and (room(m) or not piece(t.basis))
					cells[key] = part
				else:
					part.box = part.box.merge(box)
				part.made_of.append([faces, t])
	for key: Vector3i in cells:
		_todo.append(cells[key])


## Glass, glows and the like are no cover.
static func solid(m: Material) -> bool:
	if m is BaseMaterial3D:
		return (m as BaseMaterial3D).transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		var code := (m as ShaderMaterial).shader.code
		var head := code.substr(maxi(code.find("render_mode"), 0), 200)
		for word in HIDDEN_SHADERS:
			if head.contains(word):
				return false
	return true


## Brick, stone and painted concrete: what a building is made of. Nothing stands behind it, so it may never dissolve near
## the lens: what showed through was black.
static func wall(m: Material) -> bool:
	if not m is ShaderMaterial or (m as ShaderMaterial).shader == null:
		return false
	var shader := (m as ShaderMaterial).shader
	return room(m) or shader.code.contains("walls_d") or shader.resource_path.get_file() in ["stone.gdshader", "solid.gdshader"]


## The lit room behind a shop window: a picture of a wall, with nothing at all behind it.
static func room(m: Material) -> bool:
	return m is ShaderMaterial and (m as ShaderMaterial).shader != null and (m as ShaderMaterial).shader.code.contains("const vec3 ROOM")


## A pier, a post, a bit of a stall: narrow both ways, so the street is behind it and it may dissolve after all.
## (The same sum is in lens_hole.gd for the shader.)
static func piece(b: Basis) -> bool:
	var s := Vector2(b.x.length(), b.z.length())
	return maxf(s.x, s.y) < PIECE and absf(s.x - 1.0) + absf(s.y - 1.0) > 0.001


## Does this material open round the rider (sight.gdshaderinc)?
static func cut(m: Material) -> bool:
	return m is ShaderMaterial and (m as ShaderMaterial).shader != null and (m as ShaderMaterial).shader.code.contains("sight.gdshaderinc")


func _moves(n: Node) -> bool:
	var at := n
	while at != null and at != city:
		if at.name == &"CityLife" or at is AnimatableBody3D or at is RigidBody3D or at is Skeleton3D:
			return true
		at = at.get_parent()
	return false


func done() -> bool:
	return _todo.is_empty()


## Build for up to `ms` milliseconds, what is nearest `at` first.
func build(at: Vector3, ms: float) -> void:
	if _todo.is_empty():
		return
	var until := Time.get_ticks_usec() + int(ms * 1000.0)
	var near := {}
	for part in _todo:
		near[part] = at.distance_squared_to(at.clamp(part.box.position, part.box.end))
	_todo.sort_custom(func(a: Part, b: Part) -> bool: return near[a] > near[b])
	while not _todo.is_empty() and Time.get_ticks_usec() < until:
		var part: Part = _todo.pop_back()
		if part.made_of.is_empty():
			if not is_instance_valid(part.node):
				continue
			part.tri = part.node.mesh.generate_triangle_mesh()
		else:
			var all := PackedVector3Array()
			for one: Array in part.made_of:
				all.append_array((one[1] as Transform3D) * (one[0] as PackedVector3Array))
			part.made_of = []
			var tri := TriangleMesh.new()
			if tri.create_from_faces(all):
				part.tri = tri
		if part.tri != null:
			_file(part)


func _file(part: Part) -> void:
	for x in range(floori(part.box.position.x / SQUARE), floori(part.box.end.x / SQUARE) + 1):
		for z in range(floori(part.box.position.z / SQUARE), floori(part.box.end.z / SQUARE) + 1):
			var key := Vector2i(x, z)
			if not _squares.has(key):
				_squares[key] = []
			(_squares[key] as Array).append(part)


## How far from `from` the first drawn surface on the way to `to` is, or INF. With `open`, what the hole opens is left out.
func first(from: Vector3, to: Vector3, open := false) -> float:
	var near := INF
	_asked += 1
	for x in range(floori(minf(from.x, to.x) / SQUARE), floori(maxf(from.x, to.x) / SQUARE) + 1):
		for z in range(floori(minf(from.z, to.z) / SQUARE), floori(maxf(from.z, to.z) / SQUARE) + 1):
			for part: Part in _squares.get(Vector2i(x, z), []):
				if part.asked == _asked:
					continue
				part.asked = _asked
				if open and part.cut or part.box.intersects_segment(from, to) == null:
					continue
				if part.node == null:
					var hit := part.tri.intersect_segment(from, to)
					if not hit.is_empty() and from.distance_to(hit.position) < near:
						near = from.distance_to(hit.position)
						hit_normal = hit.normal
						hit_part = "kit cut=%s wall=%s" % [part.cut, part.wall]
				elif is_instance_valid(part.node) and part.node.is_visible_in_tree():
					var hit := part.tri.intersect_segment(part.into * from, part.into * to)
					if not hit.is_empty() and from.distance_to(part.node.global_transform * (hit.position as Vector3)) < near:
						near = from.distance_to(part.node.global_transform * (hit.position as Vector3))
						hit_normal = (part.node.global_basis * (hit.normal as Vector3)).normalized()
						var m := part.node.get_active_material(0)
						hit_part = "mesh %s wall=%s %s" % [part.node.name, part.wall, (m as ShaderMaterial).shader.code.substr(0, 110).replace("\n", " ") if m is ShaderMaterial else m.get_class()]
	return near


## Is something drawn between the lens at `eye` and this point? (The last hand's width is his own place.)
func covers(eye: Vector3, at: Vector3, open := false) -> bool:
	return first(eye, at + (eye - at).limit_length(0.3), open) < INF
