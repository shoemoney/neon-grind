extends "res://tests/play_boss.gd"
## The same moment from fixed places, for before and after a cut that must not show: the cars with every lamp lit, a
## fixer's phone, a crowd stand. Run an old copy and a new one and lay the pictures side by side.
## Env: OUT = folder. godot --path . --resolution 1280x720 --fixed-fps 60 --script res://tests/perf_pics.gd

var _cam: Camera3D


func _run() -> void:
	if not await boot():
		quit(1)
		return
	for i in 90:
		await process_frame
	paused = true
	(main.get("hud") as CanvasLayer).visible = false
	_cam = Camera3D.new()
	_cam.fov = 55.0
	root.add_child(_cam)
	_cam.make_current()
	var done := {}
	var traffic: Node = main.get("traffic")
	for c: Node3D in traffic.get("cars"):
		var type: String = c.get("type")
		if done.has(type):
			continue
		done[type] = true
		for other: Node3D in traffic.get("cars"): # one at a time: nobody else's lamps in the picture
			other.visible = other == c
		c.call("set_pose", Vector3(-6.0, 26.0, 4.0 - 40.0 * done.size()), Vector3.FORWARD) # the same place in either copy, clear of everything
		c.reset_physics_interpolation()
		(c.get("body") as Node3D).transform = Transform3D.IDENTITY
		(c.get("spray") as Node3D).visible = false
		if c.has_method("in_view"):
			c.call("in_view", false, false)
		(c.get("_lights") as Node3D).visible = true
		(c.get("_brake") as Node3D).visible = true
		var turns: Array = c.get("_turn")
		(turns[0] as Node3D).visible = true # the left indicator and not the right, so each can be told from the lamps
		(turns[1] as Node3D).visible = false
		var b := c.global_basis.orthonormalized()
		var at := c.global_position + Vector3.UP * 0.8
		await _shot("%s_back" % type, at + b * Vector3(3.2, 1.6, 6.5), at)
		await _shot("%s_front" % type, at + b * Vector3(-3.4, 1.4, -8.0), at + b * Vector3(0, 0, -1.5))
	var missions: Node = main.get("missions")
	var phones := missions.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.has_node(^"post/lamps"))
	print("PICS phones=%d" % phones.size())
	if not phones.is_empty():
		var p: Node3D = phones[0]
		p.visible = true
		(p.get_node(^"post") as Node3D).visible = true
		var at := p.global_position + Vector3.UP * 1.2
		await _shot("phone_near", at + p.global_basis * Vector3(0.7, 0.3, 1.5), at)
		await _shot("phone_side", at + p.global_basis * Vector3(1.6, 0.5, -0.7), at)
	await _shot("stand_plaza", Vector3(-12.0, 4.5, -22.0), Vector3(-21.0, 3.5, -48.0))
	await _shot("plaza_wide", Vector3(0.0, 5.0, 30.0), Vector3(-10.0, 1.0, -10.0))
	await _shot("yard_wide", Vector3(100.0, 5.0, 70.0), Vector3(125.0, 1.0, 105.0))
	quit()


func _shot(name_: String, from: Vector3, to: Vector3) -> void:
	_cam.look_at_from_position(from, to)
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("OUT"), name_])
