extends SceneTree
## Nobody on the pavement walks through anybody: twenty walkers and the knots of people by the stalls, one minute,
## the skater riding past them. godot --headless --fixed-fps 60 --path . --script res://tests/test_ai_peds.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 5)
	var g := root.get_node("G")
	g.save_enabled = false
	g.state = "play"
	var stub: GDScript = load("res://tests/ai_stub.gd")
	var city: Node3D = stub.StubCity.new()
	root.add_child(city)
	g.city = city
	var player: Node3D = stub.StubPlayer.new()
	root.add_child(player)
	g.player = player
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.ambient_gangs = false
	root.add_child(crowd)
	var t := 0.0
	var inside: Dictionary = {} # pair -> seconds inside each other
	var worst := 9.0
	var looked := 0.0
	while t < 60.0:
		await process_frame
		var dt := 1.0 / 60.0
		t += dt
		# along the road beside them, at the pace of somebody watching
		var a := t * 0.05
		player.global_position = Vector3(56.0, 0, 40.0 - fmod(t * 2.0, 80.0))
		player.velocity = Vector3(0, 0, -2.0)
		cam.look_at_from_position(player.global_position + Vector3(6.0, 3.0, 9.0), player.global_position + Vector3(-5.0, 0.5, -8.0))
		if t < 6.0:
			continue
		var peds: Array = crowd.actors.filter(func(p: Node3D) -> bool: return p.kind.begins_with("ped") and not p.far)
		for i in peds.size():
			looked += dt
			for j in range(i + 1, peds.size()):
				var gap: Vector3 = peds[i].global_position - peds[j].global_position
				gap.y = 0.0
				var d := gap.length()
				if d < 0.45:
					var key := "%d:%d" % [peds[i].get_instance_id(), peds[j].get_instance_id()]
					inside[key] = float(inside.get(key, 0.0)) + dt
					if not inside.has(key + "said"):
						inside[key + "said"] = 0.0
						print("  %.1f s: %s and %s, modes %d %d, waiting %s %s, %.2f m apart at %s" % [t, peds[i].model, peds[j].model, peds[i].mode, peds[j].mode, peds[i].loiter, peds[j].loiter, d, peds[i].global_position.snappedf(0.1)])
					worst = minf(worst, d)
	var total := 0.0
	for k: String in inside:
		total += inside[k]
	var ok := total < 0.3 and looked > 200.0
	print("%s  %d pairs inside each other for %.2f s in %.0f person-seconds, closest %.2f m" % ["ok  " if ok else "FAIL", inside.size() / 2, total, looked, worst])
	quit(0 if ok else 1)
