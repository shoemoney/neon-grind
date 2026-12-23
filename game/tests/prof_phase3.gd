extends "res://tests/play_boss.gd"
## What Voss's last phase costs. Each piece is run by itself, once, and the worst of the next frames is noted
## against the quiet frames before it: the first draw of a new material shows up under the piece that owns it.
## WHOLE=1: the real phase change instead. Results: <out>/phase3.txt

var out := ""


func note(line: String) -> void:
	print(line)
	var f := FileAccess.open(out + "/phase3.txt", FileAccess.READ_WRITE if FileAccess.file_exists(out + "/phase3.txt") else FileAccess.WRITE)
	f.seek_end()
	f.store_line(line)


func frames(n: int) -> float:
	var worst := 0.0
	var last := Time.get_ticks_usec()
	for i in n:
		await process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
	return worst


func piece(what: String, run: Callable) -> void:
	var quiet := await frames(20)
	var a := Time.get_ticks_usec()
	run.call()
	var script := (Time.get_ticks_usec() - a) / 1000.0
	var worst := await frames(12)
	note("%-14s script %5.1f ms   worst frame %5.1f ms   (quiet %4.1f)" % [what, script, worst, quiet])


func _run() -> void:
	out = OS.get_environment("SHOT").get_base_dir() if OS.has_environment("SHOT") else "user://"
	if not await boot():
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	await wait(1.0)
	note("ghosts ready: %d" % (load("res://ai/boss.gd").get("_ghost_set") as Array).size())
	await piece("knockdown", func() -> void: boss.call("_apply", 600.0))
	await wait(3.0)
	put(center + Vector3(0, 0.2, 9))
	await wait(0.5)
	if OS.has_environment("WHOLE"):
		boss.set("hp", 201.0)
		await piece("phase 3", func() -> void: boss.call("_apply", 1.0))
	else:
		boss.set_physics_process(false)
		await piece("nothing", func() -> void: pass)
		await piece("fire", func() -> void: boss.call("_burn"))
		await piece("ghosts", func() -> void: boss.call("_make_ghosts"))
		await piece("ghosts shown", func() -> void:
			for g_: Node3D in boss.get("_ghosts"):
				g_.global_position = boss.global_position + Vector3(randf_range(-3, 3), 0, 1)
				g_.visible = true)
		await piece("toast", func() -> void: g.emit_signal("toast", "VOSS OVERCLOCKS", "bad"))
		await piece("threat", func() -> void: boss.call("_threaten", "taunt_4", true))
		await piece("explosion", func() -> void: load("res://ai/ai_util.gd").call("burst", boss.call("focus_point"), "explosion"))
		await piece("sounds", func() -> void:
			load("res://ai/ai_util.gd").call("sfx", "overclock_on", 0.0, 0.7)
			load("res://ai/ai_util.gd").call("sfx", "heat_up"))
		await piece("special", func() -> void: g.call("add_special", 1.0))
		await piece("bar", func() -> void:
			boss.set("phase", 3)
			boss.call("_emit_hp"))
	quit()
