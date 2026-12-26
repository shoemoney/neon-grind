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


## The button, and the moment the arm gets there (Combat.CONTACT).
func bash() -> void:
	player.attacked.emit()
	while combat._wait > 0.0:
		await physics_frame
	await physics_frame
	await physics_frame


func _reset_player(at: Vector3 = Vector3(0, 0, 0)) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.state = 0
	player.heading = Vector3.FORWARD
	g.hp = g.max_hp


func _run() -> void:
	await process_frame
	seed(20891)
	if root.has_node("Sfx") and "fixed_step" in root.get_node("Sfx"):
		root.get_node("Sfx").set("fixed_step", 1.0 / 120.0) # voices run by the frame, not by the wall clock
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
	await _test_weight()
	await _test_readable()
	await _test_settling()
	await _test_pressure()
	await _test_places()
	await _test_falling()
	await _test_bodies()
	await _test_no_orphans()

	print("test_ai: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)


## What strikes has to touch what it strikes, in the frame that counts: his fist on them, their iron and fists on him.
func _test_contact() -> void:
	crowd.clear("")
	_reset_player()
	combat.police_enabled = false
	var hero: Node3D = U.humanoid("hero")
	player.add_child(hero)
	await wait(0.2)
	var recoil: GDScript = load("res://ai/recoil.gd")
	var arm: Node = recoil.on(hero)
	var gaps := {}
	var fist := func(sk: Skeleton3D, side: String) -> Vector3:
		var e: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("forearm." + side)).origin
		var h: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand." + side)).origin
		return h + (h - e).normalized() * 0.085
	# drawn, after every layer
	var drawn := {}
	var chests := {}
	var chest := func(sk: Skeleton3D) -> Vector3: return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("chest"))).origin * Vector3(1, 0, 1)
	hero.skeleton.skeleton_updated.connect(func() -> void: drawn["fist"] = fist.call(hero.skeleton, "L"))
	# the jab on six men: how one of them happens to stand decides it, and one lucky draw hid a fist 16 cm short
	for run: String in ["light", "light3", "light6", "light11", "light12", "light14", "heavy", "air", "beside", "far"]:
		var how := run.rstrip("0123456789")
		if run.length() > how.length():
			seed(int(run.substr(how.length())) * 977)
		_reset_player()
		combat._swing_ms = -10000
		combat._chain_n = 0
		player.state = 1 if how == "air" else 0
		if how == "air":
			player.global_position.y = 0.6
		var man: Node3D = crowd.spawn("thug", {"beside": Vector3(0.9, 0.05, -1.1), "far": Vector3(0.1, 0.05, -2.0)}.get(how, Vector3(0.1, 0.05, -1.5)), {"tag": "c", "hp": 500.0})
		man.cool = 30.0
		var side := man.vis.skeleton as Skeleton3D
		recoil.on(man.vis)
		chests[run] = 9.0
		var pressed := [false]
		side.skeleton_updated.connect(func() -> void:
			if pressed[0]:
				chests[run] = minf(chests[run], (chest.call(side) as Vector3).distance_to(chest.call(hero.skeleton))))
		side.skeleton_updated.connect(func() -> void: drawn["skin"] = man.mark(combat.hitting, U.skin(hero, "upper_arm.L", 0.0, 0.0, Vector3.ZERO))) # as drawn too: he has given way already
		man.alert(false)
		await wait(0.7)
		U.place(man, {"beside": Vector3(0.9, 0.05, -1.1), "far": Vector3(0.1, 0.05, -2.0)}.get(how, Vector3(0.1, 0.05, -1.5)))
		if how == "heavy":
			combat._chain_n = 2
			combat._swing_ms = U.now_ms()
		var hp: float = man.hp
		pressed[0] = true
		player.attacked.emit()
		var t := 0.0
		while man.hp == hp and t < 0.4:
			await physics_frame
			player.global_position += player.velocity * Engine.time_scale / Engine.physics_ticks_per_second # he rolls as fast as he says
			t += Engine.time_scale / Engine.physics_ticks_per_second
		var give: float = recoil.on(man.vis).give()
		var was := Engine.time_scale
		Engine.time_scale = 0.04 # the world holds its breath (Juice, switched off here): this is what everybody sees
		for i in 3:
			await process_frame
		var skin: Vector3 = drawn.skin
		gaps[run] = snappedf((drawn.fist as Vector3).distance_to(skin), 0.001)
		Engine.time_scale = was
		check(man.hp < hp and give > 0.5, "%s: he gives in the tick it lands (%.2f)" % [run, give])
		player.state = 0
		await wait(0.35)
		crowd.clear("")
		await wait(0.05)
	seed(20891) # what follows rolls its dice from a known place
	print("      chest to chest from the wind-up to the end of the reaction, metres: %s" % chests)
	check(chests.values().min() > 0.7, "and never stands in him: %.2f m between their chests at least" % chests.values().min())
	print("      his fist off their skin, metres: %s" % gaps)
	check(gaps.values().max() < 0.06, "his fist touches whoever he hits: %.1f cm off at worst" % (gaps.values().max() * 100.0))
	# the other way round
	var theirs := {}
	for who: String in ["pipe", "bare"]:
		for blow: String in {"pipe": ["bat_right", "bat_over", "bat_left", "bat_low"], "bare": ["jab", "cross", "hook", "uppercut"]}[who]:
			_reset_player()
			combat.set("_immune", 0.0)
			combat.set("_was_down", false)
			var man: Node3D = crowd.spawn("thug" if who == "pipe" else "enforcer", Vector3(0.2, 0.05, -1.5), {"tag": "c"})
			man.cool = 30.0
			man.gunner = false
			await wait(0.1)
			man.alert(false)
			await wait(0.7)
			U.place(man, Vector3(0.2, 0.05, -1.5))
			man._start_combo()
			man._swing_name = blow
			man._lead = float(load("res://player/moves.gd").blow(blow).at) / 0.95
			man.hits_left = 1
			var hits: int = player.hits
			var t := 0.0
			while player.hits == hits and t < 1.2:
				await physics_frame
				player.velocity = Vector3.ZERO
				t += Engine.time_scale / Engine.physics_ticks_per_second
			await process_frame
			await process_frame
			theirs[blow] = snappedf(recoil.on(man.vis).gap, 0.001) if player.hits > hits else 9.0
			crowd.clear("")
			await wait(0.2)
	print("      their iron and fists off his ribs, metres: %s" % theirs)
	check(theirs.values().max() < 0.06, "and theirs him: %.1f cm off at worst" % (theirs.values().max() * 100.0))
	# two hands on the pipe while he waits
	var guard_: Node3D = crowd.spawn("thug", Vector3(0.5, 0.05, -4.0), {"tag": "c"})
	guard_.cool = 30.0
	guard_.alert(false)
	var off := [0.0, 0]
	var sk: Skeleton3D = guard_.vis.skeleton
	sk.skeleton_updated.connect(func() -> void:
		if guard_.mode == 2 and recoil.on(guard_.vis)._both_w >= 1.0:
			var rod: Transform3D = guard_._weapon.global_transform
			var way := -rod.basis.y.normalized()
			var l: Vector3 = fist.call(sk, "L")
			var r: Vector3 = fist.call(sk, "R")
			if (l - r - way * (l - r).dot(way)).length() > 0.1 and off[1] % 10 == 0:
				print("      dbg ", load("res://player/moves.gd").playing(guard_.vis), " act ", guard_.vis.current_action(), " bit ", guard_.bit, " lr ", l - r, " way ", way, " mine ", sk.global_basis.orthonormalized() * recoil.on(guard_.vis)._rod_way(sk.find_bone("hand.R")), " arm ", l.distance_to(sk.global_transform * sk.get_bone_global_pose(sk.find_bone("upper_arm.L")).origin))
			off[0] = maxf(off[0], (l - r - way * (l - r).dot(way)).length())
			off[1] += 1)
	await wait(5.0)
	# how much of the time he simply stands on guard is up to the dice (bits, gestures): look until there is enough to judge
	for i in 30:
		if off[1] > 150:
			break
		await wait(0.5)
	check(off[1] > 30 and off[0] < 0.08, "both his hands stay on the pipe (%.1f cm off at worst, %d frames)" % [off[0] * 100.0, off[1]])
	crowd.clear("")
	hero.queue_free()
	await wait(0.1)


