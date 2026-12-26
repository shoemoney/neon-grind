extends "res://tests/play_boss.gd"
## What a street brawl costs: twelve fighters (eight of the gang with a brute and a thrower among them, four of Nova) round a
## skater who stands, twenty seconds of it. Milliseconds a frame, middle and worst tenth.
##   godot --headless --fixed-fps 60 --path game --script res://tests/perf_brawl.gd     (the processor alone)
##   tools/shot.sh res://tests/perf_brawl.gd out.png                                     (with the card)


func _run() -> void:
	if not await boot():
		quit(1)
		return
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.set("scenes", false)
	crowd.call("clear", "")
	var yard: Vector3 = city.get("marks")["yard"]
	put(yard + Vector3(0, 0.2, 3.0), Vector3.FORWARD)
	await wait(1.0)
	for i in 12:
		var a := i * TAU / 12.0
		var at := pos() + Vector3(sin(a), 0.1, cos(a)) * (4.0 + (i % 3) * 1.5)
		if i % 3 == 2:
			crowd.call("spawn", "enforcer", at, {"tag": "police"})
		else:
			crowd.call("spawn", "thug", at, {"tag": "ambient", "variant": ["", "", "brute", "", "pistol", "", "", ""][i - i / 3]})
	for m: Node3D in crowd.get("actors"):
		if m.has_method("alert"):
			m.call("alert", false)
	var ms: Array[float] = []
	var last := 0
	for f in 1500:
		g.set("heat", 2.0)
		g.set("hp", g.get("max_hp"))
		s.set("virtual_input", {})
		await process_frame
		var now := Time.get_ticks_usec()
		if f > 300:
			ms.append((now - last) / 1000.0)
		last = now
	ms.sort()
	print("PERF brawl frame ms: middle %.2f, worst tenth %.2f, %d men standing" % [ms[ms.size() / 2], ms[ms.size() * 9 / 10], crowd.get("actors").filter(func(a: Node) -> bool: return a.get("alive") == true and a.has_method("winding")).size()])
	if OS.has_environment("SHOT"):
		root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
