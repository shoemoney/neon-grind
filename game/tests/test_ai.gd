extends SceneTree
## godot --headless --path game --script res://tests/test_ai.gd

var U: GDScript
var g: Node
var juice: Node
var city: Node3D
var player: Node3D
var crowd: Node3D
var traffic: Node3D
var combat: Node
var fails := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second * Engine.time_scale


func until(cond: Callable, seconds: float) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second * Engine.time_scale
	return cond.call()


func _reset_player(at: Vector3 = Vector3(0, 0, 0)) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.state = 0
	player.heading = Vector3.FORWARD
	g.hp = g.max_hp


func _run() -> void:
	await process_frame
	seed(20891)
	g = root.get_node("G")
	U = load("res://ai/ai_util.gd")
	juice = root.get_node("Juice")
	juice.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.time_scale = 2.0
	g.save_enabled = false
	g.state = "play"
	g.heat = 0.0
	g.money = 0
	g.upgrades.armor = 0
	g.upgrades.blaster = 0
	var stub: GDScript = load("res://tests/ai_stub.gd")
	city = stub.StubCity.new()
	root.add_child(city)
	player = stub.StubPlayer.new()
	root.add_child(player)
	g.city = city
	g.player = player
	g.camera = null
	traffic = load("res://ai/traffic.gd").new()
	traffic.car_count = 0
	crowd = load("res://ai/crowd.gd").new()
	crowd.auto_populate = false
	crowd.ambient_gangs = false
	crowd.auto_variants = false
	combat = load("res://ai/combat.gd").new()
	combat.police_enabled = false
	root.add_child(traffic)
	root.add_child(crowd)
	root.add_child(combat)
	await wait(0.2)

	await _test_thug()
	await _test_bash_and_coin()
	await _test_round1()
	await _test_heat()
	await _test_police()
	await _test_traffic()
	await _test_crowd()
	await _test_round2()
	await _test_flow()
	await _test_stock()
	await _test_economy()

	print("test_ai: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _test_thug() -> void:
	print("thug")
	_reset_player()
	var t: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -16), {"tag": "t", "gunner": false})
	await wait(1.2)
	var d := t.global_position.distance_to(player.global_position)
	check(d < 13.0, "chases the player (%.1f m after 1.2 s)" % d)
	var hurt := await until(func() -> bool: return g.hp < g.max_hp, 8.0)
	check(hurt and player.hits > 0, "melee attack lands (hp %.0f)" % g.hp)
	t.take_hit(100.0, Vector3(6, 4, 0), "test")
	check(not t.alive and crowd.count("t") == 0, "thug dies at 0 hp")
	_reset_player()
	var s: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -12), {"tag": "t", "gunner": true})
	var shot := await until(func() -> bool: return g.hp < g.max_hp, 8.0)
	check(shot, "pistol burst hits a standing target (hp %.0f)" % g.hp)
	crowd.clear("t")
	# a skater crossing the line of fire dodges the slow tracers
	_reset_player()
	s = crowd.spawn("thug", Vector3(0, 0.1, -14), {"tag": "t", "gunner": true})
	var moved := 0.0
	while moved < 4.0:
		await physics_frame
		var dt := Engine.time_scale / Engine.physics_ticks_per_second
		moved += dt
		player.velocity = Vector3(11.0 if fmod(moved, 2.0) < 1.0 else -11.0, 0, 0)
		player.global_position += player.velocity * dt
	check(g.hp >= g.max_hp - 6.0, "moving across the line dodges (hp %.0f)" % g.hp)
	check(s.alive, "gunner still standing")
	crowd.clear("")


func _test_bash_and_coin() -> void:
	print("bash and coin blaster")
	_reset_player()
	var t: Node3D = crowd.spawn("thug", Vector3(0.3, 0.1, -2.0), {"tag": "t"})
	await wait(0.05)
	var money: int = g.money
	player.velocity = Vector3(0, 0, -11)
	player.state = 2
	player.attacked.emit()
	check(not t.alive, "bash above 9 m/s one-shots a thug")
	check(g.money > money, "coins burst out ($%d)" % (g.money - money))
	check(player.get_node("Tricks").log_.back()[0] == "Drive-by", "grinding bash scores a Drive-by")
	await wait(2.0)
	_reset_player()
	var slow: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -2.0), {"tag": "t"})
	await wait(0.05)
	player.attacked.emit()
	check(slow.alive and slow.hp < 40.0, "standing bash only hurts (hp %.0f)" % slow.hp)
	var behind: Node3D = crowd.spawn("thug", Vector3(0, 0.1, 2.2), {"tag": "t"})
	await wait(0.05)
	player.attacked.emit()
	check(behind.hp >= 40.0, "bash is a front arc")
	crowd.clear("")
	await wait(0.2)
	_reset_player()
	var far: Node3D = crowd.spawn("thug", Vector3(2.5, 0.1, -14), {"tag": "t"})
	await wait(0.15)
	var ammo: int = combat.ammo
	player.blasted.emit()
	check(combat.aim_target == far, "soft auto aim picks the thug")
	check(combat.ammo == ammo - 1, "a shot spends a coin")
	var hit := await until(func() -> bool: return far.hp < 40.0, 1.5)
	check(hit and absf(far.hp - 26.0) < 0.1, "coin does 14 damage (hp %.0f)" % far.hp)
	combat.ammo = 0
	player.blasted.emit()
	check(combat.ammo == 0, "empty blaster stays empty")
	await wait(2.0)
	check(combat.ammo >= 1, "coins recharge (%d/%d)" % [combat.ammo, combat.max_ammo])
	crowd.clear("")


