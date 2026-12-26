extends "res://tests/play_boss.gd"
## The bot that films the game for reviewers. It plays like somebody who is good at it: it reads the rails
## ahead, links flips, grinds and manuals into lines, fights, and works the menus with key presses.
## It only ever writes virtual_input or sends key events. A scene sets the stage (place, crew, mission) and
## then leaves it alone: no launched speed, no refills, no hidden health.
## Env: SCENES = comma list (default: every scene), SECS = seconds per scene, OUTDIR = folder for jpgs,
##      EVERY = seconds between jpgs, SEED = another run of the same scenes (default 2089)
## SAID=1 also prints every goal, line and toast with its time.
## Prints "FILM scene=.. start=.. end=.." in seconds of the finished film (tools/film.sh cuts at "FILM cut").
## Windowed for pictures (tools/shot.sh, tools/film.sh). Headless it just prints how well it did.

const WALLRIDE := 4
const SKITCH := 5
const DOWN := 6
const TICK := 1.0 / 120.0
const BANK_AT := 14000 ## a line worth this much is brought home

const SCN := {
	"plaza": {"mark": "spawn", "secs": 12.0, "goals": ["plaza", "loop_a"]},
	"cut": {"mark": "cut", "at": Vector3(-109.5, 0.2, 16.0), "face": Vector3(-1, 0, 0), "secs": 14.0, "goals": ["cut_north"], "line": [["wall", -1, 8.0], ["wall", 1, -16.0], ["rail", -120.0, -41.0], ["rail", -121.0, -71.0], ["wall", -1, -98.0]]},
	"row": {"mark": "neon_row", "secs": 8.0, "at": Vector3(-5, 0.2, -157.5), "goals": ["roof_west", "roof_east"], "face": Vector3(0, 0, 1)},
	"roof": {"mark": "roof_west", "secs": 8.0, "goals": ["roof_east"]},
	"yard": {"mark": "yard", "secs": 12.0, "face": Vector3(0, 0, 1), "crew": 8, "near": 15.0, "more": [6, Vector3(128, 0.3, 104)]},
	"heights": {"mark": "heights", "secs": 9.0, "goals": ["boss_arena"]},
	"mega": {"mark": "mega_top", "secs": 9.0, "face": Vector3(-1, 0, 0), "drop_in": true, "goals": ["heights", "loop_b"]},
	"loop": {"mark": "loop_b", "secs": 12.0, "kicker": true, "goals": []},
	"street": {"mark": "hq", "secs": 10.0, "goals": ["spawn"], "heat": 3.0},
	"boss": {"mark": "boss_arena", "secs": 22.0, "boss": true, "finish": 9.0},
	"first": {"mark": "spawn", "secs": 12.0, "mission": "m1"},
	"flood": {"mark": "cut_south", "secs": 14.0, "mission": "m3"},
	"tag": {"mark": "hq", "secs": 18.0, "mission": "m2"},
	"repo": {"mark": "yard", "secs": 14.0, "mission": "m5", "crew": 0, "near": 8.0},
	"shop": {"mark": "shop", "secs": 10.0, "keys": "shop"},
	"map": {"mark": "hq", "secs": 7.0, "keys": "map"},
	"photo": {"mark": "spawn", "secs": 12.0, "keys": "photo", "goals": ["plaza"]},
	"pages": {"mark": "spawn", "secs": 14.0, "keys": "pages"},
}
## Halfway through the story, some hours in: what the free scenes start from.
const MIDGAME := {"money": 6480, "best_combo": 41250, "total_score": 612000, "missions_done": {"m1": true, "m2": true, "m3": true, "m4": true, "m9": true, "m5": true, "m6": true},
	"upgrades": {"pop": 2, "speed": 1, "balance": 2, "armor": 1, "blaster": 1, "overclock": 1}, "turf": {"Diamond Plaza": 1.0, "Neon Row": 0.75, "The Cut": 0.5, "Razorback Yard": 0.25, "Chrome Heights": 0.0},
	"collectibles": {"owned_Diamond Plaza": true, "rep": 6, "tint": 0, "logos": {"1": true, "2": true, "5": true, "12": true, "19": true}, "legend_0": 6240, "legend_9": 4100, "voss_turf": 2,
		"gaps": {"Alley Oop": true, "North Street Hop": true}, "medals": {"m1": 7, "m2": 3, "m3": 3, "m4": 1}}}
const FLIPS: PackedStringArray = ["", "left", "fwd", "back", "right"]
const FLIP_TIME := {"": 0.40, "left": 0.40, "back": 0.45, "fwd": 0.55, "right": 0.50}

var driving := false
var goals_at: Array[Vector3] = []
var fight := false
var bossing := false
var clock := 0.0 ## seconds since the scene began, in game time
var entries: Array[Dictionary] = [] ## every place a rail can be got onto
var plan: Dictionary = {}
var _results_due := false
var _plan_age := 0.0
var _recent: Dictionary = {} ## rail id -> clock when last used
var _trick_n := 0
var _flip := "" ## what the next air is for: a key of FLIPS, "none" or "grab"
var _flip_state := 0 ## 0 waiting, 1 pressed
var _hold := 0.0 ## how long ollie has been down
var _state := GROUND
var _state_t := 0.0
var _swing := 0.0
var _shot := 0.0
var _lean := 0.0
var _dodge := 0.0
var _flat_t := 0.0
var _strict := -0.2 ## how much a rail has to lead toward the goal
var _errand := false ## close to something to do by hand: no tricks, slow in
var _homeward := false ## finishing up: no new tricks
var _curtain: ColorRect
var line: Array = [] ## a run he has skated before, in order: ["flip", 0, z], ["wall", side, z] or ["rail", x, z] of the drain; ["lip"] = come down from the wall onto its coping
var _dice := RandomNumberGenerator.new() ## his own choices, apart from what the crowd rolls
var _bank_at := BANK_AT
var _carve_wall := 0.0 ## side of the wall he is on his way up
var _length := 12.0 ## how long this scene is meant to last
var _oc_done := false
var _big := -99.0 ## clock at the last blow that counted
var _boss_was := -1.0
var _way := 0.0 ## round the ring to the coupling he is after: 1 or -1
var _open_blows := 0 ## that landed while Voss was open
var _run_in := false ## behind the ramp, coming in
var _film_from := -1 ## the movie frame the film starts on
var _straight := false ## lined up with a kicker: ride at it until the wheels leave the ground
var stats := {"bails": 0, "tricks": {}, "banked": 0, "best": 0, "lost": 0, "kills": 0, "worst_ms": 0.0, "worst_at": 0.0}


