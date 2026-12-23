extends SceneTree
## tools/shot.sh res://tests/shot_ai.gd out.png VIEW=cars|fight|boss

var g: Node
var cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await process_frame
	seed(7)
	g = root.get_node("G")
	root.get_node("Juice").process_mode = Node.PROCESS_MODE_DISABLED
	g.save_enabled = false
	g.state = "play"
	var stub: GDScript = load("res://tests/ai_stub.gd")
	var city: Node3D = stub.StubCity.new()
	city.lanes.clear()
	city.walks.clear()
	root.add_child(city)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	floor_mesh.mesh = plane
	var look_script: GDScript = load("res://look/look.gd")
	floor_mesh.material_override = look_script.mat("asphalt_wet")
	root.add_child(floor_mesh)
	var look: Node3D = look_script.new()
	root.add_child(look)
	look.set_mood("play", 0.0)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	g.camera = cam
	g.city = city
	await frames(20)
	match OS.get_environment("VIEW"):
		"fight":
			await _fight(stub)
		"boss":
			await _boss(stub)
			if OS.get_environment("PHASE") in ["tell", "fists", "open", "slam", "sweep", "high", "walk", "charge"]:
				return
		"strip":
			await _strip(stub)
			return
		"falls":
			await _falls(stub)
			return
		"peds":
			await _peds(stub)
			return
		"ring":
			await _ring(stub)
			return
		"board":
			await _crew(stub)
			for a: Node in root.find_children("*", "CharacterBody3D", true, false):
				if a.get("variant") == "rider":
					a.set_physics_process(false)
					a.rotation.y = PI * 0.5 + 0.5
					_view(a.position + Vector3(1.5, 1.0, 2.0), a.position + Vector3(0, 0.45, 0), 45.0)
			await frames(20)
		"crew":
			await _crew(stub)
		"shield":
			await _shield(stub)
			quit()
			return
		_:
			await _cars(stub)
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


func _view(from: Vector3, at: Vector3, fov: float) -> void:
	cam.fov = fov
	cam.look_at_from_position(from, at)
	cam.reset_physics_interpolation()


