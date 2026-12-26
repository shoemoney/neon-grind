extends Node
## Plays the moments of the game once: a fight, a finisher, Overclock, police, Voss, every kind of rail, a slam and a
## look at each district. tests/bake_swatches.gd runs it (NG_REHEARSE=1) to learn which materials the game draws;
## players never see it, they get the result, core/swatches.res.
## It runs before Missions and Hud exist, so nothing it does can count. What is left (G, sound, slow motion,
## bodies) is put back by _restore().

const TAG := "rehearsal" ## not "warm": people with that tag stand still
const TIPS: PackedStringArray = [
	"Hold jump to crouch, let go to pop", "A manual between two tricks keeps the line alive", "Grind the red walls' tags away and the block turns blue",
	"Hold grab in the air, let go before you land", "Blue is yours, magenta is theirs", "Gold flash: parry. Red floor: move",
	"A full meter is one Overclock. Save it for the big line", "Land in a transition and press manual to keep the combo", "Shields break from behind, or from above",
	"First launch: teaching your graphics card some tricks"]

var main: Node
var report: Callable ## (progress 0..1, tip)
var _state_was: Dictionary = {}
var _combat_was: Dictionary = {}
var _save_was := true
var _muted := false
var _tip := 0
static var times: PackedStringArray = [] ## for tests/shot_first.gd
var _tip_ms := 0
var _hero := true ## keep him healthy and at the ready


func run(owner_: Node, report_: Callable) -> void:
	main = owner_
	report = report_
	main.add_child(self)
	_begin()
	await _fight()
	await _police()
	await _voss()
	await _rails()
	await _slam()
	await _tour()
	await _restore()
	queue_free()


func _begin() -> void:
	_save_was = G.save_enabled
	G.save_enabled = false
	for p: Dictionary in G.get_property_list():
		if int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE and not p.name in ["player", "city", "camera", "save_enabled"]:
			var v: Variant = G.get(p.name)
			_state_was[p.name] = v.duplicate(true) if v is Dictionary or v is Array else v
	for n: String in ["_finish_ms", "_streak", "_streak_ms"]:
		_combat_was[n] = main.combat.get(n)
	_muted = AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, true)
	G.state = "play" # said quietly: nobody else needs to hear it
	main.skater.use_virtual_input = true


func _physics_process(_delta: float) -> void:
	if main != null and _hero:
		G.hp = G.max_hp
		G.last_hit_by = ""


## Let the game run this long, and until the driver has stopped compiling.
func _play(seconds: float, input: Callable = Callable()) -> void:
	var left := seconds
	var quiet := 0
	var seen := _compiled()
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0) + 6000
	while left > 0.0 or (quiet < 3 and Time.get_ticks_msec() < limit):
		main.skater.virtual_input = input.call() if input.is_valid() else {}
		await get_tree().process_frame
		left -= minf(get_process_delta_time() / maxf(Engine.time_scale, 0.05), 0.1)
		var now := _compiled()
		quiet = quiet + 1 if now == seen else 0
		seen = now


static func _compiled() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION)
		+ Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH))


func _say(progress: float) -> void:
	(load("res://core/load_log.gd") as GDScript).call("mark", "rehearsal %.2f" % progress)
	if OS.has_environment("SHOT"):
		times.append("%.2f:%.1f" % [progress, Time.get_ticks_msec() / 1000.0])
	if Time.get_ticks_msec() - _tip_ms > 2200:
		_tip_ms = Time.get_ticks_msec()
		_tip = (_tip + 1) % TIPS.size()
	report.call(progress, TIPS[_tip])


func _mark(id: String) -> Vector3:
	return main.city.marks.get(id, Vector3(0, 0.3, 38))


func _tap(actions: Array) -> Dictionary:
	var v := {"fwd": 1.0}
	for a: String in actions:
		v[a] = 1.0 if Engine.get_process_frames() % 14 < 7 else 0.0
	return v


func _put(at: Vector3, way: Vector3) -> void:
	main.skater.teleport(at, way)
	main.rig.follow()


