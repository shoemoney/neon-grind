class_name Outfit
extends RefCounted
## What makes two people with the same sculpt different: clothes, hair and skin colours, build, and
## things worn on the head and back. Every enemy class also carries one big shape you can name from
## across the street. All of it follows from the person number, so it never changes under you.

const SHADER := "res://player/character.gdshader"
const FIT := "res://assets/models/chars/fit.json"
const MAGENTA := Color("ff2e88")
const AMBER := Color("ffb020")
const GOLD := Color("d9a441")

## top colours, trouser colours, hair colours; the first entry of each is the sculpt's own paint (alpha 0)
const OWN := Color(1, 1, 1, 0)
const WARDROBE: Dictionary = {
	"ped": [[OWN, Color("b8323a"), Color("2f7fae"), Color("d9d4c8"), Color("6a4fa3"), Color("2f8f6b"), Color("e07a2c"), Color("31343d")],
		[OWN, Color("39435c"), Color("5b4a3a"), Color("6b6f78")], [OWN, Color("2a1c16"), Color("b34a6e"), Color("c9a463"), Color("6d3418")]],
	"ped2": [[OWN, Color("7c2f33"), Color("2c4a6e"), Color("8a7a55"), Color("3f5f49"), Color("a9acb0"), Color("a85a24"), Color("23252c")],
		[OWN, Color("2f3f63"), Color("6e5b41"), Color("26272c")], [OWN]],
	"ped3": [[OWN, Color("70463a"), Color("5c6470"), Color("8f7640"), Color("3d5670"), Color("6d3b4c")],
		[OWN, Color("3a4150"), Color("4e4a44")], [OWN, Color("4a4038"), Color("8d8a86"), Color("241e1b")]],
	"ped4": [[OWN, Color("8c3a3a"), Color("365a7d"), Color("b89f78"), Color("4c6b52"), Color("5d4377"), Color("26282f")],
		[OWN, Color("41384c"), Color("5a4634")], [OWN, Color("a3714c"), Color("b98f66"), Color("a8593e"), Color("c9c2b8")]],
	"brawler": [[OWN, Color("2a2c34"), Color("4d2633"), Color("6d6f74")], [OWN, Color("26282e"), Color("3a4458"), Color("4c3c34")], [OWN]],
	"gunner": [[OWN, Color("22222a"), Color("4b2448"), Color("6e5644")], [OWN, Color("2a2c33"), Color("4a4032")], [OWN, Color("6e2348"), Color("8a7a6a")]],
	"rider": [[OWN, Color("3a2550"), Color("4a1f33"), Color("2b3b48")], [OWN, Color("3b3440"), Color("5b5d66")], [OWN, Color("4fb0c9"), Color("8e6bd0"), Color("d8d3cc")]],
	"brute": [[OWN, Color("4a2a34"), Color("4c4f58")], [OWN, Color("3d3a44"), Color("4a4640")], [OWN]],
	"thug": [[OWN, Color("3a2230"), Color("2c3038")], [OWN, Color("35363e"), Color("514534")], [OWN]],
	"enforcer": [[OWN, Color("26335c"), Color("35405e")], [OWN], [OWN]],
}
const SKIN: PackedColorArray = [Color(1, 1, 1), Color(0.86, 0.76, 0.7), Color(0.66, 0.52, 0.44), Color(1, 0.95, 0.9), Color(0.5, 0.38, 0.32)]
## Crew colour on the silhouette: [colour, strength].
const EDGE: Dictionary = {"brawler": [MAGENTA, 0.24], "thug": [MAGENTA, 0.24], "gunner": [Color("ff5a3c"), 0.24], "rider": [Color("a04dff"), 0.27],
	"brute": [Color("ff2e5e"), 0.28], "enforcer": [AMBER, 0.2]}
## Worn things to choose from; "" is nothing. "always" is the class shape.
const WORN: Dictionary = {
	"ped": [["", "phones", "visor", "pack", "phones", "sling"], []],
	"ped2": [["pack", "phones", "", "shades", "sling", "pack"], []],
	"ped3": [["cap", "", "shades", "cap", "sling"], []],
	"ped4": [["", "sling", "shades", "phones", "sling", "pack"], []],
	"brawler": [["", "cap", "shades"], ["spikes"]],
	"thug": [[""], ["spikes"]],
	"gunner": [["", "visor"], ["rifle"]],
	"rider": [["", "phones", "visor"], ["ribbons"]],
	"brute": [[""], ["stacks", "spikes"]],
	"enforcer": [[""], ["radio"]],
	"boss": [[""], ["mantle"]],
}

const CLASS_SHAPES: PackedStringArray = ["spikes", "rifle", "stacks", "radio", "mantle"]

## Worn on the trunk: these bend with the cloth below them. The rest rides one bone.
const SKINNED: PackedStringArray = ["pack", "sling", "rifle", "stacks", "radio", "mantle"]

static var _materials: Dictionary = {}
static var _skins: Dictionary = {}
static var _meshes: Dictionary = {}
static var _fit: Dictionary = {}
static var _paint: Array[StandardMaterial3D] = []


static func has(kind: String) -> bool:
	return WARDROBE.has(kind)


