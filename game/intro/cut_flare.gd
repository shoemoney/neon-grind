extends "res://intro/cut_skate.gd"
## The cut that skates first, with more light in it: the company's name stands in the street and he rides through it, the street
## lights up as he passes, the board draws a ring that turns into the Baron's, and the jump is one long held breath. 38 seconds.
## Same story, same words, same order as cut_skate.gd; every shot not written here is that one's.

const CYAN := Color("19b5ff")
const PINK := Color("ff2e88")
const GOLD := Color(1.0, 0.66, 0.2)
const WHITE := Color(0.86, 0.95, 1.0)

# the card, in beats
const PUDDLE := 1.0 ## the wheels hit the water and the light runs up the board
const SPARK := 1.5 ## the diamond catches
const LANDS: Array = [2.0, 3.0, 4.0] ## when each of Card.WORDS is there, in the order they are read
const BREAK := 5.5 ## and all of it goes up in sparks
const TALL := 1.2
const AHEAD := 8.6 ## metres the name stands in front of him

const ARCHES := [2.4, -3.6, -9.2, -14.7, -20.2, -25.7, -31.2, -36.7, -42.2, -47.7] ## where the street has a frame of light over it
const SEEN := 5.0 ## metres before he is under one, it catches
const LANDS_AT := 2.0 * BEAT ## seconds into the flip shot that the wheels are down again
const HOOP := Vector3(95.0, 5.0, RAMP_Z) ## the ring of light before the throne
const HOOP_SIZE := 4.0
const SHINE_AT := Vector3(106.84, 6.7, RAMP_Z) ## the gold hoop over the gap, world/parks/heights.gd _halo()

var bursts: Array[float] = [] ## seconds at which light fills the picture. Never more than three in one second: tests/test_intro.gd
var _calm := false
var _name := Node3D.new() ## the company card, in the street
var _logo: MeshInstance3D
var _words: Array[MeshInstance3D] = []
var _frames: Array[MeshInstance3D] = []
var _tubes: Array[Material] = [] ## the colours of the frames, then the dark one
var _ring := MultiMeshInstance3D.new() ## a neon ring with three gaps: what the board draws, and what hangs before the throne
var _tails: Array[Node3D] = [] ## the light his board leaves in the air
var _shine := Node3D.new() ## its own shine: by itself the gold reads as brown against the night
var _nova: MeshInstance3D ## a star as large as a house
var _dust: GPUParticles3D ## what the name breaks into
var _shower: GPUParticles3D ## gold, off the horn
var _beams: Array[Node3D] = []
var _bat: Node3D
var _done: Dictionary = {} ## what has happened once in this shot
var _mid := Vector3.ZERO


