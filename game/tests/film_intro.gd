extends SceneTree
## The opening cinematic, in the real game.
## Film:    SCRIPT=res://tests/film_intro.gd RES=1920x1080 CRF=17 tools/film.sh out.mp4 x 0
## Stills:  tools/shot.sh res://tests/film_intro.gd out/x.png STILLS=3,12.5,38   jumps to each time and saves out/i_012.50.png
## Options: SET=reduce_flash=true,... plays it with those settings.
## Scout:   tools/shot.sh res://tests/film_intro.gd out/x.png CAMS="x,y,z,x,y,z,fov;..." [MOOD=skyline]   the city from anywhere: from, to, lens

const LEAD := 0.6 ## seconds played before each still, so springs, smoke and light have settled


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	OS.set_environment("NG_REHEARSE", "0")
	_run.call_deferred()


func _run() -> void:
	await process_frame
	seed(2089)
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	while not main.get("ready_to_play"):
		await process_frame
	var out := OS.get_environment("SHOT").get_base_dir()
	if OS.has_environment("CAMS"):
		await _scout(main, out)
		if not OS.has_environment("STILLS"):
			quit()
			return
	for pair in OS.get_environment("SET").split(",", false): # SET=reduce_flash=true,sub_size=2   somebody else's settings
		root.get_node("G").get("settings")[pair.get_slice("=", 0)] = str_to_var(pair.get_slice("=", 1))
	var intro: Node = (load("res://intro/intro.gd") as GDScript).new()
	main.add_child(intro)
	intro.connect("finished", func() -> void: main.call("_to_title"))
	if OS.has_environment("STILLS"):
		intro.call("play")
		for s in OS.get_environment("STILLS").split(","):
			var at := s.to_float()
			intro.call("seek", maxf(0.0, at - LEAD))
			while is_instance_valid(intro) and float(intro.get("time")) < at:
				await process_frame
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			picture.save_png("%s/i_%06.2f.png" % [out, at])
			picture.save_png(OS.get_environment("SHOT"))
		quit()
		return
	if OS.has_environment("REAL"):
		await _real(intro)
		return
	print("FILM cut=%.3f" % (Engine.get_frames_drawn() / 60.0))
	await intro.call("play")
	var tail := 4.0 if not OS.has_environment("TAIL") else OS.get_environment("TAIL").to_float()
	for i in int(tail * 60.0):
		await process_frame
	print("FILM done")
	quit()


## REAL=1 with shot.sh: plays it live and says how far picture and score drift apart, and the longest frame of every shot.
func _real(intro: Node) -> void:
	intro.call("play")
	var from := Time.get_ticks_usec()
	var last := from
	var drift := 0.0
	var worst := {}
	var frames := 0
	while is_instance_valid(intro) and intro.get("playing"):
		await process_frame
		var now := Time.get_ticks_usec()
		if not is_instance_valid(intro):
			break
		var n: int = intro.get("shot")
		worst[n] = maxf(worst.get(n, 0.0), (now - last) / 1000.0)
		last = now
		frames += 1
		var score: AudioStreamPlayer = intro.get("_score")
		if score.playing and float(intro.get("time")) > 1.0:
			drift = maxf(drift, absf(score.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency() - float(intro.get("time"))))
	print("REAL took %.2f s, %d frames, worst drift from the score %.3f s, longest frame per shot (ms) %s" % [(last - from) / 1e6, frames, drift, str(worst)])
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


func _scout(main: Node, out: String) -> void:
	(main.get("menus") as Node).call("close_all")
	(main.get("hud") as CanvasLayer).visible = false
	var cam := Camera3D.new()
	cam.far = 1200.0
	main.add_child(cam)
	cam.current = true
	var n := 0
	for c in OS.get_environment("CAMS").split(";"):
		var v := c.split_floats(",")
		cam.fov = v[6] if v.size() > 6 else 50.0
		cam.look_at_from_position(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]))
		var mood := OS.get_environment("MOOD") if OS.has_environment("MOOD") else "skyline"
		(main.get("look") as Node).call("cine", mood)
		for i in 50:
			await process_frame
		root.get_texture().get_image().save_png("%s/c_%02d.png" % [out, n])
		n += 1
