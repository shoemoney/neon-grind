## tools/shot.sh res://tests/shot_parks.gd <outdir>/park.png [ONLY=plaza,cut] [NOBLOCKS=1]
## Saves <outdir>/park_<view>.png for every view.
extends SceneTree

const VIEWS: Dictionary = {
	"plaza": [Vector3(30, 26, 48), Vector3(-3, 0, -6), 70.0],
	"plaza_spawn": [Vector3(0, 3.6, 41.5), Vector3(1.5, 0.6, 10), 75.0],
	"plaza_bowl": [Vector3(14, 7, -6), Vector3(-2, -2, -30), 70.0],
	"cut": [Vector3(-116, 9, -34), Vector3(-127, -5, 8), 75.0],
	"cut_floor": [Vector3(-123, -2.6, 122), Vector3(-125, -3.8, 60), 75.0],
	"yard": [Vector3(82, 15, 78), Vector3(120, 0, 122), 70.0],
	"yard_pipe": [Vector3(130, 9, 90), Vector3(130, 0, 116), 70.0],
	"heights": [Vector3(76, 24, -66), Vector3(106, 3, -130), 70.0],
	"heights_mega": [Vector3(66, 17, -56), Vector3(116, 4, -88), 70.0],
	"hq": [Vector3(-30, 17, 72), Vector3(5, 0, 126), 70.0],
	"loop": [Vector3(30, 14, 40), Vector3(64, 5, 0), 75.0],
	"loop_kicker": [Vector3(42, 4.5, 50), Vector3(58, 3.5, 14), 75.0],
	"rooftops": [Vector3(0, 24, -58), Vector3(-6, 4, -122), 72.0],
	"c_statue": [Vector3(3, 3, 14), Vector3(0, 3.2, 0), 60.0],
	"c_terrace": [Vector3(11, 4.5, 30), Vector3(-2, 1, 43), 65.0],
	"c_rail": [Vector3(15, 3.5, 24), Vector3(5, 0.8, 8), 65.0],
	"c_cut": [Vector3(-121, -1.5, -8), Vector3(-121, -3, -50), 75.0],
	"c_rollin": [Vector3(-133, -1.5, 32), Vector3(-116, -3, 12), 70.0],
	"c_hq": [Vector3(9, 4, 122), Vector3(0, 4, 145), 70.0],
	"c_stairs": [Vector3(88, 8, -90), Vector3(100, 3, -116), 65.0],
	"c_roof": [Vector3(-18, 11, -76), Vector3(-30, 6, -112), 70.0],
	"c_access": [Vector3(6, 9, -155), Vector3(-9, 2, -120), 70.0],
	"d_plaza": [Vector3(-30, 11, 46), Vector3(-6, 0, 2), 70.0],
	"d_plaza_east": [Vector3(26, 4, 14), Vector3(15, 1, -28), 72.0],
	"d_mega_face": [Vector3(86, 7, -70), Vector3(132, 6, -84), 68.0],
	"d_mega_drop": [Vector3(154, 20.5, -84), Vector3(110, 4, -84), 72.0],
	"d_mega_side": [Vector3(100, 6, -66), Vector3(130, 6, -86), 70.0],
	"d_arena": [Vector3(98, 15, -112), Vector3(98, 6, -142), 68.0],
	"d_hideout": [Vector3(0, 2.4, 133.4), Vector3(0, 2.4, 156), 68.0],
	"d_idol": [Vector3(88, 9.5, -143), Vector3(81, 9, -156), 65.0],
	"d_inside": [Vector3(4, 3.0, 143), Vector3(-5, 1.6, 156), 80.0],
	"d_sculpture": [Vector3(15, 2.6, -31), Vector3(20, 1.6, -41), 70.0],
	"d_waves": [Vector3(-12, 3.5, 12), Vector3(-24, 0, -6), 72.0],
	"d_cutart": [Vector3(-122, -2.5, 28), Vector3(-134, -3, 0), 75.0],
	"d_hqback": [Vector3(6, 3, 143), Vector3(-6, 1, 133), 75.0],
	"e_heights": [Vector3(166, 16, -72), Vector3(110, 1, -112), 68.0],
	"e_heights_low": [Vector3(122, 4, -90), Vector3(142, 2, -112), 75.0],
	"e_yard": [Vector3(166, 18, 70), Vector3(115, 1, 122), 68.0],
	"e_yard_low": [Vector3(150, 6, 140), Vector3(120, 3, 124), 75.0],
	"e_hq": [Vector3(-48, 16, 76), Vector3(5, 0, 130), 70.0],
	"e_plaza_nw": [Vector3(-24, 7, -20), Vector3(-38, 1, -42), 72.0],
	"e_loop": [Vector3(56, 6.5, -30), Vector3(68, 4, 8), 75.0],
	"e_ledge": [Vector3(-14.5, 1.5, 10), Vector3(-19, 0.3, 4), 60.0],
	"e_stairs": [Vector3(92.5, 3.4, -99), Vector3(98, 1.6, -108), 70.0],
	"e_arena": [Vector3(112, 13, -116), Vector3(94, 6, -142), 72.0],
	"f_den_north": [Vector3(114, 2.3, 136.8), Vector3(113, 1.9, 156), 82.0],
	"f_den_west": [Vector3(103, 2.3, 146), Vector3(122, 1.6, 148), 82.0],
	"f_den_back": [Vector3(122, 2.6, 150), Vector3(104, 1.2, 138), 82.0],
	"g_cut": [Vector3(-119, -1.0, -20), Vector3(-134, -3.2, -40), 75.0],
	"g_cut_long": [Vector3(-124, -2.4, 46), Vector3(-126, -4, -10), 78.0],
	"g_cut_pipe": [Vector3(-125, -2.0, -86), Vector3(-116, -3.4, -76), 70.0],
	"g_cut_bridge": [Vector3(-125, -2.6, 38), Vector3(-127, -2.5, 66), 78.0],
	"g_arena": [Vector3(98, 17, -113), Vector3(98, 6, -137), 68.0],
	"g_arena_low": [Vector3(98, 8.4, -125), Vector3(98, 6, -140), 75.0],
	"g_hq": [Vector3(-30, 9, 78), Vector3(8, 0, 118), 72.0],
	"g_yard": [Vector3(80, 7, 76), Vector3(108, 0, 108), 72.0],
	"g_heights": [Vector3(78, 7, -76), Vector3(116, 0, -100), 72.0],
	"h_boss": [Vector3(98, 9.2, -127), Vector3(98, 7.6, -152), 75.0],
	"p_west": [Vector3(-16, 5.5, 42), Vector3(-32, 0, 16), 72.0],
	"p_pit": [Vector3(14, 5, 41), Vector3(30, -1, 24), 74.0],
	"p_cascade": [Vector3(16, 3.6, 13), Vector3(31, 1, -3), 74.0],
	"p_crown": [Vector3(-12, 2.2, 23), Vector3(0, 3, -2), 74.0],
	"p_north": [Vector3(0, 8, -8), Vector3(-24, -1, -30), 78.0],
	"p_ne": [Vector3(12, 4.5, -16), Vector3(31, 1, -32), 74.0],
	"p_air": [Vector3(0, 62, 46), Vector3(0, 0, -2), 70.0],
	"y_air": [Vector3(116, 58, 160), Vector3(116, 0, 114), 72.0],
	"y_maw": [Vector3(144.6, 2.2, 117), Vector3(144.4, 3.0, 132), 74.0],
	"y_dock": [Vector3(88, 5, 100), Vector3(108, 0.5, 120), 74.0],
	"y_vert": [Vector3(127, 2.4, 106), Vector3(142, 3.6, 120), 78.0],
	"y_row": [Vector3(143, 4.5, 88), Vector3(155, 1.5, 112), 74.0],
	"t_air": [Vector3(116, 62, -66), Vector3(116, 0, -112), 74.0],
	"t_halo": [Vector3(119, 5.2, -84), Vector3(100, 4.6, -84), 78.0],
	"t_halo_side": [Vector3(92, 5, -70), Vector3(108, 5.4, -86), 74.0],
	"t_court": [Vector3(132, 5, -120), Vector3(145, 0.8, -134), 76.0],
	"t_marble": [Vector3(98, 4.0, -88), Vector3(98, 1.8, -108), 78.0],
	"q_air": [Vector3(0, 56, 78), Vector3(0, 0, 112), 74.0],
	"q_shoe": [Vector3(-11, 2.6, 92), Vector3(1.0, 2.2, 105), 74.0],
	"q_west": [Vector3(-18, 4.8, 84), Vector3(-32, 0.5, 102), 74.0],
	"q_dock": [Vector3(17, 5, 86), Vector3(32, -1, 103), 74.0],
	"c_gate": [Vector3(-123, -2.2, 14), Vector3(-125, 1.0, -15), 76.0],
	"y_hog": [Vector3(142.9, 1.9, 122.6), Vector3(144.7, 3.6, 131.0), 70.0],
	"y_hog_close": [Vector3(142.6, 2.2, 125.0), Vector3(145.0, 3.9, 130.0), 62.0],
	"y_hog_side": [Vector3(136.5, 3.0, 125.5), Vector3(144.6, 3.6, 131.0), 62.0],
	"q_north": [Vector3(-16, 9, 78), Vector3(3, 0, 98), 72.0],
	"k_inside": [Vector3(100.6, 1.5, -76.9), Vector3(99.4, 1.1, -79.6), 62.0],
	"k_pipe_end": [Vector3(127.5, 1.7, 96.6), Vector3(124.4, 1.9, 100.0), 66.0],
	"k_grind": [Vector3(-1.4, 2.7, 26.4), Vector3(4.2, 0.6, 14.0), 72.0],
	"k_north": [Vector3(-9.0, 2.5, -40.2), Vector3(4.0, 0.3, -42.6), 70.0],
	"k_stairs": [Vector3(101.6, 2.3, -97.6), Vector3(108.4, 1.6, -109.0), 72.0],
	"k_guard": [Vector3(-4.0, 3.2, 84.5), Vector3(-7.0, 1.9, 77.6), 66.0],
	"k_street": [Vector3(55.0, 2.2, 8.0), Vector3(48.6, 0.8, -2.0), 66.0],
	"r_spawn": [Vector3(0.4, 2.3, 41.6), Vector3(0.0, 0.7, 30.0), 74.0],
	"r_aframe": [Vector3(-6.6, 1.7, 36.6), Vector3(-10.6, 0.4, 31.0), 62.0],
	"r_funbox": [Vector3(15.6, 2.3, 40.2), Vector3(8.8, 0.5, 35.2), 62.0],
	"r_pyramid": [Vector3(-27.6, 2.0, 20.4), Vector3(-33.6, 0.6, 14.0), 62.0],
	"r_corner": [Vector3(36.6, 2.0, 41.0), Vector3(45.0, 1.5, 45.0), 66.0],
	"r_gap": [Vector3(116.4, 1.9, -76.6), Vector3(110.4, 0.8, -84.6), 72.0],
	"r_megatop": [Vector3(152.6, 18.4, -82.6), Vector3(140.0, 12.6, -82.6), 74.0],
	"r_megastreet": [Vector3(99.0, 1.9, -74.9), Vector3(107.0, 0.5, -76.4), 66.0],
	"r_statue": [Vector3(8.7, 2.5, 1.6), Vector3(3.6, 0.6, -10.0), 76.0],
	"r_yard": [Vector3(113.4, 2.3, 87.4), Vector3(105.6, 0.7, 94.0), 72.0],
	"r_boards": [Vector3(-17.6, 1.2, 15.6), Vector3(-19.3, 0.2, 14.1), 58.0],
	"r_megarail": [Vector3(149.4, 17.9, -83.4), Vector3(139.0, 12.4, -81.6), 72.0],
	"k_timber": [Vector3(98.5, 1.3, -76.6), Vector3(97.0, 0.9, -80.5), 62.0],
	"k_quarter": [Vector3(88.4, 1.7, -75.6), Vector3(83.4, 2.0, -80.0), 66.0],
	"k_kicker": [Vector3(19.4, 0.9, 84.8), Vector3(22.0, 0.5, 80.6), 60.0],
	"k_table": [Vector3(97.4, 1.4, -91.2), Vector3(94.6, 0.5, -94.0), 60.0],
	"k_barrier": [Vector3(77.9, 1.3, -82.4), Vector3(75.6, 0.4, -86.4), 64.0],
	"d_yardwall": [Vector3(110, 4, 100), Vector3(124, 2, 116), 75.0],
}


