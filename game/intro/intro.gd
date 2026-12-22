class_name Intro
extends Node
## The opening cinematic: 48 seconds in the game's own city, from the company card to the title screen's own frame.
##   var intro := Intro.new(); add_child(intro); await intro.play()        then show the title in the same frame
## Every shot is an entry in SHOTS and a function of its own time. Cuts sit on the beat: 90 BPM, 18 bars.
## It writes nothing to G, the save or the settings, and hands back everything it hides.

signal finished ## once: after the last frame, or when it is skipped

const Kit := preload("res://ui/ui_kit.gd")
const Card := preload("res://intro/card.gd")
const Stunt := preload("res://intro/stunt.gd")
const Voss := preload("res://intro/voss.gd")
const Titles := preload("res://intro/titles.gd")

const BEAT := 60.0 / 90.0
const LENGTH := 48.0
const SCORE := "res://assets/music/intro.ogg"
const VO := "res://assets/vo/%s.mp3"
const HINT_TIME := 3.0

## Voss is warm and everything behind him is cold, or he, the throne and the city are one red.
const COLD := {"amb_c": Color(0.26, 0.34, 0.56), "moon": Color(0.45, 0.6, 1.0), "moon_e": 0.5, "zenith": Color(0.01, 0.018, 0.04), "horizon": Color(0.03, 0.06, 0.13),
	"glow_a": Color(0.12, 0.16, 0.42), "glow_b": Color(0.1, 0.3, 0.55), "fog": Color(0.045, 0.085, 0.18), "haze_c": Color(0.42, 0.55, 0.85), "haze_e": Color(0.01, 0.02, 0.045)}

## [start, name, film light, options for Look.cine, who stands in it]
const SHOTS: Array = [
	[0.0, "card", "skyline", {"rain": 1.0}, ""],
	[8 * BEAT, "city", "", {}, ""], # the same shot goes on: the light stays
	[16 * BEAT, "throne", "villain", {"side": 1.0, "rain": 0.45, "key": [Color(1.0, 0.84, 0.6), 3.4], "rim": [Color(1.0, 0.3, 0.16), 3.0]}, "voss"],
	[22 * BEAT, "jaw", "villain", {"side": 1.0, "blur": 0.05, "rain": 0.0}, "voss"],
	[24 * BEAT, "gang", "street", {"side": -1.0, "blur": 0.03, "key": [Color(1.0, 0.86, 0.78), 1.4], "rim": [Color(1.0, 0.25, 0.62), 2.6], "district": 0.45}, "gang"],
	[30 * BEAT, "brute", "street", {"side": -1.0, "blur": 0.06, "key": [Color(1.0, 0.88, 0.8), 1.4], "rim": [Color(1.0, 0.3, 0.6), 1.3], "district": 0.35}, "gang"],
	[32 * BEAT, "edge", "silhouette", {"blur": 0.05, "rain": 0.8}, "hero"],
	[36 * BEAT, "above", "hero", {"rain": 0.8, "key": [Color(1.0, 0.95, 0.9), 1.9]}, "hero"],
	[44 * BEAT, "drop", "hero", {"rain": 0.6}, "hero"],
	[48 * BEAT, "stir", "villain", {"side": -1.0, "blur": 0.04}, "voss"],
	[50 * BEAT, "pop", "hero", {"side": 1.0, "rain": 0.5, "blur": 0.05, "key": [Color(1.0, 0.95, 0.9), 3.4], "rim": [Color(0.22, 0.72, 1.0), 6.0]}, "hero"],
	[52 * BEAT, "catch", "hero", {"side": 1.0, "rain": 0.0, "blur": 0.07, "key": [Color(1.0, 0.95, 0.9), 1.7], "rim": [Color(0.22, 0.72, 1.0), 3.0]}, "hero"],
	[53 * BEAT, "over", "villain", {"side": 1.0, "rain": 0.4, "key": [Color(1.0, 0.88, 0.72), 3.4], "rim": [Color(0.22, 0.72, 1.0), 6.0]}, "hero"],
	[55 * BEAT, "reach", "villain", {"side": 1.0, "rain": 0.2, "blur": 0.05, "key": [Color(1.0, 0.88, 0.72), 3.8], "rim": [Color(0.22, 0.72, 1.0), 6.0]}, "hero"],
	[56 * BEAT, "grind", "villain", {"side": 1.0, "rain": 0.3, "key": [Color(1.0, 0.88, 0.72), 4.2], "rim": [Color(0.22, 0.72, 1.0), 5.0], "ambient": 0.6}, "hero"],
	[58 * BEAT, "leave", "hero", {"rain": 0.4, "key": [Color(1.0, 0.95, 0.9), 3.6], "rim": [Color(0.22, 0.72, 1.0), 6.0]}, "hero"],
	[61 * BEAT, "lap", "villain", {"side": 1.0, "rain": 0.35, "blur": 0.03, "rim": [Color(1.0, 0.3, 0.2), 1.6], "ambient": 0.6}, "voss"],
	[66 * BEAT, "away", "hero", {"side": 1.0, "rain": 0.7, "key": [Color(0.7, 0.82, 1.0), 1.4]}, "hero"],
	[69 * BEAT, "title", "", {}, ""],
]

## [start, id, speaker, words, how long the words stay without a recording, when each part after a "|" is said]
const LINES: Array = [
	[5.8, "intro_1", "SHOEMONEY", "Dallas, twenty eighty-nine. It only rains at night now.|It's always night.", 4.7, [3.35]],
	[11.0, "intro_2", "SHOEMONEY", "Baron Voss bought the streets.|Then the sky.|Then the jaw.", 4.7, [2.0, 3.35]],
	[16.3, "intro_3", "SHOEMONEY", "His Razorbacks took my spots, my block,|and my parking space.", 4.6, [2.4]],
	[22.0, "intro_4", "SHOEMONEY", "That last one was personal.", 1.8],
	[25.0, "intro_5", "SHOEMONEY", "I had a good plan.|This is the other one.", 4.0, [1.6]],
	[42.0, "intro_6", "VOSS", "I just had that polished.", 2.15],
	[44.15, "intro_7", "SHOEMONEY", "That was for the parking space.", 3.4],
]

## [time, sound, dB, pitch]. Everything the picture makes; the score leaves room for it.
const SOUNDS: Array = [
	[0.97, "couple_short", -16.0, 0.6], [5.1, "thunder", 9.0, 0.8], [5.3, "gauntlet_slam", 0.0, 0.5],
	[20.45, "joint_click", 2.0, 0.6], [20.8, "joint_click", 4.0, 0.5], [21.33, "board_clang", -9.0, 1.0], [23.0, "joint_click", -4.0, 0.9],
	[33.72, "ollie", 7.0, 0.9], [33.86, "flip", 4.0, 0.7], [34.99, "catch", 7.0, 0.8],
	[37.31, "grind_neon_start", 6.0, 0.85], [37.34, "grind_start", 6.0, 0.75], [37.34, "shield_clang", -8.0, 0.8],
	[38.98, "break_metal", 4.0, 0.8], [38.98, "explosion", -8.0, 0.9], [39.0, "shield_clang", -2.0, 0.65], [39.0, "ollie", 4.0, 0.8],
	[40.0, "land_hard", 9.0, 0.85], [40.0, "body_container", -6.0, 0.8], [40.0, "gauntlet_slam", -2.0, 0.55], [40.01, "land_wood", 8.0, 0.7],
	[41.33, "shield_clang", -3.0, 0.75], [41.33, "body_container", -4.0, 0.7], [41.34, "board_clang", -2.0, 0.6], [41.62, "shield_clang", -14.0, 1.0],
]

