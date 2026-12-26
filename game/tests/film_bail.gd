extends "res://tests/play_boss.gd"
## Three bails in the real game, from the game's own camera, and what each one measures.
##   SCRIPT=res://tests/film_bail.gd tools/film.sh out.mp4 brute,land,rail 0
##   headless: SCENES=brute,land,rail godot --headless --fixed-fps 120 --path game --script res://tests/film_bail.gd
## PRESS=1 hammers ollie all through the fall: the least time the player can be without control.

const X := -129.5
const BONES := ["hips", "chest", "head", "hand.L", "hand.R", "shin.L", "shin.R", "foot.L", "foot.R"]

var _film_from := -1
var got := {} ## what each case measured


func _run() -> void:
	if not await boot():
		quit(1)
		return
	current_scene = main
	var combat: Node = main.get("combat")
	combat.set("police_enabled", false)
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	var hud: CanvasLayer = main.get("hud") as CanvasLayer
	var names := OS.get_environment("SCENES").split(",", false)
	if names.is_empty():
		names = PackedStringArray(["brute", "land", "rail"])
	for n in names:
		crowd.call("clear", "")
		g.set("hp", g.get("max_hp"))
		if hud:
			hud.visible = false
		await _case(n)
	print("FILM done")
	quit()


func _ride(speed: float) -> void:
	var v: Vector3 = s.get("heading")
	s.velocity = v * speed


func _case(which: String) -> void:
	var yard: Vector3 = city.get("marks")["yard"]
	var man: Node3D
	match which:
		"brute":
			put(yard + Vector3(0, 0.2, 8.0), Vector3.FORWARD)
		"land", "rail":
			put(Vector3(X, -4.9, 1.0) if which == "land" else Vector3(-117.8, -4.9, 36.0), Vector3.BACK)
	await wait(1.0)
	if _film_from < 0:
		_film_from = Engine.get_process_frames()
		print("FILM cut=%.3f" % (_film_from / 60.0))
	var began := _film_time()
	var limit := t + 8.0
	match which:
		"brute":
			man = crowd.call("spawn", "brawler", yard + Vector3(0.2, 0.2, 0.0), {"tag": "film", "guard": true, "variant": "brute"})
			man.set("guard_radius", 0.0)
			man.set("cool", 60.0)
			man.rotation.y = 0.0
			await wait(0.4)
			_ride(8.0)
			while pos().distance_to(man.global_position) > 1.9 and t < limit:
				await step({"fwd": 1.0})
			s.call("on_hit", 25.0, man.global_position)
		"land":
			_ride(11.0)
			await wait(0.5, {"fwd": 1.0})
			await wait(0.3, {"ollie": 1.0})
			await step()
			while st() != AIR and t < limit:
				await step()
			while st() == AIR and s.velocity.y > -3.0 and t < limit:
				await step()
			while st() == AIR and s.call("_cast", pos(), pos() + Vector3.DOWN * 0.12).is_empty() and t < limit:
				await step()
			s.call("force_bail", "yaw")
		"rail":
			_ride(9.0)
			while pos().z < 41.0 and t < limit:
				await step({"fwd": 1.0})
			await wait(0.22, {"ollie": 1.0})
			while st() != GRIND and t < limit:
				await step({"grind": 1.0})
			await wait(0.35, {"grind": 1.0})
			if st() != GRIND:
				print("BAIL rail: never got on the rail (state %d)" % st())
			var v: Vector3 = s.velocity
			s.velocity = v * 0.6 + v.normalized().cross(Vector3.UP) * 2.0
			s.call("force_bail", "balance")
	await _measure(which, began)
	await wait(0.8)
	print("FILM scene=%s start=%.2f end=%.2f" % [which, began, _film_time()])


func st() -> int:
	return int(s.get("state"))


func _film_time() -> float:
	return (Engine.get_process_frames() - _film_from) / 60.0


