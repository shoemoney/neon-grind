extends "res://tests/play_boss.gd"
## Voss on his throne from close by: <out>/voss_1.png ... lounging, gesturing, leaning in.


func _run() -> void:
	if not await boot():
		quit(1)
		return
	var out := OS.get_environment("SHOT").get_base_dir()
	put(center + Vector3(0, 0.2, 12))
	spawn_boss()
	await play_for(2.5)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 40.0
	for i in 6:
		await play_for(0.55)
		var b := boss.global_transform
		var side := 0.75 if i % 2 == 0 else -0.6
		cam.look_at_from_position(b.origin + b.basis * Vector3(side * 5.0, 2.6, -7.0), b.origin + Vector3.UP * 1.9)
		cam.current = true
		await process_frame
		await save("%s/voss_%d.png" % [out, i + 1])
	quit()
