extends "res://tests/test_guards.gd"
## Guards for what the street does back: the whole game is running, and each check causes the real event
## and looks for the thing the player would see, hear or be paid.
## Before that, the same game as the public repository has it: without the files we may not give away.

const WITHHELD: PackedStringArray = ["mocap_skate", "props_skate", "people_bought"] ## in assets/, git-ignored
const TRICKS := [[], ["left"], ["right"], ["back"], ["fwd"]] ## held with the flip key

var crowd: Node3D
var look: Node3D
var rig: Node3D
var plaza := Vector3.ZERO


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	if OS.get_cmdline_user_args().has("public"):
		_public.call_deferred()
		return
	_launch_public()
	_run.call_deferred()


# ---------------------------------------------------------------- without the licensed files

## A stand-in project made of links to this one, in which those folders are there but empty.
## The links are taken away one by one: deleting the folder with its contents could follow them into the real project.
func _launch_public() -> void:
	var copy := OS.get_temp_dir().path_join("ng_public_%d" % OS.get_process_id())
	var links: PackedStringArray = []
	DirAccess.make_dir_recursive_absolute(copy.path_join("assets"))
	for folder: String in ["", "assets"]:
		var from := DirAccess.open("res://".path_join(folder))
		from.include_hidden = true
		for entry: String in Array(from.get_directories()) + Array(from.get_files()):
			if (folder == "" and entry == "assets") or (folder == "assets" and WITHHELD.has(entry)):
				continue
			var link := copy.path_join(folder).path_join(entry)
			if from.create_link(ProjectSettings.globalize_path("res://").path_join(folder).path_join(entry), link) == OK:
				links.append(link)
	for entry in WITHHELD:
		DirAccess.make_dir_absolute(copy.path_join("assets").path_join(entry))
	launch(["public"], copy, OS.get_executable_path(), ["--headless", "--fixed-fps", "120", "--verbose"]) # which names what is left at the end
	for trouble: String in ["SCRIPT ERROR", "Failed loading resource", "Cannot open file", "handle_crash"]:
		check(not heard.contains(trouble), "without the licensed files: no \"%s\"" % trouble.to_lower())
	# only nodes count: a sound still playing when the window closes is always left over
	var left := Array(heard.split("\n")).filter(func(l: String) -> bool: return l.begins_with("Leaked instance") and l.contains("Node path"))
	check(left.is_empty(), "without the licensed files: no node outlives the game %s" % ["" if left.is_empty() else left.slice(0, 6)])
	for link in links:
		DirAccess.remove_absolute(link)
	for entry in WITHHELD:
		DirAccess.remove_absolute(copy.path_join("assets").path_join(entry))
	DirAccess.remove_absolute(copy.path_join("assets"))
	DirAccess.remove_absolute(copy)
	check(not DirAccess.dir_exists_absolute(copy), "the stand-in project is gone again")


## Twenty seconds of everything those files are for, then the window is closed in the middle of it.
func _public() -> void:
	root.get_node("G").set("save_enabled", false)
	for entry in WITHHELD:
		check(DirAccess.get_files_at("res://assets/" + entry).is_empty(), "assets/%s is empty here" % entry)
	if not await boot():
		return
	s.set("use_virtual_input", true)
	g.set("missions_done", {"m1": true})
	main.call("_on_start", false)
	var rail: Object = main.get("city").get("rails").filter(func(r: Object) -> bool: return r.get("kind") == "rail")[0]
	var along: PackedVector3Array = rail.get("points")
	var states := {}
	var flips := {}
	for i in 20 * Engine.physics_ticks_per_second:
		var turn := i / 240 # two seconds each: roll, pop, trick, and what comes after
		var now := (i % 240) / 120.0
		var held := {"fwd": 1.0}
		if turn % 3 == 1 and now == 0.0: # a rail to grind
			var way := (along[1] - along[0]).normalized()
			s.call("teleport", along[0] + way + Vector3.UP * 0.5, way)
			s.set("velocity", way * 8.0)
		if turn % 3 == 1:
			held = {"grind": 1.0}
		elif turn % 3 == 2 and now > 0.4:
			held = {"manual": 1.0}
		elif now > 0.6 and now < 0.8:
			held["ollie"] = 1.0
		elif now >= 0.85 and now < 1.0:
			held = {"flip": 1.0}
			for way: String in TRICKS[turn / 3 % TRICKS.size()]:
				held[way] = 1.0
		s.set("virtual_input", held)
		g.set("hp", g.get("max_hp"))
		await physics_frame
		states[int(s.get("state"))] = true
		if s.get("flip_kind") != "":
			flips[s.get("flip_kind")] = true
	check(range(4).all(func(state: int) -> bool: return states.has(state)) and flips.size() >= 3,
		"20 s of play without them: rolls, flips, grinds and manuals (states %s, %s)" % [states.keys(), flips.keys()])
	var bent := 0
	for body: Skeleton3D in main.get("visual").find_children("*", "Skeleton3D", true, false):
		for bone in body.get_bone_count():
			bent += int(not body.get_bone_global_pose(bone).is_finite())
	check(bent == 0, "and he is still in one piece")
	print("public build: %d failure(s), %d frames, %.0f s" % [fails, Engine.get_process_frames(), Time.get_ticks_msec() / 1000.0])
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	quit(1 if fails > 0 else 0)