static func fit(kind: String) -> Dictionary:
	if _fit.is_empty() and FileAccess.file_exists(FIT):
		_fit = JSON.parse_string(FileAccess.get_file_as_string(FIT))
	return _fit.get(kind, {})


## The look numbers of a person: indices into the wardrobe, plus build. Neighbouring numbers never
## share a top, and the whole outfit repeats only after hundreds of people.
static func pick(kind: String, person: int) -> Dictionary:
	var sets: Array = WARDROBE.get(kind, [[OWN], [OWN], [OWN]])
	var worn: Array = WORN.get(kind, [[""], []])
	var n := absi(person)
	var tops: int = (sets[0] as Array).size()
	return {
		"top": n % tops,
		"legs": (n / 2 + n / tops) % (sets[1] as Array).size(),
		"hair": (n * 2 + n / tops) % (sets[2] as Array).size(),
		"skin": [0, 1, 0, 2, 3, 0, 4][n % 7] if kind in ["ped", "ped2", "ped4", "gunner"] else 0,
		"worn": (worn[0] as Array)[(n + n / tops) % (worn[0] as Array).size()],
		"tall": 0.955 + 0.09 * fposmod(n * 0.618034 + 0.2, 1.0),
		"wide": 0.97 + 0.07 * fposmod(n * 0.754878 + 0.5, 1.0),
	}


## Swap the sculpt's plain material for the shared character shader. On the mesh, not the instance:
## it is the same for everybody of that kind.
static func apply_material(mesh: MeshInstance3D, kind: String) -> void:
	if not _materials.has(kind):
		var source := mesh.mesh.surface_get_material(0) as StandardMaterial3D
		var shader: Shader = load(SHADER) if ResourceLoader.exists(SHADER) else null
		var zones := "res://assets/models/chars/%s_zones.png" % kind
		if source == null or shader == null or not ResourceLoader.exists(zones):
			return
		var m := ShaderMaterial.new()
		m.resource_name = kind
		m.shader = shader
		m.set_shader_parameter("albedo_tex", source.albedo_texture)
		m.set_shader_parameter("normal_tex", source.normal_texture)
		m.set_shader_parameter("orm_tex", source.roughness_texture)
		m.set_shader_parameter("zone_tex", load(zones))
		if source.emission_enabled:
			m.set_shader_parameter("emit_tex", source.emission_texture)
			m.set_shader_parameter("glow_energy", 3.0 if kind == "enforcer" else 1.5)
		var mean: Dictionary = fit(kind).get("mean", {})
		m.set_shader_parameter("zone_mean", Vector3(mean.get("top", 0.1), mean.get("legs", 0.1), mean.get("hair", 0.1)))
		_materials[kind] = m
	mesh.mesh.surface_set_material(0, _materials[kind])


static func colour(mesh: MeshInstance3D, kind: String, look: Dictionary) -> void:
	var sets: Array = WARDROBE[kind]
	mesh.set_instance_shader_parameter("top_tint", _tint(sets[0][look.top]))
	mesh.set_instance_shader_parameter("legs_tint", _tint(sets[1][look.legs]))
	mesh.set_instance_shader_parameter("hair_tint", _tint(sets[2][look.hair]))
	mesh.set_instance_shader_parameter("skin_tone", SKIN[look.skin])
	if EDGE.has(kind):
		var e: Array = EDGE[kind]
		mesh.set_instance_shader_parameter("edge", Color(e[0], e[1]))


static func _tint(c: Color) -> Color:
	# dyed, not repainted: darker than the swatch, and the sculpt's own dirt and piping show through
	return c if c.a == 0.0 else Color(c.lerp(Color(c.v, c.v, c.v), 0.12) * 0.72, 0.8)


## The bones a skinned item hangs on, as the skin of its mesh.
static func skin(kind: String, skeleton: Skeleton3D) -> Skin:
	if not _skins.has(kind):
		var s := Skin.new()
		for bone: String in fit(kind).map.bones:
			s.add_named_bind(bone, skeleton.get_bone_global_rest(skeleton.find_bone(bone)).affine_inverse())
		_skins[kind] = s
	return _skins[kind]


## Everything this person wears: [[bone, mesh, item], ...] built in model space. An empty bone means
## the mesh carries skin weights of its own.
static func worn(kind: String, look: Dictionary) -> Array:
	var out: Array = []
	var f := fit(kind)
	if f.is_empty():
		return out
	var items: Array = [look.get("worn", "")]
	items.append_array((WORN.get(kind, [[], []]) as Array)[1])
	for item: String in items:
		if item == "" or item == "ribbons":
			continue
		var bone := "chest"
		if item in ["cap", "visor", "shades", "phones"]:
			bone = "head"
		elif item == "spikes":
			bone = "upper_arm.L"
		var hue := int(look.get("top", 0)) % 4
		if item in SKINNED:
			bone = ""
		var key := "%s/%s/%d" % [kind, item, hue]
		if not _meshes.has(key):
			_meshes[key] = _build(item, f, hue, bone == "")
		out.append([bone, _meshes[key], item])
	return out


## Build every hat, bag and collar now, about 0.3 s in all. For a loading screen: otherwise each is
## built when the first person wearing it appears (5 to 10 ms for a pack, the Baron's fur 65).
static func warm() -> void:
	for kind: String in WORN:
		for person in 24:
			worn(kind, pick(kind, person))


