extends SceneTree
## Is his skin still the colour he approved? One pose, three fixed lamps, no street: the mean of forehead and both cheeks,
## 0..255. Run it in two builds and compare.   OUTDIR=/abs godot --path . --resolution 900x900 --script res://tests/shot_face_colour.gd

const SPOTS := {"forehead": Vector3(0.0, 1.737, -0.095), "cheek_r": Vector3(0.047, 1.642, -0.085), "cheek_l": Vector3(-0.047, 1.642, -0.085),
	"moustache": Vector3(0.012, 1.614, -0.095), "chin": Vector3(0.0, 1.558, -0.093), "brow": Vector3(0.034, 1.712, -0.09), "iris": Vector3(0.0303, 1.6876, -0.08)}


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_go.call_deferred()


func _lamp(turn: Vector3, colour: Color, energy: float) -> void:
	var l := DirectionalLight3D.new()
	l.rotation_degrees = turn
	l.light_color = colour
	l.light_energy = energy
	l.shadow_enabled = true
	root.add_child(l)


func _go() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("0b1020")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.56, 0.6, 0.8)
	env.environment.ambient_light_energy = 0.45
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)
	_lamp(Vector3(-28, 145, 0), Color(1.0, 0.9, 0.82), 0.8) # key, from his right
	_lamp(Vector3(-12, -145, 0), Color(1.0, 0.95, 0.92), 0.35) # fill
	_lamp(Vector3(-25, -40, 0), Color(0.3, 0.75, 1.0), 0.8) # the city behind him
	root.msaa_3d = Viewport.MSAA_4X
	var h := Humanoid.create("hero", 7)
	root.add_child(h)
	h.set_process(false)
	load("res://player/rider_visual.gd").call("dress", h)
	var body: GDScript = load("res://player/hero_body.gd")
	if body.get_script_constant_map().has("STAGE"): # the released game has no gain of its own
		body.call("fair", h, body.get_script_constant_map()["STAGE"])
	if OS.has_environment("BARE"): # without the single hairs: how much of a difference is theirs
		for hair: Node in h.find_children("Stubble", "", true, false):
			(hair as Node3D).visible = false
	var cam := Camera3D.new()
	cam.fov = 17.0
	root.add_child(cam)
	cam.current = true
	for i in 90:
		h.set_gaze(0.0, 0.0)
		h.set_lids(0.0)
		h.set_brows(0.0, 0.0)
		h.set_mouth(0.0)
		h.set_jaw(0.0)
		h.advance(1.0 / 60.0)
		await process_frame
	var sk := h.skeleton
	var i := sk.find_bone("head")
	var pose := sk.global_transform * sk.get_bone_global_pose(i)
	var move := pose * sk.get_bone_global_rest(i).affine_inverse()
	var mid := move * Vector3(0.0, 1.68, -0.02)
	var ahead := (move.basis * Vector3.FORWARD).normalized()
	cam.look_at_from_position(mid + ahead * 1.25, mid)
	for n in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	DirAccess.make_dir_recursive_absolute(OS.get_environment("OUTDIR"))
	img.save_png(OS.get_environment("OUTDIR") + "/colour.png")
	for name: String in SPOTS:
		var at := Vector2i((root.get_final_transform() * cam.unproject_position(move * (SPOTS[name] as Vector3))).round())
		var sum := Vector3.ZERO
		var count := 0
		var half := 16 if name.begins_with("cheek") or name == "forehead" else 7
		for y in range(-half, half + 1):
			for x in range(-half, half + 1):
				var c := img.get_pixel(at.x + x, at.y + y)
				sum += Vector3(c.r, c.g, c.b) * 255.0
				count += 1
		sum /= count
		print("SHOT colour %s %.1f %.1f %.1f at %s" % [name, sum.x, sum.y, sum.z, at])
	quit()
