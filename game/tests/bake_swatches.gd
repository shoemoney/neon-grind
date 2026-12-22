extends "res://tests/play_boss.gd"
## Writes core/swatches.res: which materials meet which vertex layouts, collected from a full rehearsal.
## godot --headless --fixed-fps 60 --path . --script res://tests/bake_swatches.gd
## Run it again after adding shaders or materials. CHECK=1 only reports how many the book is missing.

const OUT := "res://core/swatches.res"

var _materials: Array = []
var _keys: Array[String] = []
var _meshes: Array = []
var _formats: Array[int] = []
var _pairs: Dictionary = {} ## Vector2i(material, mesh) -> true when it is also drawn see-through
var _seen: Dictionary = {}
var _early := -1 ## how many were there before the first fight


## Two materials with the same key share a shader.
static func key(m: Material) -> String:
	if m is ShaderMaterial:
		var s := (m as ShaderMaterial).shader
		return "" if s == null else (s.resource_path if s.resource_path.begins_with("res://") and not s.resource_path.contains("::") else "code %d" % s.code.hash())
	if not m is BaseMaterial3D:
		return ""
	var out := PackedStringArray()
	for p: Dictionary in m.get_property_list():
		if int(p.usage) & PROPERTY_USAGE_STORAGE and p.type in [TYPE_BOOL, TYPE_INT] and p.name != "render_priority":
			out.append(str(int(m.get(p.name))))
	return m.get_class() + ",".join(out)


func _material(m: Material) -> int:
	var k := key(m)
	if k == "":
		return -1
	var at := _keys.find(k)
	if at < 0:
		at = _keys.size()
		_keys.append(k)
		var bare: Material
		if m is ShaderMaterial:
			bare = ShaderMaterial.new()
			var s := (m as ShaderMaterial).shader
			if k.begins_with("code"):
				var own := Shader.new()
				own.code = s.code
				s = own
			(bare as ShaderMaterial).shader = s
		else:
			bare = m.duplicate() as Material
			bare.next_pass = null
			for p: Dictionary in bare.get_property_list():
				if p.type == TYPE_OBJECT and int(p.usage) & PROPERTY_USAGE_STORAGE and str(p.name).contains("texture"):
					bare.set(p.name, null)
		_materials.append(bare)
	return at


func _mesh(mesh: Mesh, surface: int) -> int:
	var format := int(RenderingServer.mesh_get_surface(mesh.get_rid(), surface).get("format", 0))
	var at := _formats.find(format)
	if at >= 0:
		return at
	var arrays := mesh.surface_get_arrays(surface)
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
		return -1
	var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	for i in arrays.size():
		var a: Variant = arrays[i]
		if a == null or i == Mesh.ARRAY_INDEX:
			continue
		var per: int = a.size() / count
		arrays[i] = a.slice(0, 3 * per)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0.1, 0, 0), Vector3(0, 0.1, 0)]) # only the layout counts: nobody's sculpt goes into the book
	if arrays[Mesh.ARRAY_INDEX] != null:
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var small := ArrayMesh.new()
	small.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format & (Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | (0xFFF << Mesh.ARRAY_FORMAT_CUSTOM_BASE)))
	_formats.append(format)
	_meshes.append(small)
	var now := int(RenderingServer.mesh_get_surface(small.get_rid(), 0).format)
	if now != format:
		print("BAKE layout %x became %x" % [format, now])
	return _meshes.size() - 1


func _look(n: Node) -> void:
	var g := n as GeometryInstance3D
	if g == null or not is_instance_valid(g):
		return
	var mesh: Mesh = null
	var list: Array[Mesh] = []
	if g is MeshInstance3D:
		mesh = (g as MeshInstance3D).mesh
	elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
		mesh = (g as MultiMeshInstance3D).multimesh.mesh
	elif g is GPUParticles3D:
		for i in (g as GPUParticles3D).draw_passes:
			list.append((g as GPUParticles3D).get_draw_pass_mesh(i))
	if mesh:
		list.append(mesh)
	var fades := g.transparency > 0.0 or (g.visibility_range_fade_mode == GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF and g.visibility_range_begin_margin + g.visibility_range_end_margin > 0.0)
	for each in list:
		if each == null:
			continue
		for i in each.get_surface_count():
			var m := g.material_override
			if m == null and g is MeshInstance3D:
				m = (g as MeshInstance3D).get_active_material(i)
			if m == null:
				m = each.surface_get_material(i)
			for start: Material in [m, g.material_overlay]:
				var pass_ := start
				while pass_:
					var id := Vector2i(pass_.get_instance_id() % 1000000007, each.get_instance_id() % 1000000007)
					if not _seen.has([id, i, fades]):
						_seen[[id, i, fades]] = true
						var a := _material(pass_)
						var b := _mesh(each, i)
						if a >= 0 and b >= 0:
							_pairs[Vector2i(a, b)] = fades or _pairs.get(Vector2i(a, b), false)
					pass_ = pass_.next_pass


func _look_all() -> void:
	for n: Node in root.find_children("*", "GeometryInstance3D", true, false):
		if not str(n.get_path()).contains("Swatches"):
			_look(n)


func _run() -> void:
	OS.set_environment("NG_REHEARSE", "1")
	OS.set_environment("NG_SWATCH", "0")
	root.child_entered_tree.connect(func(n: Node) -> void:
		if n.scene_file_path == "res://main.tscn":
			set_deferred("current_scene", n))
	process_frame.connect(func() -> void:
		if _early < 0 and root.has_node("Main/Combat"):
			_look_all()
			_early = _pairs.size()
		elif Engine.get_process_frames() % 2 == 0:
			_look_all())
	if not await boot():
		quit(1)
		return
	_look_all()
	# what only the story brings
	for id: String in ["m3", "m4", "m5", "m6", "m10", "m11", "m12"]:
		main.get("missions").call("start", id)
		for i in 40:
			await process_frame
		main.get("missions").call("abort")
	var pairs := PackedInt32Array()
	for p: Vector2i in _pairs:
		pairs.append_array([p.x, p.y, int(_pairs[p])])
	print("BAKE %d materials, %d layouts, %d pairs, %d of them fade, %d early" % [_materials.size(), _meshes.size(), _pairs.size(), _pairs.values().count(true), _early])
	if OS.has_environment("CHECK"):
		var old: Array[String] = []
		for m: Material in (load(OUT) as Resource).get_meta("materials"):
			old.append(key(m))
		var missing := _keys.filter(func(k: String) -> bool: return not old.has(k))
		print("BAKE missing in the book: %d of %d" % [missing.size(), _keys.size()])
	else:
		var book := Resource.new()
		book.set_meta("materials", _materials)
		book.set_meta("meshes", _meshes)
		book.set_meta("pairs", pairs)
		book.set_meta("early", _early)
		print("BAKE saved: %s, %d kB" % [error_string(ResourceSaver.save(book, OUT, ResourceSaver.FLAG_COMPRESS)), FileAccess.get_file_as_bytes(OUT).size() / 1024])
	quit()