func _init() -> void:
	super()
	T = preload("res://intro/timing_flare.gd")
	SCORE = "res://assets/music/intro_flare.ogg"
	duck = 9.0 # he has the room to himself while he speaks
	LENGTH = T.FIN * BEAT
	POP_AT = (T.DROP + 3.0) * BEAT + 0.26
	HORNS = (T.DROP + 8.0) * BEAT
	HIT = (T.DROP + 11.5) * BEAT + DOWN
	var run: float = T.RUN
	var d: float = T.DROP
	var wet := {"side": 1.0, "rain": 0.8, "key": [Color(1.0, 0.95, 0.9), 2.2], "rim": [Color(0.22, 0.72, 1.0), 5.0], "district": 0.8}
	var gold := {"side": 1.0, "rain": 0.2, "key": [Color(1.0, 0.88, 0.72), 3.8], "rim": [Color(0.22, 0.72, 1.0), 5.0], "ambient": 0.6}
	SHOTS = [
		[0.0, "wheels", "hero", {"side": 1.0, "rain": 0.6, "blur": 0.0, "key": [Color(1.0, 0.95, 0.9), 2.4], "rim": [Color(0.22, 0.72, 1.0), 6.0], "district": 1.0}, "hero"],
		[run * BEAT, "push", "hero", wet, "hero"],
		[(run + 2.0) * BEAT, "ollie", "hero", wet, "hero"],
		[(run + 4.0) * BEAT, "rail", "hero", wet, "hero"],
		[(run + 6.0) * BEAT, "tre", "hero", wet, "hero"],
		[T.THRONE * BEAT, "throne", "villain", {"side": 1.0, "rain": 0.45, "blur": 0.0, "key": [Color(1.0, 0.84, 0.6), 3.4], "rim": [Color(1.0, 0.3, 0.16), 3.0]}, "voss"],
		[T.JAW * BEAT, "jaw", "villain", {"side": 1.0, "blur": 0.05, "rain": 0.0}, "voss"],
		[T.GANG * BEAT, "drag", "silhouette", {"side": -1.0, "rain": 0.7, "rim": [Color(1.0, 0.18, 0.58), 6.0], "district": 0.0, "blur": 0.0}, "gang"],
		[(T.GANG + 2.0) * BEAT, "crew", "silhouette", {"side": -1.0, "rain": 0.7, "rim": [Color(1.0, 0.18, 0.58), 6.0], "district": 0.0, "blur": 0.04}, "gang"],
		[T.EDGE * BEAT, "foot", "silhouette", {"side": 1.0, "blur": 0.05, "rain": 0.6, "key": [Color(1.0, 0.95, 0.9), 0.7]}, "hero"],
		[d * BEAT, "fall", "hero", {"side": 1.0, "rain": 0.4, "key": [Color(1.0, 0.95, 0.9), 1.1], "rim": [Color(0.22, 0.72, 1.0), 3.0]}, "hero"],
		[(d + 1.0) * BEAT, "slope", "hero", {"rain": 0.6}, "hero"],
		[(d + 2.0) * BEAT, "lip", "hero", {"side": 1.0, "rain": 0.5, "key": [Color(1.0, 0.95, 0.9), 2.0]}, "hero"],
		[(d + 3.0) * BEAT, "flick", "hero", {"side": 1.0, "rain": 0.5, "blur": 0.05, "key": [Color(1.0, 0.95, 0.9), 3.0], "rim": [Color(0.22, 0.72, 1.0), 6.0]}, "hero"],
		[(d + 4.0) * BEAT, "sky", "hero", {"side": 1.0, "rain": 0.0, "blur": 0.0, "key": [Color(1.0, 0.93, 0.84), 3.0], "rim": [Color(0.22, 0.72, 1.0), 7.0], "district": 1.0}, "hero"],
		[(d + 7.0) * BEAT, "above_him", "villain", {"side": 1.0, "rain": 0.4, "key": [Color(1.0, 0.88, 0.72), 3.4], "rim": [Color(0.22, 0.72, 1.0), 6.0]}, "hero"],
		[(d + 8.0) * BEAT, "horns", "villain", gold, "hero"],
		[(d + 9.0) * BEAT, "trucks", "villain", gold, "hero"],
		[(d + 10.0) * BEAT, "snap", "villain", {"side": 1.0, "rain": 0.0, "key": [Color(1.0, 0.88, 0.72), 3.2], "rim": [Color(0.22, 0.72, 1.0), 5.0], "ambient": 0.6}, "hero"],
		[(d + 11.5) * BEAT, "landing", "hero", {"rain": 0.4, "key": [Color(1.0, 0.95, 0.9), 2.2], "rim": [Color(1.0, 0.7, 0.3), 5.0]}, "hero"],
		[T.LAP * BEAT, "lap", "villain", {"side": 1.0, "rain": 0.35, "blur": 0.03, "rim": [Color(1.0, 0.3, 0.2), 1.6], "ambient": 0.6}, "voss"],
		[T.AWAY * BEAT, "through", "hero", {"side": 1.0, "rain": 0.7, "key": [Color(0.8, 0.88, 1.0), 1.6], "rim": [Color(0.22, 0.72, 1.0), 6.0], "district": 0.8}, "hero"],
		[T.TITLE * BEAT, "title", "", {}, ""],
	]
	LINES.insert(3, [0.0, "intro_4", "SHOEMONEY", "That last one was personal.", 0.0, []]) # at the edge, over nothing
	for row: Array in LINES: # the same words, where this clock has them
		var said: Array = T.SAID[row[1]]
		row[0] = said[0]
		row[4] = said[1]
		row[5] = said[2]
	var pop: float = (run + 2.0) * BEAT + 0.80
	var rail: float = (run + 4.0) * BEAT + LOCK
	var tre: float = (run + 6.0) * BEAT
	var broke: float = (d + 10.0) * BEAT + OFF_AT
	SOUNDS = [
		[PUDDLE * BEAT - 0.01, "splash", 6.0, 0.9], [PUDDLE * BEAT + 0.02, "land_hard", -4.0, 1.1], [SPARK * BEAT, "grind_neon_start", 0.0, 0.7], [SPARK * BEAT + 0.01, "couple_short", -8.0, 0.6],
		[float(LANDS[0]) * BEAT, "land_metal", 0.0, 0.7], [float(LANDS[1]) * BEAT, "gauntlet_slam", 4.0, 0.7], [float(LANDS[1]) * BEAT + 0.01, "splash", 0.0, 0.7], [float(LANDS[2]) * BEAT, "land_metal", 0.0, 0.8],
		[BREAK * BEAT, "break_glass", 5.0, 0.8], [BREAK * BEAT + 0.01, "couple_short", -4.0, 0.7], [BREAK * BEAT + 0.12, "whoosh", 2.0, 0.8],
		[run * BEAT + 0.42, "push", 0.0, 1.0],
		[pop, "ollie", 3.0, 1.0], [rail - 0.02, "grind_neon_start", 1.0, 1.0], [rail, "grind_start", 2.0, 1.0],
		[tre + 0.32, "ollie", 3.0, 1.05], [tre + 0.42, "whoosh", 0.0, 0.6], [tre + 0.5, "flip", 1.0, 0.6], [tre + 1.18, "catch", 3.0, 0.9], [tre + LANDS_AT, "land_hard", 4.0, 1.0], [tre + 1.55, "whoosh", 2.0, 0.75],
		[T.THRONE * BEAT + BEAT, "explosion", -18.0, 1.3], [T.SAID.intro_2[0] + T.SAID.intro_2[2][0], "explosion", -18.0, 1.15],
		[T.JAW * BEAT - 0.01, "gauntlet_slam", 3.0, 0.6], [T.JAW * BEAT, "shield_clang", -8.0, 0.6],
		[T.GANG * BEAT + 0.02, "grind_start", -4.0, 0.7],
		[T.LIT * BEAT, "couple_short", -4.0, 0.7], [T.LIT * BEAT + 0.02, "grind_neon_start", -4.0, 0.6],
		[T.DROP * BEAT - 0.83, "board_clang", -9.0, 0.9],
		[d * BEAT - 0.02, "land_wood", 8.0, 0.8], [d * BEAT, "board_clang", -2.0, 0.8],
		[POP_AT - 0.01, "ollie", 9.0, 0.95], [POP_AT + 0.1, "flip", 5.0, 0.8], [(d + 4.0) * BEAT + 0.48, "catch", 8.0, 0.7], [(d + 7.0) * BEAT - 0.3, "whoosh", 0.0, 0.6],
		[HORNS - 0.02, "grind_neon_start", 7.0, 0.85], [HORNS + 0.01, "grind_start", 7.0, 0.75], [HORNS + 0.01, "shield_clang", -4.0, 0.8],
		[broke, "break_metal", 7.0, 0.8], [broke, "explosion", 2.0, 0.8], [broke + 0.02, "shield_clang", 0.0, 0.65], [broke + 0.02, "ollie", 4.0, 0.8],
		[HIT, "land_hard", 9.0, 0.85], [HIT, "gauntlet_slam", -2.0, 0.55], [HIT + 0.01, "land_wood", 8.0, 0.7],
		[T.LAP * BEAT + 0.66, "shield_clang", -3.0, 0.75], [T.LAP * BEAT + 0.66, "body_container", -4.0, 0.7], [T.LAP * BEAT + 0.67, "board_clang", -2.0, 0.6], [T.LAP * BEAT + 0.95, "shield_clang", -14.0, 1.0],
		[T.TITLE * BEAT - 0.02, "gauntlet_slam", 6.0, 0.6], [T.TITLE * BEAT, "grind_neon_start", 0.0, 0.7], [(T.TITLE + 1.0) * BEAT - 0.02, "gauntlet_slam", 8.0, 0.5], [(T.TITLE + 1.0) * BEAT, "couple_short", 0.0, 0.7],
		[(T.TITLE + 2.0) * BEAT - 0.01, "land_wood", 8.0, 0.9], [(T.TITLE + 2.0) * BEAT, "board_clang", 3.0, 0.9],
	]
	bursts = [SPARK * BEAT, float(LANDS[1]) * BEAT, BREAK * BEAT, broke, T.TITLE * BEAT, (T.TITLE + 1.0) * BEAT]


# ---------------------------------------------------------------- what is built for it

