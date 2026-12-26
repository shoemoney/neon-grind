extends SceneTree
## Contact sheet of rider poses. tools/shot.sh res://tests/shot_rider.gd out.png
##   [MODE=sheet|face|chars|back|motion|strip] [YAW=deg] [ONLY=a,b]
## MODE=strip drives the real Skater on the test park and writes one 6x2 film strip per move to OUTDIR,
## seen from the chase camera (VIEW=side for profile).


class MockSkater extends Node3D:
	signal ollied(power: float)
	signal landed(impact: float)
	var state := 0
	var velocity := Vector3(0, 0, -6)
	var speed := 6.0
	var up_normal := Vector3.UP
	var heading := Vector3.FORWARD
	var air_time := 0.0
	var air_height := 0.0
	var switch_stance := false
	var crouch := 0.0
	var lean := 0.0
	var balance := 0.0
	var flip_t := 0.0
	var flip_kind := ""
	var flip_axis := Vector3.BACK
	var flip_board := 1.0
	var plant_kind := ""
	var plant_t := 0.0
	var spin_deg := 0.0
	var grab_kind := ""
	var grind_kind := ""
	var push_phase := 0.0
	var bail_t := 0.0
	var step_lag := 0.0
	var bail_reason := ""
	var reach_t := 0.0
	var reach_kind := ""
	var _rail_offset := Vector3.ZERO
	var _rail_blend := 0.0
	var _rail_blend_time := 0.07
	var attacking_t := 0.0
	var body_spin_deg := 0.0
	var body_varial_t := 0.0
	var flow := 0
	var acid_drop := false
	var manual_kind := ""
	var skitch_target: Node3D = null
	var slide_angle := 0.0
	var _skitch_tail := 2.3
	var rail: Rail = null
	var _rail_d := 0.0
	var _rail_speed := 0.0
	var grind_dir := 1.0

	## The road under him lies at 0, as Skater._cast would find it.
	func _cast(from: Vector3, to: Vector3) -> Dictionary:
		if from.z > wall_z and to.z < wall_z:
			var p := from.lerp(to, (from.z - wall_z) / (from.z - to.z))
			return {"position": p, "normal": Vector3.BACK}
		if absf(from.y - to.y) < 2.0:
			return {}
		return {"position": Vector3(from.x, step_high if from.z > step_z else 0.0, from.z)}

	var wall_z := -INF ## a wall across his way
	var posts: Array = [] ## as the city keeps them: x, foot, z, radius
	var step_high := 0.0 ## a ledge under him as far as step_z
	var step_z := 0.0

	func reset() -> void:
		rail = null
		state = 0
		velocity = Vector3(0, 0, -6)
		up_normal = Vector3.UP
		switch_stance = false
		crouch = 0.0
		lean = 0.0
		balance = 0.0
		flip_t = 0.0
		flip_kind = ""
		step_lag = 0.0
		flip_board = 1.0
		plant_kind = ""
		plant_t = 0.0
		spin_deg = 0.0
		grab_kind = ""
		grind_kind = ""
		push_phase = 0.0
		attacking_t = 0.0
		bail_reason = ""
		reach_t = 0.0
		reach_kind = ""
		step_high = 0.0
		wall_z = -INF
		posts = []
		_rail_offset = Vector3.ZERO
		_rail_blend = 0.0
		body_varial_t = 0.0
		slide_angle = 0.0
		speed = 6.0
		flow = 0


