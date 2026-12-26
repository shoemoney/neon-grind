extends SceneTree
## The effects: fixed pools that a fight never adds to, a bottle's fuel burns out and bites once, a blast far off is
## the far one, the hand and blaster fit the hero inside their budget, and what it all costs the processor.

var fails := 0
var g: Node


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_run.call_deferred()


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await physics_frame


func nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))


func _run() -> void:
	await process_frame
	g = root.get_node("G")
	g.set("save_enabled", false)
	root.get_node("Juice").process_mode = Node.PROCESS_MODE_DISABLED
	var floor_body := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	(box.shape as BoxShape3D).size = Vector3(400, 1, 400)
	box.position.y = -0.5
	floor_body.add_child(box)
	root.add_child(floor_body)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 2.0, 6.0), Vector3(0, 1.0, 0))
	cam.current = true
	g.set("camera", cam)
	await wait(0.1)
	var fx: GDScript = load("res://ai/fx.gd")
	var blast: GDScript = load("res://ai/blast.gd")
	fx.call("warm", Vector3(0, 1, 0))
	await wait(0.2)
	fx.call("clear")
	await wait(0.2)

	# ---- a picture that did not load draws nothing, never its whole quad
	for file: String in ["smoke", "fire", "flame"]:
		var code := (load("res://assets/tex/vfx/%s.gdshader" % file) as Shader).code
		check(code.contains("sampler2D flip : hint_default_transparent"), "%s.gdshader without its flipbook draws nothing" % file)

	# ---- nothing is made in a fight
	var before := nodes()
	var frame_us: Array[int] = []
	var call_us := 0
	for i in 240:
		var t0 := Time.get_ticks_usec()
		var at := Vector3(sin(i * 0.7) * 2.0, 1.2, cos(i * 0.4))
		if i % 8 == 0:
			fx.call("impact", at, Vector3(1, 0.3, 0), Color("19b5ff"), 0.55 if i % 16 == 0 else 1.0)
		if i % 6 == 0:
			fx.call("muzzle", at, Vector3(0, 0, -1), Color("ff2e88"))
			fx.call("wall_hit", at + Vector3(0, 0, -3), Vector3(0, 0, 1))
		if i % 10 == 0:
			fx.call("ricochet", at, Vector3(0, 1, 0), Vector3(1, -1, 0))
		if i % 60 == 0:
			blast.call("at", at, 1.0)
		if i % 90 == 0:
			blast.call("fire", at, 1.15, 0.6)
			fx.call("shatter", at)
		call_us += Time.get_ticks_usec() - t0
		await process_frame
	check(nodes() <= before, "a fight adds no node to the pools (%d before, %d after)" % [before, nodes()])

	# ---- the worst moment on the processor: a blast, fire, four blows and a volley in one frame, then their upkeep
	var worst := 0.0
	var sum := 0.0
	const ROUNDS := 30
	for r in ROUNDS:
		var t0 := Time.get_ticks_usec()
		blast.call("at", Vector3(0, 1, 0), 1.0)
		blast.call("fire", Vector3(2, 0, 0), 1.15, 2.0)
		for k in 4:
			fx.call("impact", Vector3(k, 1.2, 0), Vector3.RIGHT, Color.WHITE, 1.0)
			fx.call("muzzle", Vector3(k, 1.4, 1), Vector3.FORWARD, Color("ff2e88"))
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		worst = maxf(worst, ms)
		sum += ms
		await process_frame
	var upkeep := 0.0
	var moving: Array[Node] = root.get_children().filter(func(n: Node) -> bool: return n.get_script() != null and str(n.get_script().resource_path) == "" and n.has_method("_process"))
	check(moving.size() > 0, "found the pools to time")
	var most := 0.0
	for i in 120:
		var t0 := Time.get_ticks_usec()
		for n: Node in moving:
			if n.is_processing():
				n.call("_process", 1.0 / 60.0)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		upkeep += ms
		most = maxf(most, ms)
		await process_frame
	print("cost: starting a blast, a fire, 4 blows and 4 shots at once %.2f ms mean, %.2f worst; upkeep of all of it %.3f ms a frame mean, %.3f worst" % [sum / ROUNDS, worst, upkeep / 120.0, most])
	check(sum / ROUNDS < 0.5 and upkeep / 120.0 < 0.3 and most < 0.5, "cost within 0.5 ms at the worst moment and 0.3 on average")

	# ---- far is far
	fx.call("clear")
	await wait(0.1)
	blast.call("at", Vector3(0, 6, -80), 1.0)
	var lit := func(far: bool) -> int:
		return root.get_children().filter(func(n: Node) -> bool: return typeof(n.get("far")) == TYPE_BOOL and n.get("far") == far and (n as Node3D).visible).size()
	check(lit.call(true) == 1 and lit.call(false) == 0, "a blast 86 m off is drawn as the far one")
	blast.call("at", Vector3(0, 1, -5), 1.0)
	check(lit.call(false) == 1, "and one in the street as the near one")
	fx.call("clear")

	# ---- the fuel burns, bites once, and goes out
	g.set("max_hp", 100.0)
	g.set("hp", 100.0)
	var man := CharacterBody3D.new()
	root.add_child(man)
	g.set("player", man)
	g.set("state", "play")
	man.global_position = Vector3(20, 0.05, 0)
	var pool: Node3D = blast.call("fire", Vector3(20.3, 0, 0), 1.15, 1.2, "test")
	await wait(0.7)
	check(is_equal_approx(float(g.get("hp")), 97.0), "rolling through burning fuel costs 3, once (%.0f left)" % float(g.get("hp")))
	check(pool.call("burning"), "it is still burning")
	await wait(3.0)
	check(not pool.visible and not pool.call("burning"), "and it burns out")
	g.set("hp", 100.0)
	blast.call("fire", Vector3(20.3, 0, 0), 1.15, 1.2, "test", true)
	await wait(0.7)
	check(float(g.get("hp")) == 100.0, "whom the bottle itself struck is not burnt as well")
	g.set("player", null)
	man.queue_free()

	# ---- the hand and the blaster
	var hero: Node3D = (load("res://assets/models/hero.glb") as PackedScene).instantiate()
	root.add_child(hero)
	var blaster: GDScript = load("res://assets/models/blaster/blaster.gd")
	blaster.call("fit", hero)
	blaster.call("fit", hero)
	var fitted := hero.find_children("Blaster", "MeshInstance3D", true, false)
	check(fitted.size() == 1, "fitted once (%d)" % fitted.size())
	if fitted.size() == 1:
		var mesh := (fitted[0] as MeshInstance3D).mesh as ArrayMesh
		var tris := 0
		for i in mesh.get_surface_count():
			tris += (mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		check(tris > 6000 and tris <= 12000, "hand and blaster inside 12,000 triangles (%d)" % tris)
		var sk: Skeleton3D = hero.find_children("*", "Skeleton3D", true, false)[0]
		var hidden := 0
		for body: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
			for i in body.mesh.get_surface_count():
				var m := body.get_surface_override_material(i)
				if m and m.resource_name == "blaster_gone":
					hidden += 1
		check(hidden == 2, "the hand he came with is not drawn (%d surfaces)" % hidden)
		var muzzle: Vector3 = blaster.call("muzzle", sk.global_transform * sk.get_bone_global_pose(sk.find_bone("forearm.L")).origin)
		var wrist: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand.L")).origin
		check(muzzle.distance_to(wrist) < 0.15 and muzzle != wrist, "the muzzle is at the wrist (%.2f m from it)" % muzzle.distance_to(wrist))
	print("test_fx: ", "OK" if fails == 0 else "%d failure(s)" % fails)
	quit(1 if fails else 0)
