extends SceneTree
## SCRIPT=res://tests/film_skyline.gd tools/film.sh out.mp4, one second a view: the buildings round the skate spots,
## from the height of the chase camera. SCENES = view names of shot_districts.gd (default: LOOK below).

const LOOK: Array[String] = ["plaza", "row", "heights", "windows", "upper", "cut", "south", "yard_out", "freight", "mega"]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var views: Dictionary = (load("res://tests/shot_districts.gd") as GDScript).get_script_constant_map().VIEWS
	var city: Node3D = (load("res://world/city.gd") as GDScript).new()
	root.add_child(city)
	city.call("build")
	var look: Node = (load("res://look/look.gd") as GDScript).new()
	root.add_child(look)
	look.call("set_mood", "play")
	var cam := Camera3D.new()
	cam.far = 900.0
	root.add_child(cam)
	cam.current = true
	for i in 40:
		await process_frame
	var names: PackedStringArray = OS.get_environment("SCENES").split(",", false)
	if names.is_empty():
		names = PackedStringArray(LOOK)
	var t0 := Engine.get_process_frames()
	print("FILM cut=%.2f" % (t0 / 60.0))
	for n in names:
		var v: Array = views[n]
		cam.fov = v[2]
		cam.look_at_from_position(v[0], v[1])
		print("FILM scene=%s start=%.2f" % [n, (Engine.get_process_frames() - t0) / 60.0])
		for i in 60:
			await process_frame
	quit()
