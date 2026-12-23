extends SceneTree
## Faces from close by, on an empty stage lit like a street at night (no game world: ready in seconds).
##   KIND=boss|hero SHOT=/abs/out.png godot --path . --script res://tests/shot_face.gd [STRIP=life|talk|blink|bail|crowd|fur|hands] [FAR=6]
## Without STRIP: a sheet of expressions at 1 m, from the front and from the side. With it: 12 frames a second.

const NIGHT := Color("0b1020")
var _cam := Camera3D.new()
var _h: Humanoid
var _sheet: Array[Image] = []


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


func _go() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NIGHT
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("8fa3d8")
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	root.add_child(env)
	_light(Vector3(-28, 145, 0), Color("ffe2c4"), 1.7)
	_light(Vector3(-20, -60, 0), Color("ff5fae"), 0.7)
	root.msaa_3d = Viewport.MSAA_4X
	var kind := OS.get_environment("KIND")
	_h = Humanoid.create(kind, 7)
	root.add_child(_h)
	if kind == "hero":
		HeroBody.dress(_h)
	_h.set_process(false)
	root.add_child(_cam)
	_cam.current = true
	var far := float(OS.get_environment("FAR")) if OS.has_environment("FAR") else 1.0
	_cam.fov = 15.0 if far < 2.0 else 24.0 / far
	for i in 30:
		_h.advance(1.0 / 60.0)
	var strip := OS.get_environment("STRIP")
	if strip == "crowd": # who blinks: every kind as he is, below him with his lids held shut
		await _crowd()
		_save(17)
		return
	if strip == "hands": # his two hands from the back and from the thumb's side, open to closed
		await _hands()
		_save(4)
		return
	if strip == "fur":
		for row: Array in [[0.0, 0.5], [0.9, 0.5], [2.6, 0.6], [0.4, 1.6]]:
			await _shoot(func() -> void: pass, row[0], row[1] / 0.28 if row[1] > 1.0 else 1.0, 0.0)
		_save(4)
		return
	if strip != "":
		await _strip(strip, far)
		_save(8)
		return
	# name, gaze, lids, brows, mouth, jaw, seen from the side
	for row: Array in [
		["rest", Vector2.ZERO, 0.0, 0.0, 0.0, 0.0, 0.0], ["left", Vector2(28, 0), 0.0, 0.0, 0.0, 0.0, 0.0], ["right down", Vector2(-24, -16), 0.0, 0.0, 0.0, 0.0, 0.0],
		["up wide", Vector2(0, 14), -0.4, 1.0, 0.0, 0.0, 0.0], ["half", Vector2.ZERO, 0.5, 0.0, 0.0, 0.0, 0.0], ["shut", Vector2.ZERO, 1.0, 0.0, 0.0, 0.0, 0.0],
		["anger", Vector2.ZERO, 0.3, -1.0, -1.0, 0.0, 0.0], ["smile", Vector2.ZERO, 0.0, 0.3, 1.0, 0.0, 0.0], ["grin", Vector2.ZERO, 0.1, 0.35, 1.0, 0.18, 0.0],
		["shout", Vector2.ZERO, 0.0, 0.5, 0.0, 1.0, 0.0], ["grimace", Vector2.ZERO, 0.5, -0.9, -0.75, 0.32, 0.0], ["talk", Vector2(10, 0), 0.0, 0.2, 0.0, 0.45, 0.0],
		["rest side", Vector2.ZERO, 0.0, 0.0, 0.0, 0.0, 0.8], ["grin side", Vector2(-20, 0), 0.1, 0.35, 1.0, 0.2, 0.8], ["shout side", Vector2.ZERO, 0.0, 0.5, 0.0, 1.0, -0.8], ["shut side", Vector2.ZERO, 1.0, 0.0, 0.0, 0.0, -0.8]]:
		await _shoot(func() -> void:
			_h.set_gaze(row[1].x, row[1].y)
			_h.set_lids(row[2])
			_h.set_brows(row[3], row[3])
			_h.set_mouth(row[4])
			_h.set_jaw(row[5]), float(row[6]), far, 0.0)
	_save(4)


