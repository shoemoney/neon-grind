extends SceneTree
## Close-ups in the game's own light: the hero on the title screen (face, both hands, chest), then one of
## each enemy and bystander two metres off. SHOT = any png; writes <base>_<name>.png.
##   tools/shot.sh res://tests/shot_close.gd out/c.png [ONLY=hero|cast|phones]

var _cam: Camera3D
var _out := ""


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_out = OS.get_environment("SHOT").get_basename()
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func _person() -> Humanoid:
	for n: Node in current_scene.find_children("*", "Node3D", true, false):
		if n is Humanoid and (n as Humanoid).kind == "hero" and (n as Node3D).is_visible_in_tree() and (n as Humanoid).skeleton != null and n.get_viewport() == root:
			print("hero at ", (n as Node3D).global_position, " ", n.get_path())
			return n
	return null


func _snap(title: String, at: Vector3, from: Vector3, fov: float) -> void:
	_cam.fov = fov
	_cam.look_at_from_position(from, at)
	_cam.current = true
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s.png" % [_out, title])


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	await create_timer(1.5).timeout
	var e := InputEventAction.new()
	e.action = "ui_accept"
	e.pressed = true
	Input.parse_input_event(e)
	await create_timer(3.0).timeout
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_cam)
	var only := OS.get_environment("ONLY")
	var hero := _person()
	var place := hero.global_transform
	var sk := hero.skeleton
	var spot := func(bone: String) -> Vector3: return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin
	var ahead := -(sk.global_basis * sk.get_bone_global_pose(sk.find_bone("chest")).basis * sk.get_bone_global_rest(sk.find_bone("chest")).basis.inverse()).z
	ahead = Vector3(ahead.x, 0, ahead.z).normalized()
	var side := Vector3(-ahead.z, 0, ahead.x)
	# his skin and fingers, until RiderVisual calls HeroBody itself. GRIP=0..1 closes both hands
	HeroBody.dress(hero)
	if HeroBody.prepare_hands(sk):
		var grip := float(OS.get_environment("GRIP")) if OS.has_environment("GRIP") else 0.12
		process_frame.connect(func() -> void:
			if is_instance_valid(sk):
				HeroBody.pose_hands(sk, grip, grip))
	if only in ["", "hero"]:
		var head: Vector3 = spot.call("head") + Vector3.UP * 0.05
		await _snap("face", head, head + ahead * 1.3 + Vector3.UP * 0.02, 17.0)
		await _snap("face34", head, head + (ahead + side * 0.9).normalized() * 1.3, 17.0)
		for hand: String in ["hand.L", "hand.R"]:
			var at: Vector3 = spot.call(hand) + Vector3.DOWN * 0.08
			await _snap("hand_" + hand.right(1), at, at + (ahead + side * (-0.8 if hand.ends_with("L") else 0.8)).normalized() * 1.2, 17.0)
		var chest: Vector3 = spot.call("chest")
		await _snap("body", chest, chest + ahead * 2.6, 34.0)
	if only in ["", "phones"]:
		hero.visible = false
		var crowd: Array[Humanoid] = []
		for i in 6:
			var h := Humanoid.create(["ped", "ped3", "ped2", "ped4", "ped", "ped3"][i], 11 + i)
			current_scene.add_child(h)
			h.global_transform = Transform3D(place.basis, place.origin + side * (i - 2.5) * 0.95)
			h.reset_physics_interpolation()
			var act: String = ["film", "idle_phone", "point", "film", "drink", "cheer"][i]
			if act in ["film", "idle_phone"]:
				Phone.give(h)
			h.play_action(act)
			crowd.append(h)
		await create_timer(1.6).timeout
		await _snap("phones", place.origin + Vector3.UP * 1.05, place.origin + ahead * 7.0 + Vector3.UP * 1.5, 40.0)
		for h in crowd:
			h.free()
	if only in ["", "cast"]:
		var kinds: PackedStringArray = ["brawler", "gunner", "brute", "rider", "thug", "enforcer", "boss", "ped", "ped2", "ped3", "ped4"]
		hero.visible = false
		for i in kinds.size():
			var h := Humanoid.create(kinds[i], 3 + i)
			current_scene.add_child(h)
			h.global_transform = place
			h.reset_physics_interpolation()
			await create_timer(0.8).timeout
			if i < 7:
				h.play_action("block")
				await create_timer(0.4).timeout
			var at := h.global_transform * (h.bone_position("neck")) + Vector3.DOWN * 0.12
			await _snap(kinds[i], at, at + (ahead + side * 0.35).normalized() * 2.4 + Vector3.UP * 0.1, 26.0)
			h.free()
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
