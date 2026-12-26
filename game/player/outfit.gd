class_name Outfit
extends RefCounted
## What makes two people with the same sculpt different: clothes, hair and skin colours, build, and
## things worn on the head and back. Every enemy class also carries one big shape you can name from
## across the street. All of it follows from the person number, so it never changes under you.

const Characters := preload("res://look/characters.gd")
const SHADER := "res://player/character.gdshader"
const FIT := "res://assets/models/chars/fit.json"
const GRAIN := "res://assets/models/chars/grain.png"
const BOAR := "res://assets/models/chars/boar.png"
const ON_HEAD: PackedStringArray = ["cap", "visor", "lamp", "shades", "phones", "snout", "goggles", "hood"]
const MAGENTA := Color("ff2e88")
const AMBER := Color("ffb020")
const GOLD := Color("d9a441")

## top colours, trouser colours, hair colours; the first entry of each is the sculpt's own paint (alpha 0)
const OWN := Color(1, 1, 1, 0)
const WARDROBE: Dictionary = {
	"ped": [[OWN, Color("b8323a"), Color("2f7fae"), Color("d9d4c8"), Color("6a4fa3"), Color("2f8f6b"), Color("e07a2c"), Color("31343d")],
		[OWN, Color("39435c"), Color("5b4a3a"), Color("6b6f78")], [OWN, Color("2a1c16"), Color("b34a6e"), Color("c9a463"), Color("6d3418")]],
	"ped2": [[Color("b23a34"), Color("cfc8ba"), Color("2f8f94"), Color("c99a35"), Color("5f8f4f"), Color("a9acb0"), Color("cf6a2c"), OWN],
		[OWN, Color("2b3550"), Color("4b3f33"), Color("26272c")], [OWN]],
	"ped3": [[Color("b08a5a"), Color("a5452f"), Color("c2793a"), Color("cfc6b2"), Color("7d8a4a"), OWN],
		[OWN, Color("2c313d"), Color("3b3833")], [OWN, Color("4a4038"), Color("8d8a86"), Color("241e1b")]],
	"ped4": [[Color("b5383a"), Color("d8cdb6"), Color("2f8a86"), Color("c9962f"), Color("8a4f94"), OWN, Color("7fa3c4")],
		[OWN, Color("2f2938"), Color("3f3226")], [OWN, Color("a3714c"), Color("b98f66"), Color("a8593e"), Color("c9c2b8")]],
	# the street cast: big flat colours, because at ten metres a person is three blocks of light and dark
	"ped5": [[OWN, Color("5a3826"), Color("d8cfb8"), Color("55603f"), Color("2b2d33"), Color("7a6a58")], [OWN], [OWN]],
	"ped6": [[OWN, Color("2c2f38"), Color("a9c4d4"), Color("8a2f35")], [OWN, Color("26407a"), Color("24262c"), Color("2f6b4a"), Color("c9a13c")], [OWN]],
	"ped7": [[OWN, Color("c7e23a"), Color("e8e6df"), Color("d23a34"), Color("27a5b8"), Color("f0c530")], [OWN], [OWN]],
	"ped8": [[OWN, Color("e6e0d4"), Color("26282f"), Color("c98f2f"), Color("8c3a4e"), Color("4d6b52")], [OWN],
		[OWN, Color("1d1716"), Color("d9b36a"), Color("5b3420"), Color("a9a4a0")]],
	"ped9": [[OWN, Color("26335c"), Color("6b2a3c"), Color("b3905e"), Color("30323a"), Color("e4dfd2")],
		[OWN, Color("26335c"), Color("6b2a3c"), Color("b3905e"), Color("30323a"), Color("e4dfd2")],
		[OWN, Color("e08a2a"), Color("b8323a"), Color("e8e2d2"), Color("2f7a5c")]],
	"ped10": [[OWN, Color("c23b3b"), Color("3f7a55"), Color("2f62a8"), Color("8463b5"), Color("33363f")], [OWN],
		[OWN, Color("e9e5da"), Color("2a2c33"), Color("d2553a"), Color("4a86b8")]],
	"ped11": [[OWN, Color("7a3f8c"), Color("2f6f8a"), Color("d8a23a"), Color("dcd6ca"), Color("3f6b45")], [OWN], [OWN]],
	"ped12": [[OWN, Color("8fb3c9"), Color("c9a27a"), Color("2b2f3a"), Color("b9596a"), Color("7f8f6a")], [OWN],
		[OWN, Color("3c7f8f"), Color("a83f5a"), Color("e6e0d6"), Color("5a4a8c")]],
	"ped13": [[OWN, Color("b3372f"), Color("d9b13a"), Color("3a4f9c"), Color("2d3038"), Color("9a968c")],
		[OWN, Color("b3372f"), Color("d9b13a"), Color("3a4f9c"), Color("2d3038"), Color("9a968c")], [OWN]],
	# without heads.glb only: with it the crew is dressed by crew.gd
	"brawler": [[Color("46607c"), Color("8a5a2b"), Color("7a2323"), Color("c79a2a")], [Color("2b2d33"), Color("3a4a66"), Color("5a5140")], [OWN]],
	"gunner": [[Color("5c2430"), Color("4d5a34"), Color("8a5226"), Color("34406b")], [Color("23252c"), OWN, Color("33302a")], [OWN, Color("6d3418"), Color("cfc6b4")]],
	"rider": [[Color("2c2a36"), Color("d8d4e4"), Color("b5482a"), Color("3f8fb0")], [Color("23222b"), OWN, Color("3b3440")], [OWN, Color("4fd0e9"), Color("a98ef0"), Color("f0ece2")]],
	"brute": [[Color("4a4d56"), Color("8c4a22"), Color("39423a")], [Color("2a2830"), OWN, Color("35332f")], [OWN]],
	"thug": [[Color("33363f"), Color("b9b2a2"), Color("5a3a24")], [Color("1b1c22"), Color("23242b"), OWN], [OWN]],
	"enforcer": [[Color("4a68b8"), Color("5d7cc4"), Color("3d58a0")], [Color("171d30")], [OWN]],
}
const SKIN: PackedColorArray = [Color(1, 1, 1), Color(0.86, 0.76, 0.7), Color(0.66, 0.52, 0.44), Color(1, 0.95, 0.9), Color(0.5, 0.38, 0.32)]
## Crew colour on the silhouette: [colour, strength].
const EDGE: Dictionary = {"brawler": [MAGENTA, 0.26], "thug": [MAGENTA, 0.26], "gunner": [Color("ff5a3c"), 0.34], "rider": [Color("a04dff"), 0.4],
	"brute": [Color("ff2e5e"), 0.36], "enforcer": [AMBER, 0.32]}
