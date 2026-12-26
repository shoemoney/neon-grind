extends SceneTree
## Headless: every contract material id resolves, every look shader compiles, and the behaviours of the
## look module hold. With COST=1 in a window (tools/shot.sh) it instead times a frame of the real game at
## each quality tier, and High with one feature removed at a time.

var _fails := 0
var _checks := 0
var _table: PackedStringArray = []

func _init() -> void:
	if OS.has_environment("CINE"):
		process_frame.connect(_cine_shot, CONNECT_ONE_SHOT)
		return
	var job: Callable = _cost if OS.has_environment("COST") else (_sight_shot if OS.has_environment("SIGHT") else (_breath_shot if OS.has_environment("BREATH") else (_warn_shot if OS.has_environment("WARN") else (_over_shot if OS.has_environment("OVER") else (_tune if OS.has_environment("TUNE") else _run)))))
	process_frame.connect(job, CONNECT_ONE_SHOT)

## Draws once at the end of every frame without presenting: on a display that cannot present, the
## engine's own draw carries no GPU timestamps (method from the performance scout).
class Draw extends Node:
	signal drawn
	func _process(delta: float) -> void:
		RenderingServer.force_draw(false, delta)
		drawn.emit()

const TUNES := {
	"first": [4, 0.3, 32, false], "before": [3, 0.4, 32, false], "before again": [3, 0.4, 32, false],
	"rays16": [3, 0.4, 16, false], "ssr half": [3, 0.4, 32, true], "shipped": [3, 0.4, 16, true], "no sdfgi": [0, 0.4, 16, true],
}

func _tune_set(look: Node3D, t: Array) -> void:
	var e: Environment = look.environment
	e.sdfgi_enabled = int(t[0]) > 0
	if int(t[0]) > 0:
		e.sdfgi_cascades = t[0]
		e.sdfgi_min_cell_size = t[1]
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_16 if t[2] == 16 else RenderingServer.ENV_SDFGI_RAY_COUNT_32)
	RenderingServer.environment_set_ssr_half_size(t[3])

## TUNE=1 in a window: High with one setting changed at a time. Same camera ride for every variant, timed
## twice in opposite order, then one still picture and one taken in the middle of the ride (1080p).
func _tune() -> void:
	RenderingServer.render_loop_enabled = false
	var draw := Draw.new()
	draw.process_priority = 1 << 20
	draw.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(draw)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	root.content_scale_size = Vector2i(1920, 1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	change_scene_to_file("res://main.tscn")
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	var main := current_scene
	var g := root.get_node("G")
	g.set("missions_done", {"m1": true})
	(g.get("settings") as Dictionary)["quality"] = 2
	main.call("_on_start", false)
	main.get("hud").visible = false
	var look: Node3D = main.get("look")
	look.apply_quality()
	var sk: Node3D = main.get("skater")
	var cam := Camera3D.new()
	cam.fov = 70.0
	main.add_child(cam)
	var out := OS.get_environment("SHOT").get_base_dir()
	var names: Array = TUNES.keys()
	for id: String in OS.get_environment("TUNE").split(","):
		var from: Vector3 = g.get("city").get("marks")[{"plaza": "spawn", "yard": "yard", "row": "neon_row"}[id]]
		var way: Vector3 = {"plaza": Vector3(0, 0, -1), "yard": Vector3(0, 0, 1), "row": Vector3(0, 0, 1)}[id]
		paused = false
		sk.call("teleport", from + way * 4.0 + Vector3.UP * 0.2, way)
		await create_timer(1.0).timeout
		paused = true
		look._bolt_wait = 1e6
		cam.make_current()
		look.rain.visible = false
		cam.look_at_from_position(from + Vector3.UP * 1.9, from + way * 10.0 + Vector3.UP * 1.4)
		# one district for the whole test: a ride that crosses a border would leave its tint on the next picture
		look._district = {"plaza": "Diamond Plaza", "yard": "Razorback Yard", "row": "Neon Row"}[id]
		look._district_wait = 1e9
		await create_timer(6.0).timeout # the district colours ease in over a few seconds
		var times: Dictionary = {}
		for lap in 2:
			var order := names.duplicate()
			if lap == 1:
				order.reverse()
			for n: String in order:
				_tune_set(look, TUNES[n])
				cam.look_at_from_position(from + Vector3.UP * 1.9, from + way * 10.0 + Vector3.UP * 1.4)
				for i in 70:
					await draw.drawn
				if lap == 0:
					root.get_texture().get_image().save_png("%s/%s_still_%s.png" % [out, id, n.replace(" ", "_")])
				var rec: Array = times.get_or_add(n, [[], []])
				# 260 frames at 12 m/s for a 90 fps player, so cascades scroll exactly as they do in play
				for i in 260:
					var run := i * 12.0 / 90.0
					var p := from + way * run + Vector3(0, 1.9, 0)
					cam.look_at_from_position(p, p + way.rotated(Vector3.UP, sin(i * 0.03) * 0.5) * 10.0 - Vector3.UP * 0.5)
					var t0 := Time.get_ticks_usec()
					await draw.drawn
					rec[0].append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
					rec[1].append((Time.get_ticks_usec() - t0) / 1000.0)
					if lap == 0 and i == 130:
						root.get_texture().get_image().save_png("%s/%s_ride_%s.png" % [out, id, n.replace(" ", "_")])
						rec[1].pop_back()
		for n: String in names:
			var a: Array = times[n][0]
			var b: Array = times[n][1]
			a.sort()
			b.sort()
			_table.append("TUNE %-6s %-13s gpu med %.2f  p95 %.2f  p99 %.2f  worst %.2f | frame med %.2f  p95 %.2f  p99 %.2f  worst %.2f" % [id, n,
				a[a.size() / 2], a[int(a.size() * 0.95)], a[int(a.size() * 0.99)], a[-1], b[b.size() / 2], b[int(b.size() * 0.95)], b[int(b.size() * 0.99)], b[-1]])
	print("\n".join(_table))
	quit()

## Mean colour strength (HSV saturation weighted by value) of the picture without the HUD.
func _chroma(img: Image) -> float:
	var small := img.duplicate() as Image
	small.resize(320, 180, Image.INTERPOLATE_LANCZOS)
	var sum := 0.0
	var light := 0.0
	for y in small.get_height():
		for x in small.get_width():
			var c := small.get_pixel(x, y)
			sum += maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
			light += maxf(c.r, maxf(c.g, c.b))
	return sum / light

## OVER=1 in a window: a live yard fight in real Overclock, stopped twice; each moment is saved with the
## effect on (_on), with it off (_off), and once more at the entry punch (_kick). Prints the colour kept.
func _over_shot() -> void:
	change_scene_to_file("res://main.tscn")
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	var main := current_scene
	var g := root.get_node("G")
	g.set("missions_done", {"m1": true})
	main.call("_on_start", false)
	main.get("hud").visible = false
	var sk: Node3D = main.get("skater")
	var look: Node3D = main.get("look")
	var util: GDScript = load("res://ai/ai_util.gd")
	var gold: Color = (load("res://ai/gangster.gd") as GDScript).get_script_constant_map()["PARRY"]
	sk.set("use_virtual_input", true)
	for shot in 2:
		var at: Vector3 = g.get("city").get("marks")["yard"]
		main.get("crowd").call("clear", "over")
		sk.call("teleport", at + Vector3.UP * 0.2, Vector3.BACK)
		sk.set("velocity", Vector3.BACK * 9.0)
		main.get("crowd").call("spawn_wave", "thug", 6, at + Vector3(0, 0, 13), 5.0, "over")
		g.set("special", 1.0)
		sk.set("virtual_input", {"fwd": 1.0})
		await create_timer(0.5).timeout
		sk.set("virtual_input", {"fwd": 1.0, "overclock": 1.0})
		await create_timer(0.1).timeout
		var turn := "left" if shot == 0 else "right"
		sk.set("virtual_input", {"fwd": 1.0, turn: 1.0})
		await create_timer(0.75, true, false, true).timeout
		var here := sk.global_position
		var fwd := -sk.global_basis.z
		var side := fwd.cross(Vector3.UP)
		var props: Array[Node] = []
		for row: Array in [[gold, -1.5], [util.HOSTILE, 1.5]]:
			var ring: MeshInstance3D = util.arc(main, row[0], 1.0)
			util.set_arc(ring, here + fwd * 2.2 + side * float(row[1]) + Vector3(0, 0.06, 0), 0.75)
			props.append(ring)
		await create_timer(0.12, true, false, true).timeout
		var was: bool = sk.get("overclock")
		paused = true
		await process_frame
		await process_frame
		var on := root.get_texture().get_image()
		on.save_png(OS.get_environment("SHOT").replace(".png", "_%d_on.png" % shot))
		sk.set("overclock", false)
		look.set_mood("play", 0.05)
		for s: Dictionary in look.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.get("_slices") != null)[0].get("_slices"):
			(s.root as Node3D).visible = false
			s.life = 0.0
		await create_timer(1.2, true, false, true).timeout
		var off := root.get_texture().get_image()
		off.save_png(OS.get_environment("SHOT").replace(".png", "_%d_off.png" % shot))
		sk.set("overclock", true)
		look.set_mood("overclock", 0.05)
		await process_frame
		await process_frame
		var kick := root.get_texture().get_image()
		kick.save_png(OS.get_environment("SHOT").replace(".png", "_%d_kick.png" % shot))
		print("OVER shot %d live overclock %s, colour kept %.0f%%, at the punch %.0f%% (kick %.2f)" % [shot, was, 100.0 * _chroma(on) / _chroma(off), 100.0 * _chroma(kick) / _chroma(off), look._kick])
		sk.set("overclock", was)
		paused = false
		for p in props:
			p.queue_free()
		await create_timer(0.3).timeout
	quit()