## The ramp in case nothing can be measured (no collision yet): x, y along its middle.
const RAMP: Array = [[160.0, 16.0], [146.0, 16.0], [143.5, 15.7], [140.7, 14.6], [123.0, 3.58], [120.3, 2.43], [117.3, 1.99], [113.84, 2.4]]
const LANDING: Array = [[99.84, 2.4], [95.6, 0.78], [93.2, 0.27], [91.2, 0.15], [80.0, 0.15]]
const RAMP_Z := -84.0
const TRUCK := 0.21 ## metres from the middle of the board to a truck
const LOOPS: PackedStringArray = ["wind", "siren", "throne_loop", "roll_wood", "grind", "grind_neon"] ## what the picture may ask for
const VOICE_DB := 6.0 ## the hero goes straight to the Voice bus: no room around him, and the level a room would have added
const TAKE_POP := 1.938 ## in the captured kickflip: the tail goes down
const THRONE_AT := Vector3(104.0, 3.3, -83.22) ## puts the horns over the middle of the ramp
const JAW_HEAD := Vector3(0.095, 2.95, 0.687) ## where his head ends up in the close-up, from the throne: the lens is there before the pose is
const HOG_MOUTH := Vector3(145.3, 0.15, 118.0)
## kind, sideways, behind (m), pace (m/s), seed, walk (his own take, at close to the pace it was filmed at). Slow ones start ahead.
const CREW: Array = [["rider", -2.35, 0.1, 0.92, 41, "walk_d"], ["gunner", -1.15, 0.7, 1.18, 46, "walk_a"], ["brute", 0.1, -0.5, 1.0, 50, "walk_d_m"],
	["brawler", 1.35, -0.1, 0.80, 53, "walk_b"], ["thug", 2.2, 1.7, 1.34, 57, "walk_a_m"]]

var time := 0.0
var playing := false
var shot := -1
var cam := Camera3D.new()
var hero: Node3D
var voss: Node3D
var gang: Array[Humanoid] = []
var card: Control
var titles: Control
var _layer := CanvasLayer.new()
var _score := AudioStreamPlayer.new()
var _voice := AudioStreamPlayer.new()
var _boom := AudioStreamPlayer.new()
var _mouth := 0.0
var _neck := Neck.new()
var _space_was := "auto"
var _lamps: Array[OmniLight3D] = []
var _hid: Array = [] ## [node, was visible]
var _line := 0
var _sound := 0
var _t := 0.0 ## time inside the shot
var _way := PackedVector2Array() ## the roll-in from the deck to the lip, measured
var _way_at := PackedFloat32Array() ## metres along it
var _out := PackedVector2Array()
var _sparks: GPUParticles3D
var _spray: GPUParticles3D
var _asked := false
var _hint_t := 0.0
var _loops: Dictionary = {}
var _stage: Node3D
var _noise := FastNoiseLite.new()
var _popped := false
var _landed := false
## Somebody is watching as it happens. Films and headless tests run at their own speed, where the sound card's clock means nothing.
var _live := not OS.has_feature("movie") and DisplayServer.get_name() != "headless"


## Plays by itself once, on a real first launch.
static func wanted() -> bool:
	return DisplayServer.get_name() != "headless" and not OS.has_environment("NG_NOSAVE") and not G.settings.get("intro_seen", false)


func _init() -> void:
	name = "Intro"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # or lamps and people arrive a frame after the cut
	process_priority = 60 # after the game has moved its own camera and set its own loops
	_noise.seed = 2089
	_noise.frequency = 0.35


# ---------------------------------------------------------------- the calls

func play() -> void:
	if playing:
		return
	if not is_inside_tree():
		push_warning("Intro.play: add it to the tree first")
		return
	playing = true
	var menus: Variant = _main().get("menus")
	if menus is Node and menus.has_method("is_open") and menus.call("is_open"):
		menus.call("close_all")
	_hide_game()
	_build()
	_space_was = str(Sfx.get("_space_set")) if "_space_set" in Sfx else "auto"
	Sfx.set_space("open") # all of it is outdoors: one air for the whole film
	Sfx.music("")
	if ResourceLoader.exists(SCORE):
		_score.stream = load(SCORE)
		_score.play()
	_cut(0)
	await finished


## Ends it now, wherever it is.
func skip() -> void:
	_end(false)


## Jump to a moment. For tests and stills; what came before counts as done.
func seek(to: float) -> void:
	time = clampf(to, 0.0, LENGTH - 0.01)
	_line = 0
	while _line < LINES.size() and float(LINES[_line][0]) < time:
		_line += 1
	_sound = 0
	while _sound < SOUNDS.size() and float(SOUNDS[_sound][0]) < time:
		_sound += 1
	var n := _shot_at(time)
	titles.call("clear")
	_cut(n)
	# run the shot up to there, so whatever rolls, falls or walks is where it would be
	var gone := time - float(SHOTS[n][0])
	var step := 1.0 / 30.0
	while _t + step < gone:
		_play_shot(step)
		titles.call("advance", step)
	if _score.stream:
		_score.seek(time)


# ---------------------------------------------------------------- the clock

func _process(delta: float) -> void:
	if not playing:
		return
	var dt := minf(delta, 0.1) # a long frame holds the picture instead of jumping it
	if _score.playing and dt > 0.0:
		# the score is the clock; the picture leans toward it and never jerks
		var heard := _score.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
		if _live and absf(heard - time - dt) < 1.0:
			dt = maxf(0.0, dt + clampf(heard - (time + dt), -0.25 * dt, 0.25 * dt))
	time += dt
	if time >= LENGTH:
		_end(true)
		return
	var n := _shot_at(time)
	if n != shot:
		dt = maxf(0.0, time - float(SHOTS[n][0]))
		_cut(n)
	_play_shot(dt)
	_cues()
	_ambience()
	_hint_t = maxf(0.0, _hint_t - delta)
	titles.set("hint", _hint_t)
	titles.call("advance", dt)


func _shot_at(at: float) -> int:
	var n := 0
	for i in SHOTS.size():
		if at >= float(SHOTS[i][0]) - 0.0001:
			n = i
	return n


func _cut(n: int) -> void:
	var was := shot
	shot = n
	_t = 0.0
	_popped = false
	_landed = false
	_loops.clear()
	cam.h_offset = 0.0
	cam.near = 0.05
	for l in _lamps:
		l.visible = false
	_sparks.emitting = false
	_spray.emitting = false
	card.visible = false
	titles.set("bars", 0.0 if n < 2 else 1.0)
	hero.visible = false
	voss.visible = false
	for g in gang:
		g.visible = false
		g.process_mode = Node.PROCESS_MODE_DISABLED
	var row: Array = SHOTS[n]
	call("_enter_" + str(row[1]))
	call("_" + str(row[1]), 0.0, 0.0)
	cam.make_current()
	cam.reset_physics_interpolation()
	if row[1] == "city" and was != n - 1: # jumped into the middle of the long move: its light belongs to the card
		row = SHOTS[n - 1]
	var look := _look()
	if look and look.has_method("cine") and str(row[2]) != "":
		var opts: Dictionary = (row[3] as Dictionary).duplicate()
		if row[1] in ["throne", "lap"]:
			opts.merge(COLD)
		match str(row[4]):
			"hero": opts["subject"] = hero.get("visual")
			"voss": opts["subject"] = voss.get("body")
			"gang": opts["subject"] = gang[2]
		look.call("cine", row[2], 0.0, opts)
		_no_lag(look.get("_cinema") as Node)


## The film lamps jump with the cut too; without this they glide there over the next physics tick.
static func _no_lag(n: Node) -> void:
	if n == null:
		return
	for l: Node in n.get_children():
		if l is Node3D:
			(l as Node3D).reset_physics_interpolation()


func _play_shot(dt: float) -> void:
	_t += dt
	call("_" + str(SHOTS[shot][1]), _t, dt)