# label, vars, options
const SHOTS: Array = [
	["ride", {}, {}],
	["crouch", {"crouch": 1.0}, {}],
	["carve", {"lean": 1.0}, {}],
	["push plant", {"push_phase": 0.3}, {}],
	["push swing", {"push_phase": 0.82}, {}],
	["pop", {"state": 1, "crouch": 0.2}, {"ollie": 5}],
	["air", {"state": 1}, {"y": 0.7}],
	["kickflip", {"state": 1, "flip_kind": "kickflip", "flip_t": 0.38}, {"y": 0.7}],
	["indy", {"state": 1, "grab_kind": "indy"}, {"y": 0.7}],
	["melon", {"state": 1, "grab_kind": "melon"}, {"y": 0.7}],
	["nosegrab", {"state": 1, "grab_kind": "nosegrab"}, {"y": 0.7}],
	["method", {"state": 1, "grab_kind": "method"}, {"y": 0.7}],
	["50-50", {"state": 2, "grind_kind": "50-50", "balance": 0.4}, {"y": 0.3}],
	["boardslide", {"state": 2, "grind_kind": "boardslide"}, {"y": 0.3, "turn": 90.0}],
	["nosegrind", {"state": 2, "grind_kind": "nosegrind"}, {"y": 0.3}],
	["manual", {"state": 3}, {}],
	["wallride", {"state": 4, "up_normal": Vector3(0.94, 0.34, 0)}, {"y": 0.6}],
	["skitch", {"state": 5}, {}],
	["bash", {"attacking_t": 0.52}, {}],
	["bail", {"state": 6}, {"frames": 22}],
	["switch", {"switch_stance": true}, {}],
	["varial", {"state": 1, "body_varial_t": 0.4}, {"y": 0.7}],
	["nose stall", {"state": 2, "grind_kind": "nose_stall"}, {"y": 0.3}],
	["tweaked indy", {"state": 1, "grab_kind": "indy_tweak"}, {"y": 0.7}],
	["flow 3", {"flow": 3}, {}],
]

var _camera: Camera3D
var _label: Label


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_build_studio()
	var mode := OS.get_environment("MODE")
	var sheet: Image
	match mode:
		"face":
			sheet = await _face()
		"back":
			sheet = await _back()
		"cast":
			sheet = await _cast()
		"npc":
			sheet = await _npc()
		"strip":
			sheet = await _strips()
		"grabs":
			sheet = await _grab_sheet()
		"motion":
			sheet = await _motion()
		"chars":
			sheet = await _chars()
		_:
			sheet = await _sheet()
	sheet.save_png(OS.get_environment("SHOT"))
	quit()


func _build_studio() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.17, 0.19, 0.24)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.72)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.3
	world.environment = env
	root.add_child(world)
	# key, fill, rim
	for light: Array in [[Vector3(-38, 55, 0), 1.0, Color(1.0, 0.95, 0.9)], [Vector3(-12, 130, 0), 0.4, Color(0.7, 0.8, 1.0)], [Vector3(-25, -120, 0), 0.9, Color(0.5, 0.75, 1.0)]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = light[0]
		sun.light_energy = light[1]
		sun.light_color = light[2]
		root.add_child(sun)
	var key: DirectionalLight3D = root.get_child(root.get_child_count() - 3)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 12.0
	key.shadow_bias = 0.03
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.23, 0.27)
	mat.roughness = 0.8
	var tile := Image.create(64, 64, false, Image.FORMAT_RGB8)
	tile.fill(Color.WHITE)
	for i in 64:
		tile.set_pixel(i, 0, Color(0.6, 0.6, 0.6))
		tile.set_pixel(0, i, Color(0.6, 0.6, 0.6))
	mat.albedo_texture = ImageTexture.create_from_image(tile)
	mat.uv1_scale = Vector3(400, 400, 1)
	plane.material = mat
	floor_mesh.mesh = plane
	root.add_child(floor_mesh)
	_camera = Camera3D.new()
	_camera.fov = 30.0
	root.add_child(_camera)
	_camera.make_current()
	_label = Label.new()
	_label.position = Vector2(16, 8)
	_label.add_theme_font_size_override("font_size", 40)
	root.add_child(_label)


func _look(target: Vector3, yaw: float, pitch: float, dist: float) -> void:
	var dir := Vector3(sin(deg_to_rad(yaw)) * cos(deg_to_rad(pitch)), sin(deg_to_rad(pitch)), -cos(deg_to_rad(yaw)) * cos(deg_to_rad(pitch)))
	_camera.position = target + dir * dist
	_camera.look_at(target)


