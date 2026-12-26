extends RefCounted
## One sweep over the built city: cap runaway emissive materials and hang light shafts under the
## biggest billboards.

const MAX_SHAFTS := 18
const EMISSION_CAP := 1.3
const SPILL_LIGHTS := 56 ## coloured fill lights placed where the neon is densest
const CELL := 7.0
const DRAIN := Rect2(-152.0, -165.0, 52.0, 330.0) ## The Cut between its two rows of signs
const DRAIN_LIGHTS := 14 ## its signs hang back from the edge: these reach over it, down onto the wet banks
const DRAIN_REACH := 17.0
const HUE := 0.68 ## share of its saturation a city lamp keeps

static var signs: Array = [] ## of the city last swept, for look/mirror.gd

## What standing water could show: every board, and every knot of neon that hangs above a man's knee.
const MIRRORED := 160 ## of the high signs
static var _high: Dictionary = {} ## 12 m cells above the roofs, as `cells` in run()

static func _mirrored(cells: Dictionary, boards: Array[Dictionary]) -> Array:
	var out: Array = []
	for c: Array in cells.values():
		var area: float = c[2]
		var at: Vector3 = (c[0] as Vector3) / area
		if at.y < 1.6 or area < 0.2:
			continue
		var tint: Vector3 = (c[1] as Vector3) / area
		var hue := Color(tint.x, tint.y, tint.z)
		hue.v = 1.0
		out.append([at, hue, clampf(sqrt(area) * 0.7, 0.45, 1.8)])
	var high: Array = []
	for b in boards:
		if (b.centre as Vector3).y >= 12.0: # lower ones are in the cells already
			var hue: Color = b.get("shade", Color(0.75, 0.8, 1.0))
			hue.v = 0.9
			high.append([b.centre, hue, clampf(sqrt(float(b.area)) * 0.35, 0.8, 3.0)])
	for c: Array in _high.values(): # landmarks drawn in tubes above the roofs
		var area: float = c[2]
		if area > 1.5:
			var tint: Vector3 = (c[1] as Vector3) / area
			var hue := Color(tint.x, tint.y, tint.z)
			hue.v = 1.0
			hue.s = minf(1.0, hue.s * 1.3)
			high.append([(c[0] as Vector3) / area, hue, clampf(sqrt(area) * 0.7, 1.0, 3.0)])
	_high.clear()
	high.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	return out + high.slice(0, MIRRORED) # the choice is made anew five times a second

static func run(city: Node) -> void:
	var seen: Dictionary = {}
	var boards: Array[Dictionary] = []
	var lcds: Array[Dictionary] = []
	var cells: Dictionary = {} # grid cell -> [summed position, summed colour, lit area]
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
					# and it must not wall off the route when the camera swings past it
					std.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
					std.distance_fade_min_distance = 2.5
					std.distance_fade_max_distance = 8.0
					std.emission_energy_multiplier = minf(std.emission_energy_multiplier, 0.6)
				if std.emission_enabled and std.emission_energy_multiplier > EMISSION_CAP:
					std.emission_energy_multiplier = EMISSION_CAP
			var sm := m as ShaderMaterial
			var file := sm.shader.resource_path if sm and sm.shader else ""
			var screen: int = sm.get_shader_parameter("kind") if file.ends_with("/screen.gdshader") else (2 if file.ends_with("/neon_line.gdshader") else (1 if file.ends_with("/merge_neon.gdshader") else -1)) # 2: the parks' tubes, colour in the vertices
			if screen == 0: # LCD board
				var before := boards.size()
				_panels(mi, i, sm, boards)
				var shade := _average(sm.get_shader_parameter("tex") as Texture2D)
				for b in range(before, boards.size()):
					var board := boards[b]
					board["shade"] = shade
					_add(cells, (board.centre as Vector3) + (board.normal as Vector3) * 0.8, shade, float(board.area) * 0.35)
			elif sm and sm.shader and file == "" and sm.shader.code == Signs.SHADER_LAMP: # the towers' own signs: seen in the street, not lighting it
				var what: Variant = sm.get_shader_parameter("kind")
				if what == Signs.Lamp.LCD:
					var from := lcds.size()
					_panels(mi, i, sm, lcds)
					for b in range(from, lcds.size()):
						lcds[b]["shade"] = _average(sm.get_shader_parameter("tex") as Texture2D)
				elif what == null or what == Signs.Lamp.GLOW:
					_glow(mi, i)
			elif screen == 2:
				_tubes(mi, i, cells)
			elif screen == 1: # tube
				var hue: Variant = sm.get_shader_parameter("color") # null when left at the shader default
				_neon(mi, i, hue if hue is Color else Color("19b5ff"), cells)
	_spill(city, cells)
	# lamps light the floor; their mirror image must not outshine the rider
	for node: Node in city.find_children("*", "Light3D", true, false):
		(node as Light3D).light_specular = minf((node as Light3D).light_specular, 0.15)
	_temper(city)
	_drain(city, cells)
	signs = _mirrored(cells, boards + lcds)
	boards.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.area) > float(b.area))
	var tints: Array[Color] = [Color("19b5ff"), Color("ff2e88"), Color("ffb020")]
	for i in mini(MAX_SHAFTS, boards.size()):
		var b := boards[i]
		var width: float = b.width
		var drop := clampf(float(b.bottom) - 0.2, 2.0, 11.0)
		var out: Vector3 = b.normal
		var quad := QuadMesh.new()
		quad.size = Vector2(width, drop)
		var mat := Look.light("shaft", {"color": tints[i % tints.size()]})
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

