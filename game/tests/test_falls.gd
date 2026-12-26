extends "res://tests/film_bail.gd"
## A bail reads as a fall and costs the player nothing extra: the three of tests/film_bail.gd, in the real game.

const Fall := preload("res://player/fall.gd")
## Every captured take and every plan without one: [plan, which take of those that fit it, speed, rising, why]
const CLIPS_OF: Array = [["dive", 0, 5.4, 0.0, "balance"], ["dive", 1, 9.0, 0.0, "yaw"], ["roll", 0, 9.0, 0.0, "yaw"], ["hip", 0, 5.4, 0.0, "balance"],
	["hip", 1, 8.0, 0.0, "balance"], ["seat", 0, 4.0, 0.0, "manual"], ["seat", 1, 2.5, 0.0, "wall"], ["knees", 0, 3.0, 0.0, "flip"],
	["blown", 0, 6.0, 0.0, "hit"], ["hurled", 0, 7.0, 0.0, "hit"], ["tossed", 0, 8.0, 5.0, "car"]]
## hips to head and hips to toes: nothing of this may be inside a pole
const BODY: Array = [["hips", "spine"], ["spine", "chest"], ["chest", "neck"], ["neck", "head"], ["hips", "thigh.L"], ["thigh.L", "shin.L"], ["shin.L", "foot.L"],
	["hips", "thigh.R"], ["thigh.R", "shin.R"], ["shin.R", "foot.R"],
	["chest", "upper_arm.L"], ["chest", "upper_arm.R"]]
const POLE := 0.07 ## the Plaza's posts
const INSIDE := 0.04 ## metres of leg beyond the middle of its bone that must still be clear of the steel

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
	await _poles()
	if OS.has_environment("ONLY_POLES"):
		print("RESULT: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
		quit(1 if fails > 0 else 0)
		return
	# pressed through, he gets up sooner and keeps the speed he would have had
	OS.set_environment("PRESS", "1")
	await _case("land")
	check(got.secs < 0.7, "pressing: up after %.2f s" % got.secs)
	check(got.speed > 3.0, "pressing: gets up at %.1f m/s, the speed is gone with the body's" % got.speed)
	print("RESULT: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(1 if fails > 0 else 0)


## A pole that stops nobody, at twenty-four headings, three offsets and three distances, under every fall there is.
func _poles() -> void:
	var yard: Vector3 = city.get("marks")["yard"]
	var foot := yard + Vector3(0, 0, 8.0)
	var posts: Array = city.get("posts")
	posts.append(Vector4(foot.x, foot.y, foot.z, POLE))
	var rider: Node3D = main.get("visual")
	var hero: Node3D = rider.get("hero")
	crowd.call("clear", "")
	var every := int(OS.get_environment("EVERY_ANGLE")) if OS.has_environment("EVERY_ANGLE") else 1
	var total := 0
	var bad := 0
	var rested_in := 0
	for c in CLIPS_OF.size():
		if OS.has_environment("ONLY_CLIP") and int(OS.get_environment("ONLY_CLIP")) != c:
			continue
		var clip: Array = CLIPS_OF[c]
		var worst := 9.0
		var worst_at := ""
		var hits := 0
		for i in range(0, 24, every):
			var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * (i + 0.37) / 24.0)
			var off: float = [-0.25, 0.0, 0.25][i % 3]
			var far: float = [0.8, 1.5, 2.4][(i / 3 + c) % 3]
			var from := foot - dir * far + dir.cross(Vector3.UP) * off + Vector3.UP * 0.05
			g.set("hp", g.get("max_hp"))
			put(from, dir)
			await wait(0.25)
			s.call("teleport", from, dir)
			await step()
			rider.set_meta("force", clip[0])
			Fall._turns[clip[0]] = clip[1]
			s.velocity = dir * float(clip[2]) + Vector3.UP * float(clip[3])
			s.set("hit_from", from - dir * 2.0 if clip[4] in ["hit", "car"] else Vector3.ZERO)
			s.set("_invuln", 0.0)
			s.call("force_bail", clip[4])
			var n := 0
			var least := 9.0
			var last := 9.0
			while st() == 6 and n < 600:
				await step()
				n += 1
				last = _clear(hero, foot)
				if n > 18 and last < least: # the first of it is still the man who was riding
					least = last
					if least < worst:
						worst = least
						worst_at = "heading %d, offset %.2f, from %.1f m, %.2f s" % [i * 15, off, far, n / 120.0]
			total += 1
			if least < INSIDE:
				bad += 1
				hits += 1
			if last < INSIDE:
				rested_in += 1
			# roll off, so the next one begins on his feet
			await wait(0.1)
		print("POLE %s/%d: %d inside, nearest %.2f m (%s)" % [clip[0], clip[1], hits, worst, worst_at])
	rider.remove_meta("force")
	posts.pop_back()
	check(bad == 0, "a leg or the body goes into the pole in %d of %d falls" % [bad, total])
	check(rested_in == 0, "%d of %d falls end inside the pole" % [rested_in, total])


## Metres between the pole's steel and the nearest middle of a leg or trunk bone, seen from above; below 0 it is inside.
func _clear(hero: Node3D, foot: Vector3) -> float:
	var least := 9.0
	var post := Vector2(foot.x, foot.z)
	for seg: Array in BODY:
		var a: Vector3 = hero.global_transform * (hero.call("bone_position", seg[0]) as Vector3)
		var b: Vector3 = hero.global_transform * (hero.call("bone_position", seg[1]) as Vector3)
		var near := Geometry2D.get_closest_point_to_segment(post, Vector2(a.x, a.z), Vector2(b.x, b.z))
		least = minf(least, near.distance_to(post) - POLE)
	return least
