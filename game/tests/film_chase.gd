extends "res://tests/play_boss.gd"
## Body language as the player gets it: the game's own chase camera, no close-up, no HUD.
##   SCRIPT=res://tests/film_chase.gd PASS="ONLY=manual,carve" m5film.sh <tree> out.mp4 x 60     (RES=640x360)
## Prints "FILM at=<name>:<frame>" at the moments worth a still; tests/film_chase_sheet.py cuts them out, old above new.
## Env: ONLY = manual,nose,wall,carve,pump,land,revert,push,grind,roll,stand   PUBLIC=1 = without the captured clips

var _only: PackedStringArray


func _run() -> void:
	_only = OS.get_environment("ONLY").split(",", false)
	if OS.get_environment("PUBLIC") == "1":
		RiderVisual.skate_dir = "res://none/"
	if not await boot():
		quit(1)
		return
	current_scene = main # look/rider_fx.gd finds the rider through it, as in the game
	crowd.set("ambient_gangs", false)
	crowd.set("auto_populate", false)
	crowd.call("clear", "")
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	print("FILM cut=0")
	var all := {"manual": _roll.bind(false), "nose": _roll.bind(true), "wall": _wallride, "carve": _carve,
		"pump": _pump, "land": _land, "revert": _revert, "push": _push,
		"grind": _grind, "roll": _plain, "stand": _stand}
	for title: String in all:
		if not _only.is_empty() and not title in _only:
			continue
		g.call("add_heat", -5.0)
		g.set("hp", g.get("max_hp"))
		await (all[title] as Callable).call()
		await wait(0.4)
	quit()


func _st() -> int:
	return s.get("state")


func _mark(name: String) -> void:
	print("FILM at=%s:%d st %d" % [name, Engine.get_frames_drawn(), _st()])


## Open flat ground with nothing between him and the lens.
func _start(speed: float, facing: Vector3 = Vector3.FORWARD) -> void:
	put(center + Vector3(0, 0.2, 9), facing)
	s.set("velocity", facing * speed)
	for n in 90:
		await step({})


func _roll(nose: bool) -> void:
	var name := "nose" if nose else "manual"
	await _start(6.0)
	for n in 190:
		var v := {"manual": 1.0}
		if nose and n < 8:
			v["fwd"] = 1.0
		if _st() == 3:
			balance(v)
			if n >= 100: # the meter a long way over, as a shaky one gets
				s.set("balance", 0.75 * sin((n - 100) * 0.055))
		await step(v)
		if n == 70:
			_mark(name)
		if n == 128:
			_mark(name + "_shaky")
		if n == 150:
			_mark(name + "_shaky2")


func _wallride() -> void:
	var dir := Vector3(1, 0, -0.42).normalized()
	put(Vector3(95.5, 0.2, 88.4), dir)
	s.set("velocity", dir * 9.0)
	var start := t
	var on := 0
	for n in 420:
		var v := {"fwd": 1.0}
		if t - start < 0.12:
			v["ollie"] = 1.0
		if _st() == 1 or _st() == 4:
			v["grind"] = 1.0
		await step(v)
		if _st() == 4:
			on += 1
			if on == 36:
				_mark("wall")
		elif on > 0:
			break


func _carve() -> void:
	for side: String in ["left", "right"]:
		await _start(9.0)
		for n in 120:
			await step({side: 1.0})
			if n == 40:
				_mark("carve_" + side)
			if n == 75:
				_mark("carve_%s_hard" % side)