## The hero's own throw-ups on the banks of the drain, one box each, read from the built mesh: when the
## parks owner moves one, his light follows.
static func drain_pieces(city: Node) -> Array[AABB]:
	var out: Array[AABB] = []
	for node: Node in city.find_children("Cut_tag_tag_shoe*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var xf := mi.global_transform
		for i in range(0, verts.size() - 2, 3):
			var box := AABB(xf * verts[i], Vector3.ZERO).expand(xf * verts[i + 1]).expand(xf * verts[i + 2])
			if box.size.z < 5.0:
				continue # a small tag does not swallow him
			var found := false
			for k in out.size():
				if out[k].grow(0.5).intersects(box):
					out[k] = out[k].merge(box)
					found = true
					break
			if not found:
				out.append(box)
	return out

## Neon colours the street, it does not dye it: at full saturation the ground under a pink sign was one
## flat magenta sheet, and the pink gang on it had nothing to stand out from.
static func _temper(city: Node) -> void:
	for node: Node in city.find_children("*", "OmniLight3D", true, false):
		var l := node as OmniLight3D
		if l.has_meta("look_tempered"):
			continue
		l.set_meta("look_tempered", true)
		var c := l.light_color
		c.s *= HUE
		l.light_color = c
		l.light_energy = minf(l.light_energy, 5.0 - 1.6 * c.s)

## Tubes and letters merged into a tower's mesh, colour in the vertices. Every other triangle will do: they come in pairs.
static func _glow(mi: MeshInstance3D, surface: int) -> void:
	var arrays := mi.mesh.surface_get_arrays(surface)
	if arrays[Mesh.ARRAY_COLOR] == null:
		return
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tones: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var index: Variant = arrays[Mesh.ARRAY_INDEX]
	var order: PackedInt32Array = index if index != null else PackedInt32Array(range(verts.size()))
	var xf := mi.global_transform
	for base in range(0, order.size() - 2, 6):
		var a := verts[order[base]]
		var area := (verts[order[base + 1]] - a).cross(verts[order[base + 2]] - a).length()
		if area < 0.1:
			continue
		var at := xf * a
		if at.y < 4.0 or absf(at.x) > 200.0 or absf(at.z) > 240.0:
			continue
		var key := Vector3i((at / 12.0).floor())
		var c: Array = _high.get_or_add(key, [Vector3.ZERO, Vector3.ZERO, 0.0])
		var tone := tones[order[base]]
		c[0] += at * area
		c[1] += Vector3(tone.r, tone.g, tone.b) * area
		c[2] += area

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

static func _add(cells: Dictionary, at: Vector3, color: Color, area: float) -> void:
	if area <= 0.0:
		return
	var key := Vector3i((at / CELL).floor())
	if at.y > 12.0: # too high to light the street, not to be seen in it
		cells = _high
		key = Vector3i((at / 12.0).floor())
	if not cells.has(key):
		cells[key] = [Vector3.ZERO, Vector3.ZERO, 0.0]
	var c: Array = cells[key]
	c[0] += at * area
	c[1] += Vector3(color.r, color.g, color.b) * area
	c[2] += area

## Neon tubes are too thin for the global illumination voxels, so their glow is sampled by triangle area.
static func _neon(mi: MeshInstance3D, surface: int, color: Color, cells: Dictionary) -> void:
	var arrays := mi.mesh.surface_get_arrays(surface)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: Variant = arrays[Mesh.ARRAY_INDEX]
	var order: PackedInt32Array = index if index != null else PackedInt32Array()
	var count := order.size() if not order.is_empty() else verts.size()
	var xf := mi.global_transform
	for base in range(0, count - 2, 3):
		var a := xf * verts[order[base] if not order.is_empty() else base]
		var b := xf * verts[order[base + 1] if not order.is_empty() else base + 1]
		var c := xf * verts[order[base + 2] if not order.is_empty() else base + 2]
		_add(cells, (a + b + c) / 3.0, color, (b - a).cross(c - a).length() * 0.5)

## The parks' neon is one mesh a district with its colours in the vertices: each colour glows where it is.
static func _tubes(mi: MeshInstance3D, surface: int, cells: Dictionary) -> void:
	var arrays := mi.mesh.surface_get_arrays(surface)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tones: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var xf := mi.global_transform
	for base in range(0, mini(verts.size(), tones.size()) - 2, 3):
		var a := xf * verts[base]
		var b := xf * verts[base + 1]
		var c := xf * verts[base + 2]
		var tone := tones[base]
		tone.a = 1.0
		_add(cells, (a + b + c) / 3.0, tone, (b - a).cross(c - a).length() * 0.5)

## The Cut again, on its own: next to the rest of the city its signs are small, so none of them made the list above
## and the drain lay grey under coloured letters. Spread along its length, with a mirror image in the wet concrete.
static func _drain(city: Node, cells: Dictionary) -> void:
	var list: Array = cells.values().filter(func(c: Array) -> bool:
		var p: Vector3 = (c[0] as Vector3) / float(c[2])
		return p.y > 1.0 and absf(p.x + 125.0) > 9.0 and DRAIN.has_point(Vector2(p.x, p.z))) # not the letters on the sluice: a lamp there burns into its own sign
	list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[2]) > float(b[2]))
	var placed: Array[Vector3] = []
	for c: Array in list:
		if placed.size() >= DRAIN_LIGHTS:
			break
		var at: Vector3 = (c[0] as Vector3) / float(c[2])
		if placed.any(func(o: Vector3) -> bool: return Vector2(o.x - at.x, o.z - at.z).length() < 17.0):
			continue
		placed.append(at)
		var tint: Vector3 = (c[1] as Vector3) / float(c[2])
		var hue := Color(tint.x, tint.y, tint.z)
		if placed.size() % 3 == 2: # every third belongs to the pawnshop yellow between the green shop names, or it is all one green
			hue = Color(1.0, 0.6, 0.16)
		hue.s = clampf(hue.s * 1.3, 0.0, 0.92)
		hue.v = 1.0
		var l := OmniLight3D.new()
		# out over the water: a sign flat against its wall lights the wall
		l.position = Vector3(move_toward(at.x, -125.0, 3.0), clampf(at.y, 2.5, 6.0), at.z)
		l.light_color = hue
		l.light_energy = 5.0
		l.light_size = 0.7 # a sign is as wide as a door: so is its glint in the water
		l.omni_range = DRAIN_REACH
		l.omni_attenuation = 0.9
		l.light_specular = 0.5
		l.light_volumetric_fog_energy = 0.6
		l.light_cull_mask = 0xFFFFF & ~(1 << 10) # he brings his own light
		l.distance_fade_enabled = true
		l.distance_fade_begin = 38.0
		l.distance_fade_length = 14.0
		l.add_to_group("look_drain")
		city.add_child(l)