func _build() -> void:
	super()
	_calm = bool(G.settings.get("reduce_flash", false))
	titles.set("slam", 0.0 if G.settings.get("reduce_motion", false) else 0.55)
	_build_name()
	_build_street()
	_build_shine()
	var dash := MultiMesh.new()
	dash.transform_format = MultiMesh.TRANSFORM_3D
	dash.mesh = _pipe(_arc_points(TAU / 24.0, 4), 0.026, false)
	dash.instance_count = 24
	for i in 24:
		var turned := Basis(Vector3.BACK, TAU * i / 24.0)
		dash.set_instance_transform(i, Transform3D(turned if i % 8 > 0 else turned * Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO)) # three gaps, to see it turn
	_ring.multimesh = dash
	_ring.material_override = VFX._shader("neon", {"color": CYAN, "energy": 4.0})
	_ring.custom_aabb = AABB(Vector3(-1.2, -1.2, -1.2), Vector3(2.4, 2.4, 2.4))
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	for way: float in [-0.36, 0.36]:
		var at := Node3D.new()
		at.position = Vector3(0, 0.05, way)
		hero.add_child(at)
		_tails.append(VFX.trail(at, CYAN if way > 0.0 else PINK, 0.05, 1.1))
	_nova = MeshInstance3D.new()
	_nova.mesh = QuadMesh.new()
	_nova.material_override = VFX._shader("star", {"color": Color(1.0, 0.8, 0.45), "roll": 0.2, "fade": 0.0})
	_nova.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_nova)
	_dust = _emitter(3600, 1.5, Color(0.35, 0.78, 1.0), Vector3.ONE, Vector3(1, 0.12, 0), 60.0, 6.5, -3.0, Vector2(0.022, 0.12), 3.6)
	_dust.one_shot = true
	_dust.explosiveness = 1.0
	_from_the_letters(_dust.process_material as ParticleProcessMaterial)
	_shower = _emitter(420, 1.3, Color(1.0, 0.72, 0.28), Vector3(0.12, 0.05, 0.12), Vector3(0.8, 0.7, 0.25), 48.0, 7.5, -10.0, Vector2(0.026, 0.3), 3.4)
	for i in 4:
		_beams.append(_beam())
	# the big one's bat; the hand has it at one end and the street at the other
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("8f97a6")
	steel.metallic = 0.75
	steel.roughness = 0.32
	var club := CylinderMesh.new()
	club.top_radius = 0.018
	club.bottom_radius = 0.036
	club.height = 1.0
	var stick := MeshInstance3D.new()
	stick.mesh = club
	stick.material_override = Plain.tidy(steel)
	stick.rotation.x = PI * 0.5 # its thick end goes away along -z
	_bat = Node3D.new()
	_bat.add_child(stick)
	add_child(_bat)
	_away_with_it()


## Card.WORDS, over one another, as tall as a house: they are read top to bottom.
func _build_name() -> void:
	add_child(_name)
	_name.rotation.y = PI * 0.5 # to him who comes from the east
	_name.scale = Vector3.ONE * TALL
	var rows: Array = [[4.05, 1.0, WHITE], [2.05, 2.35, CYAN], [0.75, 1.0, WHITE]]
	for i in 3:
		var t := TextMesh.new()
		t.font = Kit.BOLD
		t.text = Card.WORDS[i].strip_edges()
		t.font_size = 96
		t.pixel_size = float(rows[i][1]) / 96.0
		t.depth = 0.12
		var m := StandardMaterial3D.new()
		m.albedo_color = Color.BLACK
		m.emission_enabled = true
		m.emission = [WHITE, Color("0a8dff"), WHITE][i]
		m.emission_energy_multiplier = 1.0
		var mi := MeshInstance3D.new()
		mi.mesh = t
		mi.material_override = Plain.tidy(m)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("home", Vector3(0, rows[i][0], 0))
		_name.add_child(mi)
		_words.append(mi)
	var q := QuadMesh.new()
	q.size = Vector2(2.3, 2.3)
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lm.albedo_texture = Card.LOGO
	_logo = MeshInstance3D.new()
	_logo.mesh = q
	_logo.material_override = Plain.tidy(lm)
	_logo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_logo.position = Vector3(0, 6.05, 0)
	_name.add_child(_logo)


## The sparks begin where the letters and the diamond were.
func _from_the_letters(pm: ParticleProcessMaterial) -> void:
	const MANY := 2048
	var rng := RandomNumberGenerator.new()
	rng.seed = 2089
	var points: PackedVector3Array = []
	for i in _words.size() + 1:
		var home := Vector3(0, 6.05, 0) if i == _words.size() else (_words[i].get_meta("home") as Vector3)
		var share: int = [560, 760, 420, 308][i]
		if i == _words.size():
			for k in share: # a diamond: wide at the shoulders, a point below
				var y := rng.randf_range(-0.95, 0.6)
				points.append(home + Vector3(rng.randf_range(-1.0, 1.0) * minf(1.0, (y + 0.95) * 0.95 + 0.05), y, 0))
			continue
		var tris := _words[i].mesh.get_faces()
		var sums: PackedFloat32Array = []
		var sum := 0.0
		for k in range(0, tris.size(), 3):
			sum += (tris[k + 1] - tris[k]).cross(tris[k + 2] - tris[k]).length()
			sums.append(sum)
		for k in share:
			if sums.is_empty():
				points.append(home)
				continue
			var t := mini(sums.bsearch(rng.randf() * sum), sums.size() - 1) * 3
			var u := sqrt(rng.randf())
			var v := rng.randf()
			points.append(home + tris[t] * (1.0 - u) + tris[t + 1] * u * (1.0 - v) + tris[t + 2] * u * v)
	var img := Image.create(MANY, 1, false, Image.FORMAT_RGBF)
	for k in MANY:
		var q := points[k] - Vector3(0, 3.3, 0)
		img.set_pixel(k, 0, Color(0.0, q.y, -q.x)) # turned as the name is
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	pm.emission_point_texture = ImageTexture.create_from_image(img)
	pm.emission_point_count = MANY


## Lit skins over the three hoops of the Halo, a hair thicker than the metal.
func _build_shine() -> void:
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.66, 0.25)
	gold.metallic = 0.8
	gold.roughness = 0.25
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.72, 0.18)
	gold.emission_energy_multiplier = 0.1
	gold = Plain.tidy(gold)
	# aside, how wide, how thick: six flat sides have to clear the round metal they skin
	for ring: Vector3 in [Vector3(0.0, 6.75, 0.245), Vector3(0.42, 7.3, 0.1), Vector3(-0.42, 7.3, 0.1)]:
		var line: PackedVector3Array = []
		for p: Vector3 in _arc_points(TAU, 72):
			line.append(Vector3(ring.x, p.x * ring.y, p.y * ring.y))
		var mi := MeshInstance3D.new()
		mi.mesh = _pipe(line, ring.z, true)
		mi.material_override = gold
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shine.add_child(mi)
	_shine.position = SHINE_AT
	add_child(_shine)


## Frames of neon over the avenue: dark until he comes.
func _build_street() -> void:
	for c: Color in [CYAN, PINK, GOLD]:
		_tubes.append(VFX._shader("neon", {"color": c, "energy": 3.4}))
	_tubes.append(VFX._shader("neon", {"color": Color(0.1, 0.12, 0.16), "energy": 0.25}))
	var line: PackedVector3Array = [Vector3(0, 0.05, -6.4)]
	for i in 7:
		var a := PI * 0.5 * i / 6.0
		line.append(Vector3(0, 4.4 + 1.3 * sin(a), -6.4 + 1.3 * (1.0 - cos(a))))
	for i in 7:
		var a := PI * 0.5 * i / 6.0
		line.append(Vector3(0, 4.4 + 1.3 * cos(a), 5.1 + 1.3 * sin(a)))
	line.append(Vector3(0, 0.05, 6.4))
	var one := _pipe(line, 0.055, false)
	for i in ARCHES.size():
		var mi := MeshInstance3D.new()
		mi.mesh = one
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(ARCHES[i], 0.0, STREET.z)
		add_child(mi)
		_frames.append(mi)


