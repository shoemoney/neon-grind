extends SceneTree
## Headless check of the Sfx autoload against the contract ids.

var failures := 0

func _initialize() -> void:
	_run()

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL " + what)

const STEP := 1.0 / 120.0

func wait(seconds: float) -> void:
	for i in ceili(seconds / STEP): # by frames, never by the wall: a slow machine gets the same answer
		await process_frame

## Stands in for the skater: only what Sfx reads.
class FakeThug extends Node3D:
	var kind := "thug"
	var alive := true

class FakeBoss extends Node3D:
	var kind := "boss"
	var alive := true
	var phase := 1

class Foe extends Node3D:
	var alive := true
	var hostile := true

class FakeCombat extends Node:
	var _swing_left := 0.0

class Rider extends Node3D:
	var speed := 0.0
	var state := 0
	var stumble_t := 0.0
	var bail_reason := ""

class FakeSkater extends Node3D:
	var speed := 9.0
	var stuck := false
	var _side := 1.0
	func _process(dt: float) -> void: # rolls to and fro on the spot, so the surface under it stays the same
		if not stuck:
			position.x += _side * speed * dt
			_side = -_side
	var state := 0
	var air_time := 0.0
	var air_height := 0.0
	var surface_kind := "concrete"
	var slide_angle := 0.0
	var land_impact := 0.0
	var balance := 0.0
	var grind_kind := "5050"
	var rail: Rail
	var up_normal := Vector3.UP

func _vol(sfx: Node, id: String) -> float:
	var entries: Dictionary = sfx.get("_loops")
	return float(entries[id]["vol"]) if entries.has(id) else 0.0

## Stands in for the rider while he falls.
class FakeFall extends RefCounted:
	var hit := 0.0

class FakeRider extends Node:
	var _faller := FakeFall.new()
	var _fall := "dive"
	var _board_vel := Vector3.ZERO
	var _board_loose := Transform3D(Basis.IDENTITY, Vector3(3, 0, 1))

## Serial of the newest player that took this id, 0 for none.
func _newest(sfx: Node, id: String) -> int:
	var last := 0
	for n: Node in (sfx.get("_pool") as Array) + (sfx.get("_pool_3d") as Array):
		if str(n.get_meta(&"id", "")) == id:
			last = maxi(last, int(n.get_meta(&"serial")))
	return last

func _check_blows(sfx: Node, g: Node) -> void:
	g.set("state", "play")
	for id: String in ["punch_light", "punch_heavy", "ko", "shield_clang"]:
		check(int(sfx.call("variant_count", id)) >= 5, "too few takes of " + id)
	await wait(1.0)
	# the blow stands alone: what comes with it waits, the deck is wood on a body and steel in a parry
	var at := Vector3(2, 1, -3)
	var money := _newest(sfx, "money")
	var wood := _newest(sfx, "board_wood")
	var steel := _newest(sfx, "board_clang")
	var world := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Roll"))
	sfx.call("play_at", "punch_heavy", at)
	sfx.call("play_at", "board_clang", at, 1.0)
	sfx.call("play_at", "money", at)
	check(_newest(sfx, "money") == money, "a coin rings into the blow")
	check(_newest(sfx, "board_wood") > wood and _newest(sfx, "board_clang") == steel, "a deck on a body rings like steel")
	await wait(0.03)
	check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Roll")) < world - 8.0, "the wheels run through the blow")
	await wait(0.12)
	check(_newest(sfx, "money") > money, "what waited for the blow never came")
	check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Roll")) > world - 1.0, "the wheels are not back after the blow")
	sfx.call("play_at", "board_clang", at, 0.0)
	check(_newest(sfx, "board_clang") > steel, "a parry has no steel")
	# the last blow is one sound: the punch under it steps back
	await wait(0.6)
	sfx.call("play_at", "punch_heavy", at)
	var under: AudioStreamPlayer3D = null
	for n: Node in sfx.get("_pool_3d"):
		if str(n.get_meta(&"id", "")) == "punch_heavy" and (under == null or int(n.get_meta(&"serial")) > int(under.get_meta(&"serial"))):
			under = n
	var full := under.volume_db
	sfx.call("play_at", "ko", at)
	check(under.volume_db < full - 6.0, "the last blow is one more punch")
	# eight blows, eight sounds
	for id: String in ["punch_light", "punch_heavy", "punch_arm", "ko", "shield_clang", "board_wood", "armor_hit", "armor_guard", "force_hit", "iron_body", "coin_shot", "coin_hit"]:
		check(int(sfx.call("variant_count", id)) >= 9, "too few takes of %s for eight blows without a repeat" % id)
		var last: Array[int] = []
		for i in 40:
			var take := int(sfx.call("_next_take", id, sfx.call("variant_count", id)))
			check(not last.has(take), "%s repeats within eight blows" % id)
			last.append(take)
			if last.size() > 8:
				last.pop_front()
	# what is hit decides what is heard: the field round the throne, his arms, his chest; and a coupling is no fuel tank
	var baron := FakeBoss.new()
	var combat := FakeCombat.new()
	root.add_child(baron)
	root.add_child(combat)
	baron.position = Vector3(40, 0, 40)
	baron.add_to_group("npcs")
	combat.add_to_group("combat")
	sfx.set("_track", "boss")
	check(str(sfx.call("_on_boss", "shield_clang", baron.position)) == "force_hit", "the throne's field is a riot shield")
	baron.phase = 2
	check(str(sfx.call("_on_boss", "shield_clang", baron.position)) == "armor_guard", "his guard is a riot shield")
	check(str(sfx.call("_on_boss", "coin_hit", baron.position)) == "coin_hit", "a coin on him is no blow")
	combat._swing_left = 0.2
	check(str(sfx.call("_on_boss", "coin_hit", baron.position)) == "armor_hit", "a blow on him tinkles like a coin")
	check(str(sfx.call("_on_boss", "shield_clang", baron.position + Vector3.RIGHT * 6.0)) == "shield_clang", "a guard beside him wears the throne's field")
	baron.free()
	combat.free()
	sfx.set("_track", "")
	sfx.set("_boss", null)
	await wait(0.3)
	sfx.call("play_at", "couple_short", at)
	sfx.call("play_at", "explosion", at, -4.0, 1.4)
	check(_newest(sfx, "coupling_blast") > _newest(sfx, "explosion"), "a coupling goes up like a fuel tank")
	sfx.call("play_at", "land_hard", at)
	check(_newest(sfx, "heavy_fall") > _newest(sfx, "land_hard"), "a thug comes down on wheels")
	await wait(1.5)
	# a fall: nothing before the body is down, then the body, his clothes, and the board where it lies
	var rider := FakeRider.new()
	rider.name = "RiderVisual"
	root.add_child(rider)
	sfx.set("_rider", rider)
	await wait(0.5)
	var body := _newest(sfx, "fall_body")
	var drag := _newest(sfx, "fall_drag")
	var board := _newest(sfx, "board_drop")
	sfx.call("play", "bail")
	await wait(0.2)
	check(_newest(sfx, "fall_body") == body, "he is heard on the ground while he is still in the air")
	rider._faller.hit = 1.0
	rider._board_vel = Vector3(0, -4.0, 0)
	await wait(0.05)
	rider._board_vel = Vector3(0, 1.6, 0)
	await wait(0.15)
	check(_newest(sfx, "fall_body") > body and _newest(sfx, "fall_drag") > drag, "a fall without a body or its clothes")
	check(_newest(sfx, "board_drop") > board, "the loose board lands in silence")
	await wait(1.6)
	rider.free()
	# told what to do, he can hear it
	var music := AudioServer.get_bus_index("Music")
	var fight := AudioServer.get_bus_index("Sfx")
	sfx.get("_lines_waiting").clear()
	sfx.call("say", "combo_2")
	await wait(0.6)
	var chat := Vector2(AudioServer.get_bus_volume_db(music), AudioServer.get_bus_volume_db(fight))
	sfx.set("_voice_left", 0.0)
	await wait(0.6)
	sfx.call("say", "boss_1", Vector3.INF, 2)
	await wait(0.6)
	check(AudioServer.get_bus_volume_db(music) < chat.x - 1.2 and AudioServer.get_bus_volume_db(fight) < chat.y - 5.0, "an order gets no more room than a joke")
	sfx.set("_voice_left", 0.0)
	await wait(0.8)

