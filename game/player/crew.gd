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
const SHORTS := 1024 ## the trousers end under the knee
## Heads of which a fight shows one at the most: mohawk, cowboy hat, balaclava.
const ONE_ONLY: PackedStringArray = ["thug", "ped5", "ped2"]

## The two sculpts of brawlers are one role: they stand side by side.
const ROLES := {"brawler": "fists", "thug": "fists", "gunner": "guns", "rider": "wheels", "brute": "walls",
	"ped13": "big", "ped3": "slim", "ped4": "jacket", "ped2": "parka"}

## body, head, top, legs, hair (alpha 0: as sculpted), second colour, cloth, sleeve 0..1 of the arm, marks, worn things, girth, war paint, height.
## One crew, one wardrobe: worn black leather, dark denim, rust and bone, and the pink of the Razorbacks on everybody, but never a whole jacket:
## panels, a sleeve, a scarf, a painted boar. What tells the roles apart is their outline (ai/gear.gd kit()). Nobody is told from the next
## by a colour alone: bare arms, hood, long coat, shorts, vest, parka, bulk and height (0.90 to 1.10) differ from look to look,
## and so does how light the cloth is: black, rust, denim and bone stand in every role, for the eye that is thirty metres away.
static var LOOKS: Dictionary = {
	"fists": [
		_l("brawler", "brawler", "1d1c20", "28374c", "", "9e2052", VEST, 0.0, PRINT_BACK | PRINT_FRONT | BIG | BONE, ["chain"], 0.98, 0, 1.04),
		_l("thug", "thug", "1d1c20", "28374c", "", "1d1c20", PLAIN, 0.0, INK | STRIPE | KNEE, ["spikes", "scarf"], 0.97),
		_l("ped13", "brute", "1d1c20", "1d1c20", "", "9e2052", PANELS, 0.0, STRIPE | PRINT_BACK | BIG, ["chain"], 1.08, 0, 0.98),
		_l("ped5", "ped13", "1d1c20", "28374c", "", "1d1c20", LEATHER, 0.0, PRINT_BACK | BIG, ["scarf"], 0.92, 0, 1.07),
		_l("ped2", "gunner", "2a2b30", "4a4334", "", "2a2b30", LEATHER, 0.0, PRINT_BACK | PRINT_FRONT | BIG, [], 1.02, 0, 0.95),
		_l("brawler", "ped2", "1d1c20", "3b3a35", "9e2052", "1d1c20", LEATHER, 0.8, GLOVES | PRINT_BACK | PRINT_FRONT | BIG | SHORTS, ["chain"], 0.95, 0, 0.93),
		_l("ped2", "rider", "8d8270", "1d1c20", "4a2c1e", "9e2052", YOKE, 0.0, PRINT_BACK | BIG | BONE | SHORTS, [], 0.95, 0, 0.94),
		_l("thug", "ped3", "64331d", "28374c", "", "1d1c20", LEATHER, 0.0, INK | GLOVES | SHORTS, ["spikes", "scarf"], 0.95, 0, 0.97),
		_l("ped5", "ped5", "64331d", "28374c", "", "64331d", LEATHER, 0.0, SLEEVE | PRINT_BACK | BIG, [], 1.03, 0, 1.03),
		_l("brawler", "ped13", "8d8270", "1d1c20", "", "1d1c20", LEATHER, 0.0, INK | GLOVES | PRINT_BACK | PRINT_FRONT | BIG, [], 1.03, 0, 1.02),
		_l("thug", "gunner", "3a4c66", "1d1c20", "7a2a1c", "1d1c20", LEATHER, 0.62, SLEEVE | GLOVES | STRIPE, ["spikes", "goggles", "scarf"], 0.9, 0, 0.95),
		_l("ped13", "ped3", "3a4c66", "3b3a35", "", "9e2052", SASH, 0.0, STRIPE | SLEEVE | SHORTS, [], 1.01, 0, 1.0),
	],
	"guns": [
		_l("gunner", "gunner", "1d1c20", "1d1c20", "", "9e2052", YOKE, 0.0, PRINT_BACK | BONE, ["rifle"], 0.95, 0, 0.98),
		_l("ped4", "ped8", "8d8270", "28374c", "", "8d8270", LEATHER, 0.0, SLEEVE | PRINT_BACK | BIG, ["rifle", "scarf"], 0.95, 0, 1.03),
		_l("ped2", "ped2", "2a2b30", "4a4334", "", "9e2052", VEST, 0.0, STRIPE, ["rifle"], 1.03, 0, 0.94),
		_l("ped5", "ped4", "28374c", "1d1c20", "8a6a42", "28374c", LEATHER, 0.0, SLEEVE | PRINT_BACK | BIG, ["rifle", "goggles"], 0.9, 0, 0.96),
		_l("ped", "rider", "3a4c66", "1d1c20", "1c1a1e", "9e2052", YOKE, 0.0, STRIPE, ["rifle", "hood"], 1),
		_l("ped4", "ped", "64331d", "1d1c20", "2b2124", "1d1c20", LEATHER, 0.0, SLEEVE, ["rifle", "scarf"], 1.01, 0, 0.97),
		_l("ped5", "ped5", "8d8270", "28374c", "", "8d8270", LEATHER, 0.0, KNEE | PRINT_BACK | BIG, ["rifle", "scarf"], 0.95, 0, 1.06),
		_l("ped13", "ped7", "1d1c20", "3b3a35", "", "9e2052", SASH, 0.0, STRIPE | SHORTS, ["rifle"], 0.9, 0, 0.95),
	],
	"wheels": [
		_l("rider", "rider", "1d1c20", "1d1c20", "", "9e2052", SASH, 0.0, KNEE | PRINT_BACK | BIG | BONE, ["batons", "lamp"], 0.95),
		_l("ped7", "thug", "1d1c20", "", "2f8f9a", "9e2052", YOKE, 0.0, STRIPE, ["batons"], 1.02, 0, 1.04),
		_l("rider", "ped7", "64331d", "28374c", "", "9e2052", VEST, 0.0, KNEE, ["batons", "goggles"], 1.02, 0, 0.95),
		_l("ped2", "ped2", "3a4c66", "1d1c20", "202226", "3a4c66", LEATHER, 0.0, SLEEVE | PRINT_BACK | PRINT_FRONT | BIG, ["batons", "hood"], 0.98, 0, 1.0),
		_l("ped", "gunner", "8d8270", "1d1c20", "6a4a2c", "9e2052", SASH, 0.0, STRIPE | SLEEVE, ["batons", "goggles"], 0.98, 0, 0.97),
		_l("thug", "ped7", "1d1c20", "3b3a35", "", "1d1c20", LEATHER, 0.0, INK | GLOVES | STRIPE | PRINT_FRONT | BIG | SHORTS, ["batons", "scarf"], 0.97, 0, 0.94),
		_l("rider", "ped13", "8d8270", "28374c", "", "1d1c20", LEATHER, 0.0, SLEEVE, ["batons", "scarf"], 1, 0, 1.05),
		_l("ped2", "ped", "28374c", "1d1c20", "d8b23a", "9e2052", PANELS, 0.0, PRINT_BACK | BIG, ["batons", "goggles"], 0.96, 0, 0.96),
	],
	"walls": [
		_l("brute", "brute", "1d1c20", "28374c", "", "9e2052", PANELS, 0.0, KNEE, ["stacks", "spikes"], 0.99, 0, 1.04),
		_l("brute", "ped13", "2a2b30", "1d1c20", "", "1d1c20", LEATHER, 0.0, INK | PRINT_FRONT | BIG, ["stacks"], 1.02),
		_l("brute", "ped5", "64331d", "28374c", "", "9e2052", VEST, 0.0, KNEE | PRINT_FRONT | BIG | BONE, ["stacks", "spikes"], 1.03, 0, 1.06),
		_l("brute", "thug", "8d8270", "1d1c20", "b5522a", "1d1c20", LEATHER, 0.0, SLEEVE, ["stacks", "scarf"], 0.95, 0, 0.95),
		_l("brute", "ped2", "8d8270", "28374c", "17181c", "9e2052", YOKE, 0.85, GLOVES | PRINT_FRONT | BIG | BONE, ["stacks", "spikes"], 1.08, 0, 0.97),
		_l("brute", "brawler", "3a4c66", "3b3a35", "", "9e2052", SASH, 0.0, INK | SHORTS, ["stacks", "goggles"], 1.05),
		_l("brute", "ped3", "2a2b30", "1d1c20", "", "2a2b30", LEATHER, 0.0, INK | KNEE | PRINT_FRONT | BIG, ["stacks", "hood"], 0.9, 0, 1.02),
		_l("brute", "ped7", "64331d", "1d1c20", "", "64331d", LEATHER, 0.8, SLEEVE | GLOVES | PRINT_FRONT | BIG, ["stacks", "scarf"], 0.94, 0, 0.93),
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
		2: _l("ped21", "ped21", "1d1c20", "1d1c20", "17130f", "9e2052", PANELS, 0.0, PRINT_BACK | BIG, ["chain"], 1.08, 1, 1.02),
		6: _l("ped22", "ped22", "1d1c20", "28374c", "", "9e2052", YOKE, 0.0, PRINT_BACK | BIG, ["goggles"], 1.05, 0, 0.95),
		10: _l("ped25", "ped25", "64331d", "1d1c20", "17130f", "9e2052", VEST, 0.0, PRINT_BACK | BIG | BONE, ["scarf"], 1.06, 1, 0.98),
	},
	"guns": {
		1: _l("ped23", "ped23", "28374c", "1d1c20", "", "9e2052", YOKE, 0.0, PRINT_BACK | BIG | BONE, ["rifle"], 1.03, 1, 1.02),
		4: _l("ped31", "ped31", "1d1c20", "1d1c20", "9e2052", "9e2052", VEST, 0.0, PRINT_BACK | BIG | BONE, ["rifle", "goggles"], 1.0, 1),
		5: _l("ped20", "ped20", "1d1c20", "28374c", "", "9e2052", SASH, 0.0, 0, ["rifle", "scarf"], 1.04, 1, 1.04),
	},
	"wheels": {
		2: _l("ped31", "ped31", "64331d", "1d1c20", "2f8f9a", "9e2052", VEST, 0.0, PRINT_BACK | BIG | BONE, ["batons", "goggles"], 1.02, 1, 0.96),
		6: _l("ped24", "ped24", "1d1c20", "1d1c20", "", "9e2052", PANELS, 0.0, PRINT_BACK | BIG, ["batons", "scarf"], 1.04, 1, 1.05),
	},
}