func _lamp(pos: Vector3, color: Color, energy: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = 16.0
	root.add_child(l)
	l.position = pos


func _cars(_stub: GDScript) -> void:
	var car_script: GDScript = load("res://ai/car.gd")
	var types := ["car_muscle", "car_van", "car_cop", "car_lux"]
	for i in types.size():
		var c: Node3D = car_script.new()
		c.setup(types[i])
		root.add_child(c)
		# near row shows noses, far row shows tails
		c.set_pose(Vector3(-6.0 + i * 4.0, 0, 0), Vector3(0.55, 0, 0.83).normalized())
		var back: Node3D = car_script.new()
		back.setup(types[i])
		root.add_child(back)
		back.set_pose(Vector3(-7.5 + i * 5.0, 0, -10), Vector3(0.45, 0, -0.9).normalized())
		back.chasing = true
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.auto_populate = false
	root.add_child(crowd)
	var d: Node3D = crowd.spawn("drone", Vector3(-3.5, 3.0, -2), {})
	var h: Node3D = crowd.spawn("drone", Vector3(5.5, 3.4, -5), {"heavy": true})
	crowd.set_physics_process(false)
	for x: Node3D in [d, h]:
		x.set_physics_process(false)
		x.rotation.y = PI - 0.4
	_lamp(Vector3(-5, 5, 6), Color("dfe8ff"), 3.0)
	_lamp(Vector3(7, 4, 3), Color("ff2e88"), 2.0)
	_view(Vector3(1.0, 5.2, 12.5), Vector3(0.6, 0.6, -2.5), 58.0)
	await frames(40)


## A skater carving through a crew, one frame every 0.1 s of game time: judge the hit as motion.
func _strip(stub: GDScript) -> void:
	root.get_node("Juice").process_mode = Node.PROCESS_MODE_ALWAYS
	var player: Node3D = stub.StubPlayer.new()
	root.add_child(player)
	g.player = player
	player.add_child(load("res://ai/ai_util.gd").humanoid("hero"))
	player.global_position = Vector3(0, 0, 7)
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.auto_populate = false
	root.add_child(crowd)
	var combat: Node = load("res://ai/combat.gd").new()
	root.add_child(combat)
	combat.police_enabled = false
	g.hp = 100000.0
	var hit_man: Node3D = crowd.spawn("thug", Vector3(0.0, 0.05, -1.0), {"variant": OS.get_environment("WHO"), "activity": "lean", "hp": 200.0 if OS.get_environment("LIVE") == "1" else 40.0})
	crowd.spawn("thug", Vector3(-1.6, 0.05, -4.2), {"variant": "", "activity": "lean"})
	crowd.spawn("thug", Vector3(2.0, 0.05, -5.0), {"variant": "pistol", "activity": "lean"})
	for a: Node3D in crowd.actors:
		a.cool = 9.0
	hit_man.set_physics_process(false) # he waits for it
	hit_man.rotation.y = PI
	_lamp(Vector3(-4, 4, 2), Color("dfe8ff"), 2.0)
	_view(Vector3(4.6, 1.9, 0.6), Vector3(-0.2, 1.0, -2.6), 58.0)
	await frames(60)
	# WHO=brute: at the shield; HEAVY=1: the third swing
	if OS.get_environment("HEAVY") == "1":
		combat._chain_n = 2
		combat._swing_ms = 1 << 40
	var bashed := false
	var t := 0.0
	var next := 0.0
	var shots: Array[Image] = []
	while shots.size() < 16:
		await process_frame
		var dt := root.get_process_delta_time()
		t += minf(dt / maxf(Engine.time_scale, 0.001), 0.05) # as Juice counts it: reading the picture back is slow
		player.velocity = Vector3(0, 0, -9)
		if player.global_position.z > -2.5:
			player.global_position += player.velocity * dt
		var near: float = hit_man.global_position.distance_to(player.global_position) if is_instance_valid(hit_man) else 99.0
		if not bashed and near < 2.6 and t > 0.05:
			bashed = true
			hit_man.set_physics_process(true)
			if OS.get_environment("HEAVY") == "1":
				combat._swing_ms = load("res://ai/ai_util.gd").now_ms()
				combat._chain_n = 2
			player.attacked.emit()
			next = t
			var pp := player.global_position
			_view(pp + Vector3(5.2, 1.5, -0.6), pp + Vector3(0, 0.95, -2.2), 44.0)
			await process_frame
		if bashed and t >= next:
			next += maxf(1.0 / 30.0, OS.get_environment("EVERY").to_float())
			shots.append(root.get_texture().get_image())
	_sheet(shots, 4)
	quit()


## Struck and going down, thirty pictures a second: brawler, brute and board girl, by a light blow, a heavy one and the last
## one. Nine sheets next to SHOT.
func _falls(stub: GDScript) -> void:
	root.get_node("Juice").process_mode = Node.PROCESS_MODE_ALWAYS
	var player: Node3D = stub.StubPlayer.new()
	root.add_child(player)
	g.player = player
	player.add_child(load("res://ai/ai_util.gd").humanoid("hero"))
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.auto_populate = false
	root.add_child(crowd)
	var combat: Node = load("res://ai/combat.gd").new()
	root.add_child(combat)
	combat.police_enabled = false
	_lamp(Vector3(-4, 4, 2), Color("dfe8ff"), 2.0)
	var U: GDScript = load("res://ai/ai_util.gd")
	for who: String in ["", "brute", "rider"]:
		for blow: String in ["light", "heavy", "ko"]:
			if OS.has_environment("ONLY") and not (who + "_" + blow) in OS.get_environment("ONLY").split(","):
				continue
			seed(int(OS.get_environment("DICE")) if OS.has_environment("DICE") else 5)
			g.hp = 100000.0
			player.global_position = Vector3(0, 0, 4)
			var man: Node3D = crowd.spawn("thug", Vector3(0.0, 0.05, -1.0), {"variant": who, "activity": "lean", "hp": 20.0 if blow == "ko" else 400.0, "tag": "s"})
			man.gunner = false
			man.cool = 30.0
			man.alert(false)
			await frames(40)
			man.cool = 30.0
			man.rotation.y = PI
			if who == "brute":
				man.open_t = 3.0 # past his shield
			U.place(man, Vector3(0.0, 0.05, -1.0))
			man.set_physics_process(false)
			player.global_position = Vector3(0, 0, 1.2)
			player.velocity = Vector3(0, 0, -8)
			if OS.has_environment("BEHIND"): # struck in the back by somebody who stands: his legs just go
				man.rotation.y = 0.0
				man.hp = minf(man.hp, 20.0)
				player.velocity = Vector3.ZERO
			combat._finish_ms = 1 << 40
			combat._chain_n = 2 if blow == "heavy" else 0
			combat._swing_ms = U.now_ms() if blow == "heavy" else -10000
			_view(Vector3(4.4, 1.1, -2.2), Vector3(0.0, 0.75, -2.6), 50.0)
			await process_frame
			man.set_physics_process(true)
			if OS.has_environment("BEHIND"):
				seed(int(OS.get_environment("DICE")) + man.get_index())
				man._last_blow = "thrown"
				man.take_hit(60.0, Vector3(0, 3, -10), "bash")
			else:
				player.attacked.emit()
			var shots: Array[Image] = []
			var t := 0.0
			while shots.size() < 24 and is_instance_valid(man):
				await process_frame
				if not is_instance_valid(man):
					break
				t += root.get_process_delta_time()
				player.global_position += player.velocity * root.get_process_delta_time()
				player.velocity = player.velocity.limit_length(8.0)
				if t >= shots.size() / 30.0 and man.hp < (20.0 if blow == "ko" else 400.0):
					shots.append(root.get_texture().get_image())
				elif shots.is_empty():
					t = 0.0
				var at: Vector3 = man.global_position if is_instance_valid(man) else Vector3.ZERO
				if at != Vector3.ZERO and at.length() < 40.0:
					_view(Vector3(at.x + 3.6, 1.0, at.z + 0.8), Vector3(at.x, 0.7, at.z), 48.0)
			print("%s %s %s %s ends at %s mode %s" % [who, blow, man._blow if is_instance_valid(man) else "", man._fall if is_instance_valid(man) else "", man.global_position if is_instance_valid(man) else null, man.mode if is_instance_valid(man) else -1])
			_sheet(shots, 6, OS.get_environment("SHOT").get_basename() + "_%s_%s.png" % [who if who != "" else "brawler", blow])
			crowd.clear("")
			await frames(10)
	quit()


## All stills on one picture, a third of a second apart or less, read like a page.
func _sheet(shots: Array[Image], across: int, to := "") -> void:
	var w := 640
	var h := 360
	var out := Image.create(w * across, h * ceili(float(shots.size()) / across), false, Image.FORMAT_RGB8)
	for i in shots.size():
		shots[i].convert(Image.FORMAT_RGB8)
		shots[i].resize(w, h, Image.INTERPOLATE_LANCZOS)
		out.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i(i % across * w, i / across * h))
	out.save_png(to if to != "" else OS.get_environment("SHOT"))