static func _arc_points(angle: float, steps: int) -> PackedVector3Array:
	var out: PackedVector3Array = []
	for i in steps + 1:
		var a := angle * i / steps
		out.append(Vector3(cos(a), sin(a), 0))
	return out


## A tube along `line`, six sides.
static func _pipe(line: PackedVector3Array, radius: float, _closed: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	for i in line.size():
		var along := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP).normalized()
		var other := along.cross(side)
		var row: Array = []
		for k in 7:
			var n := side * cos(TAU * k / 6.0) + other * sin(TAU * k / 6.0)
			row.append([line[i] + n * radius, n])
		rows.append(row)
	for i in rows.size() - 1:
		for k in 6:
			for v: Array in [rows[i][k], rows[i + 1][k], rows[i + 1][k + 1], rows[i][k], rows[i + 1][k + 1], rows[i][k + 1]]:
				st.set_normal(v[1])
				st.add_vertex(v[0])
	return st.commit()


func _emitter(amount: int, life: float, color: Color, box: Vector3, dir: Vector3, spread: float, speed: float, drop: float, size: Vector2, energy: float) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.direction = dir.normalized()
	pm.spread = spread
	pm.initial_velocity_min = speed * 0.25
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, drop, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	pm.color = color
	pm.color_ramp = VFX._life_ramp()
	var q := QuadMesh.new()
	q.size = size
	q.material = VFX._shader("streak", {"energy": energy, "near_fade": 2.6})
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.fixed_fps = 0
	p.emitting = false
	p.randomness = 0.6
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-20, -12, -20), Vector3(40, 30, 40))
	add_child(p)
	return p


## A searchlight in his gold, from the ground up.
func _beam() -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var a := TAU * i / 16.0
		var b := TAU * (i + 1) / 16.0
		var quad: Array = [[Vector3(cos(a) * 0.5, 0, sin(a) * 0.5), 0.0, a], [Vector3(cos(b) * 0.5, 0, sin(b) * 0.5), 0.0, b], [Vector3(cos(b) * 2.6, 60.0, sin(b) * 2.6), 1.0, b], [Vector3(cos(a) * 2.6, 60.0, sin(a) * 2.6), 1.0, a]]
		for j: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(Vector2(0.5, 0.08 + 0.92 * float(quad[j][1])))
			st.set_normal(Vector3(cos(quad[j][2]), 0, sin(quad[j][2])))
			st.add_vertex(quad[j][0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = VFX._shader("shaft", {"color": GOLD, "strength": 0.055})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _away_with_it() -> void:
	for n: Node3D in [_name, _ring, _nova, _bat, _shine]:
		n.visible = false
	for b in _beams:
		b.visible = false
	for f in _frames:
		f.visible = false
	for tail in _tails:
		tail.set("active", false)
		tail.set("_points", PackedVector3Array())
		tail.set("_ages", PackedFloat32Array())
	_dust.emitting = false
	_shower.emitting = false


func _cut(n: int) -> void:
	var falling := n > 0 and shot == n - 1 and str(SHOTS[n][1]) == "push" # he rides through it, over the cut
	if _tails.size() > 0:
		_away_with_it()
		_dust.visible = falling
		_shower.visible = false
	_done.clear()
	_sparks.amount_ratio = 1.0
	super(n)


func _once(what: String) -> bool:
	if _done.has(what):
		return false
	_done[what] = true
	return true


## All of it before the lens once, while the picture is still black.
func _parade(t: float) -> void:
	super(t)
	var on := _shown
	var here := cam.global_transform * Vector3(0, 0, -16.0)
	_name.visible = on
	_ring.visible = on
	_nova.visible = on
	_shine.visible = on
	_bat.visible = on
	_beams[0].visible = on
	_frames[0].visible = on
	_dust.visible = on
	_dust.emitting = on
	_shower.visible = on
	_shower.emitting = on
	for n: Node3D in [_name, _ring, _nova, _bat, _beams[0], _frames[0], _dust, _shower]:
		n.global_position = here
	_frames[0].material_override = _tubes[0]
	if on and _once("warm"):
		_ground_ring(here, CYAN, 4.0)
		_firework(here)
	if not on:
		_frames[0].position = Vector3(ARCHES[0], 0.0, STREET.z)
		_away_with_it()


# ---------------------------------------------------------------- pieces of light

## A ring that runs out over the ground, and what stands on it splashes.
func _ground_ring(at: Vector3, color: Color, size: float) -> void:
	var n := _fx(at, 1.2)
	VFX._ring(n, color, size, 0.55, 0.6, 0.05)
	VFX._ring(n, Color(0.85, 0.95, 1.0), size * 0.55, 0.34, 0.45, 0.09)
	VFX._splash_crown(n, 110, 0.5, 5.0)
	VFX._flash(n, color, 2.6, 7.0, 0.4)


func _firework(at: Vector3) -> void:
	var n := _fx(at, 2.4)
	for shell: Array in [[300, 1.9, Color(1.0, 0.7, 0.26), 26.0, 0.1, 1.1], [150, 1.4, Color(1.0, 0.9, 0.66), 14.0, 0.09, 0.6]]:
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.UP
		pm.spread = 180.0
		pm.initial_velocity_min = float(shell[3]) * 0.86
		pm.initial_velocity_max = shell[3]
		pm.damping_min = float(shell[3]) * 0.8
		pm.damping_max = float(shell[3]) * 0.95
		pm.gravity = Vector3(0, -3.2, 0)
		pm.color = shell[2]
		pm.color_ramp = VFX._life_ramp()
		var q := QuadMesh.new()
		q.size = Vector2(shell[4], shell[5])
		q.material = VFX._shader("streak", {"energy": 2.6, "near_fade": 2.2})
		var p := VFX._one_shot(n, pm, q, shell[0], shell[1])
		p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		p.explosiveness = 1.0
		p.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))


func _fx(at: Vector3, seconds: float) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	n.global_position = at
	get_tree().create_timer(seconds, false).timeout.connect(n.queue_free)
	return n


func _trail(on: bool) -> void:
	for tail in _tails:
		tail.set("active", on)


## Every frame he is coming up to is lit; the lamp hangs under the last one that caught.
func _light_street(x: float) -> void:
	var last := -1
	for i in _frames.size():
		var lit: bool = x < float(ARCHES[i]) + SEEN
		_frames[i].visible = true
		_frames[i].material_override = _tubes[i % 3 if lit else 3]
		if lit:
			last = i
	if last < 0:
		return
	if last != int(_done.get("frame", -1)):
		_done["frame"] = last
		_done["since"] = time
	var fresh := exp(-(time - float(_done["since"])) * (2.0 if _calm else 5.0))
	_lamp(1, Vector3(ARCHES[last], 3.4, STREET.z), [CYAN, PINK, GOLD][last % 3], 1.6 + (0.6 if _calm else 2.6) * fresh, 11.0)


