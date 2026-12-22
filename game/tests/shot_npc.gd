extends SceneTree
## Motion strips of the NPC animation at 12 fps, on a floor with 0.5 m stripes so a sliding sole shows.
##   tools/shot.sh res://tests/shot_npc.gd /abs/out/npc.png [ONLY=walk,run]
## writes <out>_<strip>.png per strip.

const STEP := 1.0 / 60.0
const CELL := Vector2i(400, 450)

var _camera: Camera3D
var _label: Label


func _initialize() -> void:
	_run.call_deferred()


func _scene() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.22, 0.27)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.62, 0.7)
	env.environment.ambient_light_energy = 0.8
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	root.add_child(sun)
	for i in 80:
		var tile := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(12, 0.1, 0.5)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.42, 0.42, 0.46) if i % 2 == 0 else Color(0.3, 0.3, 0.34)
		box.material = mat
		tile.mesh = box
		tile.position = Vector3(0, -0.05, (i - 60) * 0.5)
		root.add_child(tile)
	_camera = Camera3D.new()
	root.add_child(_camera)
	_camera.current = true
	_label = Label.new()
	_label.position = Vector2(8, 4)
	_label.add_theme_font_size_override("font_size", 34)
	root.add_child(_label)


func _person(kind: String, seed_: int, at: Vector3, yaw: float = 0.0) -> Humanoid:
	var h := Humanoid.create(kind, seed_)
	root.add_child(h)
	h.set_process(false)
	h.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	h.position = at
	h.rotation.y = yaw
	return h


## One 60 Hz step; walkers really travel so planted feet can be judged against the stripes.
func _tick(h: Humanoid, speed: float) -> void:
	h.position += -h.basis.z.normalized() * speed * STEP
	h.locomotion(speed, STEP)
	h.advance(STEP)


func _capture(width: int) -> Image:
	for n in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var full := image.get_size()
	var w := mini(full.x, int(full.y * float(width) / CELL.y))
	image = image.get_region(Rect2i((full.x - w) / 2, 0, w, full.y))
	image.resize(width, CELL.y, Image.INTERPOLATE_BILINEAR)
	return image


func _sheet(images: Array[Image], cols: int, path: String) -> void:
	var size := images[0].get_size()
	var out := Image.create_empty(size.x * cols, size.y * ceili(images.size() / float(cols)), false, images[0].get_format())
	for i in images.size():
		out.blit_rect(images[i], Rect2i(Vector2i.ZERO, size), Vector2i(i % cols, i / cols) * size)
	out.save_png(path)


func _look(target: Vector3, yaw: float, pitch: float, distance: float, fov: float = 30.0) -> void:
	_camera.fov = fov
	var dir := Basis.from_euler(Vector3(deg_to_rad(-pitch), deg_to_rad(yaw), 0)) * Vector3.BACK
	_camera.position = target + dir * distance
	_camera.look_at(target)


## `events` maps a frame index to a Callable run before it; `speed` is a Callable(time).
func _strip(path: String, title: String, kind: String, seed_: int, speed: Callable, events: Dictionary, frames: int, view: float = 90.0, warm: float = 1.0) -> void:
	var h := _person(kind, seed_, Vector3.ZERO)
	for n in int(warm * 60.0):
		_tick(h, speed.call(0.0))
	var images: Array[Image] = []
	var time := 0.0
	for f in frames:
		if events.has(f):
			(events[f] as Callable).call(h)
		for n in 5:
			_tick(h, speed.call(time))
			time += STEP
		_label.text = "%s %.2f" % [title, time]
		_look(h.position * Vector3(1, 0, 1) + Vector3(0, 0.9, 0), view, 8.0, 4.4)
		images.append(await _capture(CELL.x))
	_sheet(images, 8, path)
	h.free()


