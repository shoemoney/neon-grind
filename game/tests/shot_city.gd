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
	"arenaN": [Vector3(98.0, 8.0, -128.0), Vector3(90.0, 26.0, -200.0), 80.0],
	"arenaE": [Vector3(94.0, 8.0, -138.0), Vector3(200.0, 30.0, -130.0), 85.0],
	"r_north": [Vector3(-2.0, 3.2, 40.0), Vector3(1.0, 17.0, -60.0), 78.0],
	"r_east": [Vector3(-22.0, 3.4, -18.0), Vector3(60.0, 17.0, 14.0), 78.0],
	"r_west": [Vector3(6.0, 3.4, 14.0), Vector3(-60.0, 17.0, -40.0), 78.0],
	"r_mega": [Vector3(17.0, 16.0, 128.0), Vector3(12.0, 12.0, 40.0), 78.0],
	"r_yard": [Vector3(98.0, 3.4, 104.0), Vector3(150.0, 20.0, 180.0), 78.0],
	"r_boss": [Vector3(110.0, 9.0, -112.0), Vector3(20.0, 22.0, -60.0), 78.0],
	"r_cut": [Vector3(-113.0, 1.4, 26.0), Vector3(-101.0, 2.4, 14.0), 78.0],
	"r_cutwide": [Vector3(-116.0, 2.6, 0.0), Vector3(-100.0, 3.0, 1.0), 82.0],
	"r_rim2": [Vector3(-109.0, 1.8, -86.0), Vector3(-104.0, 1.8, -120.0), 80.0],
	"r_bank": [Vector3(-122.0, 1.6, -8.0), Vector3(-144.0, 4.0, -22.0), 80.0],
	"row_in": [Vector3(1.5, 1.8, -66.0), Vector3(-1.0, 9.0, -120.0), 82.0],
	"row_out": [Vector3(-2.0, 1.8, -150.0), Vector3(1.0, 9.0, -90.0), 82.0],
	"row_roof": [Vector3(26.0, 7.8, -84.0), Vector3(30.0, 11.0, -130.0), 82.0],
	"row_street": [Vector3(62.0, 2.0, -84.0), Vector3(48.0, 12.0, -130.0), 82.0],
	"r_rim": [Vector3(-107.5, 1.9, 44.0), Vector3(-105.5, 2.2, 0.0), 78.0],
	"r_southwest": [Vector3(10.0, 4.0, -20.0), Vector3(-90.0, 24.0, 90.0), 78.0],
	"freight": [Vector3(-138.0, 2.2, 1.0), Vector3(-144.0, 4.8, -9.0), 80.0],
	"gate_far": [Vector3(3.0, 1.8, -50.0), Vector3(0.0, 5.0, -74.0), 70.0],
	"walk_e2": [Vector3(69.4, 1.7, 44.0), Vector3(70.5, 1.6, 10.0), 80.0],
	# one look at each district from a board, for the signs-off test (NOSIGNS=1)
	"d_plaza": [Vector3(4.0, 2.2, 6.0), Vector3(8.0, 24.0, 120.0), 80.0],
	"d_row": [Vector3(1.0, 1.8, -86.0), Vector3(-1.0, 11.0, -140.0), 80.0],
	"d_cut": [Vector3(-108.4, 1.9, 24.0), Vector3(-118.0, 9.0, -30.0), 80.0],
	"d_yard": [Vector3(98.0, 2.2, 104.0), Vector3(150.0, 20.0, 180.0), 80.0],
	"d_heights": [Vector3(94.0, 8.0, -138.0), Vector3(200.0, 30.0, -130.0), 80.0],
	# the places of the round 3 stills, and what its judges named
	"v_yard": [Vector3(112.0, 2.4, 105.0), Vector3(113.0, 5.0, 140.0), 80.0],
	"v_yard2": [Vector3(94.0, 2.3, 98.0), Vector3(136.0, 5.0, 122.0), 80.0],
	"v_plaza": [Vector3(-10.0, 2.6, 30.0), Vector3(-2.0, 8.0, -30.0), 80.0],
	"v_plaza2": [Vector3(-34.0, 3.2, 34.0), Vector3(20.0, 9.0, -20.0), 80.0],
	"v_statue": [Vector3(3.0, 2.8, -11.0), Vector3(0.0, 4.0, 0.0), 70.0],
	"v_mega": [Vector3(150.0, 19.6, -84.0), Vector3(100.0, 5.0, -84.0), 80.0],
	"v_land": [Vector3(84.0, 5.6, -78.0), Vector3(112.0, 6.0, -125.0), 80.0],
	"v_deck": [Vector3(166.0, 24.0, -70.0), Vector3(148.0, 15.0, -88.0), 75.0],
	"v_cut": [Vector3(-117.0, -0.6, -22.0), Vector3(-138.0, 1.0, -44.0), 80.0],
	"v_cut2": [Vector3(-124.0, -2.2, 46.0), Vector3(-126.0, -2.5, -10.0), 80.0],
	"v_shops": [Vector3(-119.0, 0.6, -20.0), Vector3(-103.0, 3.4, -28.0), 80.0],
	"v_boss": [Vector3(98.0, 8.6, -122.0), Vector3(86.0, 20.0, -200.0), 78.0],
	"v_boss2": [Vector3(114.0, 8.6, -142.0), Vector3(50.0, 16.0, -112.0), 78.0],
	"v_arena": [Vector3(98.0, 17.0, -113.0), Vector3(98.0, 6.0, -137.0), 68.0],
	"v_pad": [Vector3(158.5, 18.2, -89.5), Vector3(149.0, 16.0, -81.0), 80.0],
	"v_arena2": [Vector3(98.0, 7.8, -139.0), Vector3(116.0, 6.4, -124.0), 78.0],
	"v_under": [Vector3(112.0, 2.4, -76.0), Vector3(134.0, 1.0, -98.0), 80.0],
	"v_bank": [Vector3(118.0, 2.6, -84.0), Vector3(112.0, 1.2, -110.0), 80.0],
	"v_rowe": [Vector3(48.5, 1.8, -154.0), Vector3(48.0, 3.2, -90.0), 82.0],
	"v_roww": [Vector3(-48.5, 1.8, -154.0), Vector3(-48.0, 3.2, -90.0), 82.0],
	"v_dump": [Vector3(90.6, 1.6, -0.8), Vector3(88.0, 0.9, -4.0), 65.0],
	# close up, from a board: walls, wood, ground and shopfronts within ten metres
	"w_wall": [Vector3(112.6, 1.7, 107.5), Vector3(122.2, 2.0, 113.5), 78.0],
	"w_wall2": [Vector3(119.6, 1.5, 102.5), Vector3(121.6, 1.9, 122.0), 78.0],
	"w_wall3": [Vector3(116.4, 1.5, 105.0), Vector3(122.2, 2.1, 101.5), 80.0],
	"w_wall4": [Vector3(117.0, 1.6, 122.0), Vector3(122.2, 2.0, 119.0), 80.0],
	"w_east": [Vector3(148.0, 1.7, 118.0), Vector3(141.8, 2.0, 108.0), 80.0],
	"w_south": [Vector3(108.0, 1.7, 159.0), Vector3(118.0, 2.0, 156.0), 84.0],
	"w_cont": [Vector3(111.0, 1.6, 93.5), Vector3(121.5, 1.6, 84.5), 80.0],
	"w_house": [Vector3(114.0, 1.7, 127.5), Vector3(107.0, 2.0, 137.0), 80.0],
	"w_cut": [Vector3(-120.5, -1.6, -28.0), Vector3(-112.0, -1.2, -44.0), 78.0],
	"w_cut2": [Vector3(-127.0, -1.8, 20.0), Vector3(-137.0, -1.0, 6.0), 80.0],
	"w_gate": [Vector3(4.0, 2.0, -96.0), Vector3(0.0, 5.0, -73.0), 72.0],
	"w_drop": [Vector3(151.5, 18.4, -83.0), Vector3(138.0, 12.0, -84.0), 78.0],
	"w_ply": [Vector3(139.0, 13.9, -82.4), Vector3(131.0, 8.4, -84.5), 78.0],
	"w_quarter": [Vector3(98.5, 1.5, -82.0), Vector3(90.0, 2.2, -85.0), 78.0],
	"w_box": [Vector3(98.4, 1.15, 104.6), Vector3(103.0, 0.7, 106.4), 78.0],
	"w_lot": [Vector3(112.0, 2.6, -99.5), Vector3(72.0, 0.5, -84.0), 80.0],
	"w_shops": [Vector3(-108.5, 1.5, -10.0), Vector3(-102.0, 2.0, -20.0), 80.0],
	"w_shops2": [Vector3(66.0, 1.5, -12.0), Vector3(73.0, 2.0, -24.0), 80.0],
	"w_floor": [Vector3(-14.0, 1.3, 26.0), Vector3(-6.0, 0.2, 16.0), 78.0],
	"w_gatein": [Vector3(3.0, 1.8, -92.0), Vector3(0.0, 5.6, -73.0), 60.0],
	"w_rim": [Vector3(-111.0, 1.6, -36.0), Vector3(-103.0, 2.0, -22.0), 80.0],
	"w_rim2": [Vector3(-107.0, 1.6, 34.0), Vector3(-102.0, 1.8, 20.0), 80.0],
	"w_east2": [Vector3(66.5, 1.6, 34.0), Vector3(73.0, 1.9, 22.0), 80.0],
	"w_strip": [Vector3(134.0, 2.6, -79.6), Vector3(150.0, 0.6, -75.0), 80.0],
	"w_strip2": [Vector3(158.0, 3.2, -73.0), Vector3(120.0, 0.0, -76.0), 80.0],
	"x_end": [Vector3(125.7, 3.0, 126.3), Vector3(121.0, 1.4, 122.2), 78.0],
	"x_end2": [Vector3(121.9, 2.7, 122.4), Vector3(120.4, 1.6, 126.4), 78.0],
	"x_half": [Vector3(130.2, 2.6, 124.4), Vector3(129.6, 1.7, 115.0), 78.0],
	"x_half2": [Vector3(134.0, 2.4, 104.0), Vector3(137.0, 1.7, 112.0), 78.0],
	"x_quarter": [Vector3(107.0, 2.2, -84.5), Vector3(90.0, 3.0, -83.0), 78.0],
	"x_lens": [Vector3(125.6, 1.5, 116.5), Vector3(124.0, 1.8, 112.5), 78.0],
	"x_sky_yard": [Vector3(132.0, 2.8, 121.0), Vector3(130.0, 12.0, 60.0), 78.0],
	"x_sky_heights": [Vector3(110.0, 8.4, -118.0), Vector3(60.0, 14.0, -190.0), 78.0],
	"x_sky_plaza": [Vector3(8.0, 2.6, 24.0), Vector3(0.0, 16.0, -80.0), 78.0],
	"x_sky_south": [Vector3(0.0, 2.6, 30.0), Vector3(40.0, 20.0, 150.0), 78.0],
	"x_tree": [Vector3(-6.0, 2.0, 27.5), Vector3(-10.5, 2.6, 22.5), 70.0],
	"x_tree2": [Vector3(51.5, 2.0, 30.0), Vector3(56.0, 2.4, 24.0), 75.0],
	"x_lotn": [Vector3(126.0, 2.4, 76.0), Vector3(146.0, 0.4, 81.0), 80.0],
	"x_ne": [Vector3(22.0, 2.4, -12.0), Vector3(36.0, 0.3, -22.0), 80.0],
	"x_nw": [Vector3(-22.5, 2.4, -22.5), Vector3(-40.0, 0.3, -18.5), 80.0],
	"x_se": [Vector3(20.0, 2.4, 11.5), Vector3(36.0, 0.3, 15.5), 80.0],
	"x_row41": [Vector3(-21.0, 2.2, -38.0), Vector3(-34.0, 0.6, -42.0), 80.0],
	"x_yardfloor": [Vector3(114.0, 2.4, 95.0), Vector3(120.0, 0.0, 108.0), 80.0],
	"x_back": [Vector3(89.5, 2.2, -92.0), Vector3(78.0, 0.4, -84.0), 80.0],
	"x_fill": [Vector3(130.4, 1.7, 112.5), Vector3(124.4, 1.9, 111.5), 78.0], # the half-pipe wall and nothing else, for timing
	"w_top": [Vector3(114.0, 62.0, -86.0), Vector3(114.0, 0.0, -86.5), 72.0],
	"w_duel": [Vector3(98.0, 8.4, -127.5), Vector3(98.0, 6.2, -139.0), 78.0],
	"aerial": [Vector3(150.0, 120.0, 175.0), Vector3(-10.0, 0.0, -20.0), 65.0],
}

