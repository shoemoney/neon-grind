extends "res://tests/play_boss.gd"
func _run() -> void:
	if not await boot():
		quit(1)
		return
	var out := OS.get_environment("SHOT").get_base_dir()
	var yard: Vector3 = city.get("marks")["yard"]
	var combat: Node = main.get("combat")
	var n := 0
	for who: Array in [["brute"], ["brawler"], ["brute", "brawler", "gunner"], ["brute"]]:
		crowd.call("clear", "")
		await wait(1.0)
		put(yard + Vector3(0, 0.2, 5), Vector3.FORWARD)
		combat.set("_finish_ms", load("res://ai/ai_util.gd").call("now_ms"))
		await wait(1.6)
		var crew: Array = []
		for i in who.size():
			var f: Node3D = crowd.call("spawn", who[i], yard + Vector3((i - (who.size() - 1) * 0.5) * 1.7 + (1.2 if n == 3 else 0.0), 0.2, 1.4), {"tag": "ko"})
			f.set("open_t", 5.0)
			f.rotation.y = PI
			crew.append(f)
		await wait(0.35)
		for f: Node3D in crew:
			f.call("take_hit", 300.0, Vector3(0.6 if n == 3 else 0.0, 5, -8), "bash")
		for k in 3:
			await wait(0.13)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/ko%d_%d.jpg" % [out, n, k], 0.9)
		n += 1
	quit()
