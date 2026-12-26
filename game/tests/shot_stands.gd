extends "res://tests/play_boss.gd"
## The crowd's stands (ai/stand.gd): a look at each from close by with its people, then the skater rides at its legs and
## under its deck, and must come away again. Pictures go to OUTDIR when windowed.
## godot --headless --fixed-fps 120 --path . --script res://tests/shot_stands.gd     exit 0: he never stuck


func _run() -> void:
	if not await boot():
		quit(1); return
	var aud: Node3D = crowd.get("audience")
	var made: Dictionary = aud.get_script().get_script_constant_map()
	var out := OS.get_environment("OUTDIR")
	var bad := 0
	crowd.set("ambient_gangs", false)
	var k := 0
	for st: Array in made["CREW"]:
		var base := Vector3(st[0], st[1], st[2])
		var front := Basis(Vector3.UP, st[3]) * Vector3.BACK
		var along := Basis(Vector3.UP, st[3]) * Vector3.RIGHT
		var leg := along * (float(st[5]) * 0.5 - 0.1)
		# at a leg from the front, along the legs from the end, and straight under the deck
		for way: Array in [["front", front, 7.0, leg + front * 1.15], ["end", along, 6.0, leg - front * 1.15], ["under", front, 7.0, Vector3.ZERO]]:
			var aim: Vector3 = base + (way[3] as Vector3)
			var from: Vector3 = aim + (way[1] as Vector3) * float(way[2])
			from.y = base.y + 0.2
			put(from, -(way[1] as Vector3))
			await wait(1.0)
			if way[0] == "front" and out != "" and DisplayServer.get_name() != "headless":
				var cam := Camera3D.new(); root.add_child(cam); cam.fov = 62
				cam.look_at_from_position(base + front * 8.5 + along * 2.0 + Vector3.UP * (float(st[4]) + 0.9), base + Vector3.UP * (float(st[4]) + 1.0))
				cam.current = true
				g.combo_banked.emit(9000, "x")
				await wait(1.6)
				root.get_texture().get_image().save_jpg("%s/stand_%d.jpg" % [out, k], 0.92)
				cam.queue_free()
				put(from, -(way[1] as Vector3))
				await wait(0.5)
			s.set("velocity", -(way[1] as Vector3) * 9.0)
			await wait(1.0)
			var hit: Vector3 = s.global_position
			# then he gets away from it, the way he came
			for turn in 2:
				put_heading(way[1])
				s.set("velocity", (way[1] as Vector3) * 5.0)
				await wait(1.0)
			var got: float = Vector2(s.global_position.x - hit.x, s.global_position.z - hit.z).length()
			var ok := got > 2.0
			bad += int(not ok)
			print("%s  stand %d from the %s: at %s after 1 s, %.1f m on 2 s later" % ["ok  " if ok else "FAIL", k, way[0], str(hit.snappedf(0.1)), got])
		k += 1
	print("%d failures" % bad)
	quit(1 if bad else 0)


func put_heading(dir: Vector3) -> void:
	s.set("heading", dir)