# ---------------------------------------------------------------- meshes
# Three shared materials (cloth, metal, light); colour lives in the vertices.

const CLOTH := 0
const METAL := 1
const LIGHT := 2


static func paint(which: int) -> StandardMaterial3D:
	if _paint.is_empty():
		for i in 3:
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = [0.82, 0.36, 0.5][i]
			m.metallic = [0.0, 0.4, 0.0][i]
			if i == LIGHT:
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_paint.append(m)
	return _paint[which]


## Collects shapes per material and turns them into one mesh.
class Maker:
	var tools: Dictionary = {}
	## Points that are meant to lie on the body; kept on the mesh so tests can measure the fit.
	var touch := PackedVector3Array()
	## Everything made while this is set is moved by it: packs are built upright and leaned on the back.
	var seat := Transform3D.IDENTITY

	## Set for skinned items: every point takes the weights of the cloth nearest to it ...
	var fit: Dictionary = {}
	## ... unless this is set: then the whole piece moves as one, stiffly.
	var stiff := PackedFloat32Array()
	## Set for a pack: it bends as the spine does at each height between these two, not at all sideways.
	var spine := Vector2.ZERO
	var _grips: Array[PackedFloat32Array] = []

	func grip(p: Vector3) -> PackedFloat32Array:
		if spine != Vector2.ZERO:
			return Outfit._weights(fit, Vector3(0, clampf(p.y, spine.x, spine.y), 9.0))
		return stiff if not stiff.is_empty() else Outfit._weights(fit, p)

	func meet(p: Vector3) -> void:
		touch.append(p)
		if not fit.is_empty():
			_grips.append(grip(p))

	func lay(points: Array) -> void:
		for p: Vector3 in points:
			meet(seat * p)

	func tool(which: int) -> SurfaceTool:
		if not tools.has(which):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[which] = st
		return tools[which]

	## A skin over rows of points; every row has the same number.
	func loft(which: int, color: Color, rows: Array, closed: bool = false) -> void:
		var st := tool(which)
		if seat != Transform3D.IDENTITY:
			rows = rows.map(func(row: PackedVector3Array) -> PackedVector3Array: return seat * row)
		var wide: int = (rows[0] as PackedVector3Array).size()
		var normals: Array = []
		for r in rows.size():
			var line := PackedVector3Array()
			for c in wide:
				var left: Vector3 = rows[r][(c - 1 + wide) % wide if closed else maxi(c - 1, 0)]
				var right: Vector3 = rows[r][(c + 1) % wide if closed else mini(c + 1, wide - 1)]
				var n := (right - left).cross((rows[mini(r + 1, rows.size() - 1)][c] as Vector3) - (rows[maxi(r - 1, 0)][c] as Vector3))
				line.append(n.normalized() if n.length_squared() > 1e-12 else Vector3.UP)
			normals.append(line)
		var held: Array = []
		if not fit.is_empty():
			for row: PackedVector3Array in rows:
				held.append(Array(row).map(grip))
		for r in rows.size() - 1:
			for c in (wide if closed else wide - 1):
				var d := (c + 1) % wide
				for at: Array in [[r, c], [r + 1, c], [r + 1, d], [r, c], [r + 1, d], [r, d]]:
					st.set_color(color)
					st.set_normal(normals[at[0]][at[1]])
					if not held.is_empty():
						_hang(st, held[at[0]][at[1]])
					st.add_vertex(rows[at[0]][at[1]])

	## The four strongest of the trunk's bones, for the next vertex.
	func _hang(st: SurfaceTool, w: PackedFloat32Array) -> void:
		var order := range(w.size())
		order.sort_custom(func(a: int, b: int) -> bool: return w[a] > w[b])
		var total := w[order[0]] + w[order[1]] + w[order[2]] + w[order[3]]
		st.set_bones(PackedInt32Array(order.slice(0, 4)))
		st.set_weights(PackedFloat32Array([w[order[0]] / total, w[order[1]] / total, w[order[2]] / total, w[order[3]] / total]))

	## Rounded box: a superellipsoid, soft like a stuffed bag.
	func pillow(which: int, color: Color, at: Vector3, size: Vector3, turn: Basis = Basis.IDENTITY, square: float = 0.35) -> void:
		var rows: Array = []
		for i in 9:
			var v := lerpf(-PI * 0.5, PI * 0.5, i / 8.0)
			var row := PackedVector3Array()
			for k in 16:
				var u := TAU * k / 16.0
				var p := Vector3(_p(cos(v), square) * _p(cos(u), square), _p(sin(v), square), _p(cos(v), square) * _p(sin(u), square))
				row.append(at + turn * (p * size * 0.5))
			rows.append(row)
		loft(which, color, rows, true)

	func _p(x: float, e: float) -> float:
		return signf(x) * pow(absf(x), e)

	func tube(which: int, color: Color, points: PackedVector3Array, radius: float, end: float = -1.0, sides: int = 8, lids: bool = true) -> void:
		var rows: Array = []
		for i in points.size():
			var dir := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
			var x := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.UP).normalized()
			var y := dir.cross(x)
			var r := lerpf(radius, end if end >= 0.0 else radius, i / float(points.size() - 1))
			var row := PackedVector3Array()
			for k in sides:
				row.append(points[i] + (x * cos(TAU * k / sides) + y * sin(TAU * k / sides)) * r)
			rows.append(row)
		loft(which, color, rows, true)
		if not lids:
			return
		_lid(which, color, rows[0], points[0])
		_lid(which, color, rows[-1], points[-1])

	func _lid(which: int, color: Color, ring: PackedVector3Array, centre: Vector3) -> void:
		var st := tool(which)
		ring = seat * ring
		centre = seat * centre
		var n := (ring[1] - ring[0]).cross(ring[2] - ring[0]).normalized()
		var held := PackedFloat32Array() if fit.is_empty() else grip(centre)
		for k in ring.size():
			for p: Vector3 in [centre, ring[k], ring[(k + 1) % ring.size()]]:
				st.set_color(color)
				st.set_normal(n)
				if not fit.is_empty():
					_hang(st, held)
				st.add_vertex(p)

	## A flat strap along a path; `across` is its width direction at each point.
	func strap(which: int, color: Color, points: PackedVector3Array, across: PackedVector3Array) -> void:
		var rows: Array = []
		for i in points.size():
			rows.append(PackedVector3Array([points[i] - across[i], points[i] + across[i]]))
		loft(which, color, rows)

	func done() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for which: int in tools:
			(tools[which] as SurfaceTool).commit(mesh)
			mesh.surface_set_material(mesh.get_surface_count() - 1, Outfit.paint(which))
		mesh.set_meta("touch", touch)
		mesh.set_meta("grips", _grips)
		return mesh