# ---------------------------------------------------------------- the street

func _run() -> void:
	root.get_node("G").set("save_enabled", false)
	root.get_node("G").call("reset_progress")
	if not await boot():
		return
	crowd = main.get("crowd")
	look = main.get("look")
	rig = main.get("rig")
	plaza = main.get("city").get("marks")["spawn"]
	s.set("use_virtual_input", true)
	g.set("missions_done", {"m1": true})
	main.call("_on_start", false)
	await wait(0.5)
	for part: Callable in [_rain, _shake, _flash, _push, _shadows, _bumps, _near_miss, _finisher, _gang, _mission_crew]:
		_fresh()
		await wait(0.2)
		await part.call()
	await finish("test_guards_street")


## Back on the spawn, healthy, with nobody after him.
func _fresh() -> void:
	main.get("missions").call("abort")
	root.get_node("Juice").call("set_slow", 1.0)
	g.set("hp", g.get("max_hp"))
	g.call("add_heat", -5.0)
	for tag: String in crowd.call("counts"):
		if tag != "":
			crowd.call("clear", tag)
	s.set("virtual_input", {})
	s.call("teleport", plaza + Vector3.UP * 0.1, Vector3.FORWARD)


func _rain() -> void:
	var eye := root.get_camera_3d().global_position
	var falling := look.find_children("*", "GPUParticles3D", true, false).filter(func(p: GPUParticles3D) -> bool:
		var box := (p.process_material as ParticleProcessMaterial).emission_box_extents if p.process_material is ParticleProcessMaterial else Vector3.ZERO
		return p.emitting and p.is_visible_in_tree() and p.amount_ratio > 0.0 and box.y > 0.0 and box.x >= 5.0 and p.global_position.y > eye.y and p.global_position.distance_to(eye) < 40.0)
	check(falling.size() >= 2, "it rains around the camera (%d layers)" % falling.size())


func _shake() -> void:
	await wait(1.5)
	var calm := await _jitter()
	root.get_node("Juice").call("shake", 1.0)
	var rattled := await _jitter()
	check(rattled > 0.02 and rattled > calm * 5.0, "a hard knock shakes the camera (%.4f rad against %.4f)" % [rattled, calm])


## The widest the view turns from one frame to the next, over a quarter second.
func _jitter() -> float:
	var most := 0.0
	var last := root.get_camera_3d().global_basis.get_rotation_quaternion()
	for i in 30:
		await process_frame
		var now := root.get_camera_3d().global_basis.get_rotation_quaternion()
		most = maxf(most, last.angle_to(now))
		last = now
	return most


func _flash() -> void:
	var scratch := await _hurt(4.0)
	await wait(1.5)
	var blow := await _hurt(60.0)
	check(scratch > 0.0 and blow > scratch + 0.1, "the harder the hit, the redder the screen (%.2f, then %.2f)" % [scratch, blow])


## What the screen shader is told right after losing this much health.
func _hurt(amount: float) -> float:
	g.set("hp", g.get("max_hp"))
	g.emit_signal("hp_changed", g.get("hp"), g.get("max_hp"))
	await wait(1.0)
	g.call("damage_player", amount, s.global_position + Vector3.RIGHT)
	await process_frame
	await process_frame
	return float((look.get("_post") as ShaderMaterial).get_shader_parameter("damage"))


func _push() -> void:
	var heard := [0]
	var pool := root.get_node("Sfx").get_children()
	s.set("virtual_input", {"fwd": 1.0})
	await until(func() -> bool:
		for p: Node in pool:
			if p is AudioStreamPlayer and (p as AudioStreamPlayer).playing and p.get_meta(&"id", "") == "push":
				heard[0] += 1
		return heard[0] > 0, 4.0)
	check(int(main.get("pushes")) > 0 and heard[0] > 0, "each push is heard (%d feet down)" % main.get("pushes"))