## Worn things to choose from; "" is nothing. "always" is the class shape.
const WORN: Dictionary = {
	"ped": [["umbrella", "phones", "visor", "pack", "umbrella", "sling"], []],
	"ped2": [["pack", "phones", "", "shades", "sling", "pack"], []],
	"ped3": [["cap", "", "shades", "cap", "sling"], []],
	"ped4": [["", "umbrella", "shades", "phones", "sling", "umbrella"], []],
	"ped5": [[""], []],
	"ped6": [[""], []],
	"ped7": [[""], ["crate"]],
	"ped8": [["sling", "", "shades"], []],
	"ped9": [["umbrella", "", "shades", "umbrella"], []],
	"ped10": [["pack", "", "pack"], []],
	"ped11": [["umbrella", "sling", "umbrella"], []],
	"ped12": [["sling", "umbrella", ""], []],
	"ped13": [["", "phones", ""], []],
	"brawler": [["", "cap", "shades"], ["chain"]],
	"thug": [[""], ["spikes"]],
	"gunner": [["", "visor"], ["rifle"]],
	"rider": [[""], ["ribbons", "batons", "lamp"]],
	"brute": [[""], ["stacks", "spikes"]],
	"enforcer": [[""], ["radio"]],
	"boss": [[""], ["mantle"]],
}

const CLASS_SHAPES: PackedStringArray = ["crate", "chain", "batons", "lamp", "spikes", "rifle", "stacks", "radio", "mantle"]

## Worn on the trunk: these bend with the cloth below them. The rest rides one bone.
const SKINNED: PackedStringArray = ["pack", "crate", "chain", "batons", "sling", "rifle", "stacks", "radio", "mantle", "scarf", "muffler"]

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
	return People.fit(kind) if not _fit.has(kind) and People.has(kind) else _fit.get(kind, {})


## The look numbers of a person: indices into the wardrobe, plus build. Neighbouring numbers never
## share a top, and the whole outfit repeats only after hundreds of people.
static func pick(kind: String, person: int) -> Dictionary:
	if Crew.has(kind) and not Crew.look(kind, person).is_empty():
		return Crew.pick(kind, person)
	return own(kind, person)


