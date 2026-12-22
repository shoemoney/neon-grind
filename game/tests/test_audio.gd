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
	check(one_shots.size() == 38, "one-shot id count %d" % one_shots.size())
	check(loops.size() == 10, "loop id count %d" % loops.size())
	for id in one_shots + loops:
		check(sfx.call("resolve", id) is AudioStreamWAV, "no stream for " + id)
	check(int(sfx.call("variant_count", "ollie")) == 4, "ollie variants")
	check((sfx.get("warned") as Dictionary).is_empty(), "warned for a contract id")
	for bus: String in ["Music", "Sfx", "Voice", "Ambient", "Ui"]:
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

	for id in loops:
		sfx.call("set_loop", id, 0.6, 1.2)
	await wait(0.4)
	var entries: Dictionary = sfx.get("_loops")
	check(entries.size() == loops.size(), "loop players")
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

	print("test_audio: %s (%d failures)" % ["OK" if failures == 0 else "FAILED", failures])
	quit(0 if failures == 0 else 1)
