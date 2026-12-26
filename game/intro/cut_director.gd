extends "res://intro/cut_flare.gd"
## The director's cut: a studio logo, a blow that is cut off, a hunt, and what he does to the throne. 77 seconds, dark, one colour at a time; the only joke is
## the last line. Same story and the same recorded words as the others, but no picture of theirs: the machine is film.gd,
## the pieces of light are cut_flare.gd's, every shot is here.

const Body := preload("res://player/hero_body.gd")
const Limbs := preload("res://intro/limbs.gd")
const Recoil := preload("res://ai/recoil.gd")
const Studio := preload("res://intro/studio.gd")
const GRADE: Shader = preload("res://intro/grade.gdshader")
const BLACKOUT: Shader = preload("res://intro/blackout.gdshader")
const HALO: Shader = preload("res://intro/halo.gdshader")
const BEAD: Shader = preload("res://intro/bead.gdshader")
const ROAD := 60.0 ## z of the avenue it all happens on; he rides it westward, a straight 250 metres
const RED := Color(1.0, 0.16, 0.10)
const AMBER := Color(1.0, 0.62, 0.24)
const TOWER := Vector3(196.0, 60.0, -196.0) ## the golden V
const HERE := Vector3(22.0, 0.0, ROAD) ## where he stands in the rain
const YARD := 66.0 ## x of the line the Razorbacks come out of the fog on
const WAIT := 46.0 ## x where he stands before them
const EYE := Vector3(0.0305, 0.0345, 0.118) ## of his, from the head bone: aside, up, out
const SPEED := 12.0
const DUCK := 4.3 ## seconds into the long shot that he is under the trailer
const HIGH := 0.12 ## metres the trailer stands higher than it was built
const GAP := 8.6 ## metres the truck is behind him there
const KERB := 64.6 ## z of the rail he takes
const KERB_Y := 0.62
const BLOW := 2.0 * BEAT ## seconds into their shots that the blows land
const LATER := 0.5 * BEAT ## the second of them is seen that much longer before it
const CRUSH_AT := BEAT ## seconds into its shot that his fist is in the gold
const HOLD := 0.05 ## and for that long nothing moves: three frames
const ROD := 0.036 ## metres: half as thick as a bat, and as his forearm
const WRIST := 0.040
const HALO_AT := Vector3(104.0, 6.75, -84.0) ## the middle of the Halo
## What the captured tricks are called, when they leave the ground and when they are down again.
const TRICKS := {"kickflip": ["kickflip", 1.938, 2.4268, "kickflip"], "tre_flip": ["tre_flip", 2.5667, 3.0573, "treflip"], "fs_shove": ["fs_shove", 2.7333, 3.1923, "fs_shove"], "shove": ["shove", 2.95, 3.3158, "shove"], "ollie": ["ollie", 1.8135, 2.2427, ""]}
## What stays of the colours in a shot: [how much goes, tint of the grey, the colour that is allowed, contrast, corners].
const LIGHTS: Dictionary = {
	"bead_": [0.75, Color(0.80, 0.92, 1.12), CYAN, 0.25, 0.5], "palm": [0.75, Color(0.80, 0.92, 1.12), CYAN, 0.25, 0.5], "eyes": [0.7, Color(0.80, 0.92, 1.12), CYAN, 0.3, 0.6],
	"out_": [0.0, Color.WHITE, GOLD, 0.15, 0.4], "signs_": [0.95, Color(1.12, 0.84, 0.46), GOLD, 0.45, 0.7], "lid": [0.8, Color(0.75, 0.85, 1.1), RED, 0.3, 0.5], "half": [0.85, Color(1.0, 0.95, 0.88), GOLD, 0.35, 0.6],
	"fog": [0.92, Color(1.25, 0.62, 0.52), RED, 0.3, 0.6], "still": [0.9, Color(0.86, 0.94, 1.1), CYAN, 0.25, 0.5], "clack": [0.9, Color(0.86, 0.94, 1.1), CYAN, 0.3, 0.5],
	"hurl": [0.35, Color(0.88, 0.94, 1.1), AMBER, 0.2, 0.4], "strike": [0.6, Color(0.88, 0.94, 1.1), AMBER, 0.25, 0.5], "grill": [0.75, Color(1.2, 0.68, 0.58), CYAN, 0.25, 0.5], "jam": [0.45, Color(0.88, 0.94, 1.1), AMBER, 0.15, 0.4], "crush": [0.35, Color(0.85, 0.92, 1.1), GOLD, 0.2, 0.4],
	"loose": [0.45, Color(0.88, 0.94, 1.1), AMBER, 0.2, 0.4], "hunt": [0.35, Color(0.88, 0.94, 1.1), AMBER, 0.15, 0.35], "beside": [0.35, Color(0.88, 0.94, 1.1), AMBER, 0.15, 0.35],
	"parry": [0.6, Color(0.88, 0.94, 1.1), AMBER, 0.25, 0.5], "leap": [0.6, Color(0.88, 0.94, 1.1), AMBER, 0.25, 0.5], "taunt": [0.35, Color(0.88, 0.94, 1.1), AMBER, 0.15, 0.35], "answer": [0.6, Color(0.88, 0.94, 1.1), AMBER, 0.25, 0.5], "blaze_": [0.5, Color(0.88, 0.94, 1.1), AMBER, 0.2, 0.45],
	"top": [0.8, Color(0.8, 0.9, 1.15), GOLD, 0.3, 0.5], "other": [0.75, Color(0.8, 0.9, 1.12), CYAN, 0.3, 0.55], "plunge": [0.55, Color(0.8, 0.9, 1.15), CYAN, 0.2, 0.4], "spin": [0.45, Color(0.72, 0.86, 1.15), CYAN, 0.2, 0.4], "flip": [0.45, Color(0.72, 0.86, 1.15), CYAN, 0.2, 0.4], "knows": [0.6, Color(1.0, 0.92, 0.82), GOLD, 0.35, 0.6], "impact": [0.7, Color(0.8, 0.9, 1.1), CYAN, 0.4, 0.6]}

var _studio: Control
var _night := ColorRect.new() ## black
var _grading := ShaderMaterial.new()
var _grade := ColorRect.new()
var _dead := MeshInstance3D.new() ## the city going out
var _bead := MeshInstance3D.new()
var _irises: Array[MeshInstance3D] = []
var _crown := MultiMeshInstance3D.new()
var _hung := MultiMeshInstance3D.new() ## rain that has stopped in the air
var _truck := Node3D.new()
var _body: Node3D
var _heads: Array[MeshInstance3D] = [] ## its lamps, seen from in front
var _heads_mat := StandardMaterial3D.new()
var _throw := SpotLight3D.new()
var _trailer := Node3D.new()
var _drums := Node3D.new()
var _kerb := MeshInstance3D.new()
var _space := Node3D.new() ## a parking space with a name on it
var _hose: MeshInstance3D
var _crest := Node3D.new() ## the V on his throne, in halves
var _arms_v: Array[Node3D] = []
var _signs: Array[Node3D] = []
var _fleet := MultiMeshInstance3D.new()
var _fleet_eyes := MultiMeshInstance3D.new()
var _posts: Array[Node3D] = [] ## things of the road that go past the lens
var _clubs: Array[Node3D] = []
var _thrown: Dictionary = {} ## club -> how it left his hands
var measured: Dictionary = {} ## what touched what, and how nearly; for tests/test_intro.gd
var _hounds: Array[Node3D] = [] ## three drones that hunt with the truck
var _beams2: Array[SpotLight3D] = []
var _bloom := MeshInstance3D.new() ## the heart of a fire


func _init() -> void:
	super()
	T = preload("res://intro/timing_director.gd")
	SCORE = "res://assets/music/intro_director.ogg"
	before = 0.5
	duck = 8.0
	LENGTH = T.FIN * BEAT
	POP_AT = T.HANG * BEAT - 0.08
	HORNS = T.CRUSH * BEAT + CRUSH_AT
	HIT = HORNS
	var cold := {"side": 1.0, "rain": 0.35, "key": [Color(0.75, 0.88, 1.0), 2.0], "rim": [Color(0.3, 0.75, 1.0), 6.0], "ambient": 0.4, "district": 0.3}
	var high := _merged({"rain": 0.0, "blur": 0.04, "key": [Color(0.8, 0.92, 1.0), 3.4], "rim": [Color(0.12, 0.72, 1.0), 11.0], "ambient": 0.55}, cold)
	var hunted := {"side": 1.0, "rain": 0.9, "blur": 0.0, "key": [Color(0.85, 0.93, 1.0), 1.9], "rim": [Color(0.3, 0.75, 1.0), 6.0], "ambient": 0.4, "district": 0.3, "fog_d": 0.004, "haze": 0.014}
	SHOTS = [
		[0.0, "studio_", "", {}, ""],
		[T.COLD * BEAT, "hurl", "hero", hunted, "hero"],
		[T.BLOWN * BEAT, "strike", "hero", hunted, "hero"],
		[T.BLACK * BEAT, "black", "", {}, ""],
		[T.RAIN * BEAT, "bead_", "silhouette", {"rain": 0.0, "blur": 0.10, "focus": 0.2, "haze": 0.02}, ""],
		[T.PALM * BEAT, "palm", "hero", {"side": -1.0, "rain": 0.0, "blur": 0.12, "key": [Color(0.8, 0.9, 1.0), 0.5], "rim": [Color(0.3, 0.75, 1.0), 1.4], "ambient": 0.2}, "hero"],
		[T.EYES * BEAT, "eyes", "hero", {"side": 1.0, "rain": 0.25, "blur": 0.12, "key": [Color(0.8, 0.9, 1.0), 1.7], "rim": [Color(0.3, 0.75, 1.0), 7.0], "ambient": 0.35}, "hero"],
		[T.OUT * BEAT, "out_", "skyline", {"rain": 0.6, "blur": 0.0}, ""],
		[T.STREET * BEAT, "signs_", "street", {"rain": 0.7, "blur": 0.0, "district": 0.08, "ambient": 0.25, "haze": 0.012}, ""],
		[T.LID * BEAT, "lid", "silhouette", {"rain": 0.8, "blur": 0.0, "haze": 0.03}, ""],
		[T.JAW * BEAT, "half", "villain", _merged({"side": 1.0, "blur": 0.05, "rain": 0.0, "key": [Color(1.0, 0.84, 0.6), 0.0], "rim": [Color(1.0, 0.3, 0.16), 0.0], "fill": [Color(1.0, 0.84, 0.6), 0.0], "ambient": 0.0, "district": 0.0, "exposure": 0.55}, COLD), "voss"],
		[T.FOG * BEAT, "fog", "silhouette", {"side": -1.0, "rain": 0.8, "blur": 0.0, "rim": [RED, 5.0], "district": 0.0, "fog_d": 0.016, "haze": 0.045}, "gang"],
		[T.LAMPS * BEAT, "grill", "silhouette", {"side": -1.0, "rain": 0.8, "blur": 0.0, "rim": [RED, 5.0], "district": 0.0, "fog_d": 0.008, "haze": 0.02}, ""],
		[T.STILL * BEAT, "still", "hero", {"side": -1.0, "rain": 0.0, "blur": 0.03, "key": [Color(1.0, 0.97, 0.92), 3.6], "rim": [Color(0.5, 0.8, 1.0), 6.0], "ambient": 0.14, "district": 0.0, "fog_d": 0.003, "haze": 0.008}, "hero"],
		[T.CLACK * BEAT, "clack", "hero", {"side": -1.0, "rain": 0.0, "blur": 0.05, "key": [Color(1.0, 0.97, 0.92), 2.6], "rim": [Color(0.5, 0.8, 1.0), 6.0], "ambient": 0.14, "district": 0.0, "fog_d": 0.003, "haze": 0.008}, "hero"],
		[(T.LOOSE - 1.0) * BEAT, "gone", "", {}, ""],
		[T.LOOSE * BEAT, "loose", "hero", hunted, "hero"],
		[T.HUNT * BEAT, "hunt", "hero", hunted, "hero"],
		[T.GRIND * BEAT, "beside", "hero", hunted, "hero"],
		[T.PARRY * BEAT, "parry", "hero", hunted, "hero"],
		[T.LEAP * BEAT, "leap", "hero", hunted, "hero"],
		[T.ANSWER * BEAT, "answer", "hero", hunted, "hero"],
		[T.BLAZE * BEAT, "taunt", "hero", hunted, "hero"],
		[T.JAM * BEAT, "jam", "hero", hunted, "hero"],
		[T.FRONT * BEAT, "blaze_", "hero", _merged({"side": 1.0, "key": [Color(1.0, 0.92, 0.84), 2.4]}, hunted), "hero"],
		[T.TOP * BEAT, "top", "hero", cold, "hero"],
		[T.OTHER * BEAT, "other", "hero", _merged({"blur": 0.1, "side": -1.0}, cold), "hero"],
		[T.PLUNGE * BEAT, "plunge", "hero", cold, "hero"],
		[T.HANG * BEAT, "spin", "hero", high, "hero"],
		[T.TURNS * BEAT, "flip", "hero", high, "hero"],
		[T.KNOWS * BEAT, "knows", "villain", _merged({"side": 1.0, "blur": 0.05, "rain": 0.0, "key": [Color(1.0, 0.86, 0.66), 1.4], "rim": [Color(0.3, 0.7, 1.0), 4.0], "ambient": 0.2}, COLD), "voss"],
		[T.IMPACT * BEAT, "impact", "hero", cold, "hero"],
		[T.CRUSH * BEAT, "crush", "hero", _merged({"rain": 0.25, "blur": 0.14, "side": 1.0, "ambient": 0.45, "district": 0.0}, high), "hero"],
		[T.DARK * BEAT, "nothing", "", {}, ""],
		[T.TITLE * BEAT, "title", "", {}, ""],
	]
	LINES = []
	for row: Array in [["intro_1", "Dallas, 2089. It only rains at night now.|It's always night."], ["intro_2", "Baron Voss bought the streets.|Then the sky.|Then the jaw."],
			["intro_3", "His Razorbacks took my spots, my block,|and my parking space."], ["intro_4", "That last one was personal."], ["yard_hey", "Hey! Yeah, you!|That's my parking space!"],
			["yard_block", "Get off my block,|and take your ugly ass truck with you!"], ["intro_5", "I had a good plan.|This is the other one."], ["intro_7", "That was for the parking space."]]:
		var said: Array = T.SAID[row[0]]
		var parts: Array = said[2]
		var words: String = row[1]
		LINES.append([said[0], row[0], "SHOEMONEY", words if words.count("|") == parts.size() else words.replace("|", " "), said[1], parts])
	var ride: float = T.HUNT * BEAT
	var along: float = T.GRIND * BEAT
	var one: float = T.PARRY * BEAT + BLOW
	var two: float = T.LEAP * BEAT + LATER + BLOW
	var three: float = T.ANSWER * BEAT + BLOW
	var boom: float = T.BOOM * BEAT
	var top: float = T.HANG * BEAT
	SOUNDS = [
		[Studio.LOCK * BEAT, "gauntlet_slam", 9.0, 0.5], [Studio.LOCK * BEAT + 0.004, "shield_clang", 6.0, 0.55], [Studio.LOCK * BEAT + 0.008, "explosion", 2.0, 0.5],
		[T.COLD * BEAT + 0.01, "horn", 0.0, 0.62], [T.COLD * BEAT + 0.5 * BEAT, "ollie", 9.0, 0.95], [T.COLD * BEAT + PASSES, "whoosh", 7.0, 0.7], [T.BLOWN * BEAT - 0.12, "bash", 4.0, 0.6], [T.BLOWN * BEAT + 0.9, "whoosh", 3.0, 0.8], [T.BLACK * BEAT - 0.24, "whoosh", 8.0, 0.65],
		[(T.PALM + 0.5) * BEAT, "splash", -8.0, 0.45],
		[T.STREET * BEAT, "horn", -16.0, 0.5], [T.LID * BEAT + 0.1, "drone_down", -6.0, 0.6], [T.JAW * BEAT, "shield_clang", 0.0, 0.5],
		[T.FOG * BEAT + 0.1, "grind_start", -8.0, 0.6], [(T.FOG + 1.0) * BEAT, "coin_hit", -10.0, 0.5], [(T.FOG + 3.0) * BEAT, "coin_hit", -9.0, 0.5], [T.LAMPS * BEAT, "couple_short", 2.0, 0.6], [T.LAMPS * BEAT + 0.01, "horn", -4.0, 0.55],
		[(T.CLACK + 1.0) * BEAT, "board_wood", 9.0, 0.9], [(T.CLACK + 1.0) * BEAT + 0.005, "board_clang", 2.0, 0.85],
		[T.LOOSE * BEAT + 0.1, "horn", -3.0, 0.6], [T.LOOSE * BEAT + BEAT, "ollie", 8.0, 1.0], [T.LOOSE * BEAT + 2.0 * BEAT, "land_hard", 6.0, 1.0], [T.LOOSE * BEAT + 3.0 * BEAT, "ollie", 7.0, 1.08], [T.LOOSE * BEAT + 3.75 * BEAT, "land_hard", 5.0, 1.08],
		[ride + 2.0, "ollie", 8.0, 0.95], [ride + 2.0 + BEAT, "land_hard", 7.0, 0.95], [ride + DUCK - 0.12, "whoosh", 6.0, 0.7], [ride + DUCK + GAP / SPEED, "break_metal", 9.0, 0.6], [ride + DUCK + GAP / SPEED + 0.02, "bash", 6.0, 0.6], [ride + DUCK + GAP / SPEED + 0.1, "break_glass", 2.0, 0.8],
		[ride + SHOVE, "ollie", 7.0, 1.05], [ride + SHOVE + 0.5, "land_hard", 6.0, 1.05],
		[along + LOCK - 0.02, "grind_neon_start", 5.0, 0.9], [along + LOCK, "grind_start", 8.0, 0.9], [along + 1.2, "break_metal", 2.0, 0.9], [along + OFF_RAIL, "ollie", 8.0, 1.0], [along + OFF_RAIL + 0.6, "land_hard", 8.0, 0.95],
		[one - 0.2, "whoosh", 5.0, 0.8], [one, "shield_clang", 2.5, 0.85], [one + 0.005, "gauntlet_slam", 0.5, 0.9], [one + 0.62, "fall_body", 2.0, 1.0], [one + 0.85, "break_metal", -5.0, 1.4],
		[two - 0.62, "ollie", 8.0, 1.0], [two - 0.24, "whoosh", 6.0, 0.7], [two, "board_wood", 9.0, 0.8], [two + 0.01, "punch_heavy", 5.0, 0.9], [two + 0.30, "land_hard", 7.0, 1.0], [two + 0.5, "fall_body", 3.0, 1.0],
		[three - 0.2, "whoosh", 6.0, 0.75], [three, "punch_heavy", 9.0, 0.8], [three + 0.005, "gauntlet_slam", 6.0, 0.75], [three + 0.5, "fall_body", 5.0, 0.85], [three + 0.6, "slide", 0.0, 0.8],
		[T.JAM * BEAT + 0.02, "break_metal", 6.0, 1.1], [T.JAM * BEAT + 0.04, "grind_start", 7.0, 0.7],
		[boom - 1.35, "slide", 4.0, 0.7], [boom - 1.3, "wallride", 2.0, 0.6], [boom - 0.95, "grind_start", 4.0, 0.6], [boom, "explosion", 7.0, 0.7], [boom + 0.02, "break_metal", 5.0, 0.6], [boom + 0.25, "explosion", 2.0, 0.55], [boom + 0.9, "break_metal", -4.0, 0.7],
		[(T.PLUNGE - 0.5) * BEAT, "board_clang", -8.0, 0.8], [T.PLUNGE * BEAT, "land_wood", 8.0, 0.8],
		[top, "ollie", 9.0, 0.8], [top + 0.25, "whoosh", 5.0, 0.6], [top + 0.95, "whoosh", 6.0, 0.5], [T.TURNS * BEAT + CAUGHT_AT, "board_wood", 6.0, 0.7],
		[HORNS - 0.2, "whoosh", 7.0, 0.6], [HORNS, "shield_clang", 7.0, 0.5], [HORNS + 0.005, "gauntlet_slam", 6.0, 0.6], [HORNS + 0.01, "explosion", 0.0, 0.6], [HORNS + 0.05, "break_metal", 6.0, 0.7], [HORNS + 0.6, "coin_hit", 0.0, 0.6], [HORNS + 0.85, "break_metal", 1.0, 0.5], [HORNS + 1.15, "coin_hit", -3.0, 0.8],
		[T.TITLE * BEAT, "gauntlet_slam", 8.0, 0.5],
	]
	bursts = [Studio.LOCK * BEAT, T.LAMPS * BEAT, one, three, boom, T.TURNS * BEAT + STRIKES, HORNS, T.TITLE * BEAT]