## With the gangs installed (People.fighters()) about half of each role that is not a brute rides in on a whole bought body, masked
## and photographed; the rest stay as they were (LOOKS, BOUGHT): the horns, the big hair and long coats and lit eyes are what a role
## is read by from across the yard, so both walk side by side. The numbers the opening film casts (intro/film.gd CREW: brawler 5,
## wheels 1, guns 6 and fists 4) stay as they were: it is staged to their arms and grips. One wardrobe: near-black, oxblood, rust
## and worn leather.
const BLACK := "1d1a1d"
const BLOOD := "4d161c"
const RUST := "6b3018"
const HIDE := "40281a" ## worn leather, never for trousers: under a warm lamp they look like bare legs. Nor BLOOD
const DENIM := "1c2230"
static var FIGHTERS: Dictionary = {
	"fists": {
		2: _f("gang2", 0, ARM | BOAR | TATTOO, ["chain"], "1.0", RUST, BLACK),
		3: _f("gang1", 0, ARM | SASH_ | TATTOO, [], "1.02", BLACK, DENIM),
		8: _f("gang2", 1, ARM | STRIPE_ | DAUB, ["chain"], "0.95", BLOOD, BLACK),
		6: _f("gang1", 1, ARM | BOAR | LENSES | TATTOO, [], "1.0", HIDE, BLACK),
		9: _f("gang2", 0, ARM | SASH_ | KNEE_, [], "1.05", BLACK, DENIM),
		11: _f("gang1", 0, ARM | STRIPE_ | TATTOO, ["chain"], "0.97", BLOOD, BLACK),
	},
	"guns": {
		1: _f("gang5", 0, ARM | BOAR | LENSES, ["rifle"], "1.01", BLACK, BLACK),
		2: _f("gang4", 0, ARM | SASH_ | DAUB, ["rifle"], "0.95", BLOOD, BLACK),
		5: _f("gang5", 1, ARM | SASH_, ["rifle"], "0.96", HIDE, BLACK),
		7: _f("gang4", 1, ARM | BOAR | DAUB, ["rifle"], "1.04", RUST, BLACK),
	},
	"wheels": {
		5: _f("gang7", 0, ARM | SASH_ | LENSES, ["batons"], "1.02", BLOOD, BLACK),
		2: _f("gang6", 0, ARM | BOAR | LENSES, ["batons", "lamp"], "1.0", HIDE, BLACK),
		4: _f("gang3", 0, ARM | STRIPE_ | LENSES | DAUB, ["batons"], "0.97", RUST, BLACK),
		7: _f("gang7", 1, ARM | BOAR | LENSES, ["batons"], "0.96", BLACK, DENIM),
	},
}
const ARM := 16 # People.SIGN.ARMS, both of them or he shows nothing from one side; these are short enough for the lists above
const SASH_ := 2
const BOAR := 4
const LENSES := 8
const KNEE_ := 32
const STRIPE_ := 64
const DAUB := 128 ## pink paint over the eyes
const TATTOO := 256 ## blackwork where the arms are bare

