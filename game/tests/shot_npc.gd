extends SceneTree
## Motion strips of the NPC animation at 12 fps, on a floor with 0.5 m stripes so a sliding sole shows.
##   tools/shot.sh res://tests/shot_npc.gd /abs/out/npc.png [ONLY=walk,run]
## writes <out>_<strip>.png per strip.

## A clip library with nothing in it: everything plays from the keys in poses.gd.
class NoClips:
	extends RefCounted

	func has(_id: String) -> bool:
		return false

	func clip(_id: String) -> Object:
		return null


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
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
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


func _capture(width: int, tall: int = CELL.y) -> Image:
	for n in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var full := image.get_size()
	var w := mini(full.x, int(full.y * float(width) / tall))
	image = image.get_region(Rect2i((full.x - w) / 2, 0, w, full.y))
	image.resize(width, tall, Image.INTERPOLATE_BILINEAR)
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


func _line_up(path: String, kinds: Array) -> void:
	var row: Array[Humanoid] = []
	for i in kinds.size():
		row.append(_person(kinds[i], 40 + i, Vector3((i - (kinds.size() - 1) * 0.5) * 0.95, 0, 0), PI))
	var images: Array[Image] = []
	for back in 2:
		for h in row:
			h.rotation.y = PI if back == 0 else 0.0
			for n in 60:
				_tick(h, 0.0)
		_label.text = ""
		_look(Vector3(0, 1.05, 0) if kinds.size() > 2 else Vector3(0, 1.45, 0), 0.0, 4.0, 7.6, 22.0 if kinds.size() > 2 else 9.0)
		images.append(await _capture(1600, 900))
	_sheet(images, 1, path)
	for h in row:
		h.free()


