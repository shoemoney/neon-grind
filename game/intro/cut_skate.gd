extends "res://intro/film.gd"
## The cut that skates first: he is on the board from the first frame, and the camera and the board do the moving. 35 seconds.
## Voss sits, the Razorbacks stand; whoever cannot act does not have to.

const STREET := Vector3(0.0, 0.0, -60.0) ## the wet avenue south of Neon Row; he rides it westward
const RAIL := [Vector3(-23.5, 1.4, -46.7), Vector3(-40.5, 1.4, -46.7)] ## a real one: if the parks owner moves it, move this
const HOME_LINE := Vector3(11.84, 0.15, 13.9) ## the lens of the last shot; he comes at it across the plaza
const Gear := preload("res://ai/gear.gd")
const Plain := preload("res://look/plain.gd")
const PACE := 8.2 ## metres a second through the city
const LOCK := 0.28 ## seconds into its shot that the trucks take the rail
const DOWN := 0.333 ## seconds into the last shot of the jump that the wheels are on wood
const OLLIE := 1.8135 ## the pops and landings in his takes
const OLLIE_DOWN := 2.2427
const TRE := 2.5667
const TRE_DOWN := 3.0573

var _tube := MeshInstance3D.new() ## the light in the rail
var _blade := MeshInstance3D.new() ## the fourth man's weapon
var _blade_light := OmniLight3D.new()
var _ground := 0.0


