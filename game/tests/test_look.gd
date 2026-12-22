extends SceneTree
## Headless: every contract material id resolves and every look shader compiles.

var _fails := 0

func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("FAIL ", what)

func _run() -> void:
	var look_script: GDScript = load("res://look/look.gd")
	var vfx: GDScript = load("res://look/vfx.gd")
	_check(look_script != null and look_script.can_instantiate(), "look.gd loads")
	_check(vfx != null and vfx.can_instantiate(), "vfx.gd loads")

	var dir := "res://look/shaders/"
	var count := 0
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gdshader"):
			var s: Shader = load(dir + file)
			# a shader that fails to compile reports no uniforms (every look shader declares some)
			_check(not s.get_shader_uniform_list().is_empty(), "shader compiles: " + file)
			count += 1
	print("shaders checked: ", count)

	for id: String in look_script.MATERIAL_IDS:
		var m: Material = look_script.mat(id)
		_check(m != null, "material " + id)
		if m is ShaderMaterial:
			_check(not (m as ShaderMaterial).shader.get_shader_uniform_list().is_empty(), "shader of " + id)
		_check(look_script.mat(id) == m, "material cached " + id)
	print("materials checked: ", look_script.MATERIAL_IDS.size())
	_check(look_script.neon(Color.RED, 2.0) != null, "neon")
	_check(look_script.poster(null, 1.0) != null, "poster")
	_check(look_script.rim_material(Color.RED) != null, "rim material")

	var look: Node3D = look_script.new()
	root.add_child(look)
	# a script that fails to load inside _ready would otherwise only print an error
	for file in ["look.gd", "vfx.gd", "rain.gd", "rider_fx.gd", "police.gd", "hero_light.gd", "city_pass.gd", "characters.gd"]:
		_check((load("res://look/" + file) as GDScript).can_instantiate(), "script compiles: " + file)
	for mood: String in look_script.MOODS:
		look.set_mood(mood, 0.01)
	look.set_speed(1.0)
	look._on_boss("BOSS", 1.0)
	_check(look.mood == "boss", "boss bar switches the mood")
	look._on_boss("BOSS", -1.0)
	look._on_hp(50.0, 100.0)
	look._on_hp(51.0, 100.0)
	look._damage = 0.0
	look.flash_damage()
	_check(look._damage == 0.0, "healing does not pulse red")
	look.flash_damage()
	_check(look._damage > 0.0, "damage pulses")
	var holder := Node3D.new()
	root.add_child(holder)
	look_script.hero_light(holder)
	var sp: GPUParticles3D = vfx.sparks(holder, Color.ORANGE)
	sp.emitting = true
	_check(vfx.trail(holder, Color.CYAN, 0.1, 0.3) != null, "trail")
	for kind: String in ["land", "coin", "explosion", "hit", "bail_dust", "ricochet", "cash", "spray", "shockwave"]:
		vfx.burst(Vector3.ZERO, kind)
	for i in 10:
		holder.position.x += 0.3
		await process_frame
	print("test_look: ", "OK" if _fails == 0 else "%d FAILURES" % _fails)
	quit(1 if _fails > 0 else 0)
