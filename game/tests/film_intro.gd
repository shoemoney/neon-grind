extends SceneTree
## The opening cinematic, in the real game.
## Film:    SCRIPT=res://tests/film_intro.gd RES=1920x1080 CRF=17 tools/film.sh out.mp4 x 0
## Stills:  tools/shot.sh res://tests/film_intro.gd out/x.png STILLS=3,12.5,38   jumps to each time and saves out/i_012.50.png
##          50:53@6 among them plays from 50 to 53 and saves six a second
## Which:   CUT=skate, flare, director or story; without it the one the game plays.
## Options: SET=reduce_flash=true,... plays it with those settings.
## Public:  NOCLIPS=1 plays it without the licensed skate clips, as the public build does.
## Logo:    LOGO=1 with either of the two: only the studio opening, intro/studio.tscn.
## Scout:   tools/shot.sh res://tests/film_intro.gd out/x.png CAMS="x,y,z,x,y,z,fov;..." [MOOD=skyline]   the city from anywhere: from, to, lens

var _holder: Object ## the logo, or the film that has one in it

const LEAD := 0.6 ## seconds played before each still, so springs, smoke and light have settled


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	OS.set_environment("NG_REHEARSE", "0")
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_full_frame()
	process_frame.connect(_full_frame) # macOS may shrink it again, later than any one look
	if OS.has_feature("movie"):
		root.add_child((load("res://tests/always_draw.gd") as GDScript).new())
		process_frame.connect(_count_unseen)
	seed(2089)
	if OS.has_environment("LOGO"):
		await _logo()
		return
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	while not main.get("ready_to_play"):
		await process_frame
	_say_size()
	var out := OS.get_environment("SHOT").get_base_dir()
	if OS.has_environment("CAMS"):
		await _scout(main, out)
		if not OS.has_environment("STILLS"):
			quit()
			return
	if OS.get_environment("NOCLIPS") == "1":
		(load("res://player/rider_visual.gd") as GDScript).set("skate_dir", "")
	for pair in OS.get_environment("SET").split(",", false): # SET=reduce_flash=true,sub_size=2   somebody else's settings
		root.get_node("G").get("settings")[pair.get_slice("=", 0)] = str_to_var(pair.get_slice("=", 1))
	var intro: Node = (load(("res://intro/cut_%s.gd" % OS.get_environment("CUT")) if OS.has_environment("CUT") else "res://intro/intro.gd") as GDScript).new()
	main.add_child(intro)
	intro.connect("finished", func() -> void: main.call("_to_title"))
	_holder = intro
	if OS.has_environment("STILLS"):
		intro.call("play")
		var times: Array[Array] = [] # [second, whether to jump there]
		for s in OS.get_environment("STILLS").split(","):
			if not s.contains("@"):
				times.append([s.to_float(), true])
				continue
			var n := 0 # 50:53@6 is a strip: six pictures a second, played through
			while s.to_float() + n / s.get_slice("@", 1).to_float() <= s.get_slice(":", 1).to_float() + 0.001:
				times.append([s.to_float() + n / s.get_slice("@", 1).to_float(), n == 0])
				n += 1
		for row in times:
			var at: float = row[0]
			if row[1]:
				intro.call("seek", maxf(0.0, at - LEAD))
			while is_instance_valid(intro) and float(intro.get("time")) < at:
				await process_frame
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			picture.save_png("%s/i_%06.2f.png" % [out, at])
			picture.save_png(OS.get_environment("SHOT"))
		if "measured" in intro:
			print("MEASURED ", JSON.stringify(intro.get("measured")))
		quit()
		return
	if OS.has_environment("REAL"):
		await _real(intro)
		return
	print("FILM cut=%.3f" % (Engine.get_process_frames() / 60.0))
	await intro.call("play")
	var tail := 4.0 if not OS.has_environment("TAIL") else OS.get_environment("TAIL").to_float()
	for i in int(tail * 60.0):
		await process_frame
	_say_size()
	print("FILM done")
	quit()


func _say_size() -> void:
	print("FILM size=%s canvas=%s" % [root.size, root.get_visible_rect().size])