func _init() -> void:
	super()
	T = preload("res://intro/timing_skate.gd")
	SCORE = "res://assets/music/intro_skate.ogg"
	before = 0.2
	duck = 7.0
	LENGTH = T.FIN * BEAT
	POP_AT = (T.DROP + 3.0) * BEAT + 0.26
	HORNS = (T.DROP + 6.0) * BEAT
	HIT = (T.DROP + 9.0) * BEAT + DOWN
	var run: float = T.RUN
	var wet := {"side": 1.0, "rain": 0.8, "key": [Color(1.0, 0.95, 0.9), 2.2], "rim": [Color(0.22, 0.72, 1.0), 5.0], "district": 0.8}
	var gold := {"side": 1.0, "rain": 0.2, "key": [Color(1.0, 0.88, 0.72), 3.8], "rim": [Color(0.22, 0.72, 1.0), 5.0], "ambient": 0.6}
	SHOTS = [
		[0.0, "wheels", "hero", {"side": 1.0, "rain": 0.6, "key": [Color(1.0, 0.95, 0.9), 2.4], "rim": [Color(0.22, 0.72, 1.0), 6.0], "district": 1.0}, "hero"],
		[run * BEAT, "push", "hero", wet, "hero"],
		[(run + 2.0) * BEAT, "ollie", "hero", wet, "hero"],
		[(run + 4.0) * BEAT, "rail", "hero", wet, "hero"],
		[(run + 6.0) * BEAT, "tre", "hero", wet, "hero"],
		[T.THRONE * BEAT, "throne", "villain", {"side": 1.0, "rain": 0.45, "key": [Color(1.0, 0.84, 0.6), 3.4], "rim": [Color(1.0, 0.3, 0.16), 3.0]}, "voss"],
		[T.JAW * BEAT, "jaw", "villain", {"side": 1.0, "blur": 0.05, "rain": 0.0}, "voss"],
		[T.GANG * BEAT, "crew", "silhouette", {"side": -1.0, "rain": 0.7, "rim": [Color(1.0, 0.18, 0.58), 6.0], "district": 0.0, "blur": 0.04}, "gang"],
		[T.EDGE * BEAT, "foot", "silhouette", {"side": 1.0, "blur": 0.05, "rain": 0.6, "key": [Color(1.0, 0.95, 0.9), 0.7]}, "hero"],
		[T.DROP * BEAT, "fall", "hero", {"side": 1.0, "rain": 0.4, "key": [Color(1.0, 0.95, 0.9), 1.1], "rim": [Color(0.22, 0.72, 1.0), 3.0]}, "hero"],
		[(T.DROP + 1.0) * BEAT, "slope", "hero", {"rain": 0.6}, "hero"],
		[(T.DROP + 2.0) * BEAT, "lip", "hero", {"side": 1.0, "rain": 0.5, "key": [Color(1.0, 0.95, 0.9), 2.0]}, "hero"],
		[(T.DROP + 3.0) * BEAT, "flick", "hero", {"side": 1.0, "rain": 0.5, "blur": 0.05, "key": [Color(1.0, 0.95, 0.9), 3.0], "rim": [Color(0.22, 0.72, 1.0), 6.0]}, "hero"],
		[(T.DROP + 4.0) * BEAT, "grab", "hero", {"side": 1.0, "rain": 0.0, "blur": 0.07, "key": [Color(1.0, 0.95, 0.9), 1.7], "rim": [Color(0.22, 0.72, 1.0), 3.0]}, "hero"],
		[(T.DROP + 5.0) * BEAT, "above_him", "villain", {"side": 1.0, "rain": 0.4, "key": [Color(1.0, 0.88, 0.72), 3.4], "rim": [Color(0.22, 0.72, 1.0), 6.0]}, "hero"],
		[(T.DROP + 6.0) * BEAT, "horns", "villain", gold, "hero"],
		[(T.DROP + 7.0) * BEAT, "trucks", "villain", gold, "hero"],
		[(T.DROP + 8.0) * BEAT, "snap", "villain", {"side": 1.0, "rain": 0.0, "key": [Color(1.0, 0.88, 0.72), 3.2], "rim": [Color(0.22, 0.72, 1.0), 5.0], "ambient": 0.6}, "hero"],
		[(T.DROP + 9.0) * BEAT, "landing", "hero", {"rain": 0.4, "key": [Color(1.0, 0.95, 0.9), 2.2], "rim": [Color(0.22, 0.72, 1.0), 3.4]}, "hero"],
		[T.LAP * BEAT, "lap", "villain", {"side": 1.0, "rain": 0.35, "blur": 0.03, "rim": [Color(1.0, 0.3, 0.2), 1.6], "ambient": 0.6}, "voss"],
		[T.AWAY * BEAT, "through", "hero", {"side": 1.0, "rain": 0.7, "key": [Color(0.8, 0.88, 1.0), 1.6], "rim": [Color(0.22, 0.72, 1.0), 6.0], "district": 0.8}, "hero"],
		[T.TITLE * BEAT, "title", "", {}, ""],
	]
	LINES = [
		[T.SAID.intro_1[0], "intro_1", "SHOEMONEY", "Dallas, 2089. It only rains at night now.|It's always night.", T.SAID.intro_1[1], T.SAID.intro_1[2]],
		[T.SAID.intro_2[0], "intro_2", "SHOEMONEY", "Baron Voss bought the streets.|Then the sky.|Then the jaw.", T.SAID.intro_2[1], T.SAID.intro_2[2]],
		[T.SAID.intro_3[0], "intro_3", "SHOEMONEY", "His Razorbacks took my spots, my block,|and my parking space.", T.SAID.intro_3[1], T.SAID.intro_3[2]],
		[T.SAID.intro_6[0], "intro_6", "VOSS", "I just had that polished.", T.SAID.intro_6[1], T.SAID.intro_6[2]],
		[T.SAID.intro_7[0], "intro_7", "SHOEMONEY", "That was for the parking space.", T.SAID.intro_7[1], T.SAID.intro_7[2]],
	]
	var pop: float = (run + 2.0) * BEAT + 0.80
	var rail: float = (run + 4.0) * BEAT + LOCK
	var tre: float = (run + 6.0) * BEAT + 0.32
	var broke: float = (T.DROP + 8.0) * BEAT + OFF_AT
	SOUNDS = [
		[0.42, "couple_short", -14.0, 0.6], [run * BEAT + 0.42, "push", 4.0, 1.0],
		[pop, "ollie", 7.0, 1.0], [rail - 0.02, "grind_neon_start", 5.0, 1.0], [rail, "grind_start", 6.0, 1.0],
		[tre, "ollie", 7.0, 1.05], [tre + 0.12, "flip", 5.0, 0.95], [tre + 0.46, "catch", 6.0, 1.0], [tre + 0.57, "land_hard", 4.0, 1.05],
		[T.GANG * BEAT + 2.4, "couple_short", -4.0, 0.7], [T.GANG * BEAT + 2.42, "grind_neon_start", -4.0, 0.6],
		[T.EDGE * BEAT + 0.5, "board_clang", -9.0, 0.9],
		[T.DROP * BEAT - 0.02, "land_wood", 8.0, 0.8], [T.DROP * BEAT, "board_clang", -2.0, 0.8],
		[POP_AT - 0.01, "ollie", 8.0, 0.95], [POP_AT + 0.1, "flip", 5.0, 0.8], [(T.DROP + 4.0) * BEAT + 0.46, "catch", 9.0, 0.7],
		[HORNS - 0.02, "grind_neon_start", 7.0, 0.85], [HORNS + 0.01, "grind_start", 7.0, 0.75], [HORNS + 0.01, "shield_clang", -4.0, 0.8],
		[broke, "break_metal", 7.0, 0.8], [broke, "explosion", -6.0, 0.9], [broke + 0.02, "shield_clang", 0.0, 0.65], [broke + 0.02, "ollie", 4.0, 0.8],
		[HIT, "land_hard", 9.0, 0.85], [HIT, "gauntlet_slam", -2.0, 0.55], [HIT + 0.01, "land_wood", 8.0, 0.7],
		[T.LAP * BEAT + 0.66, "shield_clang", -3.0, 0.75], [T.LAP * BEAT + 0.66, "body_container", -4.0, 0.7], [T.LAP * BEAT + 0.67, "board_clang", -2.0, 0.6], [T.LAP * BEAT + 0.95, "shield_clang", -14.0, 1.0],
		[T.TITLE * BEAT - 0.03, "gauntlet_slam", 0.0, 0.5],
	]