func _test_round1() -> void:
	print("round 1 combat")
	_reset_player()
	var tricks: Array = player.get_node("Tricks").log_
	crowd.auto_variants = true
	var crew: Array = crowd.spawn_wave("thug", 6, Vector3(0, 0, -30), 4.0, "mix")
	var kinds := {}
	var roles := {}
	for a: Node3D in crew:
		kinds[a.variant] = true
		roles[a.role] = true
	check(kinds.size() == 4 and roles.size() == 3, "a crew mixes brawler, pistol, rider, brute and two flanks")
	var bodies := {}
	for a: Node3D in crew:
		bodies[a.model] = true
	check(bodies.size() >= 3, "bodies in the crew: %s" % [bodies.keys()])
	check(crew.all(func(a: Node3D) -> bool: return a.mode == 0), "crew loiters before it spots him")
	player.global_position = Vector3(0, 0, -15)
	check(await until(func() -> bool: return crew.all(func(a: Node3D) -> bool: return a.mode != 0), 2.0), "one alert wakes the whole crew")
	crowd.clear("")
	crowd.auto_variants = false
	_reset_player()
	var rider: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -8), {"tag": "r", "variant": "rider"})
	var skate := 0.0
	while skate < 4.0:
		await physics_frame
		var dt := Engine.time_scale / Engine.physics_ticks_per_second
		skate += dt
		player.velocity = Vector3(10, 0, 0)
		player.global_position += player.velocity * dt
	check(rider.global_position.distance_to(player.global_position) < 8.0, "rider keeps pace with a skater (%.1f m behind at 10 m/s)" % rider.global_position.distance_to(player.global_position))
	crowd.clear("")
	_reset_player()
	var brute: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -2.0), {"tag": "b", "variant": "brute"})
	await wait(0.05)
	brute.rotation.y = PI
	player.velocity = Vector3(0, 0, -11)
	var cues: Array = []
	var hear := func(text: String, _kind: String) -> void: cues.append(text)
	g.toast.connect(hear)
	player.attacked.emit()
	g.toast.disconnect(hear)
	check(cues.any(func(c: String) -> bool: return c.begins_with("BLOCKED") and c == c.to_upper()), "the block cue is in capitals and starts with BLOCKED %s" % [cues])
	check(brute.alive and brute.hp == 80.0, "brute's shield stops a frontal bash")
	player.state = 1
	player.velocity = Vector3(0, 0, -11)
	brute.rotation.y = PI
	player.attacked.emit()
	check(not brute.alive, "an air bash gets over the shield")
	crowd.clear("")
	await wait(0.3)
	_reset_player()
	tricks.clear()
	var line: Array = []
	for i in 3:
		line.append(crowd.spawn("thug", Vector3(0, 0.1, -2.0 - i * 1.5), {"tag": "pins", "gunner": false}))
	await wait(0.05)
	player.velocity = Vector3(0, 0, -11)
	player.attacked.emit()
	check(await until(func() -> bool: return line.all(func(a: Variant) -> bool: return not is_instance_valid(a) or not a.alive), 2.0), "a launched thug bowls his mates over")
	check(tricks.any(func(t: Array) -> bool: return t[0] == "Strike x3"), "three down is a Strike x3")
	await wait(4.0)
	_reset_player()
	tricks.clear()
	var swinger: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -2.0), {"tag": "m", "gunner": false})
	player.state = 1
	player.air_time = 0.1
	var dodged := await until(func() -> bool: return tricks.any(func(t: Array) -> bool: return t[0] == "Matador"), 4.0)
	check(dodged and g.hp == g.max_hp and swinger.alive, "a timed ollie makes the swing miss (Matador)")
	crowd.clear("")
	_reset_player()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(0, 2, 4)
	var blocker: Node3D = crowd.spawn("thug", Vector3(0.05, 0.1, 2.5), {"tag": "c", "gunner": false})
	await wait(0.1)
	check(blocker._fade > 0.5, "a body between lens and skater is faded")
	await wait(1.0)
	check(absf(blocker.global_position.x) > 0.6 or blocker.global_position.z < 0.5, "and it gets out of the way (x %.1f, z %.1f)" % [blocker.global_position.x, blocker.global_position.z])
	cam.free()
	crowd.clear("")
	Engine.time_scale = 2.0