const SPOTS: Array[Vector3] = [Vector3(0, 2, 38), Vector3(-125, -2, 60), Vector3(0, 2, -74), Vector3(17, 2, 116), Vector3(60, 9, 0), Vector3(-60, 2, 60), Vector3(100, 8, -100), Vector3(100, 2, 100), Vector3(-69, 2, 40), Vector3(69, 2, 14), Vector3(98, 8, -138), Vector3(52, 2, 40)]

func _initialize() -> void:
	_run.call_deferred()

## PLAY=1: the whole game running (crowd, traffic, hero), worst of 8 headings from street spots, and what each system costs there.
func _play_census() -> void:
	change_scene_to_file("res://main.tscn")
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	var main := current_scene
	root.get_node("G").set("missions_done", {"m1": true})
	await main.call("_on_start", false)
	for i in 240:
		await process_frame
	var cam := Camera3D.new()
	cam.far = 900.0
	cam.fov = 78.0
	root.add_child(cam)
	paused = true
	var worst := 0
	var total := 0
	var shots := 0
	var where := Vector3.ZERO
	var look_to := Vector3.ZERO
	for p in SPOTS:
		var here := 0
		for k in 8:
			var a := TAU * k / 8.0
			var to := p + Vector3(sin(a), 0.1, cos(a))
			cam.look_at_from_position(p, to)
			cam.make_current()
			var d := await _draws()
			total += d
			shots += 1
			here = maxi(here, d)
			if d > worst:
				worst = d
				where = p
				look_to = to
		print("  play spot ", p, " ", here)
	print("PLAY SWEEP worst ", worst, " at ", where, " toward ", look_to - where, " mean ", total / shots)
	cam.look_at_from_position(where, look_to)
	cam.make_current()
	for id: String in ["city", "crowd", "traffic", "visual", "look", "hud"]:
		var node: Object = main.get(id)
		if node == null or not (node is Node3D or node is CanvasLayer):
			continue
		var parts: Array = [node] if id != "city" else [node, (node as Node).get_node("CityBlocks"), (node as Node).get_node("SkateParks")]
		for part: Object in parts:
			part.set("visible", false)
			print("  without ", id, "/", (part as Node).name, ": ", await _draws())
			part.set("visible", true)
	quit()

