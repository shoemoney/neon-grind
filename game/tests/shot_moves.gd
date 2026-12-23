extends SceneTree
## Every bought move on the real models, 12 pictures a second, one sheet per move, on a floor with half-metre stripes.
##   tools/shot.sh res://tests/shot_moves.gd /abs/out/m.png [ONLY=chat,hug] [WIDE=1: the biggest and the smallest of the cast]
## writes <out>_<move>.png. Without the bought moves there is nothing to show.

const CELL := Vector2i(200, 214)
const CREW := ["argue", "annoyed", "story", "allgood", "pat", "watch", "beaten", "roar"]
var _camera: Camera3D
var _throne: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _scene() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.2, 0.22, 0.27)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.62, 0.7)
	env.environment.ambient_light_energy = 0.9
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.5
	sun.shadow_enabled = true
	root.add_child(sun)
	for i in 24:
		var tile := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(12, 0.1, 0.5)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.42, 0.42, 0.46) if i % 2 == 0 else Color(0.3, 0.3, 0.34)
		box.material = mat
		tile.mesh = box
		tile.position = Vector3(0, -0.05, (i - 12) * 0.5)
		root.add_child(tile)
	_camera = Camera3D.new()
	root.add_child(_camera)
	_camera.current = true


func _person(kind: String, seed_: int, at: Transform3D, tall: float = 1.0) -> Humanoid:
	var h := Humanoid.create(kind, seed_)
	root.add_child(h)
	h.set_process(false)
	h.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	h.transform = at
	h.scale = Vector3.ONE * tall
	return h


func _run() -> void:
	if not Moves.ready():
		print("no bought moves here")
		quit()
		return
	_scene()
	var out := OS.get_environment("SHOT").get_basename()
	var only := OS.get_environment("ONLY").split(",", false)
	var wide := OS.has_environment("WIDE")
	var names := PackedStringArray()
	for id in Moves.ids():
		var name := id.trim_suffix("_a")
		if not id.ends_with("_b") and (only.is_empty() or name in only):
			names.append(name)
	names.sort()
	for name in names:
		await _strip(name, "%s_%s.png" % [out, name], wide)
	var log := FileAccess.open(OS.get_environment("SHOT"), FileAccess.WRITE)
	log.store_string("done")
	quit()


func _strip(name: String, path: String, wide: bool) -> void:
	var seated := name.begins_with("sit_")
	var two := Moves.has(name + "_b")
	var people: Array[Humanoid] = []
	if seated:
		if _throne == null:
			_throne = (load("res://assets/models/throne.glb") as PackedScene).instantiate() as Node3D
			root.add_child(_throne)
			_throne.scale = Vector3.ONE * 1.25
			_throne.position.y = 0.6
		people.append(_person("boss", 7, Transform3D(Basis.IDENTITY, Vector3(0, 0.74, 0.5)), 2.15))
	else:
		var cast := ["brute", "rider"] if wide and name in CREW else (["ped13", "ped11"] if wide else (["brawler", "gunner"] if name in CREW else ["ped2", "ped12"]))
		people.append(_person(cast[0], 3, Transform3D.IDENTITY))
		if two:
			people.append(_person(cast[1], 4, Moves.spot(name, Transform3D.IDENTITY)))
	if _throne:
		_throne.visible = seated
	for h in people:
		for n in 30:
			h.advance(1.0 / 60.0)
	if two:
		Moves.pair(people[0], people[1], name, {"at": 0.0})
	else:
		Moves.play(people[0], name, {"at": 0.0})
	var beside := two and bool((Moves._index[name + "_a"] as Dictionary).side)
	var mid := Vector3(0, 0.92, 0)
	for h in people:
		mid += h.position * Vector3(1, 0, 1) / people.size()
	if seated:
		mid = Vector3(0, 2.5, 0)
		_camera.position = mid + Vector3(2.6, 0.5, -7.0)
	elif beside or not two:
		_camera.position = mid + Vector3(1.2, 0.35, -4.4)
	else:
		_camera.position = mid + Vector3(4.2, 0.35, -1.1)
	_camera.fov = 33.0 if not seated else 34.0
	_camera.look_at(mid)
	var frames := mini(ceili(Moves.length(name) * 12.0) + 6, 98)
	if seated and Moves.playing(people[0]) != "" and bool(people[0]._spec.loop):
		frames = 14
	var cols := 14
	var sheet := Image.create_empty(CELL.x * cols, CELL.y * ceili(frames / float(cols)), false, Image.FORMAT_RGB8)
	for f in frames:
		for h in people:
			for n in 5:
				h.locomotion(1.35 if name == "laugh_walk" else 0.0, 1.0 / 60.0)
				h.advance(1.0 / 60.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var w := int(image.get_height() * float(CELL.x) / CELL.y)
		image = image.get_region(Rect2i((image.get_width() - w) / 2, 0, w, image.get_height()))
		image.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
		image.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, CELL), Vector2i(f % cols, f / cols) * CELL)
	sheet.save_png(path)
	print("STRIP ", name, " ", frames)
	for h in people:
		h.free()