## Height maps of the sculpt's trunk, measured by rig_cast.py: front and back give z at (x, y), over
## gives the height of the shoulder at (x, z).
static func _body(f: Dictionary, name: String, x: float, v: float) -> float:
	var map: Dictionary = f.map
	var xs: Array = map.x
	var vs: Array = map.z if name == "over" else map.y
	var i := clampf(inverse_lerp(float(xs[0]), float(xs[-1]), x), 0.0, 1.0) * (xs.size() - 1)
	var k := clampf(inverse_lerp(float(vs[0]), float(vs[-1]), v), 0.0, 1.0) * (vs.size() - 1)
	var a := mini(int(i), xs.size() - 2)
	var b := mini(int(k), vs.size() - 2)
	var grid: Array = map[name]
	return lerpf(lerpf(float(grid[a][b]), float(grid[a][b + 1]), k - b), lerpf(float(grid[a + 1][b]), float(grid[a + 1][b + 1]), k - b), i - a)


## How much each trunk bone (map.bones) moves the cloth nearest to a point.
static func _weights(f: Dictionary, p: Vector3) -> PackedFloat32Array:
	var map: Dictionary = f.map
	var name := "over"
	var v := p.z
	if p.y < _body(f, "over", p.x, p.z) - 0.05 or absf(p.z) > float(map.z[-1]):
		name = "front" if p.z < (_body(f, "front", p.x, p.y) + _body(f, "back", p.x, p.y)) * 0.5 else "back"
		v = p.y
	var xs: Array = map.x
	var vs: Array = map.z if name == "over" else map.y
	var i := clampf(inverse_lerp(float(xs[0]), float(xs[-1]), p.x), 0.0, 1.0) * (xs.size() - 1)
	var k := clampf(inverse_lerp(float(vs[0]), float(vs[-1]), v), 0.0, 1.0) * (vs.size() - 1)
	var a := mini(int(i), xs.size() - 2)
	var b := mini(int(k), vs.size() - 2)
	var grid: Array = map[name + "_w"]
	var out := PackedFloat32Array()
	for n in (map.bones as Array).size():
		out.append(lerpf(lerpf(float(grid[a][b][n]), float(grid[a][b + 1][n]), k - b), lerpf(float(grid[a + 1][b][n]), float(grid[a + 1][b + 1][n]), k - b), i - a))
	return out


## The hindmost point of the back under a rigid pack of this half width between two heights.
static func _rear(f: Dictionary, half: float, y0: float, y1: float) -> float:
	var z := -9.0
	for i in 5:
		for k in 5:
			z = maxf(z, _body(f, "back", lerpf(-half, half, i / 4.0), lerpf(y0, y1, k / 4.0)))
	return z