func _cues() -> void:
	while _sound < SOUNDS.size() and time >= float(SOUNDS[_sound][0]):
		var s: Array = SOUNDS[_sound]
		if s[1] == "thunder": # ours: the game's own may have rolled a moment ago, and then this one would be swallowed
			_boom.stream = Sfx.resolve("thunder")
			_boom.volume_db = s[2]
			_boom.pitch_scale = s[3]
			_boom.play()
		else:
			Sfx.play(s[1], s[2], s[3])
		_sound += 1
	while _line < LINES.size() and time >= float(LINES[_line][0]):
		var l: Array = LINES[_line]
		var secs: float = l[4]
		var path := VO % l[1]
		if ResourceLoader.exists(path):
			_voice.stream = load(path)
			# he is in our ear; the Baron is over there, in the open air
			_voice.bus = _bus("VoiceWorld", "Voice") if l[2] == "VOSS" else _bus("Voice", "Master")
			_voice.volume_db = VOICE_DB if _voice.bus == &"Voice" else 0.0
			_voice.play()
			secs = _voice.stream.get_length() + 0.25
		titles.call("say", l[2], l[3], _to_cut(float(l[0]), secs), l[5] if l.size() > 5 else [])
		_line += 1
	# the score steps back for him, as the music does in play
	_score.volume_db = move_toward(_score.volume_db, (-7.0 if _line == LINES.size() else -5.0) if _voice.playing else 0.0, get_process_delta_time() * 30.0)


## Words go with the picture: when a line ends near a cut, it ends on it.
static func _to_cut(start: float, secs: float) -> float:
	for row: Array in SHOTS:
		if absf(float(row[0]) - start - secs) < 0.4:
			return float(row[0]) - start
	return secs


## Loops the picture asks for this shot, over the top of what main.gd wants for the title.
func _ambience() -> void:
	var name_: String = SHOTS[shot][1]
	Sfx.set_loop("rain", {"card": 0.34, "pop": 0.08, "catch": 0.04, "over": 0.08, "reach": 0.08, "lap": 0.2}.get(name_, 0.26))
	Sfx.set_loop("city", 0.0 if name_ in ["pop", "catch", "over", "reach", "edge"] else 0.24)
	for id: String in LOOPS:
		Sfx.set_loop(id, _loops.get(id, [0.0, 1.0])[0], _loops.get(id, [0.0, 1.0])[1])


func _loop(id: String, volume: float, pitch: float = 1.0) -> void:
	_loops[id] = [volume, pitch]


# ---------------------------------------------------------------- the shots
# _enter_x sets the scene, _x(t, dt) plays it. t is seconds since the cut.

func _enter_card() -> void:
	card.visible = true
	card.set("t", 0.0)
	card.set("gone", -1.0)


func _card(t: float, dt: float) -> void:
	card.call("advance", dt)
	_skyline(t)
	_loop("siren", 0.10 * smoothstep(0.4, 2.0, t) * (1.0 - smoothstep(4.0, 5.2, t)), 0.92)


## The power goes, and what was behind the letters is where we are.
func _enter_city() -> void:
	card.visible = true
	if float(card.get("gone")) < 0.0:
		card.call("out")


func _city(t: float, dt: float) -> void:
	card.call("advance", dt)
	titles.set("bars", smoothstep(0.1, 0.7, t))
	_skyline(t + 8.0 * BEAT)
	_loop("wind", 0.22)


## One move over Dallas, from the first frame of the card to the first cut.
func _skyline(t: float) -> void:
	var u := _ease(t / (16.0 * BEAT))
	_shoot(Vector3(-46, 84, 128).lerp(Vector3(1, 25, 44), u), Vector3(40, 20, -60).lerp(Vector3(151, 33, -150), u), lerpf(50.0, 44.0, u), 0.1)


func _enter_throne() -> void:
	_seat_voss(-90.0)
	voss.get("hands").set("rest_r", 1.0)
	_settle_voss(0.6)
	_lamp(0, THRONE_AT + Vector3(-4.2, 4.6, 2.6), Color(1.0, 0.78, 0.46), 3.2, 8.0)
	_lamp(1, voss.call("head") + Vector3(-1.3, 0.35, 0.75), Color(1.0, 0.9, 0.74), 1.7, 2.8) # his face is the brightest thing there


func _throne(t: float, dt: float) -> void:
	_move_voss(dt, 0.12)
	var u := _ease(t / (6.0 * BEAT))
	var at := voss.global_position
	_shoot(Vector3(92.4, 1.75, RAMP_Z + 0.9).lerp(Vector3(96.2, 2.65, RAMP_Z + 0.35), u), Vector3(at.x, at.y + lerpf(2.7, 2.3, u), RAMP_Z), lerpf(50.0, 38.0, u), 0.1)
	_loop("throne_loop", 0.6)


func _enter_jaw() -> void:
	_seat_voss(-90.0)
	voss.get("hands").set("rest_r", 1.0)
	(voss.get("body") as Humanoid).set_look(voss.global_position + Vector3(-6, 2.4, 1.6))
	_settle_voss(1.0)
	voss.call("expect_head", JAW_HEAD)
	_lamp(0, voss.call("head") + Vector3(-1.5, -0.45, 1.3), Color(1.0, 0.82, 0.55), 1.5, 4.0)


func _jaw(t: float, dt: float) -> void:
	_move_voss(dt, 0.02)
	voss.call("open_jaw", 0.6 * smoothstep(0.45, 0.6, t) * (1.0 - smoothstep(0.78, 0.86, t))) # he works it once: gold on gold
	var head: Vector3 = voss.call("head")
	_shoot(head + Vector3(-2.0, -0.12, 1.35).lerp(Vector3(-1.9, -0.12, 1.5), t / (2.0 * BEAT)), head + Vector3(-0.08, -0.02, 0.0), 25.0, 0.03)
	_loop("throne_loop", 0.35, 0.94)


func _enter_gang() -> void:
	for i in gang.size():
		var g := gang[i]
		g.visible = true
		g.play_action("")
		g.rotation.y = 0.0
		# they really walk up to the mark, each for a time of his own, so no two feet come down together
		var pace: float = CREW[i][3]
		var lead := 1.3 + 0.31 * i
		g.global_position = HOG_MOUTH + Vector3(-float(CREW[i][1]), 0, float(CREW[i][2]) + 0.6 + pace * lead)
		_walk(i, 0.0)
		for k in int(lead * 30.0):
			_walk(i, 1.0 / 30.0)
	_lamp(0, HOG_MOUTH + Vector3(0, 2.4, 4.2), Color("ff2e9c"), 0.9, 9.0)
	_lamp(1, HOG_MOUTH + Vector3(-5.5, 3.2, 0.5), Color("ff2e9c"), 0.6, 7.0)
	_lamp(2, HOG_MOUTH + Vector3(4.2, 2.2, -7.0), Color(1.0, 0.7, 0.48), 1.7, 9.0)


## One step of one man. By hand: his feet are planted against where he stands, so he has to be moved first.
func _walk(i: int, dt: float) -> void:
	var g := gang[i]
	var pace: float = CREW[i][3]
	g.global_position.z -= pace * dt
	g.locomotion(pace, dt)
	if dt > 0.0:
		g.advance(dt)


func _gang(t: float, dt: float) -> void:
	for i in gang.size():
		_walk(i, dt)
	var lead := HOG_MOUTH + Vector3(0, 0, -0.5 - 1.0 * t)
	_shoot(lead + Vector3(0.75 - 0.1 * t, 0.62, -4.5 + 0.12 * t), lead + Vector3(0.05, 1.2, 0.6), 38.0, 0.25)


## Laid over whatever he is doing: one slow roll of the head toward his shoulder.
class Neck extends SkeletonModifier3D:
	var tilt := 0.0

	func _process_modification() -> void:
		var sk := get_skeleton()
		for row: Array in [["neck", 0.45], ["head", 0.55]]:
			var i := sk.find_bone(row[0])
			if i >= 0:
				var above := sk.get_bone_global_pose(sk.get_bone_parent(i)).basis.orthonormalized()
				var want := Basis(Vector3.BACK, deg_to_rad(tilt * float(row[1]))) * sk.get_bone_global_pose(i).basis.orthonormalized()
				sk.set_bone_pose_rotation(i, (above.inverse() * want).get_rotation_quaternion())


func _enter_brute() -> void:
	_enter_gang()
	for i in gang.size():
		gang[i].global_position.z -= 5.4 + (0.0 if i == 2 else -1.1)
	for k in 12:
		_brute(0.0, 1.0 / 30.0)


