extends "res://tests/play_boss.gd"
## The crowd has weight: front rows lean on their rail, nobody near is drawn cheaply, a walker sets off and does not jump
## to full speed, and nobody turns to the skater in the same instant as he sees him.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	failures += int(not ok)


func _run() -> void:
	if not await boot():
		quit(1)
		return
	crowd.set("ambient_gangs", false)
	var aud: Node3D = crowd.get("audience")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(-17.5, 4.6, -53.0), Vector3(-23.3, 4.4, -56.8))
	cam.current = true
	put(Vector3(-8, 0.3, -53), Vector3.LEFT)
	var t0 := t
	while (aud.get("spot") != 0 or (aud.get("fans") as Array).size() < aud.get("wanted")) and t - t0 < 15.0:
		await wait(0.2)
	await wait(5.0)
	var rails := 0
	var leaning := 0
	var cheap := 0
	for f: Node3D in aud.get("fans"):
		rails += int(f.get("leans") == true)
		var a: Variant = f.get("_alive")
		leaning += int(a != null and float((a as Object).get("_lean")) > 0.9)
		cheap += int(f.global_position.distance_to(cam.global_position) < 20.0 and f.get("vis").get("cheap"))
	check(rails >= 2, "%d have a place at a rail" % rails)
	check(leaning >= 2, "%d have their elbows on it" % leaning)
	check(cheap == 0, "%d within 20 m are drawn cheaply" % cheap)
	var walker: Node3D = null
	for a: Node3D in crowd.get("actors"):
		if a.get("walk") != null and not a.get("loiter") and a.get("mode") == 0:
			walker = a
	cam.look_at_from_position(walker.global_position + Vector3(6, 2, 0), walker.global_position)
	put(walker.global_position + Vector3(12, 0.3, 0), Vector3.LEFT)
	await wait(1.0)
	walker.set("_go", 0.0)
	await physics_frame
	await physics_frame
	var first: float = walker.get("_go")
	check(first < 0.2, "a walker sets off from a stand (%.2f m/s after two ticks)" % first)
	check(float(walker.get("_quick")) >= 0.1, "he takes a moment to turn his head")
	quit(1 if failures else 0)