## A radio line over a long grind is heard: the music and the scrape and wheels sit 3 dB or more under it, and come back.
func _check_radio(sfx: Node, g: Node) -> void:
	g.set("state", "play")
	sfx.call("cut_lines")
	sfx.call("music", "skate")
	sfx.call("set_intensity", 0.4) # bed and bass, where there was least to push away
	await wait(4.0)
	var level := func(bus: String) -> float: return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus))
	var under := func() -> Vector3: return Vector3(level.call("Music"), level.call("Grind") + level.call("Sfx"), level.call("Roll") + level.call("Sfx"))
	var before: Vector3 = under.call()
	check(float(sfx.call("say", "heat_1", Vector3.INF, 2)) > 2.0 and bool(sfx.get("_on_comms")), "no radio line to measure")
	await wait(1.5)
	var during: Vector3 = under.call()
	var down := before - during
	check(down.x >= 3.0 and down.y >= 3.0 and down.z >= 3.0, "a radio line has too little room: music, grind, wheels down %.1f %.1f %.1f dB" % [down.x, down.y, down.z])
	sfx.call("cut_lines")
	await wait(3.0)
	var back: Vector3 = (under.call() as Vector3) - before
	check(absf(back.x) < 1.0 and absf(back.y) < 1.0 and absf(back.z) < 1.0, "the music and the board are not back after the radio: %s dB" % back)

func _check_board(sfx: Node, g: Node) -> void:
	var board := FakeSkater.new()
	root.add_child(board)
	board.position = Vector3(-60, 0, 20)
	var old: Variant = g.get("player")
	g.set("player", board)
	sfx.call("set_loop", "roll_asphalt", 0.8, 1.0)
	await wait(0.7)
	check(_vol(sfx, "roll_asphalt") > 0.6 and _vol(sfx, "roll_wet") > 0.2, "wheels or water silent on the street")
	board.stuck = true
	await wait(0.8)
	check(_vol(sfx, "roll_asphalt") < 0.3, "the wheels roar while the board is stuck")
	board.stuck = false
	await wait(0.8)
	sfx.call("set_loop", "roll_asphalt", 0.0)
	await wait(0.06)
	check(_vol(sfx, "roll_asphalt") > 0.15, "rolling cuts dead on a jump")
	await wait(0.3)
	check(_vol(sfx, "roll_spin") > 0.1 and _vol(sfx, "roll_asphalt") < 0.1, "wheels do not spin in the air")
	board.surface_kind = "wood"
	sfx.call("set_loop", "roll_asphalt", 0.8, 1.0)
	await wait(0.6)
	check(str(sfx.call("surface")) == "wood" and _vol(sfx, "roll_wood") > 0.5, "skater's own surface ignored")
	check(str(sfx.call("_on_surface", "land")) == "land_wood" and str(sfx.call("_on_surface", "land_hard")) == "land_hard_wood", "wooden landing")
	board.surface_kind = "metal"
	await wait(0.2)
	check(str(sfx.call("_on_surface", "land")) == "land_metal" and str(sfx.call("_on_surface", "land_hard")) == "land_hard_metal", "landing on plate")
	board.surface_kind = "concrete"
	await wait(0.2)
	check(str(sfx.call("_on_surface", "land_hard")) == "land_hard", "landing on concrete rings like something else")
	# a curb and a roof: harder is louder and lower
	var landing := func(force: float) -> Vector2:
		board.land_impact = force
		sfx.call("play", "land")
		var newest: Node = null
		for n: Node in sfx.get("_pool"):
			if n.get_meta(&"id", "") == "land" and (newest == null or int(n.get_meta(&"serial")) > int(newest.get_meta(&"serial"))):
				newest = n
		return Vector2(newest.get("volume_db"), newest.get("pitch_scale"))
	var soft: Vector2 = landing.call(0.1)
	await wait(0.2)
	var hard: Vector2 = landing.call(0.9)
	check(hard.x > soft.x + 4.0 and hard.y < soft.y - 0.05, "a hop lands like a drop %s %s" % [soft, hard])
	# a ramp catches him softly, but he comes from high up
	check(str(sfx.call("_on_surface", "land")) == "land", "a hop is a drop")
	g.emit_signal("air_ended", 1.6, 5.0)
	board.land_impact = 0.1
	check(str(sfx.call("_on_surface", "land")) == "land_hard", "five metres down is a hop")
	sfx.call("play", "land")
	check(str(sfx.call("_on_surface", "land")) == "land", "the big jump is still in the next hop")
	board.land_impact = 0.0
	board.surface_kind = "wood"
	await wait(0.2)
	board.slide_angle = 1.2
	await wait(0.4)
	check(_vol(sfx, "slide") > 0.4, "powerslide is silent")
	board.slide_angle = 0.0
	sfx.call("set_loop", "roll_asphalt", 0.0)
	board.state = 2
	for kind: String in ["rail", "ledge", "neon"]:
		board.rail = Rail.new(PackedVector3Array([Vector3.ZERO, Vector3.FORWARD * 9.0]), kind)
		sfx.call("set_loop", "grind", 0.9)
		await wait(0.7)
		check((_vol(sfx, "grind") > 0.2) == (kind == "rail") and (_vol(sfx, "grind_ledge") > 0.2) == (kind == "ledge") and (_vol(sfx, "grind_neon") > 0.2) == (kind == "neon"), "wrong scrape on a " + kind)
	# A steel rail sings, on its own note whatever his speed, and spits when he leans; stone and the belly of the deck do neither.
	board.rail = Rail.new(PackedVector3Array([Vector3.ZERO, Vector3.FORWARD * 9.0]), "ledge")
	await wait(1.5)
	check(_vol(sfx, "grind_ring") < 0.05, "a stone ledge rings like a rail")
	board.rail = Rail.new(PackedVector3Array([Vector3.ZERO, Vector3.FORWARD * 9.0]), "rail")
	board.balance = 0.0
	await wait(1.0)
	var rings: Dictionary = (sfx.get("_loops") as Dictionary)["grind_ring"]
	var note := float(rings["target_pitch"])
	check(_vol(sfx, "grind_ring") > 0.2, "a steel rail does not ring")
	var sparks_were := _newest(sfx, "grind_spark")
	board.balance = 0.9
	board.speed = 4.0
	await wait(1.5)
	check(is_equal_approx(float(rings["target_pitch"]), note), "the rail changes its note with his speed")
	check(_newest(sfx, "grind_spark") > sparks_were, "no sparks when he leans")
	board.grind_kind = "boardslide"
	await wait(1.5)
	check(_vol(sfx, "grind_ring") < 0.05, "the deck rings like trucks")
	board.grind_kind = "5050"
	board.balance = 0.0
	board.speed = 9.0
	board.rail = Rail.new(PackedVector3Array([Vector3.ZERO, Vector3.FORWARD * 9.0]), "neon")
	await wait(0.7)
	# the grains: a stream of different pieces, brighter and louder under pressure
	var grains: Array = sfx.get("_grains")
	var laid := func() -> Array:
		var out: Array = [0, 0.0, {}] # pieces, mean level, takes
		var was := int(sfx.get("_grain_next"))
		for i in 240:
			await process_frame
			var now := int(sfx.get("_grain_next"))
			if now != was:
				var p: AudioStreamPlayer = grains[was]
				out[0] += 1
				out[1] += p.volume_db
				out[2][p.stream] = true
				was = now
		out[1] /= maxf(1.0, out[0])
		return out
	var loose: Array = await laid.call()
	board.balance = 0.9
	var pressed: Array = await laid.call()
	board.balance = 0.0
	check(int(loose[0]) >= 12 and (loose[2] as Dictionary).size() >= 6, "the scrape is one sound: %s pieces of %d takes" % [loose[0], (loose[2] as Dictionary).size()])
	check(float(pressed[1]) > float(loose[1]) + 1.5, "pressure on the trucks is not heard %.1f %.1f" % [pressed[1], loose[1]])
	board.grind_kind = "boardslide"
	await wait(0.6)
	check(_vol(sfx, "grind_wood") > 0.2 and _vol(sfx, "grind_neon") < 0.1 and str(sfx.call("_on_surface", "grind_end")) == "grind_wood_end", "a boardslide runs on its trucks")
	board.grind_kind = "5050"
	await wait(0.6)
	var filter := AudioServer.get_bus_effect(AudioServer.get_bus_index("Grind"), 0) as AudioEffectLowPassFilter
	var quick := filter.cutoff_hz
	# Pitch follows the metres a second, in the floor and in the pieces on it; what he does with his weight is only a tremble on top.
	# So a second of each is averaged: at 3 m/s instead of 9 both have to be a good fifth of an octave lower, more than any tremble.
	var loop_now: Dictionary = (sfx.get("_loops") as Dictionary)["grind_neon"]
	var pitches := func() -> Vector2:
		var sum := Vector2.ZERO
		var laid_ := 0
		var was := int(sfx.get("_grain_next"))
		for i in 240:
			await process_frame
			sum.x += float(loop_now["pitch"]) / 240.0
			if int(sfx.get("_grain_next")) != was:
				sum.y += (grains[was] as AudioStreamPlayer).pitch_scale
				laid_ += 1
				was = int(sfx.get("_grain_next"))
		return Vector2(sum.x, sum.y / maxf(1.0, laid_))
	var at_nine: Vector2 = await pitches.call()
	var ticks := func() -> int:
		var last := 0
		for n: Node in sfx.get("_pool"):
			if str(n.get_meta(&"id", "")).begins_with("grind_tick"):
				last = maxi(last, int(n.get_meta(&"serial")))
		return last
	var ticks_before: int = ticks.call()
	await wait(2.5)
	check(ticks.call() > ticks_before, "nothing passes under the trucks on a long rail")
	board.speed = 3.0
	await wait(0.5)
	var at_three: Vector2 = await pitches.call()
	check(at_three.x < at_nine.x * 0.85 and at_three.y < at_nine.y * 0.9, "the grind keeps its pitch when he slows down: floor %.2f to %.2f, pieces %.2f to %.2f" % [at_nine.x, at_three.x, at_nine.y, at_three.y])
	check(filter.cutoff_hz < quick - 800.0, "a slow grind sounds like a fast one")
	board.speed = 9.0
	board.rail = Rail.new(PackedVector3Array([Vector3.ZERO, Vector3.FORWARD * 9.0]), "ledge")
	await wait(0.1)
	check(str(sfx.call("_on_surface", "grind_end")) == "grind_ledge_end", "a pipe rings when he leaves a stone ledge")
	board.state = 4
	await wait(0.6)
	check(_vol(sfx, "grind") < 0.1 and _vol(sfx, "grind_ledge") < 0.1 and _vol(sfx, "roll_concrete") > 0.4, "a wallride scrapes like a rail")
	sfx.call("set_loop", "grind", 0.0)
	g.set("player", old)
	board.free()
	await wait(0.5)

