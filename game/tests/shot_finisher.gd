extends "res://tests/play_boss.gd"
## The Lights Out finisher in the real yard, frame by frame: <out>/fin<try>_<n>.png


func _run() -> void:
	if not await boot():
		quit(1)
		return
	var out := OS.get_environment("SHOT").get_base_dir()
	var yard: Vector3 = city.get("marks")["yard"]
	var combat: Node = main.get("combat")
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	for shot in 3:
		var way := Vector3.FORWARD.rotated(Vector3.UP, shot * 2.1)
		put(yard + Vector3(0, 0.2, 0) - way * 6.0, way)
		combat.set("_finish_ms", -100000)
		combat.set("_streak", 3)
		combat.set("_streak_ms", load("res://ai/ai_util.gd").call("now_ms"))
		var foe: Node3D = crowd.call("spawn", ["brawler", "gunner", "rider"][shot], yard + way * 1.5 + Vector3.UP * 0.2, {"tag": "fin"})
		await wait(0.4)
		s.set("velocity", way * 10.0)
		var end := t + 3.0
		while t < end and is_instance_valid(foe) and foe.get("alive"):
			var v := {}
			steer(v, foe.global_position)
			if foe.global_position.distance_to(pos()) < 3.4:
				tap(v, "attack")
			await step(v)
		var rig: Node = main.get("rig")
		print("try %d: down %s, cinematic %s" % [shot, not is_instance_valid(foe) or not foe.get("alive"), rig.get("mode")])
		for i in 6:
			await create_timer(0.16, true, false, true).timeout
			await save("%s/fin%d_%d.png" % [out, shot, i])
		await create_timer(1.5, true, false, true).timeout
		crowd.call("clear", "fin")
	quit()
