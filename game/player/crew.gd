class_name Crew
extends RefCounted
## People put together from parts: the body of one sculpt, the head of another, clothes painted by the character shader,
## hats and masks from Outfit. tools/crew.py prepares the sculpts. Every Razorback role has eight or more looks, and the
## street gets a few faces more. Humanoid.create(kind) without a number asks deal() for the look the fewest people of
## that role are wearing right now, so nobody has a twin before every look of his role is out.

const HEADS := "res://assets/models/chars/heads.glb"
const FACTS := "res://assets/models/chars/crew.json"
const PINK := Color("ff2e88")

## How the top is woven: numbers of the shader.
enum { PLAIN, PANELS, STRIPES, PLAID, HALVES, YOKE, LEATHER, VEST, SASH }
## What the sleeves are when the sculpt has bare arms, and marks of the crew. Add them up.
const INK := 1 ## tattoos instead of cloth
const SLEEVE := 2 ## the left sleeve is pink
const GLOVES := 4
const ARMBAND := 8 ## pink, on one arm
const PRINT_BACK := 16
const PRINT_FRONT := 32
const STRIPE := 64 ## pink down the trousers, and wherever the sculpt has white piping
const KNEE := 128 ## a pink bandana tied over one knee
const BIG := 256 ## the boar fills the chest or the back
const BONE := 512 ## the boar in bone, for pink cloth
## Heads of which a fight shows one at the most: mohawk, cowboy hat, balaclava.
const ONE_ONLY: PackedStringArray = ["thug", "ped5", "ped2"]

## The two sculpts of brawlers are one role: they stand side by side.
const ROLES := {"brawler": "fists", "thug": "fists", "gunner": "guns", "rider": "wheels", "brute": "walls",
	"ped13": "big", "ped3": "slim", "ped4": "jacket", "ped2": "parka"}

