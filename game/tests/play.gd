extends SceneTree
## Plays the real game with a bot and captures frames. Env:
##  SCENES = comma list of scenario names (default all), OUTDIR = folder for jpgs, EVERY = seconds between frames, SECS = override per-scenario length
##  Run windowed. With --write-movie the same run becomes a video.

const SCN := {
	"plaza": {"mark": "spawn", "face": Vector3(0, 0, -1), "secs": 9.0, "goals": ["plaza", "loop_a"]},
	"cut": {"mark": "cut_south", "face": Vector3(0, 0, -1), "secs": 8.0, "goals": ["cut", "cut_north"]},
	"row": {"mark": "neon_row", "face": Vector3(0, 0, -1), "secs": 6.0, "goals": []},
	"roof": {"mark": "roof_west", "face": Vector3(0, 0, -1), "secs": 7.0, "goals": ["roof_east"]},
	"yard": {"mark": "yard", "face": Vector3(0, 0, 1), "secs": 8.0, "goals": [], "fight": "thug", "near": 9.0},
	"heights": {"mark": "heights", "face": Vector3(0, 0, -1), "secs": 7.0, "goals": ["boss_arena"]},
	"mega": {"mark": "mega_top", "face": Vector3.ZERO, "secs": 8.0, "goals": []},
	"loop": {"mark": "loop_a", "face": Vector3(1, 0, 0), "secs": 9.0, "goals": [], "rail": true},
	"street": {"mark": "hq", "face": Vector3(0, 0, -1), "secs": 8.0, "goals": ["spawn"], "heat": 3.0},
	"boss": {"mark": "boss_arena", "face": Vector3(0, 0, -1), "secs": 9.0, "goals": [], "boss": true},
}
var g: Node
var main: Node
var sk: Node3D
var t := 0.0
var hold_ollie := 0.0
var trick_cd := 0.0
var goals: Array = []
var fight := false
var log_lines: PackedStringArray = []
var stats := {"max_speed": 0.0, "bails": 0, "tricks": 0, "banked": 0, "grinds": 0, "air_max": 0.0}

func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_run.call_deferred()

func _run() -> void:
	g = root.get_node("G")
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	main = current_scene
	sk = main.get("skater")
	g.connect("bailed", func() -> void: stats.bails += 1)
	g.connect("trick_landed", func(_n: String, _p: int) -> void: stats.tricks += 1)
	g.connect("combo_banked", func(n: int, _l: String) -> void: stats.banked += n)
	g.connect("grind_started", func(_k: String) -> void: stats.grinds += 1)
	g.set("missions_done", {"m1": true})
	main.call("_on_start", false)
	sk.set("use_virtual_input", true)
	var names: PackedStringArray = OS.get_environment("SCENES").split(",", false)
	if names.is_empty():
		names = PackedStringArray(SCN.keys())
	physics_frame.connect(_drive)
	for n in names:
		await _scenario(n, SCN[n])
	print("BOT ", JSON.stringify(stats))
	quit()

func _scenario(name: String, s: Dictionary) -> void:
	var city: Node = main.get("city")
	var marks: Dictionary = city.get("marks")
	if not marks.has(s.mark):
		print("NO MARK ", s.mark)
		return
	main.get("crowd").call("clear", "bot")
	var p: Vector3 = marks[s.mark]
	var f: Vector3 = s.face
	goals = []
	for q: String in s.goals:
		if marks.has(q):
			goals.append(marks[q])
	if s.get("rail", false):
		var best: Object = null
		for r: Object in city.get("rails"):
			if best == null or float(r.get("length")) > float(best.get("length")):
				best = r
		p = best.call("sample", 20.0) + Vector3.UP * 0.8
		f = best.call("tangent", 20.0)
	if f == Vector3.ZERO:
		f = marks.get("mega_dir", Vector3(0, 0, 1))
	sk.call("teleport", p + Vector3.UP * 0.15, f)
	sk.set("velocity", f * 9.0)
	fight = s.has("fight") or s.has("boss")
	if s.has("fight"):
		main.get("crowd").call("spawn_wave", s.fight, 6, p + f * float(s.get("near", 14.0)), 5.0, "bot")
	if s.has("boss"):
		main.get("crowd").call("spawn", "boss", p + f * 12.0, {"tag": "bot"})
	g.call("add_heat", float(s.get("heat", 0.0)) - float(g.get("heat")))
	g.set("hp", 100.0)
	g.call("add_special", 1.0)
	var dur := float(OS.get_environment("SECS")) if OS.has_environment("SECS") else float(s.secs)
	var every := float(OS.get_environment("EVERY")) if OS.has_environment("EVERY") else 1.6
	var next := 0.7
	var i := 0
	t = 0.0
	var cpu := 0.0
	var gpu := 0.0
	var frames := 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	while t < dur:
		await process_frame
		t += root.get_process_delta_time()
		frames += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0 + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		if t >= next and OS.has_environment("OUTDIR"):
			next += every
			i += 1
			root.get_texture().get_image().save_jpg("%s/%s_%d.jpg" % [OS.get_environment("OUTDIR"), name, i], 0.9)
	print("SCN %s gpu=%.2fms cpu=%.2fms draws=%d frames=%d fps=%d pos=%s state=%s speed=%.1f" % [name, gpu / frames, cpu / frames, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), frames, Engine.get_frames_per_second(), str(sk.global_position), str(sk.get("state")), float(sk.get("speed"))])