## The traffic of the title screen would be in his way.
func _hide_game() -> void:
	super()
	var cars: Variant = _main().get("traffic") if "traffic" in _main() else null
	if cars is Node and is_instance_valid(cars) and "visible" in cars:
		_hid.append([cars, cars.get("visible")])
		cars.set("visible", false)


func _build() -> void:
	super()
	titles.set("big", 1.5)
	card.set("hold", 0.4)
	card.set("logo_at", 0.27) # the shoes and the wheels are what is under it
	card.set("logo_size", 0.24)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color.BLACK
	glow.emission_enabled = true
	glow.emission = Color("ff2e88")
	glow.emission_energy_multiplier = 1.8
	var bar := CylinderMesh.new()
	bar.top_radius = 0.045
	bar.bottom_radius = 0.045
	bar.height = (RAIL[0] as Vector3).distance_to(RAIL[1])
	_tube.mesh = bar
	_tube.material_override = Plain.tidy(glow)
	_tube.rotation.z = PI * 0.5
	_tube.position = ((RAIL[0] as Vector3) + (RAIL[1] as Vector3)) * 0.5 + Vector3(0, -0.05, 0)
	_tube.visible = false
	add_child(_tube)
	# the fourth man's: dark until it is not
	var stick := CylinderMesh.new()
	stick.top_radius = 0.022
	stick.bottom_radius = 0.028
	stick.height = 0.95
	_blade.mesh = stick
	var hot := glow.duplicate() as StandardMaterial3D
	hot.emission = Color(1.0, 0.25, 0.62)
	_blade.material_override = hot
	var holder := Gear._on_bone(gang[3], gang[3], "hand.R", Vector3(0.45, 0.9, -0.1))
	holder.add_child(_blade)
	_blade.position = Vector3(0, -0.12, -0.42)
	_blade.rotation.x = deg_to_rad(-62.0)
	_blade_light.light_color = Color(1.0, 0.25, 0.62)
	_blade_light.omni_range = 4.0
	_blade.add_child(_blade_light)
	_blade.visible = false


func _cut(n: int) -> void:
	_tube.visible = false
	_blade.visible = false
	super(n)


# ---------------------------------------------------------------- through the city

## On the street at `x`, riding west at `speed`, `up` metres above it.
func _ride(x: float, up: float, dt: float, tilt: float = 0.0) -> Vector3:
	var at := Vector3(x, _ground + 0.012 + up, STREET.z)
	hero.call("go", at, Vector3.LEFT, Vector3.UP.rotated(Vector3.BACK, tilt), dt)
	return at


func _enter_ride(x: float, take: String, at: float, soft: float) -> void:
	hero.visible = true
	_popped = false
	_landed = false
	_ground = _height_at(x, STREET.z)
	hero.call("place", Vector3(x, _ground + 0.012, STREET.z), Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", true)
	hero.call("act", take, at, soft)
	hero.call("settle", 0.5)


func _height_at(x: float, z: float) -> float:
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 1.2, z), Vector3(x, -1.0, z), 1))
	return (hit.position as Vector3).y if not hit.is_empty() else 0.0


func _enter_wheels() -> void:
	card.visible = true
	card.set("gone", -1.0)
	card.set("t", 0.55)
	card.set("_open", 1.0)
	_enter_ride(42.0, "cruise", 1.2, 0.1)


## Four wheels and two shoes on a wet street, and the company over them.
func _wheels(t: float, dt: float) -> void:
	card.call("advance", dt)
	hero.call("act", "cruise", 1.2 + 0.7 * t, 0.1 + 0.012 * _noise.get_noise_1d(t * 140.0))
	var at := _ride(42.0 - 11.5 * t, 0.0, dt)
	hero.call("pose", dt)
	var u := t / _long()
	_shoot(at + Vector3(-0.75, 0.13, 0.95).lerp(Vector3(-0.35, 0.17, 1.05), u), at + Vector3(0.02, 0.25, 0.0), 58.0, 0.9)
	_loop("roll_wet", 1.6, 0.9 + 0.1 * u)
	_loop("roll_asphalt", 1.3, 0.95 + 0.1 * u)
	_loop("roll_wood", 0.5, 1.1)
	_loop("wind", 0.4)


func _enter_push() -> void:
	card.visible = true
	if float(card.get("gone")) < 0.0:
		card.call("out")
	_enter_ride(10.0, "push", 0.72, 0.04)