func _test_heat() -> void:
	print("heat")
	_reset_player()
	g.heat = 0.0
	crowd.spawn("ped", Vector3(5, 0.1, -5), {"tag": "civ"})
	var t: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -5), {"tag": "t"})
	await wait(0.1)
	t.take_hit(100.0, Vector3.FORWARD * 8, "bash")
	check(absf(g.heat - 0.35) < 0.01, "downing a thug near witnesses adds 0.35 (%.2f)" % g.heat)
	g.add_heat(1.0)
	var before: float = g.heat
	combat.unseen_t = 0.0
	combat.police_update(5.0)
	check(is_equal_approx(g.heat, before), "no decay in the first 8 s")
	combat.police_update(5.0)
	check(g.heat < before - 0.5, "decays after 8 s unseen (%.2f -> %.2f)" % [before, g.heat])
	crowd.clear("")
	g.heat = 0.0


func _test_police() -> void:
	print("police response")
	_reset_player()
	g.heat = 0.0
	combat.police_enabled = true
	g.add_heat(4.2)
	for i in 14:
		combat.unseen_t = 0.0
		combat.set("_spawn_t", 0.0)
		combat.set("_cop_car_cool", 0.0)
		combat.police_update(0.01)
	var cops := 0
	var drones := 0
	var near := 999.0
	var far := 0.0
	for a: Node3D in crowd.actors:
		if a.tag == "police":
			var d := a.global_position.distance_to(player.global_position)
			near = minf(near, d)
			far = maxf(far, d)
			if a.kind == "drone":
				drones += 1
			else:
				cops += 1
	check(cops == 4 and drones == 2 and traffic.cops().size() == 2, "heat 4: %d enforcers, %d drones, %d cruisers" % [cops, drones, traffic.cops().size()])
	check(near > 30.0 and far < 75.0, "spawned %.0f to %.0f m away" % [near, far])
	var cruiser: Node3D = traffic.cops()[0]
	var d0: float = cruiser.global_position.distance_to(player.global_position)
	g.hp = 100000.0
	await wait(3.0)
	var d1: float = cruiser.global_position.distance_to(player.global_position)
	check(d1 < d0 - 10.0, "cruiser hunts the player (%.0f -> %.0f m)" % [d0, d1])
	var drone: Node3D
	for a: Node3D in crowd.actors:
		if a.kind == "drone":
			drone = a
	check(await until(func() -> bool: return drone.global_position.distance_to(player.global_position) < 9.0, 9.0), "drone closes in")
	var money: int = g.money
	drone.take_hit(100.0, Vector3.UP, "coin")
	check(not drone.alive, "drone can be shot down")
	await wait(1.4)
	check(g.money > money and not is_instance_valid(drone), "drone explodes")
	g.add_heat(-g.heat)
	combat.police_update(0.1)
	await wait(0.1)
	var left := 0
	for a: Node3D in crowd.actors:
		if a.tag == "police":
			left += 1
	check(left == 0 and traffic.cops().is_empty(), "police leave when heat is gone")
	combat.police_enabled = false
	crowd.clear("")
	g.hp = g.max_hp