## A crew that waits is a crew that does something, and the one whose turn it is cannot be mistaken.
func _test_waiting() -> void:
	crowd.clear("")
	_reset_player()
	combat.police_enabled = false
	crowd.bits = {}
	var gang: Array = []
	for i in 5:
		var man: Node3D = crowd.spawn("thug", Vector3(-4.0 + i * 2.0, 0.1, -5.0), {"tag": "wait", "variant": "gunner" if i == 4 else "", "hp": 500.0})
		man.alert(false)
		gang.append(man)
	await wait(1.2)
	var t := 0.0
	var alive_t := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var shown := 0.0
	var unlit := 0
	var dark := 0.0
	var unsigned := 0
	var floor_most := 0
	var early := 9.0
	var since := {}
	while t < 14.0:
		await physics_frame
		var dt := Engine.time_scale / Engine.physics_ticks_per_second
		t += dt
		g.hp = 100.0
		_reset_player()
		var busy := 0
		var turn := false
		for m: Node3D in gang:
			if m.winding() or m.engage_t >= 0.0 or m.bit in ["feint", "shove", "throw"]:
				busy += 1
			if m.winding() or m.engage_t >= 0.0:
				turn = true
				m._light()
				unlit += 0 if m._lit or m._hull_hit > 0.0 or m._hulls_off or m._fade > 0.0 else 1
			if m.winding():
				since[m] = since.get(m, 0.0) + dt
			elif since.has(m):
				since.erase(m)
			dark = maxf(dark, m._dim)
			if m.winding() and m.mode != 6 and m._fade < 0.5:
				unsigned += 0 if m._sign and m._sign.visible else 1
		floor_most = maxi(floor_most, U.warnings())
		for n in mini(busy, 6) + 1:
			alive_t[n] += dt
		shown += dt if turn else 0.0
	print("      threats alive: 1+ %.0f%%, 2+ %.0f%%, 3+ %.0f%%; bits %s" % [alive_t[1] / t * 100.0, alive_t[2] / t * 100.0, alive_t[3] / t * 100.0, crowd.bits])
	check(alive_t[2] / t > 0.35, "two at once for a good part of the fight (%.0f%%)" % (alive_t[2] / t * 100.0))
	check(alive_t[4] / t < 0.25, "and hardly ever four (%.0f%%)" % (alive_t[4] / t * 100.0))
	check(crowd.bits.size() >= 4, "those who wait feint, shove, throw and move about: %s" % crowd.bits)
	check(unlit == 0, "whoever's turn it is wears the line (%d frames without)" % unlit)
	check(alive_t[1] / t > 0.85, "hardly a moment without a threat (%.0f%%)" % (alive_t[1] / t * 100.0))
	check(unsigned < 6, "and has the sign over his head (%d frames without)" % unsigned)
	check(floor_most <= 2, "never more than two things painted on the floor (%d)" % floor_most)
	check(dark > 0.9, "and the others stand a step darker")
	crowd.clear("")
	# the first fight: one at a time, and nobody plays about
	crowd.bits = {}
	for i in 3:
		var man: Node3D = crowd.spawn("thug", Vector3(-2.0 + i * 2.0, 0.1, -5.0), {"tag": "wait", "rookie": true})
		man.alert(false)
	var most := 0
	t = 0.0
	while t < 8.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		g.hp = 100.0
		_reset_player()
		most = maxi(most, crowd.actors.filter(func(m: Node3D) -> bool: return m.winding() or m.engage_t >= 0.0).size())
	check(most == 1 and crowd.bits.is_empty(), "in the first fight they come one at a time (%d, %s)" % [most, crowd.bits])
	crowd.clear("")
	# a bottle comes down where its ring is, and only hurts whoever stands there
	for away: float in [0.0, 1.6]:
		_reset_player()
		g.hp = 100.0
		var b: Node3D = load("res://ai/bottle.gd").throw(crowd, Vector3(0, 1.6, -7), Vector3(away, 0, 0), "test")
		combat.set("_immune", 0.0)
		await wait(1.0)
		check(not is_instance_valid(b) and (g.hp < 100.0) == (away == 0.0), "a bottle %.1f m away: %.0f health left" % [away, g.hp])
	_reset_player()


## Beaten men go down in more than one way, and those who only lost their feet get up in more than one, out of step.
func _test_downs() -> void:
	crowd.clear("")
	_reset_player()
	var ways := {}
	var falls := {}
	for i in 12:
		var man: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -1.6), {"tag": "d"})
		await wait(0.03)
		man.rotation.y = PI # facing whoever hits him
		man.take_hit(100.0, Vector3(0, 3.5, -8), "bash")
		ways[man._blow] = true
		await wait(0.12)
		falls[man._fall] = true
		crowd.clear("")
		if is_instance_valid(man):
			man.queue_free()
	check(ways.size() >= 3, "three ways to go down: %s" % ", ".join(PackedStringArray(ways.keys())))
	check(falls.size() >= 3, "and at least three captured falls (%d)" % falls.size())
	combat.set("strike", "heavy")
	var men: Array = []
	for i in 4:
		var man: Node3D = crowd.spawn("thug", Vector3(-6.0 + i * 4.0, 0.1, -9.0), {"tag": "d", "hp": 500.0})
		man.cool = 60.0
		men.append(man)
	await wait(0.1)
	seed(2089) # how each of them rises is rolled here, and hung before on everything the run had rolled until now
	for man: Node3D in men:
		man.take_hit(50.0, Vector3(0, 4, -8), "bash")
	check(men.all(func(m: Node3D) -> bool: return m.mode == 11), "a heavy blow puts whoever survives it on the floor")
	await wait(0.6)
	check(men.all(func(m: Node3D) -> bool: return m.vis.bone_position("head").y < 0.7), "there they lie")
	var done := {}
	var rises := {}
	var t := 0.0
	while t < 5.0 and done.size() < men.size():
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		for m: Node3D in men:
			rises[m._rise] = true
			if m.mode != 11 and not done.has(m):
				done[m] = t
	check(done.size() == 4, "all of them get up again (%d in %.1f s)" % [done.size(), t])
	var at := done.values()
	at.sort()
	check(at.size() > 1 and at[-1] - at[0] > 0.25, "not in step: %.2f s between the first and the last" % (at[-1] - at[0] if at.size() > 1 else 0.0))
	check(rises.size() >= 2, "and not in the same way (%d)" % rises.size())
	await wait(0.4)
	check(men.all(func(m: Node3D) -> bool: return m.vis.bone_position("head").y > 1.2), "on their feet")
	crowd.clear("")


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
	await bash()
	check(not t.alive, "bash above 9 m/s one-shots a thug")
	check(g.money > money, "coins burst out ($%d)" % (g.money - money))
	check(player.get_node("Tricks").log_.back()[0] == "Drive-by", "grinding bash scores a Drive-by")
	await wait(2.0)
	_reset_player()
	var slow: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -2.0), {"tag": "t"})
	await wait(0.05)
	await bash()
	check(slow.alive and slow.hp < 40.0, "standing bash only hurts (hp %.0f)" % slow.hp)
	crowd.clear("")
	# speed is the weapon: a cruise drops a brawler, a brute takes two
	var blow := {}
	for v: float in [0.0, 5.0, 9.5, 20.0]:
		_reset_player()
		combat.set("_swing_ms", -100000)
		combat.set("_swing_left", 0.0) # a swing lives 0.3 s: the last one must not land on this man too
		var dummy: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -1.8), {"tag": "t", "hp": 500.0})
		await wait(0.05)
		player.velocity = Vector3(0, 0, -v)
		await bash()
		blow[v] = 500.0 - dummy.hp
		crowd.clear("")
	check(blow[0.0] < 25.0 and blow[5.0] > 35.0 and blow[9.5] > 50.0 and blow[9.5] < 65.0 and is_equal_approx(blow[20.0], 75.0), "a bash grows with speed and stops at 75 %s" % [blow])
	_reset_player()
	var behind: Node3D = crowd.spawn("thug", Vector3(0, 0.1, 2.2), {"tag": "t"})
	await wait(0.05)
	await bash()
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
	await bash()
	g.toast.disconnect(hear)
	check(cues.any(func(c: String) -> bool: return c.begins_with("BLOCKED") and c == c.to_upper()), "the block cue is in capitals and starts with BLOCKED %s" % [cues])
	check(brute.alive and brute.hp == 80.0, "brute's shield stops a frontal bash")
	player.state = 1
	player.velocity = Vector3(0, 0, -11)
	brute.rotation.y = PI
	await bash()
	check(brute.hp < 80.0, "an air bash gets over the shield")
	combat.set("_swing_ms", -10000)
	brute.rotation.y = PI
	brute.global_position = Vector3(0, 0.1, -2.0)
	await bash()
	check(not brute.alive, "and the second one drops him")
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
	combat.police_update(0.01)
	var before: float = g.heat
	combat.police_update(5.0)
	check(is_equal_approx(g.heat, before) and not U.nova_lost, "nobody has seen him yet: the stars wait for the first of them")
	combat.set("_met", true)
	combat.unseen_t = 0.0
	combat.police_update(2.0)
	check(is_equal_approx(g.heat, before) and U.nova_lost, "2 s out of sight they have lost him, the stars still stand")
	player.global_position = Vector3(30, 0, 0)
	check(U.quarry().distance_to(player.global_position) > 20.0, "and they look where he was, not where he is")
	combat.police_update(3.0)
	check(g.heat < before - 0.7, "after 3 s the stars go fast (%.2f -> %.2f)" % [before, g.heat])
	crowd.clear("")
	# the rules of cover, on the real functions: a man on foot, a drone and a wall
	_reset_player(Vector3(0, 0, 60))
	check(combat._spots(Vector3(0, 1.1, 40), 30.0, player.global_position, false), "a guard sees him across 20 m of street")
	check(not combat._spots(Vector3(0, 1.1, 40), 12.0, player.global_position, false), "but not when he is in cover: 12 m")
	check(not combat._spots(Vector3(0, 6.6, 55), 30.0, player.global_position, false), "nor from another storey")
	check(combat._spots(Vector3(0, 6.6, 55), 26.0, player.global_position, true), "a drone does see down")
	var screen := StaticBody3D.new()
	var slab := CollisionShape3D.new()
	slab.shape = BoxShape3D.new()
	(slab.shape as BoxShape3D).size = Vector3(8, 6, 0.5)
	screen.add_child(slab)
	root.add_child(screen)
	screen.global_position = Vector3(0, 3, 50)
	await physics_frame
	await physics_frame
	check(not combat._spots(Vector3(0, 1.1, 40), 30.0, player.global_position, false) and not combat._spots(Vector3(0, 6.0, 40), 26.0, player.global_position, true), "nobody sees through a wall")
	screen.free()
	player.global_position = Vector3(0, -5, 60)
	check(combat.in_cover(), "down in The Cut he is in cover")
	g.heat = 0.0
	combat.police_update(0.01)
	g.add_heat(2.2)
	combat.unseen_t = 0.0
	combat.police_update(0.01)
	combat.police_update(4.0)
	combat.police_update(1.0)
	check(U.nova_lost and g.heat < 2.2 - 0.2, "into cover before anybody saw him: they have lost him and the stars fall (%.2f)" % g.heat)
	# a ramp up to a roof, 1 in 2: a guard two metres up it stops while he is in cover, and only then
	var ramp := StaticBody3D.new()
	var plank := CollisionShape3D.new()
	plank.shape = BoxShape3D.new()
	(plank.shape as BoxShape3D).size = Vector3(4, 0.2, 14)
	ramp.add_child(plank)
	root.add_child(ramp)
	ramp.global_transform = Transform3D(Basis(Vector3.RIGHT, atan(0.5)), Vector3(40, 2.0, 40))
	var guard: Node3D = crowd.spawn("enforcer", Vector3(40, 2.2, 40), {"tag": "police"})
	await physics_frame
	await physics_frame
	guard.global_position = Vector3(40, U.ground_y(guard, Vector3(40, 3, 40)), 40)
	var stops := func(z: float, hidden: bool) -> bool:
		U.nova_blind = hidden
		guard.set("_move", Vector3(0, 0, z))
		guard.call("_keep_to_street")
		return (guard.get("_move") as Vector3).is_zero_approx()
	check(guard.global_position.y > 1.6 and stops.call(-3.0, true) and not stops.call(3.0, true) and not stops.call(-3.0, false), "a guard does not follow him up to the roofs (at %.1f m)" % guard.global_position.y)
	U.nova_blind = false
	ramp.free()
	crowd.clear("")
	_reset_player()
	check(not combat.in_cover(), "on the street he is not")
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
	# a duel is private: with the heat locked nobody comes, and whoever is there goes
	g.add_heat(3.1)
	for i in 4:
		combat.unseen_t = 0.0
		combat.set("_spawn_t", 0.0)
		combat.police_update(0.01)
	check(crowd.count("police") > 0, "heat 3 brings them")
	g.heat_locked = true
	combat.set("_spawn_t", 0.0)
	combat.police_update(0.01)
	await wait(0.05)
	check(crowd.count("police") == 0 and traffic.cops().is_empty(), "with the heat locked for a duel they clear off")
	g.heat_locked = false
	g.add_heat(-5.0)
	# touching one is a star until there are three; after that it hardly matters
	check(is_equal_approx(combat._assault(), 1.0), "the first ones cost a star each")
	g.heat = 3.0
	check(combat._assault() < 0.5, "shooting the drone off his tail does not")
	g.heat = 0.0
	combat.police_enabled = false
	crowd.clear("")
	g.hp = g.max_hp