func _clear() -> void:
	main.crowd.clear("warm")
	main.crowd.clear(TAG)


# --- the moments ----------------------------------------------------------------

func _fight() -> void:
	_say(0.02)
	var yard := _mark("yard")
	var ahead := Vector3(0, 0, 1)
	_put(yard, ahead)
	main.look.set_mood("play")
	var crew: Array = []
	var i := 0
	for kind: String in ["brawler", "gunner", "rider", "brute", "enforcer", "drone", "drone", "thug", "ped", "ped"]:
		crew.append(main.crowd.spawn(kind, yard + Vector3((i - 4.5) * 1.5, 0.2, 5.0 + i % 3), {"tag": TAG, "shield": kind == "enforcer", "heavy": i == 6}))
		i += 1
	await _play(1.2, _tap.bind(["attack", "blast"]))
	_say(0.12)
	for foe: Variant in crew.slice(0, 4):
		if is_instance_valid(foe) and foe.alive:
			foe.take_hit(12.0, Vector3(0, 3, 6), "bash")
	for kind: String in VFX.KINDS:
		VFX.burst(yard + ahead * 5.0 + Vector3.UP, kind)
	main.look.flash_damage()
	await _play(0.3)
	await _fade(crew + [main.visual])
	_say(0.18)
	# the last of a crew goes up in slow motion
	main.combat.set("_finish_ms", -100000)
	main.combat.set("_streak", 3)
	for foe: Variant in crew:
		if is_instance_valid(foe) and foe.alive:
			main.combat.finisher(foe)
			break
	await _play(0.35)
	for foe: Variant in crew:
		if is_instance_valid(foe) and foe.alive:
			foe.take_hit(999.0, Vector3(randf_range(-3, 3), 6, 9), "bash")
	await _play(0.3)
	await _fade(crew) # the fallen fade away after two seconds
	G.special = 1.0
	_say(0.26)
	await _play(0.8, _tap.bind(["overclock", "attack"]))
	G.special = 0.0
	_clear()
	await _play(0.1)


## Bodies turn see-through when they block the camera or lie dead: another material, so another compile.
func _fade(bodies: Array) -> void:
	var was := {}
	for b: Variant in bodies:
		if not is_instance_valid(b):
			continue
		if b.has_method("_set_fade"):
			b.call("_set_fade", 0.4)
		for g: GeometryInstance3D in (b as Node).find_children("*", "GeometryInstance3D", true, false):
			was[g] = g.transparency
	for i in 4:
		for g: Variant in was:
			if is_instance_valid(g):
				g.transparency = 0.4
		await get_tree().process_frame
	for b: Variant in bodies:
		if is_instance_valid(b) and b.has_method("_set_fade"):
			b.call("_set_fade", 0.0)
	for g: Variant in was:
		if is_instance_valid(g):
			g.transparency = was[g]
	await _play(0.03)


func _police() -> void:
	_say(0.34)
	var road := _mark("hq")
	_put(road, Vector3.FORWARD)
	main.look.set_mood("chase")
	main.traffic.spawn_cop(road + Vector3(-3, 0, -9), Vector3.BACK)
	main.traffic.spawn_cop(road + Vector3(3, 0, -11), Vector3.BACK)
	for i in 2:
		main.crowd.spawn(["enforcer", "drone"][i], road + Vector3(i * 3 - 1.5, 0.2, -6), {"tag": TAG})
	await _play(0.5)
	await _fade(main.traffic.cops())
	main.traffic.dismiss_cops()
	_clear()