func _test_traffic() -> void:
	print("traffic")
	_reset_player(Vector3(0, 0, 0))
	seed(20891) # whatever ran before must not decide where the cars start
	traffic.car_count = 22
	traffic.populate()
	check(traffic.cars.size() >= 20, "%d cars on %d lanes" % [traffic.cars.size(), city.lanes.size()])
	traffic.set_physics_process(false)
	var min_gap := INF
	var travelled := 0.0
	var probe: Node3D = traffic.cars[0]
	var last := probe.global_position
	for step in 3600:
		traffic._physics_process(1.0 / 60.0)
		travelled += probe.global_position.distance_to(last)
		last = probe.global_position
		for i in traffic.cars.size():
			var a: Node3D = traffic.cars[i]
			for j in range(i + 1, traffic.cars.size()):
				var b: Node3D = traffic.cars[j]
				if a.lane == b.lane:
					min_gap = minf(min_gap, a.global_position.distance_to(b.global_position) - a.half_length() - b.half_length())
	check(min_gap > 0.0, "no overlap in 60 simulated s (closest bumpers %.2f m)" % min_gap)
	check(travelled > 300.0, "traffic keeps flowing (%.0f m)" % travelled)
	# he stands in the road somewhere different each time, bends included: every driver must stop short
	var car: Node3D = traffic.cars[0]
	var launched: int = player.launched
	var shortest := INF
	var still := true
	for trial in 16:
		car = traffic.cars[(trial * 5) % traffic.cars.size()]
		var rail: Rail = city.lanes[car.lane]
		player.global_position = Vector3(0, 0, 0)
		for step in 120:
			traffic._physics_process(1.0 / 60.0)
		car.speed = 10.0
		var room := rail.length
		for o: Node3D in traffic.cars:
			if o != car and o.lane == car.lane:
				room = minf(room, fposmod(o.dist - car.dist, rail.length))
		# in the clear stretch ahead, not on top of the car in front
		player.global_position = rail.sample(car.dist + minf(22.0, room * 0.75))
		for step in 360:
			traffic._physics_process(1.0 / 60.0)
			still = still and player.launched == launched
		shortest = minf(shortest, car.global_position.distance_to(player.global_position) - car.half_length())
		still = still and car.speed < 0.5
	check(still and shortest >= 1.8, "brakes for the player in 16 places, bends included (nearest %.2f m short)" % shortest)
	# far cars think four times less often, but every frame still moves them by the same amount
	player.global_position = Vector3(400, 0, 400)
	var far_car: Node3D = traffic.cars[3]
	for step in 240:
		traffic._physics_process(1.0 / 120.0)
	var before_ := far_car.global_position
	var least := INF
	var most_ := 0.0
	var thoughts := 0
	for step in 240:
		traffic._physics_process(1.0 / 120.0)
		var moved_ := far_car.global_position.distance_to(before_)
		before_ = far_car.global_position
		least = minf(least, moved_)
		most_ = maxf(most_, moved_)
		thoughts += int(far_car.owed == 0.0)
	check(thoughts >= 58 and thoughts <= 62, "a far driver thinks at 30 Hz (%d times in 2 s)" % thoughts)
	check(least > 0.03 and most_ < 0.18 and most_ - least < 0.05, "and still rolls smoothly (%.1f to %.1f cm a step)" % [least * 100.0, most_ * 100.0])
	# a cruiser is always waiting, and cannot be found until it is called
	var ready_: Node3D = traffic._spare
	check(ready_ != null and not ready_.visible and not ready_.is_in_group("vehicles") and not ready_ in traffic.cars, "one cruiser stands by unseen")
	var cop: Node3D = traffic.spawn_cop(Vector3(400, 0, 360), Vector3.FORWARD)
	check(cop == ready_ and cop.visible and cop.is_in_group("vehicles") and traffic.cops().size() == 1, "the first chase takes it")
	traffic.dismiss_cops()
	check(traffic._spare == cop and traffic.cops().is_empty() and not cop.visible, "and an undamaged one goes back to waiting")
	# skating hard into a car throws the skater; clearing the roof does not
	g.hp = g.max_hp
	player.global_position = car.global_position + car.forward * (car.half_length() + 0.2)
	player.velocity = -car.forward * 11.0
	car.hit_cool = 0.0
	traffic._physics_process(1.0 / 60.0)
	check(player.launched == launched + 1 and g.hp == g.max_hp - 15.0, "a fast hit launches and costs 15")
	player.global_position = car.global_position + Vector3.UP * (car.size.y + 0.1)
	car.hit_cool = 0.0
	traffic._physics_process(1.0 / 60.0)
	check(player.launched == launched + 1, "above the roof is safe")
	player.global_position = Vector3.ZERO
	player.velocity = Vector3.ZERO
	var heat: float = g.heat
	for i in 5:
		car.take_hit(14.0, Vector3.RIGHT, "coin")
	check(car.wreck and g.heat >= heat + 0.99, "five hits blow it up (+1 heat)")
	traffic.set_physics_process(true)
	g.heat = 0.0
	g.hp = g.max_hp


func _test_crowd() -> void:
	print("crowd")
	_reset_player(Vector3(0, 0, 0))
	crowd.auto_populate = true
	await wait(5.0)
	var peds: int = crowd.count("civ")
	check(peds >= 20, "%d peds walking the sidewalk loop" % peds)
	var ped: Node3D = crowd.actors[0]
	for a: Node3D in crowd.actors:
		if not a.loiter and (ped.loiter or a.global_position.distance_to(player.global_position) < ped.global_position.distance_to(player.global_position)):
			ped = a
	var at := ped.global_position
	await wait(1.0)
	check(ped.global_position.distance_to(at) > 0.5, "peds walk")
	player.global_position = ped.global_position + Vector3(3, 0, 0)
	player.velocity = Vector3(-9, 0, 0)
	check(await until(func() -> bool: return ped.mode == 1, 0.6), "ped dives away from a fast skater")
	crowd.auto_populate = false
	crowd.clear("")
	# a knot of people standing about, skated straight through the middle at two speeds
	for speed: float in [9.0, 3.5]:
		_reset_player(Vector3(0, 0, 12))
		for i in 6:
			var q := Vector3(cos(i * TAU / 6.0), 0, sin(i * TAU / 6.0)) * 1.1
			var ped2: Node3D = crowd.spawn("ped", q, {"tag": "civ"})
			ped2.loiter = true
			ped2.post = q
		await wait(0.5)
		var closest := 99.0
		var moved := 0
		player.velocity = Vector3(0, 0, -speed)
		while player.global_position.z > -6.0:
			await physics_frame
			player.global_position += player.velocity * Engine.time_scale / Engine.physics_ticks_per_second
			for a: Node3D in crowd.actors:
				closest = minf(closest, Vector2(a.global_position.x - player.global_position.x, a.global_position.z - player.global_position.z).length())
				if player.global_position.z > 2.2 and a.mode == 1:
					moved += 1
		check(closest > 0.55, "nobody is skated through at %.1f m/s (closest %.2f m)" % [speed, closest])
		check(moved > 0, "and they start moving before he arrives")
		crowd.clear("")
	# trouble: the near ones run
	_reset_player(Vector3(20, 0, 0))
	var scared: Node3D = crowd.spawn("ped", Vector3(48, 0, 0), {"tag": "civ"})
	await wait(0.2)
	U.clock += 2.0
	crowd.panic(Vector3(46, 0, 3), 14.0)
	var before := scared.global_position.distance_to(Vector3(46, 0, 3))
	await wait(3.0)
	check(scared.global_position.distance_to(Vector3(46, 0, 3)) > before + 6.0, "gunfire sends them running")
	crowd.clear("")
	player.velocity = Vector3.ZERO