## WARN=1 in a window: combat's own gold and red ground warnings beside the rider, in the Overclock grade.
func _warn_shot() -> void:
	change_scene_to_file("res://main.tscn")
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	var main := current_scene
	root.get_node("G").set("missions_done", {"m1": true})
	main.call("_on_start", false)
	await create_timer(1.5).timeout
	var util: GDScript = load("res://ai/ai_util.gd")
	var at: Vector3 = main.get("skater").global_position
	var gold: Color = (load("res://ai/gangster.gd") as GDScript).get_script_constant_map()["PARRY"]
	var x := -1.8
	for c: Color in [gold, util.HOSTILE]:
		var ring: MeshInstance3D = util.arc(main, c, 1.0)
		util.set_arc(ring, at + Vector3(x, 0.05, -2.0), 0.75)
		util.lane(main, c, at + Vector3(x, 0.0, -3.4), at + Vector3(x, 0.0, -8.0), 1.0)
		main.get("crowd").call("spawn", "thug", at + Vector3(x, 0.1, -3.2), {"tag": "warn"})
		x = 1.8
	main.get("look").set_mood("overclock", 0.05)
	await create_timer(0.5).timeout
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()

## BREATH=1 in a window: the hero's face on the title screen, 24 crops over 9 seconds on one sheet.
func _breath_shot() -> void:
	change_scene_to_file("res://main.tscn")
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	await create_timer(2.0).timeout
	var sheet := Image.create_empty(6 * 260, 4 * 260, false, Image.FORMAT_RGB8)
	for i in 24:
		await create_timer(0.375).timeout
		var at := Vector2(root.size) * Vector2(0.626, 0.36) # the title keeps him right of centre
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(img, Rect2i(int(at.x) - 130, int(at.y) - 130, 260, 260), Vector2i(i % 6, i / 6) * 260)
	sheet.save_png(OS.get_environment("SHOT"))
	quit()

## SIGHT=1 in a window: two thugs put between lens and rider, one of them against the glass, saved to
## SHOT with the dissolve on and to SHOT + ".off.png" without it.
func _sight_shot() -> void:
	change_scene_to_file("res://main.tscn")
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	var main := current_scene
	root.get_node("G").set("missions_done", {"m1": true})
	main.call("_on_start", false)
	await create_timer(2.0).timeout
	var cam := root.get_camera_3d()
	var hero: Vector3 = main.get("skater").global_position
	var flat := hero - cam.global_position
	flat.y = 0.0
	var side := flat.normalized().cross(Vector3.UP)
	var look: Node3D = main.get("look")
	for at: Vector3 in [flat * 0.28 + side * 0.45, flat * 0.55 - side * 0.1]:
		var spot := Vector3(cam.global_position.x, hero.y, cam.global_position.z) + at
		main.get("crowd").call("spawn", "thug", spot, {"tag": "sight"})
	# held where they stand, or they walk out of the way and prove nothing
	await create_timer(0.1).timeout
	for n: Node in main.get("crowd").get("actors"):
		if str(n.get("tag")) == "sight":
			n.process_mode = Node.PROCESS_MODE_DISABLED
	await create_timer(0.8).timeout
	print("SIGHT materials fed: ", look._cutaway.size(), " rider at ", main.get("skater").global_position, " lens ", cam.global_position)
	paused = true
	await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	look.process_mode = Node.PROCESS_MODE_DISABLED
	for w: WeakRef in look._cutaway:
		if w.get_ref():
			(w.get_ref() as ShaderMaterial).set_shader_parameter("sight_a", Vector4.ZERO)
			(w.get_ref() as ShaderMaterial).set_shader_parameter("sight_people", 0.0)
	for m: Node in main.get("crowd").find_children("*", "GeometryInstance3D", true, false):
		(m as GeometryInstance3D).transparency = 0.0
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("SHOT") + ".off.png")
	quit()

## Frames drawn back to back, so neither vsync nor the display can hide the real price.
func _ms(frames := 60) -> float:
	for i in 12:
		await process_frame
	RenderingServer.force_sync()
	var best := INF
	for k in 3:
		var t0 := Time.get_ticks_usec()
		for i in frames:
			RenderingServer.force_draw(false)
		RenderingServer.force_sync()
		best = minf(best, (Time.get_ticks_usec() - t0) / 1000.0 / frames)
	return best

## Shader pipelines compiled so far for something about to be drawn: any new one in play is a hitch.
func _pipelines() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE))