func _draws() -> int:
	for i in 3:
		await process_frame
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)

func _run() -> void:
	if OS.has_environment("PLAY"):
		await _play_census()
		return
	if OS.has_environment("NOSIGNS"):
		(load("res://world/signs.gd") as GDScript).set("mute", true)
	var city: Node3D = (load("res://world/city.gd") as GDScript).new()
	root.add_child(city)
	if OS.has_environment("NOPARKS"):
		var blocks: Node3D = (load("res://world/city_blocks.gd") as GDScript).new()
		city.add_child(blocks)
		blocks.call("build", city)
	else:
		city.call("build")
	if not city.has_node("SkateParks"):
		(load("res://tests/ground_debug.gd") as GDScript).call("add", city)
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
	if OS.has_environment("NOSIGNS"):
		_hide_words(city)
	var out := OS.get_environment("SHOT")
	var names: PackedStringArray = OS.get_environment("VIEWS").split(",") if OS.has_environment("VIEWS") else PackedStringArray(VIEWS.keys())
	for i in 50:
		await process_frame
	if OS.has_environment("SWEEP"):
		await _sweep(cam)
		quit()
		return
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
			RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
			var ms := PackedFloat32Array()
			for i in 60:
				await process_frame
				ms.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			ms.sort()
			var wall := PackedFloat32Array()
			for i in 90:
				var from := Time.get_ticks_usec()
				await process_frame
				wall.append((Time.get_ticks_usec() - from) / 1000.0)
			wall.sort()
			print(n, " frame ms median=", snappedf(wall[45], 0.01))
			print(n, " gpu ms median=", snappedf(ms[30], 0.01), " best=", snappedf(ms[3], 0.01))
		print(n, " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " fps=", Engine.get_frames_per_second())
	quit()

## Signs-off: what the parks and the spray cans write as well.
func _hide_words(city: Node3D) -> void:
	for l: Node in city.find_children("*", "Label3D", true, false):
		(l as Label3D).visible = false
	for quad: MeshInstance3D in city.get_node("CityBlocks").get("_tag_nodes"):
		quad.visible = false
	var clear := StandardMaterial3D.new()
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.albedo_color = Color(0, 0, 0, 0)
	for node: Node in city.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i in (mi.mesh.get_surface_count() if mi.mesh != null else 0):
			var m := mi.get_active_material(i)
			var tex: Texture2D = null
			if m is BaseMaterial3D:
				tex = (m as BaseMaterial3D).albedo_texture
			elif m is ShaderMaterial and (m as ShaderMaterial).get_shader_parameter("tex") is Texture2D:
				tex = (m as ShaderMaterial).get_shader_parameter("tex")
			if tex != null and (tex.resource_path.contains("/ads/") or tex.resource_path.contains("logo")):
				mi.set_surface_override_material(i, clear)

## Draw-call sweep: worst of 8 headings from street spots. SWEEP=1, with NOPARKS=1 for the city alone.
func _sweep(cam: Camera3D) -> void:
	var worst := 0
	var total := 0
	var prims := 0
	var at := ""
	cam.fov = 85.0
	for p in SPOTS:
		var here := 0
		for k in 8:
			var a := TAU * k / 8.0
			cam.look_at_from_position(p, p + Vector3(sin(a), 0.1, cos(a)))
			for i in 3:
				await process_frame
			var d := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			prims = maxi(prims, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			here = maxi(here, d)
			total += d
			if d > worst:
				worst = d
				at = "%s yaw %d" % [str(p), k * 45]
		print("  spot ", p, " ", here)
	print("SWEEP worst ", worst, " at ", at, " mean ", total / (SPOTS.size() * 8), " prims ", prims)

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