static func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func _build(item: String, f: Dictionary, hue: int, skinned: bool) -> ArrayMesh:
	var m := Maker.new()
	if skinned:
		m.fit = f
	var eye: Dictionary = f.eye
	var brow: Dictionary = f.brow
	var high: Dictionary = f.torso.high
	var mid: Dictionary = f.torso.mid
	var low: Dictionary = f.torso.low
	var tall: float = f.height
	var cloth: Color = [Color("3a3f4a"), Color("7d3a34"), Color("3f5a6e"), Color("8a7548")][hue]
	var neon: Color = [Color("19c8ff"), Color("ff7ad0"), Color("7dff9a"), Color("ffc04d")][hue]
	var hw: float = brow.w
	var hz := (float(brow.front) + float(brow.back)) * 0.5
	var hd := (float(brow.back) - float(brow.front)) * 0.5
	match item:
		"cap":
			var base: float = eye.y + 0.038
			var rise: float = float(f.top) - base + 0.012
			var rows: Array = []
			for i in 8:
				var v := PI * 0.5 * i / 7.0
				var row := PackedVector3Array()
				for k in 24:
					var u := TAU * k / 24.0
					row.append(Vector3(sin(u) * (hw + 0.012) * pow(cos(v), 0.7), base + rise * sin(v), hz + cos(u) * (hd + 0.012) * pow(cos(v), 0.7)))
				rows.append(row)
			m.loft(CLOTH, cloth, rows, true)
			for k in [0, 6, 12, 18]:
				m.meet(rows[0][k])
			var peak: Array = []
			for i in 4:
				var out := i / 3.0
				var row := PackedVector3Array()
				for k in 11:
					var u := lerpf(-1.05, 1.05, k / 10.0)
					row.append(Vector3(sin(u) * (hw + 0.013), base + 0.006 - out * 0.022 - 0.02 * u * u * out, hz - cos(u) * (hd + 0.012) - out * 0.075 * cos(u * 0.9)))
				peak.append(row)
			m.loft(CLOTH, cloth.darkened(0.3), peak)
		"visor", "shades":
			var y: float = eye.y
			var ew: float = float(f.face) + 0.006
			var ez: float = float(eye.front) - 0.004
			var at := func(u: float, h: float, off: float) -> Vector3:
				return Vector3(sin(u * 1.45) * (ew + off), y + h, lerpf(ez - off, ez + 0.085, 1.0 - cos(u * 1.45)))
			if item == "visor":
				for band: Array in [[METAL, Color("23262e"), 0.017, 0.0], [LIGHT, neon.darkened(0.1), 0.007, 0.0025]]:
					var rows: Array = []
					for h: float in [-1.0, 1.0]:
						var row := PackedVector3Array()
						for k in 17:
							var u := lerpf(-1.0, 1.0, k / 16.0)
							row.append(at.call(u, h * float(band[2]) * (1.0 - 0.35 * u * u), band[3]))
						rows.append(row)
					m.loft(band[0], band[1], rows)
			else:
				# two lenses with a gap at the nose, deeper toward the cheek
				for s: float in [-1.0, 1.0]:
					var rows: Array = []
					for h in 5:
						var row := PackedVector3Array()
						for k in 9:
							var t := k / 8.0
							var round_ := pow(maxf(0.0, 1.0 - pow(absf(t * 2.0 - 1.0), 3.5)), 0.4)
							row.append(at.call(s * lerpf(0.09, 0.56, t), 0.004 + lerpf(-0.019, 0.013, h / 4.0) * round_, 0.002 * sin(PI * t)))
						rows.append(row)
					m.loft(METAL, Color("1b2230").lerp(neon, 0.12), rows)
				m.tube(METAL, Color("8a7a4a"), PackedVector3Array([at.call(-0.1, 0.01, 0.002), at.call(0.1, 0.01, 0.002)]), 0.0022)
			m.meet(at.call(0.0, 0.0, 0.0))
			for s: float in [-1.0, 1.0]:
				m.meet(at.call(s * 0.8, 0.008, 0.001))
				m.meet(Vector3(s * (minf(float(eye.w), hw) + 0.003), y + 0.014, hz + 0.02))
				m.tube(METAL, Color("2a2d35"), PackedVector3Array([at.call(s * 0.56, 0.01, 0.001), at.call(s * 0.95, 0.008, 0.001), Vector3(s * (minf(float(eye.w), hw) + 0.003), y + 0.014, hz + 0.02)]), 0.0028)
		"phones":
			var arc := PackedVector3Array()
			var ear: float = float(eye.y) - 0.012
			var side: float = float(eye.w) + 0.012
			for i in 17:
				var u := lerpf(-PI * 0.5, PI * 0.5, i / 16.0)
				arc.append(Vector3(sin(u) * side, ear + cos(u) * (float(f.top) + 0.012 - ear), hz + 0.012))
			m.tube(METAL, Color("22252c"), arc, 0.0095)
			m.meet(arc[8])
			for s: float in [-1.0, 1.0]:
				var c := Vector3(s * side, ear, hz + 0.012)
				m.meet(c - Vector3(s * 0.012, 0, 0))
				m.tube(CLOTH, Color("17191e"), PackedVector3Array([c - Vector3(s * 0.012, 0, 0), c + Vector3(s * 0.018, 0, 0)]), 0.043, 0.038, 16)
				m.tube(LIGHT, neon, PackedVector3Array([c + Vector3(s * 0.0182, 0, 0), c + Vector3(s * 0.0212, 0, 0)]), 0.028, 0.026, 16)
		"pack":
			var size := Vector3(0.29, 0.40, 0.17) * tall / 1.75
			_lean(m, f, size.x * 0.3, float(high.y) - size.y * 0.86, float(high.y) + size.y * 0.02)
			var at := Vector3(0, 0, size.z * 0.44)
			m.pillow(CLOTH, cloth, at, size)
			m.pillow(CLOTH, cloth.darkened(0.25), at + Vector3(0, -0.06, size.z * 0.42), Vector3(size.x * 0.78, size.y * 0.46, 0.08))
			m.tube(LIGHT, neon, PackedVector3Array([at + Vector3(-size.x * 0.24, 0.085, size.z * 0.5), at + Vector3(size.x * 0.24, 0.085, size.z * 0.5)]), 0.005)
			m.seat = Transform3D.IDENTITY
			m.spine = Vector2.ZERO
			_straps(m, cloth.darkened(0.45), f, 0.055 * tall)
		"sling":
			var path := PackedVector3Array()
			var across := PackedVector3Array()
			for i in 25:
				var u := TAU * i / 24.0
				var level := lerpf(float(low.y), float(high.y) + 0.035, 0.5 + 0.5 * sin(u))
				var k := inverse_lerp(float(low.y), float(high.y), level)
				var width := lerpf(float(low.w), float(high.w) * 0.72, clampf(k, 0.0, 1.0)) + 0.012
				var front := lerpf(float(low.front), float(high.front), k) - 0.014
				var back := lerpf(float(low.back), float(high.back), k) + 0.014
				var p := Vector3(sin(u) * width, level, (front + back) * 0.5 - cos(u) * (back - front) * 0.5)
				# lie on the cloth in front and behind; over the shoulder and under the arm keep the loop
				var flat := smoothstep(0.92, 0.6, absf(sin(u)))
				p.z = lerpf(p.z, _body(f, "front", p.x, level) - 0.007 if cos(u) > 0.0 else _body(f, "back", p.x, level) + 0.007, flat)
				if sin(u) > 0.6:
					p.y = lerpf(p.y, _body(f, "over", p.x, p.z) + 0.006, smoothstep(0.6, 0.95, sin(u)))
				path.append(p)
				if i % 3 == 0:
					m.meet(p)
				across.append(Vector3(-cos(u) * 0.012, 0.019, 0.0))
			m.strap(CLOTH, cloth.darkened(0.4), path, across)
			var bag := Vector3(-0.09, float(low.y) + 0.02, _rear(f, 0.13, float(low.y) - 0.06, float(low.y) + 0.1) + 0.046)
			m.stiff = m.grip(bag)
			m.pillow(CLOTH, cloth, bag, Vector3(0.27, 0.19, 0.1), Basis(Vector3.BACK, 0.25))
		"spikes":
			# scrap-metal plates lapped down the outside of the left upper arm, hammered to its real shape
			var limb: Dictionary = f.arm
			var skin: Array = limb.skin
			var last := skin.size() - 1
			var wide: int = (skin[0] as Array).size()
			var on := func(along: float, column: int) -> Vector3:
				var t := clampf(along, 0.0, 1.0) * last
				var a := mini(int(t), last - 1)
				return _v3(skin[a][column]).lerp(_v3(skin[a + 1][column]), t - a)
			var bone := func(along: float) -> Vector3:
				var t := clampf(along, 0.0, 1.0) * last
				var a := mini(int(t), last - 1)
				return _v3(limb.axis[a]).lerp(_v3(limb.axis[a + 1]), t - a)
			var big := _v3(limb.axis[last]).distance_to(_v3(limb.axis[0])) / 0.21
			for plate in 3:
				var rows: Array = []
				for i in 5:
					var t := i / 4.0
					var along := 0.06 + plate * 0.235 + t * 0.3
					var row := PackedVector3Array()
					# each plate stands off a little more toward its lower edge, over the next one
					var lift := (0.007 + 0.011 * t + (2 - plate) * 0.002) * big
					for column in wide:
						var p: Vector3 = on.call(along, column)
						row.append(p + (p - (bone.call(along) as Vector3)).normalized() * lift)
						if column % 4 == 2 and i == 0:
							m.meet(row[column])
					rows.append(row)
				m.loft(METAL, [Color("77717f"), Color("635d6b"), Color("565060")][plate], rows)
				m.tube(METAL, Color("a39dac"), PackedVector3Array(rows[4]), 0.004, -1.0, 5)
				var along_spike := 0.2 + plate * 0.235
				var foot: Vector3 = on.call(along_spike, wide / 2)
				var out: Vector3 = (foot - (bone.call(along_spike) as Vector3)).normalized()
				foot += out * 0.012 * big
				var lean := (out - ((bone.call(1.0) as Vector3) - (bone.call(0.0) as Vector3)).normalized() * 0.25).normalized()
				m.tube(METAL, Color("d5d0dc"), PackedVector3Array([foot, foot + lean * 0.03 * big, foot + lean * (0.095 - plate * 0.012) * big]), 0.016 * big, 0.0015, 8)
		"rifle":
			_lean(m, f, 0.09, float(high.y) - 0.24, float(high.y) + 0.06, false)
			var c := Vector3(0.02, 0.03, 0.028)
			var turn := Basis(Vector3.BACK, -0.62)
			var along := func(a: float, off: Vector3) -> Vector3: return c + turn * (Vector3(0, a, 0) + off)
			m.pillow(METAL, Color("2b2830"), c, Vector3(0.075, 0.42, 0.055), turn, 0.3)
			m.tube(METAL, Color("17161b"), PackedVector3Array([along.call(0.18, Vector3.ZERO), along.call(0.78, Vector3.ZERO)]), 0.017, 0.015)
			m.tube(METAL, Color("3a3640"), PackedVector3Array([along.call(0.68, Vector3.ZERO), along.call(0.8, Vector3.ZERO)]), 0.026)
			m.pillow(CLOTH, Color("4a2c20"), along.call(-0.36, Vector3(0.022, 0, 0)), Vector3(0.12, 0.3, 0.045), turn, 0.4)
			m.tube(METAL, Color("121217"), PackedVector3Array([along.call(-0.02, Vector3(-0.065, 0, 0)), along.call(0.24, Vector3(-0.065, 0, 0))]), 0.024)
			m.tube(LIGHT, Color("ff5a3c"), PackedVector3Array([along.call(0.24, Vector3(-0.065, 0, 0)), along.call(0.246, Vector3(-0.065, 0, 0))]), 0.02)
		"stacks":
			# engine on his back: two hot exhausts higher than his head
			_lean(m, f, 0.15, float(high.y) - 0.3, float(high.y) + 0.08)
			var c := Vector3(0, 0.01, 0.112)
			m.pillow(METAL, Color("37333d"), c, Vector3(0.46, 0.46, 0.24), Basis.IDENTITY, 0.35)
			for i in 4:
				m.tube(METAL, Color("1d1b21"), PackedVector3Array([c + Vector3(-0.15, -0.12 + i * 0.075, 0.125), c + Vector3(0.15, -0.12 + i * 0.075, 0.125)]), 0.014)
			for s: float in [-1.0, 1.0]:
				var foot := c + Vector3(s * 0.17, 0.12, 0.03)
				m.tube(METAL, Color("6d6875"), PackedVector3Array([foot, foot + Vector3(s * 0.02, 0.3, 0.02), foot + Vector3(s * 0.07, 0.52, 0.05)]), 0.052, 0.058, 12)
				m.tube(LIGHT, Color("ff3f77"), PackedVector3Array([foot + Vector3(s * 0.066, 0.50, 0.048), foot + Vector3(s * 0.071, 0.526, 0.05)]), 0.06, 0.05, 12)
			m.seat = Transform3D.IDENTITY
			m.spine = Vector2.ZERO
			_straps(m, Color("241f28"), f, 0.085 * tall)
		"radio":
			# patrol pack: light bar and whip aerial
			_lean(m, f, 0.12, float(high.y) - 0.22, float(high.y) + 0.09)
			var c := Vector3(0, 0.01, 0.056)
			m.pillow(METAL, Color("1c2338"), c, Vector3(0.3, 0.33, 0.12), Basis.IDENTITY, 0.3)
			m.pillow(METAL, Color("11141f"), c + Vector3(0, -0.02, 0.06), Vector3(0.2, 0.2, 0.05), Basis.IDENTITY, 0.3)
			m.tube(LIGHT, AMBER, PackedVector3Array([c + Vector3(-0.115, 0.125, 0.066), c + Vector3(0.115, 0.125, 0.066)]), 0.013)
			var root := c + Vector3(0.12, 0.14, 0.02)
			m.tube(METAL, Color("0d0f15"), PackedVector3Array([root, root + Vector3(0.012, 0.28, 0.02), root + Vector3(0.05, 0.56, 0.07)]), 0.008, 0.003)
			m.tube(LIGHT, AMBER, PackedVector3Array([root + Vector3(0.05, 0.555, 0.069), root + Vector3(0.053, 0.58, 0.072)]), 0.009)
			# reflective number plate
			m.pillow(LIGHT, Color("c9d4ea").darkened(0.35), c + Vector3(0, -0.02, 0.087), Vector3(0.13, 0.045, 0.006), Basis.IDENTITY, 0.2)
		"mantle":
			_mantle(m, f)
	return m.done()