func _measure(which: String, began: float) -> void:
	var rider: Node3D = main.get("visual")
	var hero: Node3D = rider.get("hero")
	var board: Node3D = rider.get("board")
	var press := OS.has_environment("PRESS")
	var at := _film_time()
	print("FILM bail=%.2f %s" % [at, which])
	var i := 0
	var start := pos()
	var floor_at := start.y
	var down_at := -1.0 ## when something of him is first on the road
	var down_from := Vector3.ZERO
	var slid := 0.0
	var held := 0.0
	var longest := 0.0
	var longest_at := 0.0
	var mark: Array[Vector3] = []
	var far := 0.0
	var board_end := 0.0
	var flung := Vector3.ZERO
	var still_at := -1.0
	var first := ""
	var last := start
	while st() == 6 and i < 600:
		await step({"ollie": 1.0} if press and i % 12 < 3 else {})
		i += 1
		var secs := i / 120.0
		var here := pos()
		var p := {}
		for n: String in BONES:
			p[n] = hero.global_transform * (hero.call("bone_position", n) as Vector3)
		var hit: Dictionary = s.call("_cast", here + Vector3.UP * 0.6, here + Vector3.DOWN * 6.0)
		floor_at = (hit.position as Vector3).y if not hit.is_empty() else here.y
		var hips: Vector3 = p["hips"]
		if down_at < 0.0:
			for n: String in ["hand.L", "hand.R", "hips", "shin.L", "shin.R", "chest"]:
				if (p[n] as Vector3).y - floor_at < (0.22 if n == "hips" or n == "chest" else 0.12):
					down_at = secs
					down_from = hips
					first += n + " "
		else:
			slid = maxf(slid, Vector2(hips.x - down_from.x, hips.z - down_from.z).length())
		# the pose without where it is or which way the whole of it lies would hide a turn: hips out only
		var now: Array[Vector3] = []
		for n: String in BONES:
			now.append((p[n] as Vector3) - hips)
		var moved := 9.0
		if mark.size() == now.size():
			moved = 0.0
			for k in now.size():
				moved = maxf(moved, mark[k].distance_to(now[k]))
		if moved < 0.12:
			held += 1.0 / 120.0
			if held > longest:
				longest = held
				longest_at = secs
		else:
			held = 0.0
			mark = now
		var away := Vector2(board.global_position.x - hips.x, board.global_position.z - hips.z).length()
		if float(rider.get("_fall_up")) <= 0.0: # while it is loose: getting up he drags it back under him
			far = maxf(far, away)
			board_end = away
		if still_at < 0.0 and down_at >= 0.0 and here.distance_to(last) * 120.0 < 0.3:
			still_at = secs
		last = here
		if OS.has_environment("LOG") and i % 6 == 0:
			var faller: Object = rider.get("_faller")
			print("LOG %s %.2f v %.1f down %.2f up %.2f hips %.2f head %.2f hands %.2f %.2f knees %.2f %.2f board %.2f %.2f take %s" % [which, secs, Vector2(s.velocity.x, s.velocity.z).length(), rider.get("_fall_down"), rider.get("_fall_up"),
					hips.y - floor_at, p["head"].y - floor_at, p["hand.L"].y - floor_at, p["hand.R"].y - floor_at, p["shin.L"].y - floor_at, p["shin.R"].y - floor_at, away, board.global_position.y - floor_at, faller.get("take")])
	got = {"slide": Vector2(pos().x - start.x, pos().z - start.z).length(), "held": longest, "board": board_end, "secs": i / 120.0, "speed": Vector2(s.velocity.x, s.velocity.z).length(), "fall": rider.get("_fall")}
	print("BAIL %s: %s %s, control after %.2f s%s; first down %.2f s (%s), slide %.2f m (skater %.2f m in all), longest held pose %.2f s (at %.2f), board %.2f m away at most, %.2f at the end, stopped at %.2f s; film %.2f" % [
			which, rider.get("_fall"), str(rider.get("_faller").get("take")), i / 120.0, " (pressing)" if press else "", down_at, first.strip_edges(), slid,
			Vector2(pos().x - start.x, pos().z - start.z).length(), longest, longest_at, far, board_end, still_at, at])