func _run() -> void:
	if not await boot():
		quit(1)
		return
	current_scene = main # as in the real game: look/ asks the current scene who may block the view
	g.connect("bailed", func() -> void: stats.bails += 1)
	g.connect("trick_landed", func(n: String, _p: int) -> void: stats.tricks[n] = true)
	g.connect("combo_banked", func(n: int, _l: String) -> void:
		stats.banked += n
		stats.best = maxi(stats.best, n))
	g.connect("combo_lost", func() -> void: stats.lost += 1)
	g.connect("mission_finished", func(_id: String, _t: String, _ok: bool, _r: int) -> void: _results())
	g.connect("enemy_downed", func(_k: String, _p: Vector3) -> void: stats.kills += 1)
	g.connect("boss_hp", func(_n: String, left: float) -> void:
		if left < _boss_was - 0.015: # a coin on his guard is no blow
			_big = clock
			if is_instance_valid(boss) and int(boss.get("mode")) == M_STUNNED:
				_open_blows += 1
		_boss_was = left)
	if OS.has_environment("SAID"): # everything the game tells the player, with the scene clock
		var last := [""]
		g.connect("mission_objective", func(what: String, _p: float) -> void:
			if what != last[0]:
				last[0] = what
				print("PLAY %5.1f  GOAL  %s" % [clock, what.replace("\n", " | ")]))
		g.connect("subtitle", func(who: String, what: String, _d: float) -> void: print("PLAY %5.1f  SAYS  %s: %s" % [clock, who, what]))
		g.connect("toast", func(what: String, _k: String) -> void: print("PLAY %5.1f  TOAST %s" % [clock, what]))
		g.connect("mission_finished", func(id: String, _t: String, ok: bool, _r: int) -> void: print("PLAY %5.1f  %s %s" % [clock, "WON" if ok else "FAILED", id]))
	_survey()
	physics_frame.connect(_drive)
	var names: PackedStringArray = OS.get_environment("SCENES").split(",", false)
	if names.is_empty():
		names = PackedStringArray(SCN.keys())
	for n in names:
		if SCN.has(n):
			await _scene(n, SCN[n])
		else:
			print("NO SCENE ", n)
	await _ride_out()
	await _fade(1.0)
	print("FILM done=%.2f" % _film_time())
	quit()


# --- stage ----------------------------------------------------------------------

func _scene(name: String, c: Dictionary) -> void:
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 2089)
	var missions: Node = main.get("missions")
	if _film_from < 0:
		await _fade(1.0, 1)
	await _ride_out()
	await _fade(1.0)
	driving = false
	var menus: Node = main.get("menus")
	if _results_due:
		_results_due = false
		await create_timer(1.0, true, false, true).timeout
	menus.call("close_all")
	g.call("set_state", "play")
	s.call("set_input_enabled", true)
	(s.get("tricks") as Node).call("bank") # behind the curtain, should anything still be running
	missions.call("abort")
	for tag: String in ["bot", "mission", "boss_wave", "raid"]:
		crowd.call("clear", tag)
	g.emit_signal("boss_hp", "", -1.0)
	_load_story(str(c.get("mission", "")))
	g.call("add_heat", -5.0)
	g.set("hp", g.get("max_hp"))
	g.call("add_special", -1.0)
	stats = {"bails": 0, "tricks": {}, "banked": 0, "best": 0, "lost": 0, "kills": 0, "worst_ms": 0.0, "worst_at": 0.0}
	var marks: Dictionary = city.get("marks")
	var at: Vector3 = c.get("at", marks[c.mark])
	var face: Vector3 = c.get("face", Vector3.FORWARD)
	if c.get("kicker", false):
		face = Basis(Vector3.UP, -deg_to_rad(20.0)) * Vector3.FORWARD
		at -= face * 2.0
	goals_at.clear()
	for q: String in c.get("goals", []):
		goals_at.append(marks[q])
	fight = c.has("crew")
	bossing = c.get("boss", false)
	if bossing: # between a rail and a kicker: nothing stands between him and the camera
		face = Vector3(-0.77, 0, -0.64)
		at -= face * 12.5
	put(at + Vector3.UP * 0.15, face)
	if fight:
		crowd.call("spawn_wave", "thug", c.crew, at + face * float(c.near), 5.0, "bot")
		if c.has("more"): # the second half of the crew stands further off
			crowd.call("spawn_wave", "thug", c.more[0], c.more[1], 4.0, "bot")
	if bossing:
		spawn_boss()
	if c.has("heat"):
		g.call("add_heat", float(c.heat))
	if c.has("mission"):
		missions.call("start", c.mission)
	plan = {}
	_strict = -0.2
	_errand = false
	_straight = c.get("kicker", false) or c.get("drop_in", false)
	_recent.clear()
	line = (c.get("line", []) as Array).duplicate()
	_bank_at = BANK_AT if line.is_empty() else BANK_AT * 4 # a run he knows is taken to the end
	_dice.seed = int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 2089
	_carve_wall = 0.0
	_length = float(OS.get_environment("SECS")) if OS.has_environment("SECS") else float(c.secs)
	if bossing: # three couplings, two ramps and his first charge take their time, however short the other scenes are
		_length = maxf(_length, float(c.secs))
	_oc_done = false
	_big = -99.0
	_open_blows = 0
	_way = 0.0
	_run_in = false
	_flip = "none"
	_hold = 0.0
	_trick_n = 0
	_flat_t = 0.0
	clock = 0.0
	driving = true
	if c.has("keys"):
		_menu_tour(c.keys)
	var hud: Node = main.get("hud") # nothing of the scene before: old lines, old toasts, money still counting
	hud.call("reset")
	hud.set("money_shown", float(g.get("money")))
	hud.set("_money_delta_t", 0.0)
	(root.get_node("Sfx") as Node).set("_cut_left", 0.12) # she fades out, and her radio with her
	for i in 12: # the camera finds him behind the curtain
		await process_frame
	if _film_from < 0:
		_film_from = Engine.get_process_frames()
		print("FILM cut=%.3f" % (_film_from / 60.0))
	var began := _film_time()
	_fade(0.0)
	await _watch(name, _length, float(c.get("finish", 0.0)))
	print("FILM scene=%s start=%.2f end=%.2f" % [name, began, _film_time()])
	if c.has("keys") or bossing:
		driving = false # the rest ride on until the next scene has brought their line home