## Lean a rigid pack on the back: where its front panel (local z = 0, y up from its middle) comes to lie.
static func _lean(m: Maker, f: Dictionary, half: float, low: float, top: float, soft: bool = true) -> void:
	# try it a little lower and at a few angles: the seat that lies flattest, below a hood if there is one
	var third := (top - low) / 3.0
	var best := INF
	for drop in 7:
		var middle := (top + low) * 0.5 - drop * 0.01 * float(f.height)
		var back := PackedFloat32Array()
		for i in 9:
			var y := middle + (top - low) * (i / 8.0 - 0.5)
			back.append(_rear(f, half, y - 0.005, y + 0.005))
		for tilt in 17:
			var slope := (tilt - 8) * 0.06
			var z := -9.0
			for i in 9:
				z = maxf(z, back[i] - slope * (top - low) * (i / 8.0 - 0.5))
			var loose := drop * 0.003
			for i in 9:
				loose += (z + slope * (top - low) * (i / 8.0 - 0.5) - back[i]) / 9.0
			if loose < best:
				best = loose
				# a little into the cloth: a heavy pack presses in
				m.seat = Transform3D(Basis(Vector3.RIGHT, atan(slope)), Vector3(0, middle, z - 0.01))
	if soft:
		m.spine = Vector2(m.seat.origin.y - third, m.seat.origin.y + third)
	else:
		# one stiff piece that goes where the back under it goes
		var hold := PackedFloat32Array([0, 0, 0, 0, 0, 0])
		for p: Vector3 in [Vector3(-half * 0.8, 0, 0), Vector3(half * 0.8, 0, 0), Vector3(0, third, 0), Vector3(0, -third, 0)]:
			var w := _weights(f, m.seat * p)
			for n in 6:
				hold[n] += w[n] * 0.25
		m.stiff = hold
	m.lay([Vector3(-half * 0.8, 0, 0), Vector3(half * 0.8, 0, 0), Vector3(0, third, 0), Vector3(0, -third, 0)])