func _hands() -> void:
	var sk := _h.skeleton
	for left: bool in [true, false]:
		for from: float in [0.0, 1.0]:
			for grip: float in [0.0, 0.25, 0.55, 1.0]:
				HeroBody.pose_hands(sk, grip, grip)
				await process_frame
				var side := "L" if left else "R"
				var root_ := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_middle_a." + side)).origin
				var tip := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_middle_b." + side)).origin
				var near := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_index_a." + side)).origin
				var far := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_pinky_a." + side)).origin
				var back := (near - far).cross(tip - root_).normalized() * (1.0 if left else -1.0)
				var eye := back.lerp((near - far).normalized(), from * 0.8).normalized()
				_cam.fov = 22.0
				_cam.look_at_from_position(root_ + eye * 0.7, root_, (root_ - tip).normalized())
				await process_frame
				await RenderingServer.frame_post_draw
				var shot := root.get_texture().get_image()
				var w := shot.get_height()
				shot = shot.get_region(Rect2i((shot.get_width() - w) / 2, 0, w, w))
				shot.convert(Image.FORMAT_RGB8)
				shot.resize(500, 500)
				_sheet.append(shot)


func _crowd() -> void:
	_h.visible = false
	var kinds := ["ped", "ped2", "ped3", "ped4", "ped5", "ped6", "ped7", "ped8", "ped9", "ped10", "ped11", "ped12", "ped13", "brawler", "gunner", "brute", "rider"]
	var all: Array[Humanoid] = []
	for i in kinds.size():
		var h := Humanoid.create(kinds[i], 3)
		root.add_child(h)
		h.set_process(false)
		h.position = Vector3(4.0 * (i + 1), 0, 0)
		for item in h._worn:
			item.visible = false
		h.advance(1.0 / 60.0)
		all.append(h)
	var open: Array[Image] = []
	var shut: Array[Image] = []
	for h in all:
		_h = h
		await _shoot(func() -> void: pass, 0.0, 1.0, 0.0)
		open.append(_sheet.pop_back())
		(h._mesh.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("blinks", -1.0)
		await _shoot(func() -> void: pass, 0.0, 1.0, 0.0)
		shut.append(_sheet.pop_back())
	_sheet = open + shut


func _strip(what: String, far: float) -> void:
	seed(4)
	var t := 0.0
	for i in 32:
		if what == "blink" and i == 2:
			_h.blink()
		if what == "bail" and i == 3:
			_h.feel("grimace", 0.9)
		if what == "bail" and i == 18:
			_h.feel("grin", 0.8)
		var open := clampf(absf(sin(t * 9.0)) * (0.55 + 0.45 * sin(t * 2.3)), 0.0, 1.0)
		await _shoot(func() -> void:
			if what == "talk":
				_h.set_jaw(open * 0.7), 0.35, far, 1.0 / 12.0)
		t += 1.0 / 12.0


func _shoot(pose: Callable, side: float, far: float, dt: float) -> void:
	for i in maxi(1, roundi(dt * 60.0)):
		pose.call()
		_h.advance(1.0 / 60.0 if dt > 0.0 else 0.0001)
		if i == 0 or dt <= 0.0:
			pose.call()
	await process_frame
	var sk := _h.skeleton
	var i := sk.find_bone("head")
	var at := sk.global_transform * sk.get_bone_global_pose(i).origin
	var face := (sk.global_basis * sk.get_bone_global_pose(i).basis * sk.get_bone_global_rest(i).basis.inverse()).orthonormalized()
	at += face * Vector3(0, 0.035 if _h.kind == "hero" else 0.015, -0.06)
	_cam.look_at_from_position(at + face * Vector3(sin(side), 0.0, -cos(side)) * far, at)
	for n in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	var w := shot.get_height()
	shot = shot.get_region(Rect2i((shot.get_width() - w) / 2, 0, w, w))
	shot.convert(Image.FORMAT_RGB8)
	_sheet.append(shot)


func _save(wide: int) -> void:
	var w := _sheet[0].get_width()
	var out := Image.create_empty(w * wide, w * ceili(_sheet.size() / float(wide)), false, Image.FORMAT_RGB8)
	for i in _sheet.size():
		out.blit_rect(_sheet[i], Rect2i(0, 0, w, w), Vector2i(i % wide, i / wide) * w)
	out.save_png(OS.get_environment("SHOT"))
	quit()