## Bring the line home before the cut: hop off, roll clean, let it bank.
func _ride_out() -> void:
	if not driving:
		return
	_homeward = true
	var limit := clock + 6.0
	while clock < limit and not paused and ((s.get("tricks") as Node).call("active") or st() != GROUND):
		await physics_frame
	for i in 70: # the bank counts up
		if not paused:
			await physics_frame
	var sfx := root.get_node("Sfx")
	var wait := 360
	while wait > 0 and bool(sfx.call("_talking")): # a line that has started is finished before the curtain falls
		await process_frame
		wait -= 1
	_homeward = false


## Seconds into the film. Only a movie has one: there every frame is a sixtieth.
func _film_time() -> float:
	return (Engine.get_process_frames() - _film_from) / 60.0


func _fade(to: float, frames: int = 14) -> void:
	if _curtain == null:
		var layer := CanvasLayer.new()
		layer.layer = 90
		root.add_child(layer)
		_curtain = ColorRect.new()
		_curtain.color = Color(0, 0, 0, 0)
		_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(_curtain)
		_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var from := _curtain.color.a
	for i in frames:
		_curtain.color.a = lerpf(from, to, (i + 1) / float(frames))
		await process_frame


## The save a player would have at this point of the story.
func _load_story(mission: String) -> void:
	var save: Dictionary = MIDGAME.duplicate(true)
	if mission != "":
		var before: Dictionary = {"m1": {}, "m2": {"m1": true}, "m3": {"m1": true, "m2": true}}.get(mission, save.missions_done)
		save = {"money": 0 if mission == "m1" else (240 if mission == "m2" else 1310), "missions_done": before,
			"upgrades": {"pop": 0, "speed": 0, "balance": 0 if mission == "m1" else 1, "armor": 0, "blaster": 0, "overclock": 0},
			"turf": {"Diamond Plaza": 0.0, "Neon Row": 0.0, "The Cut": 0.0, "Razorback Yard": 0.0, "Chrome Heights": 0.0}, "collectibles": {}}
	else:
		# he has read the tips and the next objective by now
		main.get("missions").set("_guide_seen", "Next: Blackout. Ride through the marker")
		g.get("settings")["hints_seen"] = {}
		for id: String in load("res://ui/hints.gd").get("TIPS"):
			g.get("settings")["hints_seen"][id] = true
	g.call("apply_save", JSON.stringify(save))
	g.emit_signal("money_changed", g.get("money"), 0)


## Half a second after a blow that hurt Voss, still riding. Late on, any trick in the air or on a rail will do.
func _good_exit(late: bool) -> bool:
	if st() == DOWN or float(s.get("stumble_t")) > 0.0:
		return false
	return clock - _big > 0.45 and clock - _big < 0.7 and (not bossing or _open_blows > 1) or late and _live() > 0 and st() in [AIR, GRIND] and _state_t > 0.25