## Behind his heel: the foot goes down, the street comes up.
func _push(t: float, dt: float) -> void:
	card.call("advance", dt)
	hero.call("act", "push", 0.72 + t, 0.04)
	var at := _ride(10.0 - (PACE - 1.0) * t - 1.4 * t * t, 0.0, dt)
	hero.call("pose", dt)
	var u := t / _long()
	_shoot(at + Vector3(2.0, 0.24, 1.0).lerp(Vector3(1.75, 0.3, 0.75), u), at + Vector3(-1.4, 0.95, -0.15), 74.0, 1.0)
	_loop("roll_wet", 1.4, 1.0 + 0.15 * u)
	_loop("roll_asphalt", 1.1, 1.0 + 0.15 * u)
	_loop("wind", 0.5)


const OVER_AT := 1.28 ## seconds into the shot he is over the lens
const OVER_X := -12.0


func _enter_ollie() -> void:
	_enter_ride(OVER_X + PACE * OVER_AT, "ollie", OLLIE - 0.62, 0.1)


## The lens lies in the street, and he goes over it.
func _ollie(t: float, dt: float) -> void:
	var own := OLLIE + (t - 0.80) * 0.70
	var k := clampf((t - 0.80) / ((OLLIE_DOWN - OLLIE) / 0.70), 0.0, 1.0)
	if k > 0.0 and not _popped:
		_popped = true
		hero.call("pop", 1.0)
	hero.call("act", "ollie", own, 0.12 * (1.0 - smoothstep(0.0, 0.2, k)))
	var at := _ride(OVER_X + PACE * (OVER_AT - t), 4.0 * 1.0 * k * (1.0 - k), dt, -0.32 * (1.0 - smoothstep(0.1, 0.5, k)) * smoothstep(0.0, 0.08, k))
	hero.call("pose", dt)
	var eye := Vector3(OVER_X, _ground + 0.1, STREET.z + 0.3)
	_shoot(eye, Vector3(maxf(at.x, OVER_X + 1.25), at.y + 0.62, STREET.z), lerpf(20.0, 66.0, smoothstep(0.1, 0.95, t)), 0.4 + 1.6 * k)
	_loop("roll_wet", (0.5 + 0.9 * smoothstep(0.0, 0.8, t)) * (1.0 - smoothstep(0.0, 0.05, k)), 1.05)
	_loop("wind", 0.4 + 0.5 * k)


func _on_rail(t: float) -> Vector3:
	var a: Vector3 = RAIL[0]
	var early := maxf(0.0, LOCK - t) / LOCK
	return Vector3(a.x - 2.2 - (PACE - 0.8) * (t - LOCK), a.y + 0.03 + 0.5 * early * (2.0 - early) * float(early > 0.0), a.z)


func _enter_rail() -> void:
	hero.visible = true
	_tube.visible = true
	_popped = true
	hero.call("place", _on_rail(0.0), Vector3.LEFT, Vector3.UP, 1)
	hero.set("switch_stance", true)
	hero.call("act", "fs_5050", TAKE_RAIL, 0.1)
	hero.call("settle", 0.4)
	_lamp(0, _on_rail(0.0), Color("ff2e88"), 1.4, 4.0)


## Down onto the light and along it, the lens sliding beside the trucks.
func _rail(t: float, dt: float) -> void:
	var on := t >= LOCK
	var at := _on_rail(t)
	hero.set("grind_kind", "50-50" if on else "")
	if on:
		hero.set("state", 2)
		_sparks.emitting = true
		_spray.emitting = true
		var sway := sin((t - LOCK) * 7.0)
		# down in his knees and over his front foot, as the game grinds now
		hero.call("act", "fs_5050", 2.881 + 0.25 * (t - LOCK), 0.1 * exp(-(t - LOCK) * 5.0) + 0.17, {1: Vector3(9.0, 0, 4.0 * sway), 4: Vector3(-8.0, 0, 0), 5: Vector3(0, 0, 12.0 * sway), 11: Vector3(0, 0, 12.0 * sway)})
		_loop("grind_neon", 1.3, 1.0)
		_loop("grind", 1.1, 0.95)
	else:
		var k := t / LOCK
		hero.call("act", "fs_5050", lerpf(TAKE_RAIL, 2.881, k), lerpf(0.1, 0.17, k), {1: Vector3(9.0 * k, 0, 0), 4: Vector3(-8.0 * k, 0, 0)})
	hero.call("go", at, Vector3.LEFT, Vector3.UP, dt)
	hero.call("pose", dt)
	_sparks.global_position = at + Vector3(0.24, 0.02, 0.0)
	_spray.global_position = at + Vector3(-0.2, 0.02, 0.0)
	_lamps[0].global_position = at + Vector3(0.1, -0.15, 0.5)
	_lamps[0].light_energy = 1.2 + 0.8 * _noise.get_noise_1d(t * 90.0) + 1.6 * exp(-absf(t - LOCK) * 14.0)
	var u := t / _long()
	var hit := exp(-(t - LOCK) * 9.0) * float(on)
	_shoot(at + Vector3(-1.7, 0.16, 1.15).lerp(Vector3(-0.9, 0.05, 1.3), u), at + Vector3(0.05, 0.55, 0.0), 66.0, 0.5 + 1.6 * hit)
	_loop("wind", 0.5)