func _run() -> void:
	var out := OS.get_environment("SHOT").get_basename()
	var only := OS.get_environment("ONLY")
	var want := func(n: String) -> bool: return only == "" or n in only.split(",")
	root.size = Vector2i(1600, 900)
	_scene()
	var still := func(_t: float) -> float: return 0.0
	if want.call("crowd"):
		var crowd: Array[Humanoid] = []
		var kinds := ["ped", "ped2", "thug", "ped3", "enforcer", "ped4", "brawler", "ped"]
		for i in kinds.size():
			crowd.append(_person(kinds[i], 100 + i, Vector3((i - 3.5) * 0.8, 0, (i % 2) * -0.9), PI + sin(i * 2.3) * 0.5))
		for i in [2, 5]:
			crowd[i].play_action("idle_phone")
		var images: Array[Image] = []
		for f in 16:
			for n in (5 if f > 0 else 90):
				for h in crowd:
					_tick(h, 0.0)
			_label.text = "idle %.2f" % (f / 12.0)
			_look(Vector3(0, 0.95, -0.4), 0.0, 9.0, 8.5, 34.0)
			images.append(await _capture(1600 * CELL.y / 900))
		_sheet(images, 2, out + "_crowd.png")
		for h in crowd:
			h.free()
	var walk := func(_t: float) -> float: return 1.35
	var run := func(_t: float) -> float: return 5.0
	if want.call("walk"):
		await _strip(out + "_walk.png", "walk", "ped", 0, walk, {}, 16)
		await _strip(out + "_walk_front.png", "walk", "thug", 1, walk, {}, 8, 160.0)
	if want.call("run"):
		await _strip(out + "_run.png", "run", "thug", 2, run, {}, 16)
		await _strip(out + "_run_front.png", "run", "enforcer", 3, run, {}, 8, 160.0)
	if want.call("start"):
		var go := func(t: float) -> float: return 0.0 if t < 0.25 or t > 1.6 else 3.0
		await _strip(out + "_startstop.png", "start-stop", "ped2", 4, go, {}, 32, 90.0, 0.5)
	var punch := func(h: Humanoid) -> void: h.play_action("punch")
	if want.call("punch"):
		await _strip(out + "_punch.png", "punch combo", "thug", 0, still, {1: punch, 8: punch, 15: punch}, 24, 70.0)
		await _strip(out + "_punch_move.png", "punch moving", "thug", 1, walk, {2: punch}, 16, 70.0)
	if want.call("hit"):
		await _strip(out + "_hit.png", "hit", "thug", 0, still, {1: func(h: Humanoid) -> void: h.play_action("hit"),
			11: func(h: Humanoid) -> void: h.play_action("hit_l"), 21: func(h: Humanoid) -> void: h.play_action("stagger")}, 40, 55.0)
	if want.call("fall"):
		await _strip(out + "_fall.png", "fall", "thug", 0, still, {1: func(h: Humanoid) -> void: h.ragdoll_launch(Vector3(0, 4.0, 3.5))}, 24, 90.0)
		var down := func(h: Humanoid) -> void:
			h.play_action("fall")
			for n in 180:
				h.advance(STEP)
		await _strip(out + "_getup.png", "get-up", "thug", 0, still, {0: down, 3: func(h: Humanoid) -> void: h.play_action("getup")}, 24, 70.0)
	if want.call("acts"):
		for action: String in ["taunt", "cheer", "lean", "crossed", "film", "shoot", "cower", "dodge", "dive", "smoke", "spray", "tumble", "kick", "block"]:
			var h := _person("ped", 7, Vector3.ZERO)
			for n in 60:
				_tick(h, 0.0)
			h.play_action(action)
			var images: Array[Image] = []
			var span: float = Poses.CLIPS.get(action, {}).get("dur", Poses.ACTIONS.get(action, {}).get("dur", 1.6))
			for f in 8:
				for n in int(span * 60.0 / 8.0):
					_tick(h, 0.0)
				_label.text = "%s %d" % [action, f]
				_look(h.position * Vector3(1, 0, 1) + Vector3(0, 0.9, 0), 40.0, 8.0, 4.6)
				images.append(await _capture(CELL.x))
			_sheet(images, 8, out + "_act_%s.png" % action)
			h.free()
	# the capture tool checks for this file
	Image.create_empty(8, 8, false, Image.FORMAT_RGB8).save_png(OS.get_environment("SHOT"))
	quit()