static func _merged(over: Dictionary, under: Dictionary) -> Dictionary:
	var out := under.duplicate()
	out.merge(over, true)
	return out


# ---------------------------------------------------------------- what is built for it

func _build() -> void:
	super()
	_grading.shader = GRADE
	_grade.material = _grading
	_night.color = Color.BLACK
	_studio = Studio.new()
	_studio.set("alone", false)
	_studio.set("calm", _calm)
	_studio.set("still", bool(G.settings.get("reduce_motion", false)))
	for c: Control in [_grade, _night, _studio]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_layer.add_child(c)
		c.visible = false
	_layer.move_child(titles, -1)
	titles.set("slam", 0.0 if G.settings.get("reduce_motion", false) else 0.8)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var dead := ShaderMaterial.new()
	dead.shader = BLACKOUT
	dead.render_priority = 100
	_dead.mesh = quad
	_dead.material_override = dead
	_dead.extra_cull_margin = 16000.0
	cam.add_child(_dead)
	_dead.position = Vector3(0, 0, -1)
	_build_water()
	_build_truck()
	_bloom.mesh = QuadMesh.new()
	_bloom.material_override = _halo(Color(1.0, 0.5, 0.16), 0.35)
	_bloom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bloom)
	_build_street_things()
	_build_sky_things()
	_saw_crest()
	for i in 3: # two bats and a rod of light; whoever holds one has his hands put on it
		var n := Node3D.new()
		add_child(n)
		var hot := StandardMaterial3D.new()
		hot.albedo_color = Color.BLACK
		hot.emission_enabled = true
		hot.emission = PINK
		hot.emission_energy_multiplier = 4.0
		_bar(n, Vector3(0, 0.22, 0), Vector3(0, -0.10, 0), 0.021, Gear._metal(Color("15161a"), 0.8))
		_bar(n, Vector3(0, -0.10, 0), Vector3(0, -0.42, 0), 0.026, Gear._metal(Color("aab0bc"), 0.32))
		_bar(n, Vector3(0, -0.42, 0), Vector3(0, -0.84, 0), ROD, hot if i == 2 else Gear._metal(Color("aab0bc"), 0.32))
		_clubs.append(n)
	for take: String in ["cruise", "ollie", "kickflip", "stand_loop"]: # he fights the other way round, chrome in front
		hero.get("visual").set("_side", 1.0)
		hero.get("visual").call("has_take", take)
	_clear_set()


func _build_water() -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 40
	ball.rings = 20
	var one := ShaderMaterial.new()
	one.shader = BEAD
	_bead.mesh = ball
	_bead.material_override = one
	add_child(_bead)
	var small := ball.duplicate() as SphereMesh
	small.radial_segments = 12
	small.rings = 6
	for mi: MultiMeshInstance3D in [_crown, _hung]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = small
		mm.instance_count = 64 if mi == _crown else 1500
		mi.multimesh = mm
		mi.material_override = one
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mi.custom_aabb = AABB(Vector3(-12, -3, -12), Vector3(24, 12, 24))
		add_child(mi)
	for i in 2:
		var glass := MeshInstance3D.new()
		glass.mesh = QuadMesh.new()
		var m := ShaderMaterial.new()
		m.shader = preload("res://intro/iris.gdshader")
		glass.material_override = m
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(glass)
		_irises.append(glass)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 1500:
		var at := Vector3(rng.randf_range(-7.0, 9.0), rng.randf_range(0.0, 4.2), rng.randf_range(-4.5, 5.5))
		var s := rng.randf_range(0.006, 0.015)
		_hung.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s * rng.randf_range(1.0, 2.4), s)), at))


## Theirs: the game's van with more iron and more lamps on it.
func _build_truck() -> void:
	add_child(_truck)
	_body = Node3D.new()
	_truck.add_child(_body)
	_body.add_child(Car._model("car_van"))
	_body.scale = Vector3.ONE * 1.12
	var iron := Gear._metal(Color("2a2c33"), 0.45)
	_heads_mat.albedo_color = Color.BLACK
	_heads_mat.emission_enabled = true
	_heads_mat.emission = Color(1.0, 0.86, 0.66)
	Plain.tidy(_heads_mat)
	for y: float in [0.55, 0.95, 1.35]:
		_bar(_body, Vector3(-1.05, y, -3.05), Vector3(1.05, y, -3.05), 0.05, iron)
	for x: float in [-0.75, 0.0, 0.75]:
		_bar(_body, Vector3(x, 0.35, -3.05), Vector3(x, 1.5, -3.0), 0.045, iron)
	for s: float in [-1.0, 1.0]: # tusks
		_bar(_body, Vector3(s * 0.95, 0.75, -3.0), Vector3(s * 0.75, 1.05, -3.65), 0.075, Gear._metal(Color("d9cdb4"), 0.5))
	var lamps: Array[Vector3] = [Vector3(-0.78, 0.8, -2.98), Vector3(0.78, 0.8, -2.98), Vector3(-0.8, 2.72, -1.4), Vector3(-0.28, 2.76, -1.4), Vector3(0.28, 2.76, -1.4), Vector3(0.8, 2.72, -1.4)]
	for i in lamps.size():
		var disc := CylinderMesh.new()
		disc.top_radius = 0.17 if i < 2 else 0.12
		disc.bottom_radius = disc.top_radius
		disc.height = 0.08
		var mi := MeshInstance3D.new()
		mi.mesh = disc
		mi.material_override = _heads_mat
		mi.position = lamps[i]
		mi.rotation.x = PI * 0.5
		_body.add_child(mi)
		var halo := MeshInstance3D.new()
		halo.mesh = QuadMesh.new()
		halo.material_override = _halo(Color(1.0, 0.82, 0.6), 1.0)
		halo.position = lamps[i] + Vector3(0, 0, -0.25)
		halo.scale = Vector3.ONE * (4.6 if i < 2 else 3.0)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(halo)
		_heads.append(halo)
	_throw.light_color = Color(1.0, 0.86, 0.66)
	_throw.spot_range = 46.0
	_throw.spot_angle = 30.0
	_throw.spot_attenuation = 0.7
	_throw.light_volumetric_fog_energy = 0.22
	_throw.shadow_enabled = true
	_throw.position = Vector3(0, 1.2, -3.3)
	_throw.rotation.x = deg_to_rad(-3.0)
	_truck.add_child(_throw)