## body, head, top, legs, hair (alpha 0: as sculpted), second colour, cloth, sleeve 0..1 of the arm, marks, worn things, girth.
## One crew, one wardrobe: worn black leather, dark denim, rust and bone, and the pink of the Razorbacks as a real part of it, a
## third to a half of the upper body on two of three; the others wear a pink scarf or sleeve. Nothing a passer-by would wear.
static var LOOKS: Dictionary = {
	"fists": [
		_l("brawler", "brawler", "9e2052", "28374c", "", "1d1c20", LEATHER, 0.0, PRINT_BACK | PRINT_FRONT | BIG | BONE, ["chain"], 1.0),
		_l("thug", "thug", "1d1c20", "28374c", "", "1d1c20", PLAIN, 0.0, INK | STRIPE | KNEE, ["spikes", "scarf"], 0.97),
		_l("ped13", "brute", "1d1c20", "1d1c20", "", "9e2052", PANELS, 0.0, STRIPE | PRINT_BACK | BIG, ["chain"], 1.02),
		_l("brawler", "ped5", "64331d", "28374c", "", "9e2052", VEST, 0.78, PRINT_BACK | BIG | BONE, [], 0.96),
		_l("ped2", "thug", "1d1c20", "28374c", "35d0c0", "9e2052", HALVES, 0.0, PRINT_BACK | BIG | BONE, [], 1.04),
		_l("brawler", "ped2", "1d1c20", "28374c", "9e2052", "1d1c20", LEATHER, 0.8, GLOVES | PRINT_BACK | PRINT_FRONT | BIG, ["chain"], 0.94),
		_l("ped2", "rider", "1d1c20", "28374c", "4a2c1e", "9e2052", YOKE, 0.0, PRINT_BACK | BIG | BONE, [], 1.06),
		_l("thug", "ped3", "9e2052", "1d1c20", "", "1d1c20", LEATHER, 0.0, INK | GLOVES, ["spikes"], 0.95),
		_l("ped5", "ped13", "1d1c20", "", "", "9e2052", PANELS, 0.0, PRINT_BACK | BIG, ["chain"], 1.0),
		_l("brawler", "ped13", "74203f", "1d1c20", "", "1d1c20", LEATHER, 0.8, GLOVES | PRINT_BACK | PRINT_FRONT | BIG | BONE, [], 1.03),
		_l("thug", "gunner", "64331d", "1d1c20", "7a2a1c", "1d1c20", LEATHER, 0.62, SLEEVE | GLOVES | STRIPE, ["spikes", "goggles", "scarf"], 0.9),
		_l("ped13", "brawler", "64331d", "28374c", "", "9e2052", SASH, 0.0, STRIPE | SLEEVE, ["scarf"], 0.96),
	],
	"guns": [
		_l("gunner", "gunner", "9e2052", "1d1c20", "", "1d1c20", LEATHER, 0.0, PRINT_BACK | BONE, ["rifle"], 1.0),
		_l("ped4", "ped8", "1d1c20", "28374c", "", "9e2052", PANELS, 0.0, PRINT_BACK | BIG, ["rifle", "goggles"], 1.03),
		_l("ped2", "ped2", "1d1c20", "28374c", "15171b", "9e2052", VEST, 0.0, STRIPE, ["rifle"], 0.98),
		_l("ped4", "ped4", "1d1c20", "1d1c20", "8a6a42", "9e2052", SASH, 0.0, SLEEVE, ["rifle", "goggles"], 0.96),
		_l("ped", "rider", "28374c", "1d1c20", "1c1a1e", "9e2052", YOKE, 0.0, STRIPE, ["rifle"], 1.0),
		_l("ped4", "ped", "64331d", "1d1c20", "2b2124", "1d1c20", LEATHER, 0.0, SLEEVE, ["rifle", "scarf"], 0.96),
		_l("ped2", "ped5", "8d8270", "28374c", "", "9e2052", PANELS, 0.0, KNEE, ["rifle"], 1.0),
		_l("ped", "ped7", "1d1c20", "28374c", "", "9e2052", HALVES, 0.0, STRIPE, ["rifle"], 0.96),
	],
	"wheels": [
		_l("rider", "rider", "9e2052", "1d1c20", "", "1d1c20", LEATHER, 0.0, KNEE | PRINT_BACK | BIG | BONE, ["batons", "lamp"], 1.0),
		_l("ped7", "thug", "1d1c20", "", "2f8f9a", "9e2052", YOKE, 0.0, STRIPE, ["batons"], 1.02),
		_l("rider", "ped7", "64331d", "28374c", "", "9e2052", VEST, 0.0, KNEE, ["batons", "goggles"], 0.97),
		_l("rider", "ped2", "1d1c20", "28374c", "202226", "9e2052", PANELS, 0.0, PRINT_BACK | BIG, ["batons"], 1.03),
		_l("ped", "gunner", "1d1c20", "1d1c20", "6a4a2c", "9e2052", SASH, 0.0, STRIPE | SLEEVE, ["batons", "goggles"], 0.98),
		_l("ped7", "ped7", "74203f", "", "", "1d1c20", LEATHER, 0.0, STRIPE | PRINT_BACK | BONE, ["batons"], 1.0),
		_l("rider", "ped13", "8d8270", "28374c", "", "1d1c20", LEATHER, 0.0, SLEEVE, ["batons", "scarf"], 1.05),
		_l("ped2", "ped", "28374c", "1d1c20", "d8b23a", "9e2052", HALVES, 0.0, PRINT_BACK | BIG | BONE, ["batons", "goggles"], 0.96),
	],
	"walls": [
		_l("brute", "brute", "1d1c20", "28374c", "", "9e2052", PANELS, 0.0, KNEE, ["stacks", "spikes"], 1.0),
		_l("brute", "ped13", "9e2052", "1d1c20", "", "1d1c20", LEATHER, 0.0, INK | PRINT_FRONT | BIG | BONE, ["stacks"], 1.02),
		_l("brute", "ped5", "64331d", "28374c", "", "9e2052", VEST, 0.0, KNEE | PRINT_FRONT | BIG | BONE, ["stacks", "spikes"], 0.98),
		_l("brute", "thug", "8d8270", "1d1c20", "b5522a", "1d1c20", LEATHER, 0.0, SLEEVE, ["stacks", "scarf"], 1.0),
		_l("brute", "ped2", "1d1c20", "28374c", "17181c", "9e2052", YOKE, 0.85, GLOVES | PRINT_FRONT | BIG | BONE, ["stacks", "spikes"], 1.04),
		_l("brute", "brawler", "1d1c20", "28374c", "", "9e2052", SASH, 0.0, INK, ["stacks", "goggles"], 1.0),
		_l("brute", "ped3", "28374c", "1d1c20", "", "9e2052", HALVES, 0.0, INK | KNEE, ["stacks"], 0.96),
		_l("brute", "ped7", "1d1c20", "64331d", "", "1d1c20", LEATHER, 0.8, SLEEVE | GLOVES | PRINT_FRONT | BIG, ["stacks", "scarf"], 0.98),
	],
	# Pavement: some of a kind are the sculpt as it is, dressed by Outfit ({}), the others are somebody else. No crew colours.
	"big": [
		{},
		_l("ped13", "ped3", "b8b09c", "2c313c", "", "8a2c2c", STRIPES, 0.0, 0, [], 0.98),
		_l("ped13", "ped5", "3c4a34", "4a3c2c", "", "8a7a4a", PLAID, 0.0, 0, [], 1.0),
		{},
		_l("ped13", "ped2", "24364f", "24262c", "8a5a2a", "c0b9a8", HALVES, 0.0, 0, [], 0.94),
		_l("ped13", "ped9", "7a5230", "2b2d33", "", "3c2816", PLAID, 0.0, 0, ["umbrella"], 0.92),
	],
	"slim": [
		{},
		_l("ped3", "rider", "6a3f7a", "24262e", "17171b", "3a2244", PLAIN, 0.0, 0, ["phones"], 0.9),
		_l("ped3", "ped7", "c06a2a", "2f3a4c", "", "7a3f16", HALVES, 0.0, 0, [], 0.94),
		{},
		_l("ped3", "gunner", "3f6f4a", "33302b", "", "d0c8b4", PLAID, 0.0, 0, ["sling"], 0.92),
		_l("ped3", "ped13", "2b2f3a", "4a4f5a", "", "b0a890", YOKE, 0.0, 0, ["shades"], 0.98),
	],
	"jacket": [
		{},
		_l("ped4", "ped8", "a8834f", "2c3a55", "17141a", "5a4224", LEATHER, 0.0, 0, [], 1.04),
		_l("ped", "ped4", "2c5a52", "3a332c", "4a2a1c", "1a3430", PLAIN, 0.0, 0, ["umbrella"], 1.0),
		{},
		_l("ped4", "ped9", "3a4a5e", "26272d", "", "8f897c", PLAIN, 0.0, 0, [], 0.98),
		_l("ped4", "gunner", "7a2f36", "33363e", "", "3c161a", LEATHER, 0.0, 0, ["sling"], 0.94),
	],
	"parka": [
		{},
		_l("ped2", "ped3", "4f5f3c", "3a3430", "", "333f27", PLAIN, 0.0, 0, ["umbrella"], 0.98),
		{},
		_l("ped2", "ped7", "2a4a6e", "26282e", "", "c8c2b2", YOKE, 0.0, 0, ["pack"], 0.93),
		_l("ped2", "ped13", "8a6a3a", "2f3340", "", "5a4424", PLAIN, 0.0, 0, ["phones"], 1.04),
	],
}

