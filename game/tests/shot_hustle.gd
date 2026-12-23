extends "res://tests/play_boss.gd"
## Everything the hustle side puts on screen: boards, back prints, the stages of Shoe HQ with the rent by the door,
## the four raids, and the job and line cards.
##   tools/shot.sh res://tests/shot_hustle.gd x.png OUTDIR=dir [ONLY=wear,hq,raids,cards,shop,time]

var Goods: GDScript ## loaded late: a --script file is compiled before the autoloads exist

var m: Node
var cam: Camera3D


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


func _look(from: Vector3, at: Vector3, fov: float) -> void:
	cam.fov = fov
	cam.look_at_from_position(from, at)
	cam.current = true


func _own(id: String) -> void:
	var c: Dictionary = g.get("collectibles")
	var had: Dictionary = c.get("goods", {})
	had[id] = true
	c["goods"] = had


func _run() -> void:
	if not await boot():
		quit(1)
		return
	current_scene = main
	Goods = load("res://story/hustle_goods.gd")
	m = main.get("missions")
	m.get("dailies").set("day_number", 20000)
	var done := {}
	for i in 12:
		done["m%d" % (i + 1)] = true
	g.set("missions_done", done)
	g.set("money", 48210)
	cam = Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	var only := OS.get_environment("ONLY").split(",", false)
	for part: String in ["wear", "hq", "raids", "cards", "shop"]:
		if only.is_empty() or part in only:
			await call("_" + part)
	if "time" in only: # needs the card alone
		await _time()
	root.get_texture().get_image().save_png(OS.get_environment("SHOT")) # the capture tool copies nothing back without it
	quit()


func _wear() -> void:
	var c: Dictionary = g.get("collectibles")
	var hud := main.get("hud") as CanvasLayer
	var prints: Array = (Goods.get_script_constant_map().PRINTS as Array).map(func(d: Dictionary) -> String: return d["id"])
	var boards: Array = (Goods.get_script_constant_map().BOARDS as Array).map(func(d: Dictionary) -> String: return d["id"])
	for i in boards.size() + 1:
		c["worn"] = {} if i == 0 else {"board": boards[i - 1], "jacket": prints[(i - 1) % prints.size()]}
		put(Vector3(0, 0.3, 40), Vector3.FORWARD)
		(main.get("rig").get("camera") if main.get("rig").get("camera") else main.get("rig").get_child(0)).set("current", true)
		await _for(1.1, func() -> Dictionary: return {"fwd": 1.0})
		await _snap("wear_%d_ride" % i)
		hud.visible = false
		var visual: Node3D = main.get("visual")
		var hero: Node3D = visual.get("hero")
		await _for(0.05, func() -> Dictionary: return {"ollie": 1.0})
		_look(hero.global_position + hero.global_basis.z * 2.0 + Vector3.UP * 1.5, hero.global_position + Vector3.UP * 1.1, 45.0)
		await _snap("wear_%d_back" % i)
		var board: Node3D = visual.get("board")
		var at := board.global_transform * Vector3(0, 0.1, 0)
		_look(at + board.global_basis * Vector3(0.45, -0.75, 0.2), at, 48.0)
		await _snap("wear_%d_under" % i)
		_look(at + board.global_basis * Vector3(0.8, 0.45, 0.5), at, 48.0)
		await _snap("wear_%d_top" % i)
		hud.visible = true
		await _for(0.5)
	c["worn"] = {}


