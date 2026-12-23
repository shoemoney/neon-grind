extends SceneTree
## Cast sheet: front, side, back, face and three stress poses per character, straight from the GLB
## (no Humanoid, so it judges the mesh, the maps and the skin weights alone).
## tools/shot.sh res://tests/shot_cast.gd out.png [ONLY=brute,boss] [ROWS=dir]

const KINDS: PackedStringArray = ["brawler", "gunner", "brute", "rider", "ped3", "ped4", "boss", "thug", "enforcer", "ped", "ped2"]
const CELL := Vector2i(420, 600)
const BONES: PackedStringArray = [
	"hips", "spine", "chest", "neck", "head",
	"upper_arm.L", "forearm.L", "hand.L", "thigh.L", "shin.L", "foot.L",
	"upper_arm.R", "forearm.R", "hand.R", "thigh.R", "shin.R", "foot.R",
]
const CHILD: Dictionary = {"upper_arm.L": "forearm.L", "forearm.L": "hand.L", "thigh.L": "shin.L", "shin.L": "foot.L",
	"upper_arm.R": "forearm.R", "forearm.R": "hand.R", "thigh.R": "shin.R", "shin.R": "foot.R"}

var _view: SubViewport
var _camera: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_build_studio()
	# FACES=1: large head-on and three-quarter face cells only
	var faces := OS.get_environment("FACES") != ""
	var kinds := KINDS
	if OS.get_environment("ONLY") != "":
		kinds = OS.get_environment("ONLY").split(",")
	# NECK=1: the collar all the way round, resting and in a crouch with the head turned
	var necks := OS.get_environment("NECK") != ""
	var columns := 2 if faces else 7
	var sheet := Image.create(CELL.x * columns, CELL.y * kinds.size(), false, Image.FORMAT_RGB8)
	for row in kinds.size():
		var path := "res://assets/models/%s.glb" % kinds[row]
		if not ResourceLoader.exists(path):
			continue
		var model: Node3D = (load(path) as PackedScene).instantiate()
		_view.add_child(model)
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
		var head := skeleton.get_bone_global_rest(skeleton.find_bone("head")).origin
		var h := head.y / 0.877
		var missing := 0
		for bone in BONES:
			missing += int(skeleton.find_bone(bone) < 0)
		print("%s: %d bones, %d contract bones missing, height %.2f" % [kinds[row], skeleton.get_bone_count(), missing, h])
		var shots: Array = [
			["rest", 0.0], ["rest", 90.0], ["rest", 180.0], ["face", 12.0],
			["crouch", 55.0], ["arms", 20.0], ["punch", 38.0],
		]
		if faces:
			shots = [["face", 0.0], ["face", 40.0]]
		if necks:
			shots = [["neck", 20.0], ["neck", 75.0], ["neck", 130.0], ["neck", 180.0], ["neck", -75.0], ["neck_crouch", 50.0], ["neck_crouch", 160.0]]
		for col in shots.size():
			_pose(skeleton, shots[col][0])
			var yaw: float = deg_to_rad(shots[col][1])
			var aim := Vector3(0, h * 0.53, 0)
			var span := h * 1.2
			if shots[col][0] == "face":
				aim = Vector3(0, head.y + h * 0.03, 0)
				span = h * 0.26
			elif str(shots[col][0]).begins_with("neck"):
				aim = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("neck")).origin
				span = h * 0.23
			elif shots[col][0] == "arms":
				aim.y = h * 0.62
				span = h * 1.4
			elif shots[col][0] == "crouch":
				aim.y = h * 0.4
				span = h * 1.05
			var dist := span / (2.0 * tan(deg_to_rad(_camera.fov) * 0.5))
			# the model faces -Z
			_camera.position = aim + Vector3(sin(yaw), 0.0, -cos(yaw)) * dist
			_camera.look_at(aim)
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var cell := _view.get_texture().get_image()
			cell.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(cell, Rect2i(Vector2i.ZERO, CELL), Vector2i(col * CELL.x, row * CELL.y))
		var dir := OS.get_environment("ROWS")
		if dir != "":
			sheet.get_region(Rect2i(0, row * CELL.y, sheet.get_width(), CELL.y)).save_png("%s/row_%s.png" % [dir, kinds[row]])
		model.free()
	sheet.save_png(OS.get_environment("SHOT"))
	quit()