static func _halo(color: Color, streak: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = HALO
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("streak", streak)
	m.set_shader_parameter("fade", 0.0)
	return m


func _bar(to: Node3D, a: Vector3, b: Vector3, thick: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _pipe(PackedVector3Array([a, b]), thick, false)
	mi.material_override = mat
	to.add_child(mi)
	return mi


func _box(to: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = b
	mi.material_override = mat
	mi.position = at
	to.add_child(mi)
	return mi


func _build_street_things() -> void:
	# a trailer across the road, with room under it for one who can fold up
	add_child(_trailer)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("4a1712")
	paint.roughness = 0.5
	paint.metallic = 0.3
	Plain.tidy(paint)
	var iron := Gear._metal(Color("2a2c33"), 0.5)
	_box(_trailer, Vector3(2.5, 2.5, 13.0), Vector3(0, 2.75, 0), paint)
	_box(_trailer, Vector3(2.3, 0.22, 13.2), Vector3(0, 1.36, 0), iron)
	for z in 12:
		_box(_trailer, Vector3(2.56, 2.3, 0.07), Vector3(0, 2.75, -6.0 + 1.09 * z), iron)
	for s: float in [-1.0, 1.0]:
		for z: float in [4.6, 5.8]:
			var tyre := CylinderMesh.new()
			tyre.top_radius = 0.56
			tyre.bottom_radius = 0.56
			tyre.height = 0.34
			var mi := MeshInstance3D.new()
			mi.mesh = tyre
			mi.material_override = Gear._metal(Color("0c0d10"), 0.9)
			mi.rotation.z = PI * 0.5
			mi.position = Vector3(s * 0.95, 0.56 - HIGH, z)
			_trailer.add_child(mi)
		_box(_trailer, Vector3(0.12, 1.25 + HIGH, 0.12), Vector3(s * 0.8, 0.62 - HIGH * 0.5, -5.2), iron)
		_box(_trailer, Vector3(0.04, 0.07, 12.8), Vector3(s * 1.17, 1.24, 0), VFX._shader("neon", {"color": AMBER, "energy": 2.2}))
	add_child(_space)
	var paint_ := VFX._shader("neon", {"color": CYAN, "energy": 1.5})
	for row: Array in [[Vector3(0, 0, -1.7), Vector3(6.0, 0.012, 0.10), 0], [Vector3(0, 0, 1.7), Vector3(6.0, 0.012, 0.10), 0], [Vector3(-3.0, 0, 0), Vector3(0.10, 0.012, 3.5), 0]]:
		_box(_space, row[1], row[0] + Vector3(2.0, 0.008, 0), paint_)
	for row: Array in [["RESERVED", 0.34, -0.1], ["SHOEMONEY", 0.40, -0.52]]:
		var t := TextMesh.new()
		t.font = Kit.WORDMARK
		t.text = row[0]
		t.font_size = 64
		t.pixel_size = float(row[1]) / 64.0
		t.depth = 0.012
		var on := MeshInstance3D.new()
		on.mesh = t
		on.material_override = paint_
		on.transform = Transform3D(Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP), Vector3(float(row[2]), 0.012, 0))
		_space.add_child(on)
	_space.position = Vector3(SPOT, 0, ROAD)
	# what the truck ends in
	add_child(_drums)
	for i in 7:
		var c := CylinderMesh.new()
		c.top_radius = 0.3
		c.bottom_radius = 0.3
		c.height = 0.9
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.material_override = Gear._metal(Color("8a2a1c"), 0.5)
		mi.position = Vector3(0.68 * (i % 3) + 0.3 * float(i / 3 % 2), 0.45 + 0.9 * float(i / 6), 0.62 * float(i / 3 % 2))
		_drums.add_child(mi)
	_kerb.mesh = _pipe(PackedVector3Array([Vector3(-54, KERB_Y, KERB), Vector3(-92, KERB_Y, KERB)]), 0.045, false)
	_kerb.material_override = VFX._shader("neon", {"color": RED, "energy": 2.2})
	add_child(_kerb)
	for x in 10:
		_bar(_kerb, Vector3(-55 - 4.0 * x, 0, KERB), Vector3(-55 - 4.0 * x, KERB_Y, KERB), 0.035, iron)
	var stripe := VFX._shader("neon", {"color": AMBER, "energy": 2.6})
	for i in 14:
		var n := Node3D.new()
		add_child(n)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.03
		cone.bottom_radius = 0.17 if i % 3 else 0.11
		cone.height = 0.72 if i % 3 else 1.15
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = Gear._metal(Color("7a2f12"), 0.6)
		mi.position.y = cone.height * 0.5
		n.add_child(mi)
		for y: float in [0.45, 0.7]:
			var ring := CylinderMesh.new()
			ring.top_radius = lerpf(cone.bottom_radius, cone.top_radius, y) + 0.008
			ring.bottom_radius = ring.top_radius + 0.008
			ring.height = 0.07
			var band := MeshInstance3D.new()
			band.mesh = ring
			band.material_override = stripe
			band.position.y = cone.height * y
			n.add_child(band)
		_posts.append(n)
	# signs that will be his
	var names: PackedStringArray = ["DINER", "TACOS", "PAWN", "OPEN", "ROSA'S", "BAIL", "MOTEL", "KARAOKE", "LUCKY'S", "SKATES", "NOODLES", "BOOTS", "RECORDS", "BARBER", "GUITARS", "BINGO"]
	var tones: Array[Color] = [CYAN, PINK, Color("35ff9a"), Color("9a6bff")]
	var back := Gear._metal(Color("14161c"), 0.6)
	var gold := StandardMaterial3D.new()
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold.albedo_color = Color(1.7, 0.95, 0.22)
	for i in 16:
		var n := Node3D.new()
		add_child(n)
		n.position = Vector3(34.0 - 6.5 * float(i / 2), 4.4 + 0.5 * float(i % 3), ROAD + (7.7 if i % 2 == 0 else -7.7))
		_box(n, Vector3(0.22, 1.5, 3.6), Vector3.ZERO, back)
		var t := TextMesh.new()
		t.font = Kit.WORDMARK
		t.text = names[i]
		t.font_size = 64
		t.pixel_size = minf(0.0135, 3.1 / (64.0 * 0.72 * names[i].length()))
		t.depth = 0.05
		var word := MeshInstance3D.new()
		word.mesh = t
		word.material_override = VFX._shader("neon", {"color": tones[i % 4], "energy": 2.6})
		word.position = Vector3(0.14, 0, 0)
		word.rotation.y = PI * 0.5
		n.add_child(word)
		var v := MeshInstance3D.new()
		v.mesh = _pipe(PackedVector3Array([Vector3(-0.14, 0.62, -0.62), Vector3(-0.14, -0.58, 0.0), Vector3(-0.14, 0.62, 0.62)]), 0.07, false)
		v.material_override = gold
		n.add_child(v)
		_signs.append(n)


## The V on his throne in two halves, ready to come apart; until then the throne shows its own.
func _saw_crest() -> void:
	_real = voss.find_child("crest", true, false) as MeshInstance3D
	if _real == null: # no throne in this build: two bars will do
		var made := ArrayMesh.new()
		for side: float in [-1.0, 1.0]:
			made = _pipe(PackedVector3Array([Vector3(0, 0, 0), Vector3(side * 0.7, 1.2, 0)]), 0.08, false) if side < 0.0 else made
		_real = MeshInstance3D.new()
		_real.mesh = made
		_real.position = Vector3(0, 3.34, 1.25)
		voss.add_child(_real)
	_real.get_parent().add_child(_crest)
	_crest.transform = _real.transform
	var best := -INF
	for half in 2:
		var side := -1.0 if half == 0 else 1.0
		var mid := Vector3(side * 0.42, 0.55, 0.0) # each turns about its own middle once it is loose
		var arm := Node3D.new()
		_crest.add_child(arm)
		arm.position = mid
		_arms_v.append(arm)
		var mesh := ArrayMesh.new()
		for i in _real.mesh.get_surface_count():
			var tool := MeshDataTool.new()
			var flat := SurfaceTool.new()
			flat.create_from(_real.mesh, i)
			tool.create_from_surface(flat.commit(), 0)
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var any := false
			for f in tool.get_face_count():
				var at: Array[Vector3] = []
				for k in 3:
					at.append(tool.get_vertex(tool.get_face_vertex(f, k)))
				var c := (at[0] + at[1] + at[2]) / 3.0
				if c.x * side < 0.0:
					continue
				any = true
				for k in 3:
					var v := tool.get_face_vertex(f, k)
					st.set_normal(tool.get_vertex_normal(v))
					st.set_uv(tool.get_vertex_uv(v))
					st.add_vertex(at[k] - mid)
				# the face his knuckles find: high on the side he comes from, turned to him and to us
				var out := (tool.get_vertex_normal(tool.get_face_vertex(f, 0)) + tool.get_vertex_normal(tool.get_face_vertex(f, 1)) + tool.get_vertex_normal(tool.get_face_vertex(f, 2))).normalized()
				var how := out.dot(Vector3(-0.75, 0.45, -0.5).normalized()) + 0.4 * c.y
				if half == 0 and c.y > 0.70 and c.y < 1.12 and how > best:
					best = how
					_face = Transform3D(Basis.IDENTITY, c)
					_face_out = out
			if any:
				st.commit(mesh)
				mesh.surface_set_material(mesh.get_surface_count() - 1, _real.get_active_material(i))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		arm.add_child(mi)
	_crest.visible = false


var _real: MeshInstance3D
var _face := Transform3D.IDENTITY ## where on the crest his fist lands
var _face_out := Vector3.UP


func _build_sky_things() -> void:
	var body := BoxMesh.new()
	body.size = Vector3(2.2, 0.32, 1.5)
	body.material = Gear._metal(Color("1a1c22"), 0.5)
	var eye := BoxMesh.new()
	eye.size = Vector3(1.5, 0.05, 0.12)
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(4.0, 0.45, 0.25)
	eye.material = red
	for row: Array in [[_fleet, body], [_fleet_eyes, eye]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = row[1]
		mm.instance_count = 26 * 34
		(row[0] as MultiMeshInstance3D).multimesh = mm
		(row[0] as MultiMeshInstance3D).physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		(row[0] as MultiMeshInstance3D).custom_aabb = AABB(Vector3(-200, 0, -200), Vector3(400, 120, 400))
		add_child(row[0])
	for i in 3:
		var n := Node3D.new()
		add_child(n)
		var path := "res://assets/models/cars/drone.glb"
		if ResourceLoader.exists(path):
			n.add_child((load(path) as PackedScene).instantiate())
		else:
			_box(n, Vector3(1.4, 0.4, 1.0), Vector3.ZERO, body.material)
		_box(n, Vector3(0.5, 0.07, 0.07), Vector3(0, -0.02, -0.75), red)
		_hounds.append(n)
		if i < 2:
			var l := SpotLight3D.new()
			l.light_color = Color(0.85, 0.92, 1.0)
			l.light_energy = 9.0
			l.spot_range = 16.0
			l.spot_angle = 13.0
			l.light_volumetric_fog_energy = 5.0
			l.rotation.x = deg_to_rad(-64.0)
			n.add_child(l)
			_beams2.append(l)


## The set is empty.
func _clear_set() -> void:
	for n: Node3D in [_dead, _bead, _crown, _hung, _truck, _trailer, _drums, _kerb, _fleet, _fleet_eyes, _bloom, _space]:
		n.visible = false
	for n in _signs + _hounds + _posts + _clubs:
		n.visible = false
	_thrown.clear()
	if _hose:
		_hose.visible = false
	voss.transform.basis = voss.transform.basis.orthonormalized()
	for i in _arms_v.size():
		_arms_v[i].transform = Transform3D(Basis.IDENTITY, Vector3([-0.42, 0.42][i], 0.55, 0))
	_crest.visible = false
	if _real:
		_real.visible = true
	for n in _irises:
		n.visible = false


func _cut(n: int) -> void:
	if _studio == null:
		return
	_clear_set()
	var name_: String = SHOTS[n][1]
	_studio.visible = name_ == "studio_"
	_night.visible = name_ in ["gone", "nothing", "black"]
	_grade.visible = LIGHTS.has(name_)
	if LIGHTS.has(name_):
		var row: Array = LIGHTS[name_]
		for i in 5:
			var v: Variant = row[i]
			if v is Color:
				v = Vector3(v.r, v.g, v.b)
			_grading.set_shader_parameter(["drain", "tint", "only", "hard", "edge"][i], v)
	_see_world(name_ != "studio_")
	if hero and hero.get("visual"):
		Body.pose_hands((hero.get("visual").get("hero") as Humanoid).skeleton, 0.3, 0.3)
	super(n)
	titles.set("bars", 0.0 if name_ in ["studio_", "title"] else 1.0)
	var look := _look()
	if look:
		look.call("set_speed", {"plunge": 1.0, "hurl": 0.8, "hunt": 0.7, "loose": 0.55, "beside": 0.75, "spin": 0.5}.get(name_, 0.0) * (0.3 if G.settings.get("reduce_motion", false) else 1.0))
		var rain: Node = look.get("rain")
		if rain and rain.has_method("freeze"):
			rain.call("freeze", 0.0)
	if name_ == "title" or name_ == "studio_":
		if look and look.has_method("cine_end") and name_ == "studio_":
			look.call("cine_end")


## While the logo has the screen, nobody has to draw the city.
func _see_world(on: bool) -> void:
	var v := get_viewport()
	if v:
		v.disable_3d = not on


func _end(whole: bool) -> void:
	_leave_no_trace()
	super(whole)


func _exit_tree() -> void:
	_leave_no_trace()
	super()


func _leave_no_trace() -> void:
	if not playing:
		return
	_see_world(true)
	var look := _look()
	if look:
		look.call("set_speed", 0.0)
	for c: Control in [_grade, _night, _studio]:
		if is_instance_valid(c):
			c.visible = false


func _skyline(_t_: float) -> void: # where the lens stands while everybody passes it, behind the logo
	_shoot(Vector3(30, 66, 8), Vector3(140, 34, -138), 50.0, 0.0)


func _parade(t: float) -> void:
	super(t)
	var on := _shown
	if _studio:
		_studio.visible = on
		_studio.modulate.a = 0.004 if on else 1.0 # drawn, and not seen
		if on:
			_studio.call("pose", 4.0 + 0.2 * randf())
		_night.visible = true # nobody sees any of it
	var here := cam.global_transform * Vector3(0, -1.0, -14.0)
	for n: Node3D in [_bead, _crown, _hung, _truck, _trailer, _drums, _kerb, _fleet, _fleet_eyes, _dead, _bloom, _space]:
		n.visible = on
	for n in _irises:
		n.visible = on
		n.global_position = here
	for n in _clubs:
		n.visible = on
		n.global_position = here
	for n in _signs + _hounds + _posts:
		n.visible = on and (n == _signs[0] or n in _hounds or n == _posts[0])
	if on:
		for n: Node3D in [_bead, _crown, _hung, _truck, _trailer, _drums, _hounds[0], _signs[0]]:
			n.global_position = here
		_signs[0].position.y += 0.0
	else:
		_signs[0].position = Vector3(34.0, 4.4, ROAD + 7.7)
		_clear_set()


func _ambience() -> void:
	super()
	var name_: String = SHOTS[shot][1]
	Sfx.set_loop("rain", {"studio_": 0.10, "bead_": 0.05, "palm": 0.05, "eyes": 0.12, "out_": 0.25, "still": 0.0, "clack": 0.0, "gone": 0.0, "black": 0.0, "crush": 0.1, "spin": 0.0, "flip": 0.0, "knows": 0.0, "impact": 0.0, "nothing": 0.0, "title": 0.16}.get(name_, 0.22))
	Sfx.set_loop("city", {"out_": 0.2, "signs_": 0.2, "title": 0.16}.get(name_, 0.0))


# ---------------------------------------------------------------- the logo, and a heart

func _enter_studio_() -> void:
	pass


func _studio_(t: float, _dt: float) -> void:
	_studio.call("pose", t)


# ---------------------------------------------------------------- a cold open

const THROWS := 2.0 ## x where the lens lies on the road
const PASSES := 0.80 ## seconds into it that he goes over it


func _enter_hurl() -> void:
	_start_ride(THROWS + SPEED * PASSES, "tre_flip", TRICKS.tre_flip[1] - 0.5 * BEAT, 0.20)
	_lamp(0, Vector3(THROWS + 4.0, 1.4, ROAD + 1.6), Color(0.85, 0.93, 1.0), 1.6, 8.0)
	_lamp(1, Vector3(THROWS + 1.5, 0.3, ROAD - 1.4), Color(0.10, 0.72, 1.0), 1.4, 6.0)


## The lens lies on the road. He goes over it with the board turning, and the truck does not go over it.
func _hurl(t: float, dt: float) -> void:
	var hop := 1.2 * _do(t, 0.5 * BEAT, 0.9, "tre_flip", 0.20, 0.9)
	var x := THROWS + SPEED * (PASSES - t)
	var at := _roll_west(x, ROAD, hop, dt)
	hero.call("pose", dt)
	_park_truck(x + 9.0, ROAD - 0.25 + 0.2 * sin(t * 3.0), 1.0, 0.03 * sin(t * 7.0), 0.03 * sin(t * 9.0))
	var u := t / _long()
	_shoot(Vector3(THROWS, 0.10, ROAD + 0.30), Vector3(THROWS + 6.0, lerpf(0.80, 1.9, smoothstep(0.2, 0.62, u)), ROAD), lerpf(30.0, 68.0, smoothstep(0.0, 0.55, u)), 1.2 + 3.5 * u * u * u)
	_glow(1.0)
	_trail(true)
	_loop("engine", 1.8, 0.9 + 0.4 * u)
	_loop("roll_asphalt", 1.3 * float(hop <= 0.0), 1.1)


func _enter_strike() -> void:
	_come_at(MEET + 4.2 * BLOW, "cruise", 1.0)
	Moves.fight(_stand_ready(4, Vector3(MEET - 1.32, 0.0, ROAD + 0.34)), "bat_over", _long())


## Iron comes down on him, over her shoulder, and in the frame it arrives the film is gone.
func _strike(t: float, dt: float) -> void:
	_parry(t + BLOW + 0.02 - _long(), dt)
	var u := t / _long()
	_lamps[0].global_position = Vector3(MEET - 1.4, 1.9, ROAD - 1.3)
	_shoot(Vector3(MEET - 1.75, lerpf(0.95, 1.28, u), ROAD - 1.45), Vector3(MEET + lerpf(2.2, -0.38, smoothstep(0.1, 0.9, u)), lerpf(1.1, 1.52, u), ROAD + 0.05), lerpf(46.0, 35.0, u), 1.0 + 1.6 * u)


func _enter_black() -> void:
	_night.color.a = 1.0


func _black(_t_: float, _dt: float) -> void:
	pass


# ---------------------------------------------------------------- one drop

func _enter_bead_() -> void:
	_bead.visible = true


const FALLS := 3.32 ## metres it comes down in the picture


func _palm_at() -> Vector3:
	return HERE + Vector3(-0.42, 1.22, 0.16)


## One drop, and the lens falls with it. The city stands on its head in it.
func _bead_(t: float, _dt: float) -> void:
	var u := t / _long()
	var y := _palm_at().y + 0.4 + FALLS * 1.5 * (1.0 - u)
	var at := Vector3(_palm_at().x, y, _palm_at().z)
	_drop_at(at, 0.0085, t)
	var near := lerpf(0.21, 0.125, smoothstep(0.0, 1.0, u))
	_shoot(at + Vector3(-near, 0.002 - 0.014 * u, 0.01 * sin(t * 0.7)), at + Vector3(0, lerpf(0.004, 0.006, u), lerpf(0.030, 0.004, u)), 30.0, 0.06)
	_night.visible = t < 0.6
	_night.color.a = 1.0 - smoothstep(0.0, 0.5, t)
	_loop("wind", 0.12 * u, 0.4)


func _drop_at(at: Vector3, size: float, t: float) -> void:
	var wob := 0.07 * sin(t * 7.0)
	_bead.global_transform = Transform3D(Basis.from_scale(Vector3(0.80 - wob, 1.32 + wob, 0.80 - wob) * size), at)
	(_bead.material_override as ShaderMaterial).set_shader_parameter("shake", 0.035)
	(_bead.material_override as ShaderMaterial).set_shader_parameter("at_time", t)


func _stand_here(west: bool = true) -> void:
	hero.visible = true
	hero.call("place", HERE + Vector3(0, 0.012, 0), Vector3.LEFT if west else Vector3.RIGHT, Vector3.UP)
	hero.set("switch_stance", true)
	hero.call("act", "stand_loop", 2.0, 0.05)


func _enter_palm() -> void:
	_ground = 0.0
	_stand_here()
	var v: Object = hero.get("visual")
	v.set("hold_out", 1.0)
	v.set("hand_at", HERE + Vector3(-0.16, 1.30, 0.44))
	v.set("hand_way", Vector3(-0.35, 0.05, 1.0))
	v.set("hand_palm", Vector3(-0.15, 1.0, 0.0))
	hero.call("settle", 1.0)
	_lamp(0, _bone(v.get("hero"), "hand.L") + Vector3(0.3, 0.5, 0.5), Color(0.75, 0.9, 1.0), 0.2, 2.0)


## Into his hand, the one that is not flesh.
func _palm(t: float, dt: float) -> void:
	hero.call("act", "stand_loop", 2.0 + 0.3 * t, 0.05)
	hero.call("pose", dt * 0.3)
	Body.pose_hands((hero.get("visual").get("hero") as Humanoid).skeleton, 0.4, 0.3) # a little cupped round the drop
	var hand := _bone(hero.get("visual").get("hero"), "hand.L")
	var hit := 0.5 * BEAT
	var top := hand + Vector3(-0.035, 0.0, 0.105)
	_bead.visible = t < hit
	_drop_at(top + Vector3(0, 0.012 + 0.15 * (1.0 - t / hit), 0), 0.011, t)
	var since := (t - hit) * 0.13 # an eighth of the speed of life
	_crown.visible = since >= 0.0
	_crown.global_transform = Transform3D(Basis.IDENTITY, top)
	if since >= 0.0:
		for i in 64:
			var a := TAU * float(i) / 64.0 + 0.7 * sin(i * 12.9898)
			var out_ := 0.10 + 0.26 * absf(sin(i * 78.233))
			var up := 0.25 + 0.55 * absf(cos(i * 37.719))
			var at := Vector3(cos(a) * out_ * 0.75, 0, sin(a) * out_ * 0.75) * since + Vector3.UP * (up * since - 1.6 * since * since)
			var s := 0.0040 * (0.4 + absf(sin(i * 4.1))) * (1.0 - smoothstep(0.12, 0.35, since))
			_crown.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(s, 0.00001)), at))
	var u := t / _long()
	# down into the palm: from the side and low, the gaps of the steel fingers read as loose pieces
	_shoot(hand + Vector3(-0.34, 0.33, 0.38).lerp(Vector3(-0.27, 0.33, 0.45), u), hand + Vector3(-0.03, 0.06, 0.07), 30.0, 0.08)
	_lamps[0].light_energy = 0.18 + 0.35 * exp(-maxf(0.0, t - hit) * 3.0) * float(t >= hit)


func _enter_eyes() -> void:
	_stand_here()
	hero.call("settle", 0.8)
	_lamp(1, HERE + Vector3(-0.7, 1.75, 0.55), CYAN, 0.0, 1.6)


## He breathes out. Then they are open.
func _eyes(t: float, dt: float) -> void:
	hero.call("act", "stand_loop", 3.0 + 0.6 * t, 0.05 + 0.01 * sin(t * 2.4))
	var open := smoothstep(BEAT - 0.03, BEAT + 0.12, t)
	hero.call("face", Vector2(0.0, 0.0), 1.0 - 1.12 * open, -0.35, -0.15)
	hero.call("pose", dt * 0.6)
	var man: Humanoid = hero.get("visual").get("hero")
	var head := _bone(man, "head")
	var way := (man.skeleton.global_transform * man.skeleton.get_bone_global_pose(man.skeleton.find_bone("head"))).basis.orthonormalized()
	var front := -way.z if absf(way.z.y) < 0.7 else -way.y
	front.y = 0.0
	front = front.normalized()
	if front.dot(Vector3(-0.6, 0, 0.8)) < 0.0:
		front = -front
	var side := front.cross(Vector3.UP)
	var u := t / _long()
	_lamps[1].global_position = head + front * 0.55 + side * 0.32 + Vector3(0, 0.12, 0)
	_lamps[1].light_energy = 0.7 * open + 0.25 * open * sin(t * 5.0)
	var balls := _eyes_of(man)
	var mid := (balls[0] + balls[1]) * 0.5
	for i in 2:
		var ball := balls[i]
		_irises[i].visible = open > 0.5
		_irises[i].global_transform = Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)).scaled(Vector3.ONE * 0.0132), ball)
		var m := _irises[i].material_override as ShaderMaterial
		for c: Array in [["one", CYAN], ["two", Color(1.0, 0.24, 0.52)], ["three", GOLD]]:
			m.set_shader_parameter(c[0], c[1])
		m.set_shader_parameter("lit", open)
		m.set_shader_parameter("run", t * 2.2)
	for q in _irises: q.visible = false # with his new face the drawn glints sit above the lids
	_shoot(mid + front * lerpf(0.72, 0.62, u) + side * 0.05 - Vector3(0, 0.002, 0), mid, 7.2, 0.05)
	_loop("wind", 0.18, 0.6)


# ---------------------------------------------------------------- what he bought

func _enter_out_() -> void:
	_dead.visible = true


## The city, and block by block it is not. One tower burns.
func _out_(t: float, _dt: float) -> void:
	var u := t / _long()
	var m := _dead.material_override as ShaderMaterial
	var step := 0.5 * BEAT
	var steps := floorf(t / step) / (_long() / step) # a few on every half beat
	var k := t / step - floorf(t / step)
	m.set_shader_parameter("gone", clampf((steps + (1.0 / (_long() / step)) * smoothstep(0.0, 0.35, k)) * 1.12, 0.0, 1.0))
	m.set_shader_parameter("sky", 0.93 * smoothstep(0.1, 0.9, u))
	m.set_shader_parameter("bolt", 0.0)
	m.set_shader_parameter("dim", 0.0)
	var e := _ease(u)
	_shoot(Vector3(8, 68, 20).lerp(Vector3(48, 46, -32), e), TOWER + Vector3(-12.0, -16.0, 8.0).lerp(Vector3(0, 4, 0), e), lerpf(52.0, 36.0, e), 0.1)
	_loop("wind", 0.35, 0.7)


func _enter_signs_() -> void:
	for n in _signs:
		n.visible = true
		n.rotation.y = 0.0
		n.position.x = n.position.x
	_lamp(0, Vector3(30, 3.0, ROAD), GOLD, 0.0, 16.0)


## Down a whole street, on the drum: they were somebody's, now they are his.
func _signs_(t: float, _dt: float) -> void:
	var step := 0.5 * BEAT
	for i in _signs.size():
		var since := t - step * (float(i / 2) * 0.75 + 0.5 * float(i % 2))
		var k := clampf(since / 0.16, 0.0, 1.0)
		_signs[i].rotation.y = PI * (1.0 - pow(1.0 - k, 2.0)) * (1.0 if i % 2 == 0 else -1.0)
	var u := t / _long()
	_lamps[0].light_energy = 3.0 * smoothstep(0.0, 1.0, u)
	_lamps[0].global_position.x = lerpf(30.0, -4.0, u)
	_shoot(Vector3(lerpf(50.0, 43.0, u), 1.1, ROAD + 0.8), Vector3(0.0, 4.6, ROAD), 38.0, 0.25)
	_loop("wind", 0.2)


func _enter_lid() -> void:
	_fleet.visible = true
	_fleet_eyes.visible = true
	_lamp(0, Vector3(6, 6, ROAD), RED, 0.0, 30.0)