func _cost() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	change_scene_to_file("res://main.tscn")
	var last := Time.get_ticks_usec()
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	var main := current_scene
	var g := root.get_node("G")
	g.set("missions_done", {"m1": true})
	main.call("_on_start", false)
	await create_timer(1.5).timeout
	if OS.get_environment("COST") == "fast": # frame cost only, with a crowd in view; compare two builds with it
		await _cost_fast(main)
		return
	# hitches: fire every effect and mood for the first time in play and watch the frame time
	var look: Node3D = main.get("look")
	var vfx: GDScript = load("res://look/vfx.gd")
	var steps: Array[Callable] = []
	for kind: String in vfx.KINDS:
		steps.append(func() -> void: vfx.burst(main.get("skater").global_position + Vector3(0, 0.3, -3), kind))
	for mood: String in ["chase", "overclock", "boss", "play"]:
		steps.append(func() -> void: look.set_mood(mood, 0.2))
	var where: Dictionary = g.get("city").get("marks")
	# the real thing, slices and all, held for a while with him moving
	steps.append(func() -> void:
		main.get("skater").set("use_virtual_input", true)
		main.get("skater").set("virtual_input", {"fwd": 1.0, "left": 0.4})
		main.get("skater").set("velocity", Vector3(0, 0, -8))
		main.get("skater").set("overclock", true))
	steps.append(func() -> void: main.get("skater").set("overclock", false))
	var stops: PackedStringArray = ["yard", "heights", "cut", "hq", "shop", "neon_row", "roof_west", "mega_top", "boss_arena", "loop_b", "cut_north"]
	stops += stops # the second lap shows what a jump costs when nothing is new
	for id in stops:
		steps.append(func() -> void: main.get("skater").call("teleport", where[id] + Vector3.UP * 0.2, Vector3.FORWARD))
	steps.append(func() -> void: main.get("crowd").call("spawn_wave", "thug", 6, main.get("skater").global_position + Vector3(0, 0, -8), 5.0, "cost"))
	var names: PackedStringArray = vfx.KINDS + PackedStringArray(["chase", "overclock", "boss", "play", "OC live", "OC ends"]) + stops + PackedStringArray(["six thugs"])
	var idle := 0.0
	last = Time.get_ticks_usec()
	for i in 60:
		await process_frame
		idle = maxf(idle, (Time.get_ticks_usec() - last) / 1000.0)
		last = Time.get_ticks_usec()
	_table.append("HITCH idle worst %.1f ms" % idle)
	# which system a jump across the map is paying for
	for without: String in ["sdfgi", "rain cover", "moon shadows"]:
		names.append("-" + without)
		steps.append(func() -> void:
			look.environment.sdfgi_enabled = without != "sdfgi"
			look.rain.get("_cover").visible = without != "rain cover"
			look.moon.shadow_enabled = without != "moon shadows"
			await create_timer(0.0).timeout)
		for id: String in ["heights", "cut", "yard"]:
			names.append("  " + id)
			steps.append(func() -> void: main.get("skater").call("teleport", where[id] + Vector3.UP * 0.2, Vector3.FORWARD))
	for i in steps.size():
		var built := _pipelines()
		steps[i].call()
		var worst := 0.0
		for k in 24:
			await process_frame
			worst = maxf(worst, (Time.get_ticks_usec() - last) / 1000.0)
			last = Time.get_ticks_usec()
		_table.append("HITCH %-10s worst %.1f ms, pipelines built %d" % [names[i], worst, _pipelines() - built])
	if OS.get_environment("COST") == "hitch":
		print("\n".join(_table))
		quit()
		return
	paused = true
	var marks: Dictionary = g.get("city").get("marks")
	var settings: Dictionary = g.get("settings")
	look.moon.shadow_enabled = true
	look.apply_quality()
	for id: String in ["spawn", "neon_row"]:
		paused = false
		main.get("skater").call("teleport", marks[id] + Vector3.UP * 0.2, Vector3.FORWARD)
		await create_timer(1.5).timeout
		paused = true
		for q in 3:
			settings["quality"] = q
			look.apply_quality()
			_table.append("COST %-9s %-7s %.2f ms  draws %d" % [id, look.TIERS[q].name, await _ms(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		var e: Environment = look.environment
		for feature: String in ["sdfgi_enabled", "ssr_enabled", "ssao_enabled", "ssil_enabled", "volumetric_fog_enabled", "glow_enabled"]:
			e.set(feature, false)
			_table.append("COST %-9s High without %-24s %.2f ms" % [id, feature, await _ms()])
			e.set(feature, true)
		for part: String in ["rain", "moon"]:
			if part == "rain":
				look.rain.visible = false
			else:
				look.moon.shadow_enabled = false
			_table.append("COST %-9s High without %-24s %.2f ms" % [id, part + (" shadows" if part == "moon" else ""), await _ms()])
			look.rain.visible = true
			look.moon.shadow_enabled = true
	print("\n".join(_table))
	quit()

func _cost_fast(main: Node) -> void:
	var look: Node3D = main.get("look")
	var marks: Dictionary = root.get_node("G").get("city").get("marks")
	var settings: Dictionary = root.get_node("G").get("settings")
	for id: String in ["spawn", "yard", "neon_row", "boss_arena"]:
		paused = false
		seed(7)
		main.get("skater").call("teleport", marks[id] + Vector3.UP * 0.2, Vector3.FORWARD)
		main.get("crowd").call("spawn_wave", "thug", 6, main.get("skater").global_position + Vector3(0, 0, -8), 4.0, "cost")
		await create_timer(1.2).timeout
		paused = true
		for q: int in [2, 1, 0, 2]:
			settings["quality"] = q
			look.apply_quality()
			print("COST %-10s %-7s %.2f ms  draws %d" % [id, look.TIERS[q].name, await _ms(40), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		main.get("crowd").call("clear", "cost")
	quit()

func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		print("FAIL ", what)

func _run() -> void:
	var look_script: GDScript = load("res://look/look.gd")
	var vfx: GDScript = load("res://look/vfx.gd")
	_check(look_script != null and look_script.can_instantiate(), "look.gd loads")
	_check(vfx != null and vfx.can_instantiate(), "vfx.gd loads")

	var dir := "res://look/shaders/"
	var count := 0
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gdshader"):
			var s: Shader = load(dir + file)
			# a shader that fails to compile reports no uniforms (every look shader declares some)
			_check(not s.get_shader_uniform_list().is_empty(), "shader compiles: " + file)
			# depth fog on an additive surface is added as light: far away it draws a pale silhouette
			_check(not s.code.contains("blend_add") or s.code.contains("fog_disabled"), "additive shader takes no fog: " + file)
			count += 1
	print("shaders checked: ", count)

	for id: String in look_script.MATERIAL_IDS:
		var m: Material = look_script.mat(id)
		_check(m != null, "material " + id)
		if m is ShaderMaterial:
			_check(not (m as ShaderMaterial).shader.get_shader_uniform_list().is_empty(), "shader of " + id)
		_check(look_script.mat(id) == m, "material cached " + id)
	print("materials checked: ", look_script.MATERIAL_IDS.size())
	_check(look_script.neon(Color.RED, 2.0) != null, "neon")
	_check(look_script.poster(null, 1.0) != null, "poster")
	_check(look_script.rim_material(Color.RED) != null, "rim material")

	var look: Node3D = look_script.new()
	root.add_child(look)
	# a script that fails to load inside _ready would otherwise only print an error
	for file in ["look.gd", "vfx.gd", "rain.gd", "rider_fx.gd", "police.gd", "hero_light.gd", "city_pass.gd", "characters.gd", "line_glow.gd", "street_light.gd", "ghosts.gd", "floods.gd", "mirror.gd"]:
		_check((load("res://look/" + file) as GDScript).can_instantiate(), "script compiles: " + file)
	for mood: String in look_script.MOODS:
		look.set_mood(mood, 0.01)
	look.set_speed(1.0)
	look._on_boss("BOSS", 1.0)
	_check(look.mood == "boss", "boss bar switches the mood")
	look._on_boss("BOSS", -1.0)
	look._on_hp(50.0, 100.0)
	look._on_hp(51.0, 100.0)
	look._damage = 0.0
	look.flash_damage()
	_check(look._damage == 0.0, "healing does not pulse red")
	look.flash_damage()
	_check(look._damage > 0.0, "damage pulses")
	var holder := Node3D.new()
	root.add_child(holder)
	look_script.hero_light(holder)
	var sp: GPUParticles3D = vfx.sparks(holder, Color.ORANGE)
	sp.emitting = true
	_check(vfx.trail(holder, Color.CYAN, 0.1, 0.3) != null, "trail")
	for kind: String in ["land", "coin", "explosion", "hit", "bail_dust", "ricochet", "cash", "spray", "shockwave", "boost", "overclock", "smash"]:
		vfx.burst(Vector3.ZERO, kind)
	for i in 10:
		holder.position.x += 0.3
		await process_frame
	_behaviours(look_script, vfx, look)
	_lamps(look)
	await _sight(look_script)
	await _contact()
	_ground(look_script)
	_smears()
	_heights(look)
	_reflections()
	_places(look_script, look)
	await _weather(vfx, look)
	_blows()
	await _behaviours_live(vfx, look)
	print("test_look: %d failure(s) in %d checks" % [_fails, _checks])
	quit(1 if _fails > 0 else 0)

## Enemies dissolve, the hero never does.
func _sight(look_script: GDScript) -> void:
	var human: GDScript = load("res://player/humanoid.gd")
	for kind: String in ["hero", "thug"]:
		var person: Node3D = human.create(kind)
		root.add_child(person)
		await process_frame
		await process_frame
		var fed := false
		for mi: MeshInstance3D in person.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count() if mi.mesh else 0:
				fed = fed or look_script.cuts_away(mi.get_active_material(i))
		_check(fed == (kind != "hero"), "%s dissolves near the lens: %s" % [kind, fed])
		person.queue_free()
	var people: Node = null
	for c in root.find_children("*", "", true, false):
		if c.get_script() and (c.get_script() as Script).resource_path == "res://look/characters.gd":
			people = c
	var air := (people._breath as GPUParticles3D).process_material as ParticleProcessMaterial
	_check(air.color.a < 0.2 and air.color.v < 0.35, "breath is a faint grey, not a white ball over the face: %s" % air.color)
	var body := MeshInstance3D.new()
	var skin := StandardMaterial3D.new()
	body.material_overlay = skin
	people._outline(body, false)
	_check(body.material_overlay == null, "outline goes with the body")
	var lens := Vector3(0, 2, 3.3)
	var rider := Vector3(0, 1, 0)
	_check(people.dissolves(lens, rider, Vector3(0.4, 1.2, 1.5)) and people.dissolves(lens, rider, Vector3(1.0, 2, 4.5)), "outline off in the corridor and at the glass")
	_check(not people.dissolves(lens, rider, Vector3(0, 1, -2)) and not people.dissolves(lens, rider, Vector3(4, 1, 1)), "outline stays behind and beside the rider")
	people._outline(body, true)
	_check(body.material_overlay == skin, "and comes back")
	body.free()

## Whoever stands near the lens has the street dark under each sole, and it is off his shins and gone when he jumps.
func _contact() -> void:
	var people: Node = null
	for c in root.find_children("*", "", true, false):
		if c.get_script() and (c.get_script() as Script).resource_path == "res://look/characters.gd":
			people = c
	var far := Vector3(400, 0, 400)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(20, 1, 20)
	shape.position.y = -0.5
	ground.add_child(shape)
	root.add_child(ground)
	ground.global_position = far
	var person: Node3D = (load("res://player/humanoid.gd") as GDScript).create("thug")
	root.add_child(person)
	person.global_position = far
	var before := root.get_viewport().get_camera_3d()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(far + Vector3(0, 1.6, 5), far + Vector3.UP)
	cam.current = true
	for i in 6:
		await physics_frame
	people._wait = 0.0
	await process_frame
	await process_frame
	var bodies: Array = person.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.mesh != null)
	_check(not bodies.is_empty() and bodies.all(func(m: MeshInstance3D) -> bool: return m.layers & 1 == 0 and m.layers & people.PEOPLE != 0), "a shadow on the ground cannot lie on somebody's shins")
	var soles: Array = [people._feet[0], people._feet[1]]
	_check(soles.all(func(d: Decal) -> bool: return d.visible and d.cull_mask == 1 and d.modulate.a > 0.9), "dark under both soles: %.2f %.2f" % [soles[0].modulate.a, soles[1].modulate.a])
	_check(soles.all(func(d: Decal) -> bool: return absf(d.global_position.y) < 0.02) and soles[0].global_position.distance_to(soles[1].global_position) > 0.08, "one print each, on the ground")
	_check(soles[0].texture_orm != null and people._blobs[0].texture_orm != null, "and it takes the mirror out of a wet street")
	person.global_position.y = 1.0
	await process_frame
	await process_frame
	_check(soles.all(func(d: Decal) -> bool: return d.modulate.a < 0.05 and absf(d.global_position.y) < 0.02), "in the air the prints are gone")
	person.global_position = far + Vector3(0, 0, -30)
	await process_frame
	await process_frame
	_check(not soles[0].visible and not people._blobs[0].visible, "nobody near, no shadows")
	var seen: PackedVector4Array = people.boxes(cam, [person, null], root.get_visible_rect().size)
	_check(seen.size() == 8 and absf(seen[0].x - 0.5) < 0.02 and seen[0].w > seen[0].z and seen[1] == Vector4.ZERO, "the smear leaves out the place where he stands: %s" % seen[0])
	cam.free()
	if before:
		before.current = true
	person.free()
	ground.free()

## Which signs a wet street shows, and how they are handed to it.
## The floor of a terrace is not dimmed like the Yard's, and nothing sweeps a city that is still being built.
func _heights(look: Node3D) -> void:
	var text := FileAccess.get_file_as_string("res://look/shaders/ground.gdshaderinc")
	var line := text.substr(text.find("float fight_ground(vec3 p)")).get_slice("return ", 1).get_slice(";", 0)
	var e := Expression.new()
	_check(e.parse(line, ["p"]) == OK, "fight_ground reads as one line: " + line)
	var at := func(p: Vector3) -> float: return float(e.execute([p]))
	_check(at.call(Vector3(110, 0.15, 110)) == 1.0 and at.call(Vector3(100, 0.15, -80)) == 1.0 and at.call(Vector3(0, 0.15, 0)) == 0.0, "the Yard and the Heights' street are fight ground, the plaza is not")
	_check(at.call(Vector3(98, 6.0, -131)) == 0.0 and at.call(Vector3(128, 6.0, -126)) == 0.0, "a terrace is not dimmed like the Yard: %.2f" % at.call(Vector3(98, 6.0, -131)))
	var city := Node3D.new()
	var blocks := Node3D.new()
	blocks.name = "CityBlocks"
	city.add_child(blocks)
	_check(look.half_built(city), "streets without their parks: still being built")
	var parks := Node3D.new()
	parks.name = "SkateParks"
	city.add_child(parks)
	_check(not look.half_built(city), "with them: built")
	city.free()

class FightStub extends Node3D:
	var kind := "thug"
	var hp := 10.0

## Every sign worth seeing lies in the wet floor, below where its mirror image is, the far big ones too.
func _smears() -> void:
	var mirror: GDScript = load("res://look/mirror.gd")
	var men: Array = []
	for x: float in [3.0, -4.0, 20.0]:
		var man: Node3D = (load("res://player/humanoid.gd") as GDScript).create("thug")
		var actor := FightStub.new()
		actor.add_child(man)
		root.add_child(actor)
		actor.position = Vector3(x, 0, 0)
		men.append(actor)
	_check(mirror.brawl(Vector3.ZERO, men) and not mirror.brawl(Vector3.ZERO, [men[0], men[2]]), "two hostile men within ten metres are a brawl, one is not")
	men[1].hp = 0.0
	_check(not mirror.brawl(Vector3.ZERO, men), "a man down does not count")
	for man: Node in men:
		man.free()
	var list: Array = [[Vector3(0, 4, -20), Color.RED, 1.0], [Vector3(0, 4, 20), Color.GREEN, 1.0], [Vector3(0, 40, -200), Color.CYAN, 3.0], [Vector3(0, -3, -10), Color.BLUE, 3.0]]
	for i in 60:
		list.append([Vector3(i - 30, 3, -30), Color.WHITE, 1.8])
	var got: PackedInt32Array = mirror.brightest(list, Vector3(0, 2, 0), 0.0)
	_check(got.has(0) and got.has(1) and got.has(2) and not got.has(3) and got.size() <= 56, "behind the lens too, far big ones too, nothing under the floor: %d" % got.size())
	var near: Array = mirror.smear_of(list[0], Vector3(0, 2, 0), 0.0)
	var east: Array = mirror.smear_of([Vector3(20, 4, 0), Color.RED, 1.0], Vector3(0, 2, 0), 0.0)
	var box: Rect2 = near[0]
	var size: Vector2i = mirror.get_script_constant_map()["SMEAR"]
	var row := (6.0 / 20.0) / (6.0 / 20.0 + 0.3) * size.y # where the mirror image of that sign is
	_check(box.position.y < row and box.end.y > row + 20.0 and box.size.y > box.size.x * 2.0, "a long smear from the image towards the viewer: %s, image at %.0f" % [box, row])
	var shown: Dictionary = {}
	mirror.fade(shown, PackedInt32Array([0, 1]), 0.1)
	mirror.fade(shown, PackedInt32Array([1, 2]), 0.1)
	_check(absf(shown[0] - 0.9) < 0.001 and shown[1] == 1.0 and absf(shown[2] - 0.1) < 0.001, "a sign fades in and out of the floor, none pops: %s" % shown)
	_check(absf((east[0] as Rect2).get_center().x - box.get_center().x) > size.x * 0.2, "each in its own direction")

## The floors know what stands on them and where water gathers, and no tube of light says nothing about how thin it is.
func _ground(look_script: GDScript) -> void:
	var mirror: GDScript = load("res://look/mirror.gd")
	for id: String in ["asphalt_wet", "concrete", "brick"]:
		var m := look_script.mat(id) as ShaderMaterial
		_check(m.get_shader_parameter("contacts_tex") == mirror.contacts() and m.get_shader_parameter("kerb_tex") == mirror.kerbs(), "%s takes contact shade and kerb water" % id)
	var person: Node3D = (load("res://player/humanoid.gd") as GDScript).create("thug")
	root.add_child(person)
	person.global_position = Vector3(20, 3, 20)
	var rows: Array = mirror.shade_of(person)
	var a := Vector3(rows[1].r, rows[1].g, rows[1].b)
	var b := Vector3(rows[2].r, rows[2].g, rows[2].b)
	_check(rows[0].a > 1.0 and absf(a.y - 3.0) < 0.12 and absf(b.y - 3.0) < 0.12 and a.distance_to(b) > 0.08, "a patch of shade under each sole, on his ground: %s %s" % [a, b])
	person.free()
	var t0 := Time.get_ticks_msec()
	mirror.kerb([[Vector3(10, 0.15, 10), Vector3(14, 0.15, 10)]])
	var img: Image = mirror.get("_kerb_image")
	var at := func(x: float, z: float) -> Color:
		var from: Vector2 = mirror.get_script_constant_map()["KERB_FROM"]
		return img.get_pixel(int((x - from.x) * 2.0), int((z - from.y) * 2.0))
	_check(at.call(12.2, 10.2).r > 0.9 and absf(at.call(12.2, 10.2).g - 0.15) < 0.01 and at.call(12.2, 13.0).r == 0.0, "water stands along the kerb and nowhere else (%d ms)" % (Time.get_ticks_msec() - t0))
	var holder := Node3D.new()
	root.add_child(holder)
	var kit: RefCounted = (load("res://world/skate_kit.gd") as GDScript).new(holder, null)
	kit.call("begin", "Plaza")
	kit.call("tube", PackedVector3Array([Vector3(0, 1, 0), Vector3(4, 1, 0)]), 0.011, "neon_blue", false, 4)
	kit.call("ribbon", PackedVector3Array([Vector3(0, 0, 2), Vector3(4, 0, 2)]), 0.03, "neon_blue")
	kit.call("strip", "neon_blue", Vector3(0, 1, 4), Vector3(4, 1, 4), 0.022, Vector3.BACK)
	kit.call("commit")
	kit.call("flush")
	var arrays: Array = (holder.find_child("Plaza_neon_v", false, false) as MeshInstance3D).mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var wrong := 0
	for i in uv.size():
		var out := Vector3(uv[i].x, uv[i].y, uv2[i].x).length()
		var v: Vector3 = arrays[Mesh.ARRAY_VERTEX][i]
		var want := 0.011 if v.y > 0.5 and v.z < 1.0 else (0.015 if v.y < 0.5 else 0.011)
		wrong += int(absf(out - want) > 0.0005)
	_check(uv.size() == 4 * 6 + 6 + 6 and wrong == 0, "every corner of a neon line says how far it lies from its middle: %d of %d wrong" % [wrong, uv.size()])
	holder.free()

func _reflections() -> void:
	var fx: GDScript = load("res://look/rider_fx.gd")
	_check(fx.under_him(0.0) > 0.6 and fx.under_him(0.6) < 0.2 and fx.under_him(1.5) < 0.2 and fx.under_him(4.0) > 0.25, "his own shadow pales as he jumps: no dark disc between him and the lens")
	var mirror: GDScript = load("res://look/mirror.gd")
	var list: Array = [[Vector3(0, 4, -20), Color.RED, 1.0], [Vector3(0, 4, 30), Color.GREEN, 3.0], [Vector3(0, 4, -8), Color.BLUE, 1.0], [Vector3(0, 40, -900), Color.WHITE, 3.0]]
	var got: PackedInt32Array = mirror.pick(list, Vector3(0, 2, 0), Vector3.FORWARD, 8)
	_check(got == PackedInt32Array([2, 0]), "nearest first, none behind the lens or out of reach: %s" % got)
	list.append([Vector3(0.5, 4, -8.5), Color.BLUE, 0.9])
	list.append([Vector3(9, 1, -60), Color.CYAN, 1.8])
	list.append([Vector3(-9, 20, -60), Color.RED, 1.8])
	_check(mirror.pick(list, Vector3(0, 2, 0), Vector3.FORWARD, 3) == PackedInt32Array([2, 0, 6]), "one sign counts once, and a high one before a low one as far off: %s" % mirror.pick(list, Vector3(0, 2, 0), Vector3.FORWARD, 9))
	var m: Node = mirror.new()
	root.add_child(m)
	m.adopt(list)
	_check(m.around(Vector3.ZERO)[2] == 0.0, "no sign on, no light from signs")
	m._on[0] = 0
	m._level[0] = 1.0
	var by: Array = m.around(Vector3(0, 1, -16))
	_check(by[2] > 0.5 and (by[0] as Color).r > 0.9 and (by[0] as Color).b < 0.1 and (by[1] as Vector3).z < 0.0, "beside a red sign the light is red and comes from there")
	m.free()

## The arena stands in front of haze, Voss is lit from behind across all of it, and a fight takes the warnings' colours off the lamps.
func _places(look_script: GDScript, look: Node3D) -> void:
	var moods: Dictionary = look_script.MOODS
	_check(moods.boss.fog_far < 100.0 and moods.boss.fog_near >= 18.0 and moods.play.fog_far > 200.0, "the towers behind the throne sink back, the men on the floor do not")
	var people: GDScript = load("res://look/characters.gd")
	var kinds: Array = []
	for kind: String in ["boss", "thug"]:
		var body: Node3D = (load("res://player/humanoid.gd") as GDScript).create(kind)
		kinds.append(people._rim_reach(body))
		body.free()
	var edge: Color = people.ROLE_RIM["boss"][0]
	_check(kinds[0] > 40.0 and kinds[1] < 20.0 and edge.b > edge.r, "Voss alone keeps his cold edge from across the arena: %s" % [kinds])
	var floods: Node3D = (load("res://look/floods.gd") as GDScript).new()
	var rig := Node3D.new()
	root.add_child(rig)
	floods._rig = rig
	floods._hang(Vector3.ZERO, Color("ffb27a"), 8.0)
	floods._hang(Vector3.ZERO, Color("b4ccff"), 8.0)
	var cold: Color = floods.spots[1].light_color
	floods.hush(1.0)
	var calm: Color = floods.spots[0].light_color
	_check(calm.b > calm.r - 0.1 and floods.spots[1].light_color == cold, "in a fight orange lamps go white: %s" % calm)
	floods.hush(0.0)
	_check((floods.spots[0].light_color as Color).is_equal_approx(Color("ffb27a")), "and come back")
	rig.free()
	floods.free()
	var e: Environment = look.environment
	_check(e.get("glow_levels/5") < 0.2 and e.get("glow_levels/6") == 0.0 and e.glow_hdr_luminance_cap < 2.5, "a halo round the letters, no veil over them")

## Whoever is knocked into a wall flashes no longer than whoever is hit: 60 ms at the most.
func _blows() -> void:
	var man: Node = (load("res://ai/gangster.gd") as GDScript).new()
	man._wall_slam(20.0)
	var strong: float = man._hull_hit
	_check(strong > 0.0 and strong / 8.0 <= 0.06, "a man thrown against a wall is no white dummy: %.0f ms" % (strong / 8.0 * 1000.0))
	man.free()

## Rain is short, shorter still when time stands; smoke is dark, small and gone by the clock even when a blow slows the game.
func _weather(vfx: GDScript, look: Node3D) -> void:
	var rain: Node3D = look.rain
	_check(rain._layers.size() == 2 and rain.LAYERS.all(func(l: Array) -> bool: return l[3] < 0.5), "two layers of drops, none longer than half a metre")
	var m: ShaderMaterial = (rain._layers[1].draw_pass_1 as QuadMesh).material
	var falling: Vector2 = m.get_shader_parameter("size")
	rain.freeze(1.0)
	var hanging: Vector2 = m.get_shader_parameter("size")
	rain.freeze(0.0)
	_check(hanging.y < falling.y * 0.4 and (m.get_shader_parameter("size") as Vector2).is_equal_approx(falling), "in Overclock the drops gather, they do not hang like strings: %s, %s" % [falling, hanging])
	var n := Node3D.new()
	root.add_child(n)
	var cloud: GPUParticles3D = vfx._smoke(n, 9, 0.7, 2.6, 0.7, Color(0.2, 0.21, 0.27, 0.45), 0.22, 0.8)
	var puff: ShaderMaterial = (cloud.draw_pass_1 as QuadMesh).material
	_check(puff.render_priority < 0 and is_equal_approx(puff.get_shader_parameter("dense"), 0.45), "smoke lies under every warning and never covers whole")
	Engine.time_scale = 0.25
	var pace: float = vfx.pace()
	Engine.time_scale = 1.0
	_check(is_equal_approx(pace, 4.0), "slowed time does not hold the smoke up: %.1f" % pace)
	vfx.shield(Vector4.ZERO, Vector4(1, 2, -9, 1.7))
	_check(puff.get_shader_parameter("clear_of") == Vector4(1, 2, -9, 1.7), "and it opens in front of Voss")
	vfx.shield(Vector4.ZERO)
	n.free()

## Spots go to the nearest lamps, stay within the tier's number, and leaves get their own light.
func _lamps(look: Node3D) -> void:
	var city := Node3D.new()
	root.add_child(city)
	for i in 8:
		var l := OmniLight3D.new()
		l.omni_range = 13.0
		l.position = Vector3(i * 10.0, 6.0, 0.0)
		city.add_child(l)
	var crown := MeshInstance3D.new()
	crown.mesh = QuadMesh.new()
	var leaf := ShaderMaterial.new()
	leaf.shader = Shader.new()
	leaf.shader.code = "shader_type spatial; uniform sampler2D card; void fragment() { ALBEDO = texture(card, UV).rgb; }"
	leaf.set_shader_parameter("card", load("res://assets/tex/logo.png"))
	crown.material_override = leaf
	city.add_child(crown)
	var street: Node3D = look.street
	street.adopt(city)
	_check(street.lamps.size() == 8 and crown.layers & street.LEAF_LAYER != 0, "lamps and crowns found")
	street.apply_quality(2)
	street._assign(Vector3.ZERO)
	var at: Array = street._at
	_check(at[0] == street.lamps[0] and at.count(null) == 1, "spots sit on the lamps in reach, nearest first")
	street._assign(Vector3(70, 0, 0))
	_check(not street._at.has(street.lamps[0]) and street._at.has(street.lamps[7]), "and follow the rider")
	(street.lamps[0] as OmniLight3D).visible = false
	street._assign(Vector3.ZERO)
	_check(not street._at.has(street.lamps[0]) and street._at.has(street.lamps[1]), "a lamp that is switched off gets no spot")
	street.apply_quality(0)
	street._assign(Vector3.ZERO)
	_check(street._at.count(null) == 4, "none on Low")
	look.apply_quality()
	city.free()

func _behaviours(look_script: GDScript, vfx: GDScript, look: Node3D) -> void:
	# glowing gold keeps its hue under the cap, and dim colours are left alone
	var gold := Color(1.0, 0.69, 0.125) * 2.4
	gold.a = 1.0
	var calm: Color = look_script.tame(gold)
	_check(calm.r * 0.3 + calm.g * 0.59 + calm.b * 0.11 < 0.9 and absf(calm.g / calm.r - 0.69) < 0.01, "tame keeps gold gold")
	_check(look_script.tame(Color(0.2, 0.1, 0.1)) == Color(0.2, 0.1, 0.1), "tame leaves dim colours")
	# what stands between lens and rider
	var people: GDScript = load("res://look/characters.gd")
	var eye := Vector3(0, 2, 5)
	var hero := Vector3(0, 1, 0)
	_check(people.blocking(eye, hero, Vector3(0, 1.6, 3), 0.6) > 0.95, "someone in the line of sight fades")
	_check(people.blocking(eye, hero, Vector3(3, 1.6, 3), 0.6) == 0.0, "someone beside it does not")
	_check(people.blocking(eye, hero, Vector3(0, 1, -3), 0.6) == 0.0, "someone behind the rider does not")
	_check(people.blocking(eye, hero, Vector3(0, 1, -0.4), 0.6) == 0.0, "an opponent at arm's length does not")
	# every district has its own grade and air
	var seen: Dictionary = {}
	for d: String in look_script.DISTRICT_GRADES:
		_check(look_script.DISTRICT_AIR.has(d), "air for " + d)
		seen[look_script.DISTRICT_GRADES[d][2]] = true
	_check(seen.size() == look_script.DISTRICT_GRADES.size(), "districts differ")
	# tiers get cheaper downwards
	var g := root.get_node_or_null("G")
	if g:
		var keep: int = g.get("settings")["quality"]
		g.get("settings")["quality"] = 0
		look.apply_quality()
		_check(not look.environment.ssr_enabled and not look.environment.sdfgi_enabled and root.scaling_3d_scale < 1.0, "Low drops SSR, SDFGI and resolution")
		g.get("settings")["quality"] = 2
		look.apply_quality()
		_check(look.environment.ssr_enabled and look.environment.sdfgi_enabled and root.scaling_3d_scale == 1.0, "High restores them")
		g.get("settings")["quality"] = keep
		look.apply_quality()
	# a neon surface left at the shader's default colour must not break the city sweep
	var city := Node3D.new()
	root.add_child(city)
	var tube := MeshInstance3D.new()
	tube.mesh = BoxMesh.new()
	var bare := Look.shader_mat("neon")
	tube.material_override = bare
	tube.position = Vector3(3.5, 3.5, 3.5) # the middle of one light cell
	city.add_child(tube)
	(load("res://look/city_pass.gd") as GDScript).run(city)
	var lamps := city.find_children("*", "OmniLight3D", true, false)
	_check(lamps.size() == 1 and (lamps[0] as OmniLight3D).light_color.b > 0.9, "neon without a colour parameter spills default blue")
	# the parks' merged tubes light their surroundings too: a third of the street lamps hang on this
	var park := Node3D.new()
	root.add_child(park)
	var merged := tube.duplicate() as MeshInstance3D
	var skin := ShaderMaterial.new()
	skin.shader = load("res://world/parks/merge_neon.gdshader")
	merged.material_override = skin
	park.add_child(merged)
	(load("res://look/city_pass.gd") as GDScript).run(park)
	_check(park.find_children("*", "OmniLight3D", true, false).size() == 1, "the parks' neon spills light as well")
	park.free()
	var tubes := Node3D.new()
	root.add_child(tubes)
	var arrays: Array = BoxMesh.new().get_mesh_arrays()
	var reds: PackedColorArray = []
	reds.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	reds.fill(Color(1, 0, 0, 0.7))
	arrays[Mesh.ARRAY_COLOR] = reds
	var flat: Array = []
	flat.resize(Mesh.ARRAY_MAX)
	for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_COLOR]:
		flat[k] = arrays[k].duplicate()
		flat[k].clear()
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			flat[k].append(arrays[k][i])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, flat)
	var line := MeshInstance3D.new()
	line.mesh = mesh
	var thin := ShaderMaterial.new()
	thin.shader = load("res://look/shaders/neon_line.gdshader")
	line.material_override = thin
	line.position = Vector3(3.5, 3.5, 3.5)
	tubes.add_child(line)
	(load("res://look/city_pass.gd") as GDScript).run(tubes)
	var lit := tubes.find_children("*", "OmniLight3D", true, false)
	_check(lit.size() == 1 and (lit[0] as OmniLight3D).light_color.r > (lit[0] as OmniLight3D).light_color.b + 0.4, "and in the colour of their own vertices")
	tubes.free()
	city.queue_free()

## Peak of every full-screen flash, with the setting off and on.
func _flashes(vfx: GDScript, look: Node3D) -> void:
	var g := root.get_node_or_null("G")
	if g == null:
		return
	var settings: Dictionary = g.get("settings")
	var before: Variant = settings.get("reduce_flash", null)
	var peaks: Array[Dictionary] = []
	for on: bool in [false, true]:
		settings["reduce_flash"] = on
		vfx.clear()
		await process_frame
		look._punch = 0.0
		look._damage = 0.0
		look._healing = false
		look.flash_damage(1.0)
		var peak := {"damage": look._damage, "lightning": 0.0, "jump": 0.0, "lamp": 0.0}
		vfx.burst(Vector3.ZERO, "explosion")
		peak["punch"] = look._punch
		for i in 4: # the blast lights the street from its first frame on
			await process_frame
			for boom: Node3D in load("res://ai/blast.gd").get("_near"):
				if boom.visible:
					peak["lamp"] = maxf(peak["lamp"], (boom.get("_light") as OmniLight3D).light_energy)
		look._bolt_power = 1.0
		look._bolt_t = 0.0
		var last := 0.0
		for i in 260:
			await process_frame
			peak["lightning"] = maxf(peak["lightning"], look._flash)
			peak["jump"] = maxf(peak["jump"], absf(look._flash - last))
			last = look._flash
		look.set_mood("play", 0.001)
		await process_frame
		look.set_mood("overclock", 0.001)
		await process_frame
		peak["kick"] = look._kick
		look.set_mood("play", 0.001)
		peak["strobe"] = look._post.get_shader_parameter("strobe")
		peaks.append(peak)
	_check(peaks[0]["damage"] > 0.9 and peaks[1]["damage"] <= 0.3, "reduce_flash: damage")
	_check(peaks[0]["lightning"] > 0.6 and peaks[1]["lightning"] < 0.2 and peaks[1]["jump"] < 0.02, "reduce_flash: lightning is one slow glow %s" % peaks[1])
	_check(peaks[0]["punch"] > 0.9 and peaks[1]["punch"] == 0.0, "reduce_flash: no impact frame")
	_check(peaks[0]["kick"] > 0.8 and peaks[1]["kick"] == 0.0, "reduce_flash: Overclock fades in without a punch")
	_check(peaks[1]["lamp"] < peaks[0]["lamp"] * 0.3, "reduce_flash: explosion light %s" % [[peaks[0]["lamp"], peaks[1]["lamp"]]])
	_check(peaks[0]["strobe"] == 1.0 and peaks[1]["strobe"] == 0.0, "reduce_flash: Overclock and siren stop pulsing")
	if before == null:
		settings.erase("reduce_flash")
	else:
		settings["reduce_flash"] = before

## Overclock: a short punch, then the colours of the place it happens in.
func _overclocked(look: Node3D) -> void:
	for place: String in ["play", "chase"]:
		look.set_mood(place, 0.001)
		for i in 3:
			await process_frame
		var plain: float = look.environment.adjustment_saturation
		var air: Color = look.environment.ambient_light_color
		look.set_mood("overclock", 0.001)
		await process_frame
		_check(look._kick > 0.8, "%s: Overclock opens with a punch (%.2f)" % [place, look._kick])
		for i in 48: # 0.4 s
			await process_frame
		_check(look._kick == 0.0, "%s: the punch is over in 0.3 s" % place)
		var tint: Color = look.environment.ambient_light_color # the district accent may still be easing in
		_check(look.environment.adjustment_saturation >= plain * 0.95 and Vector3(tint.r - air.r, tint.g - air.g, tint.b - air.b).length() < 0.03, "%s: the air keeps its colours (%s, was %s)" % [place, tint, air])
		_check(look._values.overclock == 1.0 and look._values.chase == (1.0 if place == "chase" else 0.0), "%s stays underneath" % place)
	look.set_mood("play", 0.001)
	for i in 80:
		await process_frame
	_check(look.mood == "play" and look._over == 0.0, "and it lets go")
	# slices
	var ghosts: Node3D = null
	for c in look.get_children():
		if c.get_script() and (c.get_script() as Script).resource_path.ends_with("ghosts.gd"):
			ghosts = c
	var human: Node3D = (load("res://player/humanoid.gd") as GDScript).create("hero")
	root.add_child(human)
	await process_frame
	human.global_position = Vector3(3, 0, 0)
	ghosts.snap(human, human.skeleton)
	var slice: Dictionary = ghosts._slices[0]
	var bone: int = human.skeleton.find_bone("head")
	var a: Vector3 = human.skeleton.global_transform * human.skeleton.get_bone_global_pose(bone).origin
	var b: Vector3 = slice.bones.global_transform * slice.bones.get_bone_global_pose(bone).origin
	_check(slice.root.visible and a.distance_to(b) < 0.01, "a time slice takes his pose")
	human.global_position = Vector3(9, 0, 0)
	for i in 12:
		await process_frame
	var moved: float = b.distance_to(slice.bones.global_transform * slice.bones.get_bone_global_pose(bone).origin)
	_check(moved > 0.05 and moved < 1.0, "and hangs back, sliding aside (%.2f m)" % moved)
	for i in 80:
		await process_frame
	_check(not slice.root.visible, "then fades out")
	human.queue_free()

## Cash that lands between lens and rider fades; cash beside him does not.
func _bills(vfx: GDScript, look: Node3D) -> void:
	var g := root.get_node_or_null("G")
	if g == null:
		return
	var people: Node = null
	for c in look.get_children():
		if c.get_script() and (c.get_script() as Script).resource_path.ends_with("characters.gd"):
			people = c
	var before: Variant = g.get("player")
	look.process_mode = Node.PROCESS_MODE_DISABLED # the stand-in has no skater state for the other effects
	var rider := CharacterBody3D.new()
	root.add_child(rider)
	g.set("player", rider)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.global_position = Vector3(0, 1.0, 5.0)
	vfx.clear()
	await process_frame
	vfx.burst(Vector3(0, 1, 2), "cash")
	var bills := get_nodes_in_group("look_fade").filter(func(n: Node) -> bool: return n is MeshInstance3D)
	_check(bills.size() == 14, "every bill of a cash burst joins look_fade (%d)" % bills.size())
	if bills.size() >= 2:
		(bills[0].get_parent() as Node).process_mode = Node.PROCESS_MODE_DISABLED
		(bills[0] as Node3D).global_position = Vector3(0, 1, 3)
		(bills[1] as Node3D).global_position = Vector3(3, 1, 0)
		for i in 30:
			people._wait = 0.25
			people._clear_view(cam, 1.0 / 60.0)
		_check((bills[0] as GeometryInstance3D).transparency > 0.8 and (bills[1] as GeometryInstance3D).transparency == 0.0, "a bill in the line of sight fades, one beside him does not")
	g.set("player", before)
	look.process_mode = Node.PROCESS_MODE_ALWAYS
	vfx.clear()
	rider.queue_free()
	cam.queue_free()
	await process_frame

## The hole in front of the rider: never while he can be seen, only after a moment behind something solid.
## Also the lamps: they follow the rails, stay apart and leave the monorail alone.
func _round_two(look: Node3D) -> void:
	var floods: GDScript = load("res://look/floods.gd")
	var rails: Array = []
	for i in 6:
		rails.append(Rail.new(PackedVector3Array([Vector3(i * 6.0, 0.5, 0), Vector3(i * 6.0, 0.5, 9)])))
	rails.append(Rail.new(PackedVector3Array([Vector3(200, 7.5, 0), Vector3(300, 7.5, 0), Vector3(300, 7.5, 100), Vector3(200, 7.5, 100)]), "neon", true))
	var at: Array[Vector3] = floods.plan(rails)
	var apart := true
	for i in at.size():
		for k in i:
			apart = apart and at[i].distance_to(at[k]) > floods.APART
	_check(at.size() >= 2 and apart and at.all(func(p: Vector3) -> bool: return p.x < 100.0), "lamps sit over the rails, apart, not on the loop (%d)" % at.size())
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 6, 0.3)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = Vector3(500, 1, 2)
	await physics_frame
	await physics_frame
	_check(look.hides(Vector3(500, 2, 4), Vector3(500, 0, 0)), "a wall between lens and rider hides him")
	_check(not look.hides(Vector3(500, 2, 1.5), Vector3(500, 0, 0)), "a wall behind the lens does not")
	box.size = Vector3(6, 1.0, 0.3)
	wall.global_position = Vector3(500, 0.6, 1)
	await physics_frame
	await physics_frame
	_check(not look.hides(Vector3(500, 2, 4), Vector3(500, 0, 0)), "a low ledge does not: his head still shows")
	wall.queue_free()

class Block extends Node3D:
	var rails: Array = []
	var marks := {}
	func district_at(_at: Vector3) -> String:
		return "Diamond Plaza"

## The Cut's signs reach the drain, drops burst on what is really there, blows light up and go dark again,
## and a body that has to go is never see-through.
func _wave5(vfx: GDScript, look: Node3D) -> void:
	var city := Node3D.new()
	root.add_child(city)
	var cells := {}
	for i in 30:
		cells[i] = [Vector3(-106.0, 4.0, -145.0 + i * 10.0), Vector3(1.0, 0.7, 0.1), 1.0]
	cells["roof"] = [Vector3(0.0, 4.0, 0.0) * 9.0, Vector3(1.0, 0.0, 0.0) * 9.0, 9.0]
	(load("res://look/city_pass.gd") as GDScript)._drain(city, cells)
	var lamps := city.get_children()
	_check(lamps.size() == 14, "the drain has its own sign lamps, no more than the budget (%d)" % lamps.size())
	_check(lamps.all(func(l: OmniLight3D) -> bool: return l.position.x < -106.0 and l.position.x > -150.0 and l.light_cull_mask & (1 << 10) == 0), "over the drain, and not on the rider")
	city.free()

	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(40, 1.0, 40)
	slab.add_child(shape)
	root.add_child(slab)
	slab.global_position = Vector3(900, 2.5, 0) # its top at 3
	await physics_frame
	await physics_frame
	var rain: Node3D = look.rain
	rain._hit_i = 0
	rain._find_hits(Vector3(900, 4, 0))
	var first: Color = rain._hit_img.get_pixel(0, 0)
	_check(absf(first.g - 3.0) < 0.05 and absf(first.r - 900.0) < 9.5, "drops burst on the surface under them: %s" % first)
	slab.free()

	for i in 20:
		vfx.strike(Vector3.ZERO, Vector3.RIGHT, 1.0)
	_check(vfx._strikes.size() == vfx.STRIKES, "blows come from a pool")
	_check((vfx._strikes[vfx._strike_i]._light as OmniLight3D).visible, "a blow lights the men")
	await create_timer(0.5, true, false, true).timeout
	_check(vfx._strikes.all(func(k: Node3D) -> bool: return not (k._light as OmniLight3D).visible), "for a moment")

	var tail := Node3D.new()
	root.add_child(tail)
	var ribbon: Node3D = vfx.trail(tail, Color.CYAN, 0.1, 0.3)
	ribbon._points = PackedVector3Array([Vector3.ZERO])
	ribbon._ages = PackedFloat32Array([0.0])
	ribbon.active = false
	Engine.time_scale = 0.25
	ribbon._process(0.1) # a tenth of slowed time is four tenths for him
	Engine.time_scale = 1.0
	_check(ribbon._ages.is_empty(), "his ribbon is no longer while the world is slow")
	tail.free()

	var people: Node = null
	for c in look.get_children():
		if c.get_script() and (c.get_script() as Script).resource_path.ends_with("characters.gd"):
			people = c
	var person: Node3D = (load("res://player/humanoid.gd") as GDScript).create("thug")
	var man := Fading.new()
	man.add_child(person)
	root.add_child(man)
	await process_frame
	await process_frame
	var bodies: Array = person.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool: return m.mesh != null and people._melts(m.get_active_material(0)))
	_check(not bodies.is_empty(), "his body knows how to dissolve")
	man._fade = 0.6
	for m: MeshInstance3D in bodies:
		m.transparency = 0.6
	people._melt(person, bodies)
	_check(bodies.all(func(m: MeshInstance3D) -> bool: return m.transparency == 0.0 and is_equal_approx(m.get_instance_shader_parameter("melt"), 0.6)), "dot by dot, never see-through")
	man._fade = 0.0
	people._melt(person, bodies)
	_check(bodies.all(func(m: MeshInstance3D) -> bool: return m.get_instance_shader_parameter("melt") == 0.0), "and he comes back whole")
	man.queue_free()
	await _gear_melts(people)

