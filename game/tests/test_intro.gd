extends SceneTree
## The opening cinematic: plays to its end, can be left at any moment, and leaves the game as it found it.
##   godot --headless --fixed-fps 120 --path . --script res://tests/test_intro.gd

const TOUCHED: PackedStringArray = ["state", "money", "heat", "hp", "max_hp", "special", "best_combo", "total_score", "missions_done", "upgrades", "turf", "collectibles", "settings"]
const LOOPS: PackedStringArray = ["wind", "siren", "throne_loop", "roll_wood", "grind", "grind_neon"]

var checks := 0
var bad := 0
var main: Node
var g: Node
var ends := 0


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	OS.set_environment("NG_REHEARSE", "0")
	_run.call_deferred()


func ok(what: String, good: bool) -> void:
	checks += 1
	if not good:
		bad += 1
		print("FAIL ", what)


func _run() -> void:
	await process_frame
	seed(2089)
	g = root.get_node("G")
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	while not main.get("ready_to_play"):
		await process_frame
	await _wait(0.5)
	main.call("_to_title") # what the title itself makes and changes is not ours to answer for
	await _wait(4.0)
	(main.get("menus") as Node).call("close_all")
	await _wait(0.5)
	_script_facts()
	await _whole()
	await _skips()
	await _keys()
	await _paused()
	await _torn()
	await _alone()
	print("test_intro: %d checks, %d failed" % [checks, bad])
	quit(1 if bad else 0)


## Nodes by who owns them. The crowd and the traffic come and go by themselves, and Sfx keeps every loop it has
## ever been asked for.
func _count() -> Dictionary:
	var out := {}
	for n: Node in main.get_children() + root.get_children():
		if n != main and not str(n.name) in ["Crowd", "Traffic", "Sfx"]:
			out[str(n.name)] = n.find_children("*", "", true, false).size() + 1
	return out


func _more(before: Dictionary) -> String:
	var now := _count()
	var out := ""
	for key: String in now:
		if int(now[key]) > int(before.get(key, 0)) + 2:
			out += "%s %d -> %d  " % [key, before.get(key, 0), now[key]]
	return out


## Game seconds, whatever --fixed-fps says: the runner uses 120.
func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()


func _begin() -> Node:
	(main.get("menus") as Node).call("close_all")
	var intro: Node = (load("res://intro/intro.gd") as GDScript).new()
	main.add_child(intro)
	ends = 0
	intro.connect("finished", func() -> void:
		ends += 1)
	intro.call("play")
	return intro


func _facts() -> String:
	var out := {}
	for key in TOUCHED:
		out[key] = g.get(key)
	out["seen"] = [(main.get("hud") as CanvasLayer).visible, (main.get("crowd") as Node3D).visible, (main.get("visual") as Node3D).visible]
	out["speed"] = Engine.time_scale
	out["paused"] = paused
	return var_to_str(out)


## Numbers the script, the score and the picture agree on.
func _script_facts() -> void:
	var I: Dictionary = (load("res://intro/intro.gd") as GDScript).get_script_constant_map()
	var length: float = I.LENGTH
	ok("35 to 60 seconds", length >= 35.0 and length <= 60.0)
	var last := -1.0
	for s: Array in I.SHOTS:
		var beats: float = float(s[0]) / float(I.BEAT)
		ok("shot %s is on the half beat" % s[1], absf(beats * 2.0 - roundf(beats * 2.0)) < 0.001)
		ok("shot %s comes after the one before" % s[1], float(s[0]) > last)
		last = s[0]
	var free := 0.0
	for l: Array in I.LINES:
		ok("line %s waits for the one before" % l[1], float(l[0]) >= free)
		var long: float = l[4]
		var path := "res://assets/vo/%s.mp3" % l[1]
		if ResourceLoader.exists(path):
			var real := (load(path) as AudioStream).get_length()
			ok("recording %s fits (%.2f of %.2f s)" % [l[1], real, long], real <= long + 0.15)
			long = real
		free = float(l[0]) + long
	ok("the last line ends before the film does", free <= length)


func _whole() -> void:
	var before := _facts()
	var nodes := _count()
	var intro := _begin()
	var seen := {}
	var gone := 0.0
	var looked := false
	var lit := false
	while is_instance_valid(intro) and intro.get("playing") and gone < 70.0:
		lit = lit or bool((intro.get("titles") as Node).call("lit"))
		seen[intro.get("shot")] = true
		if gone > 10.0 and not looked:
			looked = true
			ok("the HUD is away during the film", not (main.get("hud") as CanvasLayer).visible)
			ok("its own camera has the picture", root.get_viewport().get_camera_3d() == intro.get("cam"))
		await process_frame
		gone += root.get_process_delta_time()
	ok("it ends by itself (%.1f s)" % gone, ends == 1)
	ok("the wordmark is lit before the title screen takes over", lit)
	ok("it takes 48 seconds", absf(gone - 48.0) < 0.6)
	ok("every shot was shown", seen.size() == ((load("res://intro/intro.gd") as GDScript).get_script_constant_map().SHOTS as Array).size())
	ok("the game's camera has the picture back", root.get_viewport().get_camera_3d() == g.get("camera"))
	main.call("_to_title")
	await _wait(0.2)
	ok("the title is up", (main.get("menus") as Node).get("page") == "title_press")
	ok("no job markers float in front of him on the title", not (main.get("missions") as Node3D).visible)
	ok("the game is as it was: %s, was %s" % [_facts(), before], _facts() == before)
	await _wait(4.0)
	(main.get("menus") as Node).call("close_all")
	await _wait(0.5)
	ok("the markers are back when the title goes", (main.get("missions") as Node3D).visible)
	ok("no nodes left behind: " + _more(nodes), _more(nodes) == "")