## Where the bought people are installed (player/people.gd), these take the place of the look with that number: their own faces
## and hands, the gang's clothes, and pink paint across the eyes of most: they are too well groomed for the job. Nobody big enough for the brutes is among them.
static var BOUGHT: Dictionary = {
	"fists": {
		3: _l("ped21", "ped21", "9e2052", "1d1c20", "17130f", "1d1c20", LEATHER, 0.0, PRINT_BACK | BIG | BONE, ["chain"], 1.05, 1),
		6: _l("ped32", "ped32", "1d1c20", "1d1c20", "9e2052", "9e2052", HALVES, 0.0, INK | PRINT_FRONT, ["chain"], 1.02, 1),
		7: _l("ped22", "ped22", "1d1c20", "28374c", "", "9e2052", PANELS, 0.0, PRINT_BACK | BIG, ["goggles"], 1.05),
		10: _l("ped25", "ped25", "64331d", "1d1c20", "17130f", "9e2052", YOKE, 0.0, PRINT_BACK | BIG | BONE, ["scarf"], 1.06, 1),
	},
	"guns": {
		4: _l("ped31", "ped31", "1d1c20", "1d1c20", "9e2052", "9e2052", VEST, 0.0, PRINT_BACK | BIG | BONE, ["rifle", "goggles"], 1.0, 1),
		6: _l("ped20", "ped20", "1d1c20", "28374c", "", "9e2052", SASH, 0.0, 0, ["rifle", "scarf"], 1.04, 1),
		7: _l("ped23", "ped23", "28374c", "1d1c20", "", "9e2052", YOKE, 0.0, SLEEVE, ["rifle"], 1.03, 1),
	},
	"wheels": {
		2: _l("ped31", "ped31", "9e2052", "1d1c20", "2f8f9a", "1d1c20", LEATHER, 0.0, PRINT_BACK | BIG | BONE, ["batons", "goggles"], 1.02, 1),
		5: _l("ped24", "ped24", "1d1c20", "1d1c20", "", "9e2052", PANELS, 0.0, PRINT_BACK | BIG, ["batons", "scarf"], 1.04, 1),
	},
}