func _run() -> void:
	await process_frame
	var sfx: Node = root.get_node_or_null("Sfx")
	if sfx == null or not sfx.has_method("resolve"):
		printerr("FAIL Sfx autoload missing or did not compile")
		quit(1)
		return
	sfx.set("fixed_step", STEP)
	var g: Node = root.get_node("G")
	g.set("save_enabled", false)
	g.set("state", "title")
	sfx.call("play_at", "gunshot", Vector3.ZERO)
	g.emit_signal("subtitle", "RAZORBACK", "Get that board!", 1.6)
	check(not (sfx.get("_pool_3d") as Array).any(func(p: Node) -> bool: return p.get("playing")) and not (sfx.get("_voice_3d") as Node).get("playing"), "the city is heard over the loading screen")
	g.set("state", "play")
	var constants: Dictionary = (sfx.get_script() as Script).get_script_constant_map()
	var one_shots: PackedStringArray = constants["ONE_SHOTS"]
	var loops: PackedStringArray = constants["LOOPS"]
	check(one_shots.size() == 115, "one-shot id count %d" % one_shots.size())
	check(loops.size() == 27, "loop id count %d" % loops.size())
	for id in one_shots + loops:
		check(sfx.call("resolve", id) is AudioStreamWAV, "no stream for " + id)
	check(int(sfx.call("variant_count", "ollie")) == 7, "ollie variants")
	for id: String in ["land", "catch", "flip", "push", "grind_start", "bail", "punch_light", "punch_heavy", "whoosh", "joint_click", "car_pass", "glass", "gunshot"]:
		check(int(sfx.call("variant_count", id)) >= 4, "too few takes of " + id)
	check((sfx.get("warned") as Dictionary).is_empty(), "warned for a contract id")
	for bus: String in ["Music", "Sfx", "Voice", "Ambient", "Ui", "SfxOccluded"]:
		check(AudioServer.get_bus_index(bus) >= 0, "bus " + bus)

	for id in one_shots:
		sfx.call("play", id)
		sfx.call("play_at", id, Vector3(1, 0, -3), -3.0, 1.1)
	for i in 80:
		sfx.call("play", "gunshot")
		await process_frame

	for i in 2:
		sfx.call("play", "no_such_sound")
		sfx.call("play_at", "no_such_sound", Vector3.ZERO)
		sfx.call("set_loop", "no_such_loop", 1.0)
		check(sfx.call("resolve", "no_such_sound") == null, "unknown id resolved")
	check((sfx.get("warned") as Dictionary).size() == 2, "unknown ids warn once each")

	# roll_asphalt is a request that lands on the surface loop, so it is checked apart.
	loops.remove_at(loops.find("roll_asphalt"))
	for id in ["roll_spin", "slide", "grind_ledge", "grind_neon", "grind_wood", "grind_ring", "grind", "comms_bed", "rain_drops", "rain_metal", "roll_tile", "roll_concrete", "roll_wood", "roll_metal", "roll_wet"]:
		loops.remove_at(loops.find(id))
	for id in loops:
		sfx.call("set_loop", id, 0.6, 1.2)
	await wait(1.6)
	var entries: Dictionary = sfx.get("_loops")
	check(entries.size() >= loops.size(), "loop players")
	for id in loops:
		var player: AudioStreamPlayer = entries[id]["player"]
		var wav := player.stream as AudioStreamWAV
		check(player.playing, id + " not playing")
		check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end > wav.mix_rate, id + " not looped")
		check(absf(float(entries[id]["vol"]) - 0.6) < 0.05, id + " volume did not arrive")
		sfx.call("set_loop", id, 0.0)
	await wait(3.0)
	for id in loops:
		check(not (entries[id]["player"] as AudioStreamPlayer).playing, id + " still playing at 0")

	# The engine frees a changed volume one frame later, the mixer's thread ready or not: quick frames wait for it, long ones need not.
	var quick := int((sfx.get_script() as GDScript).get_script_constant_map()["QUICK_FRAME_USEC"])
	var waits := int(sfx.get("mixer_waits"))
	sfx.call("_let_mixer_finish", quick - 1)
	check(int(sfx.get("mixer_waits")) == waits + 1, "a quick frame does not wait for the mixer")
	sfx.call("_let_mixer_finish", quick)
	check(int(sfx.get("mixer_waits")) == waits + 1, "a long frame waits for the mixer")
	for i in 5:
		sfx.set("_last_usec", Time.get_ticks_usec())
		sfx.call("_process", STEP)
	check(int(sfx.get("mixer_waits")) == waits + 6, "Sfx does not wait for the mixer in a row of quick frames")
	# Every volume given to a player is such a change: a steady loop gives none.
	var steady := (entries["rain"] as Dictionary)["player"] as AudioStreamPlayer
	var level := steady.volume_db
	sfx.call("_set_level", steady, level + 0.05)
	check(steady.volume_db == level, "a volume is set again for a change nobody hears")
	sfx.call("_set_level", steady, level + 0.2)
	check(is_equal_approx(steady.volume_db, level + 0.2), "a change of 0.2 dB gets lost")
	for i in 40: # a slow fade must not stall below the step
		sfx.call("_set_level", steady, level - 0.05 * i)
	check(absf(steady.volume_db - (level - 1.95)) < 0.1, "a slow fade gets stuck")
	steady.volume_db = level

	for kind: String in ["asphalt", "tile", "concrete", "wood", "metal"]:
		sfx.call("set_surface", kind)
		sfx.call("set_loop", "roll_asphalt", 0.8, 1.0)
		await wait(1.0)
		for other: String in ["asphalt", "tile", "concrete", "wood", "metal"]:
			var id := "roll_" + other
			var playing: bool = entries.has(id) and (entries[id]["player"] as AudioStreamPlayer).playing
			if other == kind:
				check(playing and float(entries[id]["vol"]) > 0.7, id + " silent on its surface")
			else:
				check(not playing or float(entries[id]["vol"]) < 0.05, id + " audible on " + kind)
		check(float(entries["roll_wet"]["vol"]) > 0.03, "no spray on " + kind)
	sfx.call("set_loop", "roll_asphalt", 0.0)
	await wait(1.5)
	for id: String in ["roll_asphalt", "roll_tile", "roll_concrete", "roll_wood", "roll_metal", "roll_wet"]:
		check(not (entries[id]["player"] as AudioStreamPlayer).playing, id + " still rolling")
	sfx.call("set_surface", "auto")
	var places: Dictionary = {Vector3(0, 0.15, 38): ["tile", "plaza"], Vector3(-125, -5, 20): ["concrete", "drain"], Vector3(60, 0, 20): ["asphalt", "open"], Vector3(132, 0.15, 112): ["wood", "open"], Vector3(0, 0.15, -100): ["concrete", "alley"]}
	for at: Vector3 in places:
		check(str(sfx.call("surface_at", at)) == places[at][0], "surface at %s" % at)
		check(str(sfx.call("space_at", at)) == places[at][1], "space at %s" % at)
	for space: String in ["open", "plaza", "alley", "drain", "warehouse"]:
		sfx.call("set_space", space)
		await wait(0.2)
		check(str(sfx.call("space")) == space, "space " + space)
	sfx.call("set_space", "warehouse")
	await wait(1.5)
	var reverb := AudioServer.get_bus_effect(AudioServer.get_bus_index("Sfx"), 0) as AudioEffectReverb
	check(absf(reverb.room_size - 0.7) < 0.02, "warehouse reverb")
	sfx.call("set_space", "auto")

	await _check_board(sfx, g)

	var music_bus := AudioServer.get_bus_index("Music")
	sfx.call("music", "skate")
	await wait(0.3)
	check(absf(float(sfx.call("bpm")) - 110.0) < 0.5, "skate bpm")
	var phase: float = sfx.call("beat_phase")
	await wait(0.2)
	check(phase >= 0.0 and phase < 1.0 and not is_equal_approx(phase, sfx.call("beat_phase")), "beat clock does not run")
	sfx.call("set_intensity", 0.0)
	await wait(4.5)
	var layers: PackedFloat32Array = sfx.get("_layer_db")
	check(layers[0] > 3.0 and layers[1] < -30.0 and layers[2] < -40.0, "standing still is not the bed alone %s" % layers)
	sfx.call("set_intensity", 1.0)
	await wait(4.5)
	layers = sfx.get("_layer_db")
	check(absf(layers[0]) < 0.1 and layers[1] > -1.0 and layers[2] > -1.0, "full mix is missing a layer %s" % layers)

	# The band follows the combo: bed and bass, then drums; and it is gone when the combo is. The bed alone vanished under wheels and rain (round 3).
	sfx.call("set_intensity", 0.75)
	g.emit_signal("combo_lost")
	await wait(4.5)
	layers = sfx.get("_layer_db").duplicate()
	var cruise_db := AudioServer.get_bus_volume_db(music_bus)
	var city_calm := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambient"))
	check(layers[1] > -3.0 and layers[2] < -40.0, "cruising is not bed and bass %s" % layers)
	g.emit_signal("combo_updated", "", 100, 3)
	var steps := PackedFloat32Array()
	for i in 480:
		await process_frame
		steps.append((sfx.get("_layer_db") as PackedFloat32Array)[2])
	layers = sfx.get("_layer_db").duplicate()
	check(layers[2] > -8.0, "a small combo brings no drums %s" % layers)
	var entry := Array(steps).filter(func(x: float) -> bool: return x > -40.0)
	check(entry.is_empty() or float(entry[0]) < layers[2] - 4.0, "the drums come in at full weight")
	g.emit_signal("combo_updated", "", 100, 9)
	await wait(4.0)
	layers = sfx.get("_layer_db").duplicate()
	check(layers[2] > -2.0 and AudioServer.get_bus_volume_db(music_bus) > cruise_db + 1.5, "a big combo has no drums %s" % layers)
	sfx.call("set_intensity", 1.0)
	await wait(0.5)
	check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambient")) < city_calm - 3.0, "the city does not make room for a fight")

	# A fight that is over takes the drums away for a breath, and a line of his own brings them back.
	var drums := func() -> float: return (sfx.get("_layer_db") as PackedFloat32Array)[2]
	g.set("state", "play")
	sfx.set("_blows", 0)
	sfx.set("_calm_left", 0.0)
	var foe := Foe.new()
	root.add_child(foe)
	foe.add_to_group("npcs")
	var was_here: Variant = g.get("player")
	var me := Node3D.new()
	root.add_child(me)
	g.set("player", me)
	g.emit_signal("combo_updated", "", 100, 9)
	sfx.call("set_intensity", 1.0)
	await wait(2.0)
	for i in 4:
		sfx.call("play", "punch_light")
		await wait(0.3)
	var in_fight := AudioServer.get_bus_volume_db(music_bus)
	sfx.call("set_intensity", 0.75)
	await wait(0.6)
	check(float(drums.call()) > -8.0, "the calm breaks in between two men")
	foe.alive = false
	await wait(4.0)
	check(float(sfx.get("_calm_left")) > 0.0 and float(drums.call()) < -40.0, "no calm after a fight: drums %.0f" % drums.call())
	check(AudioServer.get_bus_volume_db(music_bus) < in_fight - 7.0, "the calm is as loud as the fight (%.1f dB)" % (AudioServer.get_bus_volume_db(music_bus) - in_fight))
	g.emit_signal("combo_lost") # the fight's line is over, and the next one is his own
	await wait(0.5)
	g.emit_signal("combo_updated", "", 100, 9)
	await wait(7.5) # CALM_HOLD, then the drums walk in
	check(float(drums.call()) > -2.0, "his combo does not bring the band back (%.0f)" % drums.call())
	# With one of them still standing near it is one fight, whatever main.gd counts; and nothing is over while Voss stands.
	foe.alive = true
	sfx.set("_fought", true) # a brawl gone quiet: ten seconds without a blow, and he still stands there
	sfx.set("_blows", 5)
	sfx.set("_blow_at", -99.0)
	await wait(3.0)
	check(float(sfx.get("_calm_left")) == 0.0, "a calm with one of them still standing next to him")
	sfx.set("_blows", 0)
	sfx.call("set_intensity", 1.0)
	for i in 4:
		sfx.call("play", "punch_light")
		await wait(0.3)
	sfx.call("set_intensity", 0.75)
	await wait(4.0)
	check(float(sfx.get("_calm_left")) == 0.0 and float(drums.call()) > -2.0, "the calm breaks out in the middle of a brawl (%.0f)" % drums.call())
	foe.alive = false
	sfx.set("_track", "boss")
	await wait(3.0)
	check(float(sfx.get("_calm_left")) == 0.0, "a calm in front of the boss")
	sfx.set("_track", "skate")
	await wait(2.0)
	check(float(sfx.get("_calm_left")) > 0.0, "no calm when the last one is down")
	sfx.set("_calm_left", 0.0)
	sfx.set("_blows", 0)
	# Knocks with nobody there, a car and two posts, are no fight and leave no calm behind.
	foe.alive = false
	for i in 4:
		sfx.call("play", "punch_heavy")
		await wait(0.3)
	await wait(3.0)
	check(float(sfx.get("_calm_left")) == 0.0, "a calm after nothing")
	sfx.set("_blows", 0)
	g.set("player", was_here)
	foe.free()
	me.free()
	# A menu holds the band where it was, whatever main.gd reports.
	g.emit_signal("combo_lost")
	await wait(5.0)
	var held := float(drums.call())
	g.call("set_state", "pause")
	sfx.call("set_intensity", 1.0)
	await wait(2.0)
	check(held < -40.0 and float(drums.call()) < -40.0, "the drums walk in when a menu opens")
	g.call("set_state", "play")
	# The first blow of a fight has the air to itself.
	sfx.call("set_intensity", 0.75)
	await wait(5.0)
	var before_blow := AudioServer.get_bus_volume_db(music_bus)
	sfx.call("play", "punch_heavy")
	await wait(0.2)
	check(AudioServer.get_bus_volume_db(music_bus) < before_blow - 4.0, "the first blow is one more noise")
	await wait(1.5)
	sfx.call("play", "punch_heavy")
	await wait(0.2)
	check(AudioServer.get_bus_volume_db(music_bus) > before_blow - 3.0, "every blow is the first blow")
	sfx.call("set_intensity", 1.0)
	await wait(5.0)
	sfx.set("_blows", 0) # nothing of this is a fight the next checks should be calm after
	g.emit_signal("combo_updated", "", 100, 9) # and the combo as the next checks found it before

	# Rain: one request, three layers. The near one falls on steel where he stands on steel, and thins out at speed.
	var walker := FakeSkater.new()
	walker.stuck = true
	root.add_child(walker)
	var before_him: Variant = g.get("player")
	g.set("player", walker)
	sfx.call("set_loop", "rain", 0.32)
	sfx.set("_surface_set", "set")
	sfx.set("_surface", "asphalt")
	walker.speed = 0.0
	await wait(4.0)
	var dry := Vector2(_vol(sfx, "rain_drops"), _vol(sfx, "rain_metal"))
	sfx.set("_surface", "metal")
	await wait(4.0)
	var steel_ := Vector2(_vol(sfx, "rain_drops"), _vol(sfx, "rain_metal"))
	check(dry.x > dry.y and steel_.y > steel_.x and dry.x > 0.1, "rain on a steel deck is rain on a street %s %s" % [dry, steel_])
	walker.speed = 16.0
	await wait(4.0)
	check(_vol(sfx, "rain_metal") < steel_.y * 0.8 and _vol(sfx, "rain") > 0.25, "the near rain keeps up with him at full speed")
	sfx.set("_surface_set", "auto")
	sfx.set("_surface", "asphalt")
	# No carrier without a voice: somebody stops her player, and the line is over.
	g.set("state", "play")
	sfx.set("_voice_left", 0.0)
	sfx.get("_lines_waiting").clear()
	await wait(0.5)
	sfx.call("say", "boss_1", Vector3.INF, 2)
	await wait(0.8)
	check(_vol(sfx, "comms_bed") > 0.5, "Della has no radio")
	(sfx.get("_voice") as AudioStreamPlayer).stop()
	await wait(0.4)
	check(_vol(sfx, "comms_bed") < 0.05 and float(sfx.get("_voice_left")) == 0.0, "the radio hisses on without her")
	g.set("player", before_him)
	walker.free()
	await wait(1.0)

	# The gang shouts from the street, well under the story: however near the man stands.
	var street_mouth := sfx.get("_voice_3d") as AudioStreamPlayer3D
	sfx.call("say", "bark_1", Vector3(1, 1, 0), 0)
	var thug_db := Vector2(street_mouth.volume_db, street_mouth.max_db)
	sfx.set("_shout_left", 0.0)
	street_mouth.stop()
	await wait(0.6)
	sfx.call("say", "taunt_3", Vector3(1, 1, 0), 3)
	check(street_mouth.stream != null and street_mouth.max_db > thug_db.y + 10.0 and street_mouth.volume_db > thug_db.x + 10.0, "a thug shouts as loud as the Baron %s" % thug_db)
	sfx.set("_shout_left", 0.0)
	street_mouth.stop()
	await wait(1.0)

	# Big air: the music falls away, and is whole again on landing.
	sfx.call("set_intensity", 0.75)
	var flyer := FakeSkater.new()
	flyer.stuck = true
	root.add_child(flyer)
	var was_player: Variant = g.get("player")
	g.set("player", flyer)
	g.set("state", "play")
	await wait(0.3)
	var ground_db := AudioServer.get_bus_volume_db(music_bus)
	flyer.state = 1
	flyer.air_time = 0.6
	flyer.air_height = 3.0
	await wait(0.6)
	var air_db := AudioServer.get_bus_volume_db(music_bus)
	check(air_db < ground_db - 3.0 and air_db > ground_db - 7.0 and bool(sfx.call("is_muffled")), "big air is not heard in the music, or takes it away (%.1f dB)" % (air_db - ground_db))
	flyer.state = 0
	await wait(0.2)
	check(AudioServer.get_bus_volume_db(music_bus) > ground_db - 1.5 and not bool(sfx.call("is_muffled")), "music is not back on landing")
	g.set("player", was_player)
	flyer.free()
	sfx.call("set_intensity", 1.0)
	await wait(1.0)

	# The intro plays its own score on the music bus: with none of our tracks live, nothing turns it down.
	var live: String = sfx.get("_live")
	sfx.set("_live", "")
	sfx.call("set_intensity", 0.2)
	await wait(4.0)
	check(AudioServer.get_bus_volume_db(music_bus) > linear_to_db(float((g.get("settings") as Dictionary).get("music", 0.7))) - 0.5, "the intro score is turned down")
	sfx.set("_live", live)
	sfx.call("set_intensity", 1.0)
	await wait(1.5)

	# A change of track waits for the half bar, lands on a downbeat, and lifts the lead's rivals out of its way.
	await wait(fposmod(0.3 - fposmod(float(sfx.call("_beats_elapsed")), 4.0), 4.0) * 60.0 / 110.0)
	sfx.call("music", "boss")
	await wait(0.1)
	check(absf(float(sfx.call("bpm")) - 110.0) < 0.5, "track changed off the beat")
	await wait(2.7)
	check(absf(float(sfx.call("bpm")) - 97.33) < 0.5, "boss track never came in")
	check(float(sfx.call("_beats_elapsed")) < 5.0, "boss did not start at its first downbeat")
	await wait(0.2)
	check(AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index("Cues"), 0) and AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index("Combat"), 1), "no room carved for the boss lead")

	# Weapons and chimes step back as they pile up; skating never does.
	await wait(1.5)
	# Circling the boss with no thug near is no cruise: the whole band stays in.
	g.emit_signal("combo_lost")
	sfx.call("set_intensity", 0.67)
	await wait(4.0)
	layers = sfx.get("_layer_db").duplicate()
	check(str(sfx.get("_live")) == "boss" and layers[1] > -1.0 and layers[2] > -1.0, "the band thins out in front of the boss %s" % layers)
	sfx.call("set_intensity", 1.0)
	await wait(0.5)
	var first: float = sfx.call("_make_room", "explosion")
	for i in 4:
		sfx.call("_make_room", "laser")
	var late: float = sfx.call("_make_room", "gunshot")
	check(first > -2.0 and late < -4.0, "a busy fight is not thinned out")
	check(float(sfx.call("_make_room", "explosion")) > late + 2.0, "the big moment is thinned out with the rest")
	check(float(sfx.call("_make_room", "land")) >= 0.0, "skating was turned down")
	check(sfx.call("_bus_for", "combo_bank") == &"Cues" and sfx.call("_bus_for", "laser") == &"Combat" and sfx.call("_bus_for", "land") == &"Sfx", "bus routing")

	var talk: float = sfx.call("say", "m1_intro")
	check(talk > 0.5, "voice line missing")
	var loud := AudioServer.get_bus_volume_db(music_bus)
	await wait(0.4)
	var room := AudioServer.get_bus_effect(music_bus, 1) as AudioEffectEQ6
	var under := loud - AudioServer.get_bus_volume_db(music_bus)
	check(under > 3.0 and under < 9.0, "music does not step back under the voice, or goes away (%.1f dB)" % under)
	check(AudioServer.is_bus_effect_enabled(music_bus, 1) and room.get_band_gain_db(4) < -5.0 and room.get_band_gain_db(1) < -8.0, "no room for speech in the middle of the music")
	check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Cues")) < -6.0, "chimes do not duck under the voice")
	var mouth: AudioStreamPlayer = sfx.get("_voice")
	check(mouth.bus == &"VoiceComms" and mouth.playing, "Della is not on the radio")
	var hush := func() -> void:
		sfx.get("_lines_waiting").clear()
		sfx.get("_said").clear()
		sfx.set("_voice_left", 0.0)
		sfx.set("_shout_left", 0.0)
		sfx.set("_ordered", false)
		sfx.set("_hint_quiet", 0.0) # the gap between orders has a check of its own
	hush.call()
	sfx.call("say", "taunt_1")
	check(mouth.bus == &"VoiceComms", "Voss, out of earshot, is not on the loudspeakers")
	var voice_bus := AudioServer.get_bus_index("Voice")
	await wait(0.4)
	check(AudioServer.is_bus_effect_enabled(voice_bus, 2) and room.get_band_gain_db(1) < -8.0 and room.get_band_gain_db(2) < -7.0, "the bass stays on top of the Baron")
	hush.call()
	sfx.call("say", "bail_1")
	check(mouth.bus == &"VoiceNear", "ShoeMoney is not close")
	check(not AudioServer.is_bus_effect_enabled(voice_bus, 2), "ShoeMoney talks through the Baron's strip")
	hush.call()
	var shout: AudioStreamPlayer3D = sfx.get("_voice_3d")
	sfx.call("say", "thug_1", Vector3(4, 1, 0), 0)
	check(shout.playing, "a placed bark has no place")

	# Who may talk: story over warnings over banter over barks, and nobody is talked over.
	var said := func() -> String: return (mouth.stream.resource_path if float(sfx.get("_voice_left")) > 0.0 else shout.stream.resource_path).get_file().get_basename()
	hush.call()
	sfx.call("say", "bark_1", Vector3(4, 1, 0), 0)
	check(not bool(sfx.call("voice_free", 0)) and bool(sfx.call("voice_free", 1)), "voice_free over a bark")
	check(float(sfx.call("say", "bark_2", Vector3(4, 1, 0), 0)) == 0.0 and said.call() == "bark_1", "a bark talks over a bark")
	check(float(sfx.call("say", "bail_1")) > 0.0, "banter refused behind a bark")
	await wait(0.3)
	check(said.call() == "bail_1" and not shout.playing, "banter does not take over from a bark")
	sfx.call("say", "boss_2", Vector3.INF, 2)
	await wait(0.3)
	check(said.call() == "boss_2", "a warning waits for banter")
	check(float(sfx.call("say", "bail_1")) == 0.0 and float(sfx.call("say", "heat_2", Vector3.INF, 2)) == 0.0, "a line waits longer than it is worth")
	sfx.call("say", "taunt_1", Vector3.INF, 3)
	await wait(0.3)
	check(said.call() == "taunt_1" and not bool(sfx.call("voice_free", 2)), "a speech does not take over")
	check(float(sfx.get("_duck")) < -4.5, "a speech gets no more room than a remark")
	sfx.set("_voice_left", 3.0) # near the speech's end: further back than 4 s a line is dropped, story or not
	check(float(sfx.call("say", "m8_reply")) > 2.0, "a story line is dropped")
	await wait(0.2)
	check(said.call() == "taunt_1", "story cuts story")
	sfx.set("_voice_left", 0.7)
	check(float(sfx.call("say", "heat_2", Vector3.INF, 2)) == 0.0, "a warning queues behind story for too long")
	await wait(1.0)
	check(said.call() == "m8_reply", "the waiting story line never came")
	hush.call()
	await wait(0.1)
	check(bool(sfx.call("voice_free", 0)), "nobody talks, yet the air is taken")

	# His own breath: two takes never repeat, and never run over his own words.
	var own: AudioStreamPlayer = sfx.get("_effort")
	var kept: Dictionary = sfx.get("_efforts")
	check(bool(sfx.call("effort", "hurt")) and own.playing and own.bus == &"VoiceNear" and own.pitch_scale == 1.0, "a blow gets no sound out of him")
	var first_take := own.stream
	check(not bool(sfx.call("effort", "hurt")), "he grunts twice at once")
	await wait(3.5)
	check(bool(sfx.call("effort", "hurt")) and own.stream != first_take, "the same grunt twice in a row")
	sfx.call("say", "bail_1")
	check(not own.playing, "he grunts over his own line")
	await wait(0.7)
	check(not bool(sfx.call("effort", "hurt")), "he grunts in the middle of a sentence")
	for kind: String in kept:
		check((kept[kind] as Array).size() >= 4, "too few takes of him: " + kind)
	# Pain breaks off a softer sound, and nothing softer breaks off pain.
	hush.call()
	own.stop()
	await wait(10.0)
	check(bool(sfx.call("effort", "win")), "no cheer out of him")
	check(bool(sfx.call("effort", "slam")) and str(sfx.get("_effort_kind")) == "slam", "he finishes his cheer against the wall")
	check(not bool(sfx.call("effort", "punch")), "a punch grunt cuts off the pain")
	hush.call()
	own.stop()
	await wait(2.5)
	sfx.call("say", "boss_1", Vector3.INF, 2)
	check(not bool(sfx.call("effort", "win")), "he cheers over Della")
	check(bool(sfx.call("effort", "bail")) and own.volume_db < -10.0, "his pain is as loud as the line it lands on")
	hush.call()
	own.stop()
	mouth.stop()
	await wait(0.1)

	# Hero and cast stand in the same place: both rooms grow in the drain.
	var room_of := func(bus_name: String, slot: int) -> AudioEffectReverb: return AudioServer.get_bus_effect(AudioServer.get_bus_index(bus_name), slot) as AudioEffectReverb
	sfx.call("set_space", "open")
	await wait(1.0)
	var near_open: float = room_of.call("VoiceNear", 3).room_size
	check(absf(near_open - room_of.call("VoiceWorld", 1).room_size) < 0.01, "hero and cast stand in different rooms")
	sfx.call("set_space", "drain")
	await wait(2.0)
	check(room_of.call("VoiceNear", 3).room_size > near_open + 0.15 and absf(room_of.call("VoiceNear", 3).room_size - room_of.call("VoiceWorld", 1).room_size) < 0.01, "voices do not hear the place they are in")
	sfx.call("set_space", "auto")
	var thug := FakeThug.new()
	root.add_child(thug)
	thug.add_to_group("npcs")
	thug.position = Vector3(6, 0, -9)
	var cam := Camera3D.new()
	root.add_child(cam)
	var old_cam: Variant = g.get("camera")
	g.set("camera", cam)
	hush.call()
	g.emit_signal("subtitle", "RAZORBACK", "There he is! Box him in!", 1.6)
	check(shout.playing and shout.position.distance_to(thug.position) < 2.0, "the gang's subtitle is not shouted by the gang")
	# A blast close by: the music leaves for its tail, and the next line waits half a second.
	hush.call()
	await wait(2.2)
	var level_before := AudioServer.get_bus_volume_db(music_bus)
	sfx.call("play_at", "explosion", Vector3(0, 1, -6))
	await wait(0.5)
	check(AudioServer.get_bus_volume_db(music_bus) < level_before - 3.5, "the music is back before the blast is over")
	sfx.set("_blast_at", sfx.get("_clock"))
	sfx.call("say", "boss_1", Vector3.INF, 2)
	check(float(sfx.get("_voice_left")) == 0.0, "somebody talks over the blast")
	await wait(0.7)
	check(float(sfx.get("_voice_left")) > 0.0, "the line after a blast never came")
	hush.call()
	mouth.stop()
	# Blow after blow on one shield: the first is the loud one.
	var clang := func() -> float:
		sfx.set("_load", 0.0)
		sfx.call("play_at", "shield_clang", Vector3(0, 1, -5))
		var newest: Node = null
		for n: Node in sfx.get("_pool_3d"):
			if n.get_meta(&"id", "") == "shield_clang" and (newest == null or int(n.get_meta(&"serial")) > int(newest.get_meta(&"serial"))):
				newest = n
		return newest.get("volume_db")
	await wait(1.2)
	var first_clang: float = clang.call()
	await wait(0.2)
	check(clang.call() < first_clang - 3.5, "a shield rings the same at every blow")
	var hits := func() -> int: return (sfx.get("_pool") as Array).filter(func(p: Node) -> bool: return p.get("playing") and str(p.get_meta(&"id", "")) == "punch_heavy").size()
	await wait(0.6)
	g.set("state", "play")
	g.set("hp", 100.0)
	await wait(0.1)
	var before: int = hits.call()
	g.set("hp", 80.0)
	await wait(0.1)
	check(hits.call() > before, "losing health is silent")
	# Low on health with nobody touching him: he breathes, and no body hits anything.
	var slams := func() -> int:
		var latest := 0
		for n: Node in sfx.get("_pool"):
			if n.get_meta(&"id", "") == "body_wall":
				latest = maxi(latest, int(n.get_meta(&"serial")))
		return latest
	hush.call()
	g.set("hp", 20.0)
	await wait(0.6)
	var slam_before: int = slams.call()
	sfx.set("_effort_until", -99.0)
	sfx.get("_effort_at").clear()
	await wait(1.5)
	check(slams.call() == slam_before, "a body slams into something all through low health")
	check(str(sfx.get("_effort_kind")) == "breath", "he does not breathe hard on his last legs")
	g.set("hp", 100.0)
	# He grunts when something hurts and at no other time; a man knocked down is not told how to skate.
	var own_mouth := sfx.get("_effort") as AudioStreamPlayer
	var rider := Rider.new()
	root.add_child(rider)
	var rider_stood_in: Variant = g.get("player")
	g.set("player", rider)
	sfx.set("_voice_left", 0.0)
	for i in 30: # pops, landings and swings are chance: thirty of each would find one
		own_mouth.stop()
		sfx.set("_effort_until", -99.0)
		sfx.get("_effort_at").clear()
		sfx.get("_last_ms").clear()
		sfx.call("play", "ollie")
		sfx.call("play", "land_hard")
		sfx.call("play_at", "whoosh", Vector3.ZERO)
		if own_mouth.playing:
			break
	check(not own_mouth.playing, "he grunts at a pop, a landing or his own swing (%s)" % sfx.get("_effort_kind"))
	await wait(0.1)
	rider.stumble_t = 1.0
	await wait(0.1)
	check(own_mouth.playing and str(sfx.get("_effort_kind")) == "hurt", "a landing he barely saves gets nothing out of him")
	rider.stumble_t = 0.0
	# Carving a ramp takes speed off him all at once, and hurts nobody.
	own_mouth.stop()
	sfx.set("_effort_until", -99.0)
	sfx.get("_effort_at").clear()
	sfx.call("set_loop", "roll_asphalt", 0.8)
	rider.speed = 11.0
	await wait(0.8)
	sfx.set("_crash_cool", 0.0)
	rider.speed = 2.0
	await wait(0.2)
	check(not own_mouth.playing, "he grunts at a transition (%s)" % sfx.get("_effort_kind"))
	sfx.call("set_loop", "roll_asphalt", 0.0)
	rider.speed = 0.0
	sfx.get("_said").clear()
	rider.bail_reason = "hit"
	var falls: Array = ["bail_1", "bail_2", "bail_4", "bail_5"]
	for i in 8:
		var line := str(sfx.call("pick_line", falls))
		check(line == "bail_5", "knocked down by a blow and told " + line)
	check(str(sfx.call("pick_line", ["bail_1", "bail_2"])) == "", "a skating line for a knockdown when no other is left")
	rider.bail_reason = "wall"
	sfx.set("_hurt_at", sfx.get("_clock"))
	check(str(sfx.call("pick_line", ["bail_1", "bail_2"])) == "", "thrown into a wall by a blow and told a skating line")
	sfx.set("_hurt_at", -99.0)
	rider.bail_reason = "balance"
	check(str(sfx.call("pick_line", ["bail_2"])) == "bail_2", "his own falls have lost a line")
	g.set("player", rider_stood_in)
	rider.queue_free()
	check((AudioServer.get_bus_effect(AudioServer.get_bus_index("Music"), 0) as AudioEffectLowPassFilter).resonance < 0.3, "the menu filter rings")
	own_mouth.stop()
	# Quit to the title in the middle of a sentence.
	(sfx.get("_effort") as AudioStreamPlayer).stop()
	sfx.call("say", "m8_reply", Vector3.INF, 3)
	await wait(0.2)
	check(float(sfx.get("_voice_left")) > 1.0, "no line to cut")
	g.call("set_state", "title")
	await wait(0.3)
	check(float(sfx.get("_voice_left")) == 0.0 and not (sfx.get("_voice") as AudioStreamPlayer).playing, "a voice talks on over the title")
	g.call("set_state", "play")
	var voice := sfx.get("_voice") as AudioStreamPlayer
	hush.call()
	for n: int in [1, 2, 3]:
		check((sfx.get("RADIO_TIPS") as Dictionary).get(load("res://ai/boss.gd").WARNINGS[n], "") == "boss_%d" % n, "boss coaching %d and its recording differ" % n)
	g.emit_signal("subtitle", "DELLA", "Shield's gone. Ramp into the throne and bash it.", 4.0)
	await wait(0.3)
	check(voice.stream != null and voice.stream.resource_path.ends_with("boss_4.mp3") and voice.bus == &"VoiceComms", "Della's advice is silent")
	g.set("camera", old_cam)
	thug.free()
	cam.free()
	sfx.set("_voice_left", 0.0)
	await wait(1.5) # the deeper of two ducks counts, so the last line has to be over
	var music_before := AudioServer.get_bus_volume_db(music_bus)
	sfx.call("play", "ko")
	await process_frame
	await process_frame
	check(AudioServer.get_bus_volume_db(music_bus) < music_before - 3.0, "big hit does not duck music")
	var picks: Array = []
	for i in 12:
		await wait(0.03)
		picks.append(sfx.call("_pick", "punch_light"))
	for i in range(1, picks.size()):
		check(picks[i] != picks[i - 1], "same punch twice running")
	for kind: String in ["gasp", "cheer", "whoa", "boo"]:
		sfx.call("react", kind)
		sfx.call("react", kind, Vector3(2, 0, 2))
	sfx.get("_last_ms").erase("push")
	var pushes := 0
	for i in 20:
		if sfx.call("_pick", "push") != null:
			pushes += 1
		await wait(0.02)
	check(pushes <= 2, "%d pushes in 0.4 s" % pushes)
	sfx.call("thunder", 0.0)
	g.call("bank", 6000, "test")
	await wait(0.2)

	# the band for the next fight waits at its first note, and it is that note the fight begins on
	g.call("set_state", "play")
	sfx.set("_change_in", -1.0)
	sfx.call("_switch_track", "skate")
	sfx.set("_music_gain", PackedFloat32Array([0.0, 0.0]))
	sfx.set("_intensity", 0.4)
	for i in 5:
		sfx.call("_prime", 1.0)
	check(str(sfx.get("_primed")) == "chase", "nobody waits for the fight")
	await create_timer(0.8).timeout
	sfx.call("_switch_track", "chase")
	await create_timer(0.2).timeout
	var band := (sfx.get("_music") as Array)[int(sfx.get("_music_cur"))] as AudioStreamPlayer
	var past := band.get_playback_position() - ((load("res://audio/beats.gd") as GDScript).get_script_constant_map()["CUES"]["chase"] as Vector3).z
	check(band.playing and past > -0.1 and past < 0.6, "the fight begins %.2f s into its song" % past)

	for track: String in ["menu", "cruise", "skate", "chase", "boss", "street", "not_a_track", ""]:
		sfx.call("music", track)
		await process_frame
	check(float(sfx.call("say", "no_such_line")) == 0.0, "missing voice line length")

	sfx.call("set_muffled", true)
	check(bool(sfx.call("is_muffled")), "muffle on")
	sfx.call("set_muffled", false)
	check(not bool(sfx.call("is_muffled")), "muffle off")
	g.call("set_state", "pause")
	check(bool(sfx.call("is_muffled")), "pause muffles")
	g.call("set_state", "play")
	var lp := AudioServer.get_bus_effect(AudioServer.get_bus_index("Music"), 0) as AudioEffectLowPassFilter
	g.emit_signal("overclock_changed", true)
	check(lp.cutoff_hz > 3000.0, "overclock buries the music")
	g.emit_signal("overclock_changed", false)
	g.call("set_state", "pause")
	await wait(0.02)
	check(lp.cutoff_hz > 6000.0, "the menu filter clicks shut in one frame")
	await wait(0.4) # it sweeps shut
	check(lp.cutoff_hz < 3000.0, "pause does not muffle")
	check(lp.cutoff_hz > 1500.0, "pause and shop are left with a rumble") # three reviews heard no music there: 800 Hz is under what a small speaker plays
	g.call("set_state", "play")

	var settings: Dictionary = g.get("settings")
	settings["sfx"] = 0.5
	sfx.set("_voice_left", 0.0)
	sfx.set("_shout_left", 0.0)
	await wait(0.6)
	await process_frame
	await process_frame
	var bus_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Sfx"))
	check(absf(bus_db - linear_to_db(0.5)) < 0.1, "sfx setting not applied")

	await _check_radio(sfx, g)
	await _check_blows(sfx, g)
	await _check_room(sfx, g)
	await _check_bought(sfx, g)
	await _check_layers(sfx, g)

	sfx.call("music", "")
	for player: Node in sfx.get_children():
		player.call("stop")
	await wait(0.3)

	print("test_audio: %s (%d failures)" % ["OK" if failures == 0 else "FAILED", failures])
	quit(0 if failures == 0 else 1)

