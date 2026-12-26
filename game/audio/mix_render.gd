extends SceneTree
## Plays a scripted 60 s scene through the Sfx autoload and records Master.
## Run by `tools/make_sfx.py --mix DIR`. MIX_STEM = full or a bus name in lower case, MIX_OUT = wav path.

const LENGTH := 65.0 ## the dummy driver mixes a little slower than the wall clock: this gives 60 s of sound
const STEP := 1.0 / 60.0

var sfx: Node
var stem := "full"

class FakeSkater extends Node3D:
	var speed := 0.0
	var state := 0
	var surface_kind := "asphalt"
	var slide_angle := 0.0
	var up_normal := Vector3.UP
	var grind_kind := "5050"
	var air_height := 0.0
	var air_time := 0.0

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
		# 0 to 14 s: the ride, Della, pops, a long rail, a ledge and a neon tube
		[0.0, "set_loop", ["rain", 0.32]], [0.0, "set_loop", ["city", 0.28]],
		[0.0, "speed", 3.0], [0.1, "set_loop", ["roll_asphalt", 0.5, 0.85]], [0.2, "play", ["push", -8.0]],
		[0.9, "speed", 5.5], [0.9, "play", ["push", -8.0]], [0.9, "set_loop", ["roll_asphalt", 0.8, 0.95]], [1.6, "speed", 8.0], [1.6, "set_loop", ["wind", 0.3, 1.0]], [1.6, "play", ["push", -8.0]],
		[0.5, "say", ["m1_intro"]],
		[5.6, "play", ["ollie"]], [5.6, "set_loop", ["roll_asphalt", 0.0, 1.05]], [5.75, "play", ["flip"]], [6.0, "play", ["catch"]], [6.2, "play", ["land"]], [6.2, "set_loop", ["roll_asphalt", 0.8, 1.1]],
		[6.8, "speed", 10.0], [6.8, "play", ["ollie"]], [6.8, "set_loop", ["roll_asphalt", 0.0, 1.1]], [7.1, "play", ["grind_start"]], [7.1, "set_loop", ["grind", 0.9, 1.1]],
		[9.3, "set_loop", ["grind", 0.0]], [9.3, "play", ["grind_end"]], [9.7, "play", ["land_hard"]], [9.7, "set_loop", ["roll_asphalt", 0.8, 1.15]], [9.9, "play", ["money"]], [10.4, "play", ["money"]],
		[11.0, "play", ["grind_start"]], [11.0, "set_loop", ["roll_asphalt", 0.0, 1.1]], [11.0, "set_loop", ["grind", 0.9, 1.0]], [12.8, "set_loop", ["grind", 0.0]], [12.8, "play", ["grind_end"]], [12.9, "set_loop", ["roll_asphalt", 0.8, 1.1]],
		[13.1, "play", ["combo_bank"]], [13.4, "react", ["cheer"]], [14.2, "play", ["combo_tick"]], [14.5, "play", ["pickup"]],
		# 15 to 23 s: he talks himself, chimes, a big bank
		[15.0, "say", ["combo_2"]], [17.0, "play", ["ollie"]], [17.5, "play", ["land"]],
		[20.6, "play", ["special_ready"]], [21.6, "bank", 6000], [21.6, "play", ["combo_big"]], [22.3, "react", ["cheer"]], [23.0, "react", ["cheer"]],
		# 24 to 36 s: the boss, two hints back to back, heavy and light hits
		[24.0, "music", ["boss"]], [24.0, "set_intensity", [1.0]], [24.3, "speed", 6.0], [25.0, "react", ["gasp"]],
		[26.0, "say", ["boss_1", Vector3.INF, 2]], [30.9, "say", ["boss_2", Vector3.INF, 2]],
		[27.0, "play", ["punch_light"]], [27.4, "play", ["punch_light"]], [27.9, "play", ["punch_heavy"]], [28.7, "play", ["punch_heavy"]], [29.5, "play", ["punch_arm"]], [30.3, "play", ["body_wall"]],
		[31.5, "play", ["punch_heavy"]], [32.3, "play", ["body_container"]], [33.1, "play", ["board_clang"]], [33.9, "play", ["punch_heavy"]], [34.7, "play", ["bash"]], [35.4, "play", ["hit"]],
		[36.4, "play", ["whoosh"]], [36.6, "play", ["armor_hit"]], [37.6, "play", ["punch_light"]], [38.1, "play", ["punch_heavy"]], [38.9, "play", ["ko"]], [38.9, "sting", ["ko"]], [39.3, "react", ["whoa"]],
		# 40 to 60 s: weapons, rewards, Voss, Della, a last grind
		[40.5, "play", ["laser"]], [40.9, "play", ["laser"]], [41.3, "play", ["explosion"]], [42.2, "play", ["coin_hit"]], [42.5, "play", ["money"]], [43.0, "play", ["rampage_2"]], [43.8, "play", ["combo_bank"]],
		[44.5, "say", ["taunt_1", Vector3.INF, 3]], [46.0, "play", ["punch_heavy"]], [47.5, "play", ["gunshot"]], [48.5, "play", ["punch_arm"]],
		[50.6, "music", ["cruise"]], [50.6, "set_intensity", [0.4]], [50.8, "react", ["boo"]], [51.5, "say", ["heat_1"]],
		[52.0, "play", ["grind_start"]], [52.0, "set_loop", ["grind", 0.9, 1.0]], [52.0, "set_loop", ["roll_asphalt", 0.0, 1.0]], [55.0, "set_loop", ["grind", 0.0]], [55.0, "play", ["grind_end"]], [55.1, "set_loop", ["roll_asphalt", 0.8, 1.0]],
		[56.5, "play", ["combo_bank"]], [57.2, "play", ["money"]], [58.0, "sting", ["win"]], [58.0, "react", ["cheer"]],
	]
	var length := LENGTH
	# MIX_SCENE=radio: one radio line (MIX_LINE) over a long grind and the street track, nothing else: what the duck is measured on.
	if OS.get_environment("MIX_SCENE") == "radio":
		length = 13.0
		var line := OS.get_environment("MIX_LINE")
		script = [[0.0, "speed", 9.0], [0.0, "set_loop", ["city", 0.28]], [0.0, "set_intensity", [0.65]], [0.1, "play", ["grind_start"]], [0.1, "set_loop", ["grind", 0.9, 1.0]], [4.0, "say", [line, Vector3.INF, 2]]]
	script.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	var start := Time.get_ticks_msec()
	var next := 0
	while true:
		var t := (Time.get_ticks_msec() - start) / 1000.0
		while next < script.size() and t >= float(script[next][0]):
			if script[next][1] == "speed":
				board.speed = script[next][2]
			elif script[next][1] == "bank":
				root.get_node("G").emit_signal("combo_banked", script[next][2], "")
			else:
				sfx.callv(script[next][1], script[next][2])
			next += 1
		if t >= length:
			break
		await process_frame
	record.set_recording_active(false)
	record.get_recording().save_to_wav(OS.get_environment("MIX_OUT"))
	quit()