## The shield man: standing, walking, about to charge, open, from the front and from behind.
func _shield(stub: GDScript) -> void:
	var player: Node3D = stub.StubPlayer.new()
	root.add_child(player)
	g.player = player
	player.global_position = Vector3(0, 0, 7)
	player.heading = Vector3.FORWARD
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.auto_populate = false
	root.add_child(crowd)
	var man: Node3D = crowd.spawn("thug", Vector3(0, 0.05, 0), {"variant": "brute"})
	man.rotation.y = PI
	_lamp(Vector3(-3, 4, 5), Color("dfe8ff"), 3.0)
	_lamp(Vector3(4, 3, -3), Color("ff2e88"), 2.5)
	g.hp = 100000.0
	var shots: Array[Image] = []
	await frames(40)
	man.alert(false)
	for i in 8:
		var at := man.global_position
		match i:
			2:
				man.mode = 3
				man.charging = true
				man.strike_at = 9.0
				man.mode_t = 0.0
				man.anim("block")
			4:
				man.charging = false
				man._whiff()
			6:
				man.open_t = 0.0
				man._set_mode(2)
				man.take_hit(30.0, Vector3(0, 0, -8), "bash")
		await frames(8 if i == 6 else 26)
		at = man.global_position
		_view(at + (Vector3(2.6, 1.7, 6.2) if i % 2 == 0 else Vector3(-5.6, 1.7, -2.6)), at + Vector3(0, 1.05, 0), 28.0)
		await frames(3)
		shots.append(root.get_texture().get_image())
	_sheet(shots, 4)