func _test_wave1() -> void:
	print("cook wave 1")
	crowd.clear("")
	var tricks: Array = player.get_node("Tricks").log_
	var has := func(name_: String) -> bool: return tricks.any(func(e: Array) -> bool: return e[0] == name_)
	_reset_player()
	combat.set("_immune", 0.0)
	var b: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -2.0), {"tag": "w", "variant": ""})
	check(not b.mounted, "brawlers fight on foot")
	g.hp = 1000.0
	g.max_hp = 1000.0
	var strikes := [0]
	var last: float = g.hp
	var t := 0.0
	while t < 6.0 and strikes[0] < 2:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		if g.hp < last:
			strikes[0] += 1
			last = g.hp
	check(strikes[0] >= 2, "a brawler strings a combo (%d hits)" % strikes[0])
	g.max_hp = 100.0
	g.hp = 100.0
	tricks.clear()
	player.attacking_t = 0.5
	check(await until(func() -> bool: return has.call("Parry"), 5.0), "swinging into a blow parries it")
	player.attacking_t = 0.0
	crowd.clear("")
	_reset_player()
	var r: Node3D = crowd.spawn("thug", Vector3(6, 0.1, -6), {"tag": "w", "variant": "rider"})
	check(r.mounted and r._board != null, "only the rider rides")
	crowd.clear("")
	var brute: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -8.0), {"tag": "w", "variant": "brute"})
	g.max_hp = 1000.0
	g.hp = 1000.0
	var seen := {}
	t = 0.0
	while t < 8.0 and not seen.has(10):
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		seen[brute.mode] = true
	check(seen.has(9) and seen.has(10), "the brute charges and ground-pounds")
	crowd.clear("")
	g.max_hp = 100.0
	g.hp = 100.0
	# Rampage: three takedowns in the air stack, touching down resets
	_reset_player()
	tricks.clear()
	player.state = 1
	combat.chain = 0
	for i in 3:
		var v: Node3D = crowd.spawn("thug", Vector3(i * 9.0, 0.1, -20), {"tag": "w", "variant": ""})
		v.take_hit(100.0, Vector3.FORWARD * 6, "coin")
		await wait(0.2)
	check(has.call("Rampage x2") and has.call("Rampage x3"), "air takedowns chain into a Rampage")
	player.state = 0
	await wait(0.5)
	var v2: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -30), {"tag": "w", "variant": ""})
	v2.take_hit(100.0, Vector3.FORWARD * 6, "coin")
	check(combat.chain == 1, "touching down ends it")
	var loose := root.get_children().filter(func(n: Node) -> bool: return n.get_script() != null and str(n.get_script().resource_path).ends_with("debris.gd"))
	check(not loose.is_empty(), "weapons fly off (%d loose)" % loose.size())
	crowd.clear("")