func _enter_tre() -> void:
	_enter_ride(-22.0, "tre_flip", TRE - 0.32 * 0.86, 0.06)


## From the gutter, going along: the board turns every way there is, and he puts it down.
func _tre(t: float, dt: float) -> void:
	var own := TRE + (t - 0.32) * 0.86
	var k := clampf((own - TRE) / (TRE_DOWN - TRE), 0.0, 1.0)
	if k > 0.0 and not _popped:
		_popped = true
		hero.call("pop", 1.0)
	if k >= 1.0 and not _landed:
		_landed = true
		hero.call("land", 6.0)
	hero.set("flip_kind", "treflip" if k > 0.02 and k < 0.9 else "")
	hero.set("flip_t", clampf(k / 0.88, 0.0, 1.0))
	hero.call("act", "tre_flip", own, 0.06 + 0.16 * smoothstep(0.0, 0.08, own - TRE_DOWN) * (1.0 - smoothstep(0.1, 0.4, own - TRE_DOWN)))
	var at := _ride(-22.0 - PACE * t, 4.0 * 0.72 * k * (1.0 - k), dt)
	hero.call("pose", dt)
	var street := Vector3(at.x, _ground, at.z)
	var hit := exp(-maxf(0.0, own - TRE_DOWN) * 12.0) * float(k >= 1.0)
	_shoot(street + Vector3(-1.25 + 0.5 * t, 0.2, 2.0), street + Vector3(-0.05, 0.72 + 0.6 * (at.y - _ground), 0.0), 62.0, 0.6 + 1.6 * hit)
	_loop("roll_wet", 1.2 if k <= 0.0 or k >= 1.0 else 0.0, 1.05)
	_loop("wind", 0.6)


# ---------------------------------------------------------------- the ones in his way

## In through the hoop, all the way.
func _throne(t: float, dt: float) -> void:
	super(t, dt)
	var u := _ease(t / _long())
	var at := voss.global_position
	_shoot(Vector3(91.0, 1.5, RAMP_Z + 1.1).lerp(Vector3(98.4, 3.7, RAMP_Z + 0.3), u), Vector3(at.x, at.y + lerpf(2.6, 2.55, u), RAMP_Z), lerpf(56.0, 34.0, u), 0.15)


## Nobody walks up to anything in this cut.
func _line_up() -> void:
	pass


func _walk(_i: int, _dt: float) -> void:
	pass


## Where they stand: sideways, and how far back from the front one.
const STAND: Array = [[2.75, 0.55], [1.45, 1.1], [0.0, 0.0], [-1.45, 0.75], [-2.8, 0.35]]


func _enter_crew() -> void:
	for i in gang.size():
		var g := gang[i]
		g.visible = true
		g.play_action("")
		g.rotation.y = [0.16, 0.1, 0.0, -0.1, -0.18][i]
		g.global_position = HOG_MOUTH + Vector3(STAND[i][0], 0, STAND[i][1] - 2.0)
		_necks[i].swing = 0.0
		_necks[i].yaw = 0.0
		_necks[i].tilt = 0.0
		_necks[i].pitch = 0.0
	if Moves.ready():
		for two: Array in [[0, 1, "annoyed"], [4, 3, "story"]]:
			var a := gang[two[0]]
			var b := gang[two[1]]
			var way := b.global_position - a.global_position
			a.global_rotation = Vector3(0.0, atan2(-way.x, -way.z), 0.0)
			var there := Moves.spot(two[2], a.global_transform.orthonormalized(), 1.25)
			b.global_position = there.origin
			b.global_rotation = there.basis.get_euler()
			Moves.pair(a, b, two[2], {"at": 0.4, "stay": true})
		Moves.play(gang[2], "watch_b", {"at": 0.0, "stay": true})
	for g in gang:
		for k in 12:
			g.locomotion(0.0, 1.0 / 15.0)
			g.advance(1.0 / 15.0)
	_blade.visible = true
	_lamp(0, HOG_MOUTH + Vector3(1.6, 2.3, 1.4), Color("ff2e9c"), 1.1, 6.0)
	_lamp(1, HOG_MOUTH + Vector3(-0.7, 2.3, 1.8), Color("ff2e9c"), 1.0, 5.0)
	_lamp(2, HOG_MOUTH + Vector3(0.0, 0.7, 2.6), Color("ff4aa8"), 0.8, 7.0)


