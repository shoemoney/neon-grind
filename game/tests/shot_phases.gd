extends "res://tests/play_boss.gd"
## The Voss fight past the first phase, staged and seen from fixed cameras and from the game's own:
## <out>/<nn>_<what>.png. Ramps, knockdown, wreck, duel, fire, beams, limo and the end.
## PERF=1: no pictures; GPU ms and draw calls at five moments instead, drawn back to back.

var out := ""
var shots := 0
var eye: Camera3D
var perf := false


func snap(what: String) -> void:
	if perf:
		return
	shots += 1
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%02d_%s.jpg" % [out, shots, what], 0.9)


## From a camera of our own, looking at a point; then back to the game's.
func look(what: String, from: Vector3, at: Vector3, fov := 50.0) -> void:
	if perf:
		return
	eye.fov = fov
	eye.look_at_from_position(from, at)
	eye.current = true
	await process_frame
	await process_frame
	await snap(what)
	(g.get("camera") as Camera3D).current = true


func measure(what: String) -> void:
	if not perf:
		return
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 60:
		RenderingServer.force_draw(false, 1.0 / 60.0)
	var ms := PackedFloat32Array()
	var cpu := PackedFloat32Array()
	for i in 90:
		RenderingServer.force_draw(false, 1.0 / 60.0)
		ms.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
	ms.sort()
	cpu.sort()
	note("%-18s gpu %.2f ms (worst %.2f)  cpu %.2f ms  draws %d  tris %.2f M  size %s" % [what, ms[45], ms[88], cpu[45],
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0, root.get_texture().get_size()])


## The driver's own messages flood the log: numbers go to a file next to the pictures.
func note(line: String) -> void:
	print("PERF ", line)
	var path := out + "/perf.txt"
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	f.seek_end()
	f.store_line(line)


## The same two views of the same moment, with the models and with the boxes they replaced.
func _weigh() -> void:
	var arena: GDScript = load("res://ai/arena.gd")
	for plain: bool in [false, true, false, true]:
		arena.set("plain", plain)
		put(center + Vector3(0, 0.2, 12))
		seed(7)
		spawn_boss()
		await wait(2.0)
		boss.set("_attack_t", 99.0)
		boss.set("_lob_cd", 99.0)
		await wait(2.0)
		var b := boss.global_position
		paused = true
		eye.fov = 60.0
		eye.current = true
		for view: Array in [["close", 6.0, 2.4], ["arena", 17.0, 4.0]]:
			paused = false
			eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			eye.look_at_from_position(b + Vector3(0.35, 0, 1.0).normalized() * float(view[1]) + Vector3.UP * float(view[2]), b + Vector3.UP * 1.4)
			await process_frame
			await process_frame
			paused = true
			await measure("%s %s" % ["boxes" if plain else "models", view[0]])
		paused = false
		(g.get("camera") as Camera3D).current = true
		crowd.call("clear", "")
		await wait(0.3)
	arena.set("plain", false)


func _run() -> void:
	perf = OS.has_environment("PERF")
	if not await boot():
		quit(1)
		return
	if perf:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if OS.has_environment("QUALITY"):
			(g.get("settings") as Dictionary)["quality"] = int(OS.get_environment("QUALITY"))
			g.emit_signal("settings_changed") if g.has_signal("settings_changed") else null
	out = OS.get_environment("SHOT").get_base_dir()
	eye = Camera3D.new()
	root.add_child(eye)
	put(center + Vector3(0, 0.2, 12))
	await wait(0.5)
	if perf:
		note("quality %s" % (g.get("settings") as Dictionary).get("quality"))
		await measure("empty")
		await _weigh()
	spawn_boss()
	await play_for(3.0)
	await measure("throne")
	var arena: Node3D = boss.get("arena")
	var ramp: Vector3 = arena.get("kickers")[0]
	var out_way := flat(ramp - center).normalized()
	await look("ramp_calm", ramp + out_way * 5.0 + out_way.cross(Vector3.UP) * 2.6 + Vector3.UP * 1.7, ramp + Vector3.UP * 0.4)
	for i in 3:
		arena.call("break_coupling", i)
	boss.call("_drop_shield")
	await play_for(1.2)
	await snap("shield_down")
	await look("ramp_live", ramp + out_way * 4.4 - out_way.cross(Vector3.UP) * 2.4 + Vector3.UP * 1.5, ramp + Vector3.UP * 0.4)
	await look("ramp_back", ramp - out_way * 4.6 + out_way.cross(Vector3.UP) * 2.8 + Vector3.UP * 1.6, ramp + Vector3.UP * 0.4)
	# the knockdown, from the side
	var at := boss.global_position
	var side := flat(at - center).normalized().cross(Vector3.UP)
	boss.call("_apply", 600.0)
	eye.look_at_from_position(at + side * 9.0 + Vector3.UP * 3.0, at + Vector3.UP * 1.2)
	eye.fov = 60.0
	eye.current = not perf
	for i in 4:
		await play_for(0.22)
		await snap("fall_%d" % i)
	(g.get("camera") as Camera3D).current = true
	await play_for(1.0)
	await snap("after_fall")
	var wreck: Node3D = boss.get("_wreck")
	var w := wreck.global_position
	var inward := flat(center - w).normalized()
	await look("wreck", w + inward * 6.5 + inward.cross(Vector3.UP) * 2.5 + Vector3.UP * 2.4, w + Vector3.UP * 0.7)
	await look("wreck_side", w + inward.cross(Vector3.UP) * 6.5 + inward * 2.0 + Vector3.UP * 1.6, w + Vector3.UP * 0.7)
	await play_to([M_SWIPE], 12.0, 0.5)
	await snap("duel")
	await play_to([M_DASH_WARN], 14.0, 0.6)
	await snap("charge")
	await play_to([M_STUNNED], 5.0, 0.3)
	await snap("open")
	await measure("duel")
	boss.set("hp", 201.0)
	boss.call("_apply", 1.0)
	await play_for(1.0)
	await snap("burns")
	await look("wreck_fire", w + inward * 7.0 + Vector3.UP * 2.2, w + Vector3.UP * 1.0)
	await play_to([M_LASER], 10.0, 1.4)
	await snap("beams")
	await measure("beams")
	var limo_by := t + 12.0
	while t < limo_by and float(boss.get("limo_p")) < 1.4:
		await play_for(0.05)
	await snap("limo")
	await play_to([M_SLAM, M_DASH_WARN], 8.0, 0.4)
	await snap("slam")
	boss.set("_warned_finish", true)
	boss.set("hp", 1.0)
	var v := pos() - boss.global_position
	put(boss.global_position + flat(v).normalized() * 2.0 + Vector3.UP * 0.2, -flat(v).normalized())
	boss.call("take_hit", 9999.0, Vector3.ZERO, "coin")
	for i in 5:
		await create_timer(0.35, true, false, true).timeout
		await snap("end_%d" % i)
	await create_timer(1.6, true, false, true).timeout
	await snap("after")
	await measure("after")
	quit()