## The star behind it all, `since` seconds after it went off.
func _burn(at: Vector3, since: float, size: float) -> void:
	_nova.visible = since >= 0.0
	_nova.global_position = at
	_nova.scale = Vector3.ONE * size * (0.55 + 0.45 * smoothstep(0.0, 0.12, since)) * (1.0 + 0.25 * since)
	var light := 0.8 * exp(-maxf(0.0, since) * 4.2) # he and his board stay to be seen
	(_nova.material_override as ShaderMaterial).set_shader_parameter("fade", light * (0.15 if _calm else 1.0))


# ---------------------------------------------------------------- the company, in the street

func _enter_wheels() -> void:
	_enter_ride(10.0 + 11.5 * _long(), "cruise", 1.2, 0.1)


## Four wheels, a puddle, and the light goes up the board, into the sky and along the street. Then the name comes down, a
## piece to a beat, and he goes through it.
func _wheels(t: float, dt: float) -> void:
	hero.call("act", "cruise", 1.2 + 0.7 * t, 0.1 + 0.012 * _noise.get_noise_1d(t * 140.0))
	var at := _ride(10.0 + 11.5 * (_long() - t), 0.0, dt)
	hero.call("pose", dt)
	var b := t / BEAT
	var up := smoothstep(PUDDLE, SPARK, b)
	_glow(up)
	if b >= PUDDLE and _once("puddle"):
		VFX.burst(at + Vector3(-0.35, 0.02, 0.0), "shockwave")
	# the name stands before him and does not come nearer, until it breaks
	var gone := b >= BREAK
	if not gone:
		_mid = Vector3(at.x - AHEAD, _ground, STREET.z + 0.9)
	_name.global_position = _mid
	_name.visible = b >= SPARK and not gone
	var lit := 0.0
	var since := t - SPARK * BEAT
	if since >= 0.0:
		lit = smoothstep(0.0, 0.5, since) if _calm else (0.8 if since < 0.05 else (0.35 if since < 0.11 else 1.0))
	(_logo.material_override as StandardMaterial3D).albedo_color = Color(0.72 * lit, 0.72 * lit, 0.72 * lit, minf(1.0, lit * 2.0))
	_logo.scale = Vector3.ONE * (1.0 + 0.35 * exp(-maxf(0.0, since) * 9.0))
	var shock := 0.0
	for i in 3:
		var down: float = t - float(LANDS[i]) * BEAT
		var w := _words[i]
		var near := 1.0 - clampf(1.0 + down / 0.14, 0.0, 1.0) # it comes from this side of the picture into its own place
		var still := bool(G.settings.get("reduce_motion", false))
		w.visible = down >= (0.0 if still else -0.14)
		w.position = (w.get_meta("home") as Vector3) + Vector3(0, 0, 0.0 if still else (5.0 if i < 2 else 2.0) * near * near)
		var hit := exp(-maxf(0.0, down) * 11.0) * float(down >= 0.0)
		w.scale = Vector3(1.0 + 0.1 * hit, 1.0 - 0.22 * hit, 1.0)
		(w.material_override as StandardMaterial3D).emission_energy_multiplier = (1.0 if i == 1 else 0.8) * (smoothstep(-0.05, 0.4, down) if _calm else 0.55 + 0.45 * smoothstep(-0.1, 0.0, down) + 0.8 * hit)
		shock += hit * (1.6 if i == 1 else 0.6)
		if down >= 0.0 and _once("word%d" % i):
			if i == 1:
				_ground_ring(_mid + Vector3(0.4, 0.05, 0), CYAN, 15.0)
				VFX._splash_crown(_fx(_mid + Vector3(0.6, 0.05, 0), 1.2), 260, 0.75, 9.0)
			else:
				VFX._splash_crown(_fx(_mid + Vector3(0.3, 0.05, 0), 1.0), 50, 0.45, 3.4)
	if gone and _once("break"):
		_dust.scale = Vector3.ONE * TALL
		_dust.global_position = _mid + Vector3(0, 3.3 * TALL, 0)
		_dust.visible = true
		_dust.restart()
		_dust.emitting = true
	var after := exp(-(t - BREAK * BEAT) * 5.0) * float(gone)
	if since >= 0.0:
		_lamp(0, _mid + Vector3(1.6, 1.9, 0), CYAN, (2.6 + (0.0 if _calm else 1.0) * shock) * lit * float(not gone) + (1.0 if _calm else 4.5) * after, 17.0)
	# from the wheels round to behind him in one go, as the light runs ahead
	var turn := smoothstep(0.0, 1.0, clampf((b - PUDDLE - 0.3) / 0.85, 0.0, 1.0))
	var a := lerpf(deg_to_rad(128.0), deg_to_rad(33.0), turn)
	var far := lerpf(1.16, 1.95, turn) + 0.10 * maxf(0.0, b - 2.0)
	var eye := at + Vector3(cos(a) * far, lerpf(0.12, 0.2, turn), sin(a) * far)
	var to := (at + Vector3(0.0, 0.2, 0.0)).lerp(Vector3(at.x - AHEAD, _ground + 3.0, STREET.z + 0.75), smoothstep(0.35, 1.0, turn))
	_shoot(eye, to, lerpf(50.0, 64.0, turn), 0.5 + 1.8 * exp(-maxf(0.0, b - PUDDLE) * 5.0) * float(b >= PUDDLE) + 1.2 * shock)
	_light_street(at.x)
	_loop("roll_wet", 1.6, 0.9 + 0.1 * t / _long())
	_loop("roll_asphalt", 1.3, 0.95 + 0.1 * t / _long())
	_loop("roll_wood", 0.5, 1.1)
	_loop("wind", 0.4)


## The board's own light, 0..1 of what it can.
func _glow(k: float) -> void:
	var board: Node = hero.get("visual").get("board")
	var strips: Array = board.get("_glow_materials")
	(strips[0] as StandardMaterial3D).emission_energy_multiplier = 0.12 + 1.5 * k
	(strips[2] as StandardMaterial3D).emission_energy_multiplier = 0.56 + 2.6 * k
	(board.get("_light") as OmniLight3D).light_energy = 0.056 + 0.5 * k


# ---------------------------------------------------------------- the street

func _enter_push() -> void:
	_enter_ride(10.0, "push", 0.72, 0.04)