func _capture(cell: int) -> Image:
	for n in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var side := mini(img.get_width(), img.get_height())
	img = img.get_region(Rect2i((img.get_width() - side) / 2, (img.get_height() - side) / 2, side, side))
	img.resize(cell, cell, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	return img


const CELL := 330

## A square around the rider cut from the real chase view, so size on screen is the game's.
func _capture_on(camera: Camera3D, at: Vector3) -> Image:
	for n in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	# unprojected positions are in the stretched viewport, not window pixels
	var centre := camera.unproject_position(at) * (Vector2(img.get_size()) / root.get_visible_rect().size)
	var side := int(img.get_height() * 0.52)
	var x := clampi(int(centre.x) - side / 2, 0, img.get_width() - side)
	var y := clampi(int(centre.y) - side / 2, 0, img.get_height() - side)
	img = img.get_region(Rect2i(x, y, side, side))
	img.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	return img


func _grid(images: Array[Image], columns: int) -> Image:
	var w := images[0].get_width()
	var h := images[0].get_height()
	var sheet := Image.create(w * columns, h * ceili(images.size() / float(columns)), false, Image.FORMAT_RGB8)
	for i in images.size():
		sheet.blit_rect(images[i], Rect2i(0, 0, w, h), Vector2i(i % columns * w, i / columns * h))
	return sheet


func _pose(rider: RiderVisual, mock: MockSkater, vars: Dictionary, options: Dictionary) -> void:
	mock.reset()
	mock.position.y = options.get("y", 0.0)
	mock.rotation_degrees.y = options.get("turn", 0.0)
	# settle in a plain stance first, then enter the pose
	for n in 30:
		rider.step(1.0 / 60.0)
	for key: String in vars:
		mock.set(key, vars[key])
	if options.has("ollie"):
		mock.ollied.emit(1.0)
		for n in int(options.ollie):
			rider.step(1.0 / 60.0)
		return
	for n in int(options.get("frames", 75)):
		rider.step(1.0 / 60.0)


func _sheet() -> Image:
	var mock := MockSkater.new()
	mock.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(mock)
	var only := OS.get_environment("ONLY")
	var yaw := float(OS.get_environment("YAW")) if OS.has_environment("YAW") else 62.0
	var images: Array[Image] = []
	for shot: Array in SHOTS:
		if only != "" and not String(shot[0]) in only.split(","):
			continue
		var rider := RiderVisual.new()
		root.add_child(rider)
		rider.setup(mock)
		rider.set_process(false)
		if OS.has_environment("GLOW"):
			rider.set_glow(Color(OS.get_environment("GLOW")))
		_pose(rider, mock, shot[1], shot[2])
		_label.text = shot[0]
		var height: float = shot[2].get("y", 0.0)
		_look(Vector3(0, 0.85 + height * 0.9, 0), yaw, 9.0, 4.3)
		images.append(await _capture(int(OS.get_environment("CELL")) if OS.has_environment("CELL") else 400))
		rider.free()
	return _grid(images, mini(5, images.size()))


func _face() -> Image:
	var h := Humanoid.create("hero")
	root.add_child(h)
	h.set_process(false)
	if not OS.has_environment("RAW"):
		RiderVisual.dress(h)
	for n in 60:
		h.advance(1.0 / 60.0)
	var images: Array[Image] = []
	for view: Array in [[0.0, 1.69, 0.85, "face"], [35.0, 1.69, 0.85, "three-quarter"], [90.0, 1.69, 0.85, "side"], [180.0, 1.69, 0.85, "behind"],
			[0.0, 0.95, 4.0, "body"], [20.0, 1.3, 1.3, "chest"], [-55.0, 1.0, 1.1, "chrome arm"], [25.0, 0.5, 1.6, "legs and shoes"]]:
		_label.text = view[3]
		_look(Vector3(0, view[1], 0), view[0], 3.0, view[2])
		images.append(await _capture(800))
	return _grid(images, 4)


# move -> start, speed, frame times, and [time, held actions] / [time, call] script
const STRIPS: Dictionary = {
	"ride": {"z": 70.0, "v": 9.0, "from": 0.3, "to": 2.2, "input": [[0.0, {}]]},
	"push": {"z": 60.0, "v": 0.6, "from": 0.04, "to": 0.66, "input": [[0.0, {"fwd": 1.0}]]},
	"ollie": {"z": 60.0, "v": 8.0, "from": 0.5, "to": 2.1, "input": [[0.6, {"ollie": 1.0}], [1.05, {}]]},
	"ollie2": {"z": 60.0, "v": 8.0, "from": 0.5, "to": 2.1, "input": [[0.6, {"ollie": 1.0}], [1.05, {}]]},
	"ollie3": {"z": 60.0, "v": 13.0, "from": 0.5, "to": 2.1, "pop": 3, "input": [[0.6, {"ollie": 1.0}], [1.05, {}]]},
	"kickflip": {"z": 60.0, "v": 8.0, "from": 0.9, "to": 1.65, "input": [[0.4, {"ollie": 1.0}], [0.85, {}], [1.0, {"flip": 1.0}], [1.1, {}]]},
	"heelflip": {"z": 60.0, "v": 8.0, "from": 0.9, "to": 1.75, "input": [[0.4, {"ollie": 1.0}], [0.85, {}], [1.0, "flip:left"]]},
	"shove": {"z": 60.0, "v": 8.0, "from": 0.9, "to": 1.75, "input": [[0.4, {"ollie": 1.0}], [0.85, {}], [1.0, "flip:back"]]},
	"treflip": {"z": 60.0, "v": 8.0, "from": 0.9, "to": 1.75, "input": [[0.4, {"ollie": 1.0}], [0.85, {}], [0.95, "flip:fwd"]]},
	"hardflip": {"z": 60.0, "v": 8.0, "from": 0.9, "to": 1.75, "input": [[0.4, {"ollie": 1.0}], [0.85, {}], [0.95, "flip:right"]]},
	"varial": {"z": 60.0, "v": 8.0, "from": 0.9, "to": 1.75, "input": [[0.4, {"ollie": 1.0}], [0.85, {}], [1.0, "varial"]]},
	"push_fast": {"z": 60.0, "v": 6.0, "from": 0.04, "to": 1.1, "input": [[0.0, {"fwd": 1.0}]]},
	"spin360": {"z": 60.0, "v": 8.0, "pop": 3, "from": 0.8, "to": 2.05, "input": [[0.4, {"ollie": 1.0}], [0.85, {"left": 1.0}], [1.71, {}]]},
	"grind": {"z": 0.5, "v": 9.0, "from": 0.4, "to": 2.3, "input": [[0.0, {"ollie": 1.0}], [0.4, {"grind": 1.0}], [1.7, {}]]},
	"land_small": {"z": 60.0, "v": 8.0, "drop": 0.35, "from": 0.1, "to": 0.75, "input": []},
	"land_mid": {"z": 60.0, "v": 8.0, "drop": 1.6, "from": 0.25, "to": 1.0, "input": []},
	"land_big": {"z": 60.0, "v": 9.0, "drop": 4.5, "from": 0.45, "to": 1.4, "input": []},
	"bail": {"z": 60.0, "v": 9.0, "from": 0.45, "to": 2.1, "input": [[0.5, "bail"]]},
	"manual": {"z": 60.0, "v": 9.0, "from": 0.6, "to": 2.0, "input": [[0.3, {"manual": 1.0}], [0.9, {"manual": 1.0, "left": 0.6}]]},
	"carve_bash": {"z": 60.0, "v": 10.0, "from": 0.45, "to": 1.6, "input": [[0.5, {"left": 1.0}], [0.8, {"left": 1.0, "attack": 1.0}], [0.9, {"left": 1.0}], [1.4, {}]]},
	"carve_left": {"z": 60.0, "v": 10.0, "from": 0.45, "to": 1.6, "input": [[0.5, {"left": 1.0}], [1.25, {}]]},
	"carve_right": {"z": 60.0, "v": 11.0, "from": 0.45, "to": 1.6, "input": [[0.5, {"right": 1.0}], [1.25, {}]]},
	"bash": {"z": 60.0, "v": 8.0, "from": 0.45, "to": 1.15, "input": [[0.5, {"attack": 1.0}], [0.6, {}]]},
	"bash3": {"z": 60.0, "v": 8.0, "from": 0.45, "to": 2.1, "input": [[0.5, {"attack": 1.0}], [0.6, {}], [0.95, {"attack": 1.0}], [1.05, {}], [1.4, {"attack": 1.0}], [1.5, {}]]},
	"bash_switch": {"z": 60.0, "v": 8.0, "switch": true, "from": 0.45, "to": 1.6, "input": [[0.5, {"attack": 1.0}], [0.6, {}], [0.95, {"attack": 1.0}], [1.05, {}]]},
	"speed": {"z": 90.0, "v": 15.0, "from": 0.5, "to": 1.6, "input": [[0.0, {}]]},
	"celebrate_fist": {"z": 70.0, "v": 8.0, "from": 0.4, "to": 1.9, "input": [[0.45, "fist"]]},
	"celebrate_brush": {"z": 70.0, "v": 8.0, "from": 0.4, "to": 1.9, "input": [[0.45, "brush"]]},
	"celebrate_point": {"z": 70.0, "v": 8.0, "from": 0.4, "to": 1.9, "input": [[0.45, "point"]]},
	"lookback": {"z": 90.0, "v": 9.0, "heat": 2.0, "from": 2.8, "to": 4.6, "input": []},
	"idle": {"z": 60.0, "v": 0.0, "from": 0.3, "to": 7.0, "input": []},
}
## Held poses seen from the chase camera: every one must read as itself.
const POSES: Array = [
	["melon", {"state": 1, "grab_kind": "melon"}], ["indy", {"state": 1, "grab_kind": "indy"}], ["method", {"state": 1, "grab_kind": "method"}],
	["nosegrab", {"state": 1, "grab_kind": "nosegrab"}], ["tailgrab", {"state": 1, "grab_kind": "tailgrab"}], ["indy_tweak", {"state": 1, "grab_kind": "indy_tweak"}],
	["50-50", {"state": 2, "grind_kind": "50-50"}], ["nosegrind", {"state": 2, "grind_kind": "nosegrind"}], ["5-0", {"state": 2, "grind_kind": "5-0"}],
	["smith", {"state": 2, "grind_kind": "smith"}, 20.0], ["feeble", {"state": 2, "grind_kind": "feeble"}, -20.0], ["boardslide", {"state": 2, "grind_kind": "boardslide"}, 90.0],
	["payday", {"state": 2, "grind_kind": "payday"}, 90.0], ["manual", {"state": 3, "manual_kind": "manual"}], ["nose manual", {"state": 3, "manual_kind": "nose"}],
	["ride", {}], ["ride switch", {"switch_stance": true}], ["crouch", {"crouch": 1.0}],
]


## GRABSHEET: every grab and tweak at three points of a 360 (0, 120, 240 degrees), each from the chase camera and from the
## other side at the same instant. SWITCH=1 for the other stance, STILL=1 without the spin.
func _grab_sheet() -> Image:
	var mock := MockSkater.new()
	mock.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(mock)
	var images: Array[Image] = []
	_camera.fov = 30.0
	for grab: String in ["melon", "melon_tweak", "indy", "indy_tweak", "method", "method_tweak", "nosegrab", "nosegrab_tweak", "tailgrab", "tailgrab_tweak"]:
		for angle: float in [0.0, 120.0, 240.0]:
			var rider := RiderVisual.new()
			root.add_child(rider)
			rider.setup(mock)
			rider.set_process(false)
			rider._rng.seed = 7
			_camera.position = Vector3(0, 2.6, 3.6)
			_camera.look_at(Vector3(0, 1.75, 0))
			mock.reset()
			mock.switch_stance = OS.has_environment("SWITCH")
			mock.position = Vector3(0, 0.9, 0)
			var rate := 0.0 if OS.has_environment("STILL") else 360.0
			var from := angle - rate * 0.6
			mock.rotation_degrees.y = from
			for n in 40:
				rider.step(1.0 / 60.0)
			mock.state = 1
			mock.velocity = Vector3(0, 0.5, -8)
			mock.grab_kind = grab
			for n in 36:
				mock.spin_deg += -rate / 60.0
				mock.rotation_degrees.y = from + rate * (n + 1) / 60.0
				rider.step(1.0 / 60.0)
			for side in 2:
				_camera.position = Vector3(0, 2.6, 3.6) if side == 0 else Vector3(0.6, 2.2, -3.6)
				_camera.look_at(Vector3(0, 1.75, 0))
				_label.text = "%s %d %s" % [grab, int(angle), "chase" if side == 0 else "front"]
				images.append(await _capture(300))
			rider.free()
	return _grid(images, 12)


func _strips() -> Image:
	var fixture: GDScript = load("res://tests/skate_fixture.gd")
	var park: Node3D = fixture.build()
	root.add_child(park)
	var g := root.get_node("G")
	g.set("city", park)
	var rail := MeshInstance3D.new()
	var pipe := CylinderMesh.new()
	pipe.top_radius = 0.035
	pipe.bottom_radius = 0.035
	pipe.height = 18.0
	rail.mesh = pipe
	rail.rotation.x = PI * 0.5
	rail.position = Vector3(0, 0.47, -17)
	root.add_child(rail)
	var sk: CharacterBody3D = load("res://player/skater.gd").new()
	sk.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(sk)
	sk.set_physics_process(false)
	sk.set("use_virtual_input", true)
	g.set("player", sk)
	var chase: Node3D = load("res://player/camera_rig.gd").new()
	root.add_child(chase)
	chase.set_process(false)
	chase.set_physics_process(false)
	for n in 4:
		await physics_frame
	var out_dir := OS.get_environment("OUTDIR")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var side := OS.get_environment("VIEW") == "side"
	var only := OS.get_environment("ONLY")
	var last: Image
	for move: String in STRIPS:
		if only != "" and not move in only.split(","):
			continue
		var data: Dictionary = STRIPS[move]
		var rider := RiderVisual.new()
		root.add_child(rider)
		sk.set("virtual_input", {})
		g.get("upgrades")["pop"] = data.get("pop", 0)
		g.set("heat", float(data.get("heat", 0.0)))
		sk.call("teleport", Vector3(0, 0.02, data.z), Vector3.FORWARD)
		sk.set("velocity", Vector3.FORWARD * float(data.v))
		sk.set("switch_stance", data.get("switch", false))
		rider.setup(sk)
		rider.set_process(false)
		if data.has("drop"):
			sk.position.y = data.drop
			sk.call("launch", Vector3.FORWARD * float(data.v))
		chase.call("setup", sk)
		chase.call("snap")
		chase.get("camera").make_current()
		var images: Array[Image] = []
		await _capture_on(chase.get("camera"), sk.global_position) # the first frame of a new rider comes out empty
		var time := 0.0
		var shot := 0
		var sim := 0
		var fps := float(OS.get_environment("FPS")) if OS.has_environment("FPS") else 24.0
		var count := mini(int(ceil((float(data.to) - float(data.from)) * fps)) + 1, 48)
		var rate := maxf(1.0 / fps, (float(data.to) - float(data.from)) / 47.0)
		if OS.has_environment("FRAMES"):
			count = int(OS.get_environment("FRAMES"))
		while shot < count:
			for entry: Array in data.input:
				if time >= float(entry[0]) and time - 1.0 / 120.0 < float(entry[0]):
					if entry[1] is String:
						if entry[1] == "bail":
							sk.call("force_bail", "strip")
						elif (entry[1] as String).begins_with("flip:"):
							sk.call("_start_flip_key", (entry[1] as String).trim_prefix("flip:"))
						elif entry[1] == "varial":
							sk.call("_start_varial")
						elif entry[1] == "bank":
							g.emit_signal("combo_banked", 12000, "strip")
						else:
							rider.play_gesture(entry[1])
					else:
						sk.set("virtual_input", entry[1])
			sk.call("step", 1.0 / 120.0)
			rider.step(1.0 / 120.0)
			if not side:
				chase.call("_process", 1.0 / 120.0)
			time += 1.0 / 120.0
			sim += 1
			if sim == 12:
				chase.set("_dist", 4.6) # the rig eases in from a wall probe after a teleport
			if time >= float(data.from) + shot * rate:
				shot += 1
				if side:
					var view: Camera3D = chase.get("camera")
					view.fov = 40.0
					view.global_position = sk.global_position + Vector3(5.0, 1.2, 0.0)
					view.look_at(sk.global_position + Vector3.UP * 0.9)
				_label.text = "%s %.2fs" % [move, time]
				images.append(await _capture_on(chase.get("camera"), sk.global_position + Vector3.UP * 0.95))
		print(move, " frames ", images.size())
		last = _grid(images, 6 if OS.has_environment("FRAMES") else 6)
		last.save_png("%s/%s.png" % [out_dir, move])
		rider.free()
	_camera.make_current()
	rail.visible = false
	if only == "" or "poses" in only.split(","):
		var mock := MockSkater.new()
		mock.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		root.add_child(mock)
		var images: Array[Image] = []
		for shape: Array in POSES:
			var rider := RiderVisual.new()
			root.add_child(rider)
			rider.setup(mock)
			rider.set_process(false)
			_pose(rider, mock, shape[1], {"y": 0.9 if int(shape[1].get("state", 0)) in [1, 2] else 0.0, "turn": shape[2] if shape.size() > 2 else 0.0})
			_label.text = shape[0]
			_camera.fov = 34.0
			var back := Vector3(1, 0, 0) if side else Vector3(0, 0, 1)
			var focus := Vector3(0, mock.position.y + 0.85, 0)
			_camera.position = focus + back * 4.2 + Vector3.UP * 1.0
			_camera.look_at(focus)
			images.append(await _capture(330))
			rider.free()
		last = _grid(images, 6)
		last.save_png("%s/poses.png" % out_dir)
	return last


## The gameplay side: backs of the hero and a thug, relaxed and hunched.
func _back() -> Image:
	var images: Array[Image] = []
	for kind: String in ["hero", "thug"]:
		var h := Humanoid.create(kind)
		root.add_child(h)
		h.set_process(false)
		for n in (0 if OS.has_environment("REST") else 60):
			h.advance(1.0 / 60.0)
		for view: Array in [["back", 180.0, 1.2, 2.2], ["back 3/4", 145.0, 1.2, 2.6], ["far", 180.0, 0.95, 9.0]]:
			_label.text = "%s %s" % [kind, view[0]]
			_look(Vector3(0, view[2], 0), view[1], 6.0, view[3])
			images.append(await _capture(600))
		h.free()
	return _grid(images, 3)


## One row per new NPC action, eight moments each, plus the two run styles.
func _npc() -> Image:
	var images: Array[Image] = []
	var only := OS.get_environment("ONLY")
	var h := Humanoid.create(OS.get_environment("KIND") if OS.has_environment("KIND") else "thug")
	root.add_child(h)
	h.set_process(false)
	var rows := ["startle_hop", "startle_shield", "startle_clutch", "taunt", "voss_idle", "voss_point", "voss_beckon", "voss_laugh", "voss_aim", "hit_l", "hit_r", "hit_back", "stagger", "tumble", "getup", "swing_a", "swing_b", "block", "dive",
		"cheer", "film", "lean", "crossed", "crouch", "smoke", "spray", "run0", "run1"]
	for action: String in rows:
		if only != "" and not action in only.split(","):
			continue
		h.revive()
		h.position = Vector3.ZERO
		h.run_style = 1 if action == "run1" else 0
		for n in 60:
			h.locomotion(0.0, 1.0 / 60.0)
			h.advance(1.0 / 60.0)
		var run := action.begins_with("run")
		var length := 0.6
		if not run:
			h.play_action(action)
			var data: Dictionary = Poses.ACTIONS[action]
			length = data.dur if data.get("loop", false) else float(data.dur) * 1.1
			if action == "tumble" or action == "dive":
				length = float(data.dur) + 0.9
		var frame := 0
		for i in 8:
			var until := int(length * 60.0 * (i + 1) / 8.0)
			while frame < until:
				h.locomotion(5.0 if run else 0.0, 1.0 / 60.0)
				h.advance(1.0 / 60.0)
				frame += 1
			_label.text = "%s %.2f" % [action, frame / 60.0]
			_look(Vector3(0, 0.85, 0), 55.0, 10.0, 5.0)
			images.append(await _capture(250))
	h.free()
	return _grid(images, 8)


## Voss and the four thug roles, near and at 15 m.
func _cast() -> Image:
	var images: Array[Image] = []
	for view: Array in [["boss", "", 25.0, 1.05, 4.6], ["boss", "", 0.0, 1.72, 1.1], ["boss", "", 165.0, 1.05, 4.0], ["boss", "", 70.0, 1.0, 2.0],
			["thug", "brawler", 20.0, 1.0, 15.0], ["thug", "pistol", 20.0, 1.0, 15.0], ["thug", "rider", 20.0, 1.0, 15.0], ["thug", "brute", 20.0, 1.0, 15.0]]:
		var h := Humanoid.create(view[0])
		root.add_child(h)
		h.set_process(false)
		if view[1] != "":
			h.set_archetype(view[1])
		for n in 90:
			h.locomotion(2.0 if view[2] == 70.0 else 0.0, 1.0 / 60.0)
			h.advance(1.0 / 60.0)
		_label.text = "%s %s" % [view[0], view[1]]
		_camera.fov = 30.0 if view[4] < 10.0 else 14.0
		_look(Vector3(0, view[3], 0), view[2], 6.0, view[4])
		images.append(await _capture(600))
		h.free()
	return _grid(images, 4)


## Sequences: a hard landing, then a bail and the get-up.
func _motion() -> Image:
	var mock := MockSkater.new()
	mock.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(mock)
	var rider := RiderVisual.new()
	root.add_child(rider)
	rider.setup(mock)
	rider.set_process(false)
	var images: Array[Image] = []
	mock.state = 1
	mock.velocity = Vector3(0, -7, -6)
	for n in 60:
		rider.step(1.0 / 60.0)
	mock.state = 0
	mock.velocity = Vector3(0, 0, -6)
	var frame := 0
	for at: int in [2, 6, 11, 18, 40]:
		while frame < at:
			rider.step(1.0 / 60.0)
			frame += 1
		_label.text = "land +%.2fs" % (at / 60.0)
		_look(Vector3(0, 0.85, 0), 80.0, 6.0, 4.3)
		images.append(await _capture(400))
	mock.state = 6
	frame = 0
	for at: int in [8, 24, 40, 75, 82, 90, 100, 130]:
		while frame < at:
			if frame == 78:
				mock.state = 0
			rider.step(1.0 / 60.0)
			frame += 1
		_label.text = "bail +%.2fs" % (at / 60.0)
		_look(Vector3(0, 0.85, 0), 62.0, 14.0, 5.0)
		images.append(await _capture(400))
	return _grid(images, 5)


## Every character: walking, running, an action, and a deep crouch / arms-up stress pose.
func _chars() -> Image:
	var images: Array[Image] = []
	var only := OS.get_environment("ONLY")
	for kind: String in ["hero", "thug", "boss", "enforcer", "ped", "ped2"]:
		if only != "" and not kind in only.split(","):
			continue
		var h := Humanoid.create(kind)
		root.add_child(h)
		h.set_process(false)
		for test: Array in [["walk", 1.4, 41], ["run", 5.0, 37], ["punch", 0.0, 17], ["taunt", 0.0, 55], ["cower", 0.0, 60], ["shoot", 0.0, 20], ["idle_phone", 0.0, 60], ["fall", 0.0, 80]]:
			h.revive()
			if test[1] == 0.0:
				h.play_action(test[0])
			for n in int(test[2]):
				h.locomotion(test[1], 1.0 / 60.0)
				h.advance(1.0 / 60.0)
			h.locomotion(0.0, 0.0)
			_label.text = "%s %s" % [kind, test[0]]
			_look(Vector3(0, 0.9, 0), 55.0, 9.0, 4.4)
			images.append(await _capture(360))
		h.free()
	return _grid(images, 8)