## A car looks like it is being driven: wheels that roll and steer, a nose that dives, stop lamps, an indicator, spray.
func _test_car_looks() -> void:
	var car: Node3D = (load("res://ai/car.gd") as GDScript).new()
	car.call("setup", "car_muscle")
	root.add_child(car)
	car.call("set_pose", Vector3(0, 0, 500), Vector3.FORWARD)
	var wheels: MultiMesh = car.get("wheels")
	var body: Node3D = car.get("body")
	car.set("speed", 11.0)
	for i in 90:
		car.call("animate", 1.0 / 60.0)
	var a: Transform3D = car.get("wheel_at")[0]
	car.call("animate", 1.0 / 60.0)
	check(wheels.instance_count == 4 and not a.basis.is_equal_approx((car.get("wheel_at")[0] as Transform3D).basis), "its wheels roll")
	check(car.get("spray").visible and not car.get("braking"), "at speed it throws spray and shows no stop lamps")
	check((car.get("driver") as Node3D).get_child_count() == 3, "somebody sits behind the windscreen and both side windows")
	var dive := 0.0
	var lamps := false
	var back := 0.0
	for i in 200:
		car.set("speed", maxf(0.0, float(car.get("speed")) - 13.0 / 60.0))
		car.call("animate", 1.0 / 60.0)
		lamps = lamps or bool(car.get("braking")) and car.get("_brake").visible
		dive = minf(dive, body.rotation.x)
		back = maxf(back, body.rotation.x)
	check(lamps and car.get("_brake").visible, "braking lights the stop lamps, and they stay lit standing")
	check(dive < -0.03 and back > 0.004 and absf(body.rotation.x) < 0.005, "the nose dives %.1f deg, comes back %.1f past level and settles" % [rad_to_deg(-dive), rad_to_deg(back)])
	check(absf((car.get("wheel_at")[0] as Transform3D).origin.y - 0.365) < 0.03, "and the wheels stay on the road")
	car.set("speed", 8.0)
	car.set("blink", 1)
	var left := false
	var right := false
	for i in 60:
		car.call("set_pose", Vector3(0, 0, 500), Vector3.FORWARD.rotated(Vector3.UP, i * 0.01))
		car.call("animate", 1.0 / 60.0)
		left = left or (car.get("_turn")[0] as Node3D).visible
		right = right or (car.get("_turn")[1] as Node3D).visible
	check(left and not right and float(car.get("steer")) > 0.1, "turning left it indicates left and steers there (%.2f rad)" % car.get("steer"))
	car.free()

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
		player.global_position = Vector3(0, 0, 0)
		for step in 120:
			traffic._physics_process(1.0 / 60.0)
		# one with a clear stretch in front of it: with another car a few metres ahead the only free spot is on its bumper,
		# nearer than anybody can stop from 36 km/h
		var rail: Rail
		var room := 0.0
		for k in traffic.cars.size():
			car = traffic.cars[(trial * 5 + k) % traffic.cars.size()]
			rail = city.lanes[car.lane]
			room = rail.length
			for o: Node3D in traffic.cars:
				if o != car and o.lane == car.lane:
					room = minf(room, fposmod(o.dist - car.dist, rail.length))
			if room >= 13.0:
				break
		car.speed = 10.0
		# in the clear stretch ahead, not on top of the car in front
		player.global_position = rail.sample(car.dist + minf(22.0, room * 0.75))
		for step in 360:
			traffic._physics_process(1.0 / 60.0)
			still = still and player.launched == launched
		shortest = minf(shortest, car.global_position.distance_to(player.global_position) - car.half_length())
		still = still and car.speed < 0.5
	check(still and shortest >= 1.8, "brakes for the player in 16 places, bends included (nearest %.2f m short)" % shortest)
	# the first mission is a lesson: whoever rolls off the kerb across a driver's bow is not run over in it
	var teacher := GDScript.new()
	teacher.source_code = "extends Node\nvar active := \"m1\"\nvar _def := {\"safe\": true}\n"
	teacher.reload()
	var lesson: Node = teacher.new()
	lesson.add_to_group("missions")
	root.add_child(lesson)
	var room_left := INF
	launched = player.launched
	for trial in 8:
		car = traffic.cars[(trial * 7) % traffic.cars.size()]
		player.global_position = Vector3(400, 0, 400)
		for step in 120:
			traffic._physics_process(1.0 / 60.0)
		var from: Vector3 = car.global_position + car.forward * 24.0 + Vector3(-car.forward.z, 0, car.forward.x) * 12.0
		for step in 150: # in from the side at 5 m/s, right across the lane
			player.velocity = Vector3(car.forward.z, 0, -car.forward.x) * 5.0
			player.global_position = from + player.velocity * step / 60.0
			traffic._physics_process(1.0 / 60.0)
			room_left = minf(room_left, car.global_position.distance_to(player.global_position) - car.half_length())
	player.velocity = Vector3.ZERO
	check(player.launched == launched and room_left > 4.0, "in the first lesson no car comes near him (%.1f m)" % room_left)
	lesson.free()
	traffic._physics_process(0.2)
	check(traffic.get("_lesson"), "they still wait for him when it is over")
	for step in 720:
		traffic._physics_process(1.0 / 60.0)
	check(not traffic.get("_lesson"), "and then drive as always")
	# far cars think four times less often, but every frame still moves them by the same amount
	player.global_position = Vector3(400, 0, 400)
	var far_car: Node3D = traffic.cars[3]
	for step in 240:
		traffic._physics_process(1.0 / 120.0)
	# and it cruises: a car pulling away covers more with every step, as it should, and says nothing about evenness
	var was_speed := -1.0
	for half_second in 40:
		if far_car.speed > 5.0 and absf(far_car.speed - was_speed) < 0.1:
			break
		was_speed = far_car.speed
		for step in 60:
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
	# a near one thinks every other tick, and the skater beside it must not see that either
	var near_car: Node3D = traffic.cars[3]
	player.global_position = near_car.global_position + Vector3(0, 12, 0)
	for step in 60:
		traffic._physics_process(1.0 / 120.0)
	before_ = near_car.global_position
	least = INF
	most_ = 0.0
	thoughts = 0
	for step in 120:
		traffic._physics_process(1.0 / 120.0)
		var moved_ := near_car.global_position.distance_to(before_)
		before_ = near_car.global_position
		least = minf(least, moved_)
		most_ = maxf(most_, moved_)
		thoughts += int(near_car.owed == 0.0)
	check(thoughts >= 58 and thoughts <= 62, "a near driver thinks at 60 Hz (%d times in 1 s)" % thoughts)
	check(least > 0.03 and most_ < 0.18 and most_ - least < 0.05, "and rolls smoothly too (%.1f to %.1f cm a step)" % [least * 100.0, most_ * 100.0])
	# a cruiser is always waiting, and cannot be found until it is called
	var ready_: Node3D = traffic._spare
	check(ready_ != null and not ready_.visible and not ready_.is_in_group("vehicles") and not ready_ in traffic.cars, "one cruiser stands by unseen")
	var cop: Node3D = traffic.spawn_cop(Vector3(400, 0, 360), Vector3.FORWARD)
	check(cop == ready_ and cop.visible and cop.is_in_group("vehicles") and traffic.cops().size() == 1, "the first chase takes it")
	traffic.dismiss_cops()
	check(traffic._spare == cop and traffic.cops().is_empty() and not cop.visible, "and an undamaged one goes back to waiting")
	# the cruiser that knocks him out sends the police home while the list of cars is being walked
	var chase: Node3D = traffic.spawn_cop(Vector3(400, 0, 360), Vector3.FORWARD)
	traffic.spawn_cop(Vector3(420, 0, 360), Vector3.FORWARD)
	var before_n: int = traffic.cars.size()
	g.hp = 5.0
	player.global_position = chase.global_position + chase.forward * (chase.half_length() + 0.2)
	player.velocity = -chase.forward * 12.0
	combat.set("_immune", 0.0)
	traffic._physics_process(1.0 / 60.0)
	check(traffic.cars.size() == before_n - 2 and traffic.cops().is_empty(), "run down by a cruiser: they leave after the tick, not in the middle of it (%d of %d)" % [traffic.cars.size(), before_n])
	await wait(0.1)
	launched = player.launched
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
	_test_car_looks()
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
	# two people meet on one pavement line, with the foot of a ramp lying across it
	_reset_player(Vector3(0, 0, 14))
	var plate := StaticBody3D.new()
	var slope := CollisionShape3D.new()
	slope.shape = BoxShape3D.new()
	(slope.shape as BoxShape3D).size = Vector3(4, 0.2, 6)
	plate.add_child(slope)
	root.add_child(plate)
	plate.global_transform = Transform3D(Basis(Vector3.BACK, 0.12), Vector3(5, 0.2, 0))
	var line := Rail.new(PackedVector3Array([Vector3(-12, 0, 0), Vector3(12, 0, 0)]))
	var pair: Array[Node3D] = []
	for i in 2:
		var one: Node3D = crowd.spawn("ped", Vector3(-4 + 8 * i, 0.1, 0), {"tag": "civ"})
		one.set("walk", line)
		one.set("dist", 8.0 + 8.0 * i)
		one.set("walk_dir", 1.0 - 2.0 * i)
		one.set("_habit", 0)
		one.set("pace", 1.5)
		pair.append(one)
	var apart := 99.0
	var sunk := 0.0
	var walked := 0
	for i in 600:
		await physics_frame
		apart = minf(apart, pair[0].global_position.distance_to(pair[1].global_position))
		if i > 90:
			for one in pair:
				if absf(one.global_position.x - 5.0) < 1.6:
					walked += 1
					sunk = maxf(sunk, U.ground_y(one, one.global_position + Vector3.UP * 1.2) - one.global_position.y)
		if pair[0].global_position.x > 9.0:
			break
	check(apart > 0.65 and pair[0].global_position.x > pair[1].global_position.x, "two walkers pass each other, not through each other (closest %.2f m)" % apart)
	check(walked > 20 and sunk < 0.12, "and they walk on the ramp's foot, not in it (%.2f m deep, %d frames)" % [sunk, walked])
	plate.free()
	crowd.clear("")
	# the same way at nearly the same pace: he overtakes briskly and does not walk at her shoulder
	pair.clear()
	for i in 2:
		var one: Node3D = crowd.spawn("ped", Vector3(-10 + i, 0.1, 0), {"tag": "civ"})
		one.set("walk", line)
		one.set("dist", 2.0 + i)
		one.set("walk_dir", 1.0)
		one.set("_habit", 0)
		one.set("pace", 1.5 - 0.05 * i)
		one.set("_pause_in", 1000.0) # this measures one overtake: a stop for a look would have them pass each other again and again
		pair.append(one)
	apart = 99.0
	var beside := 0.0
	for i in 1200:
		await physics_frame
		apart = minf(apart, pair[0].global_position.distance_to(pair[1].global_position))
		if absf(pair[0].global_position.x - pair[1].global_position.x) < 0.7:
			beside += Engine.time_scale / Engine.physics_ticks_per_second
		if pair[0].global_position.x > 9.0:
			break
	check(apart > 0.5 and beside < 2.6, "overtaking is brisk (%.1f s side by side, closest %.2f m)" % [beside, apart])
	crowd.clear("")
	# and past somebody who has stopped for a look: he walks on, he does not crawl by as if it were he who is being passed
	pair.clear()
	for i in 2:
		var one: Node3D = crowd.spawn("ped", Vector3(-10 + 4 * i, 0.1, 0), {"tag": "civ"})
		one.set("walk", line)
		one.set("dist", 2.0 + 4.0 * i)
		one.set("walk_dir", 1.0)
		one.set("_habit", 0)
		one.set("pace", 1.45 + 0.05 * i) # the one who stands is the quicker walker of the two: by pace alone he would be "overtaking"
		one.set("_pause_in", 1000.0)
		pair.append(one)
	pair[1].set("_pause", 20.0)
	beside = 0.0
	for i in 1200:
		await physics_frame
		if absf(pair[0].global_position.x - pair[1].global_position.x) < 0.7:
			beside += Engine.time_scale / Engine.physics_ticks_per_second
		if pair[0].global_position.x > pair[1].global_position.x + 1.0:
			break
	check(beside > 0.0 and beside < 1.0, "and past one who has stopped he walks on (%.1f s beside him)" % beside)
	crowd.clear("")
	# a look about that ends is not a wall in the way: he goes on where he was going
	var looker: Node3D = crowd.spawn("ped", Vector3(-6, 0.1, 0), {"tag": "civ"})
	looker.set("walk", line)
	looker.set("dist", 6.0)
	looker.set("walk_dir", 1.0)
	looker.set("_pause_in", 1000.0)
	await wait(2.0)
	looker.set("_mark_t", 0.0)
	looker.set("_mark", looker.global_position)
	looker.set("_pause", 1.9)
	await wait(4.0)
	check(looker.walk_dir == 1.0, "after a look about he walks on the way he was going")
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
	# "a gold ring means swing now": from every side, and before the board knocks the man in front over
	var turned: Array[int] = []
	for i in 8:
		_reset_player()
		combat.set("_swing_ms", -100000)
		combat.set("_swing_left", 0.0)
		var way := Vector3(sin(i * TAU / 8.0), 0, -cos(i * TAU / 8.0))
		var foe: Node3D = crowd.spawn("thug", way * 1.8 + Vector3.UP * 0.1, {"tag": "w", "variant": ""})
		await wait(0.05)
		foe._start_combo()
		await until(func() -> bool: return foe.gold(), 1.0)
		tricks.clear()
		player.attacked.emit()
		if has.call("Parry") and foe.alive and foe.open_t > 1.0 and foe.hp >= 40.0:
			turned.append(i * 45)
		crowd.clear("")
	_reset_player()
	combat.set("_immune", 0.0)
	crowd.set("_tokens", [])
	crowd.set("_next_ms", 0)
	var pupils: Array = []
	for i in 2:
		pupils.append(crowd.spawn("thug", Vector3(-1.2 + 2.4 * i, 0.1, -3.0), {"tag": "w", "rookie": true}))
	await wait(0.1)
	var ring_t := 0.0
	var both := false
	g.hp = g.max_hp
	for i in 900:
		await physics_frame
		both = both or pupils[0].winding() and pupils[1].winding()
		for a: Node3D in pupils:
			if a.gold():
				ring_t = maxf(ring_t, a.strike_at)
	check(pupils.all(func(a: Node3D) -> bool: return a.variant == "" and not a.mounted) and ring_t >= 1.1 and not both, "a first fight: brawlers, one at a time, gold for %.1f s" % ring_t)
	check(g.hp < g.max_hp and fmod(g.max_hp - g.hp, 4.0) < 0.01, "their blows rock him and do not throw him off the board (%.0f lost)" % (g.max_hp - g.hp))
	crowd.clear("")
	check(turned.size() == 8, "a swing at a gold ring is a parry from all eight sides %s" % [turned])
	_reset_player()
	combat.set("_swing_ms", -100000)
	combat.set("_swing_left", 0.0)
	var idle: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -1.6), {"tag": "w", "variant": ""})
	await wait(0.05)
	tricks.clear()
	await bash()
	check(not has.call("Parry") and idle.hp < 40.0, "no ring, no parry: the board hits him")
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
	await bash()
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
	for foe: Variant in crew: # a man who went down with his mate may be gone before his own turn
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
	check(g.money - cash == int(g.call("combo_cash", purse)), "the bank pays what the game says a combo is worth ($%d for %d)" % [g.money - cash, purse])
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


