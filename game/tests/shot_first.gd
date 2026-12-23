extends "res://tests/play_boss.gd"
## What a player's first minutes cost: every moment played for real after loading, with its longest frame and
## how many materials had to be compiled while drawing. For a first launch give it empty folders:
##   tools/shot.sh res://tests/shot_first.gd out/first.png XDG_DATA_HOME=/var/tmp/x/data XDG_CACHE_HOME=/var/tmp/x/cache __GL_SHADER_DISK_CACHE_PATH=/var/tmp/x/gl

var _over := 0
var _top := 0.0
var _born: Array = [] ## [usec, what] of everything that entered the tree lately


func _compiles() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))


func _say(line: String) -> void:
	print("FIRST ", line)
	if OS.has_environment("SHOT"):
		var path := OS.get_environment("SHOT") + ".txt"
		var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
		f.seek_end()
		f.store_line(line)


func _note(n: Node) -> void:
	if n is CharacterBody3D or n is GeometryInstance3D or n is Light3D or n is CanvasItem:
		_born.append([Time.get_ticks_usec(), n])
		if _born.size() > 600:
			_born = _born.slice(300)


## What had just arrived when a frame took too long.
func _suspects(since: int) -> String:
	var out := {}
	for b: Array in _born:
		if b[0] < since or not is_instance_valid(b[1]):
			continue
		var n: Node = b[1]
		var mat: Material = null
		if n is GeometryInstance3D:
			mat = n.material_override
			if mat == null and n is MeshInstance3D and n.mesh and n.mesh.get_surface_count() > 0:
				mat = n.get_active_material(0)
			if n is GPUParticles3D and n.draw_pass_1 and n.draw_pass_1.get_surface_count() > 0:
				mat = n.material_override if n.material_override else n.draw_pass_1.surface_get_material(0)
		var skin := (mat as ShaderMaterial).shader.resource_path.get_file() if mat is ShaderMaterial and (mat as ShaderMaterial).shader else (mat.get_class() if mat else "-")
		var what := "%s/%s:%s" % [n.get_parent().name if n.get_parent() else "", n.get_class(), skin]
		out[what] = int(out.get(what, 0)) + 1
	return str(out).left(900)


func _moment(what: String, seconds: float, begin: Callable, input: Callable = Callable()) -> void:
	var before := _compiles()
	var began := Time.get_ticks_usec()
	var last := began
	var worst := 0.0
	var at := 0.0
	var over := 0
	var slow: PackedStringArray = []
	begin.call()
	while Time.get_ticks_usec() - began < seconds * 1e6:
		s.set("virtual_input", input.call() if input.is_valid() else {})
		t += root.get_process_delta_time()
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		if ms > worst:
			worst = ms
			at = (now - began) / 1e6
		over += 1 if ms > 50.0 else 0
		if ms > 50.0:
			slow.append("%.0f ms at %.1f s after %s" % [ms, (now - began) / 1e6, _suspects(last - 60000)])
		last = now
	_over += over
	for line in slow:
		_say("      " + line)
	_top = maxf(_top, worst)
	_say("%-20s worst %7.1f ms at %4.1f s   over 50 ms: %d   compiled while drawing: %d" % [what, worst, at, over, _compiles() - before])


func _mash() -> Dictionary:
	var v := {"fwd": 1.0}
	var foe: Node3D = null
	for a: Node3D in crowd.get("actors"):
		if is_instance_valid(a) and a.get("alive") and a.get("hostile") and (foe == null or a.global_position.distance_to(pos()) < foe.global_position.distance_to(pos())):
			foe = a
	if foe:
		steer(v, foe.global_position)
		tap(v, "attack" if foe.global_position.distance_to(pos()) < 3.4 else "blast")
	return v


func _run() -> void:
	root.child_entered_tree.connect(func(n: Node) -> void: # look/ asks the current scene for the hero, from the first frame
		if n.has_signal("ready") and n.scene_file_path == "res://main.tscn":
			set_deferred("current_scene", n))
	var t0 := Time.get_ticks_msec()
	if not await boot():
		quit(1)
		return
	_say("--- load %.1f s, rehearsal %s" % [(Time.get_ticks_msec() - t0) / 1000.0, OS.get_environment("NG_REHEARSE")])
	_say("stages (progress:clock) %s, playable at %.1f" % [", ".join(load("res://core/rehearsal.gd").times), Time.get_ticks_msec() / 1000.0])
	node_added.connect(_note)
	var marks: Dictionary = city.get("marks")
	var menus: Node = main.get("menus")
	var yard: Vector3 = marks["yard"]
	await _moment("first seconds", 2.0, func() -> void: pass, func() -> Dictionary: return {"fwd": 1.0})
	await _moment("fight", 5.0, func() -> void:
		put(yard, Vector3.BACK)
		for kind: String in ["brawler", "gunner", "rider", "brute", "enforcer", "drone"]:
			crowd.call("spawn", kind, yard + Vector3(randf_range(-4, 4), 0.2, 9 + randf() * 3), {"tag": "bot"}), _mash)
	await _moment("overclock", 2.0, func() -> void:
		g.set("special", 1.0)
		crowd.call("spawn_wave", "thug", 4, pos() + Vector3(0, 0, 6), 3.0, "bot"), func() -> Dictionary: return _mash().merged({"overclock": 1.0 if fmod(t, 0.2) < 0.1 else 0.0}))
	crowd.call("clear", "bot")
	await _moment("explosion", 1.0, func() -> void: load("res://look/vfx.gd").call("burst", pos() + Vector3(0, 1, 5), "explosion"))
	await _moment("police", 5.0, func() -> void:
		put(marks["hq"])
		g.call("add_heat", 4.0), _mash)
	g.call("add_heat", -5.0)
	center = marks["boss_arena"]
	await _moment("Voss, throne", 6.0, func() -> void:
		put(center + Vector3(8, 0.2, 9), Vector3(-0.7, 0, -0.7))
		spawn_boss(), think)
	await _moment("Voss, throne down", 5.0, func() -> void: boss.call("_apply", 9999.0), think)
	await _moment("Voss, last phase", 6.0, func() -> void: boss.call("_apply", 9999.0), think)
	await _moment("Voss, out", 2.5, func() -> void: boss.call("_apply", 9999.0))
	crowd.call("clear", "mission")
	await _moment("slam", 1.5, func() -> void: s.call("force_bail", "tilt"))
	for id: String in ["m5", "m3", "m7", "m11"]:
		await _moment("mission " + id, 3.0, func() -> void: main.get("missions").call("start", id), func() -> Dictionary: return {"fwd": 1.0})
		main.get("missions").call("abort")
	for id: String in ["plaza", "cut_south", "neon_row", "roof_west", "heights", "mega_top", "loop_b"]:
		await _moment(id, 1.2, func() -> void: put(marks[id]), func() -> Dictionary: return {"fwd": 1.0, "left": 0.6})
	await _moment("shop", 1.5, func() -> void: menus.call("open_shop"))
	menus.call("close_all")
	g.call("set_state", "play")
	await _moment("pause", 1.0, func() -> void: menus.call("open_pause"))
	await _moment("map", 1.5, func() -> void: menus.call("_open", "map"))
	_say("ALL: longest frame %.1f ms, frames over 50 ms: %d" % [_top, _over])
	quit()
