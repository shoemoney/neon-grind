extends SceneTree
## tools/shot.sh res://tests/shot_city.gd out/city.png [VIEWS=a,b] [NOPARKS=1]
## Saves <out>_<view>.png per view and the last one to <out>.

const VIEWS := {
	"street": [Vector3(52.0, 1.7, 40.0), Vector3(61.0, 4.5, -40.0), 82.0],
	"alley": [Vector3(1.5, 1.8, -73.0), Vector3(-1.0, 3.0, -120.0), 85.0],
	"north": [Vector3(-14.0, 2.2, -50.0), Vector3(8.0, 9.0, -76.0), 88.0],
	"downtown": [Vector3(55.0, 1.8, -14.0), Vector3(100.0, 11.0, 14.0), 88.0],
	"crossalley": [Vector3(72.0, 1.8, 0.5), Vector3(130.0, 4.0, -0.5), 85.0],
	"west": [Vector3(-55.0, 1.8, 30.0), Vector3(-78.0, 8.0, -20.0), 88.0],
	"rim": [Vector3(-106.0, 2.4, 40.0), Vector3(-140.0, 3.0, -30.0), 85.0],
	"shop": [Vector3(-13.0, 1.7, -62.0), Vector3(-28.0, 2.6, -74.0), 80.0],
	"perimeter": [Vector3(62.0, 1.8, 120.0), Vector3(66.0, 14.0, 180.0), 88.0],
	"neonclose": [Vector3(3.5, 1.7, -80.0), Vector3(-9.0, 2.2, -92.0), 80.0],
	"sidewalk": [Vector3(68.5, 1.7, -30.0), Vector3(72.0, 1.6, 10.0), 84.0],
	"lm_north": [Vector3(0.0, 8.0, 30.0), Vector3(0.0, 46.0, -100.0), 90.0],
	"lm_south": [Vector3(0.0, 9.0, -30.0), Vector3(0.0, 46.0, 100.0), 90.0],
	"lm_east": [Vector3(-30.0, 9.0, 0.0), Vector3(100.0, 46.0, 5.0), 90.0],
	"lm_west": [Vector3(30.0, 12.0, -58.0), Vector3(-100.0, 34.0, -60.0), 90.0],
	"lm_nw": [Vector3(10.0, 9.0, 10.0), Vector3(-80.0, 58.0, -80.0), 90.0],
	"lm_ne": [Vector3(-10.0, 9.0, 10.0), Vector3(80.0, 58.0, -80.0), 90.0],
	"lm_sw": [Vector3(10.0, 9.0, -10.0), Vector3(-80.0, 52.0, 72.0), 90.0],
	"freeway": [Vector3(-108.0, 6.0, 20.0), Vector3(-200.0, 36.0, -30.0), 90.0],
	"cutind": [Vector3(-108.0, 2.5, -70.0), Vector3(-150.0, 12.0, -100.0), 90.0],
	"civic": [Vector3(52.0, 2.0, 30.0), Vector3(47.0, 3.0, 0.0), 85.0],
	"eblock": [Vector3(30.0, 6.0, -5.0), Vector3(90.0, 16.0, 0.0), 80.0],
	"wblock": [Vector3(-56.0, 3.0, 20.0), Vector3(-90.0, 14.0, -12.0), 80.0],
	"walk_w": [Vector3(-69.5, 1.7, 44.0), Vector3(-70.5, 1.6, 0.0), 80.0],
	"walk_e": [Vector3(69.6, 1.7, 14.0), Vector3(71.5, 1.8, -20.0), 85.0],
	"shopclose": [Vector3(68.5, 1.7, -16.0), Vector3(74.0, 1.9, -26.0), 75.0],
	"perimN": [Vector3(60.0, 4.0, -120.0), Vector3(80.0, 34.0, -200.0), 85.0],
	"perimE": [Vector3(110.0, 4.0, 100.0), Vector3(200.0, 34.0, 80.0), 85.0],
	"aerial": [Vector3(150.0, 120.0, 175.0), Vector3(-10.0, 0.0, -20.0), 65.0],
}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var city: Node3D = (load("res://world/city.gd") as GDScript).new()
	root.add_child(city)
	if OS.has_environment("NOPARKS"):
		var blocks: Node3D = (load("res://world/city_blocks.gd") as GDScript).new()
		city.add_child(blocks)
		blocks.call("build", city)
	else:
		city.call("build")
	if not city.has_node("SkateParks"):
		(load("res://world/ground_debug.gd") as GDScript).call("add", city)
	var look: GDScript = load("res://look/look.gd") if ResourceLoader.exists("res://look/look.gd") else null
	var has_env := false
	if look != null and look.can_instantiate():
		var l: Node = look.new()
		root.add_child(l)
		if l.has_method("set_mood"):
			l.call("set_mood", "play")
		has_env = not l.find_children("*", "WorldEnvironment", true, false).is_empty()
	if not has_env:
		_stand_in_env()
	var cam := Camera3D.new()
	cam.far = 900.0
	root.add_child(cam)
	cam.current = true
	var out := OS.get_environment("SHOT")
	var names: PackedStringArray = OS.get_environment("VIEWS").split(",") if OS.has_environment("VIEWS") else PackedStringArray(VIEWS.keys())
	for i in 50:
		await process_frame
	for n in names:
		var v: Array = VIEWS[n]
		cam.fov = v[2]
		cam.look_at_from_position(v[0], v[1])
		for i in 14:
			await process_frame
		var img := root.get_texture().get_image()
		img.save_png(out.get_basename() + "_" + n + ".png")
		img.save_png(out)
		if OS.has_environment("FPS"):
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			for i in 90:
				await process_frame
			var t0 := Time.get_ticks_usec()
			for i in 200:
				await process_frame
			print(n, " measured fps=", snappedf(200.0e6 / (Time.get_ticks_usec() - t0), 0.1))
		print(n, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " fps=", Engine.get_frames_per_second())
	quit()

## Used only while look.gd has no environment of its own.
func _stand_in_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.018, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.36, 0.62)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.05, 0.12)
	env.fog_density = 0.0035
	env.ssr_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 0.5
	moon.rotation_degrees = Vector3(-50, 35, 0)
	moon.shadow_enabled = true
	root.add_child(moon)