## Wave 5: a blow you see land, warnings that stay small, a shield that is held, a crew that keeps its distance.
func _test_weight() -> void:
	print("a blow has weight")
	crowd.clear("")
	crowd.auto_variants = false
	_reset_player()
	await wait(1.0)
	combat._swing_ms = -10000
	combat._chain_n = 0
	# his trunk is out of line along the blow on the first frame after it, and the blow stops the world by its weight
	var stops: Array[float] = []
	for weight: String in ["light", "heavy"]:
		_reset_player()
		var man: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -1.7), {"tag": "w", "hp": 500.0})
		man.set_physics_process(false)
		var mates: Array = []
		for at: Vector3 in [Vector3(1.6, 0.1, -3.4), Vector3(-2.2, 0.1, -4.6)]:
			var mate: Node3D = crowd.spawn("thug", at, {"tag": "w"})
			mate.mode = 2
			mate.cool = 9.0
			mates.append(mate)
		await wait(0.3)
		for i in 2: # they walk meanwhile: one beside him, one further off, when it lands
			U.place(mates[i], [Vector3(1.6, 0.1, -3.4), Vector3(-2.2, 0.1, -4.6)][i])
		man.rotation.y = PI
		if weight == "heavy":
			combat._chain_n = 2
			combat._swing_ms = U.now_ms()
		combat._stop_ms = -10000
		juice._stop_left = 0.0
		await bash()
		check(combat.strike == weight, "the blow is %s" % weight)
		stops.append(juice._stop_left)
		var arm: Node = man.vis.skeleton.get_node_or_null("Recoil")
		# what is drawn, after every layer
		var drawn: Skeleton3D = man.vis.skeleton
		var leans := [0.0]
		var look := func() -> void:
			var up := drawn.get_bone_global_pose(drawn.find_bone("head")).origin - drawn.get_bone_global_pose(drawn.find_bone("hips")).origin
			leans.append(rad_to_deg(up.angle_to(Vector3.UP)))
		drawn.skeleton_updated.connect(look)
		check(arm != null and arm.active and arm.give() > 0.55, "he gives way in the frame it lands (%.2f)" % (arm.give() if arm else 0.0))
		await process_frame
		await process_frame
		await process_frame
		check(arm._way.z > 0.7, "backwards: he was hit from the front %s" % arm._way)
		check(mates[0]._wince_t > 0.0 and mates[1]._surge_t > 0.0, "the mate beside him starts back, the other steps in")
		check(leans.max() > (12.0 if weight == "light" else 20.0), "and it is drawn: his trunk leans %.0f degrees within three frames" % leans.max())
		crowd.clear("w")
		await wait(0.8)
	check(stops[0] >= 0.04 and stops[1] <= 0.081 and stops[1] > stops[0] + 0.02, "light stops the world for %.0f ms, heavy for %.0f" % [stops[0] * 1000.0, stops[1] * 1000.0])
	# the brute's left hand is on the grip while the shield is up
	_reset_player(Vector3(0, 0, 0))
	combat.set("_immune", 1000.0)
	var wall_man: Node3D = crowd.spawn("brute", Vector3(0, 0.1, -9), {"tag": "w"})
	wall_man.alert(false)
	wall_man.cool = 9.0
	var off := [0.0, 0]
	var frame: Skeleton3D = wall_man.vis.skeleton
	var grip: Node3D = wall_man._shield.get_node("Grip")
	var hand := func() -> void:
		if off[1] >= 0 and not wall_man.far:
			off[1] += 1
			if off[1] > 60:
				off[0] = maxf(off[0], (frame.global_transform * frame.get_bone_global_pose(frame.find_bone("hand.L"))).origin.distance_to(grip.global_position))
	frame.skeleton_updated.connect(hand)
	for i in 240:
		await process_frame
	check(off[1] > 100 and off[0] < 0.12, "his left hand is on the grip of his shield (%.2f m off at most, %d frames)" % off)
	crowd.clear("w")
	# six chargers at once: never more than two big warnings, none longer than it has to be
	_reset_player(Vector3(0, 0, 0))
	for i in 6:
		var a := TAU * i / 6.0
		crowd.spawn("brute" if i % 2 == 0 else "rider", Vector3(cos(a) * 8.0, 0.1, sin(a) * 8.0), {"tag": "w"}).alert(false)
	var most := 0
	var longest := 0.0
	var seen := 0
	var t := 0.0
	while t < 14.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		var big := 0
		for m: Node3D in crowd.actors:
			if m.get("_lane") and m._lane.visible:
				big += 1
				longest = maxf(longest, m._lane.global_basis.z.length())
			if m.get("_pound_ring") and m._pound_ring.visible:
				big += 1
		most = maxi(most, big)
		seen += 1 if big > 0 else 0
	check(seen > 20 and most <= 2, "at most two big warnings at a time (%d, in %d frames)" % [most, seen])
	check(longest <= 7.6, "and none across the yard (%.1f m)" % longest)
	crowd.clear("w")
	combat.set("_immune", 0.0)
	# a crew of six in a loose ring, no two of one body side by side
	_reset_player(Vector3(0, 0, 0))
	combat.set("_immune", 1000.0)
	crowd.auto_variants = true
	var crew: Array = crowd.spawn_wave("thug", 6, Vector3(0, 0, -5), 5.0, "w")
	var bodies := {}
	for m: Node3D in crew:
		bodies[m.model] = int(bodies.get(m.model, 0)) + 1
		m.alert(false)
	check(bodies.size() >= 5, "six men, %d bodies %s" % [bodies.size(), bodies])
	await wait(4.0)
	var close := 0
	var pairs := 0
	var twins := 0
	t = 0.0
	while t < 8.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		for i in crew.size():
			for j in range(i + 1, crew.size()):
				if not is_instance_valid(crew[i]) or not is_instance_valid(crew[j]):
					continue
				pairs += 1
				var gap: float = crew[i].global_position.distance_to(crew[j].global_position)
				var two: GDScript = load("res://ai/duet.gd")
				var sparring: bool = crew[i].pal == crew[j] or two.call("of", crew[i]) != null and two.call("of", crew[i]) == two.call("of", crew[j])
				close += 1 if gap < 1.3 and not sparring else 0 # two in one move touch by design
				twins += 1 if gap < 1.8 and crew[i].model == crew[j].model else 0
	check(close < pairs * 0.02, "they stand in a loose ring (%.1f %% of pairs shoulder to shoulder)" % (100.0 * close / maxi(1, pairs)))
	check(twins < pairs * 0.01, "and no twins side by side (%.1f %%)" % (100.0 * twins / maxi(1, pairs)))
	crowd.clear("")
	crowd.auto_variants = false
	combat.set("_immune", 0.0)
	# whatever stands at the lens or on the line to the skater melts
	var Lens: GDScript = load("res://ai/lens.gd")
	var eye := Vector3(0, 2, 8)
	var hero := Vector3(0, 1, 0)
	check(Lens.in_the_way(AABB(Vector3(-0.5, 0, 3), Vector3(1, 3, 1)), eye, hero), "a wreck on the line of sight is in the way")
	check(Lens.in_the_way(AABB(Vector3(1.5, 0, 8), Vector3(1, 3, 1)), eye, hero), "so is one at the lens")
	check(not Lens.in_the_way(AABB(Vector3(4, 0, 0), Vector3(1, 3, 1)), eye, hero) and not Lens.in_the_way(AABB(Vector3(-1, 0, -1), Vector3(2, 0.9, 2)), eye, hero), "one beside him, or the ramp he stands on, is not")


