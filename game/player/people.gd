class_name People
extends RefCounted
## The bought people of the street: Reallusion ActorCore, Party People 1 and 2 and Catering Staff. Their files are licensed,
## lie in assets/people_bought/ (git-ignored) and are made by tools/people.py and tools/people_pack.gd. Where they are missing,
## everything here answers "nobody" and the street is populated by our own sculpts (Humanoid, Outfit, Crew).
## A passer-by keeps his kind ("ped", "ped2" .. "ped13", which is what crowds deal and count); CAST says which bought body
## plays it. No body plays two kinds, so whoever keeps one kind apart keeps faces apart.

const DIR := "res://assets/people_bought/"
const SIZES := DIR + "people.json"
## The rancher (ped5), the grandmother (ped11) and the woman in the headscarf (ped12) stay our own: nobody bought is old, wears a
## hat or a long coat, and a street of handsome thirty-year-olds looks cloned from across the road. "" is our own sculpt of that kind,
## out now and then: the man in the turban. (Not of ped2, ped3, ped4, ped13: they borrow heads in crew.gd,
## and every further sculpt costs 21 MB.)
const CAST: Dictionary = {
	"ped": ["ped22", "ped42", "ped30"], "ped2": ["ped20", "ped45"], "ped3": ["ped21"], "ped4": ["ped31"], "ped8": ["ped40", "ped26", "ped46", "ped32", "ped27"],
	"ped9": ["", "ped41", "ped23", "ped24"], "ped13": ["ped43", "ped28", "ped44", "ped25", "ped29"],
	# they work here: cooks, waiters, somebody from the counter
	"ped6": ["ped35", "ped37"], "ped7": ["ped33", "ped38"], "ped10": ["ped34", "ped36"],
}
## Dressed for the rain: their head on the coat of one of our own sculpts (parka, duster, long coat), put together as player/crew.gd
## does it. Body, head, girth, then one line per person: top, trousers, hair ("" as photographed), what he carries.
const COATS: Dictionary = {
	"ped40": ["ped2", "ped32", 0.92, [["4f5f3c", "26282e", "", ""], ["7a3a2c", "2b3550", "", "umbrella"], ["2a4a6e", "26282e", "5a2a2a", "phones"]]],
	"ped41": ["ped5", "ped24", 1.0, [["2b2d33", "", "", "umbrella"], ["5a4a36", "", "", ""], ["3a4438", "", "", ""]]],
	"ped42": ["ped4", "ped30", 1.0, [["8a2f35", "26272d", "", "umbrella"], ["3a4a5e", "26272d", "", ""], ["6f6a5c", "2b2d33", "3a2a24", "umbrella"]]],
	"ped43": ["ped2", "ped25", 1.02, [["2f3a4a", "3a332c", "", ""], ["8a6a2c", "2b2d33", "", "phones"], ["3c3d42", "2c3a55", "", "pack"]]],
	"ped44": ["ped4", "ped29", 1.0, [["5a3a5c", "26272d", "", ""], ["2f5a56", "2b2d33", "", "umbrella"], ["8a7a5a", "3a332c", "", "umbrella"]]],
	"ped45": ["ped5", "ped20", 1.0, [["4a4d52", "", "", ""], ["5a3826", "", "", "umbrella"], ["2c3a46", "", "", ""]]],
	"ped46": ["ped4", "ped27", 0.98, [["34383f", "26272d", "", "umbrella"], ["9a6a34", "2b2d33", "", ""], ["6a2f3a", "26272d", "", "umbrella"]]],
}
const STAFF: PackedStringArray = ["ped6", "ped7", "ped10"]
const OWN := Color(1, 1, 1, 0) ## as he was photographed
## Per body: colours of the top, of the trousers, of the hair; what he may carry; and for bare arms, chest and legs
## [sleeve down to (0.8 wrist), chest, legs]: a jersey and tights, because it rains and this is a street, not a party.
const WHO: Dictionary = {
	"ped20": [[OWN, Color("5a3b2a"), Color("3d4a3a"), Color("6a6d74")], [OWN, Color("3a3d45"), Color("5a5142")], [OWN], ["", "umbrella", "sling"], []], # blazer and jeans
	"ped21": [[Color("3a5a74"), Color("8a4a2c"), Color("4a5a3c"), OWN, Color("8d8f94"), Color("7a2f35")], [OWN, Color("2c3850"), Color("4c4438")], [OWN, Color("2a1c14"), Color("8a6a42")], ["", "pack", "umbrella"], []], # bomber jacket
	"ped22": [[OWN, Color("f0b8a0"), Color("a8e0d0"), Color("f0e0a8")], [Color("2b3448"), OWN, Color("4a4538"), Color("2c2d32")], [OWN, Color("2a1d16"), Color("8a4a2a")], ["", "phones", "sling"], []], # printed shirt
	"ped23": [[OWN, Color("4b4a48"), Color("6a4a30"), Color("384a3a")], [OWN, Color("2c2d33"), Color("5c5444")], [OWN], ["", "umbrella", "phones"], []], # lined denim jacket
	"ped24": [[OWN, Color("3a3b40"), Color("5a4a3a"), Color("5c2f34"), Color("6d7076")], [OWN], [OWN], ["umbrella", "", "umbrella"], []], # suit
	"ped25": [[OWN, Color("4a5568"), Color("6a5a44"), Color("47513f"), Color("6b3034")], [OWN, Color("3a3f4a"), Color("4e473a")], [OWN, Color("2a1d16"), Color("5c3a22")], ["", "sling", "umbrella"], []], # black jacket
	"ped26": [[OWN, Color("f0c0c8"), Color("c0d8c0"), Color("d8d8e8")], [OWN], [OWN, Color("5a3220"), Color("2a1e18")], ["umbrella"], [0.0, 0.0, 1.0]], # printed dress, long sleeves
	"ped27": [[Color("35586a"), Color("7a3038"), Color("4f5f42"), OWN, Color("7f6a4a")], [OWN], [OWN, Color("3a2014")], ["umbrella"], [0.77, 1.0, 1.0]], # fitted dress
	"ped28": [[OWN, Color("b8c8e0"), Color("e0b0a0"), Color("b8d0b0")], [OWN, Color("28324a"), Color("4a4236")], [OWN, Color("2a1c15"), Color("a07a48")], ["sling", "", "umbrella"], [0.0, 1.0, 0.0]], # snake jacket
	"ped29": [[OWN, Color("f0b8b0"), Color("a8c8f0"), Color("f0e0b0")], [OWN], [OWN], ["umbrella"], [0.77, 1.0, 1.0]], # flowered dress
	"ped30": [[Color("8a2a30"), Color("2f5a52"), Color("35456a"), Color("9a7436"), Color("4a3a4e")], [OWN], [OWN, Color("6a3a22"), Color("3a2a24")], ["umbrella"], [0.77, 1.0, 1.0]], # plain dress
	"ped31": [[OWN, Color("5a6a7c"), Color("7a4a34"), Color("5c5f64")], [OWN, Color("232838"), Color("352f28")], [OWN, Color("8a5a3a"), Color("3a2a22")], ["phones", "", "pack"], []], # denim jacket
	"ped32": [[Color("c8b0a0"), Color("d08a80"), Color("a0b8a8"), OWN], [OWN], [OWN, Color("5a2a2a")], ["umbrella"], [0.42, 1.0, 1.0]], # tattoos, printed dress
	"ped33": [[OWN, Color("6a2a30"), Color("3a5a44"), Color("3c3d42")], [OWN, Color("28324a")], [OWN, Color("2c1d15"), Color("6a3a20")], [""], [0.0, 0.0, 1.0]], # waitress, apron
	"ped34": [[OWN, Color("5c2a34"), Color("36503e"), Color("3a3b40")], [OWN, Color("28324a")], [OWN, Color("2c1d15"), Color("a07c4c")], ["", "umbrella"], [0.0, 0.0, 1.0]], # waitress, waistcoat
	"ped35": [[OWN, Color("6a2a30"), Color("3c3d42")], [OWN, Color("4a4438")], [OWN], [""], []], # cook
	"ped36": [[OWN, Color("5c2a34"), Color("3a3b40"), Color("3f5a48")], [OWN, Color("28324a")], [OWN, Color("2c1d15")], ["", "umbrella"], []], # waiter
	"ped37": [[OWN, Color("5a7a94"), Color("8a4a3c"), Color("5f6f56")], [OWN, Color("28324a")], [OWN], ["", "sling"], []], # waiter, short sleeves
	"ped38": [[OWN, Color("6a2a30"), Color("3f5a48"), Color("3c3d42")], [OWN, Color("4a4438")], [OWN], [""], []], # counter, apron
}
const PRINTS: PackedStringArray = ["ped22", "ped26", "ped28", "ped29", "ped32"] ## dyed as a whole, or the picture on the cloth is lost
const FAIR := 0.165 ## the palest skin, mean of its texture
## What his hands do while he stands: [left, right], names as in Humanoid._stand_about. "" hangs, as he was captured.
const HANDS: Array = [["", ""], ["front", "front"], ["", "pocket"], ["", ""], ["back", "back"], ["pocket", ""], ["front", "front"], ["", ""]]
const NO_POCKETS: PackedStringArray = ["ped26", "ped27", "ped28", "ped29", "ped30", "ped32", "ped33", "ped34", "ped35", "ped38"]
const UNDER: Array[Color] = [Color("17181c"), Color("2a2c36"), Color("35222a"), Color("3a3633"), Color("22302f")] ## jerseys and tights
## What an action does to a face: [smile, open mouth, brows, lids]; negative mouth: it talks.
const FACE: Dictionary = {
	"talk": [0.15, -0.5, 0.2, 0.0], "laugh": [1.0, -0.8, 0.3, 0.35], "cheer": [1.0, 0.7, 0.6, 0.0], "wave": [0.7, 0.1, 0.5, 0.0], "taunt": [0.4, -0.5, 0.3, 0.0],
	"film": [0.35, 0.12, 0.6, 0.0], "point": [0.5, 0.45, 0.8, 0.0], "startle_hop": [0.0, 0.8, 1.0, 0.0], "startle_shield": [0.0, 0.5, 0.7, 0.6],
	"startle_clutch": [0.0, 0.7, 1.0, 0.0], "dive": [0.0, 0.8, 1.0, 0.3], "fall": [0.0, 0.6, 0.6, 0.7], "cower": [0.0, 0.4, 0.8, 0.7], "smoke": [0.0, 0.05, 0.0, 0.25],
	"idle_phone": [0.1, 0.0, 0.0, 0.3], "drink": [0.0, 0.1, 0.1, 0.2],
}