## finish: up to this many seconds more, to leave on a blow that landed with him still on the board.
func _watch(name: String, seconds: float, finish: float = 0.0) -> void:
	var every := float(OS.get_environment("EVERY")) if OS.has_environment("EVERY") else 1.6
	var next := 0.7
	var shots := 0
	var frames := 0
	var now := 0.0
	var draws := 0
	var last := Time.get_ticks_usec()
	while now < seconds or (now < seconds + finish and not _good_exit(now > seconds + finish * 0.75)):
		await process_frame
		now += root.get_process_delta_time() / maxf(Engine.time_scale, 0.01) # what the audience sees, slow motion included
		frames += 1
		var us := Time.get_ticks_usec()
		if frames > 3 and (us - last) / 1000.0 > float(stats.worst_ms):
			stats.worst_ms = (us - last) / 1000.0
			stats.worst_at = now
		last = us
		draws = maxi(draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		if now >= next and OS.has_environment("OUTDIR") and DisplayServer.get_name() != "headless":
			next += every
			shots += 1
			root.get_texture().get_image().save_jpg("%s/%s_%d.jpg" % [OS.get_environment("OUTDIR"), name, shots], 0.9)
			last = Time.get_ticks_usec()
	var book: Node = s.get("tricks")
	print("SCN %s best=%d banked=%d live=%d tricks=%d lost=%d bails=%d kills=%d draws=%d worst=%.0fms@%.1fs at=%s | %s" % [name, stats.best, stats.banked, book.call("total"),
		stats.tricks.size(), stats.lost, stats.bails, stats.kills, draws, stats.worst_ms, stats.worst_at, str(pos().snappedf(0.1)), ", ".join(PackedStringArray(stats.tricks.keys()))])


## Read the results page for a moment, then carry on.
func _results() -> void:
	_results_due = true
	await create_timer(3.2, true, false, true).timeout
	if driving and main.get("menus").get("page") == "results":
		_results_due = false
		await _tap_key(KEY_ENTER)


# --- menus ----------------------------------------------------------------------

func _tap_key(code: Key, held: float = 0.05) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		if down:
			await create_timer(held, true, false, true).timeout


func _keys(list: Array, pause: float) -> void:
	for code: Key in list:
		if not driving:
			return
		await _tap_key(code)
		await create_timer(pause, true, false, true).timeout


## Move down the page until this row is lit, then take it.
func _choose(id: String) -> void:
	var menus: Node = main.get("menus")
	await create_timer(0.8, true, false, true).timeout # the page settles before it listens
	for i in 14:
		if not driving or menus.call("selected_id") == id:
			break
		await _keys([KEY_S], 0.16)
	await _keys([KEY_ENTER], 0.7)


func _menu_tour(kind: String) -> void:
	await create_timer(0.8, true, false, true).timeout
	match kind:
		"shop":
			await _keys([KEY_ESCAPE], 0.1)
			await _choose("shop")
			await _keys([KEY_ENTER, KEY_D, KEY_D, KEY_S, KEY_S, KEY_D, KEY_D, KEY_ENTER], 0.55)
		"map":
			await _keys([KEY_TAB, KEY_S, KEY_S, KEY_E, KEY_S, KEY_S, KEY_E, KEY_S, KEY_S], 0.6)
		"photo":
			# wait for a moment worth keeping
			while driving and not (st() == AIR and float(s.get("air_height")) > 0.9 and s.get("flip_kind") != "" and clock > 2.0):
				await physics_frame
			await _keys([KEY_ESCAPE], 0.1)
			await _choose("photo")
			await _tap_key(KEY_A, 1.6)
			await _tap_key(KEY_S, 0.5)
			await _tap_key(KEY_E, 0.5)
		"pages":
			# pause, settings and its tabs, back, how to play, back; then the title and settings from there and back
			await _keys([KEY_ESCAPE], 0.3)
			await _choose("settings")
			await _keys([KEY_E, KEY_E, KEY_ESCAPE], 0.5)
			await _choose("howto")
			await _keys([KEY_ESCAPE], 0.5)
			if not driving:
				return
			var menus: Node = main.get("menus")
			menus.call("close_all")
			g.call("set_state", "title")
			menus.call("_open", "title")
			await _choose("settings")
			await _keys([KEY_ESCAPE], 1.0)
			menus.call("close_all")
			g.call("set_state", "play")


# --- reading the park -----------------------------------------------------------

func st() -> int:
	return s.get("state")


func vel() -> Vector3:
	return s.get("velocity")


func cast(a: Vector3, b: Vector3) -> Dictionary:
	return s.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1 | 2, [s.get_rid()]))


func _survey() -> void:
	for r: Object in city.get("rails"):
		var kind: String = r.get("kind")
		var length: float = r.get("length")
		if kind in ["curb", "post"] or length < 4.0:
			continue
		var closed: bool = r.get("closed")
		var d := 0.0 if closed else 1.0
		while d < length - 2.5:
			for dir: float in [1.0, -1.0]:
				var at: Vector3 = r.call("sample", d if dir > 0.0 else length - d)
				var tan: Vector3 = (r.call("tangent", d if dir > 0.0 else length - d) as Vector3) * dir
				if absf(tan.y) < 0.75:
					entries.append({"rail": r, "at": at, "dir": flat(tan).normalized(), "rest": 60.0 if closed else length - d, "first": d < 2.0})
			d += 5.0


## The best rail to go for from here, the way a rider sees it: ahead, lined up, long, not just used.
func _pick() -> Dictionary:
	var p := pos()
	var v := flat(vel())
	if v.length() < 2.0:
		return {}
	var dir := v.normalized()
	var want := Vector3.ZERO
	if not goals_at.is_empty():
		want = flat(goals_at[0] - p).normalized()
	var ranked: Array = []
	for e in entries:
		var to: Vector3 = (e.at as Vector3) - p
		if to.y < -0.35 or to.y > 1.3:
			continue
		to.y = 0.0
		var d := to.length()
		if d < maxf(5.5, v.length() * 0.75) or d > 26.0:
			continue
		var bearing := dir.dot(to / d)
		var line: float = (e.dir as Vector3).dot(to / d)
		if bearing < 0.55 or line < 0.72 or dir.dot(e.dir) < 0.2:
			continue
		if want != Vector3.ZERO and want.dot(e.dir) < _strict:
			continue
		if clock - float(_recent.get((e.rail as Object).get_instance_id(), -99.0)) < 6.0:
			continue
		var score := minf(e.rest, 22.0) * 0.5 - d * 0.35 + bearing * 6.0 + line * 8.0 + (2.0 if e.first else 0.0)
		if want != Vector3.ZERO:
			score += want.dot(e.dir) * 7.0
		ranked.append([score, e])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in mini(5, ranked.size()):
		var e: Dictionary = ranked[i][1]
		var hit := cast(p + Vector3.UP * 0.7, (e.at as Vector3) + Vector3.UP * 0.45)
		if hit.is_empty() or (hit.position as Vector3).distance_to(e.at) < 0.9:
			return e
	return {}