## The same for somebody who is one sculpt from head to foot, whatever his number stands for in crew.gd.
static func own(kind: String, person: int) -> Dictionary:
	var sets: Array = WARDROBE.get(kind, [[OWN], [OWN], [OWN]])
	var worn: Array = WORN.get(kind, [[""], []])
	var n := absi(person)
	if Crew.has(kind): # only some of these numbers are his own: the wardrobe still goes round all of it
		n += n / Crew.size(kind)
	var tops: int = (sets[0] as Array).size()
	return {
		"top": n % tops,
		# a suit is one cloth
		"legs": n % tops if kind in ["ped9", "ped13"] else (n / 2 + n / tops) % (sets[1] as Array).size(),
		"hair": (n * 2 + n / tops) % (sets[2] as Array).size(),
		"skin": [0, 1, 0, 2, 3, 0, 4][n % 7] if kind in ["ped", "ped2", "ped4", "ped8", "ped10", "gunner"] else 0,
		"worn": (worn[0] as Array)[(n + n / tops) % (worn[0] as Array).size()],
		"beat": 3.0 + 61.0 * fposmod(n * 0.618034, 1.0), # nobody blinks in step
		"tall": 0.955 + 0.09 * fposmod(n * 0.618034 + 0.2, 1.0),
		"wide": 0.97 + 0.07 * fposmod(n * 0.754878 + 0.5, 1.0),
	}


## Swap the sculpt's plain material for the shared character shader. On the mesh, not the instance:
## it is the same for everybody of that kind.
static func apply_material(mesh: MeshInstance3D, kind: String) -> void:
	if not _materials.has(kind) and Crew.ready() and not Crew.facts(kind).is_empty() and mesh.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR == 0:
		push_warning("Outfit: %s has no marks, run tools/crew.py" % kind)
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
		var lid: Array = fit(kind).get("lid", [])
		if not lid.is_empty(): # tools/faces.py --blink found his eyes
			m.set_shader_parameter("lid_colour", Color(lid[0], lid[1], lid[2]))
			m.set_shader_parameter("blinks", 1.0)
		if ResourceLoader.exists(GRAIN):
			m.set_shader_parameter("grain_tex", load(GRAIN))
			m.set_shader_parameter("grain", 1.0)
		if not Crew.facts(kind).is_empty(): # tools/crew.py marked arms, legs and head
			var high: Dictionary = fit(kind).torso.high
			m.set_shader_parameter("marked", 1.0)
			var arms: Array = Crew.facts(kind).get("arms", [])
			if arms.size() == 3:
				m.set_shader_parameter("flesh_colour", Vector3(arms[0], arms[1], arms[2]))
			m.set_shader_parameter("skin_mean", float(mean.get("skin", 0.15)))
			m.set_shader_parameter("print_at", Vector4(float(high.y) - 0.055 * float(fit(kind).height), 0.105 * float(fit(kind).height), (float(high.front) + float(high.back)) * 0.5, 0.0))
			m.set_shader_parameter("boar_tex", load(BOAR))
		_materials[kind] = m
	mesh.mesh.surface_set_material(0, _materials[kind])


## The material everybody with this sculpt wears, for a head on somebody else's shoulders.
static func material_of(kind: String) -> Material:
	if not _materials.has(kind):
		var scene := (load("res://assets/models/%s.glb" % kind) as PackedScene).instantiate()
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			if not mi.name.begins_with("Worn_"):
				apply_material(mi, kind)
		scene.free()
	return _materials.get(kind)


static func colour(mesh: MeshInstance3D, kind: String, look: Dictionary, on_head: bool = false) -> void:
	if People.has(kind):
		People.colour(mesh, kind, look)
		return
	if look.has("crew"):
		mesh.set_instance_shader_parameter("beat", float(look.beat))
		if EDGE.has(look.kind):
			mesh.set_instance_shader_parameter("edge", Color(EDGE[look.kind][0], EDGE[look.kind][1]))
		Crew.colour(mesh, look.crew, on_head)
		return
	var sets: Array = WARDROBE[kind]
	mesh.set_instance_shader_parameter("top_tint", _tint(sets[0][look.top]))
	mesh.set_instance_shader_parameter("legs_tint", _tint(sets[1][look.legs]))
	mesh.set_instance_shader_parameter("hair_tint", _tint(sets[2][look.hair]))
	mesh.set_instance_shader_parameter("skin_tone", SKIN[look.skin])
	mesh.set_instance_shader_parameter("beat", float(look.get("beat", 0.0)))
	if EDGE.has(kind):
		var e: Array = EDGE[kind]
		mesh.set_instance_shader_parameter("edge", Color(e[0], e[1]))


static func dye(c: Color) -> Color:
	return _tint(c)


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
	var made: Dictionary = look.get("crew", {}) # put together from two sculpts: hats fit the head, the rest the body
	var body: String = made.get("body", kind)
	var head: String = made.get("head", kind)
	if fit(body).is_empty():
		return out
	var items: Array = [look.get("worn", "")]
	items.append_array(made.wears if not made.is_empty() else (WORN.get(kind, [[], []]) as Array)[1])
	for item: String in items:
		if item in ["", "ribbons", "umbrella"]:
			continue
		var bone := "chest"
		if item in ON_HEAD:
			bone = "head"
		elif item == "spikes":
			bone = "upper_arm.L"
		var hue := int(look.get("top", 0)) % 4
		if item in SKINNED:
			bone = ""
		var on := head if bone == "head" else body
		var key := "%s/%s/%d" % [on, item, hue]
		if not _meshes.has(key):
			_meshes[key] = _build(item, fit(on), hue, bone == "", Crew.facts(on))
		out.append([bone, _meshes[key], item])
	return out