## Two shoulder straps from the top of a pack over to the front, lying on the cloth all the way.
static func _straps(m: Maker, color: Color, f: Dictionary, x: float) -> void:
	var tall: float = f.height
	var zs: Array = f.map.z
	for s: float in [-1.0, 1.0]:
		var path := PackedVector3Array()
		var peak: float = -9.0
		var crest := 0.0
		for k in 9:
			var z := lerpf(float(zs[1]), float(zs[-2]), k / 8.0)
			if _body(f, "over", s * x, z) > peak:
				peak = _body(f, "over", s * x, z)
				crest = z
		for k in 7: # up the back
			var y := lerpf(0.72 * tall, peak - 0.02, k / 6.0)
			path.append(Vector3(s * x, y, _body(f, "back", s * x, y) + 0.008))
		path.append(Vector3(s * x, peak + 0.008, crest))
		for k in 9: # and down the chest, drifting toward the armpit
			var y := lerpf(peak - 0.02, 0.69 * tall, k / 8.0)
			var out := s * (x + 0.012 * tall * k / 8.0)
			path.append(Vector3(out, y, _body(f, "front", out, y) - 0.008))
		for pass_ in 2: # webbing bridges hollows, it does not fall into them
			for i in range(1, path.size() - 1):
				path[i] = path[i] * 0.5 + (path[i - 1] + path[i + 1]) * 0.25
		var across := PackedVector3Array()
		for i in path.size():
			across.append(Vector3(0.019, 0, 0))
			if i % 3 == 1:
				m.meet(path[i])
		m.strap(CLOTH, color, path, across)