## Hits with body, a hole before the big moment, a breath between two orders, and a crowd with hands.
## Bought recordings are played where their folder is, today's own sounds where it is not. Every new name is heard in both.
func _check_bought(sfx: Node, g: Node) -> void:
	var have := ResourceLoader.exists("res://assets/sfx_bought/ollie_1.wav")
	print("bought sounds: %s" % ("yes" if have else "no"))
	var from := "res://assets/sfx_bought/" if have else "res://assets/sfx/"
	for id: String in ["punch_light", "punch_heavy", "ko", "ollie", "land", "land_hard", "gunshot", "explosion", "shield_clang", "roll_asphalt", "rain", "city"]:
		var stream := sfx.call("resolve", id) as AudioStream
		check(stream != null and stream.resource_path.begins_with(from), "%s is not from %s" % [id, from])
	for id: String in ["rifle", "shell_casing", "bullet_hit", "bat_hit", "fire_bottle", "explosion_far", "arrest", "riot_crowd"]:
		check(sfx.call("resolve", id) != null, "no sound at all for " + id)
	for id: String in ["punch_light", "punch_heavy", "ollie", "land", "land_hard"]:
		check(int(sfx.call("variant_count", id)) >= 4, "machine gun: " + id)
	if have:
		for id: String in ["gunshot", "rifle", "shell_casing", "bullet_hit", "explosion_far", "fire_bottle", "arrest"]:
			check(int(sfx.call("variant_count", id)) >= 4, "machine gun: " + id)
	g.call("set_state", "play")
	var cam := Camera3D.new()
	root.add_child(cam)
	var was: Variant = g.get("camera")
	g.set("camera", cam)
	await wait(3.0)
	var far := _newest(sfx, "explosion_far")
	var near := _newest(sfx, "explosion")
	sfx.call("play_at", "explosion", Vector3(0, 0, -90))
	await wait(0.3)
	check(_newest(sfx, "explosion_far") > far and _newest(sfx, "explosion") <= near, "a blast across town goes off next door") # an old voice may be taken for something else meanwhile; a new near blast would be newer
	await wait(1.0)
	sfx.call("play_at", "explosion", Vector3(0, 0, -6))
	await wait(0.3)
	check(_newest(sfx, "explosion") > near, "no near blast")
	var casing := _newest(sfx, "shell_casing")
	sfx.call("play_at", "gunshot", Vector3(3, 1, -4))
	await wait(1.0)
	check(_newest(sfx, "shell_casing") > casing, "a shot and no case on the ground")
	g.set("camera", was)
	cam.free()