## From the ground: two halves of a lid made of his drones, and the sky between them gets narrow.
func _lid(t: float, _dt: float) -> void:
	var u := t / _long()
	var open := 34.0 * pow(1.0 - clampf(u / 0.93, 0.0, 1.0), 1.6)
	var n := 0
	for i in 26:
		for j in 34:
			var side := -1.0 if j < 17 else 1.0
			var row := float(j % 17)
			var at := Vector3(-70.0 + 5.4 * i, 44.0 + 0.7 * sin(i * 1.7 + j) + 0.25 * sin(time * 2.0 + i * 3.1 + j), ROAD + 8.0 + side * (open + 2.2 + 3.6 * row))
			var b := Basis(Vector3.UP, PI * 0.5 * side)
			_fleet.multimesh.set_instance_transform(n, Transform3D(b, at))
			_fleet_eyes.multimesh.set_instance_transform(n, Transform3D(b, at + Vector3(0, -0.19, side * -0.3)))
			n += 1
	_lamps[0].light_energy = 2.5 * u
	_shoot(Vector3(-22.0, 0.5, ROAD + 9.0), Vector3(lerpf(-46.0, -42.0, u), 34.0, ROAD + 8.0), 68.0, 0.3 + 0.8 * u)
	_loop("drone_hum", 0.5 + 0.9 * u, 0.55 + 0.2 * u)


func _enter_half() -> void:
	_seat_voss(-90.0)
	voss.get("hands").set("rest_r", 1.0)
	voss.get("hands").set("face", 1.0)
	voss.get("hands").set("gaze", Vector2(6.0, 2.0))
	_settle_voss(1.0)
	voss.call("expect_head", JAW_HEAD)
	_lamp(0, voss.call("head") + Vector3(-0.55, 0.05, 1.0), Color(1.0, 0.80, 0.52), 3.0, 1.9)


## Half a face, one blow, and he lets us look at it.
func _half(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	var head: Vector3 = voss.call("head")
	var u := t / _long()
	voss.call("face", Vector2(-3.0, -2.0), _blink(t, 1.3), Vector2(-0.35, -0.35), -0.2)
	voss.call("open_jaw", 0.0)
	_lamps[0].global_position = head + Vector3(-0.10, 0.05, 1.0)
	_lamps[0].light_energy = 2.6 + 1.5 * exp(-t * 6.0)
	_shoot(head + Vector3(lerpf(-1.72, -1.55, u), -0.02, 0.06), head + Vector3(0, -0.015, 0.0), 19.0, 0.05 + 1.4 * exp(-t * 9.0))


## A step of one of them, westward.
func _march(i: int, pace: float, dt: float) -> void:
	var g := gang[i]
	g.global_position.x -= pace * dt
	g.locomotion(pace, dt)
	if dt > 0.0:
		g.advance(dt)


func _enter_fog() -> void:
	for i in gang.size():
		var g := gang[i]
		g.visible = true
		g.play_action("")
		if Moves.ready():
			Moves.stop(g, 0.0)
		g.rotation.y = PI * 0.5
		g.global_position = Vector3(YARD + [2.5, 1.7, 0.0, 4.4, 7.4][i], 0.0, ROAD + [-2.75, -1.55, 0.15, 1.75, 2.9][i])
		_necks[i].swing = 0.4
		_necks[i].yaw = [0.0, -34.0, 0.0, 30.0, 12.0][i]
		_necks[i].tilt = [6.0, 0.0, 0.0, -5.0, 9.0][i]
		_necks[i].pitch = [0.0, -4.0, -6.0, 0.0, 3.0][i]
		for k in 10 + [0, 9, 4, 13, 7][i]:
			g.locomotion(_steps(i), 1.0 / 15.0)
			g.advance(1.0 / 15.0)
	_bat.visible = true
	_park_truck(YARD + 15.0, ROAD + 0.4, 0.0)


func _park_truck(x: float, z: float, light: float, yaw: float = 0.0, roll: float = 0.0) -> void:
	_truck.visible = true
	_truck.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5 + yaw) * Basis(Vector3.BACK, roll), Vector3(x, 0.0, z))
	_heads_mat.emission_energy_multiplier = 5.0 * light
	_throw.light_energy = 7.0 * light
	for h in _heads:
		(h.material_override as ShaderMaterial).set_shader_parameter("fade", (0.3 if _calm else 0.8) * light)


## Shapes first, then boots, then the lamps behind them.
func _fog(t: float, dt: float) -> void:
	for i in gang.size():
		_march(i, _steps(i) * [1.04, 0.90, 0.92, 1.0, 1.12][i], dt)
	_drag_bat(t)
	# the cowboy says something to the big one and looks ahead again; the masked one keeps his eyes on us
	_necks[1].yaw = lerpf(-34.0, 6.0, smoothstep(1.4, 2.0, t))
	_necks[3].yaw = 30.0 * smoothstep(0.6, 1.1, t) * (1.0 - smoothstep(3.0, 3.5, t))
	_slap_palm(gang[0], t)
	_shoulder(gang[4])
	_park_truck(YARD + 15.0, ROAD + 0.4, 0.0)
	var u := t / _long()
	_shoot(Vector3(YARD - 8.3 + 0.8 * u, lerpf(0.42, 0.70, u), ROAD + lerpf(1.5, 0.7, u)), Vector3(YARD, lerpf(1.05, 1.62, u), ROAD + 0.05), lerpf(31.0, 29.0, u), 0.25)
	_loop("grind", 0.45, 0.8)
	_loop("engine", 0.35, 0.5)


const SPOT := 58.0 ## x of the parking space


func _enter_grill() -> void:
	_space.visible = true
	_park_truck(SPOT + 4.6, ROAD, 0.0)
	_lamp(0, Vector3(SPOT - 1.5, 1.6, ROAD + 1.0), CYAN, 0.5, 5.0)


## His parking space. It has his name on it, and that on top of it.
func _grill(t: float, _dt: float) -> void:
	var lit := smoothstep(0.0, 0.5 if _calm else 0.05, t - 0.5 * BEAT)
	var roll := 1.0 - pow(1.0 - clampf(t / 1.0, 0.0, 1.0), 2.0)
	_park_truck(SPOT + 5.2 - 1.3 * roll, ROAD, 0.55 * lit, 0.0, 0.012 * sin(t * 40.0) * lit)
	var u := t / _long()
	_shoot(Vector3(SPOT - lerpf(4.3, 3.9, u), lerpf(2.0, 1.7, u), ROAD + lerpf(1.2, 0.8, u)), Vector3(SPOT + 0.55, lerpf(-0.10, 0.12, u), ROAD), 50.0, 0.5)
	_loop("engine", 0.6 + 0.9 * lit, 0.55 + 0.15 * lit)


## She walks and lets the bat fall into her own palm, once every two beats.
func _slap_palm(g: Humanoid, t: float) -> void:
	var k := fposmod(t / BEAT + 1.0, 2.0) # 0: it lands
	var up := sin(PI * clampf(k / 1.75, 0.0, 1.0))
	var palm := _his(g, Vector3(0.36, 1.02, -0.20))
	var grip := _his(g, Vector3(0.26, 1.03 + 0.04 * up, 0.30))
	var way := (palm + Vector3(0, ROD + 0.02, 0) - grip).normalized()
	way = way.rotated((-g.global_basis.z).normalized(), -0.95 * up)
	_club(0, grip, way)
	Limbs.reach(g, "R", grip, _his(g, Vector3(-0.3, -1.0, 0.5), true))
	Limbs.reach(g, "L", palm - Vector3(0, 0.02, 0), _his(g, Vector3(-0.3, -1.0, -0.5), true))
	_note_grip("walk", g, "R", grip)


## He carries his over the shoulder.
func _shoulder(g: Humanoid) -> void:
	var grip := _his(g, Vector3(0.20, 1.13, 0.20))
	_club(1, grip, _his(g, Vector3(-0.62, 0.78, 0.12), true))
	Limbs.reach(g, "R", grip, _his(g, Vector3(-0.1, -1.0, 0.6), true))
	_note_grip("walk", g, "R", grip)


## The big one's hand at one end, the street at the other.
func _drag_bat(t: float) -> void:
	var man := gang[DRAGS]
	var hand := _bone(man, "hand.R")
	var floor_ := man.global_position.y + 0.035
	var high := maxf(0.05, hand.y - floor_)
	var long := maxf(1.02, high + 0.05)
	var back := man.global_basis.z.normalized()
	var aside := man.global_basis.x.normalized()
	var tip := Vector3(hand.x, floor_, hand.z) + back * (sqrt(long * long - high * high) + 0.02) + aside * (0.2 + 0.05 * sin(t * 5.0))
	_bat.global_position = (hand + tip) * 0.5
	_bat.look_at(tip, Vector3.UP)
	_bat.scale = Vector3(1.0, 1.0, long)
	_sparks.emitting = true
	_spray.emitting = true
	_sparks.global_position = tip
	_spray.global_position = tip


# ---------------------------------------------------------------- the first silence