## The Baron's wolf-grey fur collar with gold clasps and epaulettes: a silhouette nobody else has.
static func _mantle(m: Maker, f: Dictionary) -> void:
	var high: Dictionary = f.torso.high
	var tall: float = f.height
	var cz := (float(high.front) + float(high.back)) * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# a thick pelt lying over collar and shoulders, open at the throat
	var skin := func(u: float, out: float) -> Vector3:
		var rx := lerpf(0.07, 0.225, out) * tall / 1.95
		var rz := lerpf(0.074, 0.188, out) * tall / 1.95
		var front := smoothstep(1.35, 0.5, minf(u, TAU - u))
		var y := lerpf(0.874, 0.826, pow(out, 1.6)) * tall + 0.045 * sqrt(sin(PI * clampf(out * 0.9 + 0.08, 0.0, 1.0))) - front * out * 0.055 * tall
		var z := cz - cos(u) * (rz + front * out * 0.015)
		# behind him it lies down on the coat
		return Vector3(sin(u) * rx, y, minf(z, _body(f, "back", sin(u) * rx, y) + 0.014) if cos(u) < 0.0 else z)
	var pelt: Array = []
	for r in 9:
		var row := PackedVector3Array()
		for c in 49:
			var p: Vector3 = skin.call(lerpf(0.44, TAU - 0.44, c / 48.0), minf(r / 7.0, 1.0))
			row.append(p if r < 8 else p + Vector3.DOWN * 0.05)
		pelt.append(row)
	m.loft(CLOTH, Color("3b3540"), pelt)
	for c in [4, 14, 24, 34, 44]:
		m.meet(pelt[6][c])
	# guard hairs, combed outward and down, lighter at the edge
	for ring in 9:
		var out := (ring + 0.3) / 8.6
		var count := 34 + ring * 5
		for i in count:
			var u := lerpf(0.44, TAU - 0.44, (i + rng.randf()) / count)
			var root: Vector3 = skin.call(u, out)
			var comb: Vector3 = ((skin.call(u, minf(out + 0.12, 1.12)) as Vector3) - root).normalized()
			var dir := (comb + Vector3.UP * lerpf(0.55, 0.1, out) + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.1, 0.1), rng.randf_range(-0.3, 0.3))).normalized()
			var size := rng.randf_range(0.038, 0.062)
			var grey := Color("4d4652").lerp(Color("b9b2bb"), clampf(out * 0.6 + rng.randf_range(-0.3, 0.45), 0.0, 1.0))
			m.stiff = PackedFloat32Array()
			m.stiff = m.grip(root)
			m.tube(CLOTH, grey, PackedVector3Array([root - dir * 0.012, root + dir * size * 0.5, root + dir * size + Vector3.DOWN * 0.012]), 0.0125, 0.0012, 3, false)
	for s: float in [-1.0, 1.0]:
		var at := Vector3(s * 0.108 * tall, 0.84 * tall, cz)
		at.y = _body(f, "over", at.x, cz) + 0.008
		m.stiff = PackedFloat32Array()
		m.stiff = m.grip(at)
		m.meet(at)
		m.pillow(METAL, GOLD, at, Vector3(0.12, 0.03, 0.15), Basis(Vector3.BACK, -s * 0.42), 0.6)
		for i in 9:
			var p := at + Vector3(s * 0.055, -0.02, (i - 4) * 0.016)
			m.tube(METAL, GOLD, PackedVector3Array([p, p + Vector3(s * 0.012, -0.065, 0)]), 0.006, 0.005, 5)
		m.pillow(METAL, GOLD, Vector3(s * 0.062, 0.792 * tall, float(high.front) - 0.022), Vector3(0.05, 0.05, 0.02), Basis.IDENTITY, 0.8)