static func _average(tex: Texture2D) -> Color:
	if tex == null:
		return Color(0.4, 0.6, 1.0)
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.resize(8, 8, Image.INTERPOLATE_BILINEAR)
	var sum := Color(0, 0, 0)
	for y in 8:
		for x in 8:
			sum += img.get_pixel(x, y)
	sum /= 64.0
	# push towards a clean hue: an average of a busy poster is mud
	sum.s = minf(1.0, sum.s * 1.6)
	sum.v = 1.0
	return sum

static func _spill(city: Node, cells: Dictionary) -> void:
	var list: Array = cells.values()
	list.sort_custom(func(a: Array, b: Array) -> bool: return float(a[2]) > float(b[2]))
	for i in mini(SPILL_LIGHTS, list.size()):
		var c: Array = list[i]
		var area: float = c[2]
		var tint: Vector3 = (c[1] as Vector3) / area
		var l := OmniLight3D.new()
		l.position = (c[0] as Vector3) / area
		l.light_color = Color(tint.x, tint.y, tint.z)
		l.light_energy = clampf(0.7 + area * 0.25, 0.8, 2.2)
		l.omni_range = 9.5
		l.omni_attenuation = 1.1
		l.light_specular = 0.12
		l.add_to_group("look_spill") # strongest first: lower tiers hide the tail
		l.light_volumetric_fog_energy = 0.4
		l.distance_fade_enabled = true
		l.distance_fade_begin = 45.0
		l.distance_fade_length = 18.0
		city.add_child(l)