## Nothing anybody wears or carries stays in the air when he goes: every role in every look, with all there is to hold.
func _gear_melts(people: Node) -> void:
	var Human: GDScript = load("res://player/humanoid.gd")
	var Gear: GDScript = load("res://ai/gear.gd")
	var Held_: GDScript = load("res://player/held.gd")
	var Phone_: GDScript = load("res://player/phone.gd")
	var seen := 0
	var worn := {}
	for kind: String in ["brawler", "thug", "gunner", "rider", "brute", "enforcer", "boss"] + Array(Human.get("STREET")):
		for n in (1 if kind == "boss" else 12):
			var man := Fading.new()
			var person: Node3D = Human.create(kind, n)
			man.add_child(person)
			root.add_child(man)
			var stays := MeshInstance3D.new() # the sign over his head is not part of him
			stays.mesh = BoxMesh.new()
			man.add_child(stays)
			if kind != "boss":
				Gear.pistol(man, person, Color.RED)
				Gear.pipe(man, person, Color.RED)
				Gear.can(man, person)
				Gear.helmet(man, person, Color.RED)
				Gear.hoverboard(man, Color.RED)
				Gear.brute(man, Color.RED)
				for thing: String in Held_.get("KINDS"):
					Held_.give(person, thing)
				Phone_.give(person)
			await process_frame
			await process_frame
			var bodies: Array = people._fit(person, person.find_children("*", "MeshInstance3D", true, false))
			for gone: float in [0.6, 0.0]:
				man._fade = gone
				people._melt(person, bodies)
				for mi: MeshInstance3D in (person if kind == "boss" else man).find_children("*", "MeshInstance3D", true, false):
					if mi.mesh == null or mi == stays:
						continue
					var by_dots: Variant = mi.get_instance_shader_parameter("melt")
					for i in mi.mesh.get_surface_count():
						var m := mi.get_active_material(i)
						var flat := m as StandardMaterial3D
						if kind != "boss" and (flat and flat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or mi.name == "Guard"):
							# flames and flares have no dots: they thin out, and never later than he does
							_check(mi.transparency >= gone - 0.001 and (gone > 0.0 or mi.transparency == 0.0), "%s %d: the glow of %s lingers" % [kind, n, mi.name])
							continue
						var right: bool = is_equal_approx(mi.transparency, gone) if kind == "boss" else people._melts(m) and by_dots is float and is_equal_approx(by_dots, gone) and mi.transparency == 0.0
						seen += 1
						if not right:
							_check(false, "%s %d at %.1f: %s surface %d stays behind (%s, melt %s, transparency %.2f)" % [kind, n, gone, mi.get_path().get_concatenated_names().get_file(), i, m, by_dots, mi.transparency])
					worn[String(mi.name)] = true
				_check(stays.material_override == null and stays.transparency == 0.0, "the sign is left alone")
			man.free()
	_check(seen > 2000 and worn.has("Worn_stacks") and worn.has("Worn_hood") and worn.has("Worn_scarf") and worn.has("Worn_batons"), "all their gear was there (%d surfaces)" % seen)
	# two hands never pull at him: what stands between lens and rider is told to him, not done to his gear
	var pair := Fading.new()
	var other: Node3D = Human.create("brute", 6)
	pair.add_child(other)
	root.add_child(pair)
	await process_frame
	await process_frame
	pair._fade = 0.8
	pair.set_meta("look_near", 0.0)
	people._melt(other, people._fit(other, other.find_children("*", "MeshInstance3D", true, false)))
	var gun := other.find_child("Worn_stacks", true, false) as MeshInstance3D
	_check(gun != null and is_equal_approx(gun.get_instance_shader_parameter("melt"), 0.8), "his box goes as far as he does")
	gun.reparent(root) # knocked off
	people._melt(other, [gun])
	_check(gun.get_instance_shader_parameter("melt") == 0.0, "and is whole again once it has come off him")
	gun.free()
	pair.free()


