extends SceneTree
## tools/shot.sh res://tests/shot_districts.gd out/d.png [VIEWS=a,b] [MS=1]
## The places a reviewer names, from the height of the chase camera: <out>_<view>.png. MS=1 also prints the GPU time of each.

const VIEWS := {
	"yard_in": [Vector3(114.0, 2.9, 137.6), Vector3(113.0, 1.3, 154.0), 80.0],
	"yard_in2": [Vector3(123.6, 2.9, 139.0), Vector3(106.0, 1.2, 153.0), 80.0],
	"yard_in3": [Vector3(104.0, 2.7, 146.0), Vector3(124.0, 1.4, 143.0), 80.0],
	"yard_wall": [Vector3(112.0, 2.4, 142.0), Vector3(126.0, 1.6, 145.0), 80.0],
	"yard_wall2": [Vector3(115.0, 2.4, 146.0), Vector3(104.0, 1.6, 136.0), 80.0],
	"yard_out": [Vector3(94.0, 2.6, 98.0), Vector3(136.0, 4.0, 122.0), 80.0],
	"plaza": [Vector3(-10.0, 2.6, 30.0), Vector3(-2.0, 8.0, -30.0), 80.0],
	"mega": [Vector3(151.0, 19.6, -84.0), Vector3(100.0, 5.0, -84.0), 80.0],
	"cut": [Vector3(-117.0, -0.4, -22.0), Vector3(-138.0, 1.0, -44.0), 80.0],
	"freight": [Vector3(-126.0, 0.6, 6.0), Vector3(-143.0, 4.6, -10.0), 80.0],
	"heights": [Vector3(57.0, 2.6, -8.0), Vector3(62.0, 9.0, -48.0), 80.0],
	"heights_park": [Vector3(90.0, 3.2, -75.0), Vector3(122.0, 0.5, -124.0), 80.0],
	"wall": [Vector3(-120.5, -1.6, -28.0), Vector3(-112.0, -1.2, -44.0), 80.0],
	"ride_w": [Vector3(-131.0, -1.6, 12.0), Vector3(-139.0, -2.0, -2.0), 80.0],
	"ride_e": [Vector3(-119.0, -1.6, -40.0), Vector3(-111.0, -2.0, -26.0), 80.0],
	# what the testers of round 12 named
	"q_north": [Vector3(142.0, 2.8, -163.5), Vector3(126.0, 1.2, -160.5), 75.0],
	"q_north2": [Vector3(134.0, 2.6, -161.5), Vector3(116.0, 1.2, -160.0), 75.0],
	"q_tester": [Vector3(117.7, 4.0, -150.0), Vector3(117.7, 1.5, -165.0), 80.0],
	"q_hq_east": [Vector3(27.0, 2.6, 139.0), Vector3(20.0, 2.8, 151.0), 80.0],
	"q_hq_in": [Vector3(-4.0, 2.8, 142.0), Vector3(3.0, 3.6, 157.0), 80.0],
	"k0": [Vector3(57.0, 2.2, 30.0), Vector3(49.0, 1.6, 39.0), 80.0],
	"k1": [Vector3(-30.0, 2.2, 57.0), Vector3(-39.0, 1.6, 49.0), 80.0],
	"k2": [Vector3(-57.0, 2.2, -30.0), Vector3(-49.0, 1.6, -39.0), 80.0],
	"k3": [Vector3(30.0, 2.2, -57.0), Vector3(39.0, 1.6, -49.0), 80.0],
	"q_yard": [Vector3(137.0, 6.8, 108.0), Vector3(141.5, 5.4, 100.0), 80.0],
	"q_scaffold": [Vector3(88.0, 2.6, -70.0), Vector3(97.0, 1.0, -79.0), 80.0],
	"q_trees": [Vector3(-19.0, 2.4, 22.0), Vector3(-14.0, 1.2, 33.0), 75.0],
	"q_pipe": [Vector3(-120.5, -2.8, 84.0), Vector3(-120.5, -4.2, 52.0), 80.0],
	"q_bar": [Vector3(-43.0, 3.2, 20.0), Vector3(-47.0, 2.2, -4.0), 80.0],
	"south": [Vector3(0.0, 3.0, 4.0), Vector3(0.0, 30.0, 100.0), 80.0],
	"row": [Vector3(1.5, 2.6, -80.0), Vector3(-1.0, 4.0, -120.0), 80.0],
}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var city: Node3D = (load("res://world/city.gd") as GDScript).new()
	root.add_child(city)
	city.call("build")
	var l: Node = (load("res://look/look.gd") as GDScript).new()
	root.add_child(l)
	l.call("set_mood", "play")
	var cam := Camera3D.new()
	cam.far = 900.0
	root.add_child(cam)
	cam.current = true
	var out := OS.get_environment("SHOT")
	var names: PackedStringArray = OS.get_environment("VIEWS").split(",") if OS.has_environment("VIEWS") else PackedStringArray(VIEWS.keys())
	for i in 90:
		await process_frame
	var timed := OS.has_environment("MS")
	if timed:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for n in names:
		var v: Array = VIEWS[n]
		cam.fov = v[2]
		cam.look_at_from_position(v[0], v[1])
		for i in (300 if timed else 30):
			await process_frame
		if timed:
			# the tenth percentile: what the frame costs when nothing else is on the card
			var ms := PackedFloat32Array()
			for i in 400:
				await process_frame
				ms.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			ms.sort()
			print("MS ", n, " ", snappedf(ms[40], 0.01), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		var img := root.get_texture().get_image()
		img.save_png(out.get_basename() + "_" + n + ".png")
		img.save_png(out)
	quit()
