extends SceneTree
## Plays a scripted 20 s scene through the Sfx autoload and records Master.
## Run by `tools/make_sfx.py --mix DIR`. MIX_STEM = full or a bus name in lower case, MIX_OUT = wav path.

const LENGTH := 20.0
const STEP := 1.0 / 60.0

var sfx: Node
var stem := "full"

class FakeSkater extends Node3D:
	var speed := 0.0
	var state := 0
	var surface_kind := "asphalt"
	var slide_angle := 0.0
	var up_normal := Vector3.UP

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	sfx = root.get_node("Sfx")
	root.get_node("G").set("save_enabled", false)
	root.get_node("G").set("state", "play")
	stem = OS.get_environment("MIX_STEM")
	(sfx.get("_efforts") as Dictionary).clear() # grunts share the voice bus: without this the check counts a landing as speech
	var record := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, record)
	# A stem is the full mix with the other buses sent to a muted one, so ducking and faders behave as in the game.
	var silent := 1 # sends only reach buses with a lower index
	AudioServer.add_bus(silent)
	AudioServer.set_bus_name(silent, "Silent")
	AudioServer.set_bus_mute(silent, true)
	var sends: Dictionary = {}
	for i in range(silent + 1, AudioServer.bus_count):
		sends[AudioServer.get_bus_name(i)] = AudioServer.get_bus_send(i)
	for i in range(silent + 1, AudioServer.bus_count):
		if stem == "full":
			break
		var up := AudioServer.get_bus_name(i)
		if stem == up.to_lower():
			AudioServer.set_bus_send(i, "Master")
			continue
		while sends.has(up) and stem != up.to_lower():
			up = sends[up]
		if stem != up.to_lower():
			AudioServer.set_bus_send(i, "Silent")
	sfx.call("music", "menu") # play always comes from the menu, so the track joins past its intro
	await create_timer(0.3).timeout
	sfx.call("music", "skate")
	await create_timer(2.2).timeout
	record.set_recording_active(true)

	var board := FakeSkater.new()
	root.add_child(board)
	board.position = Vector3(-60, 0, 20)
	root.get_node("G").set("player", board)
	sfx.call("set_intensity", 0.65)
	# time, call, arguments. "speed" drives the stand-in skater.
	var script: Array = [
		[0.0, "set_loop", ["rain", 0.32]], [0.0, "set_loop", ["city", 0.28]],
		[0.0, "speed", 3.0], [0.1, "set_loop", ["roll_asphalt", 0.5, 0.85]], [0.2, "play", ["push", -8.0]],
		[0.9, "speed", 5.5], [0.9, "play", ["push", -8.0]], [0.9, "set_loop", ["roll_asphalt", 0.8, 0.95]], [1.6, "speed", 8.0], [1.6, "set_loop", ["wind", 0.3, 1.0]], [1.6, "play", ["push", -8.0]], [1.6, "set_loop", ["roll_asphalt", 0.8, 1.05]],
		[0.5, "say", ["m1_intro"]],
		[4.1, "play", ["ollie"]], [4.1, "set_loop", ["roll_asphalt", 0.0, 1.05]], [4.25, "play", ["flip"]], [4.55, "play", ["catch"]], [4.75, "play", ["land"]], [4.75, "set_loop", ["roll_asphalt", 0.8, 1.1]],
		[5.4, "speed", 10.0], [5.4, "play", ["ollie"]], [5.4, "set_loop", ["roll_asphalt", 0.0, 1.1]], [5.75, "play", ["grind_start"]], [5.75, "set_loop", ["grind", 0.9, 1.1]],
		[7.3, "set_loop", ["grind", 0.0]], [7.3, "play", ["grind_end"]], [7.65, "play", ["land_hard"]], [7.65, "set_loop", ["roll_asphalt", 0.8, 1.15]],
		[7.95, "play", ["combo_bank"]], [8.1, "react", ["cheer"]],
		[8.6, "music", ["boss"]], [8.6, "set_intensity", [1.0]], [8.7, "react", ["gasp"]], [8.8, "speed", 5.0],
		[10.0, "play", ["laser"]], [10.3, "play", ["laser"]], [10.6, "play", ["laser"]], [10.7, "play", ["whoosh"]], [10.8, "play", ["punch_light"]], [11.1, "play", ["punch_light"]],
		[11.4, "play", ["explosion"]], [11.5, "play", ["coin_hit"]], [11.7, "play", ["money"]], [11.9, "play", ["punch_heavy"]], [12.0, "play", ["combo_bank"]],
		[12.3, "play", ["laser"]], [12.5, "play", ["gunshot"]], [12.7, "play", ["gunshot"]], [12.9, "play", ["board_clang"]], [13.1, "play", ["coin_hit"]], [13.3, "play", ["rampage_2"]], [13.6, "play", ["body_container"]],
		[13.9, "say", ["heat_1"]], [14.2, "play", ["laser"]], [14.5, "play", ["explosion"]], [14.7, "play", ["laser"]], [15.0, "play", ["special_ready"]],
		[16.2, "play", ["glass"]], [16.6, "play", ["punch_arm"]], [17.0, "play", ["ko"]], [17.0, "sting", ["ko"]], [17.2, "react", ["whoa"]], [17.8, "play", ["thunder"]],
		[18.0, "music", ["cruise"]], [18.0, "set_intensity", [0.4]],
	]
	var start := Time.get_ticks_msec()
	var next := 0
	while true:
		var t := (Time.get_ticks_msec() - start) / 1000.0
		while next < script.size() and t >= float(script[next][0]):
			if script[next][1] == "speed":
				board.speed = script[next][2]
			else:
				sfx.callv(script[next][1], script[next][2])
			next += 1
		if t >= LENGTH:
			break
		await process_frame
	record.set_recording_active(false)
	record.get_recording().save_to_wav(OS.get_environment("MIX_OUT"))
	quit()