## Round 2: a fight you can read. Who is lit, what is printed, where they stand and how they fall.
func _test_readable() -> void:
	print("a fight you can read")
	var Fx: GDScript = load("res://ai/fx.gd")
	crowd.clear("")
	crowd.auto_variants = false
	_reset_player()
	combat.set("_immune", 0.0)
	g.max_hp = 100000.0
	g.hp = 100000.0
	# ten men round one skater
	var gang: Array = crowd.spawn_wave("thug", 10, Vector3(0, 0, -4), 7.0, "read")
	for a: Node3D in gang:
		a.alert(false)
	await wait(3.0)
	var closest := 99.0
	var most_lit := 0
	var idle_lit := 0
	var piles := 0
	var inside := 0.0
	var n := 0
	var t := 0.0
	var stood := {}
	var statue := 0.0
	while t < 8.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		var lit := 0
		var near := 0
		for a: Node3D in gang:
			var d: float = Vector2(a.global_position.x, a.global_position.z).length()
			closest = minf(closest, d)
			# neither walking, gesturing, winding up nor reeling: how long does he just stand there?
			var idle: bool = a.mode == 2 and Vector2(a.velocity.x, a.velocity.z).length() < 0.12 and str(a.vis.current_action()) == ""
			stood[a] = float(stood.get(a, 0.0)) + Engine.time_scale / Engine.physics_ticks_per_second if idle else 0.0
			statue = maxf(statue, stood[a])
			if a._lit:
				lit += 1
				if not a.winding() and a.engage_t < 0.0 and not a.aimed_at and a._hull_hit <= 0.0:
					idle_lit += 1
			if d < 2.9 and not a.winding() and a.mode != 4 and a.engage_t < 0.0:
				near += 1
			for b: Node3D in gang:
				if a.get_instance_id() < b.get_instance_id() and a.global_position.distance_to(b.global_position) < 0.7:
					var two: GDScript = load("res://ai/duet.gd")
					if two.call("of", a) == null or two.call("of", a) != two.call("of", b): # two in one move touch by design
						piles += 1
		most_lit = maxi(most_lit, lit)
		inside += near
		n += 1
	# a body that is being faded shows no line: through it the line would be a solid coloured figure
	var pale: Node3D = gang.filter(func(a: Node3D) -> bool: return not a._hulls.is_empty())[0]
	pale.set_process(false)
	pale.aimed_at = true
	pale._set_fade(0.0)
	pale._hull_hit = 0.0
	pale._light()
	var lined: bool = pale._hulls[0].material_overlay != null
	pale._set_fade(0.5)
	pale._set_fade(0.03)
	pale._set_fade(0.0)
	check(pale._hulls[0].transparency == 0.0, "a faded body comes back quite solid (%.2f)" % pale._hulls[0].transparency)
	pale._hulls[0].transparency = 0.4
	pale._light()
	check(lined and pale._hulls[0].material_overlay == null, "the line goes while the body is see-through")
	pale._hulls[0].transparency = 0.0
	pale.aimed_at = false
	pale.set_process(true)
	check(statue < 0.5, "nobody waits like a statue (%.2f s at most without a move)" % statue)
	check(gang.any(func(a: Node3D) -> bool: return a.vis.get("_base").size() == 3 and str(a.vis.get("_base")[0].get("id", "box_idle")).begins_with("guard")), "they square up for the fight")
	check(closest >= 1.15, "nobody stands closer than 1.2 m (%.2f m)" % closest)
	check(most_lit <= 3, "only the attackers and the man in reach are outlined (%d of 10 at most)" % most_lit)
	check(idle_lit <= n / 50, "and nobody who is only waiting (%d body frames of %d)" % [idle_lit, n * 10])
	check(inside / n < 0.7, "without a turn they keep out of the ring's middle (%.2f of 10 inside 2.9 m)" % (inside / n))
	check(piles <= n / 10, "and do not stand in each other (%d of %d frames)" % [piles, n])
	var seats := {}
	for a: Node3D in gang:
		seats[a.seat] = true
	check(seats.size() == 10, "ten men, ten places (%d)" % seats.size())
	crowd.clear("")
	g.max_hp = 100.0
	g.hp = 100.0
	# figures: one per victim, none on the last blow, never two on a spot; one KO label for everybody
	_reset_player(Vector3(0, 0, 30))
	await wait(1.0)
	var up := func() -> Array: return Fx._nums.filter(func(l: Label3D) -> bool: return l.visible)
	var men: Array = []
	for i in 3:
		men.append(crowd.spawn("thug", Vector3(i * 0.5, 0.1, 0), {"tag": "num"}))
	await wait(0.05)
	for m: Node3D in men:
		m.take_hit(10.0, Vector3(0, 0, -2), "bash")
	men[0].take_hit(10.0, Vector3(0, 0, -2), "bash")
	var shown: Array = up.call()
	check(shown.size() == 3 and shown.any(func(l: Label3D) -> bool: return l.text == "20"), "one figure per man, a second blow adds to it %s" % [shown.map(func(l: Label3D) -> String: return l.text)])
	var tight := 99.0
	for a: Label3D in shown:
		for b: Label3D in shown:
			if a != b:
				tight = minf(tight, a.global_position.distance_to(b.global_position))
	check(tight > 0.6, "never on one spot (%.2f m apart)" % tight)
	for m: Node3D in men:
		m.take_hit(100.0, Vector3(0, 4, -6), "bash")
	check(up.call().is_empty() and not (is_instance_valid(Fx._ko) and Fx._ko.visible), "a last blow takes the figures away and says nothing while they still stand")
	check(await until(func() -> bool: return is_instance_valid(Fx._ko) and Fx._ko.visible and Fx._ko.text == "KO", 1.0), "and says KO, once for all three, when they are down")
	await wait(0.4)
	# one body through a crowd: two go down with it, the rest are knocked aside and live
	crowd.clear("")
	combat.set("_finish_ms", U.now_ms())
	var row: Array = []
	for i in 8:
		row.append(crowd.spawn("thug", Vector3((i % 2) * 0.7 - 0.35, 0.1, -40 - (i / 2) * 0.9), {"tag": "pins"}))
	var tank_: Node3D = crowd.spawn("brute", Vector3(0, 0.1, -41.2), {"tag": "pins"})
	var ball: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -38.5), {"tag": "pins"})
	await wait(0.05)
	ball.take_hit(100.0, Vector3(0, 5, -13), "bash")
	var shaken := {}
	t = 0.0
	while t < 1.2:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		for m: Variant in row + [tank_]:
			if is_instance_valid(m) and m.alive and m.mode in [7, 11]:
				shaken[m] = true
	var standing: int = row.filter(func(m: Variant) -> bool: return is_instance_valid(m) and m.alive).size()
	check(standing == 6 and tank_.alive, "a flying body takes two men with it, not the whole crew (%d of 8 still up)" % standing)
	check(shaken.size() >= 2, "and staggers the others it meets (%d)" % shaken.size())
	crowd.clear("")
	await _test_contact()
	await _test_waiting()
	await _test_downs()
	# hammering the button lands blows as well
	_reset_player()
	var target_: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -1.6), {"tag": "mash", "hp": 5000.0})
	target_.set_physics_process(false)
	await wait(0.1)
	for i in 6:
		player.attacked.emit()
		await wait(0.05)
	check(target_.hp < 5000.0, "hammering the button lands blows too (%.0f)" % (5000.0 - target_.hp))
	crowd.clear("")
	# a man hit at speed is thrown clear of the board, not carried along on the front of it
	# (on an open road: the cars of _test_traffic still drive here, between z -56 and -64, and where each one has got to by
	# now hangs on every hit-stop before this; a man thrown into one can go no further)
	traffic.set_physics_process(false)
	traffic.position.y = -300.0
	for c: AnimatableBody3D in root.find_children("*", "AnimatableBody3D", true, false):
		c.collision_layer = 0 # a passing car must not stop the thrown man
	for speed: float in [7.0, 10.0, 14.0]:
		_reset_player(Vector3(0, 0, -60))
		combat.set("_finish_ms", U.now_ms())
		combat.set("_swing_left", 0.0)
		combat.set("_swing_ms", -100000) # each a first swing, not the third of a row
		var hit_: Node3D = crowd.spawn("thug", Vector3(0.1, 0.1, -62.4), {"tag": "clear"})
		hit_.set_physics_process(false)
		await wait(0.05)
		hit_.set_physics_process(true)
		player.velocity = Vector3(0, 0, -speed)
		seed(int(speed)) # which way off the board he is thrown is rolled with the blow
		player.attacked.emit()
		var reach := 99.0
		t = 0.0
		while hit_.hp >= 40.0 and t < 0.5:
			await physics_frame
			var dt := Engine.time_scale / Engine.physics_ticks_per_second
			t += dt
			player.global_position += player.velocity * dt
		reach = hit_.global_position.distance_to(player.global_position)
		check(reach < 2.5, "at %.0f m/s the board is on him when he is hit (%.2f m)" % [speed, reach])
		if hit_.alive:
			crowd.clear("")
			continue
		t = 0.0
		while t < 0.45:
			await physics_frame
			var dt := Engine.time_scale / Engine.physics_ticks_per_second
			t += dt
			player.global_position += player.velocity * dt
		var sideways := absf(hit_.global_position.x - player.global_position.x)
		check(sideways > 1.5, "and out of the way 0.45 s later (%.1f m to the side; %s, he is at %s, %d others)" % [sideways, combat.get("strike"), hit_.global_position.snappedf(0.1), crowd.actors.size()])
		crowd.clear("")
	traffic.position.y = 0.0
	traffic.set_physics_process(true)
	# bodies: head away from the blow whatever way he faced, varied, apart, and gone soon
	var falls := {}
	seed(4711)
	var off := 0.0
	var gone := 0.0
	for i in 12:
		crowd.clear("")
		combat.set("_finish_ms", U.now_ms()) # no Lights Out: it throws him its own way
		var foe: Node3D = crowd.spawn("thug", Vector3(0, 0.1, -40), {"tag": "fall"})
		foe.rotation.y = i * TAU / 12.0
		await wait(0.05)
		var way := Vector3(1, 0, 0)
		foe.take_hit(100.0, [way * 8.0 + Vector3.UP * 5.0, way * 9.0 + Vector3.UP * 4.0, way * 9.0 + Vector3.UP][i % 3], ["bash", "pin", "bash"][i % 3])
		t = 0.0
		while is_instance_valid(foe) and foe._lain < 0.5 and t < 4.0:
			await physics_frame
			t += Engine.time_scale / Engine.physics_ticks_per_second
		falls[foe._fall] = true
		var sk: Skeleton3D = foe.vis.get("skeleton")
		var lies: Vector3 = sk.global_basis * (sk.get_bone_global_pose(sk.find_bone("head")).origin - sk.get_bone_global_pose(sk.find_bone("hips")).origin)
		lies.y = 0.0
		off = maxf(off, lies.angle_to(way))
		while is_instance_valid(foe) and t < 5.0:
			await physics_frame
			t += Engine.time_scale / Engine.physics_ticks_per_second
		gone = maxf(gone, t)
	check(off < deg_to_rad(40.0), "every man lies pointing the way he was hit (%.0f degrees off at worst)" % rad_to_deg(off))
	check(falls.size() >= 4, "in different ways %s" % [falls.keys()])
	check(gone < 2.4, "and is gone %.1f s after the blow" % gone)
	var heap: Array = []
	for i in 4:
		heap.append(crowd.spawn("thug", Vector3(i * 0.3, 0.1, -40), {"tag": "heap"}))
	await wait(0.05)
	for m: Node3D in heap:
		m.take_hit(100.0, Vector3(0, 4, -7), "bash")
	await wait(1.1)
	var gap := 99.0
	for a: Variant in heap:
		for b: Variant in heap:
			if is_instance_valid(a) and is_instance_valid(b) and a != b:
				gap = minf(gap, (a as Node3D).global_position.distance_to((b as Node3D).global_position))
	check(gap > 0.9 and gap < 90.0, "four felled at once do not lie in a heap (%.2f m apart)" % gap)
	crowd.clear("")
	# a shield comes to rest on the floor, not standing in it
	var tank: Node3D = crowd.spawn("brute", Vector3(0, 0.1, -40), {"tag": "door"})
	await wait(0.05)
	var door: Node3D = tank._shield
	tank.open_t = 1.0
	tank.take_hit(200.0, Vector3(0, 5, -8), "bash")
	await wait(1.4)
	check(is_instance_valid(door) and absf(door.global_basis.z.normalized().y) > 0.95 and door.global_position.y < 0.3, "a lost shield lies flat")
	crowd.clear("")
	# barks: silent while anybody speaks
	var said: Array = []
	var hear := func(who: String, _t: String, _s: float) -> void: said.append(who)
	g.subtitle.connect(hear)
	var sfx: Node = root.get_node_or_null("Sfx")
	if sfx:
		sfx.set("_voice_left", 30.0)
		U.clock += 10.0
		crowd.spawn("thug", Vector3(0, 0.1, -40), {"tag": "talk"}).alert(false)
		check(said.is_empty(), "no bark over somebody else's line")
		sfx.set("_voice_left", 0.0)
		sfx.set("_shout_left", 0.0)
		U.clock += 10.0
		crowd.spawn("thug", Vector3(0, 0.1, -42), {"tag": "boss_wave"}).alert(false)
		check(said.is_empty(), "Voss's crew leaves the talking to him")
		sfx.set("_said", {}) # this long run may have used up all four shouts
		crowd.spawn("thug", Vector3(0, 0.1, -44), {"tag": "talk"}).alert(false)
		check(said == ["RAZORBACK"], "and otherwise they shout %s" % [said])
		# and all four said just now: no words without a voice to them
		for id: String in ["bark_1", "bark_2", "bark_3", "bark_4"]:
			sfx.get("_said")[id] = sfx.get("_clock")
		sfx.set("_voice_left", 0.0)
		sfx.set("_shout_left", 0.0)
		said.clear()
		U.clock += 10.0
		crowd.spawn("thug", Vector3(0, 0.1, -46), {"tag": "talk"}).alert(false)
		check(said.is_empty(), "no words for a shout that would not be heard %s" % [said])
	g.subtitle.disconnect(hear)
	crowd.clear("")