## It hangs on one of the gang, and look/characters.gd gives what a man carries a material of its own that melts with him.
func _light_blade(power: float) -> void:
	var plain := _blade.material_override as StandardMaterial3D
	if plain:
		plain.emission_energy_multiplier = power
	elif _blade.material_override is ShaderMaterial:
		(_blade.material_override as ShaderMaterial).set_shader_parameter("glow_energy", power)


## Already there. The lens goes by at the height of their chests; one of them follows it with his head, one lights what he has.
func _crew(t: float, dt: float) -> void:
	var u := _ease(t / _long())
	for i in gang.size():
		gang[i].locomotion(0.0, dt)
		if dt > 0.0:
			gang[i].advance(dt)
	var x := lerpf(3.4, -2.05, u)
	_necks[1].yaw = clampf(lerpf(-46.0, 52.0, smoothstep(0.24, 0.62, u)), -46.0, 52.0) * smoothstep(0.1, 0.2, u)
	_necks[1].pitch = -4.0
	var since := t - 2.4
	var lit := 0.0 if since < 0.0 else (0.8 if since < 0.05 else (0.1 if since < 0.12 else (0.9 if since < 0.17 else (0.35 if since < 0.24 else 1.0))))
	if G.settings.get("reduce_flash", false):
		lit = smoothstep(0.0, 0.4, since)
	_light_blade(7.0 * lit)
	_blade_light.light_energy = 2.6 * lit
	_shoot(HOG_MOUTH + Vector3(x, 1.3, -3.75), HOG_MOUTH + Vector3(x - 0.8, 1.46, -1.6), 48.0, 0.12)
	_loop("wind", 0.25)
	if lit > 0.5:
		_loop("grind_neon", 0.18, 0.5)


# ---------------------------------------------------------------- the ramp