func _check_room(sfx: Node, g: Node) -> void:
	g.call("set_state", "play")
	sfx.set("_lines_waiting", [])
	sfx.set("_voice_left", 0.0)
	sfx.set("_shout_left", 0.0)
	for id: String in ["punch_heavy", "punch_arm", "ko", "body_wall", "body_container", "bash", "hit", "armor_hit", "force_hit", "heavy_fall"]:
		var count := int(sfx.call("variant_count", id))
		check(count >= 6, "only %d takes of %s" % [count, id])
		var last: Array = []
		for i in 30:
			var take := int(sfx.call("_next_take", id, count))
			check(not last.has(take), "%s: a take again among the last four" % id)
			last = (last + [take]).slice(-3)
	for id: String in ["money", "combo_bank", "combo_big"]:
		check(int(sfx.call("variant_count", id)) >= 3, "one chime only: " + id)
	# an order leaves a breath behind it; the next order does not wait for that breath
	await wait(3.0)
	var voice := sfx.get("_voice") as AudioStreamPlayer
	sfx.call("say", "boss_1", Vector3.INF, 2)
	await wait(0.4)
	sfx.set("_voice_left", 0.01)
	await wait(0.2)
	check(float(sfx.call("say", "heat_1")) > 2.0, "chatter after an order is refused")
	await wait(1.9)
	check(float(sfx.get("_voice_left")) <= 0.0, "chatter right on the heels of an order")
	check(float(sfx.call("say", "boss_2", Vector3.INF, 2)) > 0.0 and float(sfx.get("_voice_left")) > 0.0, "an order waits out the pause")
	# the radio has its own strip, whoever stands there has none
	check(voice.bus == &"VoiceComms", "Della is not on the radio")
	var comms := AudioServer.get_bus_index("VoiceComms")
	var narrow := 0
	for i in AudioServer.get_bus_effect_count(comms):
		var fx := AudioServer.get_bus_effect(comms, i)
		if fx is AudioEffectHighPassFilter and (fx as AudioEffectFilter).cutoff_hz >= 400.0 or fx is AudioEffectLowPassFilter and (fx as AudioEffectFilter).cutoff_hz <= 3600.0:
			narrow += 1
	check(narrow == 2, "the radio is not band limited")
	sfx.set("_voice_left", 0.0)
	voice.stop()
	sfx.set("_ordered", false)
	sfx.set("_hint_quiet", 0.0)
	# a big bank: a hole first, the chime into it
	await wait(1.0)
	var music := AudioServer.get_bus_index("Music")
	var before := AudioServer.get_bus_volume_db(music)
	var was := _newest(sfx, "combo_big")
	sfx.get("_last_ms").erase("combo_big")
	sfx.call("play", "combo_big")
	await wait(0.08)
	check(_newest(sfx, "combo_big") == was and AudioServer.get_bus_volume_db(music) < before - 4.0, "no hole before a big bank")
	await wait(0.2)
	check(_newest(sfx, "combo_big") > was, "the big chime never came")
	await wait(1.5)
	# a crowd that is beside itself claps and whistles, a polite one does not
	await wait(3.0)
	var hands := _newest(sfx, "crowd_claps")
	sfx.call("react", "cheer", Vector3.INF, 0.1)
	await wait(0.6)
	check(_newest(sfx, "crowd_claps") == hands, "a polite crowd claps like mad")
	await wait(3.2)
	var whistles := _newest(sfx, "crowd_whistle")
	sfx.call("react", "cheer", Vector3.INF, 0.9)
	await wait(0.6)
	check(_newest(sfx, "crowd_claps") > hands and _newest(sfx, "crowd_whistle") > whistles, "a wild crowd has no hands")