## Behind his heel, through what is left of the name, and the street comes on over him.
func _push(t: float, dt: float) -> void:
	hero.call("act", "push", 0.72 + t, 0.04)
	var at := _ride(10.0 - (PACE - 1.0) * t - 1.4 * t * t, 0.0, dt)
	hero.call("pose", dt)
	var u := t / _long()
	titles.set("bars", smoothstep(0.0, 0.6, t))
	_shoot(at + Vector3(2.0, 0.24, 1.0).lerp(Vector3(1.75, 0.3, 0.75), u), at + Vector3(-1.4, 1.15, -0.15), 76.0, 1.0)
	_glow(1.0)
	_light_street(at.x)
	_trail(true)
	_loop("roll_wet", 1.4, 1.0 + 0.15 * u)
	_loop("roll_asphalt", 1.1, 1.0 + 0.15 * u)
	_loop("wind", 0.5)


func _ollie(t: float, dt: float) -> void:
	super(t, dt)
	_light_street(hero.global_position.x)
	_trail(true)


func _rail(t: float, dt: float) -> void:
	super(t, dt)
	_trail(true)
	for f in _frames:
		f.visible = true
		f.material_override = _tubes[_frames.find(f) % 3]
	var on := t - LOCK
	if on >= 0.0:
		_shower.visible = true
		_shower.emitting = on < 0.12
		_shower.global_position = _sparks.global_position


## Seconds of the flip that have gone by, `t` seconds into the shot: quick off the ground, nearly still at the top, quick down.
func _flip_time(t: float) -> float:
	if t < 0.32:
		return (t - 0.32) * 0.95
	if t > LANDS_AT:
		return TRE_DOWN - TRE + (t - LANDS_AT)
	var k := (t - 0.32) / (LANDS_AT - 0.32)
	return (TRE_DOWN - TRE) * (0.36 * k + 0.64 * (0.5 + 4.0 * pow(k - 0.5, 3.0)))


## Fast, slow, fast. The board goes round and draws a ring in the air; he rides out of it, and we go in.
func _tre(t: float, dt: float) -> void:
	var mine := _flip_time(t)
	var was := _flip_time(maxf(0.0, t - dt))
	var step := maxf(0.0, mine - was)
	var k := clampf(mine / (TRE_DOWN - TRE), 0.0, 1.0)
	if k > 0.0 and not _popped:
		_popped = true
		hero.call("pop", 1.0)
	if k >= 1.0 and not _landed:
		_landed = true
		hero.call("land", 6.0)
	hero.set("flip_kind", "treflip" if k > 0.02 and k < 0.9 else "")
	hero.set("flip_t", clampf(k / 0.88, 0.0, 1.0))
	var past := mine - (TRE_DOWN - TRE)
	hero.call("act", "tre_flip", TRE + mine, 0.06 + 0.16 * smoothstep(0.0, 0.08, past) * (1.0 - smoothstep(0.1, 0.4, past)))
	var at := _ride(-24.6 - PACE * mine, 4.0 * 0.8 * k * (1.0 - k), step)
	hero.call("pose", maxf(step, dt * 0.25))
	var top := Vector3(-24.6 - PACE * 0.5 * (TRE_DOWN - TRE), _ground + 0.86, STREET.z)
	var slow := smoothstep(0.3, 0.55, t) * (1.0 - smoothstep(1.1, LANDS_AT, t))
	var into := smoothstep(LANDS_AT - 0.1, _long() - 0.04, t)
	# the lens comes round low while time stands, then goes for the ring
	var street := Vector3(at.x, _ground, at.z)
	var early := smoothstep(0.1, 0.9, t)
	var beside := (street + Vector3(-1.25, 0.2, 2.1)).lerp(top + Vector3(-0.8, -0.45, 2.75), early)
	var eye := beside.lerp(top + Vector3(0.0, 0.05, 2.75), into)
	var look_at_ := (street + Vector3(-0.05, 0.85, 0.0)).lerp(top + Vector3(0, 0.22, 0), early).lerp(top, into)
	var hit := exp(-maxf(0.0, past) * 12.0) * float(k >= 1.0)
	_shoot(eye, look_at_, 62.0, 0.5 * (1.0 - slow) * (1.0 - into) + 1.4 * hit)
	# it is drawn where the board is, flat; then it stands up and turns to us
	var drawn := smoothstep(0.42, 1.15, t)
	_ring.visible = drawn > 0.0
	_ring.multimesh.visible_instance_count = int(round(24.0 * drawn))
	var stands := smoothstep(LANDS_AT - 0.25, _long() - 0.25, t)
	var flat := Basis(Vector3.RIGHT, deg_to_rad(-72.0) * (1.0 - stands))
	_ring.global_transform = Transform3D(flat * Basis(Vector3.BACK, _turning(t)) * Basis.from_scale(Vector3.ONE * lerpf(0.52, 1.06, stands)), (at + Vector3(0, 0.12, 0)).lerp(top, smoothstep(0.55, 1.2, t)))
	_tint(CYAN, 2.2)
	_light_street(at.x)
	_trail(true)
	_loop("roll_wet", 1.2 if k <= 0.0 or k >= 1.0 else 0.0, 1.05)
	_loop("wind", 0.6 - 0.35 * slow, 1.0 - 0.4 * slow)


## The ring turns at one speed through the cut: radians, by the film's clock.
func _turning(_t_: float) -> float:
	return (time - T.THRONE * BEAT) * (1.2 if G.settings.get("reduce_motion", false) else 3.4)


func _tint(color: Color, energy: float) -> void:
	var m := _ring.material_override as ShaderMaterial
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("energy", energy)


# ---------------------------------------------------------------- the ones in his way

## Through the ring, and up to him: the crane starts where the board's ring filled the picture.
func _throne(t: float, dt: float) -> void:
	super(t, dt)
	var u := _ease_out(clampf(t / (0.92 * _long()), 0.0, 1.0))
	u = lerpf(u, t / _long(), 0.45)
	var at := voss.global_position
	_ring.visible = true
	_ring.multimesh.visible_instance_count = 24
	_ring.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.BACK, _turning(t)) * Basis.from_scale(Vector3.ONE * HOOP_SIZE), HOOP)
	_tint(CYAN.lerp(GOLD, smoothstep(0.05, 0.45, t)), 2.0)
	var eye := Vector3(83.6, 5.0, RAMP_Z).lerp(Vector3(98.2, 3.7, RAMP_Z + 0.3), u) + Vector3(0, 1.5 * sin(PI * clampf(u * 1.05, 0.0, 1.0)), 0)
	_shoot(eye, HOOP.lerp(Vector3(at.x, at.y + 2.55, RAMP_Z), smoothstep(0.0, 0.5, u)), lerpf(56.0, 34.0, smoothstep(0.35, 1.0, u)), 0.15)
	for i in _beams.size():
		var side: float = [-1.0, 1.0, -1.0, 1.0][i]
		var b := _beams[i]
		b.visible = true
		b.global_position = Vector3(121.0 + 9.0 * float(i / 2), 0.5, RAMP_Z + side * (9.0 + 8.0 * float(i / 2)))
		b.rotation = Vector3(-side * (0.42 - 0.36 * smoothstep(0.0, 0.9, t / _long()) + 0.12 * sin(t * 1.3 + i)), 0, 0.1)
	var word: float = T.SAID.intro_2[0] + T.SAID.intro_2[2][0] - T.THRONE * BEAT # "then the sky"
	for n in 3:
		if t >= [BEAT, word, word + BEAT][n] and _once("sky%d" % n):
			_firework(Vector3(150.0, [27.0, 25.0, 30.0][n], RAMP_Z + [-15.0, 13.0, -9.0][n]))