static var _out: Dictionary = {} ## role -> how many people wear each look at this moment
static var _faces: Dictionary = {} ## head -> how many people of any role have it at this moment
static var _heads: Dictionary = {} ## sculpt -> mesh of its head
static var _binds: Dictionary = {}
static var _facts: Dictionary = {}


static func _l(body: String, head: String, top: String, legs: String, hair: String, second: String, cloth: int, sleeve: float, marks: int, worn: Array, wide: float, war_paint: int = 0) -> Dictionary:
	return {"body": body, "head": head, "paint": [_c(top), _c(legs), _c(hair)], "second": Color(second), "cloth": cloth, "sleeve": sleeve,
		"marks": marks, "wears": worn, "girth": wide, "paint_face": war_paint}


static func _c(hex: String) -> Color:
	return Color(hex) if hex != "" else Color(1, 1, 1, 0)


static func has(kind: String) -> bool:
	return ROLES.has(kind) and ready()


## The files tools/crew.py makes are there. Without them everybody keeps his own head.
static func ready() -> bool:
	return ResourceLoader.exists(HEADS) and ResourceLoader.exists(FACTS)


static func size(kind: String) -> int:
	return (LOOKS[ROLES[kind]] as Array).size()


## {} for somebody who is one sculpt from head to foot and is dressed by Outfit.
static func look(kind: String, person: int) -> Dictionary:
	var role: String = ROLES[kind]
	var i := _which(kind, person)
	return BOUGHT[role][i] if BOUGHT.has(role) and (BOUGHT[role] as Dictionary).has(i) and People.ready() else LOOKS[role][i]


## `thug` starts in the middle of the brawlers' list, so that number 0 of both are not twins.
static func _which(kind: String, person: int) -> int:
	return (absi(person) + (7 if kind == "thug" else 0)) % size(kind)


## A person number of this kind whose look the fewest are wearing. Counted from the making of a body to its end, so bodies
## that wait on a shelf keep theirs.
static func deal(kind: String) -> int:
	var worn := _count(kind)
	var best := 0
	var least := INF
	for person in worn.size():
		# a look nobody of this role wears first, and among those a head nobody else has either
		var score := worn[_which(kind, person)] * 1000.0 + float(_faces.get(_head_of(kind, person), 0))
		if _head_of(kind, person) in ONE_ONLY and _faces.get(_head_of(kind, person), 0) > 0:
			score += 1e6
		if score < least:
			least = score
			best = person
	return best + worn.size() * worn[_which(kind, best)]


static func _count(kind: String) -> PackedInt32Array:
	var role: String = ROLES[kind]
	if not _out.has(role):
		var none := PackedInt32Array()
		none.resize(size(kind))
		_out[role] = none
	return _out[role]


static func put_on(kind: String, person: int, by: int) -> void:
	var worn := _count(kind)
	worn[_which(kind, person)] += by
	_out[ROLES[kind]] = worn
	for face: String in _alike(_head_of(kind, person)):
		_faces[face] = int(_faces.get(face, 0)) + by


## Heads that look like one another from a few metres: two bald skulls count as the same face.
static func _alike(head: String) -> Array:
	return ["brawler", "brute"] if head in ["brawler", "brute"] else [head]


static func _head_of(kind: String, person: int) -> String:
	return look(kind, person).get("head", kind)


## What Outfit.pick() answers for those who are put together.
static func pick(kind: String, person: int) -> Dictionary:
	return wear(kind, person, look(kind, person), _which(kind, person))