## CHASE=name,name (or all): the real game, the real rider and the real camera. [position, facing, speed, seconds to wait]
const CHASE: Dictionary = {
	"c_yard_spawn": [Vector3(112, 0.2, 90), Vector3(0, 0, 1), 7.0, 0.9],
	"c_yard_west": [Vector3(82, 0.2, 99), Vector3(0, 0, 1), 6.0, 0.6],
	"c_yard_rollers": [Vector3(82, 0.2, 77.6), Vector3(1, 0, 0), 6.0, 0.5],
	"c_yard_hog": [Vector3(143.6, 0.2, 117), Vector3(0.05, 0, 1), 6.0, 0.7],
	"c_yard_gate": [Vector3(136.6, 0.2, 94), Vector3(0, 0, -1), 6.0, 0.5],
	"c_heights_run": [Vector3(98, 0.2, -86), Vector3(-0.35, 0, -1), 6.0, 0.6],
	"c_heights_east": [Vector3(131, 0.2, -98), Vector3(1, 0, 0.35), 6.0, 0.5],
	"c_heights_street": [Vector3(104, 0.2, -75.8), Vector3(1, 0, 0), 6.0, 0.5],
	"c_heights_mid": [Vector3(127.8, 3.05, -113), Vector3(0, 0, -1), 6.0, 0.5],
	"c_hq_north": [Vector3(-12, 0.2, 98), Vector3(0, 0, -1), 7.0, 0.7],
	"c_hq_box": [Vector3(0, 0.2, 81.5), Vector3(0, 0, 1), 4.0, 0.4],
	"c_hq_east": [Vector3(18, 0.2, 83), Vector3(0.8, 0, 0.6), 6.0, 0.4],
	"c_plaza_west": [Vector3(-39.5, 0.2, -4), Vector3(0, 0, -1), 6.0, 0.5],
	"c_plaza_spawn": [Vector3(0, 0.2, 38), Vector3(0, 0, -1), 6.0, 0.6],
	"c_cut": [Vector3(-125, -4.9, 6), Vector3(-0.1, 0, -1), 7.0, 0.6],
	"c_perch_plaza": [Vector3(-30, 1.3, 34.8), Vector3(-1, 0, 0), 7.0, 0.6],
	# the secrets, dropped in just above their rails with grind held
	"s_tightrope": [Vector3(-9.35, 5.2, 0.5), Vector3(0, 0, -1), 9.0, 1.4, true],
	"s_blade": [Vector3(24.6, 2.9, -39.7), Vector3(-1, 0, -0.3), 8.0, 0.6, true],
	"s_noodle": [Vector3(-35.5, 1.3, 34.2), Vector3(-2, 0, 1), 7.0, 0.35],
	"s_sluice": [Vector3(-136, 2.5, -14.62), Vector3(1, 0, 0), 8.0, 0.8, true],
	"s_underpass": [Vector3(-130.2, -3.9, 47), Vector3(0, 0, 1), 9.0, 0.7, true],
	"s_water": [Vector3(-139.3, 2.4, 42), Vector3(0, 0, -1), 9.0, 0.7, true],
	"s_hogback_up": [Vector3(140.8, 4.3, 110.5), Vector3(0, 0, 1), 8.0, 0.6],
	"s_hogback": [Vector3(141.6, 6.6, 126.4), Vector3(0.45, 0, 1), 8.0, 0.35, true],
	"s_sign": [Vector3(110, 6.6, 136.15), Vector3(1, 0, 0), 9.0, 0.6, true],
	"s_shelf": [Vector3(123.2, 5.0, 100), Vector3(0, 0, -1), 9.0, 0.7, true],
	"s_horns": [Vector3(130, 16.6, -86), Vector3(-1, 0, 0), 11.0, 1.0, true],
	"s_goldlip": [Vector3(128, 7.2, -132.3), Vector3(1, 0, -0.3), 9.0, 0.9, true],
	"s_backstage": [Vector3(130.5, 0.9, -84), Vector3(1, 0, 0), 8.0, 0.7, true],
	"s_escape": [Vector3(-23.2, 1.2, 142), Vector3(0, 0, 1), 9.0, 0.7, true],
	"s_acid": [Vector3(10, 7.6, 148.5), Vector3(0, 0, -1), 8.0, 0.5],
	"s_laces": [Vector3(0, 3.1, 101.5), Vector3(0, 0, 1), 9.0, 0.4],
	"s_crosstown": [Vector3(48, 7.0, -88.6), Vector3(1, 0, -0.6), 11.0, 0.7, true],
}