func _crew(stub: GDScript) -> void:
	var player: Node3D = stub.StubPlayer.new()
	root.add_child(player)
	player.global_position = Vector3(0, 0, 60)
	g.player = player
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.auto_populate = false
	root.add_child(crowd)
	var looks := ["", "pistol", "rider", "brute"]
	for i in 4:
		crowd.spawn("thug", Vector3(-4.2 + i * 2.8, 0.05, 0), {"variant": looks[i], "activity": "spray" if i == 0 else "talk"}).rotation.y = PI
	_lamp(Vector3(-4, 4, 4), Color("dfe8ff"), 2.5)
	_lamp(Vector3(5, 4, 3), Color("ff2e88"), 1.5)
	_view(Vector3(0.0, 2.0, 6.6), Vector3(0.0, 1.1, 0.0), 55.0)
	await frames(100)
	for a: Node3D in crowd.actors:
		if a.variant == "rider":
			a.alert(false)
	await frames(8)


func _fight(stub: GDScript) -> void:
	var player: Node3D = stub.StubPlayer.new()
	root.add_child(player)
	g.player = player
	var hero: Node3D = load("res://ai/ai_util.gd").humanoid("hero")
	player.add_child(hero)
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.auto_populate = false
	root.add_child(crowd)
	var combat: Node = load("res://ai/combat.gd").new()
	root.add_child(combat)
	combat.police_enabled = false
	var flyer: Node3D = crowd.spawn("thug", Vector3(1.4, 0.05, -1.2), {"gunner": false})
	crowd.spawn("thug", Vector3(-2.2, 0.05, -1.4), {"gunner": false})
	crowd.spawn("thug", Vector3(-4.5, 0.05, -7.0), {"gunner": true})
	crowd.spawn("thug", Vector3(3.8, 0.05, -5.0), {"gunner": true})
	crowd.spawn("enforcer", Vector3(0.6, 0.05, -6.5), {"shield": true, "gunner": true})
	crowd.spawn("ped", Vector3(-6.5, 0.05, -3.0), {})
	crowd.spawn("drone", Vector3(4.0, 3.5, -4.0), {})
	_lamp(Vector3(-4, 4, 2), Color("19b5ff"), 2.5)
	_lamp(Vector3(4, 4, -4), Color("ff2e88"), 2.5)
	_view(Vector3(2.0, 3.4, 6.5), Vector3(-0.3, 1.0, -3.0), 62.0)
	g.hp = 100000.0
	# wait until someone is telegraphing with the laser, then bash and shoot
	for i in 500:
		await process_frame
		var aiming := false
		for a: Node3D in crowd.actors:
			if a.get("mode") == 5 and a.mode_t > 0.35 and a.kind != "drone":
				aiming = true
		if aiming and i > 90:
			break
	player.velocity = Vector3(3, 0, -11)
	flyer.take_hit(100.0, Vector3(7, 7, -5), "bash")
	player.blasted.emit()
	await frames(12)
	if OS.get_environment("CLOSE") == "1":
		crowd.clear("")
		combat.set("aim_target", null)
		await frames(90)
		g.upgrades.blaster = 2
		combat.set("ammo", 12)
		player.heading = Vector3(0.9, 0, -0.45).normalized()
		g.camera = null
		player.blasted.emit()
		_view(Vector3(1.0, 1.9, 2.2), Vector3(2.4, 1.1, -1.4), 55.0)
		await frames(6)