func _voss() -> void:
	_say(0.42)
	var center := _mark("boss_arena")
	_put(center + Vector3(8, 0.2, 9), Vector3(-0.7, 0, -0.7))
	main.look.set_mood("boss")
	var boss: Node3D = main.crowd.spawn("boss", center, {"tag": "warm", "hp": 600.0, "center": center})
	await _play(0.9)
	_say(0.5)
	await _fade([boss])
	boss.call("_lob", G.player.global_position)
	boss.call("_start_ram", G.player.global_position)
	await _play(0.5)
	boss.call("_drop_shield")
	await _play(0.2)
	var ring: Node3D = boss.get("arena") # his pillar comes apart, and a beam misses
	if ring != null:
		ring.call("raise_pillar", center + Vector3(3, 0, 3))
		await _play(0.4)
		ring.call("break_pillar")
	var by: Vector3 = G.player.global_position
	boss.call("_say_safe", "DODGED", by + Vector3(-1.3, 1, 0), by + Vector3(1.3, 1, 0), by)
	await _play(0.3)
	boss.call("_apply", 9999.0) # throne down
	_say(0.58)
	await _play(0.8)
	for mode: int in [3, 5, 8]: # slam, charge, beams
		boss.call("_set_mode", mode)
		await _play(0.35)
	boss.call("_apply", 9999.0) # the last phase, with the wreck burning
	_say(0.66)
	boss.set("limo_t", 0.05)
	await _play(0.15)
	boss.set("limo_p", 1.1) # the limo comes through with its headlights on
	await _play(0.7)
	boss.call("_apply", 9999.0) # and out through his own V
	await _play(0.8)
	_clear()
	(boss.get_script() as GDScript).call("reset_checkpoint")
	main.look.set_mood("play")


## One grind on every kind of rail in the city, for its sparks.
func _rails() -> void:
	_say(0.74)
	var seen := {}
	for r: Object in main.city.rails:
		var kind: String = r.get("kind")
		var length: float = r.get("length")
		if seen.has(kind) or length < 4.0 or kind == "post":
			continue
		seen[kind] = true
		var along: Vector3 = r.call("tangent", 1.0)
		_put((r.call("sample", 1.0) as Vector3) + Vector3.UP * 0.35, along)
		main.skater.velocity = along * 7.0
		await _play(0.16, func() -> Dictionary: return {"grind": 1.0})


func _slam() -> void:
	_put(_mark("spawn"), Vector3.FORWARD)
	main.skater.force_bail("tilt")
	await _play(0.3)


## Every district from two sides.
func _tour() -> void:
	var stops: PackedStringArray = ["spawn", "plaza", "hq", "cut", "neon_row", "roof_west", "yard", "heights", "mega_top", "loop_b"]
	for i in stops.size():
		_say(0.8 + 0.18 * i / stops.size())
		for way: Vector3 in [Vector3.FORWARD, Vector3.BACK]:
			_put(_mark(stops[i]), way)
			await _play(0.1)


# --- as if nothing happened -----------------------------------------------------

func _restore() -> void:
	_hero = false
	_clear()
	main.traffic.dismiss_cops()
	main.combat.call("_on_player_down") # tracers
	var skater: Node = main.skater
	skater.virtual_input = {}
	(skater.get("tricks") as Object).call("_clear")
	_put(_mark("spawn"), Vector3.FORWARD)
	for i in 3:
		await get_tree().process_frame
	skater.use_virtual_input = false
	VFX.clear()
	(Juice.get("_slows") as Dictionary).clear()
	Juice.set_slow(1.0)
	Juice.set("_stop_left", 0.0)
	Juice.trauma = 0.0
	Juice.fov_kick = 0.0
	Engine.time_scale = 1.0
	for n: String in _combat_was:
		main.combat.set(n, _combat_was[n])
	for n: String in _state_was:
		G.set(n, _state_was[n])
	var music: Array = Array(Sfx.get("_music"), TYPE_NIL, "", null)
	for p: Node in Sfx.get_children():
		if (p is AudioStreamPlayer or p is AudioStreamPlayer3D) and not music.has(p):
			p.call("stop")
	Sfx.set("_lines_waiting", Array([], TYPE_DICTIONARY, "", null))
	Sfx.set("_voice_left", 0.0)
	Sfx.set("_shout_left", 0.0)
	AudioServer.set_bus_mute(0, _muted)
	G.save_enabled = _save_was
