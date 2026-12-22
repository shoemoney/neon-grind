extends SceneTree
## A first launch as a player sees it: loading, the film with the time of every frame, the title, and a fight at once.
##   NG_INTRO=1, empty shader caches (see shot_first.gd). SKIP_AT=<seconds> leaves the film there.
## Prints FILM lines; frames over 25 ms with the shot they fell in.

var last := 0
var slow: PackedStringArray = []
var worst := 0.0
var count := 0
var sum := 0.0


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	OS.set_environment("NG_INTRO", "1")
	_run.call_deferred()


func _say(line: String) -> void:
	print("FILM %6.2f  %s" % [Time.get_ticks_msec() / 1000.0, line])


func _reset() -> void:
	last = Time.get_ticks_usec()
	slow.clear()
	worst = 0.0
	count = 0
	sum = 0.0


func _frame(what: String) -> void:
	await process_frame
	var now := Time.get_ticks_usec()
	var ms := (now - last) / 1000.0
	last = now
	count += 1
	sum += ms
	worst = maxf(worst, ms)
	if ms > 25.0:
		slow.append("%.0f ms %s" % [ms, what])


func _report(what: String) -> void:
	_say("%s: %d frames, %.1f ms each, longest %.0f ms, %d over 25 ms: %s" % [what, count, sum / maxi(1, count), worst, slow.size(), ", ".join(slow).left(3000)])


func _run() -> void:
	await process_frame
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	while not main.get("ready_to_play"):
		await process_frame
	_say("the bar is gone")
	var skip := float(OS.get_environment("SKIP_AT")) if OS.has_environment("SKIP_AT") else 999.0
	while main.get_node_or_null(^"Intro") == null:
		await process_frame
	var film: Node = main.get_node(^"Intro")
	_reset()
	while is_instance_valid(film) and film.get("playing"):
		var row: Array = (film.get("SHOTS") as Array)[film.get("shot")]
		await _frame("%s %.1f" % [row[1], film.get("time") if is_instance_valid(film) else 0.0])
		if is_instance_valid(film) and float(film.get("time")) >= skip:
			film.call("skip")
	_report("film")
	while (main.get("menus") as Node).get("page") != "title_press":
		await process_frame
	_say("title")
	if OS.has_environment("SHOT"):
		await create_timer(5.0).timeout
		root.get_texture().get_image().save_jpg(OS.get_environment("SHOT") + "_title.jpg", 0.9)
	(main.get("menus") as Node).call("_start", false)
	_reset()
	for i in 100:
		await _frame("start")
	_report("first seconds")
	var s: Node3D = main.get("skater")
	main.get("crowd").call("spawn_wave", "thug", 4, s.global_position + Vector3(0, 0, -7), 3.0, "bot")
	main.get("crowd").call("spawn_wave", "enforcer", 2, s.global_position + Vector3(3, 0, -9), 3.0, "bot")
	s.set("use_virtual_input", true)
	_reset()
	var t := 0.0
	while t < 7.0:
		s.set("virtual_input", {"attack": 1.0 if fmod(t, 0.5) < 0.1 else 0.0, "blast": 1.0 if t > 4.0 else 0.0, "fwd": 0.4})
		t += root.get_process_delta_time()
		await _frame("fight %.1f" % t)
	_report("fight at once")
	quit()