## A body lies down on something. However it was launched, the lying pose waits for the floor.
func _test_settling() -> void:
	print("bodies come to rest on the ground")
	crowd.clear("")
	_reset_player(Vector3(0, 0, 60))
	var solid := func(at: Vector3, size: Vector3) -> StaticBody3D:
		var b := StaticBody3D.new()
		var c := CollisionShape3D.new()
		var x := BoxShape3D.new()
		x.size = size
		c.shape = x
		b.add_child(c)
		root.add_child(b)
		b.global_position = at
		return b
	var ledge: StaticBody3D = solid.call(Vector3(20, 0.75, -40), Vector3(4, 1.5, 4))
	var wall: StaticBody3D = solid.call(Vector3(40, 2, -45), Vector3(12, 4, 1))
	for run: Array in [
		["flat", Vector3(0, 0.1, -40), Vector3(0, 5, -8), "bash"],
		["thrown high", Vector3(-10, 0.1, -40), Vector3(0, 9, -6), "bash"],
		["onto two men", Vector3(-30, 0.1, -40), Vector3(0, 5, -7), "coin"],
		["off a ledge", Vector3(20, 1.6, -41), Vector3(0, 4.5, -8), "bash"],
		["into a wall", Vector3(40, 0.1, -42.5), Vector3(0, 7, -12), "bash"],
		["swept off a ledge", Vector3(20, 1.6, -41), Vector3(0, 4, -9), "pin"],
		["cut down in mid-air", Vector3(-20, 1.8, -40), Vector3(0, 1.0, -9), "bash"]]:
		combat.set("_finish_ms", U.now_ms())
		var under: Array = []
		if run[0] == "onto two men":
			for k in 2:
				under.append(crowd.spawn("brute", run[1] + Vector3(k * 0.9 - 0.45, 0, -1.3), {"tag": "under"}))
		var foe: Node3D = crowd.spawn("brute", run[1], {"tag": "drop"})
		foe.open_t = 1.0
		await physics_frame
		foe.take_hit(500.0, run[2], run[3])
		var t := 0.0
		var hanging := 0.0
		var rest := 99.0
		var sk: Skeleton3D = foe.vis.get("skeleton")
		var settled := false
		while is_instance_valid(foe) and t < 4.5:
			await physics_frame
			if not is_instance_valid(foe):
				break
			var dt := Engine.time_scale / Engine.physics_ticks_per_second
			t += dt
			var hips: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hips")).origin
			var up: float = hips.y - U.ground_y(foe, hips)
			var clip: Dictionary = foe.vis.get("_clip")
			if foe._freeze <= 0.0 and clip.has("ground") and float(foe.vis.get("_clip_t")) >= float(clip.ground) and up > 0.6:
				hanging += dt
			if foe._lain > 0.3:
				settled = true
				rest = minf(rest, up)
		check(hanging < 0.06 and settled and rest < 0.4, "%s: lies down on the ground (%.2f s flat in the air, hips %.2f m up at rest)" % [run[0], hanging, rest])
		crowd.clear("")
	ledge.free()
	wall.free()