class Fading extends Node3D:
	var _fade := 0.0

## Lights that obey the city, bursts that wait out a pause, nobody counted twice, nothing kept for ever.
func _bookkeeping(vfx: GDScript, look: Node3D) -> void:
	var block := Block.new()
	block.rails = [Rail.new(PackedVector3Array([Vector3(700, 0.5, 0), Vector3(700, 0.5, 9)]))]
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(20, 0.2, 20)
	ground.add_child(shape)
	block.add_child(ground)
	root.add_child(block)
	ground.global_position = Vector3(700, 0, 4)
	await physics_frame
	await physics_frame
	var floods: Node3D = (load("res://look/floods.gd") as GDScript).new()
	root.add_child(floods)
	floods.adopt(block)
	_check(floods.spots.size() == 1 and block.find_children("*", "Light3D", true, false).size() == 1, "hover lamps belong to the city, so a blackout puts them out")
	block.free()
	block = Block.new()
	root.add_child(block)
	floods.adopt(block)
	_check(floods.spots.is_empty(), "and a new city starts without the old ones")
	floods.queue_free()
	block.queue_free()

	vfx.clear()
	await process_frame
	vfx.burst(Vector3.ZERO, "hit")
	paused = true
	await create_timer(1.4).timeout
	_check(get_nodes_in_group("look_fx").size() == 1, "a burst stays while the game is paused")
	paused = false
	await create_timer(1.4).timeout
	_check(get_nodes_in_group("look_fx").is_empty(), "and goes once it runs again")

	var people: Node = null
	for c in look.get_children():
		if c.get_script() and (c.get_script() as Script).resource_path.ends_with("characters.gd"):
			people = c
	var person: Node3D = (load("res://player/humanoid.gd") as GDScript).create("thug")
	for i in 2: # the warm-up stage, then play
		root.add_child(person)
		await process_frame
		if i == 0:
			root.remove_child(person)
	_check(people._people.count(person) == 1, "someone who enters twice is counted once")
	person.queue_free()

	var wreck := Node3D.new()
	wreck.set_script(load("res://ai/debris.gd"))
	wreck.process_mode = Node.PROCESS_MODE_DISABLED
	var part := MeshInstance3D.new()
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(4, 2, 1)
	part.material_override = glow
	wreck.add_child(part)
	root.add_child(wreck)
	await process_frame
	await process_frame
	_check(glow.albedo_color.r < 4.0, "an enemy's glow is tamed")
	var held: WeakRef = weakref(glow)
	glow = null
	part = null
	wreck.free()
	await process_frame
	_check(held.get_ref() == null, "and its material goes when he does")

	for file in DirAccess.get_files_at("res://look"):
		if file.get_extension() in ["gd", "py"]:
			_check(not FileAccess.get_file_as_string("res://look/" + file).contains("/home/"), "%s names no home folder" % file)