func _drive() -> void:
	if sk == null or not sk.is_inside_tree():
		return
	var d := 1.0 / 120.0
	var v := {}
	var vel: Vector3 = sk.get("velocity")
	var st: int = sk.get("state")
	var flat := Vector3(vel.x, 0, vel.z)
	stats.max_speed = maxf(stats.max_speed, vel.length())
	stats.air_max = maxf(stats.air_max, float(sk.get("air_height")))
	trick_cd -= d
	v["fwd"] = 1.0
	if st == 0:
		var target := Vector3.ZERO
		if fight:
			var bd := 1e9
			for n: Node in main.get("crowd").get("actors"):
				if is_instance_valid(n) and n is Node3D and str(n.get("tag")).begins_with("bot") and float(n.get("hp")) > 0.0:
					var q := (n as Node3D).global_position.distance_to(sk.global_position)
					if q < bd:
						bd = q
						target = (n as Node3D).global_position
			if bd < 3.2:
				v["attack"] = 1.0 if fmod(t, 0.4) < 0.2 else 0.0
			elif bd < 22.0:
				v["blast"] = 1.0 if fmod(t, 0.5) < 0.1 else 0.0
		elif not goals.is_empty():
			target = goals[0]
			if target.distance_to(sk.global_position) < 5.0:
				goals.pop_front()
		if target != Vector3.ZERO and flat.length() > 0.5:
			var a := flat.signed_angle_to(target - sk.global_position, Vector3.UP)
			if a > 0.12:
				v["left"] = clampf(a * 1.5, 0.0, 1.0)
			elif a < -0.12:
				v["right"] = clampf(-a * 1.5, 0.0, 1.0)
		var brawl := fight and target != Vector3.ZERO and target.distance_to(sk.global_position) < 24.0
		var hit: Dictionary = {} if brawl else main.get("city").call("find_rail", sk.global_position + flat * 0.45 + Vector3.UP * 0.5, vel, 1.8)
		if hold_ollie > 0.0:
			hold_ollie += d
			v["ollie"] = 1.0
			if hold_ollie > 0.32:
				v["ollie"] = 0.0
				hold_ollie = 0.0
				trick_cd = 0.12
		elif not hit.is_empty() or (not brawl and fmod(t, 2.6) < 0.02):
			hold_ollie = 0.001 if hit.is_empty() else 0.2
			v["ollie"] = 1.0
	elif st == 1:
		var style := int(t * 0.7 + float(sk.global_position.x) * 0.0) % 4
		if trick_cd < 0.0 and trick_cd > -0.05 and style != 3:
			v["flip"] = 1.0
			if style == 1:
				v["left"] = 1.0
			elif style == 2:
				v["back"] = 1.0
		if style == 3 and trick_cd < 0.0 and float(sk.get("air_time")) < 0.42:
			v["right"] = 1.0
		v["grind"] = 1.0
		if float(sk.get("air_height")) > 2.0:
			v["grab"] = 1.0 if float(sk.get("air_time")) < 0.7 else 0.0
			v["right"] = 0.0
	elif st == 2:
		var b: float = sk.get("balance")
		v["left" if b > 0.0 else "right"] = clampf(absf(b) * 3.0, 0.0, 1.0)
		v["grind"] = 1.0
	sk.set("virtual_input", v)