## The word lands on the cut; the gold answers with a glint when he shuts it.
func _jaw(t: float, dt: float) -> void:
	super(t, dt)
	cam.fov *= 1.0 + 0.1 * exp(-t * 12.0)
	var since := t - 0.86
	_nova.visible = since >= 0.0
	_nova.global_position = voss.call("head") + Vector3(-0.19, -0.06, 0.0)
	_nova.scale = Vector3.ONE * 0.34
	(_nova.material_override as ShaderMaterial).set_shader_parameter("fade", (0.2 if _calm else 0.8) * exp(-maxf(0.0, since) * 6.0))


const DRAGS := 2 ## which of them


func _enter_drag() -> void:
	for i in gang.size():
		var g := gang[i]
		g.visible = true
		g.play_action("")
		if Moves.ready():
			Moves.stop(g, 0.0)
		g.rotation.y = 0.0
		g.global_position = HOG_MOUTH + Vector3([1.5, -1.25, 0.0, -2.4, 2.6][i], 0, [1.5, 1.1, 0.0, 2.3, 2.6][i])
		_necks[i].swing = 0.0
		_necks[i].yaw = 0.0
		_necks[i].tilt = 0.0
		_necks[i].pitch = 0.0
		for k in 10 + 3 * i:
			g.locomotion(_steps(i), 1.0 / 15.0)
			g.advance(1.0 / 15.0)
	_bat.visible = true
	_lamp(0, HOG_MOUTH + Vector3(1.2, 1.6, -2.6), PINK, 0.9, 5.0)
	_lamp(1, HOG_MOUTH, Color(1.0, 0.66, 0.34), 1.2, 3.0)


func _steps(i: int) -> float:
	return [1.05, 1.12, 1.0, 1.1, 1.15][i]


## Boots, and what one of them pulls along behind him. No faces yet.
func _drag(t: float, dt: float) -> void:
	for i in gang.size():
		var g := gang[i]
		g.global_position.z -= _steps(i) * dt
		g.locomotion(_steps(i), dt)
		if dt > 0.0:
			g.advance(dt)
	var man := gang[DRAGS]
	var hand := _bone(man, "hand.R")
	var floor_ := HOG_MOUTH.y + 0.035
	var high := maxf(0.05, hand.y - floor_)
	var long := maxf(1.02, high + 0.05)
	var tip := Vector3(hand.x + 0.2 + 0.05 * sin(t * 5.0), floor_, hand.z + sqrt(long * long - high * high) + 0.02)
	_bat.global_position = (hand + tip) * 0.5
	_bat.look_at(tip, Vector3.UP)
	_bat.scale = Vector3(1.0, 1.0, long)
	_sparks.emitting = true
	_spray.emitting = true
	_sparks.global_position = tip
	_spray.global_position = tip
	_lamps[1].global_position = tip + Vector3(0.1, 0.12, 0.1)
	_lamps[1].light_energy = 1.4 + 1.0 * _noise.get_noise_1d(t * 90.0)
	var u := t / _long()
	var at := man.global_position
	_shoot(Vector3(at.x + lerpf(2.05, 1.75, u), HOG_MOUTH.y + 0.13, at.z + lerpf(-0.75, 0.0, u)), Vector3(hand.x * 0.5 + tip.x * 0.5, HOG_MOUTH.y + 0.42, tip.z - 0.22), 44.0, 0.4)
	_loop("grind", 0.75, 1.35)
	_loop("wind", 0.25)


## Two of them do something, each on a beat; the weapon lights in the breath before "and my parking space".
func _crew(t: float, dt: float) -> void:
	if t >= BEAT - 0.35 and _once("first"):
		_act_out(2, "taunt")
	var word: float = T.LIT * BEAT - float(SHOTS[shot][0])
	if t >= word - 0.3 and _once("second"):
		_act_out(3, "swing_b")
	super(t + maxf(0.0, 4.0 - _long()) * smoothstep(0.0, 1.0, t / _long()), dt)
	var since := t - word
	var lit := clampf(smoothstep(0.0, 0.4, since) if _calm else (0.0 if since < 0.0 else (0.8 if since < 0.05 else (0.2 if since < 0.12 else 1.0))), 0.0, 1.0)
	_light_blade(7.0 * lit)
	_blade_light.light_energy = 2.6 * lit
	var u := _ease(t / _long())
	var x := lerpf(2.9, -1.35, u)
	_shoot(HOG_MOUTH + Vector3(x, 1.02, -3.7), HOG_MOUTH + Vector3(x * 0.75 - 0.3, 1.36, -1.6), 50.0, 0.2)
	if lit > 0.5:
		_loop("grind_neon", 0.18, 0.5)


func _act_out(i: int, what: String) -> void:
	if Moves.ready():
		Moves.stop(gang[i], 0.2)
	gang[i].play_action(what)


# ---------------------------------------------------------------- the ramp

func _slope(t: float, dt: float) -> void:
	super(t, dt)
	_trail(true)


func _enter_flick() -> void:
	_seat_voss(180.0) # his horn is where the jump goes
	super()


func _flick(t: float, dt: float) -> void:
	super(t, dt)
	_trail(true)


const SKY_CATCH := 0.48 ## seconds into the shot that his feet have the board


func _enter_sky() -> void:
	_shine.visible = true
	_seat_voss(180.0)
	voss.get("hands").set("rest_r", 1.0)
	_ready_hero("kickflip", GRAB_FROM, 0.0, true)
	_lamp(0, hero.global_position, Color(1.0, 0.95, 0.9), 1.0, 5.0)
	_glow(1.0)