## Seconds until the wheels are down again, by eye: the arc against the ground.
func _time_to_land() -> float:
	var p := pos()
	var v := vel()
	for i in 24:
		var next := p + v * 0.07
		v.y -= (17.0 if v.y > 0.0 else 23.0) * 0.07
		var hit := cast(p + Vector3.UP * 0.1, next + Vector3.DOWN * 0.05)
		if not hit.is_empty():
			return i * 0.07
		p = next
	return 1.7


func _live() -> int:
	return (s.get("tricks") as Node).call("total")


func _count() -> int:
	return ((s.get("tricks") as Node).get("entries") as Array).size()


func _next_flip() -> String:
	_trick_n += 1
	# never the same twice running, and no fixed order either
	return FLIPS[(_trick_n + int(_dice.randf() * 2.0)) % FLIPS.size()]


# --- riding ---------------------------------------------------------------------

func _drive() -> void:
	if not driving or paused:
		return
	clock += TICK
	t += TICK
	var now := st()
	if now != _state:
		_enter(now)
	_state_t += TICK
	_swing = maxf(0.0, _swing - TICK)
	_shot = maxf(0.0, _shot - TICK)
	var missions: Node = main.get("missions")
	var v := {}
	if missions.call("intro_running"):
		pass
	elif bossing and not _homeward and is_instance_valid(boss) and boss.get("alive"):
		v = think()
		_leave_lane(v)
		if st() == AIR: # the stick spins him up there, and he would come down sideways
			v.erase("left")
			v.erase("right")
	else:
		if missions.get("active") != "":
			_follow_mission(missions, v)
		elif not goals_at.is_empty() and flat(goals_at[0] - pos()).length() < 7.0:
			goals_at.pop_front()
		var foe := _foe() if not _homeward else null
		if foe != null:
			_brawl(v, foe)
		else:
			_skate(v)
		if fight and not _homeward:
			_climax(v)
	s.set("virtual_input", v)


## The three couplings lie on a ring: ride it round and take them as they come, on whichever way he is rolling.
func _grind_couplings(v: Dictionary) -> void:
	if st() == GRIND:
		_stage_t = 0.0
		return
	var arena: Node3D = boss.get("arena")
	var live: Array = arena.get("live")
	var at: PackedVector3Array = arena.get("couplings")
	var rel := flat(pos() - center)
	var here := atan2(rel.z, rel.x)
	var go := flat(vel()).dot(Vector3(-sin(here), 0, cos(here)))
	var best := INF
	var way := 1.0
	var had := _target
	for i in live.size():
		if not live[i]:
			continue
		var there := atan2(at[i].z - center.z, at[i].x - center.x)
		for w: float in [1.0, -1.0]:
			var gap := fposmod((there - here) * w, TAU)
			if gap < (0.02 if i == had and w == _way else 0.32): # too close to get on before it: next time round
				gap += TAU
			var cost := gap + (2.2 if go * w < -2.0 else 0.0)
			if i == had and w == _way and gap < 1.2: # no second thoughts this close
				cost = -1.0
			if cost < best:
				best = cost
				way = w
				_target = i
	if best == INF:
		return
	_way = way
	var c := at[_target]
	var ring := flat(c - center).length()
	var left := fposmod((atan2(c.z - center.z, c.x - center.x) - here) * way, TAU) * ring
	# clear of the ramps in between, then along the rail itself; the ledge is taken from the inside
	var r := 13.2 if left > 13.0 else (ring - 0.5 if ring > 13.0 else ring)
	var on := here + way * 5.5 / ring
	steer(v, center + Vector3(cos(on), 0, sin(on)) * r)
	if flat(vel()).length() > 11.0:
		v.erase("fwd")
	if st() == AIR or left < 3.0:
		v["grind"] = 1.0
	elif left < 8.0 and left > (2.8 if ring > 13.0 else 4.8) and absf(rel.length() - ring) < 2.2:
		v["ollie"] = 1.0


## Shield down: out past the ramp he hangs in front of, slow into the turn, straight up it and swing.
func _ram(v: Dictionary) -> void:
	var out := flat(boss.global_position - center).normalized()
	var rel := flat(pos() - center)
	var r := rel.dot(out)
	var off := rel - out * r
	var speed := flat(vel()).length()
	if st() == AIR:
		if flat(boss.global_position - pos()).length() < 3.6:
			tap(v, "attack")
		return
	if _run_in and (r < 7.5 or r < 11.0 and off.length() > 2.4):
		_run_in = false
	elif not _run_in and r > 14.0 and off.length() < 7.0:
		_run_in = true
	if _run_in: # a slow turn at the rim, then everything he has
		var at := center + out * (12.0 if off.length() > 1.5 and r > 12.5 else 5.0)
		steer(v, at)
		var turn := absf(flat(vel()).signed_angle_to(at - pos(), Vector3.UP))
		if turn > 0.7 and speed > 5.0 or speed > 10.0 and r > 12.0:
			v["back"] = 1.0
			v.erase("fwd")
		if r < 11.4 and r > 9.0 and turn < 0.7:
			v["ollie"] = 1.0
		return
	# past him and round the ramp, not through them, wide enough to turn in behind it
	var side := off.normalized() if off.length() > 0.3 else out.cross(Vector3.UP)
	steer(v, center + out * (15.5 if r > 10.0 else 12.0) + side * 4.8)
	if speed > 10.0: # off a rail he is far too fast for a turn this tight
		v["back"] = 1.0
		v.erase("fwd")


## The red lane on the floor: out of it by the shorter side, the way Voss's own line says.
func _leave_lane(v: Dictionary) -> void:
	if int(boss.get("_ram")) == 0 or st() == GRIND:
		return
	var dir: Vector3 = boss.get("_ram_dir")
	var rel := flat(pos() - boss.global_position)
	var off := rel - dir * rel.dot(dir)
	if rel.dot(dir) < -1.0 or off.length() > 3.2:
		return
	var out := off.normalized() if off.length() > 0.2 else dir.cross(Vector3.UP)
	if flat(pos() + out * 6.0 - center).length() > 15.0:
		out = -out
	v.erase("left")
	v.erase("right")
	v.erase("ollie")
	steer(v, pos() + out * 6.0 + dir * 2.0)


