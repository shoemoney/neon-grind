extends SceneTree
## Test street for the look module. tools/shot.sh res://tests/shot_look.gd <out prefix> RES=1920x1080
## Writes <prefix>_{title,play,overclock,chase,trail,vfx,mats}.png and prints GPU frame time.

var Lk: GDScript
var Fx: GDScript
var look: Node3D
var cam: Camera3D
var world: Node3D
var hero: Node3D
var sparks: GPUParticles3D
var wheel: Node3D
var rng := RandomNumberGenerator.new()

func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _box(size: Vector3, pos: Vector3, m: Variant, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = Lk.mat(m) if m is String else m
	mi.position = pos
	mi.rotation_degrees = rot
	world.add_child(mi)
	return mi

func _cyl(r: float, h: float, pos: Vector3, m: String, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	mi.mesh = c
	mi.material_override = Lk.mat(m)
	mi.position = pos
	mi.rotation_degrees = rot
	world.add_child(mi)
	return mi

func _omni(pos: Vector3, color: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.distance_fade_enabled = true
	l.distance_fade_begin = 60.0
	world.add_child(l)

func _sign(pos: Vector3, side: float, color: Color, text: String, w: float, h: float, light := true) -> void:
	var yaw := 0.0
	_box(Vector3(w, h, 0.12), pos, "metal_dark")
	var tube: Material = Lk.neon(color, 2.6)
	for e: Array in [[Vector3(w - 0.12, 0.07, 0.07), Vector3(0, h * 0.5 - 0.1, 0.1)], [Vector3(w - 0.12, 0.07, 0.07), Vector3(0, -h * 0.5 + 0.1, 0.1)], [Vector3(0.07, h - 0.2, 0.07), Vector3(w * 0.5 - 0.1, 0, 0.1)], [Vector3(0.07, h - 0.2, 0.07), Vector3(-w * 0.5 + 0.1, 0, 0.1)]]:
		_box(e[0], pos + (e[1] as Vector3), tube)
	var lab := Label3D.new()
	lab.text = text
	lab.font = load("res://assets/fonts/ChakraPetch-Bold.ttf")
	lab.font_size = 120
	lab.pixel_size = 0.006
	lab.modulate = color.lerp(Color.WHITE, 0.45) * 2.2
	lab.outline_size = 0
	lab.shaded = false
	lab.position = pos + Vector3(0, 0, 0.09)
	lab.rotation_degrees.y = yaw
	world.add_child(lab)
	if light:
		_omni(pos + Vector3(-side * 0.6, 0, 1.2), color, 2.2, 11.0)

func _car(pos: Vector3, paint: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = paint
	m.metallic = 0.7
	m.roughness = 0.12
	_box(Vector3(2.0, 0.7, 4.8), pos + Vector3(0, 0.7, 0), m)
	_box(Vector3(1.8, 0.55, 2.6), pos + Vector3(0, 1.3, -0.2), m)
	for x: float in [-0.65, 0.65]:
		_box(Vector3(0.4, 0.16, 0.05), pos + Vector3(x, 0.72, 2.42), Lk.neon(Color(1.0, 0.95, 0.85), 4.0))
		for z: float in [-1.6, 1.6]:
			_cyl(0.38, 0.3, pos + Vector3(x * 1.5, 0.38, z), "metal_dark", Vector3(0, 0, 90))

func _street() -> void:
	rng.seed = 5
	_box(Vector3(14, 1, 220), Vector3(0, -0.5, -70), "asphalt_wet")
	for z in range(0, 30):
		_box(Vector3(0.14, 0.01, 2.6), Vector3(0, 0.006, 8.0 - z * 6.0), "concrete")
	for side: float in [-1.0, 1.0]:
		_box(Vector3(5, 0.3, 220), Vector3(side * 9.5, 0.0, -70), "plaza_tile")
		_box(Vector3(0.3, 0.31, 220), Vector3(side * 7.1, 0.0, -70), "curb")
		var z := 14.0
		var i := 0 if side < 0.0 else 2
		while z > -130.0:
			var w := rng.randf_range(10.0, 18.0)
			var h := rng.randf_range(11.0, 34.0)
			var id: String = ["facade_c", "facade_b", "facade_a", "facade_d"][i % 4]
			_box(Vector3(8, h, w), Vector3(side * 16.0, h * 0.5, z - w * 0.5), id)
			_box(Vector3(8.4, 0.4, w + 0.1), Vector3(side * 16.0, h + 0.2, z - w * 0.5), "concrete_dark")
			# awning, AC units
			_box(Vector3(1.0, 0.12, w * 0.5), Vector3(side * 11.6, 3.5, z - w * 0.5), "metal_dark", Vector3(0, 0, side * 14.0))
			for k in 3:
				_box(Vector3(0.5, 0.5, 0.8), Vector3(side * 11.8, rng.randf_range(5.0, h - 1.0), z - rng.randf() * w), "metal_dark")
			z -= w + 0.4
			i += 1
	_box(Vector3(30, 46, 6), Vector3(-6, 23, -150), "facade_a")
	_box(Vector3(20, 60, 6), Vector3(24, 30, -165), "facade_d")
	# lamps
	for z: float in [2.0, -18.0, -40.0, -64.0]:
		for side: float in [-1.0, 1.0]:
			var x := side * 7.8
			var zz := z if side < 0.0 else z - 9.0
			_cyl(0.09, 6.0, Vector3(x, 3.0, zz), "metal_dark")
			_box(Vector3(1.3, 0.12, 0.2), Vector3(x - side * 0.6, 6.0, zz), "metal_dark")
			_box(Vector3(0.6, 0.08, 0.3), Vector3(x - side * 1.1, 5.92, zz), Lk.neon(Color(0.75, 0.85, 1.0), 5.0))
			var s := SpotLight3D.new()
			s.position = Vector3(x - side * 1.1, 5.8, zz)
			s.rotation_degrees.x = -90
			s.spot_range = 11.0
			s.spot_angle = 55.0
			s.light_color = Color(0.7, 0.8, 1.0)
			s.light_energy = 5.0
			s.light_volumetric_fog_energy = 2.5
			world.add_child(s)
	# signs facing the camera, hung off the facades
	var signs: Array = [[-1.0, -6.0, 5.4, "19b5ff", "SHOE\nMONEY", 2.4, 2.2], [1.0, -11.0, 4.6, "ff2e88", "NOODLE", 2.8, 0.9], [-1.0, -22.0, 7.5, "ffb020", "BAR 88", 2.6, 1.0], [1.0, -26.0, 8.0, "19ffd0", "R\nA\nM\nE\nN", 1.1, 4.2], [-1.0, -36.0, 4.4, "ff2e88", "KARAOKE", 3.2, 0.9], [1.0, -45.0, 5.0, "19b5ff", "DATA", 2.6, 1.0], [-1.0, -55.0, 9.0, "ff2e88", "N\nO\nV\nA", 1.2, 4.0], [1.0, -68.0, 10.0, "ffb020", "PAWN", 3.0, 1.2]]
	for s: Array in signs:
		var side: float = s[0]
		_sign(Vector3(side * (11.9 - float(s[5]) * 0.5), s[2], s[1]), side, Color(s[3] as String), s[4], s[5], s[6])
	_sign(Vector3(-10.4, 6.4, -12.0), -1.0, Color("19ffd0"), "D\nA\nL\nL\nA\nS", 1.3, 5.6)
	_sign(Vector3(10.2, 2.9, -20.0), 1.0, Color("ff2e88"), "ARCADE 2089", 3.4, 0.8)
	_sign(Vector3(-10.0, 2.8, -28.0), -1.0, Color("19b5ff"), "CHROME SHOP", 3.4, 0.8)
	# LCD billboard
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(5, 5)
	q.mesh = qm
	q.material_override = Lk.poster(load("res://assets/tex/logo.png"), 1.8)
	q.position = Vector3(11.9, 11.0, -16.0)
	q.rotation_degrees.y = -90
	world.add_child(q)
	_omni(Vector3(10.5, 10.0, -16.0), Color("19b5ff"), 2.0, 9.0)
	# props
	_box(Vector3(2.6, 2.6, 6.0), Vector3(-9.6, 1.45, -15.0), "container_blue", Vector3(0, 4, 0))
	_box(Vector3(2.6, 2.6, 6.0), Vector3(9.8, 1.45, -34.0), "container_rust", Vector3(0, -6, 0))
	_box(Vector3(2.4, 0.12, 3.0), Vector3(-4.6, 0.45, -9.0), "ramp_ply", Vector3(17, 0, 0))
	_box(Vector3(2.4, 0.12, 2.0), Vector3(-4.6, 0.88, -11.4), "ramp_steel")
	_box(Vector3(0.5, 0.5, 4.0), Vector3(5.4, 0.25, -8.0), "concrete")
	_box(Vector3(0.52, 0.06, 4.0), Vector3(5.4, 0.52, -8.0), "rail_metal")
	_box(Vector3(2.0, 0.7, 0.3), Vector3(6.3, 0.5, -15.0), "hazard")
	_box(Vector3(3.0, 0.02, 5.0), Vector3(9.0, 0.16, -3.0), "water")
	_cyl(0.07, 9.0, Vector3(1.7, 0.72, -4.0), "chrome", Vector3(90, 0, 0))
	_box(Vector3(0.05, 0.05, 9.0), Vector3(1.7, 0.6, -4.0), Lk.neon(Color("19b5ff"), 3.0))
	for z: float in [-0.5, -4.0, -7.5]:
		_cyl(0.05, 0.72, Vector3(1.7, 0.36, z), "rail_metal")
	_car(Vector3(-3.4, 0, -24), Color(0.28, 0.01, 0.03))
	_car(Vector3(3.6, 0, -42), Color(0.02, 0.025, 0.04))

func _capsule(r: float, h: float, pos: Vector3, m: Material, parent: Node3D, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	mi.mesh = c
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)

func _hero() -> void:
	hero = Node3D.new()
	hero.position = Vector3(1.7, 0.95, -1.6)
	world.add_child(hero)
	var jacket := StandardMaterial3D.new()
	jacket.albedo_color = Color(0.025, 0.027, 0.035)
	jacket.roughness = 0.4
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.62, 0.4, 0.32)
	skin.roughness = 0.45
	_capsule(0.24, 0.75, Vector3(0, 0.9, 0), jacket, hero)
	_capsule(0.14, 0.32, Vector3(0, 1.45, 0), skin, hero)
	for x: float in [-0.17, 0.17]:
		_capsule(0.1, 0.75, Vector3(x, 0.32, 0), jacket, hero, Vector3(0, 0, x * -90.0))
		_capsule(0.07, 0.7, Vector3(x * 2.6, 0.95, 0), jacket, hero, Vector3(0, 0, x * 260.0))
		_capsule(0.015, 0.6, Vector3(x * 1.2, 0.95, 0.22), Lk.neon(Color("19b5ff"), 2.5), hero)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.24, 0.05, 0.85)
	board.mesh = bm
	board.material_override = Lk.mat("metal_dark")
	board.position = Vector3(0, -0.09, 0)
	hero.add_child(board)
	wheel = Node3D.new()
	wheel.position = Vector3(0, -0.14, 0.4)
	hero.add_child(wheel)
	for x: float in [-0.13, 0.13]:
		for z: float in [-0.3, 0.3]:
			_capsule(0.045, 0.09, Vector3(x, -0.15, z), Lk.neon(Color("19b5ff"), 3.0), hero, Vector3(0, 0, 90))
	Lk.hero_light(hero)
	sparks = Fx.sparks(wheel, Color(1.0, 0.55, 0.12))

func _wait(n: int) -> void:
	for i in n:
		await process_frame

func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("SHOT") + "_" + tag + ".png")

func _measure(tag: String) -> void:
	var vp := root.get_viewport_rid()
	var total := 0.0
	var worst := 0.0
	# A covered or sleeping screen throttles presentation and the GPU clocks down, inflating
	# timings. Drawing back to back without presenting keeps it at working clocks.
	for i in 200:
		RenderingServer.force_draw(false, 1.0 / 60.0)
	for i in 90:
		RenderingServer.force_draw(false, 1.0 / 60.0)
		var t := RenderingServer.viewport_get_measured_render_time_gpu(vp)
		total += t
		worst = maxf(worst, t)
	print("GPU %-10s avg %.2f ms  max %.2f ms  size %s  draws %d" % [tag, total / 90.0, worst, root.get_texture().get_size(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])

## Cost of each feature, found by switching it off: PERF=1
func _perf() -> void:
	var e: Environment = look.get("environment")
	var moon: DirectionalLight3D = look.get("moon")
	await _measure("full")
	var facades: Array = []
	var road: Array = []
	for c in world.get_children():
		if c is MeshInstance3D and c.material_override is ShaderMaterial:
			var path: String = c.material_override.shader.resource_path
			if path.contains("facade"):
				facades.append([c, c.material_override])
			if path.contains("asphalt") or path.contains("slab"):
				road.append([c, c.material_override])
	var flat := StandardMaterial3D.new()
	flat.albedo_color = Color(0.05, 0.05, 0.06)
	for set_: Array in [["facade_flat", facades], ["road_flat", road]]:
		for f: Array in set_[1]:
			f[0].material_override = flat
		await _measure("-" + set_[0])
		for f: Array in set_[1]:
			f[0].material_override = f[1]
	for prop: String in ["ssr_enabled", "ssao_enabled", "volumetric_fog_enabled", "glow_enabled"]:
		e.set(prop, false)
		await _measure("-" + prop)
		e.set(prop, true)
	moon.shadow_enabled = false
	await _measure("-moonshadow")
	moon.shadow_enabled = true
	(look.get("rain") as Node3D).visible = false
	await _measure("-rain")
	(look.get("rain") as Node3D).visible = true
	for c in look.get_children():
		if c is CanvasLayer:
			c.visible = false
			await _measure("-post")
			c.visible = true
	root.scaling_3d_scale = 0.5
	await _measure("half res")

func _run() -> void:
	Lk = load("res://look/look.gd")
	Fx = load("res://look/vfx.gd")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	if OS.has_environment("QUALITY"):
		(root.get_node("G").get("settings") as Dictionary)["quality"] = int(OS.get_environment("QUALITY"))
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	look = Lk.new()
	world.add_child(look)
	_street()
	_hero()
	cam = Camera3D.new()
	cam.fov = 66.0
	world.add_child(cam)
	cam.look_at_from_position(Vector3(-0.9, 2.5, 3.6), Vector3(0.9, 2.0, -6.0))
	cam.current = true
	var trail: Node3D = Fx.trail(wheel, Color("19b5ff"), 0.22, 0.45)
	sparks.emitting = true
	look.set_speed(0.25)
	await _wait(20)
	if OS.has_environment("PERF"):
		await _perf()
		quit()
		return
	for off: String in OS.get_environment("OFF").split(",", false):
		(look.get("environment") as Environment).set(off + "_enabled", false)
	if OS.has_environment("PUDDLE"):
		(Lk.mat("asphalt_wet") as ShaderMaterial).set_shader_parameter("puddle_amount", float(OS.get_environment("PUDDLE")))
	var only := OS.get_environment("ONLY")
	for mood: String in ["title", "play", "overclock", "chase", "boss"]:
		if only != "" and not only.contains(mood):
			continue
		look.set_mood(mood, 0.2)
		await _wait(80)
		# lay a fresh trail behind the board, as if grinding forward
		for i in 24:
			hero.position.z = -0.4 - i * 0.05
			await process_frame
		await _measure(mood)
		await _save(mood)
	look.set_mood("play", 0.1)
	if only == "" or only.contains("trail"):
		# carve sideways off the rail so the ribbon shows, with the damage edge pulse
		sparks.emitting = false
		await _wait(20)
		for i in 40:
			hero.position = Vector3(1.7 - i * 0.1, 0.95, -1.6 - sin(i * 0.16) * 1.6)
			await process_frame
		look.flash_damage()
		await process_frame
		await _save("trail")
		hero.position = Vector3(1.7, 0.95, -1.6)
	trail.set("active", false)
	sparks.emitting = false
	if only == "" or only.contains("vfx"):
		await _wait(30)
		Fx.burst(Vector3(-3.0, 1.2, -9.0), "explosion")
		Fx.burst(Vector3(3.6, 1.0, -5.0), "coin")
		Fx.burst(Vector3(0.0, 0.1, -4.0), "land")
		Fx.burst(Vector3(5.0, 1.2, -5.0), "cash")
		Fx.burst(Vector3(-2.0, 1.2, -4.5), "spray")
		Fx.burst(Vector3(1.0, 1.8, -5.0), "hit")
		await create_timer(0.2).timeout
		await _save("vfx")
		await create_timer(3.0).timeout
		# close-ups at playing distance: star hit, coins, bills, splash ring, powerslide spray
		var fan: GPUParticles3D = Fx.spray_emitter(world, 260, 0.6, 0.55)
		fan.global_position = Vector3(3.0, 0.05, -2.2)
		fan.rotation.y = -PI * 0.5
		fan.emitting = true
		await create_timer(0.7).timeout
		Fx.burst(Vector3(0.2, 1.2, -1.6), "coin")
		Fx.burst(Vector3(-1.4, 1.2, -1.6), "cash")
		Fx.burst(Vector3(-1.0, 0.05, -2.8), "land")
		Fx.burst(Vector3(1.2, 1.5, -1.0), "hit")
		await process_frame
		await _save("vfx_close")
		fan.queue_free()
		await create_timer(3.0).timeout
	if only == "" or only.contains("mats"):
		# material board: every id on a sphere over a tiled floor
		world.position = Vector3.ZERO
		# soft studio key so surfaces can be judged
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-30.0, 30.0, 0.0)
		key.light_energy = 1.4
		world.add_child(key)
		var i := 0
		for id: String in Lk.MATERIAL_IDS:
			var mi := MeshInstance3D.new()
			var s := SphereMesh.new()
			s.radius = 0.55
			s.height = 1.1
			mi.mesh = s
			mi.material_override = Lk.mat(id)
			mi.position = Vector3((i % 9 - 4) * 1.35, 9.9 - (i / 9) * 1.35, 0.0)
			world.add_child(mi)
			i += 1
		cam.fov = 40.0
		cam.look_at_from_position(Vector3(0, 8.6, 14.5), Vector3(0, 8.6, 0))
		await _wait(40)
		await _save("mats")
	quit()