## Ramps throw nobody onto a roof, men felled alike do not lie alike, and nobody runs or rides through the skater.
func _test_places() -> void:
	print("everybody has his place")
	crowd.clear("")
	_reset_player(Vector3(0, 0, 80))
	var ramp := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var x := BoxShape3D.new()
	x.size = Vector3(30, 0.2, 6)
	c.shape = x
	ramp.add_child(c)
	root.add_child(ramp)
	ramp.global_position = Vector3(0, 1.1, -50)
	ramp.rotation.x = deg_to_rad(24.0)
	await wait(0.1)
	var tops := {}
	for who: String in ["thug", "brute", "thug hurt"]:
		var man: Node3D = crowd.spawn(who.get_slice(" ", 0), Vector3(0, 0.1, -46), {"tag": "r", "hp": 500.0})
		man.cool = 60.0
		await physics_frame
		man.take_hit(50.0 if who == "thug hurt" else 900.0, Vector3(0, 4, -17), "bash")
		var t := 0.0
		tops[who] = 0.0
		while t < 1.2 and is_instance_valid(man):
			await physics_frame
			t += Engine.time_scale / Engine.physics_ticks_per_second
			if is_instance_valid(man):
				tops[who] = maxf(tops[who], man.global_position.y)
		crowd.clear("")
	check(tops.values().max() < 1.0, "a ramp does not send them flying: %s m up" % tops)
	ramp.free()
	_reset_player(Vector3(6, 0, -34))
	var lies: Array = []
	for i in 4:
		seed(i * 31 + 5)
		var man: Node3D = crowd.spawn("thug", Vector3(i * 4.0, 0.1, -46), {"tag": "r"})
		await physics_frame
		man.take_hit(900.0, Vector3(0, 4, -8), "bash")
		var sk: Skeleton3D = man.vis.skeleton
		var limbs := {}
		sk.skeleton_updated.connect(func() -> void:
			if man._lain > 0.4:
				var at := func(b: String) -> Vector3: return sk.global_basis * sk.get_bone_global_pose(sk.find_bone(b)).origin
				for part: Array in [["upper_arm.L", "forearm.L"], ["upper_arm.R", "forearm.R"], ["forearm.L", "hand.L"], ["forearm.R", "hand.R"], ["thigh.L", "shin.L"], ["thigh.R", "shin.R"]]:
					limbs[part[0]] = rad_to_deg((at.call("chest") - at.call("hips")).angle_to(at.call(part[1]) - at.call(part[0]))))
		await wait(1.5)
		lies.append(limbs)
		crowd.clear("")
	var alike := INF
	for i in 4:
		for j in i:
			var most := 0.0
			for part: String in lies[i]:
				most = maxf(most, absf(lies[i][part] - lies[j].get(part, 0.0)))
			alike = minf(alike, most)
	check(alike > 25.0 and alike < INF, "the fallen lie in different poses (some limb is %.0f degrees off in any two of them)" % alike)
	# he stands there, he rolls, he lies on the ground: nobody comes nearer than his own width
	for what: String in ["standing", "rolling", "lying"]:
		_reset_player(Vector3(0, 0, 0))
		var near := INF
		for i in 3:
			var man: Node3D = crowd.spawn(["thug", "rider", "brute"][i], Vector3(i * 5.0 - 5.0, 0.1, -9), {"tag": "r", "hp": 900.0})
			man.cool = 30.0
			man.alert(false)
		var t := 0.0
		while t < 4.0:
			await physics_frame
			player.state = 6 if what == "lying" else 0
			player.velocity = Vector3(0, 0, -9) if what == "rolling" else Vector3.ZERO
			var dt := Engine.time_scale / Engine.physics_ticks_per_second
			player.global_position += player.velocity * dt
			t += dt
			for a: Node3D in crowd.actors:
				if a.tag == "r" and a.mode != 9:
					near = minf(near, Vector2(a.global_position.x - player.global_position.x, a.global_position.z - player.global_position.z).length())
		check(near > 0.75, "%s: nobody comes nearer than %.2f m" % [what, near])
		player.state = 0
		crowd.clear("")
	_reset_player()


## Nobody goes over like a plank or hangs level in the air: thirty pictures a second of everybody who is knocked off his feet.
func _test_falling() -> void:
	print("how they go down")
	combat.police_enabled = false
	var worst := {"straight": 180.0, "level": 0, "loose": 0, "first": 0}
	var seen := 0
	for who: String in ["", "brute", "rider"]:
		for blow: Array in [["heavy", Vector3(0, 4, -13), 60.0, 500.0], ["ko", Vector3(0, 3, -10), 60.0, 20.0], ["fast ko", Vector3(5, 4, -16), 90.0, 20.0], ["coin", Vector3(0, 2, -9), 50.0, 20.0], ["above", Vector3(2, 1, -12), 60.0, 20.0], ["from behind", Vector3(0, 3, 10), 60.0, 20.0]]:
			if who != "" and blow[0] == "heavy":
				continue # nothing but the last blow takes a rider or a brute off his feet
			crowd.clear("")
			_reset_player(Vector3(0, 0, -30))
			combat.set("_finish_ms", 1 << 40)
			var man: Node3D = crowd.spawn("thug", Vector3(0, 0.05, -34), {"variant": who, "tag": "f", "hp": blow[3]})
			man.gunner = false
			man.alert(false)
			await wait(0.4)
			man.cool = 30.0
			man.rotation.y = PI
			if who == "brute": # his shield is not what is tried here
				man.open_t = 1.0
			combat.set("strike", "heavy" if blow[0] == "heavy" else "light")
			combat.set("hitting", "jaw" if seen % 2 == 0 else "light")
			var sk: Skeleton3D = man.vis.skeleton
			var now := {}
			sk.skeleton_updated.connect(func() -> void:
				for bone: String in ["hips", "chest", "head", "thigh.L", "thigh.R", "shin.L", "shin.R", "foot.L", "foot.R", "hand.L", "hand.R"]:
					now[bone] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin)
			man.take_hit(blow[2], blow[1], "coin" if blow[0] == "coin" else "bash")
			var t := 0.0
			var next := 0.0
			var level := 0
			var level_most := 0
			var loose := 0 # neither foot nor seat on the ground
			var loose_most := 0
			var straight := 180.0
			var sat := false
			var first := true
			while t < 0.75 and is_instance_valid(man):
				await process_frame
				t += Engine.time_scale / Engine.physics_ticks_per_second
				if t < next or now.is_empty() or not is_instance_valid(man):
					continue
				next += 1.0 / 30.0
				var ground: float = U.ground_y(man, man.global_position)
				var trunk: Vector3 = now.chest - now.hips
				if not man._landed and (not man.alive or not man.is_on_floor()) and t > 0.05: # off his feet
					for side: String in [".L", ".R"]:
						var thigh: Vector3 = now["shin" + side] - now["thigh" + side]
						var shin: Vector3 = now["foot" + side] - now["shin" + side]
						straight = minf(straight, rad_to_deg((-trunk).angle_to(thigh) + thigh.angle_to(shin)))
				var tipped := absf(rad_to_deg(asin(clampf(trunk.normalized().y, -1.0, 1.0)))) < 25.0
				level = level + 1 if tipped and now.hips.y - ground > 0.3 else 0
				level_most = maxi(level_most, level)
				loose = loose + 1 if minf(now["foot.L"].y, now["foot.R"].y) - ground > 0.24 and now.hips.y - ground > 0.3 else 0
				loose_most = maxi(loose_most, loose)
				if not sat and minf(now.hips.y, now.chest.y) - ground < 0.26:
					sat = true
					first = now.hips.y < now.chest.y
			seen += 1
			if straight < 25.0 or level_most > 3 or loose_most > 3 or not first:
				print("      %s %s: straightest %.0f degrees, level %d pictures, no foot down %d, hips first %s (%s)" % [who if who != "" else "brawler", blow[0], straight, level_most, loose_most, first, man._fall if is_instance_valid(man) else ""])
			worst.straight = minf(worst.straight, straight)
			worst.level = maxi(worst.level, level_most)
			worst.loose = maxi(worst.loose, loose_most)
			worst.first += 0 if first else 1
	crowd.clear("")
	_reset_player()
	check(worst.straight >= 25.0 and worst.straight < 180.0, "in the air nobody is straighter than 25 degrees over hips and knees (%.0f at the least)" % worst.straight)
	check(worst.level <= 3, "nobody hangs level in the air for more than three pictures (%d)" % worst.level)
	check(worst.loose <= 3, "one foot stays down until he sits (%d pictures without at most)" % worst.loose)
	check(worst.first == 0, "and the hips meet the ground before the shoulders (%d of %d did not)" % [worst.first, seen])


