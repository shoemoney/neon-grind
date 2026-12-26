extends "res://tests/play_boss.gd"
## The last blow and what follows with no key held: he is rolling north, for the trophy stand, when Voss goes.
##   SCRIPT=res://tests/film_voss_win.gd m5film.sh <tree> out.mp4 x 1      stills: "FILM at=<s> <name>"

func _run() -> void:
	var from := Engine.get_process_frames()
	if not await boot():
		quit(1)
		return
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	await wait(1.0)
	boss.call("_resume", 3)
	boss.set("_show_on", false)
	await wait(1.0)
	put(center + Vector3(1.5, 0.2, -8), Vector3.FORWARD)
	boss.global_position = center + Vector3(-1.5, 0, -13.0)
	boss.reset_physics_interpolation()
	await wait(0.5, {"fwd": 1.0})
	s.set("velocity", Vector3(0, 0, -11.0))
	print("FILM cut=%.3f" % ((Engine.get_process_frames() - from) / 60.0 - 0.5))
	var at := Engine.get_process_frames()
	boss.set("_warned_finish", true)
	boss.set("hp", 1.0)
	boss.call("_set_mode", 7)
	boss.set("knock", Vector3(0, 0, -1))
	boss.call("_apply", 9999.0)
	for mark: float in [0.5, 1.0, 1.5, 2.0, 2.5, 2.8]:
		while (Engine.get_process_frames() - at) / 60.0 < mark:
			await step({})
		print("FILM at=%.2f t%.1f  skater %s speed %.1f  voss %s %s cam %s" % [0.5 + mark, mark, pos().snappedf(0.1), (s.get("velocity") as Vector3).length(), boss.global_position.snappedf(0.1) if is_instance_valid(boss) else Vector3.INF, boss.get("vis").is_visible_in_tree() if is_instance_valid(boss) else false, root.get_camera_3d().global_position.snappedf(0.1)])
	quit()