static func wear(kind: String, person: int, l: Dictionary, i: int) -> Dictionary:
	var n := absi(person)
	return {"top": i, "legs": i, "hair": i, "skin": 0, "worn": "umbrella" if l.wears.has("umbrella") else "", "crew": l, "kind": kind, "beat": 3.0 + 61.0 * fposmod(n * 0.618034, 1.0),
		"tall": 0.965 + 0.075 * fposmod(n * 0.618034 + 0.2, 1.0), "wide": l.girth}


## Stronger than a passer-by's: the sculpt's own colour must not show through, or two bodies of a kind look alike.
static func _dye(c: Color) -> Color:
	var out := Outfit.dye(c)
	return out if c.a == 0.0 else Color(out, 0.96)


static func facts(kind: String) -> Dictionary:
	if People.has(kind):
		return People.facts(kind)
	if _facts.is_empty():
		_facts = JSON.parse_string(FileAccess.get_file_as_string(FACTS)) if FileAccess.file_exists(FACTS) else (load(FACTS) as JSON).data
	return _facts.get(kind, {})


## From the space of the sculpt whose head it is into that of the body: chin on chin, scaled with the body.
static func seat(body: String, head: String) -> Transform3D:
	var to := facts(body)
	var from := facts(head)
	var s := sqrt(float(to.chin) / float(from.chin))
	return Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(0, float(to.chin) - float(from.chin) * s, float(to.depth) - float(from.depth) * s))


static func head_mesh(kind: String) -> ArrayMesh:
	if People.has(kind):
		if _heads.is_empty(): # head_skin() needs the names of the bones
			head_mesh("ped")
		return People.head_mesh(kind)
	if _heads.is_empty():
		var scene := (load(HEADS) as PackedScene).instantiate()
		for mi: MeshInstance3D in scene.find_children("head_*", "MeshInstance3D", true, false):
			_heads[String(mi.name).trim_prefix("head_")] = mi.mesh
			if _binds.is_empty():
				for i in mi.skin.get_bind_count():
					_binds[i] = String(mi.skin.get_bind_name(i))
		scene.free()
	var mesh: ArrayMesh = _heads[kind]
	if not mesh.has_meta("painted"):
		mesh.surface_set_material(0, Outfit.material_of(kind))
		mesh.set_meta("painted", true)
	return mesh


static func head_skin(body: String, head: String, skeleton: Skeleton3D) -> Skin:
	var key := body + "/" + head
	if not _binds.has(key):
		var skin := Skin.new()
		var at := seat(body, head)
		for i in 3:
			skin.add_named_bind(_binds[i], skeleton.get_bone_global_rest(skeleton.find_bone(_binds[i])).affine_inverse() * at)
		_binds[key] = skin
	return _binds[key]


## The colours of one person, on his body and on his head.
static func colour(mesh: MeshInstance3D, l: Dictionary, on_head: bool) -> void:
	var paint: Array = l.paint
	var second: Color = l.second
	var marks: int = l.marks
	if on_head:
		mesh.set_instance_shader_parameter("garb", Vector4(-1, 0, 0, 0))
		mesh.set_instance_shader_parameter("hair_tint", _dye(paint[2]))
		if l.head == "ped2": # his cap and mask are cloth
			mesh.set_instance_shader_parameter("top_tint", _dye(paint[2]))
		return
	mesh.set_instance_shader_parameter("top_tint", _dye(paint[0]))
	mesh.set_instance_shader_parameter("legs_tint", _dye(paint[1]))
	var bare: bool = l.body != l.head
	mesh.set_instance_shader_parameter("garb", Vector4(l.cloth, l.sleeve, marks, 1.0 if bare else 0.0))
	mesh.set_instance_shader_parameter("second", Color(second * 0.8, 1.0))
	# his arms take the colour of his face
	var face: Array = facts(l.head).get("arms" if l.head == "ped2" else "face", [])
	var arms: Array = facts(l.body).get("arms", [])
	if bare and not face.is_empty() and not arms.is_empty():
		var tone := Color(1, 1, 1)
		for i in 3:
			tone[i] = clampf(float(face[i]) / float(arms[i]), 0.25, 2.4)
		mesh.set_instance_shader_parameter("skin_tone", tone.linear_to_srgb())