## A screen no larger than the film (a Mac Studio's 1080p) opens the window shorter than asked, 1920x940: the canvas then
## grows sideways and the film file cuts the wordmark off at the left. Without its frame the window gets its full height.
func _full_frame() -> void:
	var size := root.size
	if DisplayServer.get_name() == "headless" or absi(size.x * 9 - size.y * 16) <= 16:
		return
	print("FILM window was %s at picture %d" % [size, Engine.get_process_frames()])
	root.borderless = true
	root.position = Vector2i.ZERO
	root.size = Vector2i(size.x, size.x * 9 / 16)


## tests/always_draw.gd draws the pictures of a covered window. The studio logo stays black until it has counted two of
## its own, and the engine counts none of those, so it is told (as tests/test_intro.gd does).
func _count_unseen() -> void:
	if DisplayServer.window_can_draw() or not is_instance_valid(_holder):
		return
	var logo: Object = _holder.get("_studio") if "_studio" in _holder else _holder
	if is_instance_valid(logo) and "_since" in logo:
		logo.set("_since", int(logo.get("_since")) - 1)


## REAL=1 with shot.sh: plays it live. For every shot: average and longest frame, when that one came, what the processor and
## the card spent on drawing, and how many things were drawn. Then how far picture and score drift apart.
func _real(intro: Node) -> void:
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var names: Array = intro.get("SHOTS")
	intro.call("play")
	var from := Time.get_ticks_usec()
	var last := from
	var drift := 0.0
	var rows := {}
	var frames := 0
	while is_instance_valid(intro) and intro.get("playing"):
		await process_frame
		var now := Time.get_ticks_usec()
		if not is_instance_valid(intro):
			break
		var ms := (now - last) / 1000.0
		last = now
		frames += 1
		var row: Dictionary = rows.get_or_add(intro.get("shot"), {"all": [], "top": 0.0, "at": 0.0, "cpu": 0.0, "gpu": 0.0, "calls": 0.0, "setup": intro.get("cut_ms") if "cut_ms" in intro else 0.0})
		(row.all as Array).append(ms)
		if ms > row.top:
			row.top = ms
			row.at = intro.get("_t")
		row.cpu += RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu()
		row.gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		row.calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var score: AudioStreamPlayer = intro.get("_score")
		if score.playing and float(intro.get("time")) > 1.0:
			drift = maxf(drift, absf(score.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency() - float(intro.get("time"))))
	for n: int in rows:
		var row: Dictionary = rows[n]
		var all: Array = row.all
		all.sort()
		var sum: float = all.reduce(func(a: float, b: float) -> float: return a + b, 0.0)
		print("REAL %-7s %4d frames  mean %5.1f  p95 %5.1f  longest %5.1f at %.2f s  draw cpu %4.1f gpu %5.1f  calls %5d  setup %5.2f" % [names[n][1], all.size(), sum / all.size(), all[int(all.size() * 0.95)], row.top, row.at, row.cpu / all.size(), row.gpu / all.size(), row.calls / all.size(), row.setup])
	print("REAL took %.2f s, %d frames, worst drift from the score %.3f s" % [(last - from) / 1e6, frames, drift])
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


func _logo() -> void:
	var logo := (load("res://intro/studio.tscn") as PackedScene).instantiate() as Control
	logo.set("alone", false)
	root.add_child(logo)
	_holder = logo
	if OS.has_environment("STILLS"):
		for s in OS.get_environment("STILLS").split(","):
			for i in 24: # drops and sparks need the time before it
				logo.call("pose", maxf(0.0, s.to_float() - (23 - i) / 60.0))
				await process_frame
			await RenderingServer.frame_post_draw
			var picture := root.get_texture().get_image()
			picture.save_png("%s/i_%06.2f.png" % [OS.get_environment("SHOT").get_base_dir(), s.to_float()])
			picture.save_png(OS.get_environment("SHOT"))
		quit()
		return
	for i in 20: # shaders
		logo.call("pose", 4.1 + 0.05 * i)
		await process_frame
	logo.call("pose", 0.0)
	await process_frame
	print("FILM cut=%.3f" % (Engine.get_process_frames() / 60.0))
	logo.set("alone", true)
	logo.call("play")
	await Signal(logo, "finished")
	for i in 20:
		await process_frame
	print("FILM done")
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