func _chase(only: PackedStringArray) -> void:
	change_scene_to_file("res://main.tscn")
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	var g := root.get_node("G")
	g.set("missions_done", {"m1": true})
	current_scene.call("_on_start", false)
	var sk: Node3D = current_scene.get("skater")
	sk.set("use_virtual_input", true)
	var base := OS.get_environment("SHOT").get_basename()
	for name: String in CHASE:
		if not only.has("all") and not only.has(name) and not (only.has("secrets") and name.begins_with("s_")):
			continue
		var v: Array = CHASE[name]
		var f := (v[1] as Vector3).normalized()
		sk.call("teleport", v[0], f)
		sk.set("velocity", f * float(v[2]))
		sk.set("virtual_input", {"fwd": 1.0, "grind": 1.0} if v.size() > 4 else {"fwd": 1.0})
		var t := 0.0
		while t < float(v[3]):
			await process_frame
			t += root.get_process_delta_time()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s_%s.png" % [base, name])
		print(name, " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " at ", sk.global_position.snappedf(0.1))
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.has_environment("CHASE"):
		await _chase(OS.get_environment("CHASE").split(",", false))
		return
	var city: Node3D = (load("res://world/city.gd") as GDScript).new()
	root.add_child(city)
	if OS.has_environment("NOBLOCKS"):
		var parks: Node3D = (load("res://world/skate_parks.gd") as GDScript).new()
		city.add_child(parks)
		parks.call("build", city)
	else:
		city.call("build")
	var look: Node3D = (load("res://look/look.gd") as GDScript).new()
	root.add_child(look)
	look.call("set_mood", "play")
	var cam := Camera3D.new()
	cam.far = 900.0
	cam.attributes = CameraAttributesPractical.new() # no depth of field: these are for reading surfaces
	root.add_child(cam)
	cam.make_current()
	var base := OS.get_environment("SHOT").get_basename()
	var only := OS.get_environment("ONLY").split(",", false)
	var first := true
	for name: String in VIEWS:
		if not only.is_empty() and not only.has(name):
			continue
		var v: Array = VIEWS[name]
		cam.fov = v[2]
		cam.look_at_from_position(v[0], v[1], Vector3.UP)
		for i in (90 if first else 25):
			await process_frame
		first = false
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png("%s_%s.png" % [base, name])
		print(name, " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
