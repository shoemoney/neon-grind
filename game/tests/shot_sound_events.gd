extends SceneTree
## One fixed list of sound events, recorded as master, music, effects and speech: blows, a parry, a dense fight, the calm bed,
## lines over the band, Voss and ShoeMoney in the arena, the boss changing phase and a long grind. Writes marks.json beside them.
##   MIX_OUT=<folder> godot --headless --path . --script res://tests/shot_sound_events.gd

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

class FakeBoss extends Node3D:
	var kind := "boss"
	var phase := 1
	var alive := true
	var hostile := true

const AT := Vector3(1.0, 1.0, 0.0)

var sfx: Node
var g: Node
var board: FakeSkater
var records: Dictionary = {}
var marks: Array = []

func _initialize() -> void:
	_run()

func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _mark(name: String) -> void:
	var tape: AudioStreamWAV = (records["master"] as AudioEffectRecord).get_recording()
	marks.append([tape.data.size() / (4.0 * tape.mix_rate) if tape else 0.0, name])

func _blow(id: String, db := 0.0) -> void:
	_mark(id)
	if id == "parry": # what combat.gd does: the trick first, then the steel
		g.emit_signal("trick_landed", "Parry", 150)
		sfx.call("play_at", "board_clang", AT)
	else:
		sfx.call("play_at", id, AT, db)

func _run() -> void:
	await process_frame
	sfx = root.get_node("Sfx")
	g = root.get_node("G")
	g.set("save_enabled", false)
	g.set("state", "play")
	(sfx.get("_efforts") as Dictionary).clear()
	var taps: Dictionary = {}
	for name: String in ["Sfx", "Music", "Voice"]:
		AudioServer.add_bus(1)
		AudioServer.set_bus_name(1, "Tap" + name)
		AudioServer.set_bus_send(1, "Master")
		AudioServer.set_bus_send(AudioServer.get_bus_index(name), "Tap" + name)
		taps[name.to_lower()] = "Tap" + name
	taps["master"] = "Master"
	for key: String in taps:
		var r := AudioEffectRecord.new()
		AudioServer.add_bus_effect(AudioServer.get_bus_index(taps[key]), r)
		records[key] = r
	var dice := int(OS.get_environment("MIX_SEED")) if OS.has_environment("MIX_SEED") else 7 ## other draws of the same list
	(sfx.get("_dice") as RandomNumberGenerator).seed = dice
	seed(dice)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 2, 5)
	cam.make_current()
	board = FakeSkater.new()
	root.add_child(board)
	g.set("player", board)
	sfx.call("music", "menu")
	await _wait(0.3)
	sfx.call("music", "skate")
	sfx.call("set_intensity", 1.0)
	await _wait(3.0)
	for key: String in records:
		records[key].set_recording_active(true)

	_mark("sec_blows")
	for id: String in ["punch_light", "punch_heavy", "shield_clang", "parry", "ko"]:
		for i in 6:
			_blow(id)
			await _wait(1.6 if id == "ko" else 0.9)
	_mark("sec_dense")
	for i in 24:
		_blow(["punch_light", "punch_light", "punch_heavy", "punch_light", "punch_heavy", "punch_arm"][i % 6])
		await _wait(0.24)
	await _wait(1.0)
	_mark("sec_fight_music")
	await _wait(4.0)
	_mark("sec_speech") # a line of his over the band, then an order of hers
	sfx.call("say", "combo_2", Vector3.INF, 2)
	await _wait(5.0)
	sfx.call("say", "boss_1", Vector3.INF, 2)
	await _wait(8.0)
	_mark("sec_still") # nobody rides, nobody fights: the bed
	board.speed = 0.0
	sfx.call("set_intensity", 0.1)
	await _wait(8.0)
	_mark("sec_boss")
	board.speed = 9.0
	var boss := FakeBoss.new()
	root.add_child(boss)
	boss.position = Vector3(3, 0, -4)
	boss.add_to_group("npcs")
	sfx.call("music", "boss")
	sfx.call("set_intensity", 1.0)
	await _wait(5.0)
	_mark("sec_voss")
	sfx.call("say", "taunt_1", Vector3.INF, 3)
	await _wait(6.0)
	_mark("sec_voss_far")
	boss.remove_from_group("npcs")
	sfx.call("say", "taunt_2", Vector3.INF, 3)
	await _wait(6.0)
	boss.add_to_group("npcs")
	_mark("sec_answer")
	sfx.call("say", "combo_3", Vector3.INF, 3)
	await _wait(4.0)
	_mark("sec_phase")
	boss.phase = 2
	await _wait(12.0)
	_mark("sec_grind")
	boss.remove_from_group("npcs")
	sfx.call("music", "skate")
	board.state = 2
	board.speed = 12.0
	board.rail = Rail.new(PackedVector3Array([Vector3.ZERO, Vector3.FORWARD * 90.0]), "rail")
	sfx.call("play", "grind_start")
	for i in 80:
		board.speed = 12.0 if i < 30 else (5.0 if i < 55 else 16.0)
		sfx.call("set_loop", "grind", 0.9)
		if i == 30 or i == 55:
			_mark("grind_speed_%d" % int(board.speed))
		await _wait(0.1)
	sfx.call("set_loop", "grind", 0.0)
	await _wait(1.0)
	_mark("sec_end")

	var out := OS.get_environment("MIX_OUT")
	for key: String in records:
		records[key].set_recording_active(false)
		var tape: AudioStreamWAV = records[key].get_recording()
		if out != "":
			tape.save_to_wav(out.path_join(key + ".wav"))
	if out != "":
		var f := FileAccess.open(out.path_join("marks.json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(marks))
		f.close()
	print("RESULT: %d marks" % marks.size())
	quit()
