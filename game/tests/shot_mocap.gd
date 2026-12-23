extends SceneTree
## Pose strips of the mocap clips on a real character, one image per group.
##   tools/shot.sh res://tests/shot_mocap.gd out_dir/done.png [ONLY=a,b] [KIND=hero] [PER=5] [FRAMES=10]
## Each clip gets two rows: front three-quarter (top) and its own left side (bottom).

const CELL := Vector2(2.2, 2.35) ## metres per frame cell
const PIXELS := 200
const PARENTS: PackedInt32Array = [-1, 0, 1, 2, 3, 2, 5, 6, 2, 8, 9, 0, 11, 12, 0, 14, 15]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir := OS.get_environment("SHOT").get_base_dir()
	if out_dir == "":
		out_dir = "user://mocap"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var ids := Array(Mocap.ids())
	if OS.has_environment("ONLY"):
		ids = Array(OS.get_environment("ONLY").split(","))
	var per := int(OS.get_environment("PER")) if OS.has_environment("PER") else 5
	var cols := int(OS.get_environment("FRAMES")) if OS.has_environment("FRAMES") else 10
	var kind := OS.get_environment("KIND") if OS.has_environment("KIND") else "hero"
	var model: PackedScene = load("res://assets/models/%s.glb" % kind)
	var sheet := 0
	for start in range(0, ids.size(), per):
		var group := ids.slice(start, start + per)
		var view := _studio(cols, group.size() * 2)
		var row := 0
		for id: String in group:
			var clip := Mocap.clip(id)
			if clip == null:
				continue
			for side in 2:
				for c in cols:
					var t := clip.length * c / float(cols if clip.loop else cols - 1)
					_place(view, model, clip, t, c, row, side)
				_text(view, "%s %s %.2fs %s" % [id, ["front", "side"][side], clip.length, "loop" if clip.loop else ""], row)
				row += 1
		for n in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := view.get_texture().get_image()
		var path := "%s/sheet_%02d.png" % [out_dir, sheet]
		img.save_png(path)
		print(path, " ", group)
		view.free()
		sheet += 1
	var marker := OS.get_environment("SHOT")
	if marker != "":
		Image.create(4, 4, false, Image.FORMAT_RGB8).save_png(marker)
	quit()


func _studio(cols: int, rows: int) -> SubViewport:
	var view := SubViewport.new()
	view.size = Vector2i(cols * PIXELS, int(rows * PIXELS * CELL.y / CELL.x))
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.22, 0.28)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.74, 0.85)
	env.ambient_light_energy = 0.9
	world.environment = env
	view.add_child(world)
	for light: Array in [[Vector3(-35, 35, 0), 1.3], [Vector3(-10, -60, 0), 0.6], [Vector3(-20, 160, 0), 0.8]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = light[0]
		sun.light_energy = light[1]
		view.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = rows * CELL.y
	# looking toward +Z, so a character facing -Z looks at us
	camera.position = Vector3(0, -rows * CELL.y * 0.5 + CELL.y, -20)
	camera.rotation.y = PI
	view.add_child(camera)
	camera.make_current()
	return view


func _cell_origin(view: SubViewport, column: int, row: int) -> Vector3:
	var cols := view.size.x / PIXELS
	# the camera is turned round, so screen right is -X
	return Vector3((cols * 0.5 - column - 0.5) * CELL.x, -row * CELL.y + 0.2, 0)


func _text(view: SubViewport, text: String, row: int) -> void:
	var label := Label.new()
	label.text = text
	label.position = Vector2(6, row * view.size.y / (view.size.y / (PIXELS * CELL.y / CELL.x)) + 2)
	label.add_theme_font_size_override("font_size", 20)
	view.add_child(label)


func _place(view: SubViewport, model: PackedScene, clip: MocapClip, time: float, column: int, row: int, side: int) -> void:
	var holder := Node3D.new()
	view.add_child(holder)
	holder.position = _cell_origin(view, column, row)
	holder.rotation.y = deg_to_rad(-28.0) if side == 0 else deg_to_rad(90.0)
	var floor_line := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(CELL.x * 0.9, 0.015, 0.015)
	floor_line.mesh = box
	floor_line.position = holder.position - Vector3(0, 0.008, 0)
	view.add_child(floor_line)
	var body: Node3D = model.instantiate()
	holder.add_child(body)
	var skeleton: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	var pose: Array[Quaternion] = []
	var hips := clip.sample(time, pose)
	apply(skeleton, pose, hips)


## Writes a sampled clip onto a skeleton: the reference for consumers.
static func apply(skeleton: Skeleton3D, pose: Array[Quaternion], hips: Vector3) -> void:
	var idx := PackedInt32Array()
	var rest: Array[Transform3D] = []
	for bone in Mocap.BONES:
		idx.append(skeleton.find_bone(bone))
		rest.append(skeleton.get_bone_global_rest(idx[-1]))
	var canon: Array[Quaternion] = []
	canon.resize(17)
	canon.fill(Quaternion())
	for sx: float in [-1.0, 1.0]:
		var base := 5 if sx < 0.0 else 8
		var upper := (rest[base + 1].origin - rest[base].origin).normalized()
		var fore := (rest[base + 2].origin - rest[base + 1].origin).normalized()
		canon[base] = Quaternion(upper, Vector3(sx * 0.13, -1.0, 0.0).normalized())
		canon[base + 1] = Quaternion(fore, Vector3(sx * 0.05, -1.0, -0.07).normalized())
		canon[base + 2] = canon[base + 1]
	var height := rest[4].origin.y / 0.897
	var full: Array[Quaternion] = []
	for i in 17:
		full.append(pose[i] * canon[i])
		var q := rest[i].basis.get_rotation_quaternion()
		var p := PARENTS[i]
		if p < 0:
			skeleton.set_bone_pose_position(idx[i], rest[i].origin + hips * (height / 1.8))
			skeleton.set_bone_pose_rotation(idx[i], (full[i] * q).normalized())
		else:
			var parent_q := rest[p].basis.get_rotation_quaternion()
			skeleton.set_bone_pose_rotation(idx[i], (parent_q.inverse() * full[p].inverse() * full[i] * q).normalized())