## Nodes that belong to nobody outlive the renderer and crash the game as it quits. Last test: it frees the crowd.
func _test_no_orphans() -> void:
	print("nothing is left behind")
	crowd.clear("")
	U.clear_shelf()
	await wait(3.0)
	var count := func() -> int: return int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var before: int = count.call()
	# the street fills up while the loading screen still has the finished bodies on its stage
	var warm := [false]
	var load_all := func() -> void:
		await load("res://ai/crowd.gd").warm_up(root)
		warm[0] = true
	load_all.call()
	var early := 0
	while not warm[0]:
		await process_frame
		if early < 24 and U.shelf_bodies().any(func(b: Node3D) -> bool: return b.get_parent() != null):
			var on_stage: Node3D = crowd.spawn(["ped", "brawler", "thug", "enforcer"][early % 4], Vector3(early * 2.0 - 24.0, 0.1, -60), {"tag": "early"})
			check(on_stage.vis.get_parent() == on_stage, "an early arrival gets a body of its own") if early < 4 else null
			early += 1
	check(early >= 4, "actors arrived during the warm-up (%d)" % early)
	var i := 0
	for kind: String in ["thug", "brawler", "gunner", "rider", "brute", "enforcer", "drone", "ped", "ped2", "ped3", "ped4", "boss"]:
		for k in 3 if kind != "boss" else 1:
			var a: Node3D = crowd.spawn(kind, Vector3(i * 3.0 - 45.0, 0.1, -30), {"tag": "all", "shield": kind == "enforcer"})
			i += 1
			await physics_frame
			if k == 0:
				a.take_hit(500.0, Vector3(0, 5, -8), "bash") # weapons and shields fly off
	var cop: Node3D = traffic.spawn_cop(Vector3(0, 0, 40), Vector3.FORWARD)
	cop.take_hit(500.0, Vector3.FORWARD, "bash")
	await wait(0.5)
	traffic.dismiss_cops()
	crowd.clear("")
	await wait(4.0)
	var stock: int = U.shelf_bodies().size()
	check(count.call() - before <= stock * 200 and stock > 0, "only the shelf waits outside the tree (%d bodies)" % stock)
	crowd.queue_free()
	traffic.queue_free()
	combat.queue_free()
	await wait(0.5)
	check(count.call() <= before and U.shelf_bodies().is_empty(), "no orphan nodes once the crowd is gone (%d before, %d after)" % [before, count.call()])
	if count.call() > before:
		Node.print_orphan_nodes()


## A blow has room round it, whoever is beaten flies low, and the man on the ground is not left in peace.
func _test_pressure() -> void:
	crowd.clear("")
	_reset_player()
	combat.police_enabled = false
	combat._swing_ms = -10000
	combat._chain_n = 0
	var man: Node3D = crowd.spawn("thug", Vector3(0, 0.05, -1.5), {"tag": "p", "hp": 20.0})
	var by: Array = [crowd.spawn("thug", Vector3(1.2, 0.05, -1.6), {"tag": "p", "hp": 500.0}), crowd.spawn("thug", Vector3(-1.2, 0.05, -1.7), {"tag": "p", "hp": 500.0})]
	for m: Node3D in [man] + by:
		m.cool = 30.0
		m.alert(false)
	await wait(0.7)
	U.place(man, Vector3(0, 0.05, -1.5))
	U.place(by[0], Vector3(1.2, 0.05, -1.7))
	U.place(by[1], Vector3(-1.2, 0.05, -1.8))
	for m: Node3D in by:
		m.cool = 30.0 # neither has a turn of his own just now (being alerted wiped the first one)
	await bash()
	check(not man.alive, "the man he meant is down")
	var top := 0.0
	var t := 0.0
	while t < 0.6 and is_instance_valid(man):
		await physics_frame
		player.velocity = Vector3.ZERO # he stands there
		t += Engine.time_scale / Engine.physics_ticks_per_second
		top = maxf(top, man.global_position.y)
	var clear_ := INF
	for m: Node3D in by:
		clear_ = minf(clear_, Vector2(m.global_position.x, m.global_position.z).length())
	check(clear_ > 2.0, "whoever stood beside him has given way (%.1f m)" % clear_)
	check(top < 0.75, "and he flies low (%.2f m)" % top)
	# down: they come close, and one swings as he gets up, with a long warning
	crowd.clear("")
	_reset_player()
	combat.set("_immune", 0.0)
	for i in 3:
		var m: Node3D = crowd.spawn("thug", Vector3(-3.0 + i * 3.0, 0.05, -7.0), {"tag": "p", "hp": 500.0, "variant": ""})
		m.gunner = false
		m.alert(false)
	await wait(0.8)
	player.state = 6
	await wait(1.5)
	var gang: Array = crowd.actors.filter(func(a: Node3D) -> bool: return a.tag == "p" and a.alive)
	var near := INF
	for m: Node3D in gang:
		near = minf(near, m.global_position.distance_to(player.global_position))
	check(near < 4.6, "while he lies there they stand over him (%.1f m)" % near)
	check(not gang.any(func(m: Node3D) -> bool: return m.winding()), "and nobody swings at a man on the ground")
	player.state = 0
	var hits: int = player.hits
	var seen := -1.0
	var hit := -1.0
	t = 0.0
	while t < 2.0 and hit < 0.0:
		await physics_frame
		player.velocity = Vector3.ZERO
		t += Engine.time_scale / Engine.physics_ticks_per_second
		if seen < 0.0 and gang.any(func(m: Node3D) -> bool: return m.winding()):
			seen = t
		if player.hits > hits:
			hit = t
	check(seen >= 0.0 and seen < 0.3 and hit > 0.0 and hit - seen > 0.9, "he gets up: one of them swings, %.2f s of warning" % (hit - seen))
	crowd.clear("")
	await wait(0.2)


## Half a minute of a yard fight with a crew that arrives in a heap: no two men on their feet share a place for more than
## a few frames (a move made for two apart), and only the man whose turn it is stands with his iron up.
func _test_bodies() -> void:
	crowd.clear("")
	await wait(0.2)
	_reset_player()
	combat.police_enabled = false
	for i in 9:
		var man: Node3D = crowd.spawn("thug", Vector3(-1.0 + (i % 3) * 0.35, 0.05, -9.0 - (i / 3) * 0.3), {"tag": "heap", "hp": 1e6, "variant": "brute" if i == 8 else ""})
		if i % 2 == 0:
			man.alert(false) # the others stand where they are until they see him
	# and two of theirs who have not seen him yet, standing on the same spot
	for i in 2:
		crowd.spawn("thug", Vector3(14.0 + i * 0.1, 0.05, -14.0), {"tag": "heap", "hp": 1e6, "guard": true, "radius": 4.0, "variant": ""})
	var t := 0.0
	var tick := 0
	var runs := {}
	var longest := 0
	var closest := INF
	var under := 0
	var waited := 0
	var up := 0
	var next_bash := 4.0
	while t < 32.0:
		await physics_frame
		t += Engine.time_scale / Engine.physics_ticks_per_second
		tick += 1
		g.hp = g.max_hp
		# he stands a while, then carves about among them
		var roll := fmod(t, 12.0) > 6.0
		var to := Vector3(sin(t * 0.9) * 5.0, 0, -5.0 + cos(t * 0.9) * 4.0) if roll else player.global_position
		player.velocity = (to - player.global_position).limit_length(6.0)
		player.global_position += player.velocity * (Engine.time_scale / Engine.physics_ticks_per_second)
		if t > next_bash:
			next_bash += 2.5
			player.attacked.emit()
		var men: Array = crowd.actors.filter(func(a: Node3D) -> bool: return a.alive and a.tag == "heap" and a.mode != 11)
		var now := {}
		var any := false
		for i in men.size():
			var man: Node3D = men[i]
			if tick % 30 == 0 and man.mode == 2 and man.engage_t < 0.0 and man.bit == "" and man.pal == null and not crowd.has_turn(man) and not man._low.is_empty() and t > man._raised_until + 0.5:
				waited += 1
				up += 1 if str(man.vis.get("_base")[0].get("id", "")).begins_with("guard") else 0
			for j in range(i + 1, men.size()):
				var other: Node3D = men[j]
				var d: Vector3 = man.global_position - other.global_position
				if t < 1.0 or absf(d.y) > 1.2 or Duet.of(man) != null and Duet.of(man) == Duet.of(other):
					continue
				var l := Vector2(d.x, d.z).length()
				closest = minf(closest, l)
				if l < 0.7:
					any = true
					var key := [man.get_instance_id(), other.get_instance_id()]
					now[key] = int(runs.get(key, 0)) + 1
					longest = maxi(longest, now[key])
		runs = now
		under += int(any)
	print("      a yard fight of %.0f s: closest two standing men %.2f m, nearer than 0.7 m in %d of %d frames, longest %d" % [t, closest, under, tick, longest])
	check(longest <= 12 and under <= tick / 100, "no two men stand through each other (closest %.2f m, %d frames on end)" % [closest, longest])
	if waited > 0:
		check(up == 0, "those who wait let their arms down (%d of %d looks on guard)" % [up, waited])
	crowd.clear("")
	await wait(0.2)