func _enter(now: int) -> void:
	if now == AIR:
		_flip_state = 0
		if _carve_wall != 0.0 and s.get("vert") and not line.is_empty():
			line.pop_front()
			_trick_n += 1
		_carve_wall = 0.0
	elif now == GRIND:
		_straight = false
		var r: Object = s.get("rail")
		if not line.is_empty() and line[0][0] in ["rail", "lip"]:
			line.pop_front()
		if r != null:
			_recent[r.get_instance_id()] = clock
		plan = {}
		_flip = "none"
	elif now == GROUND or now == MANUAL:
		if _state == AIR:
			_flip = "none"
		if now == GROUND and _state != MANUAL:
			_flat_t = 0.0
	elif now == DOWN:
		plan = {}
		_flip = "none"
	if not (now == MANUAL and _state == GROUND or now == GROUND and _state == MANUAL):
		_hold = 0.0
	_state = now
	_state_t = 0.0


## Do what the marker says, the way the hint text says to do it.
func _follow_mission(missions: Node, v: Dictionary) -> void:
	var list: PackedVector3Array = missions.call("targets")
	goals_at.clear()
	var best := INF
	for at in list:
		if at.distance_to(pos()) < best:
			best = at.distance_to(pos())
			goals_at.assign([at])
	_strict = 0.55
	_errand = false
	for goal: Dictionary in missions.get("_goals"):
		if goal.type == "tag" and not goals_at.is_empty():
			_errand = best < 16.0
			if best < 4.5:
				v["interact"] = 1.0


func _skate(v: Dictionary) -> void:
	if _homeward:
		_finish_up(v)
		return
	match st():
		GROUND, MANUAL:
			_ride(v)
		AIR:
			_fly(v)
		GRIND:
			_grind(v)
		WALLRIDE:
			v["fwd"] = 1.0
			v["grind"] = 1.0
			v["ollie"] = 1.0 if _state_t < 0.45 else 0.0
			_flip = "left"
		DOWN:
			v["fwd"] = 1.0


func _finish_up(v: Dictionary) -> void:
	v["fwd"] = 0.0
	match st():
		GRIND:
			balance(v)
			_hold += TICK
			v["ollie"] = 1.0 if _hold < 0.3 else 0.0
			_flip = "none"
		GROUND:
			v["back"] = 1.0 # powerslide to a stop


func _ride(v: Dictionary) -> void:
	if _straight:
		v["fwd"] = 1.0
		return
	var manual := st() == MANUAL
	var speed := flat(vel()).length()
	if not line.is_empty() and _run_line(v, speed):
		return
	_flat_t += TICK
	_plan_age += TICK
	if plan.is_empty() and _plan_age > 0.12:
		_plan_age = 0.0
		plan = _pick()
	var up: Vector3 = s.get("up_normal")
	var release := false
	if _errand:
		plan = {}
		_hold = 0.0
		_steer_to(v, goals_at[0])
		var gap := flat(goals_at[0] - pos()).length()
		v["fwd"] = 1.0
		if speed > maxf(3.0, gap * 0.8):
			v["back"] = 1.0
			v["fwd"] = 0.0
		if gap > 6.0:
			_avoid(v, speed)
		return
	if not plan.is_empty():
		var at: Vector3 = plan.at
		var dir: Vector3 = plan.dir
		var before := -flat(pos() - at).dot(dir)
		var off := flat(pos() - at) + dir * before
		var eta := before / maxf(speed, 1.0)
		if before < 0.5 or (eta < 0.5 and off.length() > 1.6) or _plan_age > 4.0:
			_recent[(plan.rail as Object).get_instance_id()] = clock
			plan = {}
			_hold = 0.0
		else:
			_steer_to(v, at - dir * maxf(0.0, before - maxf(4.0, before * 0.45)))
			var lead := 0.66 if speed > 5.0 else 0.4
			if eta < lead + 0.42:
				_hold += TICK
				v["ollie"] = 1.0
			if eta < lead and _hold > 0.12:
				release = true
				_flip = _next_flip() if speed > 5.0 else "none"
	else:
		if not goals_at.is_empty():
			_steer_to(v, goals_at[0], 0.12)
		# nothing to grind: keep the line alive off the flat
		var wait := 1.1 if manual else (0.35 if _live() > 0 else 1.5)
		if up.y > 0.97 and speed > 5.0 and _flat_t > wait and _live() < _bank_at and _open_ahead(speed * 1.0):
			_hold += TICK
			v["ollie"] = 1.0
			if _hold > 0.4:
				release = true
				_flip = _next_flip()
		elif up.y < 0.95 and _hold <= 0.0 and vel().y < -0.5:
			v["ollie"] = 1.0 # pump the transition
	if release:
		v["ollie"] = 0.0
		_hold = 0.0
		_flat_t = 0.0
	_avoid(v, speed)
	v["fwd"] = 1.0
	if (not fight or _oc_done) and float(g.get("special")) > 0.25 and speed > 7.0 and speed < 12.5 and not manual and absf(float(v.get("left", 0.0)) - float(v.get("right", 0.0))) < 0.4 and (plan.is_empty() or goals_at.size() > 0) and _hold <= 0.0:
		v["boost"] = 1.0
	if manual and not (_live() >= _bank_at and plan.is_empty()):
		v["manual"] = 1.0
		var b: float = s.get("balance")
		v["fwd"] = clampf(-b * 3.0, 0.0, 1.0)
		v["back"] = clampf(b * 3.0, 0.0, 1.0)


