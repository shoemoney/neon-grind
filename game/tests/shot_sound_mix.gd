extends SceneTree
## Records blows, shots, a blast, landings and three grinds over the fight music, as Master, Music and Sfx at once (sample-aligned).
## MIX_OUT=<folder> godot --headless --path . --script res://tests/shot_sound_mix.gd

class FakeSkater extends Node3D:
	var speed := 9.0
	var state := 0
	var surface_kind := "concrete"
	var slide_angle := 0.0
	var up_normal := Vector3.UP
	var grind_kind := "5050"
	var rail: Rail
	var balance := 0.2
	var air_height := 0.0
	var air_time := 0.0

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	var sfx := root.get_node("Sfx")
	var g := root.get_node("G")
	g.set("save_enabled", false)
	g.set("state", "play")
	(sfx.get("_efforts") as Dictionary).clear()
	var taps: Dictionary = {}
	for name: String in ["Sfx", "Music"]: # a tap after the bus fader: what that bus really adds to the master
		AudioServer.add_bus(1)
		AudioServer.set_bus_name(1, "Tap" + name)
		AudioServer.set_bus_send(1, "Master")
		AudioServer.set_bus_send(AudioServer.get_bus_index(name), "Tap" + name)
		taps[name.to_lower()] = "Tap" + name
	taps["master"] = "Master"
	var records: Dictionary = {}
	for key: String in taps:
		var r := AudioEffectRecord.new()
		AudioServer.add_bus_effect(AudioServer.get_bus_index(taps[key]), r)
		records[key] = r
	(sfx.get("_dice") as RandomNumberGenerator).seed = 7
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 2, 5)
	cam.make_current()
	var board := FakeSkater.new()
	root.add_child(board)
	g.set("player", board)
	sfx.call("music", "menu")
	await create_timer(0.3).timeout
	sfx.call("music", "boss")
	sfx.call("set_intensity", 1.0)
	await create_timer(3.0).timeout
	for key: String in records:
		records[key].set_recording_active(true)
	var near := Vector3(1.0, 1.0, 0.0)
	var events: Array = []
	var t := 1.0
	for id: String in ["punch_light", "punch_heavy", "punch_arm", "ko", "coin_shot", "coin_hit", "ollie", "land", "shield_clang", "gunshot", "rifle", "explosion"]:
		for i in 5:
			events.append([t, id])
			t += 3.0 if id == "explosion" else 1.3
	for surface: String in ["steel", "concrete", "wood"]:
		events.append([t, "grind_" + surface])
		t += 7.0
	var start := Time.get_ticks_msec()
	var next := 0
	var marks: Array = []
	var off := INF
	while true:
		var now := (Time.get_ticks_msec() - start) / 1000.0
		if now >= off:
			sfx.call("set_loop", "grind", 0.0)
			off = INF
		if next < events.size() and now >= float(events[next][0]):
			var id: String = events[next][1]
			var taken: AudioStreamWAV = records["sfx"].get_recording() # where it is on the tape: the wall clock drifts on a loaded box
			marks.append([taken.data.size() / (4.0 * taken.mix_rate) if taken else 0.0, id])
			if id.begins_with("grind_"):
				board.state = 2
				board.grind_kind = "boardslide" if id == "grind_wood" else "5050"
				board.rail = Rail.new(PackedVector3Array([Vector3.ZERO, Vector3.FORWARD * 90.0]), "ledge" if id == "grind_concrete" else "rail")
				sfx.call("set_loop", "grind", 0.9)
				off = now + 6.0
			else:
				sfx.call("play_at", id, near)
			next += 1
		if now >= t + 1.0:
			break
		await process_frame
	var out := OS.get_environment("MIX_OUT")
	var wall := 0.0 ## length of the tape, so that the marks need no scaling
	for key: String in records:
		records[key].set_recording_active(false)
		var tape: AudioStreamWAV = records[key].get_recording()
		tape.save_to_wav(out.path_join(key + ".wav"))
		wall = tape.get_length()
	var f := FileAccess.open(out.path_join("marks.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"wall": wall, "marks": marks}))
	f.close()
	quit()