## Blows in layers, the stadium round Voss, the breath between his phases, speech that only dips, a scrape that steps back.
## By name and by get(), so that this runs (and fails) on a build without any of it.
func _check_layers(sfx: Node, g: Node) -> void:
	g.call("set_state", "play")
	sfx.get("_lines_waiting").clear()
	sfx.set("_voice_left", 0.0)
	await wait(2.0)
	var at := Vector3(2, 1, -3)
	var layers := func(id: String) -> Array:
		return (sfx.get("_pool_3d") as Array).filter(func(p: Node) -> bool: return str(p.get_meta(&"id", "")) == id and p.get("playing"))
	var newest_layer := func() -> int: return maxi(_newest(sfx, "blow_layer"), _newest(sfx, "blow_tail"))
	for id: String in ["punch_light", "punch_heavy", "shield_clang", "ko"]:
		var was: int = newest_layer.call()
		sfx.call("play_at", id, at)
		await wait(0.02)
		check(newest_layer.call() > was, "%s is one bare sample" % id)
		await wait(1.6)
	# a parry is its own sound: the trick says so, and the deck rings higher than any clang
	var was_parry: int = newest_layer.call()
	sfx.call("play_at", "board_clang", at, -20.0)
	await wait(0.02)
	check(newest_layer.call() == was_parry, "a loose board is heard as a parry")
	await wait(1.0)
	g.emit_signal("trick_landed", "Parry", 150)
	sfx.call("play_at", "board_clang", at)
	await wait(0.02)
	check(newest_layer.call() > was_parry, "a parry sounds like any other clang")
	await wait(1.6)
	# a blow has a strip of its own, clear of the compressor that holds the guns down
	await wait(1.0)
	sfx.call("play_at", "punch_heavy", at)
	var on_strip := (sfx.get("_pool_3d") as Array).any(func(p: AudioStreamPlayer3D) -> bool: return p.playing and str(p.get_meta(&"id", "")) == "punch_heavy" and p.bus == &"Blows")
	var strip := AudioServer.get_bus_index("Blows")
	check(on_strip and strip >= 0 and not range(AudioServer.get_bus_effect_count(strip)).any(func(i: int) -> bool: return AudioServer.get_bus_effect(strip, i) is AudioEffectCompressor), "a blow goes through the guns' compressor")
	await wait(1.6)
	# a dense fight drops the tails
	for i in 5:
		sfx.call("play_at", "ko", at)
		await wait(0.2)
	await wait(0.4) # what the last one still owes is out, the blows are still close
	var tail := _newest(sfx, "blow_tail")
	sfx.call("play_at", "ko", at)
	await wait(0.6)
	check(tail > 0 and _newest(sfx, "blow_tail") == tail, "tails pile up in a dense fight")
	await wait(1.5)
	# heavy, shield and KO are never built the same way twice running, nor the way before that
	for id: String in ["punch_heavy", "shield_clang", "ko"]:
		var built: Array = []
		for i in 24:
			built.append(str(sfx.call("_recipe", id)))
		for i in range(2, built.size()):
			check(built[i] != built[i - 1] and built[i] != built[i - 2], "%s is the same pile again" % id)
	# pitch: never that of the blow before
	var shares: Array[float] = []
	for i in 30:
		shares.append(float(sfx.call("_jitter", "punch_light", 1.0)))
	for i in range(1, shares.size()):
		check(absf(shares[i] - shares[i - 1]) > 0.02, "two jabs at one pitch")
	# the sound bus has a ceiling
	var bus := AudioServer.get_bus_index("Sfx")
	check(range(AudioServer.get_bus_effect_count(bus)).any(func(i: int) -> bool: return AudioServer.get_bus_effect(bus, i) is AudioEffectHardLimiter), "no ceiling on the sound bus")
	# a remark takes three to four decibels and a little over from the band, and lets go slowly
	sfx.call("music", "skate")
	sfx.call("set_intensity", 1.0)
	await wait(4.0)
	var music := AudioServer.get_bus_index("Music")
	var free := AudioServer.get_bus_volume_db(music)
	sfx.get("_said").clear()
	sfx.call("say", "combo_2")
	await wait(0.8)
	var under := free - AudioServer.get_bus_volume_db(music)
	check(under > 3.0 and under < 4.5, "speech takes %.1f dB from the band" % under)
	sfx.set("_voice_left", 0.0)
	(sfx.get("_voice") as AudioStreamPlayer).stop()
	await wait(0.3)
	check(free - AudioServer.get_bus_volume_db(music) > 2.5, "the band jumps back between two lines")
	await wait(2.0)
	# Voss has a stadium round him, Della a radio, ShoeMoney the stadium only when he answers in there
	var voice := AudioServer.get_bus_index("Voice")
	var pa := func() -> bool: return AudioServer.get_bus_effect_count(voice) > 4 and AudioServer.is_bus_effect_enabled(voice, 3) and AudioServer.is_bus_effect_enabled(voice, 4)
	sfx.call("say", "taunt_1", Vector3.INF, 3)
	await wait(0.2)
	check(pa.call(), "Voss is close-miked in the arena")
	sfx.set("_voice_left", 0.0)
	sfx.set("_shout_left", 0.0)
	sfx.get("_lines_waiting").clear()
	sfx.call("say", "boss_1", Vector3.INF, 2)
	await wait(0.2)
	check(not pa.call(), "Della talks over the stadium speakers")
	sfx.set("_voice_left", 0.0)
	await wait(1.0)
	# Voss changes phase: the drums leave for a stretch and come back
	var boss := FakeBoss.new()
	root.add_child(boss)
	boss.add_to_group("npcs")
	sfx.call("music", "boss")
	await wait(6.0)
	var drums := func() -> float: return (sfx.get("_layer_db") as PackedFloat32Array)[2]
	check(float(drums.call()) > -2.0, "no drums under the boss (%.0f)" % drums.call())
	boss.phase = 2
	await wait(5.0)
	check(float(drums.call()) < -40.0, "one phase runs into the next (%.0f)" % drums.call())
	await wait(6.0)
	check(float(drums.call()) > -2.0, "the drums never come back (%.0f)" % drums.call())
	boss.free()
	sfx.call("music", "skate")
	await wait(2.0)
	# a long grind steps back once the lock-on has been heard
	var board := FakeSkater.new()
	root.add_child(board)
	var was_here: Variant = g.get("player")
	g.set("player", board)
	board.state = 2
	sfx.call("set_loop", "grind", 0.9)
	await wait(0.1)
	var early := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Grind"))
	await wait(1.5)
	var held := early - AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Grind"))
	check(held > 3.0 and held < 4.5, "a long grind drops %.1f dB" % held)
	sfx.call("set_loop", "grind", 0.0)
	g.set("player", was_here)
	board.free()
	await wait(0.5)