## The next thing on the line. True while this has the board; rails are handed to the usual approach.
func _run_line(v: Dictionary, speed: float) -> bool:
	var want: Array = line[0]
	var up: Vector3 = s.get("up_normal")
	if want[0] == "lip" or pos().z < float(want[2]) - 6.0:
		line.pop_front() # missed it: on to the next
		plan = {}
		return false
	if want[0] == "rail":
		if plan.is_empty():
			var best := 4.0
			for e in entries:
				var gap := flat((e.at as Vector3) - Vector3(want[1], 0, want[2])).length()
				if gap < best and (e.dir as Vector3).z < -0.9 and (e.at as Vector3).y < -2.0:
					best = gap
					plan = e
			_plan_age = 0.0
			_hold = 0.0
		if up.y < 0.9 and vel().y < 0.0:
			if float(s.get("_revert_t")) > 0.0 or st() == MANUAL:
				v["manual"] = 1.0 # revert out of the air and keep the line alive on the back wheels
			v["ollie"] = 1.0 # pump out of the wall
			v["fwd"] = 1.0
			_steer_to(v, plan.at if not plan.is_empty() else goals_at[0])
			return true
		_plan_age = 0.0
		return false
	var side: float = want[1]
	v["fwd"] = 1.0
	if want[0] == "flip":
		_steer_to(v, Vector3(-125.0 + (-3.0 if line.size() > 1 and float(line[1][1]) < 0.0 else 3.0), 0, float(want[2]) - 8.0))
		if speed > 5.0 or _hold > 0.0:
			_hold += TICK
			v["ollie"] = 1.0
			if _hold > 0.35:
				v["ollie"] = 0.0
				_flip = _next_flip()
				line.pop_front()
		return true
	if st() == MANUAL:
		v["manual"] = 1.0 if up.y > 0.6 or vel().y < 0.0 else 0.0
		var b: float = s.get("balance")
		v["fwd"] = clampf(-b * 3.0, 0.0, 1.0)
		v["back"] = clampf(b * 3.0, 0.0, 1.0)
	if up.y > 0.9:
		_steer_to(v, Vector3(-125.0 + side * 12.0, 0, float(want[2]) + 3.0))
	elif vel().y > 0.5:
		_carve_wall = side
		v["ollie"] = 1.0 if pos().y < -0.7 else 0.0 # crouch up the wall, snap at the lip
		_flip = "grab" if _trick_n % 2 == 0 else "left"
	if up.y < 0.9 and st() == GROUND and _state_t < 0.4 and vel().y > 0.0 and speed > 6.0:
		v["fwd"] = 0.0 # a fresh push at the lip would carry him out onto the deck
	if float(g.get("special")) > 0.1 and speed < 11.0 and st() == GROUND and up.y > 0.9:
		v["boost"] = 1.0
	return true


func _steer_to(v: Dictionary, at: Vector3, dead: float = 0.03) -> void:
	var f := flat(vel())
	if f.length() < 0.5:
		f = flat(s.get("heading"))
	var a := f.signed_angle_to(flat(at - pos()), Vector3.UP)
	# a thumb, not a servo: it gets there over a few frames
	var want := clampf(a * 2.6, -1.0, 1.0) if absf(a) > dead else 0.0
	_lean = lerpf(_lean, want, 0.12)
	v["left"] = maxf(0.0, _lean)
	v["right"] = maxf(0.0, -_lean)


func _open_ahead(dist: float) -> bool:
	return cast(pos() + Vector3.UP * 0.5, pos() + Vector3.UP * 0.5 + flat(vel()).normalized() * dist).is_empty()


## Something solid in the way: go round it on the side with more room.
func _avoid(v: Dictionary, speed: float) -> void:
	_dodge -= TICK
	var up: Vector3 = s.get("up_normal")
	if up.y < 0.9 or speed < 2.0:
		return
	var from := pos() + Vector3.UP * 0.75
	var dir := flat(vel()).normalized()
	var reach := speed * 0.75 + 1.5
	if not plan.is_empty():
		reach = minf(reach, flat((plan.at as Vector3) - pos()).length() - 0.8)
	var hit := cast(from, from + dir * maxf(1.0, reach))
	if hit.is_empty() or (hit.normal as Vector3).y > 0.45:
		return
	if _dodge <= 0.0:
		_dodge = 0.3
		var room := [0.0, 0.0]
		for side in 2:
			for deg: float in [25.0, 50.0, 80.0]:
				var ray := dir.rotated(Vector3.UP, deg_to_rad(deg) * (1.0 if side == 0 else -1.0))
				var wall := cast(from, from + ray * 14.0)
				room[side] += 14.0 if wall.is_empty() else (wall.position as Vector3).distance_to(from)
		_lean = 1.0 if room[0] > room[1] else -1.0
	plan = {}
	_hold = 0.0
	v["left"] = maxf(0.0, signf(_lean))
	v["right"] = maxf(0.0, -signf(_lean))
	v.erase("ollie")