func _boss(stub: GDScript) -> void:
	var player: Node3D = stub.StubPlayer.new()
	root.add_child(player)
	g.player = player
	player.global_position = Vector3(0, 0, 6)
	player.add_child(load("res://ai/ai_util.gd").humanoid("hero"))
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.auto_populate = false
	root.add_child(crowd)
	var combat: Node = load("res://ai/combat.gd").new()
	root.add_child(combat)
	combat.police_enabled = false
	var boss: Node3D = crowd.spawn("boss", Vector3.ZERO, {"hp": 600.0})
	g.hp = 100000.0
	_lamp(Vector3(-6, 6, 4), Color("dfe8ff"), 2.5)
	_view(Vector3(7.0, 6.5, 14.0), Vector3(0.0, 1.2, -3.0), 65.0)
	await frames(150)
	if OS.get_environment("PHASE") == "tell": # each attack from the throne: his arms, then the blow
		var page: Array[Image] = []
		for pick in 4:
			for i in 3:
				boss._attack_t = 9.0
				boss._lob_cd = 9.0
				if i == 0:
					boss._end_ram()
					boss._aim_t = -1.0
					await frames(40)
					boss._arms.show_(["crew", "coins", "aim", "ram"][pick])
					if pick == 3:
						boss._start_ram(player.global_position)
				elif i == 2:
					boss._arms.let_go()
				await frames([12, 14, 7][i])
				var eye: Vector3 = boss.focus_point()
				var ahead: Vector3 = -boss.global_basis.z
				_view(eye + ahead * 9.0 + Vector3(ahead.z, 0, -ahead.x) * 3.0 + Vector3.DOWN * 0.6, eye, 40.0)
				await process_frame
				await process_frame
				page.append(root.get_texture().get_image())
		_sheet(page, 3)
		quit()
		return
	if OS.get_environment("PHASE") == "open": # the wind knocked out of him, from the crash until he is up again
		boss.checkpoint = 2
		boss._resume(2)
		await frames(20)
		boss.global_position = Vector3(-1, 0, -5)
		boss._dash_hit = false
		boss._crash()
		var page: Array[Image] = []
		var t := 0.0
		_view(Vector3(3.0, 2.4, 3.6), Vector3(-1.0, 1.7, -4.6), 50.0)
		while page.size() < 16:
			await process_frame
			t += root.get_process_delta_time()
			if t >= page.size() * 0.23:
				page.append(root.get_texture().get_image())
		_sheet(page, 4)
		quit()
		return
	if OS.get_environment("PHASE") == "fists": # his three punches, from the run-up to the last
		boss.checkpoint = 2
		boss._resume(2)
		await frames(20)
		boss.global_position = Vector3(-1, 0, -9)
		boss.attack_i = 0
		boss._next_attack(player.global_position)
		var page: Array[Image] = []
		var t := 0.0
		_view(Vector3(6.5, 2.6, 8.0), Vector3(0.0, 1.6, 0.5), 60.0)
		while page.size() < 16:
			await process_frame
			t += root.get_process_delta_time()
			if t >= page.size() * 0.13:
				page.append(root.get_texture().get_image())
		_sheet(page, 4)
		quit()
		return
	var look := OS.get_environment("PHASE")
	if look in ["slam", "sweep", "high", "walk", "charge"]: # on foot: the leap with the ring, the two blades, his run
		boss.checkpoint = 2
		boss._resume(2)
		await frames(20)
		var far_ := look == "walk" or look == "charge"
		boss.global_position = Vector3(-1, 0, -9.5 if far_ else -5.5)
		if look == "walk":
			boss._set_mode(2) # IDLE: he comes for the skater
			boss.mode_t = -9.0
		else:
			boss._told = true
			boss.phase = 3 if look in ["sweep", "high"] else 2
			boss._high_next = look == "high"
			boss.attack_i = {"slam": 1, "sweep": -1, "high": -1, "charge": 2}[look]
			boss._next_attack(player.global_position)
		var page: Array[Image] = []
		var t := 0.0
		var step_: float = {"slam": 0.12, "walk": 0.07, "charge": 0.11, "sweep": 0.13}.get(look, 0.16)
		_view(Vector3(7.5, 2.8, 6.5) if not far_ else Vector3(9.5, 2.4, -4.0), Vector3(0.0, 1.8, -2.5) if not far_ else Vector3(0.0, 1.6, -5.0), 62.0)
		while page.size() < 16:
			await process_frame
			t += root.get_process_delta_time()
			if t >= page.size() * step_:
				page.append(root.get_texture().get_image())
		_sheet(page, 4)
		quit()
		return
	boss.on_combo(9000)
	var want := 4 if OS.get_environment("PHASE") != "3" else 8
	if want == 8:
		boss.take_hit(70.0, Vector3.FORWARD, "coin")
		boss.hp = 190.0
		boss.phase = 3
	for i in 3000:
		await process_frame
		if OS.get_environment("PHASE") == "limo":
			boss.phase = 3
			if boss.limo_p > 1.55:
				break
			continue
		if boss.mode == want and boss.mode_t > (0.45 if want == 4 else 1.6):
			break


