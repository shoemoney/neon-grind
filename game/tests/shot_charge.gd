extends "res://tests/play_boss.gd"
## One charge of the throne at a skater who stands, and one ride under it, the same for any build.
## SCRIPT=res://tests/shot_charge.gd m5film.sh <tree> out.mp4 x x   (the log gives the film seconds)


func _run() -> void:
	OS.unset_environment("SECS")
	seed(2089)
	if not await boot():
		quit(1)
		return
	current_scene = main
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	for i in 600:
		await process_frame
	var from := Engine.get_process_frames()
	print("FILM cut=%.3f" % (from / 60.0))
	# one charge: ten pictures over two seconds, from a quarter second before he runs
	g.set("hp", g.get("max_hp"))
	put(center + Vector3(0.5, 0.2, 5), Vector3.FORWARD)
	for i in 90:
		await process_frame
	boss.set("_ram", 0)
	boss.call("_start_ram", pos())
	while int(boss.get("_ram")) == 1:
		await process_frame
	await _strip("charge", from, {})
	# and one pass overhead: he rides at the chariot and under it
	for i in 120:
		await process_frame
	var at := boss.global_position
	var out := Vector3(at.x - center.x, 0, at.z - center.z).normalized()
	var start := Vector3(at.x, center.y + 0.2, at.z) - out * 7.0
	put(start, out)
	s.set("velocity", out * 8.0)
	for i in 6:
		await process_frame
	await _strip("over", from, {"fwd": 1.0})
	quit()


## Ten pictures, a fifth of a second apart.
func _strip(name: String, from: int, input: Dictionary) -> void:
	for k in 10:
		print("BOT STILL %s %.2f" % [name, (Engine.get_process_frames() - from) / 60.0])
		for i in 12:
			g.set("hp", g.get("max_hp"))
			if not input.is_empty():
				s.set("virtual_input", input)
			await process_frame