func _fly(v: Dictionary) -> void:
	var air: float = s.get("air_time")
	var left := _time_to_land()
	var flipping: bool = s.get("flip_kind") != ""
	v["fwd"] = 0.0
	if vel().y < -12.0:
		v["ollie"] = 1.0 # a long drop: crouched, he stomps it
	if _straight and float(s.get("air_height")) < 0.5 and air < 0.4:
		return # a bump on the way in
	_straight = false
	if s.get("_magnet"):
		v["grind"] = 1.0 # a kicker aimed him at the rail
		return
	if s.get("vert") and not line.is_empty():
		# wall air on a line: a flip on the way up, a grab over the top, hands off in time
		if _flip_state == 0 and air > 0.05:
			_flip_state = 1
			_flip = _next_flip()
			if vel().y > 5.0:
				v["flip"] = 1.0
				if _flip != "":
					v[_flip] = 1.0
		elif line[0][0] == "lip" and vel().y < 0.5:
			v["grind"] = 1.0 # let go and come down on the coping
		elif not flipping and left > 0.4:
			v["grab"] = 1.0
			if _trick_n % 3 > 0:
				v["back" if _trick_n % 3 == 1 else "fwd"] = 1.0
		return
	if _flip == "grab" or (left > 0.95 and not flipping and _flip_state == 0 and air < 0.5):
		# big air: grab it, spin it if there is time, and let go early
		_flip = "grab"
		if left > 0.38:
			v["grab"] = 1.0
			var spun := absf(float(s.get("spin_deg")))
			var way := "right" if _trick_n % 2 == 0 else "left"
			var turn := 360.0 if s.get("vert") == false else 180.0
			if spun < turn - 75.0 and (spun > 5.0 or left > 1.05):
				v[way] = 1.0
			elif spun <= 5.0:
				v["back" if _trick_n % 3 == 0 else "fwd"] = 1.0
		return
	if _flip_state == 0 and FLIP_TIME.has(_flip) and air > 0.05:
		if left > float(FLIP_TIME[_flip]) + 0.1:
			v["flip"] = 1.0
			if _flip != "":
				v[_flip] = 1.0
			_flip_state = 1
			return
		_flip = "none"
	if flipping:
		return
	# come down on a rail if there is one, else on the back wheels to keep the combo
	var near: Dictionary = city.call("find_rail", pos() + vel() * 0.12, vel(), 1.9)
	if not near.is_empty() and ((near.rail as Object).get("kind") != "post") and (vel().y < 1.5 or not plan.is_empty()):
		v["grind"] = 1.0
	elif left < 0.22 and _live() > 0 and _live() < _bank_at and s.get("vert") == false:
		v["manual"] = 1.0


func _grind(v: Dictionary) -> void:
	balance(v)
	var r: Object = s.get("rail")
	if r == null:
		return
	var speed := maxf(4.0, vel().length())
	var length: float = r.get("length")
	var d: float = s.get("_rail_d") # how much rail is left: anybody can see that
	var rest := (length - d if float(s.get("grind_dir")) > 0.0 else d) / speed
	if r.get("closed"):
		rest = 99.0
	var on: Vector3 = r.call("tangent", d)
	var far: Vector3 = r.call("tangent", d + 9.0 * float(s.get("grind_dir")))
	var spice := rest > 1.6 and on.dot(far) > 0.995 and _state_t > 1.7 and _live() < _bank_at * 3 ## a long one: flip off it and back on
	if rest < 0.5 or spice or _hold > 0.0:
		_hold += TICK
		v["ollie"] = 1.0
		if rest < 0.08 or (_hold > 0.42 and rest > 0.8):
			v["ollie"] = 0.0
			_hold = 0.0
			_flip = _next_flip()
			v.erase("left")
			v.erase("right")


# --- fighting -------------------------------------------------------------------

## Overclock once, for the end of the fight: a full bar is worth saving.
func _climax(v: Dictionary) -> void:
	if s.get("overclock"):
		_oc_done = true
	elif not _oc_done and clock > _length * 0.55 and float(g.get("special")) > 0.5:
		v["overclock"] = 1.0 if fmod(clock, 0.2) < 0.1 else 0.0


func _foe() -> Node3D:
	if not fight:
		return null
	var best: Node3D = null
	var best_d := 60.0
	var dir := flat(vel()).normalized()
	for a: Node3D in crowd.get("actors"):
		if not is_instance_valid(a) or not a.get("alive") or not a.get("hostile"):
			continue
		var to := flat(a.global_position - pos())
		# somebody already ahead beats somebody behind
		var d := to.length() * (1.35 - 0.35 * dir.dot(to.normalized()))
		if d < best_d:
			best_d = d
			best = a
	return best


func _brawl(v: Dictionary, foe: Node3D) -> void:
	var to := flat(foe.global_position - pos())
	var d := to.length()
	var speed := flat(vel()).length()
	var ahead := flat(s.get("heading")).normalized().dot(to.normalized()) if d > 0.1 else 1.0
	var close := 0
	var winding := false
	for a: Node3D in crowd.get("actors"):
		if is_instance_valid(a) and a.get("alive") and a.get("hostile"):
			var gap := a.global_position.distance_to(pos())
			close += 1 if gap < 9.0 else 0
			if gap < 3.4 and a.has_method("winding") and a.call("winding"):
				winding = true
	match st():
		GROUND, MANUAL:
			_steer_to(v, foe.global_position + vel() * -0.05)
			v["fwd"] = 1.0
			if ahead < 0.2 and d < 8.0 and speed > 6.0:
				v["back"] = 1.0 # powerslide round to face them
				v.erase("fwd")
				v["left" if _lean >= 0.0 else "right"] = 1.0
			_avoid(v, speed)
			# every other pass goes in through the air
			if _trick_n % 2 == 1 and ahead > 0.9 and speed > 7.0 and d > 3.5 and d < speed * 0.85:
				_hold += TICK
				v["ollie"] = 1.0
				if d < speed * 0.45 + 0.6 and _hold > 0.1:
					v["ollie"] = 0.0
					_hold = 0.0
					_flip = "none"
		AIR:
			v["fwd"] = 1.0
		GRIND:
			_grind(v)
		DOWN:
			v["fwd"] = 1.0
	if (d < 2.9 and ahead > 0.1 or winding) and _swing <= 0.0:
		v["attack"] = 1.0
		_swing = 0.42
		_trick_n += 1
	elif d > 5.0 and d < 20.0 and ahead > 0.92 and _shot <= 0.0:
		v["blast"] = 1.0
		_shot = 0.55