func _test_round2() -> void:
	await _test_wave1()
	print("round 2 and 3")
	crowd.clear("")
	_reset_player()
	crowd.auto_variants = true
	var crew: Array = crowd.spawn_wave("thug", 5, Vector3(0, 0, -14), 5.0, "ride")
	for a: Node3D in crew:
		a.alert(false)
	var t := 0.0
	var close := 0.0
	var samples := 0
	while t < 6.0:
		await physics_frame
		var dt := Engine.time_scale / Engine.physics_ticks_per_second
		t += dt
		player.velocity = Vector3(0, 0, -9)
		player.global_position += player.velocity * dt
		g.hp = g.max_hp
		if t > 3.0:
			samples += 1
			close += crew.filter(func(a: Node3D) -> bool: return a.global_position.distance_to(player.global_position) < 8.0).size()
	for a: Node3D in crew:
		print("       %-6s slot %d ends %.1f m away, mode %d" % [a.model, a.slot, a.global_position.distance_to(player.global_position), a.mode])
	check(close / samples >= 3.0, "a crew rides with a moving skater (%.1f of 5 within 8 m)" % (close / samples))
	crowd.auto_variants = false
	crowd.clear("")
	await wait(0.3)
	# only an off-screen wind-up earns an arrow, two at most
	_reset_player()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(0, 2, 4)
	g.camera = cam
	var hidden: Array = []
	for i in 3:
		hidden.append(crowd.spawn("thug", Vector3(i * 0.7 - 0.7, 0.1, 9), {"gunner": true}))
	await wait(0.2)
	check(combat.threats.is_empty(), "no arrow for an attacker who is not winding up")
	for a: Node3D in hidden:
		a.mode = 3
		a.mode_t = 0.1
	combat._list_threats()
	check(combat.threats.size() == 2, "two arrows at most, off screen only (%d)" % combat.threats.size())
	cam.free()
	g.camera = null
	crowd.clear("")
	# fairness: a melee hit at speed staggers, slow or from a brute it bails, then 1.5 s of grace
	_reset_player()
	combat.set("_immune", 0.0)
	player.velocity = Vector3(9, 0, 0)
	combat.hurt(8.0, Vector3.ZERO, "melee")
	check(is_equal_approx(g.max_hp - g.hp, 8.0), "a hit at speed costs 8 and does not bail")
	g.hp = g.max_hp
	player.velocity = Vector3.ZERO
	combat.hurt(8.0, Vector3.ZERO, "melee")
	check(is_equal_approx(g.max_hp - g.hp, 10.0), "a hit while slow bails him")
	g.hp = g.max_hp
	player.state = 6
	await wait(0.2)
	check(not combat.hurt(8.0, Vector3.ZERO, "melee") and combat.is_down(), "nothing lands while he is down")
	var near: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -2.0), {"gunner": false})
	near.alert(false)
	await wait(1.5)
	check(near.global_position.distance_to(player.global_position) > 3.5, "attackers back off (%.1f m)" % near.global_position.distance_to(player.global_position))
	player.state = 0
	await wait(0.2)
	check(not combat.can_hurt(), "immune just after getting up")
	await wait(1.6)
	check(combat.can_hurt(), "and fair game again 1.5 s later")
	crowd.clear("")
	g.hp = g.max_hp
	# varied falls and no twins in a knot
	for i in 12:
		crowd.spawn("ped2", Vector3(randf_range(-3, 3), 0.1, randf_range(-20, -15)), {"tag": "civ"})
	crowd._break_up_twins()
	crowd._break_up_twins()
	var worst := 0
	var peds: Array = crowd.actors.filter(func(a: Node3D) -> bool: return a.kind == "ped2")
	for a: Node3D in peds:
		worst = maxi(worst, crowd._twins(a, a.look_id, peds))
	check(worst <= 1, "never more than 2 of a look together (%d other twins at most)" % worst)
	crowd.clear("")


