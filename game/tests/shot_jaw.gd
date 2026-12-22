extends SceneTree
## Voss's face and hands from close by, his jaw shut, half open and open: <out>_0.png .. _5.png
##   tools/shot.sh res://tests/shot_jaw.gd out/j.png

func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	await create_timer(1.0).timeout
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var hero: Humanoid = null
	for n: Node in current_scene.find_children("*", "Node3D", true, false):
		if n is Humanoid and (n as Humanoid).kind == "hero" and (n as Node3D).is_visible_in_tree() and n.get_viewport() == root:
			hero = n
	var h := Humanoid.create("boss", 7)
	current_scene.add_child(h)
	h.global_transform = hero.global_transform
	h.reset_physics_interpolation()
	hero.visible = false
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.fov = 17.0
	root.add_child(cam)
	cam.current = true
	var out := OS.get_environment("SHOT").get_basename()
	var i := 0
	for row: Array in [[0.0, 0.0, "head"], [0.5, 0.0, "head"], [1.0, 0.0, "head"], [0.6, 0.9, "head"], [1.0, -1.1, "head"], [0.0, 0.5, "hand.R"]]:
		await create_timer(0.3).timeout
		if row[2] == "hand.R":
			h.play_action("voss_point")
			await create_timer(0.8).timeout
		h.set_jaw(row[0])
		var sk := h.skeleton
		var b := sk.find_bone(row[2])
		var at := sk.global_transform * sk.get_bone_global_pose(b).origin
		var face := (sk.global_basis * sk.get_bone_global_pose(sk.find_bone("head")).basis * sk.get_bone_global_rest(sk.find_bone("head")).basis.inverse()).orthonormalized()
		if row[2] == "head":
			at += face * Vector3(0, 0.02, -0.05)
		cam.look_at_from_position(at + face * Vector3(sin(row[1]), 0.02, -cos(row[1])) * (1.1 if row[2] == "head" else 1.7), at)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%d.png" % [out, i])
		i += 1
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
