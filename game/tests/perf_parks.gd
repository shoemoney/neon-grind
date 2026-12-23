extends SceneTree
## GPU cost of the skate parks: city and look at fixed chase-height cameras, parks shown against parks hidden.
## Run windowed: tools/shot.sh res://tests/perf_parks.gd out.png RES=1920x1080

const VIEWS: Dictionary = {
	"plaza_spawn": [Vector3(0.6, 2.2, 41.5), Vector3(0, 1.0, 24)],
	"plaza_grind": [Vector3(1.2, 2.6, 26.0), Vector3(3.0, 1.2, 10)],
	"plaza_bowl": [Vector3(-6.5, 2.3, -41.5), Vector3(8, 0.6, -30)],
	"mega_top": [Vector3(152.0, 18.6, -84), Vector3(130, 9.0, -84)],
	"mega_landing": [Vector3(106.0, 4.4, -83.0), Vector3(86, 1.4, -84.5)],
	"mega_stairs": [Vector3(100.5, 2.6, -98.0), Vector3(110, 1.8, -112)],
	"yard_spawn": [Vector3(112, 2.2, 86), Vector3(112, 1.0, 104)],
	"yard_pipe": [Vector3(127, 2.6, 98), Vector3(134, 1.8, 116)],
}
const ROUNDS := 6
const FRAMES := 24


func _initialize() -> void:
	_run.call_deferred()


func _med(v: Array) -> float:
	v.sort()
	return v[v.size() / 2]


func _run() -> void:
	var city: Node3D = (load("res://world/city.gd") as GDScript).new()
	root.add_child(city)
	city.call("build")
	var look: Node3D = (load("res://look/look.gd") as GDScript).new()
	root.add_child(look)
	look.call("set_mood", "play")
	var parks := city.get_node("SkateParks") as Node3D
	var tris := 0
	for n in parks.find_children("*", "MeshInstance3D", true, false):
		var m := (n as MeshInstance3D).mesh
		for i in m.get_surface_count():
			tris += (m.surface_get_array_len(i) if m.surface_get_array_index_len(i) == 0 else m.surface_get_array_index_len(i)) / 3
	var cam := Camera3D.new()
	cam.far = 900.0
	cam.fov = 72.0
	root.add_child(cam)
	cam.make_current()
	for i in 90:
		await process_frame
	paused = true
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	RenderingServer.render_loop_enabled = false
	print("PARKS tris %d  size %s" % [tris, str(root.size)])
	for name: String in VIEWS:
		cam.look_at_from_position(VIEWS[name][0], VIEWS[name][1], Vector3.UP)
		cam.reset_physics_interpolation()
		var gpu := {true: [], false: []}
		var draws := {true: 0, false: 0}
		var prims := {true: 0, false: 0}
		for r in ROUNDS:
			for on: bool in [true, false]:
				parks.visible = on
				for i in FRAMES + 6:
					await process_frame
					RenderingServer.force_draw(false)
					if i >= 6:
						(gpu[on] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
				draws[on] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				prims[on] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var a := _med(gpu[true])
		var b := _med(gpu[false])
		print("PARKS %-13s gpu %.2f ms, without parks %.2f, parks %.2f | draws %d (parks %d) | prims %dk (parks %dk)" % [name, a, b, a - b, draws[true], draws[true] - draws[false], prims[true] / 1000, (prims[true] - prims[false]) / 1000])
	parks.visible = true
	if OS.has_environment("DIAG"): # what each group of materials costs, in the views named
		var groups: Dictionary = {"decals": ["px_", "tint_v"], "fine": ["_chrome", "_wax"], "wood": ["ramp_ply", "ply_dark"], "paint": ["paint_v"], "neon": ["neon_v"], "steel": ["ramp_steel", "metal_dark", "rail_metal"], "stone": ["concrete", "poured", "granite", "terrazzo", "paver", "plaza_tile", "brick"], "tags": ["tag_", "logo", "ad_"], "pool": ["_pool"]}
		for name: String in OS.get_environment("DIAG").split(","):
			cam.look_at_from_position(VIEWS[name][0], VIEWS[name][1], Vector3.UP)
			for g: String in groups:
				var set_: Array = parks.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and (groups[g] as Array).any(func(k: String) -> bool: return String(n.name).contains(k)))
				var on_off := {true: [], false: []}
				for r in ROUNDS:
					for on: bool in [true, false]:
						for n: MeshInstance3D in set_:
							n.visible = on
						for i in FRAMES:
							await process_frame
							RenderingServer.force_draw(false)
							if i >= 5:
								(on_off[on] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
				for n: MeshInstance3D in set_:
					n.visible = true
				print("PARKS diag %-12s %-7s %.2f ms (%d meshes)" % [name, g, _med(on_off[true]) - _med(on_off[false]), set_.size()])
	RenderingServer.render_loop_enabled = true
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
