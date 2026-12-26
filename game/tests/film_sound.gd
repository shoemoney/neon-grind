extends "res://tests/play.gd"
## One minute through the four moods of the score, ride, fight, the calm after it and the boss, with the bot playing.
## STEMS=<folder> also writes music.wav, effects.wav, speech.wav, master.wav (what each adds to the mix) and marks.json.
##   PASS="STEMS=~/stems" SCRIPT=res://tests/film_sound.gd m5film.sh <tree> play.mp4 all 0

var _tapes: Dictionary = {}
var _marks: Array = []
var _start := -1

func _run() -> void:
	if not await boot():
		quit(1)
		return
	current_scene = main
	OS.unset_environment("SECS")
	_survey()
	physics_frame.connect(_drive)
	_tap()
	if OS.has_environment("TRACE"):
		_trace()
	_at(1.0, func() -> void:
		for tape: AudioEffectRecord in _tapes.values():
			tape.set_recording_active(true)
		_start = Engine.get_process_frames()
		_mark("ride"))
	_later_say(6.0, "combo_2")
	await _scene("ride", _staged("plaza", 14.0))
	_mark("fight")
	_later_say(9.0, "heat_1")
	_at(17.0, _end_fight)
	_at(24.0, func() -> void: _say("combo_1"))
	await _scene("fight", _staged("yard", 32.0))
	_mark("boss")
	_later_say(7.0, "boss_1")
	var last := _staged("boss", 16.0)
	await _scene("boss", last)
	_mark("end")
	_write()
	await _fade(1.0)
	print("FILM done=%.2f" % _film_time())
	quit()

## TRACE=1: once a second, what the mixer believes.
func _trace() -> void:
	var sfx := root.get_node("Sfx")
	while true:
		await create_timer(1.0).timeout
		print("SCN t=%4.1f %s i=%.2f/%.2f fighting=%s blows=%d calm=%.1f drums=%s threats=%d heat=%.1f combo=%d music=%.1f" % [_film_time(), sfx.get("_live"), sfx.get("_intensity"), sfx.get("_intensity_now"), sfx.call("_fighting"), sfx.get("_blows"),
			sfx.get("_calm_left"), sfx.get("_drums_on"), (main.get("combat").get("threats") as Array).size(), g.get("heat"), sfx.get("_combo_mult"), AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))])

func _staged(name: String, secs: float) -> Dictionary:
	var c: Dictionary = (SCN[name] as Dictionary).duplicate(true)
	c.secs = secs
	c.erase("finish")
	return c

## Everybody goes down, and what follows is what a player hears when he has won.
func _end_fight() -> void:
	_mark("calm")
	for a: Node in crowd.get("actors"):
		if is_instance_valid(a) and a.get("alive") and a.get("hostile"):
			a.call("take_hit", 9999.0, Vector3(3, 2, 0), "bash")
	_clear_the_ground()
	g.call("add_heat", -5.0)
	fight = false
	goals_at.assign([(city.get("marks") as Dictionary)["yard"]])

## What the blow above did not finish (armour, a second wave) is taken away a moment later.
func _clear_the_ground() -> void:
	await create_timer(0.8).timeout
	for a: Node in crowd.get("actors"):
		if is_instance_valid(a) and a.get("alive") and a.get("hostile"):
			a.queue_free()

func _at(secs: float, what: Callable) -> void:
	await create_timer(secs).timeout
	what.call()

func _later_say(secs: float, id: String) -> void:
	_at(secs, func() -> void: _say(id))

func _say(id: String) -> void:
	print("SCN say %s %.1f" % [id, float(root.get_node("Sfx").call("say", id, Vector3.INF, 2))])

func _tap() -> void:
	var groups := {"music": ["Music"], "effects": ["Sfx", "Ambient", "Ui"], "speech": ["Voice"], "master": []}
	for key: String in groups:
		var into := 0
		if not (groups[key] as Array).is_empty():
			into = 1
			AudioServer.add_bus(into)
			AudioServer.set_bus_name(into, "Tap" + key)
			AudioServer.set_bus_send(into, "Master")
			for bus: String in groups[key]:
				AudioServer.set_bus_send(AudioServer.get_bus_index(bus), "Tap" + key)
		var tape := AudioEffectRecord.new()
		AudioServer.add_bus_effect(AudioServer.get_bus_index("Tap" + key) if into > 0 else 0, tape)
		_tapes[key] = tape

func _mark(name: String) -> void:
	var sfx := root.get_node("Sfx")
	var tape: AudioStreamWAV = (_tapes["master"] as AudioEffectRecord).get_recording()
	var at := tape.data.size() / (4.0 * tape.mix_rate) if tape else 0.0
	_marks.append([name, at])
	print("SCN mark %s tape=%.2f film=%.2f track=%s drums=%s calm=%.1f" % [name, at, _film_time(), sfx.get("_live"), sfx.get("_drums_on"), sfx.get("_calm_left")])

func _write() -> void:
	var out := OS.get_environment("STEMS")
	if out == "":
		return
	DirAccess.make_dir_recursive_absolute(out)
	for key: String in _tapes:
		(_tapes[key] as AudioEffectRecord).set_recording_active(false)
		(_tapes[key] as AudioEffectRecord).get_recording().save_to_wav(out.path_join(key + ".wav"))
	var f := FileAccess.open(out.path_join("marks.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(_marks))