## Directions are model space with the model facing -Z and its own left at -X.
func _pose(skeleton: Skeleton3D, pose: String) -> void:
	skeleton.reset_bone_poses()
	var want := {}
	var twist := {}
	var drop := 0.0
	for side: Array in [["L", -1.0], ["R", 1.0]]:
		var s: String = side[0]
		var x: float = side[1]
		match pose:
			"crouch", "neck_crouch":
				want["thigh." + s] = Vector3(x * 0.35, -0.2, -1.0)
				want["shin." + s] = Vector3(x * 0.05, -0.55, 0.85)
				want["foot." + s] = null
				want["upper_arm." + s] = Vector3(x * 0.45, -0.55, -0.7)
				want["forearm." + s] = Vector3(x * 0.1, 0.1, -1.0)
				twist["spine"] = Quaternion(Vector3.RIGHT, -0.35)
				twist["chest"] = Quaternion(Vector3.RIGHT, -0.55)
				twist["head"] = Quaternion(Vector3.RIGHT, -0.1) if pose == "crouch" else Quaternion(Vector3.UP, 0.6) * Quaternion(Vector3.RIGHT, 0.5)
				drop = 0.24
			"arms":
				want["upper_arm." + s] = Vector3(x * 0.55, 1.0, -0.1)
				want["forearm." + s] = Vector3(x * 0.1, 1.0, -0.1)
			"punch":
				want["thigh." + s] = Vector3(x * 0.15, -1.0, -0.5 if s == "L" else 0.35)
				want["shin." + s] = Vector3(x * 0.1, -1.0, 0.1 if s == "L" else 0.55)
				want["upper_arm." + s] = Vector3(x * 0.2, -0.05, -1.0) if s == "R" else Vector3(x * 0.6, -0.8, 0.35)
				want["forearm." + s] = Vector3(x * 0.02, 0.0, -1.0) if s == "R" else Vector3(-x * 0.2, 0.55, -0.8)
				twist["spine"] = Quaternion(Vector3.UP, 0.2)
				twist["chest"] = Quaternion(Vector3.UP, 0.5)
				twist["head"] = Quaternion(Vector3.UP, 0.1)
				drop = 0.07
			"rest", "face", "neck":
				pass
	var delta := {}
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		var p := skeleton.get_bone_parent(i)
		var up: Quaternion = delta[p] if p >= 0 else Quaternion()
		var rest := skeleton.get_bone_global_rest(i)
		var q := up
		if pose == "punch" and bone.begins_with("curl_"):
			# closed fists
			q = up * Quaternion(rest.basis.x.normalized(), 1.45)
		if want.has(bone):
			if want[bone] == null:
				q = Quaternion()
			else:
				var dir := (skeleton.get_bone_global_rest(skeleton.find_bone(CHILD[bone])).origin - rest.origin).normalized()
				q = Quaternion((up * dir).normalized(), (want[bone] as Vector3).normalized()) * up
		if twist.has(bone):
			q = (twist[bone] as Quaternion) if bone != "head" else (twist[bone] as Quaternion) * q
		delta[i] = q
		var parent_rest := skeleton.get_bone_global_rest(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion()
		var local := parent_rest.inverse() * up.inverse() * q * rest.basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(i, local.normalized())
		if p < 0:
			skeleton.set_bone_pose_position(i, rest.origin + Vector3.DOWN * drop * rest.origin.y)


func _build_studio() -> void:
	_view = SubViewport.new()
	_view.size = CELL
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.22, 0.27)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.64, 0.74)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.25
	world.environment = env
	_view.add_child(world)
	# key, fill, rim: the camera orbits from -Z
	for light: Array in [[Vector3(-32, 150, 0), 1.0, Color(1.0, 0.95, 0.9)], [Vector3(-12, -130, 0), 0.5, Color(0.7, 0.8, 1.0)], [Vector3(-25, 20, 0), 0.8, Color(0.55, 0.75, 1.0)]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = light[0]
		sun.light_energy = light[1]
		sun.light_color = light[2]
		_view.add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = 24.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_view.add_child(_camera)