## The others walk on past; he stops, looks at us and lets his neck crack. That is all.
func _brute(t: float, dt: float) -> void:
	for i in gang.size():
		if i != 2:
			_walk(i, dt)
	var b := gang[2]
	b.locomotion(0.0, dt)
	b.set_look(b.global_position + Vector3(0.6, 1.62, -2.4))
	if dt > 0.0:
		b.advance(dt)
	_neck.set("tilt", 19.0 * smoothstep(0.35, 0.7, t) * (1.0 - smoothstep(0.95, 1.2, t)))
	_shoot(b.global_position + Vector3(0.6, 1.5, -2.2 + 0.12 * t), b.global_position + Vector3(0.02, 1.68, 0.0), 32.0, 0.1)


const FLOAT_SOFT := 0.05 ## nobody stands on locked knees


func _enter_edge() -> void:
	hero.visible = true
	hero.call("place", _ramp(-2.0)[0], Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", true)
	hero.call("act", "cruise", 1.2, FLOAT_SOFT)
	hero.call("settle", 0.6)


## The board rolls to the edge and stops with the nose over nothing. He is behind his voice: we have his back.
func _edge(t: float, dt: float) -> void:
	var gone := 1.65 * _ease_out(clampf(t / 1.7, 0.0, 1.0))
	var here: Array = _ramp(-2.0 + gone)
	hero.call("go", here[0], Vector3.LEFT, Vector3.UP, dt)
	# he rides, then he stops and his weight goes forward over the front foot and comes back
	var stop := smoothstep(1.0, 1.7, t) * (1.0 - smoothstep(1.8, 2.6, t))
	if t < 1.35:
		hero.call("act", "cruise", 1.2 + t, FLOAT_SOFT)
	else:
		hero.call("act", "stand_loop", t - 1.35, FLOAT_SOFT + 0.09 * stop, {1: Vector3(6.0 * stop, 0, 0), 5: Vector3(0, 0, 14.0 * stop), 11: Vector3(0, 0, -14.0 * stop)})
	hero.call("pose", dt)
	var lip: Vector3 = _ramp(0.0)[0]
	var u := t / (4.0 * BEAT)
	_shoot(lip + Vector3(1.95, 0.24, -1.2).lerp(Vector3(1.75, 0.34, -1.3), u), lip + Vector3(-0.2, 0.42, 0.1).lerp(Vector3(-0.4, 0.62, 0.1), u), 48.0, 0.08)
	_loop("roll_wood", 0.3 * (1.0 - clampf(t / 1.6, 0.0, 1.0)))
	_loop("wind", 0.5)


const TIP := 0.4 ## seconds before the cut that he lets it go


func _tip(t: float) -> float:
	return -0.35 + 0.5 * 2.2 * pow(maxf(0.0, t - (8.0 * BEAT - TIP)), 2.0)


func _enter_above() -> void:
	_seat_voss(-90.0)
	hero.visible = true
	hero.call("place", _ramp(-0.35)[0], Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", true)
	hero.call("act", "stand_loop", 1.4, FLOAT_SOFT)
	hero.call("settle", 1.0)


func _above(t: float, dt: float) -> void:
	_move_voss(dt, 0.12)
	# he breathes, rolls his shoulders, looks the thing over, then sinks and lets it go
	var roll := smoothstep(1.5, 1.95, t) * (1.0 - smoothstep(2.1, 2.7, t))
	var sink := smoothstep(3.7, 5.2, t)
	var here: Array = _ramp(_tip(t))
	hero.set("crouch", sink * 0.8)
	hero.call("go", here[0], here[2] if t > 5.0 else Vector3.LEFT, here[1] if t > 5.0 else Vector3.UP, dt)
	hero.call("act", "stand_loop", 1.4 + t, FLOAT_SOFT + 0.05 * roll + 0.24 * sink, {
		1: Vector3(9.0 * sink, 0, 0), 2: Vector3(-7.0 * roll, 9.0 * roll, 0), 4: Vector3(12.0 * smoothstep(2.7, 3.2, t) * (1.0 - sink), 0, 0),
		5: Vector3(14.0 * roll, 0, 20.0 * sink), 11: Vector3(14.0 * roll, 0, -20.0 * sink)})
	hero.call("pose", dt)
	var at: Vector3 = _ramp(-0.35)[0]
	var u := smoothstep(0.0, 1.0, clampf(t / (4.6 * BEAT), 0.0, 1.0)) * 0.9 + 0.1 * t / (8.0 * BEAT)
	_shoot(at + Vector3(2.0, 0.25, 0.75).lerp(Vector3(2.9, 2.25, 1.0), u), at + Vector3(-3.0, 0.5, 0.1).lerp(Vector3(-9.0, -2.6, 0.15), u), lerpf(58.0, 50.0, u), 0.14)
	_loop("wind", 0.7)
	_loop("roll_wood", 0.35 * smoothstep(8.0 * BEAT - TIP, 8.0 * BEAT, t))


func _enter_drop() -> void:
	hero.visible = true
	hero.call("place", _ramp(-0.17)[0], Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", true) # chest to the lens from here on
	hero.set("crouch", 0.8)
	hero.call("act", "kickflip", 0.55, 0.26)
	hero.call("settle", 0.7)


func _drop(t: float, dt: float) -> void:
	var s := -0.17 + 0.88 * t + 4.55 * t * t
	var here: Array = _ramp(minf(s, _way_at[-1] - 0.2))
	# in over the edge folded up, long on the slope, pressed down again where it bends back up under him
	var press := smoothstep(1.55, 2.1, t)
	var open := smoothstep(0.35, 0.85, t) * (1.0 - press)
	var reach := smoothstep(0.7, 1.2, t) * (1.0 - smoothstep(1.7, 2.2, t))
	hero.set("crouch", 0.8 - 0.5 * open)
	hero.call("go", here[0], here[2], here[1], dt)
	var chatter := _noise.get_noise_1d(t * 160.0) * minf(t, 1.5)
	hero.call("act", "kickflip", 0.55 + 0.44 * t, 0.26 - 0.2 * open + 0.03 * press + 0.02 * chatter, {
		1: Vector3(12.0 * (1.0 - open) + 5.0 * open, 0, 3.0 * chatter), 2: Vector3(0, -10.0 * reach, 2.0 * chatter), 4: Vector3(-8.0 * press, 0, 0),
		5: Vector3(-12.0 * reach, 0, 38.0 * reach + 10.0 * press), 6: Vector3(0, 0, 10.0 * chatter), 11: Vector3(10.0 * reach, 0, -16.0 * reach - 22.0 * press)})
	hero.call("pose", dt)
	# the camera leaves with him and cannot keep up
	var mine: Array = _ramp(clampf(-0.3 + 0.86 * t + 4.2 * t * t, -0.3, _way_at[-1]))
	var at: Vector3 = here[0]
	var eye: Vector3 = (mine[0] as Vector3) + Vector3(-2.2 + 1.7 * smoothstep(0.0, 1.8, t), 0.55, 2.4 - 0.3 * smoothstep(0.4, 2.0, t))
	_shoot(eye, at + Vector3(-0.2, 0.75, 0.0), lerpf(50.0, 64.0, smoothstep(0.4, 2.2, t)), 0.3 + 0.7 * smoothstep(0.6, 2.4, t))
	_loop("roll_wood", clampf(0.4 + t * 0.5, 0.0, 1.4), 0.75 + 0.3 * t)
	_loop("wind", clampf(0.3 + t * 0.45, 0.0, 1.3), 0.9 + 0.2 * t)


func _enter_stir() -> void:
	_seat_voss(-104.0)
	voss.get("hands").set("rest_r", 1.0)
	_lamp(0, voss.global_position + Vector3(2.6, 3.2, -3.4), Color("19b5ff"), 0.0, 9.0)


func _stir(t: float, dt: float) -> void:
	_move_voss(dt, 0.05)
	voss.rotation.y += dt * 0.34
	(voss.get("seat") as Node).set("lean", 0.5 * smoothstep(0.1, 0.8, t))
	(voss.get("seat") as Node).set("arms", 1.0)
	(voss.get("body") as Humanoid).set_look(voss.global_position + Vector3(8.0, 3.0, 3.0))
	_lamps[0].light_energy = 5.0 * smoothstep(0.1, 1.2, t)
	var head: Vector3 = voss.call("head")
	_shoot(head + Vector3(-3.3, -0.35, 2.7).lerp(Vector3(-2.8, -0.3, 2.4), t / (2.0 * BEAT)), head + Vector3(0, -0.12, 0), 34.0, 0.08)
	_loop("throne_loop", 0.5, 1.0 + 0.1 * t)
	_loop("roll_wood", 0.15 + 0.35 * t, 1.2)


# The flight, 33.72 to 37.33: one jump of 1.25 s of his time, told by four lenses. Every one of them runs at
# about a third to a half of life, and he is busy in all of them. Cuts overlap a little, as they do on film.

const POP_AT := 33.725 ## film time the wheels leave the lip


## From the lip to the tip of the first horn, `k` 0..1 of the way.
func _arc(k: float) -> Vector3:
	var a: Vector3 = _ramp(_way_at[-1])[0]
	var b := _horn_top(-0.9)
	return a.lerp(b, k) + Vector3.UP * 4.0 * 3.4 * k * (1.0 - k) * lerpf(1.15, 0.85, k)


## Put him on the arc for this moment of the film.
func _fly(dt: float, rate: float) -> Vector3:
	var k := (time - POP_AT) / (56.0 * BEAT - POP_AT)
	if k < 0.0: # still on the wood
		var here: Array = _ramp(_way_at[-1] + k * (56.0 * BEAT - POP_AT) * rate * 8.0)
		hero.call("go", here[0], here[2], here[1], dt * rate)
		return here[0]
	if not _popped:
		_popped = true
		hero.call("pop", 1.0)
	var at := _arc(k)
	hero.call("go", at, Vector3.LEFT, Vector3.UP.rotated(Vector3.BACK, lerpf(-0.3, 0.08, smoothstep(0.0, 1.0, k))), dt * rate)
	return at


func _ready_hero(take: String, at: float, soft: float, aloft: bool) -> void:
	hero.visible = true
	_popped = aloft # no second pop after a cut
	hero.call("place", _arc(maxf(0.0, (time - POP_AT) / (56.0 * BEAT - POP_AT))) if aloft else _ramp(_way_at[-1] - 1.4)[0], Vector3.LEFT, Vector3.UP if aloft else _ramp(_way_at[-1] - 1.4)[1], 1 if aloft else 0)
	hero.set("switch_stance", true)
	hero.call("act", take, at, soft)
	hero.call("settle", 0.5)


const POP_RATE := 0.40


func _enter_pop() -> void:
	hero.set("crouch", 0.9)
	_ready_hero("kickflip", TAKE_POP - 0.158, 0.1, false)
	_lamp(0, _ramp(_way_at[-1])[0], Color("19b5ff"), 2.6, 5.0)


## Long lens, low: the tail goes down, the knees come up, the front foot flicks it.
func _pop(t: float, dt: float) -> void:
	var own := TAKE_POP - 0.158 + POP_RATE * t
	var up := smoothstep(TAKE_POP, TAKE_POP + 0.12, own)
	var tuck := smoothstep(TAKE_POP + 0.05, TAKE_POP + 0.2, own)
	hero.set("crouch", 0.9 * (1.0 - up))
	var f := clampf((own - 1.967) / 0.333, 0.0, 1.0)
	hero.set("flip_kind", "kickflip" if f > 0.0 and f < 1.0 else "")
	hero.set("flip_t", f)
	hero.call("act", "kickflip", own, 0.1 * (1.0 - up), {1: Vector3(10.0 * tuck, 0, 0), 4: Vector3(12.0 * tuck, 0, 0), 5: Vector3(0, 0, 16.0 * up), 11: Vector3(0, 0, -16.0 * up)})
	var at := _fly(dt, POP_RATE)
	hero.call("pose", dt * POP_RATE)
	_lamps[0].global_position = at + Vector3(0.4, -0.7, 1.4)
	_shoot(Vector3(110.3, 3.3, -79.2), at + Vector3(-0.05, 0.6 - 0.1 * up, 0.0), 25.0 + 5.5 * up, 0.1)
	_loop("wind", 0.45, 0.6)
	_loop("roll_wood", 0.9 * (1.0 - up), 0.6)


const CATCH_FROM := 2.17
const CATCH_RATE := 0.40


func _enter_catch() -> void:
	_ready_hero("kickflip", CATCH_FROM, 0.0, true)
	_lamp(0, hero.global_position + Vector3(-0.8, 0.9, 1.6), Color(1.0, 0.95, 0.9), 0.7, 4.0)


## The feet: it comes round, the back foot has it, then the front one, and it stops dead.
func _catch(t: float, dt: float) -> void:
	var own := CATCH_FROM + CATCH_RATE * t
	var f := clampf((own - 1.967) / 0.333, 0.0, 1.0)
	hero.set("flip_kind", "kickflip" if f < 1.0 else "")
	hero.set("flip_t", f)
	hero.call("act", "kickflip", own)
	var at := _fly(dt, CATCH_RATE)
	hero.call("pose", dt * CATCH_RATE)
	_lamps[0].global_position = at + Vector3(-0.8, 0.9, 1.6)
	var jolt := 0.012 * exp(-maxf(0.0, own - 2.30) * 60.0) * float(own >= 2.30)
	_shoot(at + Vector3(-1.5, 0.42, 2.5), at + Vector3(-0.05, 0.16 - jolt, 0.0), 26.0, 0.12)
	_loop("wind", 0.4, 0.6)


func _enter_over() -> void:
	_seat_voss(180.0)
	voss.get("hands").set("rest_r", 1.0)
	voss.get("hands").set("face", 1.0)
	_settle_voss(0.6)
	_ready_hero("kickflip", 2.30, 0.0, true)
	_lamp(0, hero.global_position, Color(0.75, 0.9, 1.0), 6.0, 5.0)
	_lamp(1, THRONE_AT + Vector3(-1.6, 4.0, 3.4), Color(1.0, 0.8, 0.55), 2.6, 5.5)


## From below the throne: Voss, and what is coming over the top at him. He opens up on the way down.
func _over(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	var u := t / (2.0 * BEAT)
	voss.get("hands").set("gaze", Vector2(58.0, 24.0) * smoothstep(0.12, 0.42, u))
	voss.call("open_jaw", 0.7 * smoothstep(0.5, 0.75, u))
	var open := smoothstep(0.0, 0.7, u)
	hero.call("act", "kickflip", 2.30 + 0.36 * t, 0.0, {1: Vector3(-6.0 * open, 0, 0), 2: Vector3(-6.0 * open, 0, 0), 5: Vector3(0, 0, 42.0 * open), 11: Vector3(0, 0, -42.0 * open), 4: Vector3(10.0, 0, 0)})
	var at := _fly(dt, 0.4)
	hero.call("pose", dt * 0.4)
	_lamps[0].global_position = at + Vector3(-0.8, -0.8, 1.2)
	_shoot(Vector3(99.6, 3.6, -79.3), Vector3(106.4, 7.5, -83.4).lerp(Vector3(105.8, 7.3, -83.4), u), lerpf(29.0, 27.0, u), 0.12)
	_loop("wind", 0.45 + 0.2 * u, 0.7)
	_loop("throne_loop", 0.5, 0.9)


func _enter_reach() -> void:
	_seat_voss(180.0)
	voss.get("hands").set("duck", 1.0)
	_ready_hero("fs_5050", 2.66, 0.0, true)
	_lamp(0, _horn_top(-0.9) + Vector3(0.8, 0.8, 1.4), Color(1.0, 0.85, 0.6), 2.2, 4.5)


## The tip of the horn, and two trucks looking for it.
func _reach(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	var u := t / BEAT
	hero.set("grind_kind", "")
	hero.call("act", "fs_5050", lerpf(2.66, 2.881, u), 0.05 * u, {5: Vector3(0, 0, 25.0), 11: Vector3(0, 0, -25.0)})
	_fly(dt, 0.35)
	hero.call("pose", dt * 0.35)
	var tip := _horn_top(-0.9)
	_shoot(tip + Vector3(-1.9, 0.15, 3.0), tip + Vector3(0.45 - 0.35 * u, 0.5, 0.0), 32.0, 0.12)
	_loop("wind", 0.6, 0.8)


func _on_horn(s: float, dt: float) -> Vector3:
	var at := _horn_top(s)
	var next := _horn_top(minf(s + 0.02, 1.0))
	var along := (next - at).normalized() if next.distance_to(at) > 0.001 else Vector3.LEFT
	hero.set("grind_kind", "50-50")
	hero.call("go", at, along, Vector3.FORWARD.cross(along), dt)
	_sparks.global_position = at + Vector3(0.22, 0.03, 0.0)
	_spray.global_position = at + Vector3(-0.2, 0.03, 0.0)
	return at


func _enter_grind() -> void:
	_seat_voss(180.0)
	hero.visible = true
	hero.call("place", _horn_top(-0.9), Vector3.LEFT, Vector3.UP, 2)
	hero.set("switch_stance", true)
	hero.set("grind_kind", "50-50")
	hero.call("settle", 0.6)
	_lamp(1, THRONE_AT + Vector3(1.6, 4.0, 3.4), Color(1.0, 0.76, 0.46), 2.4, 5.5)
	_lamp(0, _horn_top(-0.9), Color(1.0, 0.8, 0.55), 2.4, 5.0)
	_sparks.emitting = true
	_spray.emitting = true


## On top of the Baron.
func _grind(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	var u := t / (2.0 * BEAT)
	var give := exp(-t * 5.0) # the landing on it goes through his knees
	hero.set("balance", 0.55 * sin(t * 6.0))
	hero.set("crouch", 0.0)
	hero.call("act", "", 0.0, 0.0, {1: Vector3(14.0 * give, 0, 5.0 * sin(t * 6.0)), 5: Vector3(0, 0, 22.0 + 14.0 * sin(t * 6.0)), 11: Vector3(0, 0, -22.0 + 14.0 * sin(t * 6.0))})
	var at := _on_horn(lerpf(-0.9, 0.25, u), dt * 0.6)
	hero.call("pose", dt * 0.6)
	voss.get("hands").set("duck", smoothstep(0.02, 0.25, t))
	_lamps[0].global_position = at + Vector3(0.5, -0.1, 0.9)
	_lamps[0].light_energy = 2.2 + 1.6 * _noise.get_noise_1d(t * 90.0)
	var mid := voss.global_position + Vector3(0, 3.6, 0)
	_shoot(Vector3(lerpf(mid.x + 1.2, mid.x - 0.6, u), mid.y - 0.7, mid.z + 4.3), Vector3(lerpf(mid.x, at.x, 0.7), mid.y + 0.7, mid.z), 41.0, 0.6)
	_loop("grind_neon", 1.2, 0.85)
	_loop("grind", 1.0, 0.8)
	_loop("throne_loop", 0.5, 0.86)


const OFF_AT := 0.333 ## seconds into the shot: the horn gives
const DOWN_AT := 1.333 ## and the wheels are on wood again
const DOWN_X := 95.6


func _enter_leave() -> void:
	_enter_grind()
	voss.get("hands").set("duck", 1.0)
	hero.call("place", _horn_top(0.25), Vector3.LEFT, Vector3.UP, 2)
	hero.set("grind_kind", "50-50")
	hero.call("settle", 0.4)
	_lamp(2, Vector3(97.5, 5.5, -79.5), Color(0.75, 0.88, 1.0), 3.0, 11.0)
	_popped = false


## Wide, from the side, and nobody cuts: off the end of the horn, over, down, and away.
func _leave(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	var from := _horn_top(0.86)
	var to: Vector3 = _off(DOWN_X)[0]
	var at := from
	if t < OFF_AT:
		at = _on_horn(lerpf(0.25, 0.86, t / OFF_AT), dt)
		_loop("grind_neon", 1.2, 0.95)
		_loop("grind", 1.0, 0.9)
	elif t < DOWN_AT:
		if not _popped:
			_popped = true
			hero.set("grind_kind", "")
			hero.call("pop", 1.0)
			voss.call("snap")
			_sparks.emitting = false
			_spray.emitting = false
		var k := (t - OFF_AT) / (DOWN_AT - OFF_AT)
		at = from.lerp(to, k) + Vector3.UP * 4.0 * 2.0 * k * (1.0 - k)
		var fold := sin(PI * minf(k * 1.25, 1.0))
		hero.call("go", at, Vector3.LEFT, Vector3.UP.lerp(_off(DOWN_X)[1], smoothstep(0.4, 1.0, k)), dt)
		# tucked over the top, long legs reaching for the wood
		hero.call("act", "fs_5050", lerpf(3.167, 3.50, k), 0.30 * fold, {1: Vector3(20.0 * fold, 0, 0), 2: Vector3(0, 16.0 * fold, 0), 5: Vector3(18.0 * fold, 0, 46.0 * (1.0 - 0.5 * k)), 6: Vector3(30.0 * fold, 0, 0), 11: Vector3(-26.0 * fold, 0, 18.0 * fold - 20.0 * k), 12: Vector3(34.0 * fold, 0, 0)})
		_loop("wind", 0.8, 1.0)
	else:
		var s := t - DOWN_AT
		if not _landed:
			_landed = true
			hero.call("land", 9.0)
		var x := DOWN_X - 8.5 * s
		var here: Array = _off(x)
		at = here[0]
		hero.call("go", at, Vector3.LEFT, here[1], dt)
		var deep := smoothstep(0.0, 0.09, s) * (1.0 - smoothstep(0.22, 0.62, s))
		hero.call("act", "kickflip", 2.427 + 0.9 * s, 0.34 * deep, {1: Vector3(20.0 * deep, 0, 0), 5: Vector3(0, 0, 26.0 * deep), 11: Vector3(0, 0, -26.0 * deep)})
		_loop("roll_wood", 1.2, 1.0)
	hero.call("pose", dt)
	_lamps[0].global_position = at + Vector3(0.3, 0.4, 1.5)
	_lamps[0].light_color = Color(1.0, 0.9, 0.78)
	_lamps[0].light_energy = 2.4 - 1.6 * smoothstep(0.9, 1.3, t)
	voss.get("hands").set("duck", 1.0 - 0.35 * smoothstep(1.0, 1.9, t))
	# the throne stays in the picture until he has landed; then we go with him
	var middle := Vector3(101.6, 6.4, RAMP_Z)
	var with_him := smoothstep(0.35, 1.25, t)
	var hit := exp(-(t - DOWN_AT) * 7.0) * float(t >= DOWN_AT)
	_shoot(Vector3(94.6, 2.0, -73.2), middle.lerp(Vector3(at.x + 0.9, at.y + 1.0, at.z), with_him * 0.9), lerpf(41.0, 22.0, with_him), 0.2 + 1.8 * hit)
	_loop("throne_loop", 0.4, 0.75)


const HORN_AT := 0.667 ## seconds into the shot it arrives


func _enter_lap() -> void:
	_seat_voss(180.0)
	var hands: Node = voss.get("hands")
	hands.set("face", 1.0) # at the horn, then at us
	hands.set("hold", 1.0)
	hands.set("duck", 0.9)
	(voss.get("seat") as Node).set("arms", 0.0)
	_settle_voss(1.0)
	_lamp(0, THRONE_AT + Vector3(2.4, 4.4, 5.2), Color(1.0, 0.88, 0.7), 2.2, 11.0)
	_lamp(1, voss.call("head") + Vector3(0.7, 0.3, 1.5), Color(1.0, 0.92, 0.8), 1.7, 2.9)


## Nobody moves but him. He comes up, it comes down, he looks at it, he looks at us.
func _lap(t: float, dt: float) -> void:
	_move_voss(dt, 0.0)
	var hands: Node = voss.get("hands")
	voss.call("fall_in_lap", t, HORN_AT)
	var hit := exp(-(t - HORN_AT) * 6.0) * float(t >= HORN_AT)
	voss.global_position.y -= 0.16 * hit * cos((t - HORN_AT) * 14.0) # the throne takes the weight
	hands.set("duck", 0.9 * (1.0 - smoothstep(0.05, 0.55, t)) + 0.34 * hit)
	hands.set("look_down", smoothstep(HORN_AT + 0.03, HORN_AT + 0.2, t) * (1.0 - smoothstep(1.2, 1.42, t)))
	voss.call("open_jaw", 0.75 * _talk(dt))
	hands.set("gaze", Vector2(0.0, -2.0 + 3.0 * _mouth))
	var at := THRONE_AT
	var u := smoothstep(0.7, 3.0, t) # one slow push while he makes up his mind to say it
	var eye := at + Vector3(-0.15, 2.75, lerpf(5.6, 4.3, u))
	_shoot(eye, at + Vector3(-0.15, lerpf(2.2, 2.4, u), 0), lerpf(38.0, 30.0, u), 0.7 * hit)
	_loop("throne_loop", 0.25, 0.6)


## How far his jaw is open: as loud as he is.
func _talk(dt: float) -> float:
	var level := 0.0
	if _voice.playing:
		level = clampf(db_to_linear(AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index(_voice.bus), 0)) * 2.2, 0.0, 1.0)
	_mouth = lerpf(_mouth, level, 1.0 - exp(-dt * (38.0 if level > _mouth else 20.0)))
	return _mouth


func _enter_away() -> void:
	hero.visible = true
	hero.call("place", _off(91.0)[0], Vector3.LEFT, Vector3.UP)
	hero.set("switch_stance", true)
	hero.call("act", "push", 0.6, FLOAT_SOFT)
	hero.call("settle", 0.5)


## His back and his voice. He is already on his way to the next thing.
func _away(t: float, dt: float) -> void:
	var x := 91.0 - 3.4 * t
	hero.call("go", _off(x)[0], Vector3.LEFT, Vector3.UP, dt)
	hero.call("act", "push", 0.6 + t, FLOAT_SOFT)
	hero.call("pose", dt)
	var at := _off(x)[0] as Vector3
	_shoot(_off(91.0)[0] + Vector3(3.2 - 2.6 * t, 0.55, 0.9), at + Vector3(-1.0, 0.95 + 0.12 * t, 0.0), 42.0, 0.2)
	_loop("roll_wood", 0.7, 0.9)


func _enter_title() -> void:
	titles.call("wordmark", 0.25 * BEAT, 1.0 * BEAT)
	var look := _look()
	if look:
		look.call("set_mood", "title", 0.001)
		if look.has_method("cine_end"):
			look.call("cine_end")
	_open_stage()


## The title screen's own camera, reached from a little higher and further away.
func _title(t: float, _dt: float) -> void:
	var home: Camera3D = G.camera
	if home == null or not is_instance_valid(home):
		return
	var k := 1.0 - _ease_out(clampf(t / (2.7 * BEAT), 0.0, 1.0))
	var to := home.get_camera_transform() # with its lens shift
	var pivot := G.player.global_position + Vector3(0, 1.1, 0) if is_instance_valid(G.player) else to.origin - to.basis.z * 3.0
	var from := to.translated(-pivot).rotated(Vector3.UP, 0.35 * k).translated(pivot)
	from.origin += Vector3(0, 0.5 * k, 0) + from.basis.z * 1.6 * k
	cam.global_transform = from
	cam.fov = lerpf(home.fov, 50.0, k)
	titles.set("bars", minf(float(titles.get("bars")), 1.0 - smoothstep(0.5, 1.7, t)))


# ---------------------------------------------------------------- the crew behind the camera

## `shake`: the operator's hand, in degrees or so.
func _shoot(eye: Vector3, at: Vector3, fov: float, shake: float = 0.0) -> void:
	var gentle := 0.35 if G.settings.get("reduce_motion", false) else 1.0
	cam.look_at_from_position(eye, at, Vector3.UP)
	var n := Vector3(_noise.get_noise_2d(time * 2.2, 0.0), _noise.get_noise_2d(time * 1.9, 50.0), _noise.get_noise_2d(time * 1.4, 90.0)) * deg_to_rad(shake * 2.0 * gentle)
	cam.rotate_object_local(Vector3.RIGHT, n.x)
	cam.rotate_object_local(Vector3.UP, n.y)
	cam.rotate_object_local(Vector3.BACK, n.z)
	cam.fov = fov


static func _ease(u: float) -> float:
	return smoothstep(0.0, 1.0, u) * 0.75 + clampf(u, 0.0, 1.0) * 0.25


static func _ease_out(u: float) -> float:
	return 1.0 - pow(1.0 - u, 3.0)


func _lamp(i: int, at: Vector3, color: Color, energy: float, reach: float) -> void:
	var l := _lamps[i]
	l.global_position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.visible = true


static func _bone(h: Humanoid, bone: String) -> Vector3:
	if h.skeleton == null:
		return h.global_position + Vector3.UP * 1.6
	return h.skeleton.global_transform * h.skeleton.get_bone_global_pose(h.skeleton.find_bone(bone)).origin


## Voss on his throne in the hoop, whole, looking along `degrees` (-90 west over the city, 180 south, to our side).
func _seat_voss(degrees: float) -> void:
	voss.visible = true
	voss.call("whole")
	voss.rotation = Vector3(0, deg_to_rad(-degrees), 0)
	voss.global_position = THRONE_AT
	var hands: Node = voss.get("hands")
	hands.set("duck", 0.0)
	hands.set("look_down", 0.0)
	hands.set("face", 0.0)
	hands.set("rest_r", 0.0)
	hands.set("gaze", Vector2.ZERO)
	_mouth = 0.0
	var seat: Node = voss.get("seat")
	if seat:
		seat.set("lean", 0.0)
		seat.set("arms", 1.0)
	(voss.get("body") as Humanoid).clear_look()


## Let him finish turning his head before anybody sees it.
func _settle_voss(seconds: float) -> void:
	for i in int(seconds * 20.0):
		(voss.get("body") as Humanoid).advance(0.05)


func _move_voss(dt: float, bob: float) -> void:
	voss.call("advance", dt)
	voss.global_position = THRONE_AT + Vector3(0, sin(time * 1.1) * bob, 0)


func _horn_top(s: float) -> Vector3:
	return (voss.get("horns") as Node3D).global_transform * (Voss.curve(s) as Vector3)


## [point, up, travel] on the roll-in, `s` metres from the edge of the deck.
func _ramp(s: float) -> Array:
	# both trucks touch, whatever the curve does between them
	var back: Vector3 = _along(_way, _way_at, s - TRUCK)[0]
	var front: Vector3 = _along(_way, _way_at, s + TRUCK)[0]
	var d := (front - back).normalized()
	return [(front + back) * 0.5, Vector3(d.y, -d.x, 0.0), d]


func _off(x: float) -> Array:
	var n := _out.size()
	for i in n - 1:
		if x <= _out[i].x and x >= _out[i + 1].x:
			var a := _out[i]
			var b := _out[i + 1]
			var p := a.lerp(b, (a.x - x) / maxf(a.x - b.x, 0.0001))
			var d := (b - a).normalized()
			return [Vector3(p.x, p.y, RAMP_Z), Vector3(d.y, -d.x, 0.0), Vector3(d.x, d.y, 0.0)]
	return [Vector3(x, _out[-1].y if x < _out[-1].x else _out[0].y, RAMP_Z), Vector3.UP, Vector3.LEFT]


static func _along(way: PackedVector2Array, at: PackedFloat32Array, s: float) -> Array:
	var i := clampi(at.bsearch(s) - 1, 0, way.size() - 2)
	var k := (s - at[i]) / maxf(at[i + 1] - at[i], 0.0001)
	var p := way[i].lerp(way[i + 1], k)
	# the slope is eased over a metre, so he does not click from facet to facet
	var a := way[maxi(i - 2, 0)]
	var b := way[mini(i + 3, way.size() - 1)]
	var d := (b - a).normalized()
	return [Vector3(p.x, p.y, RAMP_Z), Vector3(d.y, -d.x, 0.0), Vector3(d.x, d.y, 0.0)]


## The real ramp, from its colliders: the parks owner may move it.
func _survey() -> void:
	_way.clear()
	_way_at.clear()
	_out.clear()
	var space := (get_viewport() as Viewport).find_world_3d().direct_space_state if get_viewport().find_world_3d() else null
	var x := 149.0
	while x >= 113.9:
		_way.append(Vector2(x, _height(space, x, 17.2, RAMP)))
		x -= 0.25
	_way.append(Vector2(113.86, _height(space, 113.86, 17.2, RAMP)))
	# metres are counted from the edge of the deck
	var edge := 0
	for i in _way.size():
		if _way[i].x >= 146.0:
			edge = i
	var sum := 0.0
	for i in _way.size():
		if i > 0:
			sum += _way[i].distance_to(_way[i - 1])
		_way_at.append(sum)
	var zero := _way_at[edge]
	for i in _way_at.size():
		_way_at[i] -= zero
	x = 99.7
	while x >= 84.0:
		_out.append(Vector2(x, _height(space, x, 3.4, LANDING)))
		x -= 0.25


func _height(space: PhysicsDirectSpaceState3D, x: float, from: float, table: Array) -> float:
	var known := float(table[-1][1])
	for i in table.size() - 1:
		if x <= float(table[i][0]) and x >= float(table[i + 1][0]):
			known = lerpf(table[i][1], table[i + 1][1], (float(table[i][0]) - x) / (float(table[i][0]) - float(table[i + 1][0])))
	if space == null:
		return known
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, from, RAMP_Z), Vector3(x, -1.0, RAMP_Z), 1))
	if hit.is_empty() or absf((hit.position as Vector3).y - known) > 0.8:
		return known
	return (hit.position as Vector3).y


# ---------------------------------------------------------------- coming and going

func _main() -> Node:
	return get_parent()


func _look() -> Node:
	return _main().get("look") as Node if _main() and "look" in _main() else null


static func _bus(want: String, other: String) -> StringName:
	return StringName(want) if AudioServer.get_bus_index(want) >= 0 else (StringName(other) if AudioServer.get_bus_index(other) >= 0 else &"Master")


func _hide_game() -> void:
	var m := _main()
	var out: Array = []
	for key: String in ["hud", "crowd", "visual"]:
		if key in m:
			out.append(m.get(key))
	out.append(get_tree().get_first_node_in_group("missions"))
	for n: Variant in out:
		if n is Node and is_instance_valid(n) and "visible" in n:
			_hid.append([n, n.get("visible")])
			n.set("visible", false)


func _show_game() -> void:
	for row: Array in _hid:
		if is_instance_valid(row[0]) and not (_stage and (row[0] as Node).is_in_group("missions")): # the title's stage keeps the markers away now
			(row[0] as Node).set("visible", row[1])
	_hid.clear()


func _build() -> void:
	cam.name = "IntroCamera"
	cam.far = 1200.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(cam)
	_survey()
	hero = Stunt.new()
	add_child(hero)
	hero.call("dress")
	voss = Voss.new()
	add_child(voss)
	voss.call("build")
	for i in CREW.size():
		var g := Humanoid.create(CREW[i][0], int(CREW[i][4]))
		g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(g)
		gang.append(g)
		g.advance(0.01) # he has his clips from here on; now give him a walk nobody else has
		var walk := Humanoid._baked(CREW[i][5]) if g._base.size() == 3 else {}
		if not walk.is_empty() and not walk.get("crooked", false):
			g._base[1] = walk
		if i == 2 and g.skeleton:
			g.skeleton.add_child(_neck)
	for i in 3:
		var l := OmniLight3D.new()
		l.shadow_enabled = i == 0
		l.light_volumetric_fog_energy = 1.4
		l.visible = false
		add_child(l)
		_lamps.append(l)
	_sparks = VFX.sparks(hero, Color(1.0, 0.66, 0.3))
	_spray = VFX.sparks(hero, Color(1.0, 0.8, 0.5))
	_spray.amount_ratio = 0.4
	for p: GPUParticles3D in [_sparks, _spray]:
		p.top_level = true
		p.emitting = false
	_layer.layer = 30
	add_child(_layer)
	card = Card.new()
	card.set("calm", bool(G.settings.get("reduce_flash", false)))
	_layer.add_child(card)
	titles = Titles.new()
	_layer.add_child(titles)
	_score.bus = _bus("Music", "Master")
	_voice.bus = _bus("Voice", "Master")
	_voice.volume_db = VOICE_DB
	_boom.bus = _bus("Sfx", "Master")
	add_child(_boom)
	add_child(_score)
	add_child(_voice)


## The title screen's stage under the menus: it puts the hero in place and starts its camera.
func _open_stage() -> void:
	var m := _main()
	var menus: Variant = m.get("menus") if "menus" in m else null
	if _stage or not (menus is Node and is_instance_valid(menus)):
		return
	_stage = (menus as Node).get("stage") as Node3D
	for row: Array in _hid:
		if row[0] == m.get("visual"):
			(row[0] as Node3D).visible = true
	if _stage and _stage.has_method("start"):
		_stage.call("start")
	# the game's camera goes there now, not on its next turn: ours starts from where it stands
	var rig: Variant = m.get("rig") if "rig" in m else null
	if rig is Node and rig.has_method("cinematic"):
		(rig as Node)._process(0.0001)
		if is_instance_valid(G.camera):
			G.camera.reset_physics_interpolation()
	var visual: Variant = m.get("visual")
	if visual is Node and visual.has_method("step"):
		for i in 20: # he already stands there when we cut to him
			(visual as Node).call("step", 0.05)


func _end(whole: bool) -> void:
	if not playing:
		return
	playing = false
	Sfx.set_space(_space_was)
	Sfx.set_loop("rain", 0.26)
	for id: String in LOOPS:
		Sfx.set_loop(id, 0.0)
	var look := _look()
	if look and look.has_method("cine_end"):
		look.call("cine_end")
	_show_game()
	if is_instance_valid(G.camera):
		G.camera.make_current()
	_voice.stop()
	var home := _main()
	if whole:
		# the last chord and the wordmark lie over the first moments of the title screen, then free themselves
		if _score.playing:
			_score.reparent(home)
			_score.finished.connect(_score.queue_free)
		var last := _leftover(home)
		titles.reparent(last)
		titles.tree_exited.connect(last.queue_free) # only now: moving house also counts as leaving the tree
		titles.call("leave")
	else:
		_score.stop()
	finished.emit()
	queue_free()


func _leftover(home: Node) -> CanvasLayer:
	var l := CanvasLayer.new()
	l.name = "IntroLast"
	l.layer = 9 # under the menus
	home.add_child(l)
	return l


## Freed from outside (quit, a test, a scene change): the loops must not go on without the picture.
func _exit_tree() -> void:
	if playing:
		playing = false
		Sfx.set_space(_space_was)
		for id: String in LOOPS:
			Sfx.set_loop(id, 0.0)
		var look := _look()
		if look and look.has_method("cine_end"):
			look.call("cine_end")
		_show_game()


# ---------------------------------------------------------------- skipping

func _input(event: InputEvent) -> void:
	if not playing or get_tree().paused:
		return
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	var click := event as InputEventMouseButton
	var touch := event as InputEventScreenTouch
	if key == null and pad == null and click == null and touch == null:
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or (key and key.echo):
		return
	if click and click.button_index > MOUSE_BUTTON_MIDDLE:
		return
	if key and key.keycode in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK, KEY_PRINT, KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_VOLUMEMUTE]:
		return
	Kit.watch_device(event)
	var plain: bool = (key and key.keycode in [KEY_ESCAPE, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]) or (pad and pad.button_index in [JOY_BUTTON_A, JOY_BUTTON_START])
	if plain or _asked:
		skip()
		return
	_asked = true
	_hint_t = HINT_TIME
	# asked again only while the hint is up
	get_tree().create_timer(HINT_TIME, false).timeout.connect(func() -> void: _asked = false)
