extends SceneTree
## Headless check of the Sfx autoload against the contract ids.

var failures := 0

func _initialize() -> void:
	_run()

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL " + what)

func wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame

## Stands in for the skater: only what Sfx reads.
class FakeThug extends Node3D:
	var kind := "thug"
	var alive := true

class FakeSkater extends Node3D:
	var speed := 9.0
	var stuck := false
	var _side := 1.0
	func _process(dt: float) -> void: # rolls to and fro on the spot, so the surface under it stays the same
		if not stuck:
			position.x += _side * speed * dt
			_side = -_side
	var state := 0
	var surface_kind := "concrete"
	var slide_angle := 0.0
	var rail: Rail
	var up_normal := Vector3.UP

func _vol(sfx: Node, id: String) -> float:
	var entries: Dictionary = sfx.get("_loops")
	return float(entries[id]["vol"]) if entries.has(id) else 0.0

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
	check(str(sfx.call("_on_surface", "land")) == "land_wood", "wooden landing")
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
		check((_vol(sfx, "grind") > 0.4) == (kind == "rail") and (_vol(sfx, "grind_ledge") > 0.4) == (kind == "ledge") and (_vol(sfx, "grind_neon") > 0.4) == (kind == "neon"), "wrong scrape on a " + kind)
	var filter := AudioServer.get_bus_effect(AudioServer.get_bus_index("Grind"), 0) as AudioEffectLowPassFilter
	var quick := filter.cutoff_hz
	board.speed = 3.0
	await wait(0.2)
	check(filter.cutoff_hz < quick - 800.0, "a slow grind sounds like a fast one")
	board.speed = 9.0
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
	check(one_shots.size() == 75, "one-shot id count %d" % one_shots.size())
	check(loops.size() == 22, "loop id count %d" % loops.size())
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
	for id in ["roll_spin", "slide", "grind_ledge", "grind_neon", "grind", "comms_bed", "roll_tile", "roll_concrete", "roll_wood", "roll_metal", "roll_wet"]:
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
	check(layers[0] > 3.0 and layers[1] < -30.0 and layers[2] < -40.0, "calm is not the bed alone %s" % layers)
	sfx.call("set_intensity", 1.0)
	await wait(4.5)
	layers = sfx.get("_layer_db")
	check(absf(layers[0]) < 0.1 and layers[1] > -1.0 and layers[2] > -1.0, "full mix is missing a layer %s" % layers)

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
	var first: float = sfx.call("_make_room", "explosion")
	for i in 4:
		sfx.call("_make_room", "laser")
	check(first > -2.0 and float(sfx.call("_make_room", "explosion")) < first - 4.0, "a busy fight is not thinned out")
	check(float(sfx.call("_make_room", "land")) >= 0.0, "skating was turned down")
	check(sfx.call("_bus_for", "combo_bank") == &"Cues" and sfx.call("_bus_for", "laser") == &"Combat" and sfx.call("_bus_for", "land") == &"Sfx", "bus routing")

	var talk: float = sfx.call("say", "m1_intro")
	check(talk > 0.5, "voice line missing")
	var loud := AudioServer.get_bus_volume_db(music_bus)
	await wait(0.4)
	check(AudioServer.get_bus_volume_db(music_bus) < loud - 5.0, "music does not duck under the voice")
	check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Cues")) < -6.0, "chimes do not duck under the voice")
	var mouth: AudioStreamPlayer = sfx.get("_voice")
	check(mouth.bus == &"VoiceComms" and mouth.playing, "Della is not on the radio")
	sfx.call("say", "taunt_1")
	check(mouth.bus == &"VoiceComms", "Voss, out of earshot, is not on the loudspeakers")
	sfx.call("say", "bail_1")
	check(mouth.bus == &"VoiceNear", "ShoeMoney is not close")
	sfx.call("say", "thug_1", Vector3(4, 1, 0))
	var shout: AudioStreamPlayer3D = sfx.get("_voice_3d")
	check(shout.playing and mouth.playing, "a placed bark has no place, or cuts off the radio")
	shout.stop()
	var thug := FakeThug.new()
	root.add_child(thug)
	thug.add_to_group("npcs")
	thug.position = Vector3(6, 0, -9)
	var cam := Camera3D.new()
	root.add_child(cam)
	var old_cam: Variant = g.get("camera")
	g.set("camera", cam)
	g.emit_signal("subtitle", "RAZORBACK", "There he is! Box him in!", 1.6)
	check(shout.playing and shout.position.distance_to(thug.position) < 2.0, "the gang's subtitle is not shouted by the gang")
	g.emit_signal("subtitle", "RAZORBACK", "Get that board!", 1.6)
	check(shout.playing and (sfx.get("_voice_3d_b") as AudioStreamPlayer3D).playing, "a second shout cuts off the first")
	var hits := func() -> int: return (sfx.get("_pool") as Array).filter(func(p: Node) -> bool: return p.get("playing") and str(p.get_meta(&"id", "")) == "punch_heavy").size()
	await wait(0.6)
	g.set("state", "play")
	g.set("hp", 100.0)
	await wait(0.1)
	var before: int = hits.call()
	g.set("hp", 80.0)
	await wait(0.1)
	check(hits.call() > before, "losing health is silent")
	g.set("hp", 100.0)
	var voice := sfx.get("_voice") as AudioStreamPlayer
	g.emit_signal("subtitle", "BARON VOSS", "Shield's gone. Ramp into the throne and bash it.", 4.0)
	await wait(0.3)
	check(voice.stream != null and voice.stream.resource_path.ends_with("voss_4.mp3") and voice.bus == &"VoiceComms", "the Baron's advice is silent")
	g.set("camera", old_cam)
	thug.free()
	cam.free()
	sfx.set("_voice_left", 0.0)
	await wait(0.5)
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
	check(lp.cutoff_hz < 1500.0, "pause does not muffle deeply")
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

	sfx.call("music", "")
	for player: Node in sfx.get_children():
		player.call("stop")
	await wait(0.3)

	print("test_audio: %s (%d failures)" % ["OK" if failures == 0 else "FAILED", failures])
	quit(0 if failures == 0 else 1)
