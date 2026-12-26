extends "res://tests/film_bail.gd"
## A bail reads as a fall and costs the player nothing extra: the three of tests/film_bail.gd, in the real game.

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


func _run() -> void:
	if not await boot():
		quit(1)
		return
	current_scene = main
	(main.get("combat") as Node).set("police_enabled", false)
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	for n: String in ["brute", "land", "rail"]:
		crowd.call("clear", "")
		g.set("hp", g.get("max_hp"))
		got = {}
		await _case(n)
		check(not got.is_empty(), "%s: never measured" % n)
		if got.is_empty():
			continue
		check(got.slide < 4.0, "%s: the body travels %.1f m" % [n, got.slide])
		check(got.held < 0.25, "%s: one pose held for %.2f s" % [n, got.held])
		check(got.board < 2.0, "%s: the board ends %.1f m from him" % [n, got.board])
		check(got.secs < 1.6, "%s: without control for %.2f s" % [n, got.secs])
		if n == "land":
			# 11 m/s into a bail used to hand back 1.6 m/s after the full fall; the brake on the body must not take that
			check(got.speed > 1.9, "%s: gets up at %.1f m/s" % [n, got.speed])
	# pressed through, he gets up sooner and keeps the speed he would have had
	OS.set_environment("PRESS", "1")
	await _case("land")
	check(got.secs < 0.7, "pressing: up after %.2f s" % got.secs)
	check(got.speed > 3.0, "pressing: gets up at %.1f m/s, the speed is gone with the body's" % got.speed)
	print("RESULT: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(1 if fails > 0 else 0)