## The hall's two quarter pipes: in deep, out long.
func _pump() -> void:
	var y := (city.get("marks").get("hq", Vector3.ZERO) as Vector3).y
	put(Vector3(-13, y + 0.2, 97.0), Vector3(0, 0, -1))
	s.set("velocity", Vector3(0, 0, -8.5))
	var was := 0.0
	var went_in := false
	var went_out := 0
	for n in 600:
		await step({})
		var up: Vector3 = s.get("up_normal")
		var vy: float = (s.get("velocity") as Vector3).y
		if _st() == 0 and up.y < 0.97 and vy > 0.5 and not went_in:
			went_in = true
			_mark("pump_in")
		if went_in and _st() == 0 and up.y < 0.8 and vy > 0.2 and went_out == 0:
			went_out = 1
			_mark("pump_up")
		if went_in and vy < -1.0 and up.y > 0.8 and up.y < 0.99:
			_mark("pump_out")
			break
		was = vy
	for n in 60:
		await step({})


func _land() -> void:
	for how: Array in [["land_small", 4.0], ["land_mid", 8.6], ["land_heavy", 12.0]]:
		await _start(7.0)
		s.call("launch", Vector3(0, how[1], -7.0))
		var down := -1
		for n in 600:
			await step({})
			if down < 0 and n > 10 and _st() == 0:
				down = 0
			if down >= 0:
				if down == 24:
					_mark(str(how[0]))
				if down == 44:
					_mark(str(how[0]) + "_b")
				if down == 84:
					_mark(str(how[0]) + "_c")
				down += 1
				if down > 140:
					break


func _revert() -> void:
	var y := (city.get("marks").get("hq", Vector3.ZERO) as Vector3).y
	put(Vector3(-13, y + 0.2, 94.0), Vector3(0, 0, -1))
	s.set("velocity", Vector3(0, 0, -10.0))
	var flew := false
	var down := -1
	for n in 700:
		var v := {"fwd": 1.0} if not flew else {}
		if flew and down < 0 and _st() == 0:
			down = 0
		if down >= 0 and down < 4:
			v["manual"] = 1.0
		await step(v)
		if _st() == 1 and s.get("vert") == true:
			flew = true
		if down >= 0:
			if down == 24:
				_mark("revert")
			if down == 30:
				_mark("revert_b")
			down += 1
			if down > 100:
				break
	print("FILM revert flew %s down %d" % [flew, down])


## Left alone on purpose: here to show that it still looks as it did.
func _push() -> void:
	await _start(2.0)
	for n in 150:
		await step({"fwd": 1.0})
		if n == 60 or n == 90:
			_mark("push_%d" % n)


## The longest low straight rail, ridden as a player would.
func _grind() -> void:
	var best: RefCounted = null
	var score := 0.0
	for r: RefCounted in city.get("rails"):
		var a: Vector3 = r.call("sample", 0.0)
		var b: Vector3 = r.call("sample", r.get("length"))
		if r.get("closed") or a.y > 2.5 or a.y < 0.3 or absf(a.y - b.y) > 0.3 or String(r.get("kind")) != "rail" or absf(a.x) > 46.0 or absf(a.z) > 46.0:
			continue
		if a.distance_to(b) > score and a.distance_to(b) >= float(r.get("length")) * 0.98:
			score = a.distance_to(b)
			best = r
	var from: Vector3 = best.call("sample", 0.0)
	var along: Vector3 = best.call("tangent", 0.5)
	put(from + along * 0.3 + Vector3.UP * 0.6, along)
	s.set("velocity", along * 5.0)
	s.call("launch", along * 5.0 + Vector3.UP)
	var held := 0
	for n in 400:
		var v := {}
		if _st() == 2:
			held += 1
			balance(v)
		elif held == 0:
			v = {"grind": 1.0}
		else:
			break
		await step(v)
		if held == 30 or held == 70 or held == 110:
			_mark("grind_%d" % held)


func _plain() -> void:
	await _start(7.0)
	for n in 100:
		await step({})
		if n == 40:
			_mark("roll")
	for n in 80:
		await step({"ollie": 1.0})
		if n == 60:
			_mark("crouch")


func _stand() -> void:
	await _start(0.0)
	for n in 160:
		await step({})
		if n == 120:
			_mark("stand")