func _enter_still() -> void:
	hero.visible = true
	hero.call("place", Vector3(WAIT, 0.012, ROAD), Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", true)
	hero.call("act", "stand_loop", 1.0, 0.05)
	hero.call("settle", 1.0)
	_hung.visible = true
	_hung.global_position = Vector3(WAIT, 0.0, ROAD)
	_park_truck(YARD + 6.0, ROAD - 1.0, 0.55)
	_lamp(0, Vector3(WAIT + 3.0, 2.2, ROAD + 1.4), Color(1.0, 0.95, 0.88), 1.6, 6.0)


## Every drop hangs where it was. Only we move.
func _still(t: float, _dt: float) -> void:
	hero.call("act", "stand_loop", 1.0 + 0.05 * t, 0.05)
	hero.call("pose", 0.0005)
	var u := _ease(t / _long())
	var a := lerpf(deg_to_rad(118.0), deg_to_rad(70.0), u)
	var far := lerpf(3.6, 1.75, u)
	_shoot(Vector3(WAIT, 0, ROAD) + Vector3(cos(a) * far, lerpf(0.75, 1.5, u), sin(a) * far), Vector3(WAIT, lerpf(1.05, 1.55, u), ROAD), lerpf(46.0, 34.0, u), 0.0)


func _enter_clack() -> void:
	_enter_still()
	_ground = 0.0


## The nose comes down.
func _clack(t: float, dt: float) -> void:
	var up := 24.0 * (1.0 - smoothstep(BEAT - 0.09, BEAT, t))
	var level := Vector3.LEFT
	var tail := Vector3(WAIT, 0.012, ROAD) - level * TRUCK
	var raised := level.rotated(Vector3.BACK, -deg_to_rad(up))
	hero.call("go", tail + raised * TRUCK, raised, Vector3.UP.rotated(Vector3.BACK, -deg_to_rad(up)), dt)
	hero.call("act", "stand_loop", 2.2 + t, 0.10 + 0.08 * float(up > 1.0))
	hero.call("pose", dt)
	var hit := exp(-(t - BEAT) * 12.0) * float(t >= BEAT)
	if t >= BEAT and _once("clack"):
		VFX._splash_crown(_fx(Vector3(WAIT - 0.32, 0.03, ROAD), 0.9), 60, 0.35, 2.4)
	var u := t / _long()
	_shoot(Vector3(WAIT - 0.95 + 0.12 * u, 0.13, ROAD + 0.95), Vector3(WAIT - 0.16, 0.19, ROAD), 42.0, 3.0 * hit)


func _enter_gone() -> void:
	_night.color.a = 1.0


func _gone(_t_: float, _dt: float) -> void:
	pass


# ---------------------------------------------------------------- the hunt

func _roll_west(x: float, z: float, up: float, dt: float, tilt: float = 0.0) -> Vector3:
	var at := Vector3(x, 0.012 + up, z)
	hero.call("go", at, Vector3.LEFT, Vector3.UP.rotated(Vector3.BACK, tilt), dt)
	return at


## Folded over the board like somebody who is hunted. `back` turns him round to see how near it is.
static func _low(lean: float, back: float = 0.0) -> Dictionary:
	return {1: Vector3(24.0 * lean, 14.0 * back, 0), 2: Vector3(16.0 * lean, 24.0 * back, 0), 3: Vector3(0, 28.0 * back, 0), 4: Vector3(-30.0 * lean, 46.0 * back, 0), 5: Vector3(0, 0, 22.0 * lean), 11: Vector3(0, 0, -20.0 * lean)}


## Down on the board, as before a jump, for as long as it takes.
func _tuck(t: float, lean: float, back: float = 0.0, soft: float = 0.10) -> void:
	hero.call("act", "ollie", OLLIE - 0.26 + 0.045 * sin(t * 5.0), soft, _low(lean, back))


## Cones and posts, each where the lens goes past it a hand away, on the side he is not on.
func _line_posts(times: Array, rows: Array, from: float) -> void:
	for i in _posts.size():
		_posts[i].visible = i < times.size()
		if i < times.size():
			var off: Vector3 = _through_keys(rows, times[i], 1)
			_posts[i].global_position = Vector3(from - SPEED * float(times[i]) + off.x, 0, ROAD + off.z + signf(off.z) * (0.42 + 0.16 * float(i % 3)))


func _start_ride(x: float, take: String, at: float, soft: float) -> void:
	hero.visible = true
	_ground = 0.0
	hero.call("place", Vector3(x, 0.012, ROAD), Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", true)
	hero.call("act", take, at, soft)
	hero.call("settle", 0.5)


## One of his captured tricks, off the ground at `start` and down `span` seconds later. Answers how high he is, 0..1.
func _do(t: float, start: float, span: float, id: String, soft: float = 0.10, lean: float = 0.0) -> float:
	var row: Array = TRICKS[id]
	var k := clampf((t - start) / span, 0.0, 1.0)
	var own: float = row[1] + (t - start) if t < start else (lerpf(row[1], row[2], k) if k < 1.0 else row[2] + t - start - span)
	if k > 0.0 and k < 1.0 and not _done.has("up_" + id):
		_done["up_" + id] = true
		hero.call("pop", 1.0)
	if k >= 1.0 and _done.has("up_" + id) and not _done.has("down_" + id):
		_done["down_" + id] = true
		hero.call("land", 6.0)
		VFX._splash_crown(_fx(hero.global_position + Vector3(0, 0.02, 0), 0.8), 26, 0.4, 2.0)
	hero.set("flip_kind", row[3] if k > 0.02 and k < 0.9 else "")
	hero.set("flip_t", clampf(k / 0.88, 0.0, 1.0))
	var past: float = own - row[2]
	hero.call("act", row[0], own, soft + 0.16 * smoothstep(0.0, 0.08, past) * (1.0 - smoothstep(0.12, 0.45, past)), _low(lean * (1.0 - smoothstep(0.0, 0.2, k))) if lean > 0.0 else {})
	return 4.0 * k * (1.0 - k)


func _enter_loose() -> void:
	_start_ride(WAIT, "kickflip", TRICKS.kickflip[1] - BEAT, 0.16)
	_lamp(0, Vector3(WAIT, 1, ROAD), Color(1.0, 0.9, 0.78), 0.9, 5.0)
	for i in 4:
		gang[i].visible = true
		gang[i].rotation.y = PI * 0.5
		gang[i].global_position = Vector3(YARD - 3.0 + 1.1 * i, 0.0, ROAD + [-4.2, 3.6, -5.2, 5.0][i])


## Down on the board already, and on the first strong beat it goes round with their lamps behind it; and once more.
func _loose(t: float, dt: float) -> void:
	var hop := 0.0
	if t < 2.45 * BEAT:
		hop = _do(t, BEAT, BEAT, "kickflip", 0.16, 0.7)
	else:
		hop = 0.75 * _do(t, 3.0 * BEAT, 0.75 * BEAT, "shove", 0.12, 0.5)
	hero.set("crouch", 0.6 * float(hop <= 0.0))
	var x := WAIT - 8.0 * t - 0.6 * t * t
	var at := _roll_west(x, ROAD, 0.68 * hop, dt)
	hero.call("pose", dt)
	for i in 4:
		_march(i, 3.6, dt)
	var gap := lerpf(16.0, GAP, smoothstep(0.0, 1.0, t / _long()))
	_park_truck(x + gap, ROAD - 0.7 + 0.3 * sin(t * 2.0), 1.0, 0.03 * sin(t * 5.0))
	var u := t / _long()
	var road := Vector3(x, 0, ROAD)
	_lamps[0].global_position = at + Vector3(-1.4, 1.2, 1.4)
	var hit := exp(-maxf(0.0, t - 2.0 * BEAT) * 9.0) * float(t >= 2.0 * BEAT)
	_shoot(road + Vector3(lerpf(-2.1, -1.55, u), 0.12, lerpf(0.75, 1.35, u)), road + Vector3(0.45, 0.72 + 0.42 * hop, -0.1), lerpf(60.0, 70.0, u), 1.4 + 2.4 * hit)
	_trail(true)
	_glow(1.0)
	_loop("engine", 1.4, 0.7 + 0.25 * u)
	_loop("roll_wet", 1.4 * float(hop <= 0.0), 1.0)
	_loop("roll_asphalt", 1.2 * float(hop <= 0.0), 1.0 + 0.2 * u)


const START := 34.0 ## x where the long shot begins
const SHOVE := 6.45 ## seconds into it that he leaves the manual
## The lens of the long shot: [seconds, where it is from him, what it looks at from him, lens]. Nobody cuts for seven seconds.
const LENS: Array = [
	[0.0, Vector3(3.1, 0.70, -0.6), Vector3(-1.0, 0.80, 0.0), 50.0], [1.0, Vector3(1.6, 0.40, 1.35), Vector3(-0.2, 0.80, 0.0), 60.0], [1.9, Vector3(-0.7, 0.13, 1.75), Vector3(0.3, 0.80, -0.1), 68.0], [2.7, Vector3(-0.2, 0.13, 1.8), Vector3(0.0, 0.85, 0.0), 68.0],
	[3.5, Vector3(1.45, 0.24, 0.8), Vector3(-2.6, 0.7, 0.0), 78.0], [4.4, Vector3(0.7, 0.18, -1.1), Vector3(0.3, 0.6, 0.0), 84.0], [5.1, Vector3(-1.35, 0.16, -1.15), Vector3(2.4, 1.0, 0.2), 78.0], [5.9, Vector3(-1.75, 0.12, -0.6), Vector3(1.6, 0.85, 0.0), 70.0], [6.6, Vector3(-1.75, 0.10, 0.55), Vector3(1.2, 0.85, 0.0), 68.0], [7.6, Vector3(-1.55, 0.14, 1.0), Vector3(1.0, 0.85, 0.0), 66.0]]


func _enter_hunt() -> void:
	_start_ride(START, "ollie", OLLIE - 0.26, 0.10)
	_trailer.visible = true
	_trailer.global_transform = Transform3D(Basis.IDENTITY, Vector3(START - SPEED * DUCK, HIGH, ROAD - 0.6))
	_lamp(0, Vector3(START, 1, ROAD), Color(1.0, 0.9, 0.78), 0.9, 5.0)
	for n in _hounds:
		n.visible = true
	_line_posts([1.0, 1.4, 1.75, 3.0, 3.35, 3.65, 5.35, 5.65, 5.95, 6.25, 7.0, 7.25], LENS, START)


## Everything between two keys, smooth through all of them.
static func _through_keys(rows: Array, t: float, col: int) -> Variant:
	var i := 0
	while i < rows.size() - 2 and t >= float(rows[i + 1][0]):
		i += 1
	var a: Array = rows[maxi(i - 1, 0)]
	var b: Array = rows[i]
	var c: Array = rows[i + 1]
	var d: Array = rows[mini(i + 2, rows.size() - 1)]
	var span := float(c[0]) - float(b[0])
	var k := clampf((t - float(b[0])) / span, 0.0, 1.0)
	if b[col] is Vector3:
		return (b[col] as Vector3).cubic_interpolate_in_time(c[col], a[col], d[col], k, span, float(a[0]) - float(b[0]) if i > 0 else -span, float(d[0]) - float(b[0]) if i + 2 < rows.size() else span * 2.0)
	return lerpf(b[col], c[col], smoothstep(0.0, 1.0, k))


## One shot, no cut: he shouts over his shoulder, a 360 flip, under the trailer, what comes through it, a manual before its
## bumper and a shove-it out.
func _hunt(t: float, dt: float) -> void:
	var x := START - SPEED * t
	var low := smoothstep(DUCK - 0.5, DUCK - 0.16, t) * (1.0 - smoothstep(DUCK + 0.2, DUCK + 0.6, t))
	var hop := 0.0
	hero.set("state", 0)
	if t < 1.35:
		_tuck(t, 0.4, smoothstep(0.15, 0.4, t) * (1.0 - smoothstep(1.0, 1.3, t)))
	elif t < 3.15:
		hop = 0.72 * _do(t, 2.0, BEAT, "tre_flip")
	elif t < 5.25:
		_tuck(t, 0.4 + 0.9 * low, 0.0, 0.10 + 0.30 * low)
	elif t < SHOVE - 0.12:
		hero.set("state", 3)
		hero.call("act", "manual_loop", fposmod(t, 1.2), 0.04)
	else:
		hop = 0.55 * _do(t, SHOVE, 0.5, "fs_shove", 0.06)
	hero.set("crouch", maxf(0.7, low) * float(t < 1.35 or t > 3.15 and t < 5.25))
	if hop > 0.0:
		hero.set("state", 1)
	var at := _roll_west(x, ROAD + 0.25 * sin(t * 1.1), hop, dt)
	hero.call("pose", dt)
	# the truck, and what it does to a trailer
	var crash := t - DUCK - GAP / SPEED
	var gap := GAP + 1.0 * smoothstep(0.0, 0.25, crash) * (1.0 - smoothstep(0.25, 1.2, crash)) - 3.6 * smoothstep(0.3, 2.1, crash) # it comes through it and it comes nearer
	_park_truck(x + gap, ROAD - 0.6 + 0.35 * sin(t * 1.7), 1.0, 0.05 * sin(t * 3.1), 0.05 * sin(crash * 14.0) * exp(-maxf(0.0, crash) * 3.0) * float(crash > 0.0))
	if crash >= 0.0:
		var go := 9.0 * (1.0 - exp(-crash * 1.6)) / 1.6
		_trailer.global_transform = Transform3D(Basis(Vector3.UP, 1.25 * (1.0 - exp(-crash * 2.2))) * Basis(Vector3.BACK, 0.35 * sin(minf(crash * 3.0, 2.6))), Vector3(START - SPEED * DUCK - go, HIGH + 0.25 * sin(minf(crash * 4.0, PI)), ROAD - 0.6 - 3.4 * (1.0 - exp(-crash * 1.8))))
		if _once("crash"):
			var n := _fx(Vector3(START - SPEED * DUCK - 0.5, 1.3, ROAD), 2.4)
			VFX._chips(n, 140, 1.5, Vector3(-0.9, 0.5, 0.0), 0.8, 13.0, 1.6, -1.2)
			VFX._quads(n, 40, 1.8, 0.24, 9.0, 80.0, VFX._debris_mesh())
			VFX._streaks(n, 60, 0.6, Color(1.0, 0.75, 0.4), 13.0, 160.0, 0.03, 0.5, 3.0)
			VFX._smoke(n, 12, 1.2, 4.0, 1.7, Color(0.2, 0.18, 0.17, 0.7), 1.0, 1.0)
	_fly_hounds(x, t)
	var road := Vector3(at.x, 0.012, at.z)
	var eye: Vector3 = _through_keys(LENS, t, 1)
	_lamps[0].global_position = road + eye * 0.7 + Vector3(0, 0.9, 0)
	var jolt := exp(-maxf(0.0, crash) * 5.0) * float(crash >= 0.0) + 0.5 * exp(-maxf(0.0, t - 2.0 - BEAT) * 9.0) * float(t >= 2.0 + BEAT)
	_shoot(road + eye, road + (_through_keys(LENS, t, 2) as Vector3) + Vector3(0, 0.6 * hop, 0), _through_keys(LENS, t, 3), 1.5 + 3.0 * jolt)
	_trail(true)
	_glow(1.0)
	_loop("engine", 1.2, 0.9 + 0.08 * sin(t * 2.0))
	_loop("roll_wet", 1.3 * float(hop <= 0.0), 1.1)
	_loop("roll_asphalt", 1.1 * float(hop <= 0.0), 1.15)
	_loop("wind", 0.6)
	_loop("drone_hum", 0.6, 1.1)


## They keep over him, and their light looks for him.
func _fly_hounds(x: float, t: float) -> void:
	for i in _hounds.size():
		var n := _hounds[i]
		n.visible = true
		n.global_position = Vector3(x + [3.6, 6.2, 9.5][i] + 0.8 * sin(t * 1.3 + i), [6.4, 7.6, 5.6][i] + 0.3 * sin(t * 2.0 + i), ROAD + [2.2, -2.6, 3.4][i] + 0.9 * sin(t * 0.9 + 2.0 * i))
		n.rotation = Vector3(-0.12, PI * 0.5 + 0.25 * sin(t * 1.7 + i), 0.1 * sin(t * 1.1 + i))


const OFF_RAIL := 2.5 * BEAT ## seconds into its shot that he flips off it


func _enter_beside() -> void:
	_kerb.visible = true
	hero.visible = true
	hero.call("place", Vector3(-57.0, KERB_Y + 0.6, KERB), Vector3.LEFT, Vector3.UP, 1)
	hero.set("switch_stance", true)
	hero.call("act", "fs_5050", TAKE_RAIL, 0.1)
	hero.call("settle", 0.4)
	_lamp(0, Vector3(-57, 1, KERB), AMBER, 1.2, 5.0)


## Along the kerb rail with the truck at his shoulder, and off it with a kickflip.
func _beside(t: float, dt: float) -> void:
	var off := clampf((t - OFF_RAIL) / 0.6, 0.0, 1.0)
	var on := t >= LOCK and off <= 0.0
	var early := maxf(0.0, LOCK - t) / LOCK
	var at := Vector3(-57.0 - (SPEED - 2.0) * t, KERB_Y + 0.075 + 0.6 * early * (2.0 - early), KERB)
	hero.set("grind_kind", "50-50" if on else "")
	var sway := sin((t - LOCK) * 7.0)
	if off > 0.0:
		var hop := _do(t, OFF_RAIL, 0.6, "kickflip", 0.08)
		hero.set("state", 1 if off < 1.0 else 0)
		at.y = lerpf(KERB_Y + 0.075, 0.012, off * off) + 0.42 * hop
		_sparks.emitting = false
		_spray.emitting = false
	elif on:
		hero.set("state", 2)
		hero.call("act", "fs_5050", 2.881 + 0.2 * (t - LOCK), 0.20 + 0.1 * exp(-(t - LOCK) * 5.0), {1: Vector3(18, 0, 5.0 * sway), 2: Vector3(12, 0, 0), 4: Vector3(-20, 0, 0), 5: Vector3(0, 0, 14.0 * sway), 11: Vector3(0, 0, 14.0 * sway)})
		_sparks.emitting = true
		_spray.emitting = true
		_loop("grind_neon", 1.3, 0.9)
		_loop("grind", 1.3, 0.9)
	else:
		hero.call("act", "fs_5050", lerpf(TAKE_RAIL, 2.881, t / LOCK), 0.1)
	hero.call("go", at, Vector3.LEFT, Vector3.UP, dt)
	hero.call("pose", dt)
	_sparks.global_position = at + Vector3(0.24, 0.0, 0)
	_spray.global_position = at + Vector3(-0.2, 0.0, 0)
	_rain_gold(0.7 if on else 0.0)
	_shower.emitting = on
	var lean := smoothstep(0.4, 1.15, t)
	var scrape := t - 1.2
	_park_truck(at.x + lerpf(4.6, 1.9, lean), KERB - lerpf(4.0, 2.05, lean) - 0.35 * smoothstep(0.0, 0.3, scrape), 1.0, -0.10 * lean + 0.14 * smoothstep(0.0, 0.3, scrape))
	if scrape >= 0.0 and _once("scrape"):
		VFX._chips(_fx(at + Vector3(0.6, 0.6, -0.9), 2.0), 110, 1.2, Vector3(0.7, 0.6, 0.6), 0.7, 11.0, 1.4, -0.9)
	_lamps[0].global_position = at + Vector3(0.2, 0.4, 1.2)
	_lamps[0].light_energy = 1.2 + 0.9 * _noise.get_noise_1d(t * 90.0)
	var u := smoothstep(0.0, 1.0, t / _long())
	var down := exp(-maxf(0.0, t - OFF_RAIL - 0.6) * 9.0) * float(off >= 1.0)
	var road := Vector3(at.x, 0, KERB)
	_shoot(road + Vector3(lerpf(-2.3, -1.0, u), lerpf(0.72, 0.22, u), lerpf(2.0, 1.9, u)), road + Vector3(0.45, lerpf(1.35, 1.0, u), -0.3), lerpf(64.0, 72.0, u), 1.4 + 2.2 * exp(-maxf(0.0, scrape) * 6.0) * float(scrape >= 0.0) + 2.2 * down)
	_loop("engine", 1.4, 1.05)
	_loop("wind", 0.6)


# ---------------------------------------------------------------- three of them

## Our seconds inside a shot whose world stands still for three frames when it lands.
static func _held(t: float) -> float:
	return t if t < BLOW else BLOW + maxf(0.0, t - BLOW - HOLD)


## A place (or, with `way`, a direction) as he has it: ahead of him, up, to his right.
static func _his(g: Humanoid, v: Vector3, way: bool = false) -> Vector3:
	var ahead := -g.global_basis.z.normalized()
	var out := ahead * v.x + Vector3.UP * v.y + ahead.cross(Vector3.UP) * v.z
	return out.normalized() if way else g.global_position + out


## Bat number `i`: the hand at `grip`, the end of it along `way`.
func _club(i: int, grip: Vector3, way: Vector3) -> void:
	var y := -way.normalized()
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.8 else Vector3.BACK).normalized()
	_clubs[i].visible = true
	_clubs[i].global_transform = Transform3D(Basis(x, y, x.cross(y)), grip)


## It has left his hands: thrown, turning, and then lying on the road.
func _fling(i: int, since: float, push: Vector3, axis: Vector3, turns: float) -> void:
	if not _thrown.has(i):
		_thrown[i] = _clubs[i].global_transform
	var from: Transform3D = _thrown[i]
	var mid := from * Vector3(0, -0.35, 0)
	var falls := (push.y + sqrt(push.y * push.y + 19.6 * maxf(0.01, mid.y - 0.04))) / 9.8
	var air := minf(since, falls)
	var slid := 1.0 - exp(-maxf(0.0, since - falls) * 4.0)
	var at := mid + Vector3(push.x, 0, push.z) * (air + 0.10 * slid) + Vector3(0, push.y * air - 4.9 * air * air, 0)
	at.y = maxf(at.y, 0.04)
	var b := Basis(axis.normalized(), TAU * turns * air) * from.basis
	if since > falls: # flat on the road
		var y := Vector3(b.y.x, 0, b.y.z).normalized() if Vector2(b.y.x, b.y.z).length() > 0.05 else Vector3.RIGHT
		var x := y.cross(Vector3.UP).normalized()
		b = b.slerp(Basis(x, y, x.cross(y)), 1.0 - exp(-(since - falls) * 22.0)).orthonormalized()
	_clubs[i].visible = true
	_clubs[i].global_transform = Transform3D(b, at - b * Vector3(0, -0.35, 0))


## Both his hands on it: the right at the grip, the left above it on the handle.
func _hands_on(g: Humanoid, grip: Vector3, way: Vector3, name_: String) -> void:
	var second := grip - way * 0.12
	Limbs.reach(g, "R", grip, _his(g, Vector3(-0.2, -1.0, 0.7), true))
	Limbs.reach(g, "L", second, _his(g, Vector3(-0.2, -1.0, -0.7), true))
	_note_grip(name_, g, "R", grip)
	_note_grip(name_, g, "L", second)


func _note_grip(name_: String, g: Humanoid, side: String, grip: Vector3) -> void:
	var off := Limbs.fist(g, side).distance_to(grip)
	measured["grip " + name_] = maxf(float(measured.get("grip " + name_, 0.0)), off)


## Where the bat is `s` seconds before or after the blow: rows of [seconds, grip, way], both as he has them.
func _swing_of(g: Humanoid, rows: Array, s: float) -> Array[Vector3]:
	var size := Limbs.at(g, "head").y / 1.60 if s < -1.3 or not _tall.has(g) else float(_tall[g])
	if not _tall.has(g):
		_tall[g] = size
	size = _tall[g]
	return [_his(g, (_through_keys(rows, clampf(s, rows[0][0], rows[-1][0]), 1) as Vector3) * size), _his(g, _through_keys(rows, clampf(s, rows[0][0], rows[-1][0]), 2), true)]


var _tall: Dictionary = {} ## how big they are, against the one the swings are written for


func _stand_ready(i: int, at: Vector3) -> Humanoid:
	var g := gang[i]
	g.visible = true
	g.play_action("")
	if Moves.ready():
		Moves.stop(g, 0.0)
	g.global_position = at
	g.rotation.y = -PI * 0.5 # toward where he comes from
	for n in _necks:
		n.swing = 0.0
		n.yaw = 0.0
		n.tilt = 0.0
		n.pitch = 0.0
	for k in 6:
		g.locomotion(0.0, 1.0 / 15.0)
		g.advance(1.0 / 15.0)
	return g


## He comes at them with the chrome in front, so that we have his face and what he does with it.
func _come_at(x: float, take: String, at: float) -> void:
	hero.visible = true
	_ground = 0.0
	hero.call("place", Vector3(x, 0.012, ROAD), Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", false)
	hero.call("act", take, at, 0.2)
	hero.call("settle", 0.6)
	_lamp(0, Vector3(MEET - 0.6, 2.1, ROAD - 2.2), Color(1.0, 0.92, 0.82), 2.0, 6.0)


func _man() -> Humanoid:
	return hero.get("visual").get("hero")


## Both fists up in front of him while he comes.
func _fists_up(man: Humanoid, at: Vector3, w: float, both: bool = true) -> void:
	Limbs.reach(man, "R", at + Vector3(0.02, 1.30, -0.16), Vector3(0.5, -1.0, -0.2), w)
	if both:
		Limbs.reach(man, "L", at + Vector3(-0.14, 1.36, 0.10), Vector3(0.2, -1.0, 0.3), w)
	Body.pose_hands(man.skeleton, 1.0, w)


## The hips go first, the shoulders after them, the arms last: `s` seconds before the blow, `side` the shoulder it starts from.
func _lead(g: Humanoid, s: float, side: float, much: float = 1.0) -> void:
	var coil := func(at: float) -> float: return smoothstep(-0.95, -0.38, at) * (1.0 - smoothstep(-0.26, -0.04, at)) * -26.0 + smoothstep(-0.26, -0.02, at) * (1.0 - smoothstep(0.05, 0.4, at)) * 20.0
	var axis := Vector3.UP
	Limbs.sink(g, 0.07 * smoothstep(-0.9, -0.3, s) * much)
	Limbs.turn(g, "hips", axis, side * float(coil.call(s + 0.10)) * 0.5 * much)
	Limbs.turn(g, "spine", axis, side * float(coil.call(s + 0.05)) * 0.6 * much)
	Limbs.turn(g, "chest", axis, side * float(coil.call(s)) * 0.8 * much)


## Nobody falls like a board: arms and head are late, swing past and come back, each in its own time.
func _slack(g: Humanoid, since: float, way: Vector3) -> void:
	if since <= 0.0:
		return
	var axis := Vector3.UP.cross(way).normalized()
	var fade := smoothstep(0.0, 0.10, since) * exp(-since * 1.7)
	for row: Array in [["upper_arm.L", 62.0, 6.1, 0.0], ["upper_arm.R", -54.0, 5.3, 0.6], ["forearm.L", 40.0, 7.7, 0.5], ["forearm.R", -46.0, 7.1, 1.1], ["neck", -16.0, 6.7, 0.3], ["head", -22.0, 6.2, 0.7], ["shin.L", 24.0, 5.7, 0.4], ["shin.R", 30.0, 6.4, 1.3]]:
		Limbs.turn(g, row[0], (axis + Vector3(0, 0.35 * signf(row[1]), 0)).normalized(), float(row[1]) * sin(since * float(row[2]) + float(row[3])) * fade)


func _knocked(g: Humanoid, way: Vector3, hard: float) -> void:
	var give := Recoil.on(g)
	if give:
		give.call("strike", way, hard, false)


func _advance(g: Humanoid, ds: float) -> void:
	g.locomotion(0.0, ds)
	g.advance(maxf(ds, 0.0002))


const MEET := -66.0
const OVER_: Array = [ ## a blow from over the head, both hands
	[-1.34, Vector3(0.30, 1.10, 0.07), Vector3(0.10, 0.96, 0.10)], [-0.75, Vector3(0.26, 1.24, 0.09), Vector3(-0.10, 0.98, 0.14)], [-0.32, Vector3(0.10, 1.52, 0.12), Vector3(-0.62, 0.72, 0.22)], [-0.12, Vector3(0.26, 1.56, 0.06), Vector3(0.15, 0.98, 0.05)], [0.0, Vector3(0.40, 1.40, 0.02), Vector3(0.86, 0.45, -0.2)], [0.3, Vector3(0.40, 1.36, 0.02), Vector3(0.86, 0.45, -0.2)]]


func _enter_parry() -> void:
	_come_at(MEET + 4.2 * BLOW, "cruise", 1.0)
	Moves.fight(_stand_ready(4, Vector3(MEET - 1.32, 0.0, ROAD + 0.34)), "bat_over", BLOW)


## Iron comes down, a chrome forearm goes up under it, and the iron has to look for another job.
func _parry(t: float, dt: float) -> void:
	var s := _held(t)
	var ds := s - _held(maxf(0.0, t - dt))
	var past := s - BLOW
	var g := gang[4]
	var man := _man()
	var hx := MEET - 4.2 * minf(past, 0.0) - 2.4 * maxf(0.0, past)
	hero.call("act", "cruise", 1.0 + 0.5 * s, 0.28, _low(0.6))
	var at := _roll_west(hx, ROAD - 0.10, 0.0, maxf(ds, 0.0005))
	hero.call("pose", maxf(ds, 0.0005))
	var give := smoothstep(0.0, 0.03, past) * exp(-maxf(0.0, past) * 7.0) # what the blow does to both
	Limbs.sink(man, 0.07 * give)
	Limbs.turn(man, "chest", Vector3.BACK, -9.0 * give)
	var coil := smoothstep(-0.55, -0.24, past) * (1.0 - smoothstep(-0.20, 0.0, past))
	var drive := smoothstep(-0.20, 0.0, past) * (1.0 - smoothstep(0.2, 0.55, past))
	Limbs.turn(man, "spine", Vector3.UP, 13.0 * coil - 12.0 * drive)
	Limbs.turn(man, "chest", Vector3.UP, 16.0 * coil - 16.0 * drive)
	Limbs.look(man, Limbs.at(g, "head"), 70.0, 1.0 - smoothstep(0.12, 0.35, past))
	var w := smoothstep(-0.36, -0.08, past) * (1.0 - smoothstep(0.28, 0.6, past))
	var sweep := smoothstep(0.02, 0.18, past)
	_fists_up(man, at, smoothstep(-1.3, -0.9, past) * (1.0 - smoothstep(0.3, 0.7, past)))
	var block := at + Vector3(-0.30, 1.52, 0.05).lerp(Vector3(-0.22, 1.42, -0.22), sweep) + Vector3(0.05, -0.05, 0.0) * give - Vector3(0, 0.40, 0) * (1.0 - smoothstep(-0.36, -0.06, past))
	Limbs.ward(man, "L", block, Vector3(-0.30, 0.86, -0.42).lerp(Vector3(-0.5, 0.6, -0.8), sweep), w)
	var bone := Limbs.arm(man, "L")
	var middle := bone[0].lerp(bone[1], 0.55)
	# his arms and his iron
	_advance(g, ds)
	if past < HOLD * 0.5:
		_lead(g, past, 1.0)
	_slack(g, past - 0.05, Vector3(-1, 0, 0.3))
	Limbs.look(g, Limbs.at(man, "head"), 60.0, 1.0 - smoothstep(0.05, 0.2, past))
	var swing := _swing_of(g, OVER_, past)
	var meets := (middle + (Vector3(-0.35, 0.93, 0.0)).normalized() * (ROD + WRIST) - swing[0]).normalized()
	for n in 4: # the two bars touch, neither short of each other nor inside each other, however his arm came to lie
		var gap := _apart(bone[0], bone[1], swing[0], swing[0] + meets * 0.84) - ROD - WRIST
		if absf(gap) < 0.002:
			break
		meets = (meets - Vector3(-0.35, 0.93, 0.0).normalized() * gap / 0.5).normalized()
	var way := swing[1].slerp(meets, smoothstep(-0.14, 0.0, past))
	if past < HOLD * 0.5:
		_club(0, swing[0], way)
		_hands_on(g, swing[0], way, "parry")
	else:
		_fling(0, past - HOLD * 0.5, Vector3(0.9, 5.2, -1.6), Vector3(0.25, 0.2, 1.0), -2.1)
	if past >= 0.0 and _once("spark"):
		measured["parry"] = absf(_apart(bone[0], bone[1], swing[0], swing[0] + way * 0.84) - ROD - WRIST)
		_mid = middle + Vector3(-0.02, 0.07, -0.05)
		VFX.strike(_mid, Vector3(0.4, 0.6, -0.5), 0.6)
		VFX._streaks(_fx(_mid, 0.9), 60, 0.35, Color(1.0, 0.85, 0.5), 7.0, 180.0, 0.012, 0.2, 3.0)
	if past > 0.0 and _once("off"):
		_knocked(g, Vector3(-1, 0, 0.35), 0.9)
		Moves.fight(g, "fall_slip", -1.0, {"blend": 0.08, "rate": 1.0, "at": 0.06})
	if past > 0.0:
		g.global_position += Vector3(-4.6, 0, 1.6) * ds * exp(-past * 2.2)
	if past >= 0.0:
		_burn(_mid, (t - BLOW) * 3.0, 0.7)
		_lamp(2, _mid + Vector3(-0.2, 0.2, -0.4), Color(1.0, 0.86, 0.6), (0.8 if _calm else 3.0) * exp(-(t - BLOW) * 6.0), 4.0)
	_park_truck(hx + 7.5, ROAD + 0.4, 1.0)
	var near := smoothstep(-0.7, -0.05, past) * (1.0 - smoothstep(0.35, 0.9, past))
	var hit := exp(-(t - BLOW) * 8.0) * float(t >= BLOW)
	var early := 1.0 - smoothstep(-1.3, -0.25, past)
	var mid := Vector3(lerpf(lerpf(hx - 0.55, MEET - 0.35, near), MEET + 0.9, early * 0.85), 0, ROAD)
	_shoot(mid + Vector3(0.15, lerpf(lerpf(1.05, 1.30, near), 0.75, early), -3.0 - 2.0 * early), mid + Vector3(0.0, lerpf(lerpf(0.98, 1.34, near), 0.95, early), 0.2), lerpf(lerpf(46.0, 32.0, near), 38.0, early), 0.5 + 2.6 * hit)
	_loop("roll_wet", 1.0 if past < 0.0 or t > BLOW + HOLD else 0.1)
	_loop("engine", 0.9, 0.8)


## The distance between two bars.
static func _apart(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> float:
	var p := Geometry3D.get_closest_points_between_segments(a, b, c, d)
	return p[0].distance_to(p[1])


const SWEEP: Array = [ ## for his ankles, from her right to her left
	[-1.34, Vector3(0.28, 1.0, 0.14), Vector3(-0.25, 0.55, 0.80)], [-0.70, Vector3(0.20, 0.84, 0.17), Vector3(-0.60, 0.20, 0.78)], [-0.36, Vector3(0.24, 0.66, 0.18), Vector3(-0.05, -0.12, 0.99)], [-0.20, Vector3(0.34, 0.62, 0.02), Vector3(0.80, -0.42, -0.30)], [-0.06, Vector3(0.28, 0.62, -0.16), Vector3(0.10, -0.18, -0.98)], [0.3, Vector3(0.20, 0.66, -0.18), Vector3(-0.4, -0.05, -0.92)]]


var _short := Vector3.ZERO ## what the board is still away from her shoulder


func _enter_leap() -> void:
	_come_at(MEET + 4.6 * (BLOW + LATER), "ollie", OLLIE - 0.9)
	Moves.fight(_stand_ready(0, Vector3(MEET - 0.02, 0.0, ROAD + 0.24)), "bat_low", BLOW + LATER - 0.18)


## The next one goes for his ankles. They are over it, and the board comes down on her shoulder.
func _leap(now: float, dt: float) -> void:
	var t := now - LATER
	var s := _held(t)
	var ds := s - _held(t - dt)
	var past := s - BLOW
	var g := gang[0]
	var man := _man()
	# she first: he comes down on where she is
	_advance(g, ds)
	var bent := smoothstep(-1.1, -0.45, past)
	if past < 0.02:
		Limbs.sink(g, 0.34 * bent, Vector3(0.05, 0, 0) * bent)
		var pull := smoothstep(-0.9, -0.42, past) * (1.0 - smoothstep(-0.40, -0.22, past))
		var sweeps := smoothstep(-0.40, -0.12, past)
		Limbs.turn(g, "spine", Vector3.UP, -14.0 * pull + 16.0 * sweeps)
		Limbs.turn(g, "chest", Vector3.UP, -18.0 * pull + 22.0 * sweeps)
		Limbs.turn(g, "spine", Vector3.BACK, -24.0 * bent)
		Limbs.turn(g, "chest", Vector3.BACK, -14.0 * bent)
		Limbs.look(g, Limbs.at(man, "head"), 70.0)
	_slack(g, past - 0.06, Vector3(-1, 0, 0.2))
	var swing := _swing_of(g, SWEEP, past)
	if past < 0.02:
		_club(1, swing[0], swing[1])
		_hands_on(g, swing[0], swing[1], "leap")
	else:
		_fling(1, past - 0.02, Vector3(-1.6, 1.4, -2.6), Vector3.UP, 1.3)
	var shoulder := Limbs.at(g, "upper_arm.L") + Vector3(0, 0.075, 0)
	if past < 0.0:
		_mid = shoulder
	# over the bat, down on the shoulder, off it and onto the road
	const UP := 0.62
	const DOWN := 0.30
	const LIFT := 0.29 ## the captured ollie carries the board this much higher than its wheels were
	var k := clampf((past + UP) / (UP + DOWN), 0.0, 1.0)
	var at_blow := UP / (UP + DOWN)
	var high := (_mid.y - 0.012 - LIFT) / (4.0 * at_blow * (1.0 - at_blow))
	_do(s, BLOW - UP, UP + DOWN, "ollie", 0.10, 0.3)
	hero.set("state", 1 if k > 0.0 and k < 1.0 else 0)
	var hx := MEET - 0.05 - 4.6 * past
	var at := _roll_west(hx, lerpf(ROAD, _mid.z, smoothstep(-0.6, 0.0, past) * (1.0 - smoothstep(0.05, 0.4, past))), high * 4.0 * k * (1.0 - k), maxf(ds, 0.0005), -0.22 * sin(PI * k) * float(k < 0.5) + 0.10 * float(past > -0.1 and past < 0.2))
	hero.call("pose", maxf(ds, 0.0005))
	_fists_up(man, at, 0.8 * smoothstep(-1.3, -0.9, past) * (1.0 - smoothstep(-0.7, -0.5, past)))
	if past > DOWN: # knees bent, and already looking for the next one
		var low := smoothstep(DOWN, DOWN + 0.12, past)
		hero.call("act", "ollie", OLLIE_DOWN + 0.10 + 0.03 * sin(past * 6.0), 0.16 + 0.20 * low, {1: Vector3(12.0 * low, 0, 0), 2: Vector3(8.0 * low, 0, 0)})
		_lamps[0].global_position = at + Vector3(-1.5, 1.7, -1.9)
	Limbs.look(man, Limbs.at(g, "head"), 60.0, 1.0 - smoothstep(0.0, 0.15, past))
	Limbs.look(man, Vector3(at.x - 7.0, 0.55, ROAD - 1.2), 85.0, smoothstep(0.12, 0.34, past))
	var deck: Node3D = (hero.get("visual") as Object).get("board")
	if past > -0.16 and past <= 0.02:
		var there := deck.global_transform.affine_inverse() * shoulder
		_short = shoulder - deck.global_transform * Vector3(clampf(there.x, -0.09, 0.09), clampf(there.y, 0.01, 0.06), clampf(there.z, -0.38, 0.38))
	if past > -0.16 and past < 0.2:
		(hero.get("visual") as Node3D).global_position += _short * smoothstep(-0.16, -0.01, past) * (1.0 - smoothstep(0.03, 0.2, past)) # he hangs in the world by himself, his next step puts him back
	if past >= -0.20 and _once("clears"):
		var iron := swing[0].lerp(swing[0] + swing[1] * 0.84, 0.75)
		measured["air under the board"] = at.y - maxf(iron.y, swing[0].lerp(swing[0] + swing[1] * 0.84, 0.5).y) - ROD
	if past >= 0.0 and _once("clip"):
		var on := deck.global_transform.affine_inverse() * shoulder
		var box := Vector3(clampf(on.x, -0.105, 0.105), clampf(on.y, 0.0, 0.10), clampf(on.z, -0.41, 0.41))
		measured["leap"] = on.distance_to(box)
		VFX.strike(shoulder, Vector3(-1, 0.4, -0.3), 0.7)
		Moves.fight(g, "fall_rug", -1.0, {"blend": 0.08, "rate": 1.1})
		_knocked(g, Vector3(-1, 0, 0.2), 1.0)
	if past > 0.0:
		g.global_position += Vector3(-3.4, 0, 1.0) * ds * exp(-past * 3.0)
	_park_truck(hx + 7.6, ROAD - 1.9, 0.55)
	var hit := exp(-(t - BLOW) * 8.0) * float(t >= BLOW)
	var follow := maxf(0.0, past)
	var lift: float = smoothstep(-0.65, -0.30, past) * (1.0 - smoothstep(0.02, 0.30, past)) # the lens goes up with him
	_shoot(Vector3(MEET - 2.7 - 3.6 * follow, 0.24, ROAD - 2.0), Vector3(MEET + lerpf(1.2, -0.1, smoothstep(-1.2, -0.2, past)) - 3.9 * follow, lerpf(0.8, 0.95, smoothstep(-0.8, -0.2, past)) + 0.44 * lift, ROAD + 0.1), lerpf(50.0, 46.0, smoothstep(-1.0, 0.0, past)) + 8.0 * lift, 0.7 + 2.6 * hit)
	_loop("roll_wet", 1.2 if k <= 0.0 or k >= 1.0 else 0.0, 1.0)
	_loop("engine", 1.0, 0.85)


func _enter_answer() -> void:
	_come_at(MEET + 4.4 * BLOW, "cruise", 1.4)
	Moves.fight(_stand_ready(3, Vector3(MEET - 0.74, 0.0, ROAD + 0.06)), "bat_over", BLOW + 0.42)


## And one of his own: the shoulder goes back, the fist goes through.
func _answer(t: float, dt: float) -> void:
	var s := _held(t)
	var ds := s - _held(maxf(0.0, t - dt))
	var past := s - BLOW
	var g := gang[3]
	var man := _man()
	_advance(g, ds)
	if past < 0.02:
		_lead(g, past - 0.42, 1.0)
		Limbs.look(g, Limbs.at(man, "head"), 60.0)
	_slack(g, past - 0.05, Vector3(-1, 0, 0.1))
	var swing := _swing_of(g, OVER_, past - 0.42)
	if past < 0.02:
		_club(2, swing[0], swing[1])
		_hands_on(g, swing[0], swing[1], "answer")
	else:
		_fling(2, past - 0.02, Vector3(-2.4, 4.6, -1.8), Vector3(0.2, 0.3, 1.0), 1.7)
	var jaw := Limbs.jaw(g)
	var hx := MEET - 4.4 * minf(past, 0.0) - 3.0 * maxf(0.0, past)
	hero.call("act", "cruise", 1.4 + 0.5 * s, 0.28, _low(0.6))
	var at := _roll_west(hx, ROAD - 0.12, 0.0, maxf(ds, 0.0005))
	hero.call("pose", maxf(ds, 0.0005))
	_fists_up(man, at, smoothstep(-1.3, -0.9, past) * (1.0 - smoothstep(0.4, 0.8, past)))
	var back := smoothstep(-0.75, -0.22, past) * (1.0 - smoothstep(-0.17, 0.0, past))
	var through := smoothstep(-0.17, 0.0, past) * (1.0 - smoothstep(0.25, 0.7, past))
	Limbs.sink(man, 0.10 * back, Vector3(0.05, 0, 0) * back)
	Limbs.turn(man, "spine", Vector3.UP, 22.0 * back - 16.0 * through)
	Limbs.turn(man, "chest", Vector3.UP, 26.0 * back - 20.0 * through)
	Limbs.look(man, jaw, 80.0, 1.0 - smoothstep(0.2, 0.5, past))
	var cocked := at + Vector3(0.20, 1.12, -0.24)
	if past < 0.0:
		_mid = jaw + Vector3(0.045, 0.0, 0.0)
	var goal := cocked.lerp(_mid, smoothstep(-0.17, 0.0, past)) if past < 0.0 else _mid.lerp(at + Vector3(-0.62, 1.42, 0.10), smoothstep(HOLD * 0.3, 0.14, past))
	Limbs.reach(man, "L", goal, Vector3(0.2, -0.8, -0.6), smoothstep(-0.8, -0.45, past) * (1.0 - smoothstep(0.35, 0.8, past)))
	if past >= 0.0 and _once("hit"):
		measured["answer"] = maxf(0.0, Limbs.fist(man, "L").distance_to(jaw) - 0.045)
		VFX.strike(_mid, Vector3(-1, 0.3, -0.2), 1.0)
		Moves.fight(g, "fall_slip", -1.0, {"blend": 0.05, "rate": 1.0, "at": 0.03})
		_burst_from = g.global_position
		_knocked(g, Vector3(-1, 0, -0.5), 1.0)
	if past > 0.0: # off the ground, and then a long way on his back over the wet road
		var far := 4.4 * (1.0 - exp(-past * 1.9))
		var k := clampf(past / 0.55, 0.0, 1.0)
		g.global_position = _burst_from + Vector3(-far, 4.0 * 0.40 * k * (1.0 - k), 0.25 * far * 0.3)
		if k >= 1.0 and fposmod(past, 0.05) < ds and past < 1.2:
			VFX._streaks(_fx(g.global_position + Vector3(-0.3, 0.06, 0), 0.6), 14, 0.4, Color(0.7, 0.85, 1.0), 3.6, 60.0, 0.012, 0.2, 1.2)
	_park_truck(hx + 6.6, ROAD + 1.6, 0.55)
	var hit := exp(-(t - BLOW) * 7.0) * float(t >= BLOW)
	var near := smoothstep(-0.8, -0.1, past)
	var on := maxf(0.0, past)
	_shoot(Vector3(MEET - 1.75 - 3.4 * (1.0 - exp(-on * 1.7)), lerpf(0.45, 1.05, near) - 0.70 * smoothstep(0.05, 0.4, past), ROAD - lerpf(3.4, 2.5, near)), Vector3(MEET + lerpf(1.0, -0.40, near) - 3.3 * (1.0 - exp(-on * 1.8)), lerpf(1.0, 1.34, near) - 0.75 * smoothstep(0.08, 0.5, past), ROAD), lerpf(48.0, 31.0, near) + 16.0 * smoothstep(0.0, 0.35, past), 0.6 + 3.2 * hit)
	_loop("roll_wet", 1.0)
	_loop("engine", 1.0, 0.9)


var _burst_from := Vector3.ZERO


const RIDES := 6.0 ## metres a second there
const LAST := 18.0 ## x where the ride with the fire behind him begins


## From the side: on two wheels, and he turns round to tell it.
## Iron over the road under its nose, then fire under the bonnet, and more of it.
func _burning(at: Vector3, since: float) -> void:
	_sparks.emitting = true
	_spray.emitting = true
	_sparks.amount_ratio = 1.0
	_sparks.global_position = at + Vector3(0, -0.12, 0.5)
	_spray.global_position = at + Vector3(0, -0.12, -0.6)
	if _once("lick%d" % int(since / 0.09)):
		var k := clampf(since / 2.4, 0.15, 1.0)
		var n := _fx(at + Vector3(-0.65, 1.0 + 0.5 * k, randf_range(-0.8, 0.8)), 1.1)
		VFX._fire(n, 5, 0.55, 1.4, 1.0 + 1.9 * k, 1.0, Color(0.05, 0.035, 0.04, 1.0), 0.35, 3.5)
		VFX._smoke(n, 2, 0.9, 1.2, 1.2 * k, Color(0.10, 0.09, 0.10, 0.7), 0.4, 3.0)
	_loop("grind", 1.0, 0.7)


func _enter_taunt() -> void:
	_start_ride(LAST, "manual_loop", 0.0, 0.04)
	hero.set("state", 3)
	_lamp(0, Vector3(LAST, 1, ROAD), Color(1.0, 0.92, 0.84), 1.3, 5.0)


func _taunt(t: float, dt: float) -> void:
	hero.set("state", 3)
	var back := smoothstep(0.05, 0.3, t)
	hero.call("act", "manual_loop", fposmod(t, 1.2), 0.05, {2: Vector3(0, 20.0 * back, 0), 3: Vector3(0, 26.0 * back, 0), 4: Vector3(0, 44.0 * back, 0)})
	var x := LAST - RIDES * t
	var at := _roll_west(x, ROAD + 0.3, 0.0, dt)
	hero.call("pose", dt)
	_park_truck(x + 13.0, ROAD - 1.8, 1.0, 0.05 * sin(t * 4.0))
	_lamps[0].global_position = at + Vector3(-1.2, 1.2, 1.6)
	var u := t / _long()
	_shoot(at + Vector3(lerpf(-2.5, -1.9, u), lerpf(0.16, 0.22, u), lerpf(1.3, 1.9, u)), at + Vector3(lerpf(1.2, 0.7, u), 0.92, -0.2), lerpf(52.0, 56.0, u), 1.0)
	_trail(true)
	_glow(1.0)
	_loop("engine", 1.4, 1.0)
	_loop("roll_wet", 1.1, 1.0)


const WHEEL := Vector3(-1.98, 0.56, 1.16) ## the near front one, from the middle of the truck


func _enter_jam() -> void:
	_start_ride(LAST - RIDES * _before_jam(), "manual_loop", 0.0, 0.04)
	hero.visible = false
	if _hose == null:
		_hose = _bar(_truck, Vector3.ZERO, Vector3(0, -0.40, 0), 0.028, Gear._metal(Color("0c0d10"), 0.9))
		_hose.position = Vector3(-1.05, 0.78, -0.35)
	_hose.visible = true
	_lamp(0, Vector3.ZERO, Color(1.0, 0.9, 0.78), 2.4, 4.5)
	_lamp(1, Vector3.ZERO, Color(1.0, 0.5, 0.16), 0.0, 4.0)


func _before_jam() -> float:
	return (T.JAM - T.BLAZE) * BEAT


## Why it ends as it ends, in one picture: the bat is under the wheel, iron on stone, and what drips there burns its way up.
func _jam(t: float, _dt: float) -> void:
	var mid := Vector3(LAST - RIDES * (_before_jam() + t) + 13.0, 0, ROAD - 1.8)
	_park_truck(mid.x, mid.z, 1.0, 0.0, 0.035 * sin(t * 34.0))
	var wheel := mid + WHEEL
	var tip := wheel + Vector3(-0.92, -0.52, 0.10) # under the tyre, and the end of it on the road in front
	_club(0, wheel + Vector3(0.02, -0.10, 0.10), (tip - wheel - Vector3(0.02, -0.10, 0.10)).normalized())
	var near := _clubs[0].global_transform * Vector3(0, -0.10, 0)
	measured["jam"] = absf(near.distance_to(wheel) - WHEEL.y) if near.distance_to(wheel) > WHEEL.y else 0.0
	for p: GPUParticles3D in [_sparks, _spray]:
		p.emitting = true
		p.amount_ratio = 1.0
		p.global_position = tip + Vector3(0.05, 0.03, 0.05)
	if _once("iron%d" % int(t / 0.06)):
		VFX._streaks(_fx(tip, 0.6), 26, 0.35, Color(1.0, 0.82, 0.5), 7.0, 55.0, 0.012, 0.25, 3.0)
	# the flame: from the sparks along the road to the hose, and up it
	var way := [tip + Vector3(0.1, 0.02, 0.05), wheel + Vector3(0.95, -0.52, 0.06), _truck.global_transform * Vector3(-1.08, 0.36, -0.35), _truck.global_transform * Vector3(-1.08, 0.85, -0.35)]
	var run := clampf((t - 0.18) / 0.85, 0.0, 1.0) * 3.0
	var leg := mini(int(run), 2)
	var flame: Vector3 = (way[leg] as Vector3).lerp(way[leg + 1], run - leg)
	if t > 0.18 and _once("lick%d" % int(t / 0.035)):
		for k in 3: # what it has passed goes on burning
			var back := maxf(0.0, run - 0.75 * k)
			var l := mini(int(back), 2)
			var n := _fx((way[l] as Vector3).lerp(way[l + 1], back - l) + Vector3(-0.25, 0.02, 0), 0.6)
			VFX._fire(n, 3, 0.32, 0.5, 0.34 + 0.10 * back, 1.0, Color(0.05, 0.035, 0.04, 1.0), 0.05, 2.4)
	_lamps[0].global_position = wheel + Vector3(-1.2, 1.1, 1.6)
	_lamps[1].global_position = flame + Vector3(0, 0.25, 0.4)
	_lamps[1].light_energy = 2.6 * smoothstep(0.18, 0.4, t) * (0.8 + 0.2 * _noise.get_noise_1d(t * 60.0))
	var u := t / _long()
	_shoot(wheel + Vector3(lerpf(-0.75, -0.05, u), -0.10, 2.05), wheel + Vector3(lerpf(-0.15, 0.35, u), -0.02, 0.0), 52.0, 1.3)
	_loop("grind", 1.6, 0.6)
	_loop("engine", 1.4, 1.1)


func _enter_blaze_() -> void:
	_start_ride(LAST - RIDES * _so_far(), "cruise", 0.4, 0.10)
	_drums.visible = true
	_drums.global_position = Vector3(LAST - RIDES * _boom_at() + 10.5, 0, ROAD - 6.6)
	_lamp(0, Vector3(LAST, 1, ROAD), Color(1.0, 0.92, 0.84), 1.1, 5.0)


func _boom_at() -> float:
	return (T.BOOM - T.BLAZE) * BEAT


## He says it to the truck and not to us, and he does not look round.
func _so_far() -> float:
	return (T.FRONT - T.BLAZE) * BEAT


func _blaze_(from: float, dt: float) -> void:
	var t := from + _so_far()
	var bang := t - _boom_at()
	hero.call("act", "cruise", 0.4 + 0.7 * (t - 2.0) * (1.0 if bang < 0.0 else 0.6), 0.12, _low(0.3))
	var x := LAST - RIDES * (minf(t, _boom_at()) + 0.42 * maxf(0.0, bang))
	var at := _roll_west(x, ROAD + 0.3, 0.0, dt)
	hero.call("pose", dt)
	# it follows, it loses the road, it lies on its side; the driver has seen enough before that
	var lost := smoothstep(-1.5, -0.4, bang)
	var here := LAST + 13.0 - RIDES * minf(t, _boom_at()) - 1.5 * lost
	_park_truck(here, ROAD - 1.8 - 2.2 * lost, (1.0 - 0.6 * lost) * float(bang < 0.0), 0.05 * sin(t * 4.0) * (1.0 - lost) - 1.0 * lost, 1.35 * smoothstep(-0.95, -0.25, bang))
	_truck.position.y = 1.1 * smoothstep(-0.95, -0.25, bang)
	if bang <= -0.3:
		_burning(Vector3(here - 3.1, 0.25, ROAD - 1.8 - 2.0 * lost), 1.2 + from)
	if bang > -1.0 and bang < 0.0:
		_sparks.emitting = true
		_spray.emitting = true
		_sparks.global_position = Vector3(here - 1.5, 0.1, ROAD - 3.4)
		_spray.global_position = Vector3(here + 0.6, 0.1, ROAD - 2.8)
	var out_ := bang + 1.35 # the driver
	var man := gang[1]
	if out_ >= 0.0:
		if _once("driver"):
			man.visible = true
			man.global_position = Vector3(here, 0.3, ROAD - 1.2)
			man.rotation.y = PI
			man.play_action("dive")
		man.visible = true
		man.global_position += Vector3(-3.0, 0, 4.2) * dt * exp(-out_ * 1.6)
		man.global_position.y = maxf(0.0, 0.3 - 0.5 * out_)
		if dt > 0.0:
			man.advance(dt)
	if bang >= 0.0:
		var mid := Vector3(here, 1.3, ROAD - 4.0)
		if _once("boom"):
			_go_up(mid)
		if bang > 0.22 and _once("second"):
			_go_up(mid + Vector3(1.8, 1.6, -1.4))
		if bang > 0.75 and _once("third"):
			_go_up(mid + Vector3(-1.4, 2.6, 0.2))
		_drums.visible = false
		_bloom.visible = true
		_bloom.global_position = mid + Vector3(0, 1.2 + 1.5 * bang, 0)
		_bloom.scale = Vector3.ONE * (17.0 + 9.0 * (1.0 - exp(-bang * 3.0)))
		(_bloom.material_override as ShaderMaterial).set_shader_parameter("fade", (0.25 if _calm else 1.0) * (2.0 * exp(-bang * 2.6) + 0.75 * exp(-bang * 0.25)))
		_truck.position.y += 2.2 * maxf(0.0, sin(minf(bang * 2.6, PI)))
		_truck.rotation.x += 0.9 * minf(bang, 1.2)
		var burns := 0.75 + 0.25 * _noise.get_noise_1d(t * 40.0)
		_lamp(1, mid + Vector3(-1.5, 2.2, 0.6), Color(1.0, 0.5, 0.18), ((2.0 if _calm else 14.0) * exp(-bang * 1.8) + 5.0) * burns, 34.0)
		if fposmod(bang, 0.10) < dt and bang < 4.2:
			var n := _fx(mid + Vector3(randf_range(-1.6, 1.6), -0.4, randf_range(-0.8, 0.8)), 1.4)
			VFX._fire(n, 9, 1.15, 3.0 + bang, 5.2 * (1.0 + 0.30 * bang), 1.0, Color(0.05, 0.035, 0.04, 1.0), 2.0, 9.0)
			VFX._smoke(n, 3, 1.4, 1.6, 3.0, Color(0.10, 0.09, 0.10, 0.8), 0.6, 4.0)
	_heads_mat.emission_energy_multiplier *= float(bang < 0.0)
	_lamps[0].global_position = at + Vector3(-1.8, 1.3, 1.5)
	var u := _ease(clampf(t / _boom_at(), 0.0, 1.0))
	var out2 := smoothstep(0.4, (T.TOP - T.BOOM) * BEAT, bang) # out of the fire and up to us
	var kick := exp(-maxf(0.0, bang) * 3.0) * float(bang >= 0.0)
	_shoot(at + Vector3(lerpf(-4.2, -5.6, u) + 3.9 * out2, lerpf(0.75, 0.42, u) + 0.55 * out2, lerpf(1.3, 0.8, u) - 0.46 * out2), at + Vector3(1.0 * (1.0 - out2), lerpf(1.25, 1.75, u) - 0.25 * out2, lerpf(-0.45, -1.15, u) * (1.0 - 0.75 * out2)), lerpf(34.0, 38.0, u), 0.5 + 3.4 * kick)
	_trail(true)
	_glow(1.0)
	_loop("engine", 1.3 * (1.0 - smoothstep(-0.3, 0.0, bang)), 0.95 + 0.3 * lost)
	_loop("roll_wet", 1.1, 1.0)
	_loop("roll_asphalt", 0.9, 1.0)


func _go_up(at: Vector3) -> void:
	var n := _fx(at, 2.8)
	VFX._fire(n, 34, 1.25, 11.0, 6.2, 1.0, Color(0.05, 0.035, 0.04, 1.0), 0.9, 4.0)
	VFX._smoke(n, 18, 2.2, 6.0, 4.0, Color(0.13, 0.11, 0.12, 0.92), 1.2, 3.4)
	VFX._chips(n, 130, 1.7, Vector3(0.0, 0.9, 0.0), 0.95, 17.0, 2.6, -1.1)
	VFX._streaks(n, 60, 0.7, Color(1.0, 0.65, 0.2, 1.0), 22.0, 180.0, 0.05, 0.9, 3.0)
	VFX._quads(n, 34, 2.2, 0.26, 14.0, 75.0, VFX._debris_mesh())
	VFX._ring(n, Color(1.0, 0.7, 0.4, 1.0), 26.0, 0.5, 0.4, 0.06)


# ---------------------------------------------------------------- the ramp, and the second silence

func _enter_top() -> void:
	hero.visible = true
	hero.call("place", _ramp(-0.35)[0], Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", true)
	hero.set("crouch", 0.2)
	hero.call("act", "stand_loop", 1.4, 0.06)
	hero.call("settle", 0.8)
	_seat_voss(-90.0)


## A man at the edge of something, and at the far end of it a throne.
func _top(t: float, dt: float) -> void:
	_move_voss(dt, 0.1)
	hero.call("act", "stand_loop", 1.4 + 0.7 * t, 0.07 + 0.012 * sin(t * 6.5))
	hero.call("pose", dt)
	var lip: Vector3 = _ramp(-0.35)[0]
	var u := _ease(t / _long())
	_shoot(lip + Vector3(lerpf(1.5, 3.3, u), lerpf(0.35, 2.5, u), lerpf(0.55, 0.15, u)), lip + Vector3(-12.0, lerpf(1.2, -3.6, u), 0.0), lerpf(62.0, 52.0, u), 0.15)
	_loop("wind", 0.8, 0.8)


func _enter_other() -> void:
	_enter_top()
	voss.visible = false
	_lamp(1, _ramp(-0.35)[0] + Vector3(-0.9, 1.7, 0.7), CYAN, 0.7, 2.2)


## Close. He has counted.
func _other(t: float, dt: float) -> void:
	var go := t - _long()
	_roll_in(go, dt)
	var back := smoothstep(-0.95, -0.45, go)
	hero.call("act", "stand_loop", 3.4 + 0.7 * t, 0.07 + 0.16 * back, {1: Vector3(9.0 * back, 0, 0)})
	hero.call("face", Vector2(-6.0 * smoothstep(0.3, 0.5, t), -10.0 * back), 0.12, -0.6, -0.1)
	hero.call("pose", dt)
	var head := _bone(hero.get("visual").get("hero"), "head")
	var u := t / _long()
	_shoot(head + Vector3(lerpf(-1.10, -0.95, u), 0.02, lerpf(0.75, 0.62, u)), head + Vector3(0.0, 0.05, 0.0), 27.0, 0.12 + 0.3 * u)
	_lamps[1].global_position = head + Vector3(-0.8, 0.2, 0.55)
	_loop("wind", 0.9, 0.9)


func _enter_plunge() -> void:
	hero.visible = true
	hero.call("place", _ramp(-0.17)[0], Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", true)
	hero.set("crouch", 0.8)
	_act_dropin(0.0, 0.0)
	hero.call("settle", 0.5)
	_seat_voss(180.0)


## With him, a hand above the wood, and the ground has gone.
func _plunge(t: float, dt: float) -> void:
	_act_dropin(t * 1.08, dt)
	hero.call("pose", dt)
	var here: Array = _ramp(minf(_down(t * 1.08), _way_at[-1] - 0.2))
	var way: Vector3 = here[2]
	var up: Vector3 = here[1]
	var at: Vector3 = here[0]
	var u := smoothstep(0.0, 1.0, t / _long())
	_shoot(at - way * lerpf(2.3, 1.65, u) + up * lerpf(0.75, 0.45, u) + Vector3(0, 0, lerpf(0.85, 0.6, u)), at + way * 5.0 + up * lerpf(0.75, 1.75, u), lerpf(62.0, 92.0, u), 0.8 + 2.2 * u)
	_trail(true)
	_glow(1.0)
	_loop("roll_wood", 0.8 + 0.4 * t, 0.9 + 0.3 * t)
	_loop("wind", 0.8 + 0.4 * t, 0.9 + 0.2 * t)


## The eyes of one of ours, in the world: from where his face has them painted, and measured from there on the picture.
var _balls: Dictionary = {}
func _eyes_of(h: Humanoid) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var bone := h.skeleton.find_bone("head")
	if not _balls.has(h):
		var found: Array[Vector3] = []
		var rest := h.skeleton.get_bone_global_rest(bone)
		for mi: MeshInstance3D in h.skeleton.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count() if mi.mesh else 0:
				var m := mi.get_active_material(i) as ShaderMaterial
				var rows: Variant = m.get_shader_parameter("eye_iris") if m else null
				if found.is_empty() and rows is PackedVector3Array and (rows as PackedVector3Array).size() == 2:
					for p: Vector3 in rows:
						found.append(rest.affine_inverse() * Vector3(p.x, p.y + 0.008, rest.origin.z - EYE.z))
		if found.is_empty():
			found = [Vector3(EYE.x, EYE.y, -EYE.z), Vector3(-EYE.x, EYE.y, -EYE.z)]
		_balls[h] = found
	var now := h.skeleton.global_transform * h.skeleton.get_bone_global_pose(bone)
	if h == voss.get("body"): # his is turned after that
		now = voss.get("hands").get("worn")
	for p: Vector3 in _balls[h]:
		out.append(now * p)
	return out


const STRIKES := BEAT ## seconds into the last trick that the sky does it
const CAUGHT_AT := 2.0 * BEAT ## and that he has the board again


## The lens that has him whole, from `eye`: he folds up and it goes in, he stands up and it goes out.
func _whole_of_him(eye: Vector3, at: Vector3, dt: float) -> Vector3:
	var head := _bone(_man(), "head") + Vector3(0, 0.2, 0)
	var mid := (head + at) * 0.5
	var want := clampf(rad_to_deg(2.0 * atan(head.distance_to(at) / (2.0 * eye.distance_to(mid) * 0.68))), 31.0, 50.0)
	if dt <= 0.0 or _lens_now <= 0.0:
		_lens_now = want
		_mid_now = mid - at
	_lens_now = lerpf(_lens_now, want, 1.0 - exp(-10.0 * dt))
	_mid_now = _mid_now.lerp(mid - at, 1.0 - exp(-14.0 * dt))
	return at + _mid_now


var _lens_now := 0.0
var _mid_now := Vector3.ZERO


func _enter_spin() -> void:
	_seat_voss(180.0)
	voss.get("hands").set("rest_r", 1.0)
	_popped = true
	hero.visible = true
	hero.call("place", _ramp(_way_at[-1])[0], Vector3.LEFT, Vector3.UP, 1)
	hero.set("switch_stance", true)
	hero.call("act", "", 0.0)
	hero.call("settle", 0.3)
	_lamp(0, hero.global_position, Color(0.35, 0.8, 1.0), 2.4, 6.0)


## Off the lip and through the hoop: hand on the board, all the way round.
func _spin(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	var from: Vector3 = _ramp(_way_at[-1])[0]
	var k := t / 1.25 # 1: in the hoop
	var at := Vector3(lerpf(from.x, HALO_AT.x, k), lerpf(from.y, HALO_AT.y + 3.3, 1.0 - pow(1.0 - minf(k, 1.0), 2.0)), HALO_AT.z)
	var round_ := TAU * smoothstep(0.06, 1.42, t)
	hero.set("state", 1)
	hero.set("grab_kind", "method" if t > 0.10 and t < 1.30 else "")
	hero.call("act", "", 0.0)
	hero.call("go", at, Vector3.LEFT.rotated(Vector3.UP, round_), Vector3.UP.rotated(Vector3.BACK, -0.32 * sin(PI * clampf(t / 1.5, 0.0, 1.0))), dt)
	hero.call("pose", dt)
	var u := smoothstep(0.0, 1.0, t / _long())
	var a := deg_to_rad(lerpf(48.0, 118.0, u))
	_lamps[0].global_position = at + Vector3(cos(a) * 1.6, 1.0, sin(a) * 1.6)
	var kick := exp(-fposmod(t, BEAT) * 8.0) # the drum
	_lamp(1, at + Vector3(-cos(a) * 1.5, 1.5, -sin(a) * 1.5), Color(0.10, 0.72, 1.0), 7.0, 4.5) # behind him: an edge against the gold
	var eye := at + Vector3(cos(a) * 3.0, lerpf(-0.9, -0.55, u), sin(a) * 3.0)
	var to := _whole_of_him(eye, at, dt)
	_shoot(eye, to, _lens_now, 0.4 + 0.5 * kick)
	_glow(1.0)
	_trail(true)
	_loop("wind", 1.0, 0.8)


func _enter_flip() -> void:
	_seat_voss(180.0)
	voss.get("hands").set("rest_r", 1.0)
	hero.visible = true
	_popped = true
	hero.call("place", HALO_AT + Vector3(-1.2, 3.5, 0), Vector3.LEFT, Vector3.UP, 1)
	hero.set("switch_stance", true)
	hero.call("act", "kickflip", TRICKS.kickflip[1], 0.06)
	hero.call("settle", 0.4)
	_dead.visible = true
	_lamp(0, hero.global_position, Color(0.35, 0.8, 1.0), 2.4, 6.0)


## Over the throne. No sound. He lets the board go, all of it goes round, once by lightning, and his feet have it again.
func _flip(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	var u := t / _long()
	var at := HALO_AT + Vector3(lerpf(-1.2, -2.6, u), 3.5 + 0.35 * sin(PI * u), 0)
	const GOES := 0.12
	var k := clampf((t - GOES) / (CAUGHT_AT - GOES), 0.0, 1.0)
	var row: Array = TRICKS.kickflip
	hero.set("state", 1)
	hero.set("flip_kind", "kickflip" if k > 0.0 and k < 0.92 else "")
	hero.set("flip_t", clampf(k / 0.9, 0.0, 1.0))
	hero.call("act", "kickflip", lerpf(row[1], row[2], k), 0.05, {5: Vector3(0, 0, 20.0 * sin(PI * k)), 11: Vector3(0, 0, -22.0 * sin(PI * k))})
	hero.call("go", at, Vector3.LEFT, Vector3.UP.rotated(Vector3.BACK, lerpf(-0.10, 0.10, u)), dt * 0.4)
	hero.call("pose", dt * 0.4)
	_lamps[0].global_position = at + Vector3(-1.4, 0.8, 1.6)
	if k >= 1.0 and _once("caught"):
		VFX._ring(_fx(at + Vector3(0, 0.05, 0), 0.6), CYAN, 2.4, 0.4, 0.4, 0.05)
	var bolt := exp(-(t - STRIKES) * 3.0) if t >= STRIKES else 0.0
	bolt *= 0.3 if _calm else 1.0
	var m := _dead.material_override as ShaderMaterial
	m.set_shader_parameter("gone", 0.0)
	m.set_shader_parameter("sky", 0.0)
	m.set_shader_parameter("dim", 0.0)
	m.set_shader_parameter("strike", Vector2(0.79, -0.61))
	m.set_shader_parameter("bolt", bolt * 0.8)
	_lamp(1, at + Vector3(1.1, 1.6, -1.5), Color(0.10, 0.72, 1.0), 7.0, 4.5)
	var eye := at + Vector3(-2.3, -1.2, 3.0).lerp(Vector3(-2.0, -1.0, 2.6), u)
	var to := _whole_of_him(eye, at, dt)
	_shoot(eye, to, _lens_now, 0.05)
	_glow(1.0)
	_loop("wind", 0.15, 0.4)


func _enter_knows() -> void:
	_seat_voss(180.0)
	voss.get("hands").set("rest_r", 1.0)
	voss.get("hands").set("face", 1.0)
	_settle_voss(0.6)
	_lamp(0, voss.call("head") + Vector3(0.5, 0.8, 1.2), Color(1.0, 0.86, 0.66), 1.7, 3.0)


## Voss, from very near and very far away. Something is between him and the light.
func _knows(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	var up := smoothstep(0.25, 1.05, t)
	var follows := lerpf(-1.0, 1.0, smoothstep(0.0, 1.4, t)) # from the ramp to over his head
	voss.get("hands").set("gaze", Vector2(16.0 * follows, 9.0 * up))
	voss.call("face", Vector2(14.0 * follows, 18.0 * smoothstep(0.1, 0.5, t) * (1.0 - 0.3 * up)), -0.45 * smoothstep(1.0, 1.25, t), Vector2.ONE * 0.9 * smoothstep(0.9, 1.3, t), -0.5 * smoothstep(1.0, 1.4, t))
	voss.call("open_jaw", 0.25 * smoothstep(1.1, 1.6, t))
	var shade := smoothstep(0.7, 1.5, t)
	var head: Vector3 = voss.call("head")
	_lamps[0].light_energy = lerpf(2.0, 0.45, shade)
	var u := t / _long()
	var balls := _eyes_of(voss.get("body"))
	_shoot(head + Vector3(lerpf(0.50, 0.42, u), lerpf(0.16, 0.42, u), lerpf(2.3, 2.0, u)), (balls[0] + balls[1]) * 0.5, lerpf(6.0, 5.0, u), 0.02)


func _enter_impact() -> void:
	hero.visible = true
	hero.call("place", _strike_from(0.0), Vector3.LEFT, Vector3.UP, 1)
	hero.set("switch_stance", true)
	hero.call("act", "ollie", 2.1, 0.2)
	hero.call("settle", 0.4)
	_glow(1.0)


func _strike_from(u: float) -> Vector3:
	var eye := THRONE_AT + Vector3(0, 2.7, 0.9)
	return eye + Vector3(1.0, 2.3, 0.10).lerp(Vector3(0.02, 0.13, 0.0), pow(u, 1.35))


## What he sees.
func _impact(t: float, dt: float) -> void:
	var u := clampf(t / (_long() - 0.05), 0.0, 1.0)
	var at := _strike_from(u)
	hero.call("go", at, Vector3(-1, -0.25, 0).normalized(), Vector3(-0.35, 1, 0).normalized(), dt)
	hero.call("act", "ollie", lerpf(2.05, OLLIE_DOWN, u), 0.24, {5: Vector3(0, 0, 26), 11: Vector3(0, 0, -26)})
	hero.call("pose", dt)
	_lamp(0, at + Vector3(-0.8, -0.8, 0.9), Color(0.8, 0.9, 1.0), 1.4, 4.0)
	_shoot(THRONE_AT + Vector3(0, 2.7, 0.9), at + Vector3(0, 0.15, 0), lerpf(50.0, 74.0, u), 0.6 + 3.0 * u)
	_night.color.a = 1.0
	_night.visible = t >= _long() - 0.05
	_loop("wind", 1.4 * u, 1.2)


var _rest_v: Array = []


const KNUCKLES := 0.045 ## metres from the middle of his fist to its skin


func _enter_crush() -> void:
	_seat_voss(180.0)
	voss.get("hands").set("rest_r", 1.0)
	voss.get("hands").set("gaze", Vector2(-8.0, 24.0))
	voss.get("hands").set("face", 1.0)
	_settle_voss(0.6)
	hero.visible = true
	_popped = true
	_real.visible = false
	_crest.visible = true
	hero.call("place", THRONE_AT + Vector3(4.6, 6.4, 0.1), Vector3.LEFT, Vector3.UP, 1)
	hero.set("switch_stance", true)
	hero.call("act", "ollie", 1.98, 0.30)
	hero.call("settle", 0.5)
	_lamp(0, THRONE_AT + Vector3(-1.2, 4.6, 3.0), Color(1.0, 0.86, 0.62), 2.4, 7.0)
	_lamp(1, hero.global_position, Color(0.10, 0.72, 1.0), 5.0, 4.0)


## A steel fist, all of him behind it, and the thing that was on every sign of the street is in two halves.
func _crush(t: float, dt: float) -> void:
	var now := func(a: float) -> float: return a if a < CRUSH_AT else CRUSH_AT + maxf(0.0, a - CRUSH_AT - HOLD * 1.6)
	var s: float = now.call(t)
	var ds: float = s - float(now.call(maxf(0.0, t - dt)))
	var past := s - CRUSH_AT
	var man := _man()
	# he goes over backwards with his throne, and it comes down again
	_move_voss(ds, 0.0)
	var knocked := smoothstep(0.0, 0.09, past)
	var tip := deg_to_rad(17.0) * knocked * (exp(-maxf(0.0, past - 0.25) * 2.4) + 0.12) * (1.0 - 0.25 * sin(maxf(0.0, past) * 11.0) * exp(-maxf(0.0, past) * 2.0))
	voss.global_transform = Transform3D(Basis(Vector3.RIGHT, -tip) * Basis(Vector3.UP, deg_to_rad(-180.0)), THRONE_AT + Vector3(0, 0, -0.75 * tip))
	voss.get("hands").set("gaze", Vector2(-8.0, lerpf(24.0, 34.0, knocked)))
	voss.call("face", Vector2(-6.0, 20.0), lerpf(-0.45, 0.5, knocked), Vector2.ONE * 0.9, -0.6)
	voss.call("open_jaw", lerpf(0.2, 0.9, knocked))
	if past < 0.0:
		_mid = _crest.global_transform * _face.origin
	var point := _mid
	var hits := point + (_crest.global_basis.orthonormalized() * _face_out) * KNUCKLES
	# in from the ramp side, through it, and on
	var in_ := clampf(s / CRUSH_AT, 0.0, 1.0)
	var at := (hits + Vector3(2.7, 1.25, 0.35)).lerp(hits + Vector3(0.40, -0.80, 0.30), pow(in_, 1.25)) if past < 0.0 else hits + Vector3(0.40, -0.80, 0.30) + Vector3(-4.6, 2.2, 1.6) * past + Vector3(0, -3.4 * past * past, 0)
	hero.set("state", 1)
	hero.call("act", "ollie", 1.98 + 0.06 * s, 0.30 - 0.08 * knocked, {1: Vector3(16, 0, 0)})
	hero.call("go", at, Vector3.LEFT, Vector3.UP.rotated(Vector3.BACK, 0.30 * (1.0 - knocked) - 0.12 * knocked), maxf(ds, 0.0005))
	hero.call("pose", maxf(ds, 0.0005))
	var back := smoothstep(-0.62, -0.20, past) * (1.0 - smoothstep(-0.13, 0.0, past))
	var through := smoothstep(-0.13, 0.0, past) * (1.0 - smoothstep(0.15, 0.6, past))
	Limbs.turn(man, "spine", Vector3.UP, 16.0 * back - 34.0 * through)
	Limbs.turn(man, "chest", Vector3.UP, 20.0 * smoothstep(-0.56, -0.16, past) * (1.0 - smoothstep(-0.09, 0.02, past)) - 42.0 * through)
	Limbs.look(man, point, 80.0, 1.0 - smoothstep(0.1, 0.4, past))
	Body.pose_hands(man.skeleton, 1.0, 0.8)
	var goal := (at + Vector3(0.42, 1.42, 0.22)).lerp(hits, smoothstep(-0.14, 0.0, past)) if past < 0.0 else hits.lerp(at + Vector3(-0.62, 0.95, 0.25), smoothstep(0.0, 0.10, past))
	Limbs.reach(man, "L", goal, Vector3(0.4, -0.6, -0.5), smoothstep(-0.65, -0.35, past) * (1.0 - smoothstep(0.35, 0.8, past)))
	if past >= 0.0 and _once("crush"):
		measured["crush"] = absf(Limbs.fist(man, "L").distance_to(point) - KNUCKLES)
		_rest_v = [_arms_v[0].global_transform, _arms_v[1].global_transform]
		var n := _fx(point, 1.5)
		VFX._chips(n, 160, 1.6, Vector3(-0.5, 0.7, 0.6), 0.9, 10.0, 1.7, -4.0)
		VFX._streaks(n, 110, 0.9, Color(1.0, 0.74, 0.32), 12.0, 180.0, 0.03, 0.5, 3.0)
		VFX._ring(n, Color(1.0, 0.8, 0.45), 9.0, 0.45, 0.5, 0.05)
	if past >= 0.0:
		_burn(point, (t - CRUSH_AT - HOLD) * 2.8, 0.8)
		_lamp(2, point + Vector3(0.2, 0.3, 1.0), Color(1.0, 0.76, 0.42), (1.2 if _calm else 7.0) * exp(-(t - CRUSH_AT) * 3.5), 12.0)
		# one half over the lens, the other down the steps in front of him
		_tumble(_arms_v[0], _rest_v[0], past, Vector3(-2.6, 3.0, 3.2), Vector3(0.5, 0.3, 1.0), 1.5)
		_tumble(_arms_v[1], _rest_v[1], past, Vector3(0.75, 1.9, 2.5), Vector3(0.9, 0.1, 0.5), 0.9)
	_lamps[1].global_position = at + Vector3(0.9, 1.7, -1.1)
	var hit := exp(-(t - CRUSH_AT) * 6.0) * float(t >= CRUSH_AT)
	var u := t / _long()
	# close on him and the thing he is about to hit, then down with the pieces to the man under it
	var after := smoothstep(0.10, 0.58, past)
	var aim := (at + Vector3(0, 0.95, 0)).lerp(point, 0.42 if past < 0.0 else lerpf(0.42, 1.0, smoothstep(0.0, 0.15, past)))
	_shoot(THRONE_AT + Vector3(lerpf(-1.75, -1.35, u), lerpf(3.35, 3.0, u), lerpf(4.7, 4.2, u)), aim.lerp(THRONE_AT + Vector3(0.02, 2.95, 0.0), after), lerpf(24.0, 31.0 - 3.0 * smoothstep(0.7, 1.0, u), after) + 8.0 * sin(PI * after), 0.5 + 4.0 * hit)
	_glow(0.7)
	_trail(past < 0.0)
	_loop("wind", 0.8 * float(past < 0.0), 1.1)


## A piece of it: thrown, turning about its middle, one bounce on his terrace.
func _tumble(piece: Node3D, from: Transform3D, since: float, push: Vector3, axis: Vector3, turns: float) -> void:
	var low := THRONE_AT.y + 0.12
	var falls := (push.y + sqrt(push.y * push.y + 19.6 * maxf(0.01, from.origin.y - low))) / 9.8
	var a := minf(since, falls)
	var b := maxf(0.0, since - falls)
	var at := from.origin + push * a + Vector3(0, -4.9 * a * a, 0) + Vector3(push.x, 0, push.z) * 0.35 * (1.0 - exp(-b * 3.0)) / 3.0
	at.y = maxf(low, at.y) + 0.22 * absf(sin(minf(b * 9.0, PI))) * float(b > 0.0)
	piece.global_transform = Transform3D(Basis(axis.normalized(), TAU * turns * (a + 0.25 * (1.0 - exp(-b * 4.0)))) * from.basis, at)


func _enter_nothing() -> void:
	_night.color.a = 1.0


func _nothing(_t_: float, _dt: float) -> void:
	pass


# ---------------------------------------------------------------- the name

func _enter_title() -> void:
	titles.call("wordmark", 0.0, 0.0)
	var look := _look()
	if look:
		look.call("set_mood", "title", 0.001)
		if look.has_method("cine_end"):
			look.call("cine_end")
	_open_stage()


## Once. Then he says it.
func _title(t: float, _dt: float) -> void:
	titles.set("flare", 0.55 * (1.0 - smoothstep(0.0, 0.2, t)))
	titles.set("bars", 0.0)
	var home: Camera3D = G.camera
	if home == null or not is_instance_valid(home):
		return
	var to := home.get_camera_transform()
	var k := 1.0 - _ease_out(clampf(t / 1.6, 0.0, 1.0))
	cam.global_transform = to.translated(-to.basis.z * 0.4 * k * float(not G.settings.get("reduce_motion", false)))
	cam.fov = home.fov
	if _once("blow"):
		var stands := G.player.global_position if is_instance_valid(G.player) else _home
		_ground_ring(stands + Vector3(0, 0.03, 0.15), WHITE, 13.0)
