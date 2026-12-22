extends RefCounted
## One sweep over the built city: cap runaway emissive materials and hang light shafts under the
## biggest billboards.

const MAX_SHAFTS := 18
const EMISSION_CAP := 1.3

static func run(city: Node) -> void:
	var seen: Dictionary = {}
	var boards: Array[Dictionary] = []
	for node: Node in city.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			var std := m as BaseMaterial3D
			if std and not seen.has(std):
				seen[std] = true
				if mi.mesh.resource_path.contains("statue"):
					# the plaza sculpture is scenery: keep its highlight under the rider's
					std.albedo_color = std.albedo_color.darkened(0.3)
					std.roughness = maxf(std.roughness, 0.42)
					std.emission_energy_multiplier = minf(std.emission_energy_multiplier, 0.6)
				if std.emission_enabled and std.emission_energy_multiplier > EMISSION_CAP:
					std.emission_energy_multiplier = EMISSION_CAP
			var sm := m as ShaderMaterial
			if sm and sm.shader and sm.shader.resource_path.ends_with("poster.gdshader"):
				_panels(mi, i, sm, boards)
	# lamps light the floor; their mirror image must not outshine the rider
	for node: Node in city.find_children("*", "Light3D", true, false):
		(node as Light3D).light_specular = minf((node as Light3D).light_specular, 0.15)
	boards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.area) > float(b.area))
	var shader: Shader = load("res://look/shaders/shaft.gdshader")
	var tints: Array[Color] = [Color("19b5ff"), Color("ff2e88"), Color("ffb020")]
	for i in mini(MAX_SHAFTS, boards.size()):
		var b := boards[i]
		var width: float = b.width
		var drop := clampf(float(b.bottom) - 0.2, 2.0, 11.0)
		var out: Vector3 = b.normal
		var quad := QuadMesh.new()
		quad.size = Vector2(width, drop)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("color", tints[i % tints.size()])
		var shaft := MeshInstance3D.new()
		shaft.mesh = quad
		shaft.material_override = mat
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		city.add_child(shaft)
		# hangs from the sign's lower edge and leans out into the street
		var down := (Vector3.DOWN * drop + out * drop * 0.45).normalized()
		var right := out.cross(Vector3.UP).normalized()
		var basis := Basis(right, -down, right.cross(-down))
		var top: Vector3 = b.centre
		top.y = b.bottom
		shaft.global_transform = Transform3D(basis, top + out * 0.15 + down * drop * 0.5)

static func _panels(mi: MeshInstance3D, surface: int, _mat: ShaderMaterial, boards: Array[Dictionary]) -> void:
	var arrays := mi.mesh.surface_get_arrays(surface)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: Variant = arrays[Mesh.ARRAY_INDEX]
	var order: PackedInt32Array = index if index != null else PackedInt32Array()
	var count := order.size() if not order.is_empty() else verts.size()
	var xf := mi.global_transform
	for base in range(0, count - 5, 6):
		var lo := Vector3(INF, INF, INF)
		var hi := -lo
		var pts: Array[Vector3] = []
		for k in 6:
			var v := xf * verts[order[base + k] if not order.is_empty() else base + k]
			pts.append(v)
			lo = lo.min(v)
			hi = hi.max(v)
		var size := hi - lo
		var width := Vector2(size.x, size.z).length()
		if width < 3.0 or size.y < 1.5 or lo.y < 2.5:
			continue
		var n := (pts[2] - pts[0]).cross(pts[1] - pts[0]).normalized()
		n.y = 0.0
		if n.length() < 0.5:
			continue
		boards.append({"centre": (lo + hi) * 0.5, "bottom": lo.y, "width": width, "normal": n.normalized(), "area": width * size.y})
