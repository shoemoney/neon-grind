## tools/shot.sh res://tests/shot_parks.gd <outdir>/park.png [ONLY=plaza,cut] [NOBLOCKS=1]
## Saves <outdir>/park_<view>.png for every view.
extends SceneTree

const VIEWS: Dictionary = {
	"plaza": [Vector3(30, 26, 48), Vector3(-3, 0, -6), 70.0],
	"plaza_spawn": [Vector3(0, 3.6, 41.5), Vector3(1.5, 0.6, 10), 75.0],
	"plaza_bowl": [Vector3(14, 7, -6), Vector3(-2, -2, -30), 70.0],
	"cut": [Vector3(-116, 9, -34), Vector3(-127, -5, 8), 75.0],
	"cut_floor": [Vector3(-123, -2.6, 122), Vector3(-125, -3.8, 60), 75.0],
	"yard": [Vector3(78, 22, 70), Vector3(120, 0, 122), 70.0],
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
	"d_yardwall": [Vector3(110, 4, 100), Vector3(124, 2, 116), 75.0],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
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