func _test_flow() -> void:
	print("wave 2: rhythm, openings, walls, finisher")
	crowd.clear("")
	_reset_player()
	combat.set("_immune", 0.0)
	var tricks: Array = player.get_node("Tricks").log_
	var has := func(name_: String) -> bool: return tricks.any(func(e: Array) -> bool: return e[0] == name_)
	# spawning by body name still counts as a thug everywhere
	for body: String in ["brawler", "gunner", "brute", "rider"]:
		var a: Node3D = crowd.spawn(body, Vector3(0, 0.1, -40), {"tag": "names"})
		check(a.kind == "thug" and a.model == body, "%s is a thug to missions and heat" % body)
	crowd.clear("")
	# a crew takes turns
	g.max_hp = 100000.0
	g.hp = 100000.0
	crowd.auto_variants = false
	var crew: Array = crowd.spawn_wave("thug", 5, Vector3(0, 0, -3), 4.0, "turns")
	for a: Node3D in crew:
		a.alert(false)
	var most := 0
	var took := {}
	var ring := 0.0
	var n := 0
	var t := 0.0
	while t < 14.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		var busy := 0
		for a: Node3D in crew:
			if a.mode == 3:
				busy += 1
				took[a.slot] = true
		most = maxi(most, busy)
		if t > 3.0:
			n += 1
			ring += crew.filter(func(a: Node3D) -> bool: return a.global_position.distance_to(player.global_position) < 6.0).size()
	check(most <= 2, "never more than two winding up at once (%d)" % most)
	check(took.size() >= 4, "the crew takes turns (%d of 5 attacked in 14 s)" % took.size())
	check(ring / n >= 4.0, "and holds a ring round him (%.1f of 5 within 6 m)" % (ring / n))
	crowd.clear("")
	g.max_hp = 100.0
	g.hp = 100.0
	# an opening makes the next bash a counter whatever its speed
	_reset_player()
	tricks.clear()
	var open: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -2.0), {"tag": "o", "variant": "brute"})
	await wait(0.05)
	open.rotation.y = PI
	open._whiff()
	player.attacked.emit()
	check(not open.alive and has.call("Counter"), "a beaten brute drops his guard: Counter")
	await wait(0.3)
	# the swing steers and reaches
	_reset_player()
	var off: Node3D = crowd.spawn("thug", Vector3(1.6, 0.1, -4.0), {"tag": "o"})
	await wait(0.05)
	player.velocity = Vector3(0, 0, -10)
	player.attacked.emit()
	var hit_him := false
	t = 0.0
	while t < 0.4 and not hit_him:
		await physics_frame
		var dt := Engine.time_scale / Engine.physics_ticks_per_second
		t += dt
		player.global_position += player.velocity * dt
		hit_him = not is_instance_valid(off) or off.hp < 40.0
	check(hit_him, "a bash at speed steers onto a man 4 m off")
	crowd.clear("")
	# into a wall
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 4, 1)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = Vector3(0, 2, -5)
	_reset_player()
	tricks.clear()
	var v: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -3.6), {"tag": "o"})
	await wait(0.05)
	v.take_hit(10.0, Vector3(0, 0, -11), "bash")
	await wait(0.4)
	check(has.call("Wall Splat") and v.hp <= 18.5, "knocked into a wall hurts again (hp %.0f)" % v.hp)
	wall.free()
	crowd.clear("")
	# a dead man falls once: the clip turns him, the body does not spin
	var d: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -6), {"tag": "o"})
	await wait(0.05)
	d.take_hit(100.0, Vector3(4, 5, -9), "bash")
	var worst := 0.0
	t = 0.0
	while t < 1.2:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		worst = maxf(worst, d.vis.basis.y.normalized().angle_to(Vector3.UP))
	check(worst < 0.4, "a body falls once, no spin on top of the clip (%.0f degrees)" % rad_to_deg(worst))
	crowd.clear("")
	# last of a crew
	await wait(8.5)
	_reset_player()
	tricks.clear()
	for i in 3:
		var last: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -3), {"tag": "f"})
		await wait(0.1)
		last.take_hit(100.0, Vector3(0, 3, -9), "bash")
	check(has.call("Lights Out"), "the last of a crew gets the finisher")
	crowd.clear("")
	# three kinds of strike, and the heavy opens a shield
	_reset_player()
	await wait(1.5)
	tricks.clear()
	var wall_man: Node3D = crowd.spawn("brute", Vector3(0, 0.1, -2.0), {"tag": "s"})
	var kinds: Array = []
	for i in 3:
		wall_man.rotation.y = PI
		wall_man.global_position = Vector3(0, 0.1, -2.0)
		wall_man.velocity = Vector3.ZERO
		player.velocity = Vector3.ZERO
		await wait(0.05)
		player.attacked.emit()
		kinds.append(combat.strike)
		await wait(0.25)
	check(kinds == ["light", "light", "heavy"], "every third swing is heavy %s" % [kinds])
	check(has.call("Guard Break") and wall_man.open_t > 0.0, "a heavy breaks the guard")
	player.state = 1
	player.attacked.emit()
	check(combat.strike == "air", "off the ground it is an air strike")
	player.state = 0
	crowd.clear("")
	# limbs keep their length while a body flies
	var body: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -6), {"tag": "s"})
	await wait(0.3)
	var leg := func() -> float: return body.vis.bone_position("thigh.R").distance_to(body.vis.bone_position("shin.R")) + body.vis.bone_position("shin.R").distance_to(body.vis.bone_position("foot.R"))
	var full: float = leg.call()
	body.take_hit(100.0, Vector3(6, 4, -10), "bash")
	var stretch := 0.0
	t = 0.0
	while t < 1.5:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		stretch = maxf(stretch, absf(leg.call() / full - 1.0))
	check(stretch < 0.03 and full > 0.5, "legs never stretch in a fall (%.1f%% of %.2f m)" % [stretch * 100.0, full])
	crowd.clear("")