func _enter_foot() -> void:
	hero.visible = true
	hero.call("place", _ramp(-0.35)[0], Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", true)
	hero.set("crouch", 0.4)
	hero.call("act", "stand_loop", 2.2, FLOAT_SOFT)
	hero.call("settle", 0.7)


## No music, no words: his weight goes onto the tail, and the nose comes up over nothing.
func _foot(t: float, dt: float) -> void:
	var go := t - _long()
	var back := smoothstep(-0.95, -0.45, go)
	_roll_in(go, dt)
	hero.call("act", "stand_loop", 2.2 + t, 0.06 + 0.18 * back, {1: Vector3(8.0 * back, 0, 0)})
	hero.call("pose", dt)
	var lip: Vector3 = _ramp(-0.35)[0]
	var u := smoothstep(0.0, 1.0, t / _long())
	_shoot(lip + Vector3(-1.35, 0.2, 1.15).lerp(Vector3(-1.1, 0.16, 0.95), u), lip + Vector3(0.05, 0.2, 0.0), 40.0, 0.08)
	_loop("wind", 0.7)


func _enter_fall() -> void:
	hero.visible = true
	hero.call("place", _ramp(-0.17)[0], Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", true)
	hero.set("crouch", 0.8)
	_act_dropin(0.0, 0.0)
	hero.call("settle", 0.5)


## The front foot comes down and he is gone.
func _fall(t: float, dt: float) -> void:
	_act_dropin(t, dt)
	hero.call("pose", dt)
	var hit := exp(-t * 7.0)
	var lip: Vector3 = _ramp(0.0)[0]
	_shoot(lip + Vector3(-2.7, 0.3, 1.9), hero.global_position + Vector3(-0.3, 0.6, 0.0), lerpf(44.0, 62.0, smoothstep(0.1, 0.65, t)), 0.4 + 2.2 * hit)
	_loop("wind", 0.8)
	_loop("roll_wood", 0.7 + t, 0.85 + 0.3 * t)


func _enter_slope() -> void:
	_enter_drop()


## Down the face, beside his board.
func _slope(t: float, dt: float) -> void:
	_drop(t * 0.95, dt)


func _enter_lip() -> void:
	hero.visible = true
	hero.call("place", _ramp(_way_at[-1] - 12.0)[0], Vector3.LEFT, _ramp(_way_at[-1] - 12.0)[1])
	hero.set("switch_stance", true)
	hero.call("act", "kickflip", TAKE_POP - 0.75, 0.24)
	hero.call("settle", 0.5)


## The end of the ramp, and what is coming down it.
func _lip(t: float, dt: float) -> void:
	var here: Array = _ramp(_way_at[-1] - 1.2 - 15.0 * (_long() - t))
	hero.call("go", here[0], here[2], here[1], dt)
	hero.call("act", "kickflip", TAKE_POP - 0.158 - 0.7 * (_long() - t), 0.24, {1: Vector3(8.0, 0, 0)})
	hero.call("pose", dt)
	var end: Vector3 = _ramp(_way_at[-1])[0]
	var at := hero.global_position
	_shoot(end + Vector3(-0.35, 0.22, 0.75), at + Vector3(0, 0.62, 0), 56.0, 0.5 + 1.8 * t)
	_loop("roll_wood", 0.6 + 1.2 * t, 1.1 + 0.2 * t)
	_loop("wind", 0.9)


const FLICK := 0.158 / 0.26 ## of life


func _enter_flick() -> void:
	hero.set("crouch", 0.9)
	_ready_hero("kickflip", TAKE_POP - 0.158, 0.1, false)
	_lamp(0, _ramp(_way_at[-1])[0], Color("19b5ff"), 2.2, 5.0)


## Off the lip: tail down, knees up, and the front foot sends it round.
func _flick(t: float, dt: float) -> void:
	var own := TAKE_POP - 0.158 + FLICK * t
	var up := smoothstep(TAKE_POP, TAKE_POP + 0.12, own)
	hero.set("crouch", 0.9 * (1.0 - up))
	var f := clampf((own - 1.967) / 0.333, 0.0, 1.0)
	hero.set("flip_kind", "kickflip" if f > 0.0 and f < 1.0 else "")
	hero.set("flip_t", f)
	hero.call("act", "kickflip", own, 0.1 * (1.0 - up))
	var at := _fly(dt, FLICK)
	hero.call("pose", dt * FLICK)
	_lamps[0].global_position = at + Vector3(0.4, -0.7, 1.4)
	_shoot(Vector3(110.9, 2.9, -80.4), at + Vector3(-0.05, 0.55, 0.0), 36.0 + 6.0 * up, 0.5)
	_loop("wind", 0.6, 0.8)
	_loop("roll_wood", 1.2 * (1.0 - up), 1.0)


const GRAB_FROM := 2.17
const GRAB_RATE := 0.27


func _enter_grab() -> void:
	_ready_hero("kickflip", GRAB_FROM, 0.0, true)
	_lamp(0, hero.global_position + Vector3(-0.8, 0.9, 1.6), Color(1.0, 0.95, 0.9), 0.7, 4.0)


## The one slow moment of the film: it comes round, the back foot has it, then the front one.
func _grab(t: float, dt: float) -> void:
	var own := GRAB_FROM + GRAB_RATE * t
	var f := clampf((own - 1.967) / 0.333, 0.0, 1.0)
	hero.set("flip_kind", "kickflip" if f < 1.0 else "")
	hero.set("flip_t", f)
	hero.call("act", "kickflip", own)
	var at := _fly(dt, GRAB_RATE)
	hero.call("pose", dt * GRAB_RATE)
	_lamps[0].global_position = at + Vector3(-0.8, 0.9, 1.6)
	_shoot(at + Vector3(-1.5, 0.42, 2.3), at + Vector3(-0.05, 0.2, 0.0), 28.0, 0.12)
	_loop("wind", 0.3, 0.45)


func _enter_above_him() -> void:
	_enter_over()


## From below the throne: Voss, and what is coming over the top at him.
func _above_him(t: float, dt: float) -> void:
	_over(t * 1.7, dt)


func _enter_horns() -> void:
	_enter_grind()


## On top of the Baron.
func _horns(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	var give := exp(-t * 6.0)
	hero.set("balance", 0.55 * sin(t * 7.0))
	hero.call("act", "", 0.0, 0.0, {1: Vector3(16.0 * give, 0, 5.0 * sin(t * 7.0)), 5: Vector3(0, 0, 22.0 + 14.0 * sin(t * 7.0)), 11: Vector3(0, 0, -22.0 + 14.0 * sin(t * 7.0))})
	var u := t / _long()
	var at := _on_horn(lerpf(-0.92, -0.15, u), dt)
	hero.call("pose", dt)
	voss.get("hands").set("duck", smoothstep(0.02, 0.2, t))
	_lamps[0].global_position = at + Vector3(0.5, -0.1, 0.9)
	_lamps[0].light_energy = 2.2 + 1.6 * _noise.get_noise_1d(t * 90.0)
	var mid := voss.global_position + Vector3(0, 3.6, 0)
	_shoot(Vector3(mid.x + 0.9 - 0.9 * u, mid.y - 0.7, mid.z + 4.0), Vector3(lerpf(mid.x, at.x, 0.75), mid.y + 0.6, mid.z), 42.0, 0.6 + 2.0 * give)
	_loop("grind_neon", 1.3, 0.9)
	_loop("grind", 1.1, 0.85)


func _enter_trucks() -> void:
	_scene_grind()
	voss.get("hands").set("duck", 1.0)
	hero.call("place", _horn_top(-0.15), Vector3.LEFT, Vector3.UP, 2)
	hero.set("switch_stance", true)
	hero.set("grind_kind", "50-50")
	hero.call("settle", 0.4)


## Metal on gold, a hand from the lens.
func _trucks(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	hero.set("balance", 0.4 * sin(t * 9.0))
	var at := _on_horn(lerpf(-0.12, 0.22, t / _long()), dt)
	hero.call("pose", dt)
	_lamps[0].global_position = at + Vector3(0.35, 0.05, 0.7)
	_lamps[0].light_energy = 1.6 + 1.6 * _noise.get_noise_1d(t * 90.0)
	_shoot(at + Vector3(-0.85, 0.02, 1.0), at + Vector3(0.12, 0.12, 0.0), 50.0, 1.3)
	_loop("grind_neon", 1.4, 1.0)
	_loop("grind", 1.3, 0.95)


func _enter_landing() -> void:
	_enter_leave()
	_hop(0.55, 0.0)
	hero.call("settle", 0.4)


## Down on the wood with deep knees, and past us.
func _landing(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	var at: Vector3
	if t < DOWN:
		at = _hop(lerpf(0.55, 1.0, t / DOWN), dt)
		_loop("wind", 0.9, 1.0)
	else:
		var s := t - DOWN
		if not _landed:
			_landed = true
			hero.set("grab_kind", "")
			hero.call("land", 9.0)
		var here: Array = _off(DOWN_X - 9.5 * s)
		at = here[0]
		hero.call("go", at, Vector3.LEFT, here[1], dt)
		var deep := smoothstep(0.0, 0.08, s) * (1.0 - smoothstep(0.24, 0.6, s))
		hero.call("act", "ollie", OLLIE_DOWN + 0.9 * s, lerpf(0.22, 0.38, deep), {1: Vector3(12.0 * deep, 0, 0)})
		_loop("roll_wood", 1.3, 1.0)
	hero.call("pose", dt)
	_lamps[0].global_position = at + Vector3(0.3, 0.4, 1.5)
	_lamps[0].light_color = Color(1.0, 0.9, 0.78)
	_lamps[0].light_energy = 1.0
	var hit := exp(-(t - DOWN) * 7.0) * float(t >= DOWN)
	_shoot(Vector3(91.6, 0.75, RAMP_Z + 2.6), at + Vector3(0.1, 0.65, 0.0), 52.0, 0.5 + 2.6 * hit)


# ---------------------------------------------------------------- home

func _enter_through() -> void:
	hero.visible = true
	_ground = _height_at(HOME_LINE.x, HOME_LINE.z - 12.0)
	hero.call("place", Vector3(HOME_LINE.x, _ground + 0.012, HOME_LINE.z - _far(0.0)), Vector3.BACK, Vector3.UP)
	hero.set("switch_stance", true)
	hero.call("act", "push", 0.6, FLOAT_SOFT)
	hero.call("settle", 0.5)
	_lamp(0, hero.global_position, Color(0.8, 0.9, 1.0), 1.2, 6.0)


## Metres between him and the lens: he is on it when the title is.
func _far(t: float) -> float:
	return 6.8 * (_long() - t) - 0.25


## Across the plaza, straight at us and over us.
func _through(t: float, dt: float) -> void:
	var at := Vector3(HOME_LINE.x, _ground + 0.012, HOME_LINE.z - _far(t))
	hero.call("go", at, Vector3.BACK, Vector3.UP, dt)
	var low := smoothstep(1.2, 1.9, t)
	hero.call("act", "push", 0.6 + minf(t, 2.0), FLOAT_SOFT + 0.16 * low, {1: Vector3(12.0 * low, 0, 0)})
	hero.call("pose", dt)
	_lamps[0].global_position = at + Vector3(0.9, 1.7, 1.8)
	var near := 1.0 - smoothstep(0.3, 4.0, _far(t))
	_shoot(HOME_LINE + Vector3(-0.45, 0.14 + (_ground - HOME_LINE.y), 0.0), at + Vector3(0.0, lerpf(0.85, 0.3, near), 0.0), lerpf(17.0, 62.0, smoothstep(0.3, 2.5, t)), 0.15 + 1.6 * near)
	_loop("roll_asphalt", 0.3 + 1.2 * smoothstep(0.8, 2.6, t), 0.95 + 0.1 * t)
	_loop("roll_wet", 0.4 + 1.3 * smoothstep(0.8, 2.6, t), 0.95 + 0.1 * t)
	_loop("wind", 0.4)


func _enter_title() -> void:
	super()
	titles.call("wordmark", 0.0, BEAT)


## On the beat: he stands there, and the name with him.
func _title(t: float, _dt: float) -> void:
	titles.set("flare", 0.8 * (1.0 - smoothstep(0.0, 0.22, t)))
	var home: Camera3D = G.camera
	if home == null or not is_instance_valid(home):
		return
	var k := 1.0 - _ease_out(clampf(t / (0.8 * _long()), 0.0, 1.0))
	var to := home.get_camera_transform()
	cam.global_transform = to.translated(-to.basis.z * 0.55 * k)
	cam.fov = home.fov
	titles.set("bars", minf(float(titles.get("bars")), 1.0 - smoothstep(0.05, 0.6, t)))