class Foe extends Node3D:
	var kind := "thug"
	var hp := 60.0

## In a fight: shorter, dimmer trail and at most two slices; alone: full strength.
func _calm_in_fights(look: Node3D) -> void:
	var foe := Foe.new()
	root.add_child(foe)
	foe.global_position = Vector3(6, 0, 0)
	_check(look.fighting(Vector3.ZERO, [foe]), "an enemy at 6 m is a fight")
	_check(not look.fighting(Vector3(30, 0, 0), [foe]), "an enemy at 24 m is not")
	foe.kind = "ped2"
	_check(not look.fighting(Vector3.ZERO, [foe]), "a passer-by is not")
	foe.kind = "thug"
	foe.hp = 0.0
	_check(not look.fighting(Vector3.ZERO, [foe]), "a beaten one is not")
	foe.free()
	var ghosts: GDScript = load("res://look/ghosts.gd")
	_check(ghosts.LIFE / (ghosts.LIFE / 2.0 + 0.02) < 2.0, "two slices at most in a fight")

## People get a back light in the colour of their side, one each, that never jumps while it is lit; the
## hero keeps his own light under every lamp; neon keeps its hue without dyeing the street.
func _round_three(look: Node3D) -> void:
	var people: Node = null
	for c in look.get_children():
		if c.has_method("role"):
			people = c
	_check(people.role("ped3") == "civil" and people.role("enforcer") == "nova" and people.role("brute") == "razorback" and people.role("boss") == "boss", "everybody has a side")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 1.6, 6)
	var crowd: Array[Node3D] = []
	for i in 12:
		var n := Node3D.new()
		n.set_script(load("res://tests/test_look.gd").Dummy)
		n.set("kind", "thug" if i % 2 == 0 else "ped")
		root.add_child(n)
		n.position = Vector3(i * 0.6, 0, -i * 0.5)
		crowd.append(n)
	people.apply_quality(2)
	people._back_light(crowd.duplicate(), cam, true, 1.0)
	var on: Array = people._rim_on.duplicate()
	_check(on.count(null) == 0 and on.has(crowd[0]) and not on.has(crowd[11]), "the nearest eight are lit from behind")
	_check((people._rims[on.find(crowd[0])] as OmniLight3D).light_color.g < 0.5 and (people._rims[on.find(crowd[1])] as OmniLight3D).light_color.b > 0.9, "in the colour of their side")
	cam.position = Vector3(6, 1.6, 0)
	people._back_light(crowd.duplicate(), cam, true, 0.05)
	var jumped := false
	for i in on.size():
		jumped = jumped or (people._rim_on[i] != on[i])
	_check(not jumped, "a light that is on does not change hands")
	crowd[0].free()
	for i in 12:
		people._back_light([] as Array[Node3D], cam, i % 3 == 0, 0.2)
	_check(people._rims.all(func(l: OmniLight3D) -> bool: return not l.visible), "and all go out with nobody near")
	for n: Variant in crowd:
		if is_instance_valid(n):
			n.free()
	cam.free()
	look.apply_quality()
	var city := Node3D.new()
	root.add_child(city)
	var pink := OmniLight3D.new()
	pink.light_color = Color("ff2e88")
	pink.light_energy = 9.0
	city.add_child(pink)
	var pass_script: GDScript = load("res://look/city_pass.gd")
	pass_script._temper(city)
	pass_script._temper(city)
	_check(absf(pink.light_color.s - Color("ff2e88").s * pass_script.HUE) < 0.01 and pink.light_energy < 5.0, "neon lamps are tempered once (%.2f)" % pink.light_color.s)
	city.free()
	var floods: Node3D = (load("res://look/floods.gd") as GDScript).new()
	root.add_child(floods)
	floods._rig = Node3D.new()
	floods.add_child(floods._rig)
	floods._hang(Vector3.ZERO, Color.WHITE, 5.0)
	_check((floods.spots[0] as SpotLight3D).light_cull_mask & (1 << 10) == 0, "hover lamps light the ground, not the rider")
	floods.free()
	await process_frame

