extends SceneTree
## Plays a scripted 20 s scene through the Sfx autoload and records Master.
## Run by `tools/make_sfx.py --mix DIR`. MIX_STEM = full | music | voice, MIX_OUT = wav path.

const LENGTH := 20.0
const STEP := 1.0 / 60.0

var sfx: Node
var stem := "full"

func _initialize() -> void:
	_run()

func _run() -> void:
	await process_frame
	sfx = root.get_node("Sfx")
	root.get_node("G").set("save_enabled", false)
	root.get_node("G").set("state", "play")
	stem = OS.get_environment("MIX_STEM")
	var record := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, record)
	# A stem is the full mix with the other buses sent to a muted one, so ducking and faders behave as in the game.
	var silent := 1 # sends only reach buses with a lower index
	AudioServer.add_bus(silent)
	AudioServer.set_bus_name(silent, "Silent")
	AudioServer.set_bus_mute(silent, true)
	var buses: PackedStringArray = ["Music", "Sfx", "Voice", "Ambient", "Ui"]
	for bus_name in buses:
		if (stem == "music" and bus_name != "Music") or (stem == "voice" and bus_name != "Voice"):
			AudioServer.set_bus_send(AudioServer.get_bus_index(bus_name), "Silent")
	record.set_recording_active(true)

	# time, call, arguments
	var script: Array = [
		[0.0, "music", ["skate"]], [0.0, "set_loop", ["rain", 0.32]], [0.0, "set_loop", ["city", 0.28]],
		[0.0, "set_surface", ["tile"]], [0.3, "set_loop", ["roll_asphalt", 0.7, 1.0]],
		[1.5, "play", ["push", -8.0]], [2.2, "play", ["push", -8.0]], [3.0, "play", ["ollie"]], [3.0, "set_loop", ["roll_asphalt", 0.0]],
		[3.2, "play", ["flip"]], [3.7, "play", ["land"]], [3.7, "set_loop", ["roll_asphalt", 0.8, 1.1]],
		[4.2, "say", ["m1_intro"]],
		[7.6, "play", ["ollie"]], [7.6, "set_loop", ["roll_asphalt", 0.0]], [8.0, "play", ["grind_start"]], [8.0, "set_loop", ["grind", 0.9]],
		[9.4, "set_loop", ["grind", 0.0]], [9.4, "play", ["grind_end"]], [9.8, "play", ["land_hard"]], [9.8, "set_loop", ["roll_asphalt", 0.8, 1.2]],
		[10.0, "play", ["combo_big"]], [10.0, "sting", ["bank"]], [10.2, "react", ["cheer"]],
		[11.0, "play", ["punch_light"]], [11.35, "play", ["punch_light"]], [11.8, "play", ["punch_heavy"]], [12.3, "play", ["board_clang"]],
		[12.8, "play", ["punch_arm"]], [13.3, "play", ["body_container"]], [13.9, "play", ["ko"]], [13.9, "sting", ["ko"]], [14.0, "react", ["whoa"]],
		[14.8, "say", ["heat_1"]], [15.0, "play", ["gunshot"]], [15.4, "play", ["gunshot"]], [15.8, "play", ["explosion"]],
		[17.0, "play", ["thunder"]], [17.5, "play", ["money"]], [18.3, "play", ["mission_win"]], [18.3, "sting", ["win"]],
	]
	var start := Time.get_ticks_msec()
	var next := 0
	while true:
		var t := (Time.get_ticks_msec() - start) / 1000.0
		while next < script.size() and t >= float(script[next][0]):
			sfx.callv(script[next][1], script[next][2])
			next += 1
		if t >= LENGTH:
			break
		await process_frame
	record.set_recording_active(false)
	record.get_recording().save_to_wav(OS.get_environment("MIX_OUT"))
	quit()