func _test_stock() -> void:
	print("loading and arrivals")
	crowd.clear("")
	await load("res://ai/crowd.gd").warm_up(root)
	check(crowd.count() == 0, "warm_up leaves nobody behind")
	var gang: Array = crowd.spawn_wave("thug", 4, Vector3(0, 0, -30), 4.0, "stock")
	check(U.made_live == 0 and gang.size() == 4, "a wave takes finished bodies (%d built on the spot)" % U.made_live)
	crowd.clear("")
	for i in 5:
		crowd.arrive("thug", Vector3(i * 2.0, 0.1, -30), {"tag": "soon"})
	var most := 0
	var before := 0
	for i in 12:
		await process_frame
		most = maxi(most, crowd.count("soon") - before)
		before = crowd.count("soon")
	check(most == 1 and before == 5, "arrivals come one per frame (%d at most, %d in all)" % [most, before])
	crowd.arrive("thug", Vector3(0, 0.1, -30), {"tag": "soon"})
	crowd.clear("soon")
	await wait(0.1)
	check(crowd.count("soon") == 0, "clearing a tag cancels its arrivals")
	var stray: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -30), {"tag": "stray"})
	stray.free()
	check(crowd.count("stray") == 0, "an actor freed by somebody else leaves the list")
	U.clear_shelf()
	# the slammed page wants a name
	_reset_player()
	for body: Array in [["brute", "a Razorback brute"], ["gunner", "a Razorback gunner"], ["rider", "a Razorback rider"], ["enforcer", "Nova Security"]]:
		combat.set("_immune", 0.0)
		g.hp = g.max_hp
		g.set("last_hit_by", "")
		player.global_position = Vector3.ZERO
		var foe: Node3D = crowd.spawn(body[0], Vector3(0, 0.1, -5), {"tag": "who"})
		foe.alert(false)
		await until(func() -> bool: return g.hp < g.max_hp, 9.0)
		check(g.last_hit_by == body[1], "hit by %s (%s)" % [body[1], g.last_hit_by])
		crowd.clear("")
		await wait(1.8) # let the last bullets land


## One mixed crew of six, beaten in a single combo by a skater who only swings. Returns the live Tricks.
func _beat_a_crew() -> Node:
	crowd.clear("")
	await wait(9.0) # the finisher has a rest between uses
	_reset_player()
	g.special = 0.0
	crowd.auto_variants = true
	var book: Node = player.get_node("Tricks")
	var crew: Array = crowd.spawn_wave("thug", 6, Vector3(0, 0, -15), 12.0, "purse")
	for foe: Node3D in crew:
		var tries := 0
		while is_instance_valid(foe) and foe.alive and tries < 12:
			tries += 1
			combat.set("_immune", 1.0)
			player.global_position = foe.global_position + Vector3(0, 0, 1.8)
			player.velocity = Vector3(0, 0, -10)
			player.attacked.emit()
			for i in 24:
				await physics_frame
				book.tick(Engine.time_scale / Engine.physics_ticks_per_second, false)
	check(crew.all(func(a: Variant) -> bool: return not is_instance_valid(a) or not a.alive), "all six go down")
	return book


func _test_economy() -> void:
	print("what a fight pays")
	var stub: Node = player.get_node("Tricks")
	player.remove_child(stub)
	var book: Node = load("res://player/tricks.gd").new()
	book.name = "Tricks"
	player.add_child(book)
	var banked: Array = []
	g.combo_banked.connect(func(total: int, _line: String) -> void: banked.append(total))
	await _beat_a_crew()
	print("       %s = %d x %d" % [book.line(), book.base_points(), book.multiplier()])
	check(banked.is_empty() and book.active(), "the whole fight is one combo")
	var purse: int = book.total()
	var cash: int = g.money
	book.bank()
	check(purse >= 8000 and purse <= 15000, "a yard crew with no skating banks 8,000 to 15,000 (%d)" % purse)
	check(g.money - cash == purse / 100, "a dollar per hundred points ($%d)" % (g.money - cash))
	# the same fight in the middle of a proper line
	book.spin(360, book.add("Kickflip", 300))
	book.accrue(300.0, book.add("50-50", 220))
	book.add("Manual", 120)
	await _beat_a_crew()
	book.add("Heelflip", 300)
	book.accrue(300.0, book.add("Boardslide", 260))
	var mixed: int = book.total()
	print("       %d x %d" % [book.base_points(), book.multiplier()])
	book.bank()
	check(mixed > purse * 2 and mixed <= 60000, "mixed with real lines it is worth far more, up to 60,000 (%d)" % mixed)
	# the caps
	for i in 9:
		book.strike(["Takedown", "Bash", "Counter"][i % 3], 100, "light")
	check(book.multiplier() == 2, "one strike type multiplies twice, whatever it is called (x%d)" % book.multiplier())
	for i in 9:
		book.knockout()
	check(book.multiplier() == 6, "knockouts add four at most (x%d)" % book.multiplier())
	book.strike("Lights Out", 400)
	check(book.multiplier() == 6, "flourishes pay points, not multiplier")
	book.lose()
	book.add("Kickflip", 100)
	check(book.multiplier() == 1, "and it all starts over with the next combo")
	book.lose()
	# three men are enough for the 5,000 jobs, one is not
	for i in 3:
		book.knockout()
		book.strike("Takedown" if i < 2 else "Haymaker", 180 if i < 2 else 270, "light" if i < 2 else "heavy")
	book.strike("Lights Out", 550)
	check(book.total() >= 5000 and book.total() < 8000, "beating three with a finisher meets a 5,000 goal (%d)" % book.total())
	book.lose()
	player.remove_child(book)
	book.free()
	player.add_child(stub)
	crowd.clear("")