## The rider's rim turns warm in front of his own blue pieces, never in Overclock; light on the ground
## says how fast he goes, and says nothing at a stroll.
func _round_four(look: Node3D) -> void:
	var city := Node3D.new()
	root.add_child(city)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z: float in [0.0, 60.0]:
		for y: float in [-3.0, -2.0]: # two strips of one piece, 8 m wide
			for v: Vector3 in [Vector3(-116, y, z - 4), Vector3(-116, y, z + 4), Vector3(-115, y + 1, z + 4), Vector3(-116, y, z - 4), Vector3(-115, y + 1, z + 4), Vector3(-115, y + 1, z - 4)]:
				st.add_vertex(v)
	for v: Vector3 in [Vector3(-116, -4, 30), Vector3(-116, -4, 31), Vector3(-116, -3, 31)]: # a small tag
		st.add_vertex(v)
	var wall := MeshInstance3D.new()
	wall.name = "Cut_tag_tag_shoe"
	wall.mesh = st.commit()
	city.add_child(wall)
	var pieces: Array[AABB] = (load("res://look/city_pass.gd") as GDScript).drain_pieces(city)
	_check(pieces.size() == 2 and pieces[0].size.is_equal_approx(Vector3(1, 2, 8)), "his pieces are read from the wall, small tags left out %s" % [pieces])
	city.free()
	var hero: Node3D = (load("res://look/hero_light.gd") as GDScript).new()
	root.add_child(hero)
	var none: Array[AABB] = []
	_check(hero.before_piece(Vector3(-126, -2, 0), Vector3(-122, -2.2, 0), pieces) and not hero.before_piece(Vector3(-110, -2, 0), Vector3(-120, -2.2, 0), pieces) and not hero.before_piece(Vector3(-126, -2, 20), Vector3(-122, -2.2, 20), pieces) and not hero.before_piece(Vector3.ZERO, Vector3.ONE, none), "only with the piece behind him")
	hero.set_pieces(pieces)
	var edge: ShaderMaterial = hero._edge
	for i in 10:
		hero._set_apart(0.05, Vector3(-126, -2, 0), Vector3(-122, -2.2, 0))
		if i == 1:
			_check(hero._apart > 0.2 and hero._apart < 0.5, "it eases in")
	hero.set_overclock(0.0, 0.0)
	hero.set_heat(0.0)
	var warm: Color = edge.get_shader_parameter("color")
	_check(warm.r > 0.95 and warm.b < 0.85 and is_equal_approx(edge.get_shader_parameter("strength"), 0.9) and edge.get_shader_parameter("around") == 0.0, "warm, stronger, and still one side only")
	hero.set_overclock(1.0, 0.0)
	hero.set_heat(0.0)
	var cold: Color = edge.get_shader_parameter("color")
	_check(cold.r < 0.3 and is_equal_approx(edge.get_shader_parameter("strength"), 1.25), "not in Overclock")
	for i in 10:
		hero._set_apart(0.05, Vector3(-126, -2, 20), Vector3(-122, -2.2, 20))
	hero.set_overclock(0.0, 0.0)
	hero.set_heat(0.0)
	_check(is_equal_approx(edge.get_shader_parameter("strength"), 0.5) and hero._apart == 0.0, "and gone once he is past it")
	hero.free()
	var fx: Node3D = null
	for c in look.get_children():
		if c.has_method("glint_strength"):
			fx = c
	_check(fx.glint_strength(5.0) == 0.0 and fx.glint_strength(6.5) == 0.0 and fx.glint_strength(9.0) > 0.75 and fx.glint_strength(14.0) >= fx.glint_strength(9.0) and fx.glint_length(14.0) > fx.glint_length(9.0) * 1.4, "ground light: none at 5 m/s, clear at 9, longer at 14")
	var sheet: ShaderMaterial = (fx._glints.draw_pass_1 as PlaneMesh).material
	fx.apply_quality(0)
	var low := sheet.shader.resource_path
	fx.apply_quality(2)
	_check(low.ends_with("glint_low.gdshader") and sheet.shader.resource_path.ends_with("glint.gdshader"), "Low draws it without the roughness pass")
	look.apply_quality()