## Everything a kind can wear, on its biggest and its smallest wearer: standing, in a punch, running and
## lying, each from the front, the side and the back.
func _fitting(path: String, kind: String) -> void:
	var images: Array[Image] = []
	var done := {}
	for item: String in (Outfit.WORN[kind] as Array)[0]:
		if done.has(item) or (item == "" and (Outfit.WORN[kind] as Array)[1].is_empty()):
			continue
		done[item] = true
		for biggest: bool in [true, false]:
			var id := 0
			var size := 0.0
			for n in 400:
				var look := Outfit.pick(kind, n)
				if look.worn == item and (size == 0.0 or (float(look.tall) * float(look.wide) > size) == biggest):
					id = n
					size = float(look.tall) * float(look.wide)
			var h := _person(kind, id, Vector3.ZERO)
			for pose: String in ["stand", "punch", "run", "lie"]:
				match pose:
					"punch":
						h.play_action("punch")
					"run":
						h.revive()
					"lie":
						h.revive()
						h.play_action("fall")
				for n in {"stand": 40, "punch": 13, "run": 70, "lie": 180}[pose]:
					h.locomotion(5.0 if pose == "run" else 0.0, STEP)
					h.advance(STEP)
				var focus := h.global_transform * h.bone_position("chest") if pose == "lie" else Vector3(0, h.height * 0.74, h.bone_position("chest").z)
				for yaw: float in [180.0, 250.0, 0.0]:
					_label.text = "%s %s %s" % [kind, item, pose]
					_look(focus, yaw, 50.0 if pose == "lie" else 8.0, 3.0, 26.0)
					images.append(await _capture(300, 340))
			h.free()
	_sheet(images, 12, path)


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
	# wardrobe: eight strangers from each sculpt; classes: every enemy, front and back
	if want.call("wardrobe"):
		for kind: String in ["ped", "ped2", "ped3", "ped4", "brawler", "gunner", "rider", "brute", "thug", "enforcer"]:
			await _line_up(out + "_wardrobe_%s.png" % kind, [kind, kind, kind, kind, kind, kind, kind, kind])
	if want.call("fit"):
		for kind: String in Outfit.WORN:
			await _fitting(out + "_fit_%s.png" % kind, kind)
	# faces of eight strangers, straight on and from the side: hairlines and skin tones
	if want.call("heads"):
		for kind: String in ["ped", "ped2", "ped3", "ped4", "brawler", "gunner", "rider", "thug"]:
			var images: Array[Image] = []
			for yaw: float in [180.0, 225.0]:
				for i in 8:
					var h := _person(kind, 40 + i, Vector3.ZERO)
					for n in 30:
						_tick(h, 0.0)
					_label.text = ""
					var nose := h.skeleton.get_bone_global_pose(h.skeleton.find_bone("head")).basis.orthonormalized() * h.skeleton.get_bone_global_rest(h.skeleton.find_bone("head")).basis.orthonormalized().inverse() * Vector3.FORWARD
					_look(h.bone_position("head") + Vector3(0, 0.05, 0), yaw + rad_to_deg(atan2(-nose.x, -nose.z)), 0.0, 1.6, 13.0)
					images.append(await _capture(240, 300))
					h.free()
			_sheet(images, 8, out + "_heads_%s.png" % kind)
	# phones: filming and reading, from in front and from the side
	if want.call("phones"):
		var images: Array[Image] = []
		for act: String in ["film", "idle_phone"]:
			for yaw: float in [180.0, 235.0]:
				for kind: String in ["ped", "ped2", "ped3", "ped4"]:
					var h := _person(kind, 6, Vector3.ZERO)
					for n in 30:
						_tick(h, 0.0)
					Phone.give(h)
					h.play_action(act)
					for n in 70:
						_tick(h, 0.0)
					_label.text = act
					_look(Vector3(0, h.height * 0.72, 0), yaw, 6.0, 3.2, 28.0)
					images.append(await _capture(400, 450))
					h.free()
		_sheet(images, 8, out + "_phones.png")
	# role outlines 10 m and 70 m away in thick fog; the left half of each pair has the fog-taking shader
	if want.call("fog"):
		var air := (root.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment
		air.fog_enabled = true
		air.fog_light_color = Color(0.45, 0.5, 0.75)
		air.fog_density = 0.02
		var images: Array[Image] = []
		for far: float in [10.0, 70.0]:
			for clean: bool in [false, true]:
				var h := _person("thug", 3, Vector3.ZERO)
				h.set_archetype("brawler")
				if not clean:
					var old := Shader.new()
					old.code = Humanoid._outline_shader().code.replace(", fog_disabled", "")
					(h._mesh.material_overlay as ShaderMaterial).shader = old
				for n in 40:
					_tick(h, 0.0)
				_label.text = "%d m %s" % [far, "now" if clean else "before"]
				_look(Vector3(0, 0.95, 0), 200.0, 3.0, far, rad_to_deg(2.0 * atan(1.3 / far)))
				images.append(await _capture(500, 560))
				h.free()
		_sheet(images, 4, out + "_fog.png")
		air.fog_enabled = false
	if want.call("classes"):
		await _line_up(out + "_classes.png", ["brawler", "gunner", "rider", "brute", "thug", "enforcer", "boss"])
	if want.call("baron"):
		await _line_up(out + "_baron.png", ["boss", "boss"])
	if want.call("turn"):
		var turning := _person("ped2", 5, Vector3.ZERO)
		for n in 60:
			_tick(turning, 0.0)
		var images: Array[Image] = []
		for f in 16:
			for n in 5:
				turning.rotation.y += deg_to_rad(150.0) * STEP if f < 13 else 0.0
				_tick(turning, 0.0)
			_label.text = "turn %.2f" % (f / 12.0)
			_look(Vector3(0, 0.9, 0), 25.0, 16.0, 4.4)
			images.append(await _capture(CELL.x))
		_sheet(images, 8, out + "_turn.png")
		turning.free()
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
	if want.call("gestures"): # with the clips, then on the written keys alone
		for source: Object in [Humanoid.mocap_source, NoClips.new()]:
			Humanoid.mocap_source = source
			Humanoid._bank.clear()
			for action: String in ["point", "laugh"]:
				await _strip(out + "_%s_%s.png" % [action, "keys" if source is NoClips else "clip"], action, "thug" if action == "point" else "ped7", 1, still,
					{1: func(h: Humanoid) -> void: h.play_action(action)}, 32, 40.0)
	# the capture tool checks for this file
	Image.create_empty(8, 8, false, Image.FORMAT_RGB8).save_png(OS.get_environment("SHOT"))
	quit()