## Build every hat, bag and collar now, about 0.3 s in all. For a loading screen: otherwise each is
## built when the first person wearing it appears (5 to 10 ms for a pack, the Baron's fur 65).
static var breathe := Callable() ## main.gd, while the loading screen is up


static func warm() -> void:
	for kind: String in WORN:
		for person in 24:
			if not (People.CAST.has(kind) and People.ready()):
				worn(kind, pick(kind, person))
		if breathe.is_valid():
			await breathe.call()
	for who: String in (People.WHO if People.ready() else {}):
		for person in 12:
			worn(who, People.pick(who, person))
		if breathe.is_valid():
			await breathe.call()
	for who: String in (People.COATS if People.ready() else {}): # what somebody in a coat has round his neck, in all four cloths
		for person in 24:
			worn(who, Crew.wear(who, person, People.coat(who, person), person))
		if breathe.is_valid():
			await breathe.call()
	for kind: String in Crew.ROLES:
		for person in (Crew.size(kind) if Crew.has(kind) else 0):
			worn(kind, pick(kind, person))
			var made := Crew.look(kind, person)
			if not made.is_empty() and made.head != made.body:
				Crew.head_mesh(made.head)
			if breathe.is_valid():
				await breathe.call()


# ---------------------------------------------------------------- meshes
# Three shared materials (cloth, metal, light); colour lives in the vertices.

const CLOTH := 0
const METAL := 1
const LIGHT := 2
const FUR := 3 ## tufts of hair on cards, soft at the edges
const FUR_ART := "res://assets/models/chars/fur.png"


static func paint(which: int) -> StandardMaterial3D:
	if _paint.is_empty():
		for i in 4:
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = [0.82, 0.36, 0.5, 0.88][i]
			m.metallic = [0.0, 0.4, 0.0, 0.0][i]
			if i == LIGHT:
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			if i == FUR:
				m.albedo_texture = load(FUR_ART)
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				m.metallic_specular = 0.3
				m.disable_receive_shadows = true # card on card would show as hard dark patches
				m.rim_enabled = true # hair glows where the light comes through it
				m.rim = 0.35
				m.rim_tint = 0.5
			_paint.append(Characters.wear(m, "") if i != FUR else m)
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

	## A tuft: a bent card with one of the four pictures of FUR_ART on it, lit as the pelt under it is.
	func tuft(color: Color, points: PackedVector3Array, across: Vector3, lit: Vector3, which: int) -> void:
		var st := tool(FUR)
		var held := PackedFloat32Array() if fit.is_empty() else grip(points[0])
		var last := points.size() - 1
		for i in last:
			for at: Array in [[i, -1.0], [i + 1, -1.0], [i + 1, 1.0], [i, -1.0], [i + 1, 1.0], [i, 1.0]]:
				var k: int = at[0]
				var side: float = at[1]
				st.set_color(color)
				st.set_normal((lit + across * side * 0.2 / across.length()).normalized())
				st.set_uv(Vector2((which + 0.5 + side * 0.49) * 0.25, 1.0 - k / float(last)))
				if not held.is_empty():
					_hang(st, held)
				st.add_vertex(points[k] + across * side * lerpf(0.8, 1.15, k / float(last)))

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