class Dummy extends Node3D:
	var kind := "ped"

## Film light: holds against the game's own mood calls, follows its subject, and leaves nothing behind.
func _film_light(look: Node3D) -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var had := root.get_viewport().get_camera_3d()
	cam.position = Vector3(0, 1.5, 4)
	cam.current = true
	look.set_mood("play", 0.001)
	for i in 4:
		await process_frame
	var g := root.get_node_or_null("G")
	var state: Variant = g.get("state") if g else null
	if g:
		g.set("state", "play") # the title has a lens of its own
	var body := MeshInstance3D.new()
	body.mesh = BoxMesh.new()
	root.add_child(body)
	var before: Dictionary = look._values.duplicate()
	var layers := body.layers
	var film: Dictionary = (load("res://look/cinema.gd") as GDScript).MOODS
	for name: String in film:
		look.cine(name, 0.0, {"subject": body, "blur": 0.05})
		_check(look.in_cine() and is_equal_approx(look.environment.tonemap_exposure, film[name]["air"]["exposure"]), "film light %s is there in the frame of the cut" % name)
	_check(look._cinema._rim.light_energy > 1.0 and look._cinema._key.global_position.distance_to(body.position) < 6.0 and body.layers != layers, "its lamps stand around the subject")
	_check(cam.attributes != null, "with a lens on it")
	look.set_mood("chase", 0.001)
	for i in 3:
		await process_frame
	_check(look.mood == "hero" and look._values.chase == 0.0, "the game cannot change a film scene")
	look.cine("street", 0.0, {"exposure": 0.7, "subject": Vector3(0, 1, 0)})
	_check(is_equal_approx(look.environment.tonemap_exposure, 0.7) and body.layers == layers, "a value can be overridden, and a new subject frees the old one")
	look.cine("villain", 0.0, {"subject": body})
	body.free()
	for i in 3:
		await process_frame
	_check(look._cinema._key.light_energy == 0.0, "a subject that is gone leaves no lamp behind")
	look.cine_end()
	_check(look.mood == "chase" and look._values.chase == 1.0 and cam.attributes == null, "the end shows what the game asked for meanwhile")
	look.cine_end()
	look.set_mood("play", 0.001)
	for i in 4:
		await process_frame
	var off: PackedStringArray = []
	for k: String in before:
		if look._values[k] != before[k]:
			off.append(k)
	_check(off.is_empty() and not look._cinema._key.visible, "and the game's own light is back exactly %s" % ", ".join(off))
	if g:
		g.set("state", state)
	if had and is_instance_valid(had):
		had.current = true
	cam.queue_free()

## CINE=<folder> in a window: every film mood on two subjects in the real game.
func _cine_shot() -> void:
	change_scene_to_file("res://main.tscn")
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	var main := current_scene
	main.call("_on_start", false)
	main.get("hud").visible = false
	var look: Node3D = main.get("look")
	var crowd: Node = main.get("crowd")
	var skater: Node3D = main.get("skater")
	skater.call("set_input_enabled", false)
	var boss: Node3D = (load("res://player/humanoid.gd") as GDScript).create("boss")
	main.add_child(boss)
	boss.global_position = Vector3(3.5, 0.15, 30)
	for i in 30:
		await process_frame
	var cam := Camera3D.new()
	cam.fov = 40.0
	main.add_child(cam)
	cam.current = true
	var film: Dictionary = (load("res://look/cinema.gd") as GDScript).MOODS
	for name: String in film:
		for who: Node3D in [boss, skater]:
			cam.look_at_from_position(who.global_position + (-who.global_basis.z).rotated(Vector3.UP, 0.4) * 2.6 + Vector3.UP * 1.5, who.global_position + Vector3.UP * 1.25)
			look.cine(name, 0.0, {"subject": main.get("visual") if who == skater else who, "blur": 0.06})
			for i in 24:
				await process_frame
			root.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [OS.get_environment("CINE"), name, "hero" if who == skater else "boss"], 0.9)
	look.cine_end()
	print("CINE done")
	quit()

func _behaviours_live(vfx: GDScript, look: Node3D) -> void:
	await _round_two(look)
	_calm_in_fights(look)
	await _film_light(look)
	await _round_three(look)
	await _round_four(look)
	await _bookkeeping(vfx, look)
	await _wave5(vfx, look)
	await _bills(vfx, look)
	await _overclocked(look)
	await _flashes(vfx, look)
	vfx.burst(Vector3.ZERO, "explosion")
	vfx.clear()
	_check(is_instance_valid(load("res://ai/blast.gd").get("_near")[0]), "the blast pool stays, and its shaders with it")
	for kind: String in vfx.KINDS:
		if kind == "explosion":
			continue # ai/blast.gd keeps its own
		_check(vfx._kept.has(kind) and (kind == "cash" or not (vfx._kept[kind] as Array).is_empty()), "shaders of %s stay loaded" % kind)
	await process_frame
	await process_frame
	_check(get_nodes_in_group("look_fx").is_empty(), "clear() leaves no smoke behind")
	var sfx := root.get_node_or_null("Sfx")
	if sfx:
		var waiting := len(sfx.get("_thunder_in"))
		look._bolt_wait = 0.0
		for i in 3:
			await process_frame
		_check(len(sfx.get("_thunder_in")) == waiting + 1, "lightning calls for thunder")
