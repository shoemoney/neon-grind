extends SceneTree
## How the hero's body bends: deep poses set straight on the bones, on an empty stage, from two sides, 1.5 m of him in a picture.
## A row per side: squat, knee at the chest, tuck, arms folded, arms up, twist.   godot --path . --script res://tests/shot_bend.gd (SHOT=out.png)

## bone -> degrees round x (forward), y, z in the model's own directions, on top of the pose of the bone above it
const POSES: Array = [
	{"hips": Vector3(0, 0, 0), "thigh.L": Vector3(95, 0, 0), "shin.L": Vector3(-125, 0, 0), "thigh.R": Vector3(95, 0, 0), "shin.R": Vector3(-125, 0, 0), "spine": Vector3(-25, 0, 0)},
	{"thigh.L": Vector3(125, 0, 0), "shin.L": Vector3(-130, 0, 0)},
	{"thigh.L": Vector3(120, 0, -25), "shin.L": Vector3(-140, 0, 0), "thigh.R": Vector3(120, 0, 25), "shin.R": Vector3(-140, 0, 0), "spine": Vector3(-30, 0, 0), "chest": Vector3(-20, 0, 0)},
	{"upper_arm.L": Vector3(50, 0, 0), "forearm.L": Vector3(120, 0, 0), "upper_arm.R": Vector3(50, 0, 0), "forearm.R": Vector3(120, 0, 0)},
	{"upper_arm.L": Vector3(0, 0, -110), "upper_arm.R": Vector3(0, 0, 110), "thigh.L": Vector3(0, 0, -45)},
	{"thigh.L": Vector3(60, 0, -40), "shin.L": Vector3(-90, 0, 0), "spine": Vector3(0, 30, 0), "chest": Vector3(0, 25, 0), "upper_arm.R": Vector3(110, 0, 0), "forearm.R": Vector3(60, 0, 0)},
]
var _cam := Camera3D.new()


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_go.call_deferred()


func _light(turn: Vector3, colour: Color, energy: float) -> void:
	var l := DirectionalLight3D.new()
	l.rotation_degrees = turn
	l.light_color = colour
	l.light_energy = energy
	l.shadow_enabled = true
	root.add_child(l)


static func bend(h: Humanoid, pose: Dictionary) -> void:
	var sk := h.skeleton
	for bone in Humanoid.BONES:
		var i := sk.find_bone(bone)
		var whole := sk.get_bone_global_rest(i).basis.orthonormalized()
		var deg: Vector3 = pose.get(bone, Vector3.ZERO)
		var turn := Basis.from_euler(deg * (PI / 180.0))
		sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion() * (whole.inverse() * turn * whole).get_rotation_quaternion())
	if h.joints:
		h.joints.apply(sk)


func _go() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("5c6270")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("a8b4d8")
	env.environment.ambient_light_energy = 0.9
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	root.add_child(env)
	_light(Vector3(-35, 150, 0), Color("fff0dc"), 2.6)
	_light(Vector3(-20, -50, 0), Color("8fc4ff"), 1.6)
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(_cam)
	_cam.current = true
	_cam.fov = 21.0
	var h := Humanoid.create("hero", 7)
	h.manual = true
	root.add_child(h)
	RiderVisual.dress(h)
	h.set_process(false)
	var size := 560
	var sheet := Image.create_empty(size * POSES.size(), size * 2, false, Image.FORMAT_RGB8)
	for n in POSES.size():
		bend(h, POSES[n])
		for side in 2:
			var at := Vector3(0, 1.05 if n in [3, 4, 5] else 0.95, 0)
			_cam.look_at_from_position(at + Vector3(0, 0.12, -4.0).rotated(Vector3.UP, [1.15, -0.6][side]), at)
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			var w := shot.get_height()
			shot = shot.get_region(Rect2i((shot.get_width() - w) / 2, 0, w, w))
			shot.convert(Image.FORMAT_RGB8)
			shot.resize(size, size, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(shot, Rect2i(0, 0, size, size), Vector2i(n, side) * size)
	sheet.save_png(OS.get_environment("SHOT"))
	quit()