## Straight through a knot of people at 9 m/s, one frame every 0.15 s: nobody may be skated through.
func _peds(stub: GDScript) -> void:
	var player: Node3D = stub.StubPlayer.new()
	root.add_child(player)
	g.player = player
	player.add_child(load("res://ai/ai_util.gd").humanoid("hero"))
	player.global_position = Vector3(0, 0, 9)
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.auto_populate = false
	root.add_child(crowd)
	for i in 7:
		var q := Vector3(cos(i * TAU / 7.0) * 1.6, 0, sin(i * TAU / 7.0) * 1.3 - 1.0)
		var ped: Node3D = crowd.spawn("ped", q, {"tag": "civ"})
		ped.loiter = true
		ped.post = q
	_lamp(Vector3(-4, 4, 2), Color("dfe8ff"), 2.5)
	_view(Vector3(4.5, 2.6, 4.0), Vector3(-0.3, 0.8, -0.8), 60.0)
	await frames(90)
	await _series(player, Vector3(0, 0, -9), 0.15, 12)


## A standing skater ringed by five: who is winding up, who waits.
func _ring(stub: GDScript) -> void:
	var player: Node3D = stub.StubPlayer.new()
	root.add_child(player)
	g.player = player
	player.add_child(load("res://ai/ai_util.gd").humanoid("hero"))
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.auto_populate = false
	root.add_child(crowd)
	var combat: Node = load("res://ai/combat.gd").new()
	root.add_child(combat)
	combat.police_enabled = false
	g.max_hp = 100000.0
	g.hp = 100000.0
	for a: Node3D in crowd.spawn_wave("thug", 5, Vector3(0, 0, -7), 3.0, "ring"):
		a.alert(false)
	_lamp(Vector3(-4, 4, 2), Color("dfe8ff"), 2.5)
	_view(Vector3(0.8, 3.0, 5.2), Vector3(0, 0.9, -1.6), 66.0)
	await frames(200)
	var shots: Array[Image] = []
	var t := 0.0
	while shots.size() < 16: # a page of it, a quarter of a second apart
		await process_frame
		t += root.get_process_delta_time()
		player.velocity = Vector3.ZERO # a shove would send this one gliding for ever
		if t >= shots.size() * 0.25:
			shots.append(root.get_texture().get_image())
	_sheet(shots, 4)
	quit()


func _series(player: Node3D, vel: Vector3, every: float, count: int) -> void:
	var base := OS.get_environment("SHOT").get_basename()
	var t := 0.0
	var next := 0.0
	var shot := 0
	player.velocity = vel
	while shot < count:
		await process_frame
		var dt := root.get_process_delta_time()
		t += dt
		player.global_position += vel * dt
		if t >= next:
			next += every
			shot += 1
			root.get_texture().get_image().save_png("%s_%02d.png" % [base, shot])
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