static var _out: Dictionary = {} ## role -> how many people wear each look at this moment
static var _faces: Dictionary = {} ## head -> how many people of any role have it at this moment
static var _heads: Dictionary = {} ## sculpt -> mesh of its head
static var _binds: Dictionary = {}
static var _facts: Dictionary = {}


static func _l(body: String, head: String, top: String, legs: String, hair: String, second: String, cloth: int, sleeve: float, marks: int, worn: Array, wide: float, war_paint: int = 0, tall: float = 1.0) -> Dictionary:
	return {"body": body, "head": head, "paint": [_c(top), _c(legs), _c(hair)], "second": Color(second), "cloth": cloth, "sleeve": sleeve,
		"marks": marks, "wears": worn, "girth": wide, "paint_face": war_paint, "tall": tall}


## A look of FIGHTERS: who, which of his two sets of clothes, his marks, what he carries, height, his top, his trousers.
static func _f(who: String, set_: int, marks: int, worn: Array, tall: String, top: String, legs: String) -> Dictionary:
	var l := _l(who, who, top, legs, "", "ff2e88", PLAIN, 0.0, 0, worn, 1.0, 0, float(tall))
	l.sign = marks
	l.set = set_
	return l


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
	if FIGHTERS.has(role) and (FIGHTERS[role] as Dictionary).has(i) and People.fighters():
		return FIGHTERS[role][i]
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
		"tall": float(l.get("tall", 1.0)) * (0.98 + 0.04 * fposmod(n * 0.618034 + 0.2, 1.0) if ROLES.get(kind, "") in ["fists", "guns", "wheels", "walls"] else 0.965 + 0.075 * fposmod(n * 0.618034 + 0.2, 1.0)), "wide": l.girth}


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
	if not on_head:
		var man: Node = mesh.get_parent()
		while man != null and not man is Humanoid:
			man = man.get_parent()
		if man != null: # the role's own outline goes on with the colours (ai/gear.gd)
			(load("res://ai/gear.gd") as GDScript).call("kit", man)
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
		var most := 0.0
		for i in 3:
			tone[i] = maxf(float(face[i]) / float(arms[i]), 0.25)
			most = maxf(most, tone[i])
		if most > 4.0: # as far as the picture can be lifted; all three together, or pale hands turn orange
			for i in 3:
				tone[i] *= 4.0 / most
		mesh.set_instance_shader_parameter("skin_tone", tone.linear_to_srgb())
