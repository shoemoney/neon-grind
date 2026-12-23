extends SceneTree
## Cost of a wave: call time, worst frame, and every frame over 20 ms (index:ms). WARM=1 awaits Crowd.warm_up first.
var g: Node
var slow: PackedStringArray = []
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	g = root.get_node("G")
	g.set("save_enabled", false)
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while not main.get("ready_to_play"):
		await process_frame
	g.set("missions_done", {"m1": true})
	main.call("_on_start", false)
	var crowd: Node = main.get("crowd")
	var yard: Vector3 = main.get("city").get("marks")["yard"]
	crowd.set("ambient_gangs", false)
	main.get("skater").call("teleport", yard + Vector3(0, 0.2, 8), Vector3.FORWARD)
	for i in 240:
		await process_frame
	if OS.get_environment("WARM") == "1":
		var t1 := Time.get_ticks_msec()
		await load("res://ai/crowd.gd").warm_up(main)
		print("warm_up took %d ms, %d frames idle" % [Time.get_ticks_msec() - t1, 0])
	var base := await _worst(120)
	print("idle slow frames ms: ", " ".join(slow))
	for round in 3:
		var t := Time.get_ticks_usec()
		var out: Array = crowd.call("spawn_wave", "thug", 6, yard + Vector3(0, 0.2, -4), 5.0, "prof")
		var call_ms := (Time.get_ticks_usec() - t) / 1000.0
		var worst := await _worst(90)
		print("wave %d: call %.1f ms, worst frame %.1f ms (idle worst %.1f), %d actors" % [round, call_ms, worst, base, crowd.call("count", "prof")])
		print("   slow frames ms: ", " ".join(slow))
		crowd.call("clear", "prof")
		await _worst(30)
	for v: String in ["brawler", "gunner", "rider", "brute", "ped", "ped2", "enforcer", "drone", "boss"]:
		var ms: PackedStringArray = []
		for k in 3:
			var t := Time.get_ticks_usec()
			crowd.call("spawn", v, yard + Vector3(k * 2, 0.2, -4), {"tag": "prof"})
			ms.append("%.1f" % ((Time.get_ticks_usec() - t) / 1000.0))
		print("  %-9s %s ms" % [v, " ".join(ms)])
		await process_frame
		crowd.call("clear", "prof")
		await process_frame
	var traffic: Node = main.get("traffic")
	var cop_ms: PackedStringArray = []
	for k in 3:
		var t2 := Time.get_ticks_usec()
		traffic.call("spawn_cop", yard + Vector3(k * 6, 0.2, 20), Vector3.FORWARD)
		var call_ms := (Time.get_ticks_usec() - t2) / 1000.0
		cop_ms.append("%.1f (frame %.1f)" % [call_ms, await _worst(3)])
		await create_timer(2.5).timeout
	print("  cruiser   %s ms" % " ".join(cop_ms))
	traffic.call("dismiss_cops")
	# the same 600 steps with every driver thinking every step, then as the game runs them
	traffic.set_physics_process(false)
	for all: bool in [true, false]:
		var t3 := Time.get_ticks_usec()
		for k in 600:
			if all:
				for c: Node in traffic.get("cars"):
					c.set("owed", 1.0 / 30.0 - 1.0 / 120.0)
			traffic.call("_physics_process", 1.0 / 120.0)
		print("  traffic   %.3f ms a step, %s" % [(Time.get_ticks_usec() - t3) / 600000.0, "all at 120 Hz" if all else "far cars at 30 Hz"])
	traffic.set_physics_process(true)
	print("bodies built live: %s" % load("res://ai/ai_util.gd").get("made_live"))
	quit()
func _worst(n: int) -> float:
	slow.clear()
	var worst := 0.0
	var last := Time.get_ticks_usec()
	for i in n:
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		worst = maxf(worst, ms)
		last = now
		if ms > 20.0:
			slow.append("%d:%.0f" % [i, ms])
	return worst