func _shadows() -> void:
	var here: Array = []
	for i in 3:
		here.append(crowd.call("spawn", "ped", s.global_position + Vector3(i * 2.0 - 2.0, 0, -4), {"tag": "guard"}))
	await wait(0.5)
	var blobs := look.find_children("*", "Decal", true, false).filter(func(d: Decal) -> bool: return d.is_visible_in_tree())
	var grounded := here.filter(func(a: Node3D) -> bool:
		return blobs.any(func(d: Decal) -> bool: return d.global_position.distance_to(a.global_position) < 0.6))
	check(grounded.size() == here.size(), "people near the camera stand on a shadow (%d of %d)" % [grounded.size(), here.size()])


func _bumps() -> void:
	var before := float(g.get("heat"))
	for i in 3:
		var ped: Node3D = crowd.call("spawn", "ped", plaza + Vector3(i * 3.0 - 3.0, 0.1, -3), {"tag": "guard"})
		await wait(0.1)
		s.call("teleport", ped.global_position + Vector3(0, 0, 1.0), Vector3.FORWARD)
		s.set("velocity", Vector3.FORWARD * 8.0)
		await until(func() -> bool: return ped.get("_knocked"), 0.4)
	await wait(0.1)
	check(float(g.get("heat")) > before, "bowling over three people is worth some heat (%.2f)" % g.get("heat"))


## Down the lane beside a moving car, against its traffic, a hand's width off the paint.
func _near_miss() -> void:
	var lines: Array = []
	var hear := func(line: String, _points: int, _mult: int) -> void: lines.append(line)
	g.connect("combo_updated", hear)
	var tried := 0
	for car: Node3D in main.get("traffic").get("cars"):
		if car.get("wreck") or float(car.get("speed")) < 6.0 or tried >= 8:
			continue
		tried += 1
		var nose: Vector3 = car.get("forward")
		var side := Vector3(-nose.z, 0, nose.x) * (float((car.get("size") as Vector3).x) * 0.5 + 1.0)
		var front := float((car.get("size") as Vector3).z) * 0.5
		s.call("teleport", car.global_position + side + nose * (front + 1.0) + Vector3.UP * 0.1, -nose)
		s.set("velocity", -nose * 11.0)
		await wait(0.3)
		if lines.any(func(l: String) -> bool: return l.contains("Near Miss")):
			break
	g.disconnect("combo_updated", hear)
	check(lines.any(func(l: String) -> bool: return l.contains("Near Miss")), "skimming past a moving car is a Near Miss (%d cars tried)" % tried)


## The last man of a crew goes down in the open.
func _finisher() -> void:
	var men: Array = crowd.call("spawn_wave", "thug", 3, s.global_position + Vector3(0, 0, -4), 2.0, "guard")
	await wait(0.3)
	var filmed := [false]
	for man: Node in men:
		man.call("take_hit", 500.0, Vector3(0, 2, -4), "bash")
		await until(func() -> bool:
			filmed[0] = filmed[0] or int(rig.get("mode")) == 2 # CINEMATIC
			return filmed[0], 0.3)
	check(men.all(func(m: Variant) -> bool: return not is_instance_valid(m) or not m.alive), "the crew is down")
	check(filmed[0], "the camera cuts to the last man falling")
	await wait(1.5)
	check(int(rig.get("mode")) == 0, "and comes back to the skater")


func _gang() -> void:
	var yard: Vector3 = main.get("city").get("marks")["yard"]
	crowd.set("_gang_cool", 0.0)
	crowd.call("clear", "ambient")
	s.call("teleport", yard + (plaza - yard).normalized() * 60.0 + Vector3.UP * 0.2, Vector3.FORWARD)
	await until(func() -> bool: return int(crowd.call("count", "ambient")) >= 5, 3.0)
	check(int(crowd.call("count", "ambient")) >= 5, "the yard has its gang back when he comes near (%d)" % crowd.call("count", "ambient"))


## Leaving a mission takes its crew off the street and nobody else.
func _mission_crew() -> void:
	var missions: Node = main.get("missions")
	missions.call("start", "m5")
	await until(func() -> bool: return int(crowd.call("count", "mission")) >= 6, 4.0)
	var crew := int(crowd.call("count", "mission"))
	var bystander: Node = crowd.call("spawn", "ped", s.global_position + Vector3(3, 0, 0), {"tag": "guard"})
	await wait(0.1)
	check(missions.get("active") == "m5" and crew >= 6, "Turf War brings its crew (%d)" % crew)
	missions.call("abort")
	await wait(0.5)
	check(int((crowd.call("counts") as Dictionary).get("mission", 0)) == 0, "leaving it takes them all away (%d left)" % (crowd.call("counts") as Dictionary).get("mission", 0))
	check(is_instance_valid(bystander) and bystander.get("alive"), "and nobody else")