## One picture, held: him, and all of the city he is doing it for.
func _sky(t: float, dt: float) -> void:
	var rate := 0.24
	if t < SKY_CATCH:
		var own := GRAB_FROM + 0.27 * t
		var f := clampf((own - 1.967) / 0.333, 0.0, 1.0)
		hero.set("flip_kind", "kickflip" if f < 1.0 else "")
		hero.set("flip_t", f)
		hero.call("act", "kickflip", own)
	else: # he takes hold of it and lets the city look
		var held := t - SKY_CATCH
		hero.set("flip_kind", "")
		var tuck := smoothstep(0.0, 0.55, held) * (1.0 - smoothstep(_long() - 0.35, _long(), t))
		hero.call("act", "ollie", 1.93 + 0.08 * held, 0.40 * tuck, {1: Vector3(16.0 * tuck, 0, 0), 2: Vector3(6.0 * tuck, -14.0 * tuck, 0), 4: Vector3(-14.0 * tuck, 0, 0), 5: Vector3(0, 0, 34.0 * tuck), 11: Vector3(0, 0, -30.0 * tuck)})
	_move_voss(dt, 0.0)
	var at := _fly(dt, rate)
	hero.call("pose", dt * 0.45)
	_lamps[0].global_position = at + Vector3(0.6, 0.7, 2.2)
	# from behind him, the gold hoop round him like a halo; then the lens comes along his side and the city opens
	var u := smoothstep(0.0, 1.0, t / _long())
	var a := deg_to_rad(lerpf(7.0, 58.0, u))
	var far := lerpf(3.9, 2.7, u)
	_shoot(at + Vector3(cos(a) * far, lerpf(-0.55, -0.7, u), sin(a) * far), at + Vector3(-0.5, lerpf(0.75, 0.95, u), 0.0), lerpf(70.0, 60.0, u), 0.12)
	_trail(true)
	for n in 2:
		if t >= (0.35 + n) * BEAT and _once("sky%d" % n):
			_firework([Vector3(40.0, 26.0, -104.0), Vector3(66.0, 34.0, -128.0)][n])
	_loop("wind", 0.35, 0.45)


func _enter_horns() -> void:
	super()
	_glow(0.25) # the gold is what shines here, and his board stays a board


func _enter_trucks() -> void:
	super()
	_glow(0.1)


func _enter_snap() -> void:
	super()
	_glow(0.4)


func _horns(t: float, dt: float) -> void:
	super(t, dt)
	_rain_gold(0.8)


func _trucks(t: float, dt: float) -> void:
	super(t, dt)
	_rain_gold(0.4)
	_trail(false)
	_sparks.amount_ratio = 0.45
	_lamps[0].light_energy *= 0.45


func _rain_gold(k: float) -> void:
	_shower.visible = true
	_shower.emitting = true
	_shower.amount_ratio = k
	_sparks.amount_ratio = 1.0
	_shower.global_position = hero.global_position + Vector3(0.24, 0.04, 0.0)
	_trail(true)


## It goes on the beat, and the light in it goes with it.
func _snap(t: float, dt: float) -> void:
	super(t, dt)
	var since := t - OFF_AT
	if since < 0.0:
		_rain_gold(1.0)
	else:
		_shower.visible = true
		_shower.emitting = false
		_trail(true)
		var root: Vector3 = voss.call("broken_at")
		_burn(root + Vector3(0.7, 0.2, -1.6), since, 6.5)
		if _once("burst"):
			_blaze(root)
		_lamp(2, root + Vector3(0.5, 0.6, -0.6), Color(1.0, 0.72, 0.36), (1.5 if _calm else 9.0) * exp(-since * 3.0), 16.0)


func _blaze(at: Vector3) -> void:
	var n := _fx(at + Vector3(0.4, 0.0, -0.9), 2.4)
	VFX._chips(n, 130, 1.6, Vector3(0.3, 0.8, -0.2), 0.95, 12.0, 1.6, -4.0)
	VFX._streaks(n, 130, 1.3, Color(1.0, 0.76, 0.34), 13.0, 180.0, 0.035, 0.6, 2.8)
	VFX._ring(n, Color(1.0, 0.78, 0.42), 16.0, 0.6, 0.5, 0.05)


## Down, with all that light behind him.
func _landing(t: float, dt: float) -> void:
	super(t, dt)
	var since := t + 1.0 * BEAT
	var root: Vector3 = _horn_top(0.86)
	_burn(root + Vector3(1.2, 0.2, 0.0), 0.1 + t * 0.6, 10.0)
	_lamp(2, root + Vector3(-0.8, 0.6, 0.0), Color(1.0, 0.72, 0.36), (1.5 if _calm else 7.0) * exp(-since * 0.9), 18.0)
	_trail(true)
	if _once("fall"):
		_blaze(root)
	if t >= DOWN and _once("down"):
		var n := _fx(hero.global_position, 1.2)
		VFX._ring(n, Color(1.0, 0.85, 0.6), 7.0, 0.45, 0.5, 0.06)
		VFX._streaks(n, 60, 0.6, Color(1.0, 0.8, 0.45), 6.0, 70.0, 0.02, 0.3, 2.6)


## The lens never stands while he holds the horn: round him and in, and it is nearest when he looks up.
func _lap(t: float, dt: float) -> void:
	super(t, dt)
	var u := _ease(t / _long())
	var hit := exp(-(t - HORN_AT) * 6.0) * float(t >= HORN_AT)
	_shoot(THRONE_AT + Vector3(lerpf(1.55, -0.85, u), lerpf(2.1, 2.7, u), lerpf(5.7, 3.9, u)), THRONE_AT + Vector3(-0.05, lerpf(2.15, 2.5, u), 0), lerpf(39.0, 33.0, u), 0.12 + 0.7 * hit)
	_lamps[1].light_energy = 1.7 + 0.5 * sin(t * 2.2) # the city goes by on his gold


# ---------------------------------------------------------------- home

func _through(t: float, dt: float) -> void:
	super(t, dt)
	cam.fov *= lerpf(0.68, 1.0, smoothstep(0.6, 2.4, t)) # nearer to him while he speaks
	_glow(1.0)
	_trail(true)


func _enter_title() -> void:
	super()
	_done.clear()


## Two blows, each with its ring over the wet ground, then the board: that is his full stop.
func _title(t: float, dt: float) -> void:
	super(t, dt)
	titles.set("flare", 0.45 * (1.0 - smoothstep(0.0, 0.16, t)))
	var stands := G.player.global_position if is_instance_valid(G.player) else _home
	for n in 2:
		if t >= n * BEAT and _once("blow%d" % n):
			_ground_ring(stands + Vector3(0, 0.03, 0.15), [WHITE, CYAN][n], [7.0, 11.0][n])
	var still := bool(G.settings.get("reduce_motion", false))
	if not still:
		cam.fov *= 1.0 - 0.035 * exp(-t * 8.0) - (0.05 * exp(-(t - BEAT) * 8.0) if t >= BEAT else 0.0)
	var visual: Variant = _main().get("visual")
	var board: Variant = visual.get("board") if visual is Node else null
	if board is Node3D:
		var tap := 2.0 * BEAT
		var up := smoothstep(tap - 0.3, tap - 0.12, t) * (1.0 - smoothstep(tap - 0.07, tap, t))
		(board as Node3D).global_position.y += 0.07 * up
	if t >= 2.0 * BEAT and _once("tap"):
		VFX._splash_crown(_fx(stands + Vector3(0.28, 0.03, 0.05), 0.9), 26, 0.35, 2.2)
		VFX._ring(_fx(stands + Vector3(0.28, 0.03, 0.05), 0.9), WHITE, 1.8, 0.35, 0.4, 0.08)


func _ambience() -> void:
	super()
	if SHOTS[shot][1] == "sky":
		Sfx.set_loop("rain", 0.05)
		Sfx.set_loop("city", 0.0)
