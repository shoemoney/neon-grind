extends "res://tests/play_boss.gd"
## Longest frames of the moments that load something: waves, single enemies, new districts, mission starts.
## Runs windowed through tools/shot.sh for real numbers, or headless for script time only.

func _worst(what: String, act: Callable, seconds: float = 1.2) -> void:
	for i in 20:
		await process_frame
	var began := Time.get_ticks_usec()
	act.call()
	var call_ms := (Time.get_ticks_usec() - began) / 1000.0
	var last := began
	var worst := 0.0
	var over := 0
	while Time.get_ticks_usec() - began < seconds * 1e6:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		over += 1 if now - last > 25000 else 0
		last = now
	_say("%-22s worst %6.1f ms   call %6.1f ms   frames over 25 ms: %d" % [what, worst, call_ms, over])

## Also next to the picture path, since shot.sh keeps only the tail of the log.
func _say(line: String) -> void:
	print("HITCH ", line)
	if OS.has_environment("SHOT"):
		var path := OS.get_environment("SHOT") + ".txt"
		var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
		f.seek_end()
		f.store_line(line)

func _run() -> void:
	var t0 := Time.get_ticks_msec()
	if not await boot():
		quit(1)
		return
	_say("load %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	g.set("missions_done", {"m1": true, "m2": true, "m3": true, "m4": true})
	var marks: Dictionary = city.get("marks")
	var missions: Node = main.get("missions")
	await _worst("idle", func() -> void: pass)
	put(marks["yard"])
	await _worst("yard, arriving", func() -> void: put(marks["yard"] + Vector3(0, 0.2, 0)))
	for i in 2:
		await _worst("wave of six, no. %d" % (i + 1), func() -> void: crowd.call("spawn_wave", "thug", 6, marks["yard"] + Vector3(0, 0, 10), 5.0, "bot"), 2.5)
		crowd.call("clear", "bot")
	for kind: String in ["enforcer", "drone", "ped", "boss"]:
		await _worst(kind, func() -> void: crowd.call("spawn", kind, marks["yard"] + Vector3(0, 0.2, 8), {"tag": "bot"}))
		crowd.call("clear", "bot")
	for id: String in ["m5", "m3", "m9", "m10", "m11"]:
		await _worst("mission " + id, func() -> void: missions.call("start", id), 3.0)
		missions.call("abort")
	for id: String in ["heights", "neon_row", "hq"]:
		await _worst(id + ", arriving", func() -> void: put(marks[id] + Vector3(0, 0.2, 0)))
	quit()
