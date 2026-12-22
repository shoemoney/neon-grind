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

func _run() -> void:
	await process_frame
	var sfx: Node = root.get_node_or_null("Sfx")
	if sfx == null or not sfx.has_method("resolve"):
		printerr("FAIL Sfx autoload missing or did not compile")
		quit(1)
		return
	var g: Node = root.get_node("G")
	g.set("save_enabled", false)
	var constants: Dictionary = (sfx.get_script() as Script).get_script_constant_map()
	var one_shots: PackedStringArray = constants["ONE_SHOTS"]
	var loops: PackedStringArray = constants["LOOPS"]
	check(one_shots.size() == 63, "one-shot id count %d" % one_shots.size())
	check(loops.size() == 16, "loop id count %d" % loops.size())
	for id in one_shots + loops:
		check(sfx.call("resolve", id) is AudioStreamWAV, "no stream for " + id)
	check(int(sfx.call("variant_count", "ollie")) == 4, "ollie variants")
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
	for id in ["roll_tile", "roll_concrete", "roll_wood", "roll_metal", "roll_wet"]:
		loops.remove_at(loops.find(id))
	for id in loops:
		sfx.call("set_loop", id, 0.6, 1.2)
	await wait(0.4)
	var entries: Dictionary = sfx.get("_loops")
	check(entries.size() >= loops.size(), "loop players")
	for id in loops:
		var player: AudioStreamPlayer = entries[id]["player"]
		var wav := player.stream as AudioStreamWAV
		check(player.playing, id + " not playing")
		check(wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end > wav.mix_rate, id + " not looped")
		check(absf(float(entries[id]["vol"]) - 0.6) < 0.05, id + " volume did not arrive")
		sfx.call("set_loop", id, 0.0)
	await wait(0.8)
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
	check(absf(reverb.room_size - 0.66) < 0.02, "warehouse reverb")
	sfx.call("set_space", "auto")

	var music_bus := AudioServer.get_bus_index("Music")
	sfx.call("set_intensity", 0.0)
	await wait(1.7)
	check(AudioServer.is_bus_effect_enabled(music_bus, 1) and AudioServer.is_bus_effect_enabled(music_bus, 2), "calm filters off")
	sfx.call("set_intensity", 1.0)
	await wait(1.7)
	check(not AudioServer.is_bus_effect_enabled(music_bus, 1), "full mix still filtered")

	sfx.call("music", "skate")
	await wait(0.3)
	check(absf(float(sfx.call("bpm")) - 110.0) < 0.5, "skate bpm")
	var phase: float = sfx.call("beat_phase")
	await wait(0.2)
	check(phase >= 0.0 and phase < 1.0 and not is_equal_approx(phase, sfx.call("beat_phase")), "beat clock does not run")

	await wait(0.5)
	var before := AudioServer.get_bus_volume_db(music_bus)
	sfx.call("play", "ko")
	await process_frame
	await process_frame
	check(AudioServer.get_bus_volume_db(music_bus) < before - 3.0, "big hit does not duck music")
	var picks: Array = []
	for i in 12:
		await wait(0.03)
		picks.append(sfx.call("_pick", "punch_light"))
	for i in range(1, picks.size()):
		check(picks[i] != picks[i - 1], "same punch twice running")
	for kind: String in ["gasp", "cheer", "whoa", "boo"]:
		sfx.call("react", kind)
		sfx.call("react", kind, Vector3(2, 0, 2))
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

	var settings: Dictionary = g.get("settings")
	settings["sfx"] = 0.5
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