static func _build(item: String, f: Dictionary, hue: int, skinned: bool, face: Dictionary = {}) -> ArrayMesh:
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
		"visor", "shades", "lamp":
			var y: float = eye.y
			var ew: float = float(f.face) + 0.006
			var ez: float = float(eye.front) - 0.004
			var at := func(u: float, h: float, off: float) -> Vector3:
				return Vector3(sin(u * 1.45) * (ew + off), y + h, lerpf(ez - off, ez + 0.085, 1.0 - cos(u * 1.45)))
			if item != "shades":
				# the road crew's is a slab of red light: two eyes' worth of warning
				var wide := item == "lamp"
				for band: Array in [[METAL, Color("23262e"), 0.031 if wide else 0.017, 0.0], [LIGHT, Color("ff2f55") if wide else neon.darkened(0.1), 0.019 if wide else 0.007, 0.0025]]:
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
		"snout":
			# the crew's half mask: black steel laid on the face, a boar's muzzle with a pink rim, and tusks
			var grid: Array = face.get("mask", [])
			if grid.is_empty():
				return m.done()
			var chin: float = face.chin
			var rows: Array = []
			var rim_up := PackedVector3Array()
			for r in 7:
				var row := PackedVector3Array()
				var y := lerpf(chin - 0.004, chin + 0.095, r / 6.0)
				for c in 9:
					var x := lerpf(-0.075, 0.075, c / 8.0)
					var bridge := maxf(0.0, r - 4.0) * 0.5 * smoothstep(0.02, 0.05, absf(x)) # its upper edge dips over the cheeks
					row.append(Vector3(x * lerpf(0.8, 1.0, smoothstep(0.0, 2.0, r)), y - bridge * 0.026 + (0.012 * x * x / 0.0056 if r == 0 else 0.0), float(grid[r][c]) - 0.007))
				rows.append(row)
			for c in 9:
				rim_up.append((rows[6][c] as Vector3) + Vector3(0, 0, -0.001))
			var lower: Array = rows.slice(0, 4)
			m.loft(METAL, Color("33363e"), lower)
			m.loft(METAL, Color("4a4e58"), rows.slice(3, 7))
			m.tube(METAL, Color("5a5e68"), rim_up, 0.0024, -1.0, 6)
			m.tube(METAL, Color("4a4e58"), rows[3], 0.002, -1.0, 6)
			m.meet(rows[2][1])
			m.meet(rows[2][7])
			m.meet(rows[4][4])
			var nose := (rows[3][4] as Vector3) + Vector3(0, 0.004, 0.012)
			m.tube(METAL, Color("2c2f36"), PackedVector3Array([nose, nose + Vector3(0, 0.001, -0.022), nose + Vector3(0, 0.004, -0.036)]), 0.034, 0.026, 16)
			m.tube(CLOTH, MAGENTA.darkened(0.35), PackedVector3Array([nose + Vector3(0, 0.004, -0.034), nose + Vector3(0, 0.0045, -0.039)]), 0.0275, 0.0265, 16)
			m.tube(METAL, Color("4a4e58"), PackedVector3Array([nose + Vector3(0, 0.0045, -0.038), nose + Vector3(0, 0.0045, -0.0405)]), 0.0245, 0.0238, 16)
			for s: float in [-1.0, 1.0]:
				var hole := nose + Vector3(s * 0.0095, 0.0055, 0)
				m.tube(METAL, Color("020203"), PackedVector3Array([hole + Vector3(0, 0, -0.039), hole + Vector3(0, 0, -0.0412)]), 0.0052, -1.0, 8)
				var root := (rows[1][4] as Vector3) + Vector3(s * 0.030, 0.004, 0.006)
				m.tube(CLOTH, Color("cfc4ab"), PackedVector3Array([root, root + Vector3(s * 0.014, 0.002, -0.018), root + Vector3(s * 0.023, 0.018, -0.026), root + Vector3(s * 0.021, 0.042, -0.02)]), 0.0085, 0.001, 8)
				var side := 0 if s < 0.0 else 8
				m.tube(METAL, Color("17181c"), PackedVector3Array([rows[3][side], Vector3(s * (minf(float(eye.w), hw) + 0.004), float(eye.y) - 0.04, hz + 0.01), Vector3(s * hw * 0.7, float(eye.y) - 0.035, float(brow.back) - 0.01)]), 0.0045, -1.0, 6)
		"hood":
			# drawn over the head: arches from one side of the neck over the crown to the other, one behind the other
			var wool: Color = [Color("26272c"), Color("2b2622"), Color("222a36"), Color("35302a")][hue]
			var chin: float = face.get("chin", float(eye.y) - 0.115)
			var fore := float(brow.front) - 0.012
			var deep := float(brow.back) + 0.046 - fore
			var up := float(f.top) - float(eye.y) + 0.020
			var down := float(eye.y) - chin + 0.062
			var arches: Array = []
			for i in 12:
				var k := i / 11.0
				var full := sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (k - 0.12) / 0.88), 2.0)))
				var crest := sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (k - 0.22) / 0.80), 1.7))) - 0.16 * pow(maxf(0.0, 1.0 - k / 0.34), 2.0) # round like the skull in it, and it dips over the brow
				var row := PackedVector3Array()
				for c in 25:
					var u := lerpf(-1.0, 1.0, c / 24.0) * 2.45
					var side := smoothstep(0.7, 2.1, absf(u))
					var x := signf(u) * pow(absf(sin(minf(absf(u), PI * 0.5))) if absf(u) < PI * 0.5 else 1.0 - 0.16 * smoothstep(PI * 0.5, 2.45, absf(u)), 0.86) * (hw + 0.022 + 0.004 * sin(k * 15.0 + absf(u) * 2.6)) * maxf(full, 0.02)
					var hang := smoothstep(PI * 0.5, 2.45, absf(u))
					x *= 1.0 - 0.22 * hang * k
					var y := float(eye.y) + (cos(u) * up * maxf(crest, 0.1) if absf(u) < PI * 0.5 else -hang * (down + 0.02 * k)) - 0.010 * k * absf(sin(u * 2.0 + k * 4.0))
					var z := fore + side * 0.062 * (1.0 - k) + deep * k + 0.006 * sin(absf(u) * 5.0 + k * 9.0) * k
					row.append(Vector3(x, y, z))
				arches.append(row)
			m.loft(CLOTH, wool, arches)
			m.tube(CLOTH, wool.darkened(0.25), arches[0], 0.0075, -1.0, 6)
			# the roll it falls into round the neck, and the seam over the crown
			var roll := PackedVector3Array()
			var seam := PackedVector3Array()
			for i in range(0, 12, 2):
				roll.append(arches[i][1] + Vector3(-0.006, 0.0, 0.0))
				seam.append(arches[i][12] + Vector3(0, 0.0015, 0))
			for i in range(11, 0, -2):
				roll.append(arches[i][23] + Vector3(0.006, 0.0, 0.0))
			m.tube(CLOTH, wool.lightened(0.05), roll, 0.021, -1.0, 8)
			m.tube(CLOTH, wool.darkened(0.5), seam, 0.0028, -1.0, 5)
			# and his crew's kerchief pulled up under the chin: it closes the neck, and as part of the hood it is no draw of its own
			var tie := MAGENTA.darkened(0.52)
			for turn: Array in [[0.002, 0.024, 0.066], [-0.034, 0.028, 0.074], [-0.068, 0.030, 0.082]]:
				var ring := PackedVector3Array()
				for i in 21:
					var u := TAU * i / 20.0 + PI # the join lies at the nape
					ring.append(Vector3(sin(u) * float(turn[2]), chin + float(turn[0]) - 0.012 * maxf(0.0, cos(u)) + 0.004 * sin(u * 3.0), float(face.get("depth", 0.0)) + 0.010 - cos(u) * float(turn[2]) * 0.98))
				m.tube(CLOTH, tie.darkened(0.12 * absf(float(turn[0])) / 0.06), ring, float(turn[1]), -1.0, 8, false)
			for at: Array in [[4, 12], [4, 6], [4, 18]]:
				m.meet(arches[at[0]][at[1]])
		"goggles":
			# pushed up on the forehead
			var y: float = float(eye.y) + 0.052
			var front: float = float(brow.front) - 0.004
			var band := PackedVector3Array()
			var across := PackedVector3Array()
			for i in 33:
				var u := TAU * i / 32.0
				band.append(Vector3(sin(u) * (hw + 0.005), y + 0.012 * (1.0 - cos(u)) * 0.5, hz - cos(u) * (hd + 0.006)))
				across.append(Vector3(0, 0.012, 0))
			m.strap(CLOTH, Color("1b1c20"), band, across)
			for k in [0, 8, 24]:
				m.meet(band[k])
			for s: float in [-1.0, 1.0]:
				var c := Vector3(s * 0.034, y, front + 0.006)
				m.tube(METAL, Color("7a6a4a"), PackedVector3Array([c, c + Vector3(s * 0.004, 0.002, -0.022)]), 0.031, 0.029, 16)
				m.tube(METAL, neon.darkened(0.45), PackedVector3Array([c + Vector3(s * 0.004, 0.002, -0.0222), c + Vector3(s * 0.0045, 0.002, -0.0245)]), 0.024, 0.021, 16)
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
		"chain":
			# a tow chain round his neck, hanging on the chest
			var reach := 0.088 * tall / 1.8
			var path := PackedVector3Array()
			for i in 45:
				var u := TAU * i / 44.0
				var x := sin(u) * reach
				var drop := pow(maxf(0.0, cos(u)), 1.5) * 0.105 * tall / 1.8
				var side := smoothstep(-0.25, 0.25, cos(u))
				var crest := _body(f, "over", x, lerpf(0.03, -0.045, side))
				var y := minf(crest + 0.012, float(high.y) + 0.075 * tall / 1.8) - drop
				var z := lerpf(_body(f, "back", x, y) + 0.012, _body(f, "front", x, y) - 0.019, side)
				path.append(Vector3(x, y, z))
			for pass_ in 3:
				for i in range(1, 44):
					path[i] = path[i] * 0.5 + (path[i - 1] + path[i + 1]) * 0.25
			for i in 22: # links lie flat and on edge in turn
				var a := path[i * 2]
				var b := path[i * 2 + 2]
				var over := (b - a) * 0.18
				m.tube(METAL, Color("5f636d") if i % 2 == 0 else Color("3d4048"), PackedVector3Array([a - over, b + over]), 0.017 if i % 2 == 0 else 0.0115, -1.0, 6)
				if i in [0, 3, 19]:
					m.meet(a)
		"scarf", "muffler":
			# the crew's kerchief, or a passer-by's: a thick roll round the neck and a corner of it down on the chest
			var silk: Color = MAGENTA.darkened(0.52) if item == "scarf" else [Color("5a5650"), Color("3a2c30"), Color("2c3442"), Color("6a5a3e")][hue]
			var reach := 0.082 * tall / 1.8
			var base := float(high.y) + 0.076 * tall / 1.8
			var roll := PackedVector3Array()
			for i in 25:
				var u := TAU * i / 24.0
				var x := sin(u) * reach
				var y := maxf(base - 0.05 * maxf(0.0, cos(u)), _body(f, "over", x, lerpf(0.05, -0.03, 0.5 + 0.5 * cos(u))) + 0.008) if absf(sin(u)) > 0.35 else base - 0.05 * maxf(0.0, cos(u))
				var z := lerpf(_body(f, "back", x, minf(y, float(high.y) + 0.03)) - 0.004, _body(f, "front", x, minf(y, float(high.y) + 0.03)) - 0.004, 0.5 + 0.5 * cos(u))
				roll.append(Vector3(x, y, z))
			for pass_ in 4:
				for i in 24:
					roll[i] = roll[i] * 0.5 + (roll[(i + 23) % 24] + roll[(i + 1) % 24]) * 0.25
				roll[24] = roll[0]
			m.tube(CLOTH, silk.lightened(0.02), roll, 0.027, -1.0, 9, false)
			m.tube(CLOTH, silk.darkened(0.2), PackedVector3Array(Array(roll).map(func(p: Vector3) -> Vector3: return p + Vector3(0, -0.02, 0))), 0.024, -1.0, 8, false)
			var flap: Array = []
			for r in 6:
				var t := r / 5.0
				var row := PackedVector3Array()
				for c in 7:
					var x := lerpf(-1.0, 1.0, c / 6.0) * lerpf(0.088, 0.004, t) * tall / 1.8
					var y := base - 0.052 - (0.17 * t + 0.02 * (1.0 - absf(c - 3.0) / 3.0) * (1.0 - t)) * tall / 1.8
					row.append(Vector3(x, y, _body(f, "front", x, y) - 0.012 - 0.012 * (1.0 - t) - 0.003 * sin(c * 2.2)))
				flap.append(row)
			m.loft(CLOTH, silk, flap)
			for at: Array in [[2, 1], [2, 5], [4, 3]]:
				m.meet(flap[at[0]][at[1]])
		"batons":
			# two shock staves crossed on the back, lit where they bite: tips stand above both shoulders
			_lean(m, f, 0.09, float(high.y) - 0.24, float(high.y) + 0.05, false)
			for s: float in [-1.0, 1.0]:
				var way := Vector3(s * 0.55, 0.83, 0.0).normalized()
				var c := Vector3(0, -0.02, 0.03 if s > 0.0 else 0.062)
				m.tube(METAL, Color("23222b"), PackedVector3Array([c - way * 0.44, c + way * 0.36]), 0.0175, 0.0175, 8)
				m.tube(METAL, Color("8d86a6"), PackedVector3Array([c - way * 0.5, c - way * 0.42]), 0.026, 0.022, 8)
				m.tube(METAL, Color("8d86a6"), PackedVector3Array([c + way * 0.34, c + way * 0.39]), 0.028, 0.028, 8)
				m.tube(LIGHT, Color("d08cff"), PackedVector3Array([c + way * 0.39, c + way * 0.66]), 0.021, 0.016, 8)
		"crate":
			# the courier's insulated box, wider than she is: square is the one shape no body has
			var side := 0.42 * tall / 1.75
			_lean(m, f, 0.13, float(high.y) - 0.3, float(high.y) + 0.04)
			var at := Vector3(0, 0.05, side * 0.5)
			var shell: Color = [Color("e8e4da"), Color("20242e"), Color("f0b429"), Color("2aa6a0")][hue]
			m.pillow(CLOTH, shell, at, Vector3(side, side, side), Basis.IDENTITY, 0.14)
			m.pillow(CLOTH, shell.darkened(0.45), at + Vector3(0, side * 0.44, 0), Vector3(side * 1.03, side * 0.2, side * 1.03), Basis.IDENTITY, 0.14)
			m.pillow(LIGHT, Color("aeb8c8").darkened(0.25), at + Vector3(0, -side * 0.12, 0), Vector3(side * 1.012, 0.028, side * 1.012), Basis.IDENTITY, 0.14)
			m.pillow(LIGHT, neon.darkened(0.2), at + Vector3(0, side * 0.12, side * 0.5), Vector3(side * 0.34, side * 0.12, 0.012), Basis.IDENTITY, 0.3)
			m.seat = Transform3D.IDENTITY
			m.spine = Vector2.ZERO
			_straps(m, Color("1b1d24"), f, 0.05 * tall)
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
		return Vector3(sin(u) * rx, y, minf(z, _body(f, "back", sin(u) * rx, y) + 0.022) if cos(u) < 0.0 else z)
	var pelt: Array = []
	for r in 9:
		var row := PackedVector3Array()
		for c in 49:
			var p: Vector3 = skin.call(lerpf(0.44, TAU - 0.44, c / 48.0), minf(r / 7.0, 1.0) * 0.86)
			row.append(p if r < 8 else p + Vector3.DOWN * 0.03)
		pelt.append(row)
	m.loft(CLOTH, Color("2a2530"), pelt)
	for c in [4, 14, 24, 34, 44]:
		m.meet(pelt[6][c])
	# tufts in overlapping coats, combed outward and down, dark at the skin and pale at the edge
	for ring in 17:
		var out := (ring + 0.2) / 16.0
		var count := 56 + ring * 6
		for i in count:
			var u := lerpf(0.41, TAU - 0.41, (i + rng.randf()) / count)
			var o := clampf(out + rng.randf_range(-0.03, 0.03), 0.0, 1.0)
			var root: Vector3 = skin.call(u, o)
			var comb: Vector3 = ((skin.call(u, minf(o + 0.1, 1.12)) as Vector3) - (skin.call(u, maxf(o - 0.05, 0.0)) as Vector3)).normalized()
			var beside: Vector3 = ((skin.call(u + 0.03, o) as Vector3) - (skin.call(u - 0.03, o) as Vector3)).normalized()
			var up := beside.cross(comb).normalized()
			if up.dot(Vector3(root.x, 0.1, root.z - cz)) < 0.0: # out of the pelt, on both sides of its crest
				up = -up
			var stray := 0.5 if rng.randf() < 0.1 else 0.2
			var dir := (comb + up * lerpf(0.62, 0.34, out) * rng.randf_range(0.6, 1.3) + beside * rng.randf_range(-stray, stray)).normalized()
			var size := rng.randf_range(0.044, 0.07) * lerpf(0.8, 1.15, out)
			var fall := Vector3.DOWN * size
			var grey := Color("241f29").lerp(Color("948b99"), clampf(out * 0.6 + rng.randf_range(-0.06, 0.2), 0.0, 1.0))
			var across := (beside + up * rng.randf_range(-0.5, 0.5)).normalized() * size * rng.randf_range(0.2, 0.3)
			m.stiff = PackedFloat32Array()
			m.stiff = m.grip(root)
			m.tuft(grey, PackedVector3Array([root - dir * 0.012 - up * 0.004, root + dir * size * 0.34, root + dir * size * 0.7 + fall * 0.08, root + dir * size + fall * 0.27]), across, (up + dir * 0.35).normalized(), rng.randi() % 4)
	for s: float in [-1.0, 1.0]:
		var at := Vector3(s * 0.108 * tall, 0.84 * tall, cz)
		at.y = _body(f, "over", at.x, cz) + 0.008
		m.stiff = PackedFloat32Array()
		m.stiff = m.grip(at)
		m.meet(at)
		# epaulette: a rimmed plate in three steps, a dark field in the middle, and a fringe of cords
		var lean := Basis(Vector3.BACK, -s * 0.42)
		for step: Array in [[0.0, 0.122, 0.150, 0.016, 0.0], [0.006, 0.104, 0.132, 0.012, 0.6], [0.009, 0.070, 0.098, 0.012, 0.0], [0.013, 0.044, 0.070, 0.010, 0.6], [0.016, 0.020, 0.044, 0.010, 0.0]]:
			m.pillow(METAL, GOLD.darkened(float(step[4])), at + lean * Vector3(0, float(step[0]), 0), Vector3(float(step[1]), float(step[3]), float(step[2])), lean, 0.22)
		for i in 21:
			var p := at + lean * Vector3(s * 0.058, -0.002, (i - 10) * 0.0071)
			var drop := 0.058 + 0.007 * (i % 2)
			m.tube(METAL, GOLD.darkened(0.12 * (i % 2)), PackedVector3Array([p, p + Vector3(s * 0.011, -0.012, 0), p + Vector3(s * 0.013, -drop, 0)]), 0.0037, 0.0042, 5)
		# clasps: a small stepped plate, wide and flat
		for step: Array in [[0.0, 0.040, 0.030], [0.005, 0.028, 0.019], [0.009, 0.012, 0.010]]:
			var y := 0.792 * tall
			var z := float(high.front) - 0.016 - float(step[0])
			var w := float(step[1]) * 0.5
			var h := float(step[2]) * 0.5
			var cx := s * 0.064
			m.pillow(METAL, GOLD if step[0] != 0.005 else GOLD.darkened(0.55), Vector3(cx, y, z), Vector3(w * 2.0, h * 2.0, 0.007), Basis.IDENTITY, 0.12)
