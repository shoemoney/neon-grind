extends "res://tests/play_boss.gd"
## Pictures of the two endings: the Yard going up behind him (m5), the EMP (m7), and the curtain call after Voss with its page.
##   tools/shot.sh res://tests/shot_ending.gd x.png OUTDIR=dir


func _snap(name_: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [OS.get_environment("OUTDIR"), name_], 0.9)


func _for(seconds: float, input: Callable = Callable()) -> void:
	var left := seconds
	while left > 0.0:
		s.set("virtual_input", input.call() if input.is_valid() else {})
		await process_frame
		left -= root.get_process_delta_time()
		t += root.get_process_delta_time()


## As CONTINUE on the results page does.
func _close() -> void:
	main.get("menus").call("close_all")
	main.get("menus").emit_signal("resume")
	paused = false


func _run() -> void:
	if not await boot():
		quit(1)
		return
	current_scene = main
	var missions: Node = main.get("missions")
	missions.get("dailies").set("day_number", 20000)
	var part := OS.get_environment("PART") # yard, emp, end, or everything
	if part in ["", "yard"]:
		await _yard(missions)
	if part in ["", "emp"]:
		await _emp(missions)
	if part in ["", "end"]:
		await _end(missions)
	quit()


func _yard(missions: Node) -> void:
	g.set("missions_done", {"m1": true, "m2": true})
	put(city.get("marks")["yard"])
	missions.call("start", "m5")
	missions.set("_intro_left", 0.0)
	missions.call("_end_flyover")
	missions.call("_begin_step", 1)
	var ahead := func() -> Dictionary:
		var v := {"fwd": 1.0, "boost": 1.0}
		steer(v, (missions.call("targets") as PackedVector3Array)[0] if not (missions.call("targets") as PackedVector3Array).is_empty() else pos() + Vector3(-20, 0, 0))
		return v
	for i in 6:
		await _for(0.9, ahead)
		await _snap("yard_%d" % i)
	put(missions.call("mark", "yard") + Vector3(-49, 0.3, -20), Vector3(-1, 0, 0))
	for i in 300:
		if g.get("missions_done").has("m5"):
			break
		await _for(0.01, func() -> Dictionary: return {"fwd": 1.0})
	for i in 9:
		await create_timer(0.25, true, false, true).timeout # real time: it plays in slow motion
		await _snap("boom_%d" % i)
	await create_timer(1.0, true, false, true).timeout
	_close()
	missions.call("abort")


func _emp(missions: Node) -> void:
	g.set("missions_done", {"m1": true, "m2": true, "m5": true})
	await _for(1.5)
	put(city.get("marks")["heights"] + Vector3(0, 0, 14))
	missions.call("start", "m7")
	missions.call("_end_flyover")
	g.call("add_heat", 3.0)
	await _for(5.0, func() -> Dictionary: return {"fwd": 0.6})
	main.get("crowd").call("spawn_wave", "enforcer", 3, pos() + Vector3(0, 0, -8), 3.0, "police")
	main.get("crowd").call("spawn_wave", "thug", 3, pos() + Vector3(4, 0, -7), 2.5, "bystander")
	await _for(1.0)
	missions.call("_begin_step", 4)
	for i in 6:
		await _for(0.6)
		await _snap("emp_%d" % i)


func _end(missions: Node) -> void:
	missions.call("abort")
	g.call("add_heat", -5.0)
	for id: String in ["m1", "m2", "m3", "m4", "m5", "m6", "m7", "m8", "m9", "m10", "m11", "m12"]:
		g.get("missions_done")[id] = true
	g.get("collectibles")["owned_Diamond Plaza"] = true
	missions.call("_begin_ending")
	for i in 5:
		await _for(1.8)
		await _snap("end_%d" % i)
		await _for(1.8)
	await _for(1.0)
	await _snap("page")