static var off := OS.get_environment("NG_PEOPLE") == "0" ## tests that measure our own sculpts set this
static var _sizes: Dictionary = {}
static var _scenes: Dictionary = {}
static var _heads: Dictionary = {}
static var _facts: Dictionary = {}
static var _there := -1
static var asked: PackedStringArray = [] ## requests still open, Preload.drop() closes them


## All of them are installed. Half a cast counts as none: the crowd's bookkeeping relies on who plays whom.
static func ready() -> bool:
	if _there < 0:
		_there = int(FileAccess.file_exists(SIZES) or ResourceLoader.exists(SIZES))
		for who: String in WHO:
			_there = mini(_there, int(ResourceLoader.exists(DIR + who + ".scn")))
	return _there == 1 and not off


static func has(who: String) -> bool:
	return WHO.has(who) and ready()


## Who plays this passer-by (a key of WHO or COATS); "" when he is one of our own.
static func cast(kind: String, person: int) -> String:
	if not CAST.has(kind) or not ready():
		return ""
	var bodies: Array = CAST[kind]
	return bodies[posmod(person * 7 + person / 3, bodies.size())]


static func scene(who: String) -> PackedScene:
	if not _scenes.has(who): # held: a scene nobody holds is read from disk again for the next one
		_scenes[who] = load(DIR + who + ".scn")
		# he melts before the lens dot by dot, like everybody else (look/shaders/sight.gdshaderinc)
		var top := (_scenes[who] as PackedScene).instantiate()
		_heads[who] = top.get_meta("head")
		_facts[who] = top.get_meta("facts")
		for mi: MeshInstance3D in top.find_children("*", "MeshInstance3D", true, false):
			(mi.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("eye_y", float(fit(who).eye.y))
			(load("res://look/look.gd") as GDScript).call("cut_away_material", mi.mesh.surface_get_material(0))
			(_heads[who] as ArrayMesh).surface_set_material(0, mi.mesh.surface_get_material(0))
		top.free()
	return _scenes[who]


static func head_mesh(who: String) -> ArrayMesh:
	scene(who)
	return _heads[who]


## What Crew.facts() has for our own heads. The tone of his skin is that of the picture times what _expose() leaves of it.
static func facts(who: String) -> Dictionary:
	scene(who)
	var f: Dictionary = (_facts[who] as Dictionary).duplicate()
	f.face = (f.face as Array).map(func(v: float) -> float: return v * _pale(who))
	return f


## Somebody in a coat, as a line for Crew; {} for those who came in their own clothes.
static func coat(name_: String, person: int) -> Dictionary:
	if not COATS.has(name_):
		return {}
	var c: Array = COATS[name_]
	var way: Array = c[3][posmod(person / 2 + person, (c[3] as Array).size())]
	var l := Crew._l(c[0], c[1], way[0], way[1], way[2], "1c1d21", Crew.PLAIN, 0.0, 0, (["muffler"] if c[0] != "ped2" else []) + ([way[3]] if way[3] != "" else []), c[2]) # open collars want something round the neck
	l.civil = true
	return l


## Ask the loader for all of them, on its own threads. For the start of loading.
static func request() -> void:
	if ready() and DisplayServer.get_name() != "headless":
		for who: String in WHO:
			if not _scenes.has(who) and not ResourceLoader.has_cached(DIR + who + ".scn"):
				if ResourceLoader.load_threaded_request(DIR + who + ".scn") == OK:
					asked.append(DIR + who + ".scn")


static func fit(who: String) -> Dictionary:
	if _sizes.is_empty():
		_sizes = JSON.parse_string(FileAccess.get_file_as_string(SIZES))
	return _sizes.get(who, {})


## Same shape as Outfit.own().
static func pick(who: String, person: int) -> Dictionary:
	var sets: Array = WHO[who]
	var n := absi(person)
	var tops: int = (sets[0] as Array).size()
	return {
		"top": n % tops,
		"legs": (n / 2 + n / tops) % (sets[1] as Array).size(),
		"hair": (n * 2 + n / tops) % (sets[2] as Array).size(),
		"skin": n % UNDER.size(), # the jersey: his skin stays his own
		"worn": sets[3][(n + n / tops) % (sets[3] as Array).size()],
		"beat": 3.0 + 61.0 * fposmod(n * 0.618034, 1.0),
		"tall": 0.965 + 0.07 * fposmod(n * 0.618034 + 0.2, 1.0),
		"wide": 0.98 + 0.05 * fposmod(n * 0.754878 + 0.5, 1.0),
	}


static func colour(mesh: MeshInstance3D, who: String, look: Dictionary) -> void:
	var sets: Array = WHO[who]
	if look.has("crew"):
		_enlist(mesh, who, look)
		return
	mesh.set_instance_shader_parameter("top_tint", _dye(sets[0][int(look.top) % (sets[0] as Array).size()], who in PRINTS))
	mesh.set_instance_shader_parameter("legs_tint", _dye(sets[1][int(look.legs) % (sets[1] as Array).size()]))
	mesh.set_instance_shader_parameter("hair_tint", _dye(sets[2][int(look.hair) % (sets[2] as Array).size()]))
	mesh.set_instance_shader_parameter("beat", float(look.get("beat", 0.0)))
	_expose(mesh, who)
	var bare: Array = sets[4]
	if not bare.is_empty():
		mesh.set_instance_shader_parameter("under", UNDER[int(look.get("skin", 0)) % UNDER.size()])
		mesh.set_instance_shader_parameter("cover", Vector4(bare[0], bare[1], bare[2], 0.3))


## Photographed in two studios: the paler set would burn out under our lamps.
static func _pale(who: String) -> float:
	return clampf(FAIR / float((fit(who).mean as Dictionary).skin), 0.6, 1.0)


static func _expose(mesh: MeshInstance3D, who: String) -> void:
	var pale := _pale(who)
	mesh.set_instance_shader_parameter("skin_tone", Color(pale, pale, pale).linear_to_srgb())


## In the clothes of the Razorbacks: `look.crew` is a line of Crew.LOOKS.
static func _enlist(mesh: MeshInstance3D, who: String, look: Dictionary) -> void:
	var l: Dictionary = look.crew
	var names: PackedStringArray = ["top_tint", "legs_tint", "hair_tint"]
	for i in 3:
		mesh.set_instance_shader_parameter(names[i], Crew._dye(l.paint[i]))
	if l.has("civil"): # only his head is his own
		mesh.set_instance_shader_parameter("beat", float(look.beat))
		mesh.set_instance_shader_parameter("gang", Vector4(0.0, 0.0, 0.0, 0.095 - float(_facts[who].chin) + 0.45 * float(_facts[who].depth)))
		_expose(mesh, who)
		return
	mesh.set_instance_shader_parameter("second", Color((l.second as Color) * 0.8, 1.0))
	mesh.set_instance_shader_parameter("gang", Vector4(maxi(1, l.cloth) if l.cloth != Crew.PLAIN else Crew.LEATHER, l.marks, 0.8, float(l.get("paint_face", 0))))
	mesh.set_instance_shader_parameter("beat", float(look.beat))
	var bare: Array = WHO[who][4]
	if not bare.is_empty():
		mesh.set_instance_shader_parameter("under", UNDER[0])
		mesh.set_instance_shader_parameter("cover", Vector4(0.0 if int(l.marks) & Crew.INK else float(bare[0]), 0.0 if int(l.marks) & Crew.INK else 1.0, bare[2], 0.4))
	if Outfit.EDGE.has(look.kind):
		mesh.set_instance_shader_parameter("edge", Color(Outfit.EDGE[look.kind][0], Outfit.EDGE[look.kind][1]))
	_expose(mesh, who)


static func _dye(c: Color, print_: bool = false) -> Color:
	return c if c.a == 0.0 else (Color(c, 0.5) if print_ else Color(c * 0.85, 0.92))


static func hands(who: String, person: int) -> Array:
	var h: Array = HANDS[posmod(person * 5 + person / 8, HANDS.size())]
	return ["", ""] if h.has("pocket") and who in NO_POCKETS else h


## The face this moment, for whoever is near enough to see it: a mouth that talks, brows that go up, a smile of his own.
static func live(h: Humanoid, delta: float) -> void:
	var mesh := h._head if h._head else h._mesh
	var now: Vector4 = mesh.get_meta("mood", Vector4.ZERO)
	var own := 0.12 * (h._seed % 4) if not h.outfit.has("crew") or h.outfit.crew.has("civil") else 0.0 # some people look friendly
	var want := Vector4(own, 0.0, 0.0, 0.0)
	var f: Array = FACE.get(h._action, [])
	if h.ragdolling or h.downed:
		f = FACE.fall
	if not f.is_empty():
		want = Vector4(maxf(own, f[0]), f[1], f[2], f[3])
		if want.y < 0.0:
			var t := h._clock * 6.3 + h._seed
			want.y *= -absf(sin(t) * sin(t * 0.37 + 1.0)) - 0.1
			want.y = absf(want.y)
	_watch(h, mesh)
	var next := now.lerp(want, 1.0 - exp(-14.0 * delta))
	if (next - now).length_squared() > 1e-5:
		mesh.set_instance_shader_parameter("mood", next)
		mesh.set_meta("mood", next)


## Where his eyes are: on the hero when he is near and in front, else they jump from one thing to the next.
static func _watch(h: Humanoid, mesh: MeshInstance3D) -> void:
	var t := h._clock * (0.7 + 0.1 * (h._seed % 5)) + h._seed * 3.7
	var beat := floorf(t)
	var gaze := Vector2(sin(beat * 12.9 + h._seed), 0.4 * sin(beat * 7.3)) * 0.55 * signf(sin(beat * 3.1)) # to his left, up; 1 is as far as they go
	if h._look_on:
		var head := h.global_transform * h.solved(4)
		var to := (h.global_basis.inverse() * (h._look - head)).normalized()
		if to.z < -0.3: # the head has turned part of the way already
			gaze = Vector2(-to.x, to.y) * 0.45
	gaze = gaze.snappedf(0.04)
	if mesh.get_meta("gaze", Vector2.INF) != gaze:
		mesh.set_instance_shader_parameter("gaze", gaze)
		mesh.set_meta("gaze", gaze)