## The house stage by stage: from the street, from the plaza, on the forecourt, and the rent and the medals close up.
func _hq() -> void:
	var c: Dictionary = g.get("collectibles")
	for i in 12:
		c["legend_%d" % i] = [3000, 9000, 60000, 0][i % 4]
	c["medals"] = {"m1": 7, "m2": 3, "m3": 7, "m4": 1, "m5": 5, "m9": 7, "m10": 1, "m6": 3}
	var hud := main.get("hud") as CanvasLayer
	for stage in 4:
		if stage > 0:
			_own("hq_%d" % stage)
		c["till"] = [60.0, 260.0, 510.0, 1000.0][stage]
		m.get("turf").set("raid_wait", 9999.0)
		put(Vector3(9.5, 0.3, 126), Vector3.BACK)
		await _for(0.8)
		hud.visible = false
		for view: Array in [["street", Vector3(-9, 4.4, 70), Vector3(0, 9, 140), 62.0], ["plaza", Vector3(13, 2.2, 101), Vector3(0, 7.5, 140), 75.0],
				["card", Vector3(27, 5.5, 101), Vector3(3.5, 7.6, 140), 46.0], ["wide", Vector3(-13, 4.2, 131.5), Vector3(3.0, 2.9, 140.5), 80.0], ["rent", Vector3(6.9, 1.35, 136.2), Vector3(5.6, 0.45, 138.8), 55.0], ["front", Vector3(-3, 4.4, 126.5), Vector3(-9, 4.6, 140), 70.0]]:
			_look(view[1], view[2], view[3])
			await _for(0.12)
			await _snap("hq_%d_%s" % [stage, view[0]])
		hud.visible = true
	hud.visible = false
	_look(Vector3(-12.2, 5.2, 134.6), Vector3(-12.2, 5.3, 140), 62.0)
	await _for(0.12)
	await _snap("hq_medals")
	_look(Vector3(17.3, 9.6, 146.5), Vector3(18.6, 4.5, 128), 70.0)
	await _for(0.12)
	await _snap("hq_drop")
	hud.visible = true


func _raids() -> void:
	(main.get("rig").get("camera") if main.get("rig").get("camera") else main.get("rig").get_child(0)).set("current", true)
	var turf: Node = m.get("turf")
	var c: Dictionary = g.get("collectibles")
	g.set("upgrades", {"pop": 1, "speed": 1, "balance": 1, "armor": 1, "blaster": 1, "overclock": 1})
	await _for(0.5)
	for d: String in ["Diamond Plaza", "The Cut", "Razorback Yard", "Chrome Heights", "Neon Row"]:
		c["owned_" + d] = true
		g.get("turf")[d] = 1.0
	var list: Array = [["crew", "Diamond Plaza"], ["paint", "Neon Row"], ["wired", "Diamond Plaza"], ["collector", "Chrome Heights"]]
	for r: Array in list:
		turf.call("start_raid", r[1], r[0])
		await _for(0.3)
		var at: Vector3 = turf.get("raids").call("target")
		var from: Vector3 = at + ((m.call("mark", "plaza") as Vector3) - at).normalized() * Vector3(12, 0, 12)
		from.y = m.call("ground_at", from) + 0.3
		put(from, ((at - from) * Vector3(1, 0, 1)).normalized())
		await _for(1.3, func() -> Dictionary: return {"fwd": 0.6})
		await _snap("raid_%s" % r[0])
		await _for(2.0)
		await _snap("raid_%s_2" % r[0])
		turf.call("end_raid")
		await _for(0.6)


