extends "res://tests/test_camera.gd"
## What the camera promises in a fight: it turns at a calm pace, nothing turns while a blow lands, the horizon stays
## level, and the player's own stick is obeyed at once. A man is put here and there round a standing skater.
## godot --headless --fixed-fps 120 --path . --script res://tests/test_steady.gd

const SPOT := Vector3(-60, 0.05, 150)
const CALM := 1.96 ## rad/s: FIGHT_TURN, and a little for the springs

var stopped := false ## the world holds its breath for a blow


func _run() -> void:
	root.size = Vector2i(1600, 900)
	await process_frame
	g = root.get_node("G")
	g.set("save_enabled", false)
	city = load("res://world/city.gd").new()
	root.add_child(city)
	city.call("build")
	g.set("city", city)
	s = load("res://player/skater.gd").new()
	s.set("use_virtual_input", true)
	s.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(s)
	s.set_physics_process(false)
	crowd = load("res://ai/crowd.gd").new()
	crowd.set("auto_populate", false)
	root.add_child(crowd)
	rig = load("res://player/camera_rig.gd").new()
	root.add_child(rig)
	rig.set_process(false)
	hero = load("res://player/rider_visual.gd").new()
	root.add_child(hero)
	hero.call("setup", s)
	hero.set_process(false)
	rig.call("setup", s)
	cam = rig.get("camera")
	cam.make_current()
	for i in 4:
		await physics_frame
	space = s.get_world_3d().direct_space_state

	begin(SPOT, Vector3.FORWARD, 0.0)
	var man: Node3D = crowd.call("spawn", "thug", SPOT + Vector3(0, 0, -3.0), {"tag": "cam"})
	man.set_physics_process(false)
	man.set("mode", 2)
	await _pictures(240)

	# he is round behind the lens all at once
	man.global_position = SPOT + Vector3(2.0, 0.0, 4.0)
	var was := -cam.global_basis.z
	var looked := was
	var most := 0.0
	var roll := 0.0
	for i in 360:
		await _pictures(1)
		most = maxf(most, looked.angle_to(-cam.global_basis.z) / DT)
		looked = -cam.global_basis.z
		roll = maxf(roll, absf(atan2(cam.global_basis.x.y, cam.global_basis.y.y)))
	check(was.angle_to(looked) > 0.3, "a man behind the lens: it comes round (%.2f rad)" % was.angle_to(looked))
	check(most <= CALM, "at a calm pace (%.2f rad/s at most)" % most)
	check(rad_to_deg(roll) < 3.0, "with a level horizon (%.1f degrees)" % rad_to_deg(roll))

	# the world stops for a blow just as he moves again
	await _pictures(60)
	man.global_position = SPOT + Vector3(-4.0, 0.0, -1.0)
	looked = -cam.global_basis.z
	stopped = true
	await _pictures(8)
	stopped = false
	await _pictures(int(0.1 / DT))
	var moved := looked.angle_to(-cam.global_basis.z)
	check(moved < 0.01, "nothing turns while a blow stops the world, nor just after (%.3f rad)" % moved)

	# the stick, in the middle of all that
	await _pictures(120)
	looked = -cam.global_basis.z
	rig.set("_mouse", Vector2(160, 0))
	await _pictures(int(0.2 / DT))
	var turned := looked.angle_to(-cam.global_basis.z)
	check(turned > 0.3, "the player's stick turns it at once (%.2f of 0.51 rad in a fifth of a second)" % turned)

	print("%d checks, %d failed" % [checks, fails])
	print("ALL PASS" if fails == 0 else "FAILED")
	for node: Node in [rig, crowd, hero, s, city]:
		node.queue_free()
	await process_frame
	await process_frame
	quit(0 if fails == 0 else 1)


## Standing still, `n` pictures.
func _pictures(n: int) -> void:
	for i in n:
		await physics_frame
		s.set("velocity", Vector3.ZERO)
		tick({})
		hero.call("step", DT)
		Engine.time_scale = 0.04 if stopped else 1.0 # (only for the camera's own step: outside play the game puts it back)
		rig.call("_process", DT * Engine.time_scale)
		Engine.time_scale = 1.0
