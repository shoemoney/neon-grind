extends "res://tests/play_boss.gd"
## VIEW=yard: each gang role and Nova in the yard's own light, faces from 2 m, all of him from 6 and 20 m (NG_FIGHTERS=0: as
## they are without the fighters).   tools/shot.sh res://tests/shot_cast.gd out.png VIEW=yard
## Else the cast sheet: front, side, back, face and three stress poses per character, straight from the GLB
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


func _run() -> void:
	if OS.get_environment("VIEW") == "yard":
		await _yard()
		return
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


## One man of each role: his face from 2 m, all of him from 6 and 20 m (a longer lens for the face, the game's for the others).
## Run twice, with NG_FIGHTERS=0 and without, and lay the sheets side by side: the crowd keeps bodies made while it loaded, so one
## run cannot show both. <base>_line.png: a mixed wave as the game deals it, from 6 and 20 m; <base>_faces.png: their faces.
func _yard() -> void:
	if not await boot():
		quit(1)
		return
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	var at: Vector3 = (city.get("marks") as Dictionary)["yard"]
	put(at + Vector3(0, 0.2, 40.0))
	s.visible = false
	await wait(1.5)
	var people: GDScript = load("res://player/people.gd")
	var cell := Vector2i(360, 640)
	# who, and whether to wait for one on a bought body (only the fighters' run has any)
	var rows: Array = [["brawler", true], ["thug", false], ["gunner", true], ["rider", true], ["enforcer", true], ["heavy", false]]
	var sheet := Image.create_empty(cell.x * 3, cell.y * rows.size(), false, Image.FORMAT_RGB8)
	for row in rows.size():
		var kind: String = "enforcer" if rows[row][0] == "heavy" else rows[row][0]
		var a: Node3D = null
		for attempt in 16:
			a = crowd.call("spawn", kind, at + Vector3(0, 0.1, -3.0), {"tag": "cast", "shield": rows[row][0] == "heavy"})
			var bought: bool = (a.get("vis") as Humanoid).model_kind in people.get("GANG") or (a.get("vis") as Humanoid).model_kind in people.get("NOVA")
			if bought == rows[row][1] or not bool(people.call("fighters")):
				break
			a.set_physics_process(false)
			a.set("tag", "gone")
			a.position.y -= 30.0 # he keeps his look, so the next one is dealt another
		await _stand(a)
		for col in 3:
			sheet.blit_rect(await _frame_of(cam, a, col, cell), Rect2i(Vector2i.ZERO, cell), Vector2i(col, row) * cell)
		a.set("tag", "gone")
		a.position.y -= 30.0
	var base := OS.get_environment("SHOT").get_basename()
	sheet.save_png(OS.get_environment("SHOT"))
	crowd.call("clear", "")
	await wait(0.5)
	var wave: Array[Node3D] = []
	var kinds: PackedStringArray = ["brawler", "gunner", "thug", "rider", "brawler", "gunner", "thug", "brawler", "enforcer", "enforcer"]
	for i in kinds.size():
		var a: Node3D = crowd.call("spawn", kinds[i], at + Vector3((i % 5 - 2) * 1.35 + (i / 5) * 0.6, 0.1, -3.0 - (i / 5) * 1.7), {"tag": "line", "shield": i == 9})
		wave.append(a)
		a.rotation.y = PI + sin(i * 2.3) * 0.4
		a.set_physics_process(false)
		_ground(a)
	await wait(1.6)
	var line := Image.create_empty(1600, 900 * 2, false, Image.FORMAT_RGB8)
	for row in 2:
		var middle := at + Vector3(0.3, 1.0, -3.8)
		cam.fov = 62.0
		cam.look_at_from_position(middle + Vector3(0, 1.0, [5.6, 20.0][row]), middle)
		cam.current = true
		for a in wave:
			a.set_process(false)
			a.call("_set_fade", 0.0)
		await wait(0.3)
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		shot.resize(1600, 900)
		line.blit_rect(shot, Rect2i(0, 0, 1600, 900), Vector2i(0, row * 900))
	line.save_png(base + "_line.png")
	var faces := Image.create_empty(cell.x * 5, cell.y / 2 * 2, false, Image.FORMAT_RGB8)
	for i in wave.size():
		for other in wave.size(): # one at a time: nobody's shoulder in the next one's face
			wave[other].visible = other == i
		var face := await _frame_of(cam, wave[i], 0, cell)
		faces.blit_rect(face, Rect2i(0, cell.y / 4, cell.x, cell.y / 2), Vector2i(i % 5 * cell.x, i / 5 * cell.y / 2))
	faces.save_png(base + "_faces.png")
	quit()


## On his feet on the ground: actors are stood up here a little above it, and without their physics they would hang there.
func _ground(a: Node3D) -> void:
	a.global_position.y = (load("res://ai/ai_util.gd") as GDScript).call("ground_y", crowd, a.global_position)
	a.reset_physics_interpolation()


func _stand(a: Node3D) -> void:
	a.rotation.y = PI + 0.15
	a.set_physics_process(false)
	_ground(a)
	await wait(1.6)


## Column 0 the face from 2 m, 1 all of him from 6 m, 2 from 20 m, pixel for pixel blown up.
func _frame_of(cam: Camera3D, a: Node3D, col: int, cell: Vector2i) -> Image:
	var h := a.get("vis") as Humanoid
	var middle := a.global_position + Vector3.UP * (1.1 if a.get("variant") == "rider" else 0.95)
	if col == 0:
		middle = h.global_transform * h.bone_position("head") + Vector3.UP * 0.05
	cam.fov = 24.0 if col == 0 else 62.0
	cam.look_at_from_position(middle + Vector3(0, 0.1 if col == 0 else 0.45, [2.0, 6.0, 20.0][col]), middle)
	cam.current = true
	a.set_process(false) # in play he would melt this close to the lens (ai/actor.gd); here he is to be looked at
	a.call("_set_fade", 0.0)
	await wait(0.25)
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	shot.convert(Image.FORMAT_RGB8)
	var cut: Vector2i = cell / int([1, 2, 4][col])
	var on := cam.unproject_position(middle) * Vector2(shot.get_size()) / root.get_visible_rect().size # the window stretches its picture
	var part := shot.get_region(Rect2i(Vector2i(on) - cut / 2, cut))
	part.resize(cell.x, cell.y, Image.INTERPOLATE_NEAREST)
	return part