func _cards() -> void:
	(main.get("rig").get("camera") if main.get("rig").get("camera") else main.get("rig").get_child(0)).set("current", true)
	var c: Dictionary = g.get("collectibles")
	g.set("upgrades", {"pop": 1, "speed": 1, "balance": 1, "armor": 1, "blaster": 1, "overclock": 1})
	c["run"] = {"n": 4, "best": 9, "last": "x", "clock": 10.0, "cold": {}, "hot": "hit", "hot_until": 999.0}
	for i in 6:
		var type: String = ["collect", "run", "rush", "hit", "heat", "bet"][i]
		put(m.call("phone_pos", i) + Vector3(0.6, 0.3, 1.2), Vector3.FORWARD)
		await _for(1.2)
		await _snap("card_%d_%s_phone" % [i, type])
		m.call("start_job", type, m.call("phone_pos", i))
		await _for(1.6, func() -> Dictionary: return {"fwd": 1.0})
		await _snap("card_%d_%s" % [i, type])
		if type == "hit": # skip to the fight
			m.get("_goals")[0]["have"] = 99.0
			m.get("_goals")[0]["done"] = true
			await _for(0.4)
			put((m.call("targets") as PackedVector3Array)[0] + Vector3(6, 0.3, 6), Vector3(-1, 0, -1).normalized())
			await _for(1.0)
			await _snap("card_3_hit_fight")
		m.call("abort")
		g.call("add_heat", -5.0)
		m.get("crowd").call("clear", "police")
	c["legend_0"] = 5200
	c["legend_9"] = 1600
	for i: int in [0, 9]:
		var at: Vector3 = m.get("legends").get("LINES")[i]["start"]
		put(at + Vector3(0, 0.1, 8 if i == 0 else 4), Vector3.FORWARD)
		s.set("velocity", Vector3(0, 0, -6))
		await _for(0.7, func() -> Dictionary: return {"fwd": 1.0})
		await _snap("line_%d_offer" % i)
		await _for(0.4, func() -> Dictionary: return {"fwd": 1.0, "interact": 1.0})
		await _snap("line_%d" % i)
		m.get("legends").call("stop", "")
	c["till"] = 1000.0
	put(m.call("mark", "hq") + Vector3(-12, 0.1, 0), Vector3.RIGHT)
	await _for(1.4, func() -> Dictionary: return {"fwd": 0.7})
	await _snap("rent")


## The STYLE tab of the shop: a board held up, a print turned round, bought, HQ.
func _shop() -> void:
	var menus: Node = main.get("menus")
	if not "shop_tab" in menus:
		print("no STYLE tab in this ui")
		return
	g.set("upgrades", {"pop": 1, "speed": 1, "balance": 1, "armor": 1, "blaster": 1, "overclock": 1})
	put(m.call("mark", "shop") + Vector3(0, 0.2, -2))
	await _for(0.6)
	menus.call("open_shop")
	await _for(0.8)
	await _snap("shop_upgrades")
	menus.call("set_tab", 1)
	for pick: Array in [["good:hazard", false], ["good:viper", false], ["good:longhorn", true], ["good:tusk", true], ["good:hq", false]]:
		for i in (menus.get("items") as Array).size():
			if menus.get("items")[i].id == pick[0]:
				menus.set("sel", i)
		if pick[1]:
			menus.call("activate")
		await _for(1.2)
		await _snap("shop_%s%s" % [String(pick[0]).trim_prefix("good:"), "_bought" if pick[1] else ""])
	menus.call("back")


## What each stage costs: frame time, GPU time and draw calls in front of the house, bare house first and last.
func _time() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var c: Dictionary = g.get("collectibles")
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	m.get("turf").set("raid_wait", 9999.0)
	put(Vector3(9.5, 0.3, 126), Vector3.BACK)
	await _for(2.0)
	for stage: int in [0, 1, 2, 3, 0, 3]:
		c["goods"] = {}
		for i in stage:
			_own("hq_%d" % (i + 1))
		c["till"] = 1000.0 if stage > 0 else 0.0
		await _for(2.0)
		for view: Array in [["plaza", Vector3(9, 3.0, 112), Vector3(0, 6.5, 140), 75.0], ["yard", Vector3(-13, 4.2, 131.5), Vector3(3.0, 2.9, 140.5), 80.0]]:
			_look(view[1], view[2], view[3])
			await _for(0.5)
			var ms: Array[float] = []
			var gpu := 0.0
			var draws := 0.0
			for i in 240:
				var from := Time.get_ticks_usec()
				await process_frame
				ms.append((Time.get_ticks_usec() - from) / 1000.0)
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
				draws += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			ms.sort()
			print("TIME stage %d %s: median %.2f ms, worst in a hundred %.2f ms, GPU %.2f ms, %d draw calls" % [stage, view[0], ms[120], ms[237], gpu / 240.0, draws / 240.0])