func _skips() -> void:
	(main.get("hud") as CanvasLayer).visible = true
	(main.get("crowd") as Node3D).visible = true
	await _wait(0.5)
	var before := _facts()
	var nodes := _count()
	for at: float in [0.0, 0.4, 4.7, 8.0, 12.0, 15.0, 18.0, 20.5, 22.0, 26.0, 30.5, 32.5, 35.0, 38.0, 40.2, 42.5, 44.1, 46.9, 47.95]:
		var intro := _begin()
		if at > 0.0:
			intro.call("seek", at)
		for i in 3:
			await process_frame
		if is_instance_valid(intro) and intro.get("playing"):
			intro.call("skip")
			intro.call("skip")
		ok("skipped at %.1f: finished once" % at, ends == 1)
		ok("skipped at %.1f: camera back" % at, root.get_viewport().get_camera_3d() == g.get("camera"))
		ok("skipped at %.1f: the game is as it was" % at, _facts() == before)
		await _wait(0.6)
		ok("skipped at %.1f: gone" % at, not is_instance_valid(intro) and main.get_node_or_null("IntroLast") == null)
		(main.get("menus") as Node).call("close_all")
	await _wait(3.5)
	ok("no nodes pile up over 19 skips: " + _more(nodes), _more(nodes) == "")


func _press(e: InputEvent) -> void:
	e.set("pressed", true)
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame
	var up := e.duplicate() as InputEvent
	up.set("pressed", false)
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await process_frame


func _keys() -> void:
	for row: Array in [["Escape", KEY_ESCAPE, 1], ["Space", KEY_SPACE, 1], ["K", KEY_K, 2]]:
		var intro := _begin()
		await _wait(0.3)
		for n in int(row[2]):
			ok("%s: still playing before press %d" % [row[0], n + 1], is_instance_valid(intro) and intro.get("playing") == true)
			if n == 1:
				ok("the hint is shown after the first press", float(intro.get("_hint_t")) > 0.0)
			var e := InputEventKey.new()
			e.keycode = row[1]
			e.physical_keycode = row[1]
			await _press(e)
		ok("%s ends it" % row[0], ends == 1)
		ok("%s did not reach the menus" % row[0], (main.get("menus") as Node).get("page") == "")
	for row: Array in [["pad A", JOY_BUTTON_A, 1], ["pad X", JOY_BUTTON_X, 2]]:
		_begin()
		await _wait(0.3)
		for n in int(row[2]):
			var e := InputEventJoypadButton.new()
			e.button_index = row[1]
			await _press(e)
		ok("%s ends it" % row[0], ends == 1)
	var film := _begin()
	await _wait(0.3)
	for n in 2:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		await _press(e)
	ok("two clicks end it", ends == 1)
	film = _begin()
	await _wait(0.3)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(200, 50)
	Input.parse_input_event(move)
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 0.9
	Input.parse_input_event(stick)
	await _wait(0.2)
	ok("a nudged mouse or stick does nothing", ends == 0 and float(film.get("_hint_t")) == 0.0)
	var one := InputEventKey.new()
	one.keycode = KEY_K
	await _press(one)
	await _wait(3.2)
	await _press(one.duplicate())
	ok("after the hint is gone one press only asks again", ends == 0)
	film.call("skip")
	await _wait(0.3)


func _paused() -> void:
	var intro := _begin()
	intro.call("seek", 12.0)
	await _wait(0.5)
	paused = true
	await process_frame
	var at: float = intro.get("time")
	await _wait(1.0)
	ok("a pause holds the clock", is_equal_approx(float(intro.get("time")), at))
	paused = false
	await _wait(0.5)
	ok("and it goes on from there", float(intro.get("time")) > at + 0.3 and float(intro.get("time")) < at + 0.8)
	intro.call("skip")
	await _wait(0.3)


## The scene is torn down in the middle.
func _torn() -> void:
	var before := _facts()
	var intro := _begin()
	intro.call("seek", 31.0)
	await _wait(0.2)
	intro.free()
	await process_frame
	ok("freed in the middle: the game is as it was", _facts() == before)
	var look: Node = main.get("look")
	if look.has_method("in_cine"):
		ok("freed in the middle: the light is the game's again", not look.call("in_cine"))
	var sfx := root.get_node("Sfx")
	var on := PackedStringArray()
	for id in LOOPS:
		var l: Dictionary = (sfx.get("_loops") as Dictionary).get(id, {})
		if float(l.get("target", 0.0)) > 0.0:
			on.append(id)
	ok("freed in the middle: no loop goes on (%s)" % ", ".join(on), on.is_empty())


## Without captured clips or a recording it still plays: the public build has neither the licensed clips nor, today, the score.
func _alone() -> void:
	var R: GDScript = load("res://player/rider_visual.gd")
	var was: Variant = R.get("skate_dir")
	R.set("skate_dir", "")
	var intro := _begin()
	for at: float in [22.0, 26.0, 30.0, 34.0, 35.0, 36.0, 37.0, 38.0, 39.5, 45.0]:
		intro.call("seek", at)
		await _wait(0.3)
		ok("plays without the skate clips at %.0f" % at, intro.get("playing") == true)
	intro.call("skip")
	R.set("skate_dir", was)
	await _wait(0.3)
