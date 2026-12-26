extends "res://tests/play_boss.gd"
## The Voss fight in the real game: a bot that only presses buttons beats all three phases, a player
## who does nothing loses, and the fight's rules hold.
## godot --headless --path . --script res://tests/test_boss.gd

const SPEED := 4.0
const Boss := "res://ai/boss.gd"

var fails := 0


func check(ok: bool, what: String) -> void:
	print("%s %s  (%.0f s wall)" % ["  ok  " if ok else "  FAIL", what, Time.get_ticks_msec() / 1000.0])
	if not ok:
		fails += 1


func _checkpoint(to: int = -1) -> int:
	var script: GDScript = load(Boss)
	if to > 0:
		script.set("checkpoint", to)
	return script.get("checkpoint")


func _run() -> void:
	root.get_node("Juice").process_mode = Node.PROCESS_MODE_DISABLED
	if not await boot():
		quit(1)
		return
	# voices by the frame and not by the wall: whether somebody is still talking decides what is said, and with
	# it how often the dice are thrown
	if "fixed_step" in root.get_node("Sfx"):
		root.get_node("Sfx").set("fixed_step", 1.0 / 120.0)
	Engine.time_scale = SPEED
	Engine.physics_ticks_per_second = int(120 * SPEED)
	Engine.max_physics_steps_per_frame = 4
	await _rules()
	await _scout()
	await _cruiser_is_hit()
	await _picture_and_voices()
	await _duel_tools()
	await _the_place()
	await _nobody_falls_out()
	await _after_the_blow()
	await _current_and_payoff()
	await _throne_gives_way()
	await _idle_loses()
	await _bot_wins()
	await _last_stand()
	await _open_and_harmless()
	print("test_boss: %d failure(s), %.0f s wall" % [fails, Time.get_ticks_msec() / 1000.0])
	main.queue_free()
	await process_frame
	quit(1 if fails > 0 else 0)


## The fight is won with the skater rolling for the trophy stand and no key held: until the page he stands on the
## terrace, inside nothing, and the lens is still on Voss.
func _after_the_blow() -> void:
	print("after the last blow")
	await _clear()
	_checkpoint(1)
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	await wait(1.0)
	boss.call("_resume", 3)
	boss.set("_show_on", false)
	await wait(1.0)
	put(center + Vector3(1.5, 0.2, -8), Vector3.FORWARD)
	boss.global_position = center + Vector3(-1.5, 0, -13.0)
	await wait(0.5, {"fwd": 1.0})
	s.set("velocity", Vector3(0, 0, -11.0))
	var arena: Node3D = boss.get("arena")
	var space := arena.get_world_3d().direct_space_state
	boss.set("_warned_finish", true)
	boss.set("hp", 1.0)
	boss.call("_set_mode", 7)
	boss.set("knock", Vector3(0, 0, -1))
	boss.call("_apply", 9999.0)
	check(not boss.get("alive"), "the last blow lands")
	await wait(2.0)
	var rig: Node = root.get_node("G").get("camera").get_parent()
	check(is_instance_valid(arena) and rig.get("_cine_left") > 0.0, "two seconds on, the place stands and the lens is still on his fall")
	await wait(0.9)
	var fallen := boss.global_position - center
	check(Vector2(fallen.x, fallen.z).length() < 17.0 and fallen.y > -0.5, "he comes down on his own terrace, in sight (%s)" % fallen.snappedf(0.1))
	var p := pos()
	var speed: float = (s.get("velocity") as Vector3).length()
	check(absf(p.y - center.y) < 0.4 and Vector2(p.x - center.x, p.z - center.z).length() < 17.0 and speed < 0.6, "at 3 s he stands on the terrace (%s, %.1f m/s)" % [p.snappedf(0.1), speed])
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	var at := PhysicsShapeQueryParameters3D.new()
	at.shape = ball
	at.collision_mask = 1
	at.transform.origin = p + Vector3.UP * 0.6
	check(space.intersect_shape(at, 1).is_empty(), "and inside nothing")
	await wait(0.6)
	check(not is_instance_valid(arena) and s.get("_input_enabled"), "then the place goes and his keys are his again")
	var stand := PhysicsRayQueryParameters3D.create(center + Vector3(0, 0.8, -17.0), center + Vector3(0, 0.8, -23.0), 1)
	check(not space.intersect_ray(stand).is_empty(), "the trophy stand is solid")
	ball.radius = 0.3
	var hits := 0
	for i in 81: # the ledge on the north lip, past the whole stand
		at.transform.origin = Vector3(center.x - 10.0 + i * 0.25, center.y + 0.38, center.z - 20.0)
		hits += space.intersect_shape(at, 1).size()
	check(hits == 0, "and the ledge in front of it stays free to grind (%d touches)" % hits)


## Stood anywhere round the terrace, its steps and the streets, he ends on something solid: the fight's leash never
## puts him into it or through it. Away from the floor he is fetched back, and under the world at once.
func _nobody_falls_out() -> void:
	print("nobody falls out of it")
	await _clear()
	_checkpoint(1)
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	await wait(1.0)
	boss.process_mode = Node.PROCESS_MODE_DISABLED
	var arena: Node3D = boss.get("arena")
	var space := arena.get_world_3d().direct_space_state
	var down := func(at: Vector3, far: float) -> Dictionary:
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * far, 1))
	var tried := 0
	var moved := 0
	var bad: Array = []
	for ix in range(-17, 18):
		for iz in range(-18, 22):
			var spot := center + Vector3(ix * 2.0, 0, iz * 2.0)
			var hit: Dictionary = down.call(Vector3(spot.x, 30.0, spot.z), 34.0)
			if hit.is_empty() or (hit.position as Vector3).y > center.y + 2.5: # no ground, or the top of a mast or a screen
				continue
			tried += 1
			put((hit.position as Vector3) + Vector3.UP * 0.15)
			var from := pos()
			arena.call("leash", 1.0 / 120.0)
			var to := pos()
			if Vector2(to.x - from.x, to.z - from.z).length() < 0.05:
				continue
			moved += 1
			var floor_under: Dictionary = down.call(to + Vector3.UP * 0.6, to.y - center.y + 1.0) # reaches this floor and no lower
			var roof: Dictionary = down.call(to + Vector3.UP * 4.0, 3.2)
			if to.y < center.y - 0.05 or floor_under.is_empty() or not roof.is_empty():
				bad.append([from.snappedf(0.1), to.snappedf(0.1)])
	check(tried > 900 and moved > 40, "%d places tried, the leash took hold at %d" % [tried, moved])
	check(bad.is_empty(), "and never put him into or under anything (%d did: %s)" % [bad.size(), bad.slice(0, 3)])
	var toasts: Array = []
	var hear := func(text: String, _k: String) -> void: toasts.append(text)
	root.get_node("G").connect("toast", hear)
	var lowest := [99.0]
	for at: Vector3 in [Vector3(98, 0.3, -158.6), Vector3(98, 3.2, -119.0), Vector3(116, 3.2, -119.0), Vector3(98, 0.3, -106)]:
		put(at)
		var until := t + 7.0
		while t < until:
			arena.call("leash", 1.0 / 120.0)
			await step({})
			lowest[0] = minf(lowest[0], pos().y)
		check(absf(pos().y - center.y) < 1.0 and Vector2(pos().x - center.x, pos().z - center.z).length() < 17.0, "from %s he is back up by himself or fetched (%s)" % [at, pos().snappedf(0.1)])
	check(lowest[0] > -0.5, "without ever going under the world (lowest %.1f)" % lowest[0])
	check(toasts.has("BACK UP THE STEPS: VOSS IS WAITING") and toasts.has("BACK IN THE ARENA"), "and told why %s" % [toasts])
	put(center + Vector3(4, -14.0, 3))
	for i in 60:
		arena.call("leash", 1.0 / 120.0)
		await step({})
	check(pos().y > center.y - 0.5, "whoever is under the world is back on the floor within a second (%.1f)" % pos().y)
	root.get_node("G").disconnect("toast", hear)


## The terrace keeps what the fight does to it, and shows it.
func _the_place() -> void:
	print("the place remembers")
	await _clear()
	_checkpoint(1)
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	await wait(1.0)
	var arena: Node3D = boss.get("arena")
	var scars: RefCounted = arena.get("scars")
	var burnt := func(at: Vector3) -> float:
		var p := Vector2i(((Vector2(at.x - center.x, at.z - center.z) / float(scars.get("half"))) * 0.5 + Vector2(0.5, 0.5)) * 384.0)
		return (scars.get("_soot") as Image).get_pixelv(p).a
	var at: Vector3 = arena.get("couplings")[0]
	check(burnt.call(at) == 0.0, "a clean floor at the start")
	arena.call("break_coupling", 0)
	await wait(1.0)
	check(burnt.call(at) > 0.4, "the cut coupling leaves a burn (%.2f)" % burnt.call(at))
	var dressing: Node3D = arena.get("dressing")
	var cable: MeshInstance3D = dressing.get("_cables")[0][0]
	check(cable.get_instance_shader_parameter("live") == 0.0, "and its cables go dead")
	var down: PackedFloat32Array = dressing.get("_down")
	check(down.size() > 20 and Array(down).all(func(k: float) -> bool: return k == 0.0), "a barrier of %d lengths stands round the ring" % down.size())
	var first: Transform3D = dressing.get("_fence_at")[0]
	dressing.call("smash", first.origin, Vector3.RIGHT)
	await wait(1.0)
	check(absf((dressing.get("_down") as PackedFloat32Array)[0]) >= 1.0, "what drives through it knocks it flat")
	var screens := arena.get_children().filter(func(n: Node) -> bool: return n.get("_view") != null)
	check(screens.size() == 1 and screens[0].get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D).size() == 4, "and four screens show him")


## Nobody stands between the lens and Voss, and nobody talks over anybody.
func _picture_and_voices() -> void:
	print("the picture is his, and so is the word")
	var game: Node = root.get_node("G")
	await _clear()
	_checkpoint(1)
	(load(Boss) as GDScript).call("reset_checkpoint")
	var said: Array = []
	var hear := func(who: String, text: String, _s: float) -> void: said.append([who, text, load("res://ai/ai_util.gd").get("clock")])
	(game.get("subtitle") as Signal).connect(hear)
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	await wait(4.0)
	var told := func(start: String) -> int: return said.filter(func(e: Array) -> bool: return e[0] == "DELLA" and e[1].begins_with(start)).size()
	check(told.call("Three couplings") == 0, "the picture teaches: nobody gives the answers away %s" % [said])
	(load(Boss) as GDScript).call("reset_checkpoint") # whatever of his has really landed meanwhile does not count here
	boss.call("_learn", "ram")
	boss.call("_learn", "coins")
	# read at once: he goes on throwing at a man who stands still, and a real coin would make two
	check((load(Boss) as GDScript).get("_taught").is_empty(), "not for two different blows either")
	boss.call("_learn", "ram")
	await wait(4.0)
	check(told.call("Three couplings") == 1, "caught twice by the same one, Della says what to do %s" % [said])
	check(not said.any(func(e: Array) -> bool: return e[1] in load("res://ai/gangster.gd").BARKS), "his crew does not shout over her")
	var lens := 0
	var line := 0
	var n := 0
	var hidden := 0
	var end := t + 9.0
	while t < end:
		game.set("hp", game.get("max_hp"))
		await step({"move": Vector2(0.5 if fmod(t, 3.0) < 1.5 else -0.5, 1.0)})
		var cam: Camera3D = game.get("camera")
		n += 1
		var sight := pos() - cam.global_position
		var throne := boss.global_position - cam.global_position
		var far := throne.dot(sight.normalized())
		# (not the frames of its charge: that is aimed at him and has to cross him; this is about where it hangs and swings)
		if int(boss.get("_ram")) != 2 and far < sight.length() and far > 0.0 and (throne - sight.normalized() * far).length() < 2.0:
			hidden += 1
		for a: Node3D in crowd.get("actors"):
			if a.get("tag") != "boss_wave" or not a.get("alive") or float(a.get("_fade")) > 0.45:
				continue
			var eye := cam.global_position
			var to_boss: Vector3 = boss.global_position - eye
			to_boss.y = 0.0
			var rel := a.global_position - eye
			rel.y = 0.0
			if rel.length() < 2.0 and rel.dot(-cam.global_basis.z) > 0.0:
				lens += 1
			var along := rel.dot(to_boss.normalized())
			if along > 0.5 and along < to_boss.length() - 1.5 and (rel - to_boss.normalized() * along).length() < 0.8:
				line += 1
	check(crowd.call("count", "boss_wave") > 0, "with a crew on the terrace")
	check(lens <= n * 0.03, "nobody solid looms at the lens (%d of %d frames)" % [lens, n])
	check(hidden <= n * 0.03, "the throne does not hide the skater (%d of %d frames)" % [hidden, n])
	check(line <= n * 0.08, "or stands between it and Voss (%d of %d frames)" % [line, n])
	said.clear()
	boss.set("_threat_next", INF)
	boss.set("shield_down", true)
	boss.call("_knock_down")
	await wait(9.0)
	var threat := said.filter(func(e: Array) -> bool: return e[0] == "VOSS")
	check(threat.size() == 1 and told.call("Leave the circle") == 0, "off his throne he threatens and she leaves the reading to the skater %s" % [said])
	for i in 3:
		boss.call("_learn", "ring")
	await wait(4.0)
	check(told.call("Leave the circle") == 1, "until the ring has had him twice, and then only once %s" % [said])
	said.clear()
	boss.set("_threat_next", 0.0)
	for left: String in ["_voice_left", "_shout_left"]:
		root.get_node("Sfx").set(left, 0.0)
	boss.call("_gloat")
	boss.call("_gloat")
	check(said.size() == 1 and said[0][0] == "VOSS", "he gloats when he lands one, not twice in a row %s" % [said])
	(game.get("subtitle") as Signal).disconnect(hear)
	# the after-images of the last phase are ready before it: new bodies there cost a visible stall
	var stock: Array = load(Boss).get("_ghost_set").duplicate()
	boss.call("_make_ghosts")
	check(stock.size() == 3 and boss.get("_ghosts") == stock, "the after-images were made while loading (%d)" % stock.size())
	# one opening is worth a third of a phase, however hard and often he is hit; a guarded blow is a scratch
	var script: GDScript = load(Boss)
	var owned: Dictionary = game.get("upgrades").duplicate()
	var bites: Array = []
	var opens: Array = []
	var costs: Array = []
	for kit: Array in [[0, 0, 0, 0, 0, 0], [3, 3, 4, 2, 2, 2], [1, 1, 1, 1, 1, 0]]: # nothing, a whole campaign, a careful start
		var k := 0
		for id: String in ["pop", "speed", "balance", "armor", "blaster", "overclock"]:
			game.get("upgrades")[id] = kit[k]
			k += 1
		bites.append(script.call("bite"))
		costs.append(bites[-1] * (1.0 - 0.12 * kit[3])) # what G.damage_player leaves of it
		opens.append(script.call("openings"))
	check(bites[0] < bites[2] and bites[2] < bites[1] and opens == [2.0, 5.0, 3.0], "he fights the man he meets: damage %s, openings %s" % [bites, opens])
	check(costs[1] < costs[2] and costs[2] < costs[0], "but a blow never costs a man with upgrades more than one without %s" % [costs])
	boss.set("phase", 2)
	boss.set("hp", 400.0)
	boss.set("dash_dir", Vector3.FORWARD)
	boss.set("_dash_hit", false)
	boss.call("_crash")
	for i in 6:
		boss.call("take_hit", 75.0, Vector3.FORWARD, "bash")
	var cost: float = 400.0 - boss.get("hp")
	check(cost > 60.0 and cost < 85.0, "an opening costs him a third of the phase (%.0f of 200)" % cost)
	game.set("upgrades", owned)
	boss.call("_set_mode", M_IDLE)
	boss.set("hp", 400.0)
	boss.call("take_hit", 75.0, Vector3.FORWARD, "bash")
	check(400.0 - float(boss.get("hp")) < 7.0, "on his guard he only gets scratched (%.0f)" % (400.0 - float(boss.get("hp"))))
	# the beam hums while it turns and never after, whatever ends it
	var sweep := func() -> void:
		g.set("hp", g.get("max_hp"))
		put(center + Vector3(0, 0.2, 9))
		for i in 300: # he breaks off whatever he does while the skater is on the floor
			if s.get("state") != 6:
				break
			await wait(0.02)
		boss.call("_set_mode", M_LASER)
		boss.set("mode_t", 1.0)
		for i in 600: # the stop on the last blow may still hold the world: wait for his next step, not for a time
			if boss.get("_humming"):
				break
			await wait(0.02)
	boss.set("phase", 3)
	await sweep.call()
	var hummed: bool = boss.get("_humming")
	boss.call("_set_mode", M_IDLE)
	var ended: bool = not boss.get("_humming")
	await sweep.call()
	hummed = hummed and boss.get("_humming")
	var gone := [false]
	boss.tree_exited.connect(func() -> void: gone[0] = not boss.get("_humming"))
	await _clear()
	check(hummed and ended and gone[0], "the beam hums while it turns, and stops with the move or with him %s" % [[hummed, ended, gone[0]]])
	await _clear()
	_checkpoint(1)


func _clear() -> void:
	crowd.call("clear", "")
	await wait(0.2)


func _rules() -> void:
	print("rules")
	var rails: int = city.get("rails").size()
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	await wait(0.2)
	var arena: Node3D = boss.get("arena")
	check(city.get("rails").size() == rails + 2 and arena.get("kickers").size() == 2, "two rails and two kickers appear")
	var third: Vector3 = arena.get("couplings")[2]
	check(arena.get("couplings").size() == 3 and absf(absf(third.x - center.x) - 14.6) < 0.6, "three couplings, one on the terrace ledge %s" % (third - center))
	await wait(3.0)
	check(crowd.call("count", "boss_wave") > 0, "he orders a crew")
	check(absf(boss.global_position.y - center.y - 1.6) < 0.5, "throne deck rides at 1.6 m (%.2f)" % (boss.global_position.y - center.y))
	var away := flat(boss.global_position - pos()).length()
	check(away > 3.0 and away < 10.0, "throne circles the skater (%.1f m)" % away)
	check(boss.call("focus_point").y > boss.global_position.y + 1.5, "focus_point is at his chest")
	var sk: Skeleton3D = boss.get("vis").get("skeleton")
	check(boss.get("_seat") != null and boss.get("_seat").get_parent() == sk, "he sits on his throne")
	boss.call("take_hit", 100.0, Vector3.FORWARD, "bash")
	check(boss.get("hp") == 600.0, "shield: a bash does nothing")
	for i in 20:
		boss.call("take_hit", 14.0, Vector3.FORWARD, "coin")
	check(boss.get("hp") == 500.0, "blaster coins only scratch the shield (hp %.0f)" % boss.get("hp"))
	put(center + Vector3(17.5, 0.2, 0), Vector3.RIGHT)
	await wait(0.2)
	check(flat(pos() - center).length() <= 16.6, "the arena ring holds the skater")
	put(center + Vector3(0, 0.2, 9))
	g.call("bank", 9000, "test")
	check(boss.get("phase") == 1 and boss.get("hp") == 500.0, "no combo skips the couplings")
	# coins first and the couplings after them: the throne still only comes down by the ramps
	for i in 3:
		put(arena.get("couplings")[i] + Vector3.UP * 0.1)
		s.set("state", GRIND)
		boss.call("_couple")
		s.set("state", GROUND)
	check(arena.call("left") == 0 and boss.get("phase") == 1 and boss.get("shield_down") and boss.get("hp") > 400.0, "all three cut after a hail of coins: shield down, throne up (hp %.0f)" % boss.get("hp"))
	await _clear()
	check(city.get("rails").size() == rails, "the fight's rails are taken away")
	_checkpoint(3)
	spawn_boss()
	await wait(0.2)
	check(boss.get("_seat") == null, "and is on his feet after it")
	check(boss.get("phase") == 3 and boss.get("hp") == 200.0, "checkpoint: the fight resumes at phase 3")
	await _clear()
	_checkpoint(1)


## Defects a scout proved in the running game: all of it on the real Crowd, HUD hooks and Sfx.
func _scout() -> void:
	print("scouted defects")
	var sfx := root.get_node("Sfx")
	var juice := root.get_node("Juice")
	var group := func() -> int: return get_nodes_in_group("npcs").filter(func(n: Node) -> bool: return n.get("tag") == "scout").size()
	put(center + Vector3(0, 0.2, 9))
	# enemies are findable by the minimap and the hints for as long as they stand
	var a: Node3D = crowd.call("spawn", "thug", center + Vector3(3, 0.2, 0), {"tag": "scout"})
	var b: Node3D = crowd.call("spawn", "thug", center + Vector3(-3, 0.2, 0), {"tag": "scout"})
	crowd.call("spawn", "thug", center + Vector3(-6, 0.2, 0), {"tag": "scout"})
	check(group.call() == 3, "enemies join the npcs group")
	a.call("take_hit", 500.0, Vector3.UP, "coin")
	check(group.call() == 2, "a downed one leaves it at once")
	crowd.call("notify_gone", b)
	check(group.call() == 1, "so does one who drifts away")
	crowd.call("clear", "scout")
	check(group.call() == 0, "and everybody when the crowd is cleared")
	# music and health bar across a restart
	var bar := [-2.0]
	var hear := func(_title: String, f: float) -> void: bar[0] = f
	g.connect("boss_hp", hear)
	g.set("heat", 0.0)
	sfx.call("music", "cruise")
	spawn_boss()
	check(sfx.get("_track") == "boss" and crowd.get("music_lock") == true, "Voss brings his music")
	await wait(0.3)
	crowd.call("clear", "")
	spawn_boss()
	await wait(1.0)
	check(is_equal_approx(bar[0], 1.0), "his bar survives a restart (%.2f)" % bar[0])
	check(sfx.get("_track") == "boss" and crowd.get("music_lock") == true, "and so does his music")
	await _clear()
	check(bar[0] == -1.0, "the bar goes when he goes")
	check(sfx.get("_track") == "cruise" and crowd.get("music_lock") == false, "leaving the fight brings the old track back (%s)" % sfx.get("_track"))
	var done: Dictionary = g.get("missions_done")
	var had: bool = done.has("m8")
	done["m8"] = true
	var paid: Array[int] = []
	for first: bool in [false, true]:
		if first:
			done.erase("m8")
		spawn_boss()
		await wait(0.1)
		boss.set("phase", 3)
		boss.set("hp", 1.0)
		var purse: int = g.get("money")
		boss.call("_apply", 5.0)
		paid.append(int(g.get("money")) - purse)
		if not first:
			await _clear()
	check(not boss.get("alive") and sfx.get("_track") == "cruise", "and so does beating him")
	check(paid[0] == 0 and paid[1] == 2000, "his $2,000 is paid the first time only (replay, first: %s)" % [paid])
	if had:
		done["m8"] = true
	await _clear()
	spawn_boss()
	await wait(0.1)
	sfx.call("music", "menu")
	await _clear()
	check(sfx.get("_track") == "menu", "quitting to the title keeps the title's music")
	g.disconnect("boss_hp", hear)
	sfx.call("music", "skate")
	# a finisher inside Overclock hands the world back at Overclock's speed
	var combat: Node = main.get("combat")
	(combat.get("_slows") as Dictionary).clear()
	s.set("overclock", true)
	juice.call("set_slow", 0.45, "overclock")
	await combat.call("slowmo", 0.22, 0.1)
	check(is_equal_approx(juice.get("_slow_target"), 0.45), "slow motion in Overclock ends at 0.45 (%.2f)" % juice.get("_slow_target"))
	s.set("overclock", false)
	juice.call("set_slow", 1.0, "overclock")
	await combat.call("slowmo", 0.22, 0.1)
	check(is_equal_approx(juice.get("_slow_target"), 1.0), "and at full speed outside it")
	# a short one inside a long one does not cut it off, and the slower of the two is the one you see
	combat.call("slowmo", 0.22, 0.5)
	await combat.call("slowmo", 0.35, 0.1)
	check(is_equal_approx(juice.get("_slow_target"), 0.22), "a Matador inside a finisher leaves it slow (%.2f)" % juice.get("_slow_target"))
	await create_timer(0.7, true, false, true).timeout
	check(is_equal_approx(juice.get("_slow_target"), 1.0), "and full speed comes back when the longer one ends")
	_checkpoint(3)
	(load(Boss) as GDScript).call("reset_checkpoint")
	check(_checkpoint() == 1, "the checkpoint can be reset for a new game")


## On foot: a gold fist can be turned aside, a mast brought down on him, a rail beside him bites. On the throne his arms
## say what is coming before the floor does.
func _duel_tools() -> void:
	print("the tools of the duel")
	g.set("hp", g.get("max_hp"))
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	var told := {} # attack -> seconds between his arms and the floor
	var up := -1.0
	var end := t + 40.0
	while t < end and told.size() < 3:
		await step()
		g.set("hp", g.get("max_hp"))
		if boss.get("_tell") >= 0:
			if up < 0.0:
				up = t
				check(boss.get("_arms").get("kind") != "" and boss.get("_strip") == null and not boss.get("_aim_ring").visible, "his arms go first (attack %d)" % boss.get("_tell"))
		elif up >= 0.0:
			if not load("res://ai/ai_util.gd").player_down_now(): # knocked down meanwhile: he calls it off, that is no attack
				told[boss.get("attack_i")] = t - up
			up = -1.0
	check(told.size() == 3 and told.values().min() > 0.35, "by %s s" % [told.values()])
	await _clear()
	(load("res://ai/boss.gd") as GDScript).set("checkpoint", 2)
	spawn_boss()
	await wait(0.4)
	# both down at once: a coin already in the air does not win it for a man who lies on the ground
	var life: float = boss.get("hp")
	boss.set("phase", 3)
	boss.set("hp", 2.0)
	g.set("hp", 0.0)
	boss.call("take_hit", 100.0, Vector3.FORWARD, "coin")
	check(boss.get("alive") and boss.get("hp") >= 1.0, "whoever is down first has lost: no coin wins it for him afterwards")
	g.set("hp", g.get("max_hp"))
	boss.set("phase", 2)
	boss.set("hp", life)
	var arena: Node3D = boss.get("arena")
	for what: String in ["parry", "late", "lamp", "rail", "wheel", "slam", "far"]:
		g.set("hp", g.get("max_hp"))
		boss.call("_set_mode", M_IDLE)
		boss.set("mode_t", -9.0)
		boss.global_position = center
		put(center + Vector3(0, 0.2, 2.2))
		await step()
		var hp: float = boss.get("hp")
		match what:
			"parry", "late":
				boss.set("attack_i", 0)
				boss.call("_next_attack", pos())
				check(boss.get("mode") == 9, "his fists")
				while boss.get("mode") == 9 and float(boss.get("mode_t")) < (0.62 if what == "parry" else 0.9):
					put(boss.global_position + Vector3(0, 0.2, 2.0))
					await step()
				if what == "parry":
					check(boss.call("gold"), "gold just before the first one lands")
					s.emit_signal("attacked")
					await step()
					check(boss.get("mode") == 7 and boss.get("_window") > 5.0, "a swing then turns it aside and he stands open for %.0f" % boss.get("_window"))
				else:
					check(boss.get("mode") == 9 and not boss.call("gold"), "right after it no swing helps")
			"lamp":
				var mast: Node3D = arena.masts[0]
				boss.global_position = mast.global_position + (center - mast.global_position).normalized() * 3.5
				boss.global_position.y = center.y
				boss.set("mode_t", -9.0)
				put(mast.global_position + (mast.global_position - center).normalized() * 1.2 + Vector3.UP * 0.2)
				mast.bash(pos(), Vector3.FORWARD)
				var stop := t + 1.0
				while t < stop and boss.get("mode") != 7:
					await step()
				check(boss.get("mode") == 7 and mast.down, "a mast brought down on him opens him (%.0f)" % boss.get("_window"))
			"rail":
				var rail: Rail = arena.rails[0]
				var at: Vector3 = rail.sample(rail.length * 0.5)
				boss.global_position = at + (center - at).normalized() * 3.0
				boss.global_position.y = center.y
				boss.set("mode_t", -9.0)
				put(at + Vector3.UP * 0.1)
				s.set("state", 2)
				boss.call("_foot_phase", 0.01, at)
				check(boss.get("mode") == 7, "grinding right beside him shocks him")
				s.set("state", 0)
			"wheel":
				# the terrace's own low rails round the middle of the disc, where he usually is
				var low: Array = city.get("rails").filter(func(r: Rail) -> bool: return not r in arena.rails and flat(r.sample(r.length * 0.5) - center).length() < 8.0)
				check(low.size() == 3, "three low rails round the middle (%d)" % low.size())
				var on: Vector3 = low[0].sample(low[0].length * 0.5)
				boss.global_position = on + flat(center - on).normalized() * 2.5
				boss.global_position.y = center.y
				boss.set("mode_t", -9.0)
				boss.set("_rail_ready", 0.0)
				put(on + Vector3.UP * 0.1)
				s.set("state", GRIND)
				boss.call("_foot_phase", 0.01, on)
				check(boss.get("mode") == 7, "a grind on one of them bites him as well")
				s.set("state", GROUND)
			"slam":
				boss.global_position = center + Vector3(6, 0, 2)
				put(center + Vector3(6, 0.2, 7))
				boss.set("_rang", false) # his opening ring may have come by now (he waits until nobody talks): it stands in for this one
				boss.set("attack_i", 1)
				boss.call("_next_attack", pos())
				check(boss.get("mode") == 3, "close by he pounds the floor")
				var stop := t + 2.0
				while t < stop and boss.get("mode") != 4:
					await step()
				await step()
				var ring: Node3D = boss.get("_ring")
				check(boss.get("mode") == 4 and flat(ring.global_position - boss.global_position).length() < 0.1, "and the shock runs out from him, not from the middle")
			"far":
				boss.global_position = center + Vector3(-11, 0, 0)
				put(center + Vector3(5, 0.2, 0))
				boss.set("attack_i", 1) # the slam would be next
				boss.call("_next_attack", pos())
				check(boss.get("mode") == 9, "from far off he comes instead of pounding the floor")
				var near := 99.0
				var stop := t + 1.6
				while t < stop:
					await step()
					near = minf(near, boss.global_position.distance_to(pos()))
				boss.call("_set_mode", M_IDLE)
				boss.set("mode_t", -9.0)
				boss.global_position = center + Vector3(-11, 0, 0)
				put(center + Vector3(5, 0.2, 0))
				boss.set("attack_i", 4)
				boss.call("_next_attack", pos())
				check(boss.get("mode") == 3, "but not twice running: the shockwave is always part of the duel")
				check(near < 3.3, "and sixteen metres are gone in one attack (%.1f m)" % near)
	await _clear()
	(load("res://ai/boss.gd") as GDScript).call("reset_checkpoint")


## A rail under current is a danger to roll over and a weapon to grind; the first blow of an opening is the big one.
func _current_and_payoff() -> void:
	print("live rails and the big hit")
	(load(Boss) as GDScript).set("checkpoint", 2)
	g.set("hp", g.get("max_hp"))
	put(center + Vector3(0, 0.2, 12))
	spawn_boss()
	await wait(0.4)
	boss.set("_ring_first", false)
	var arena: Node3D = boss.get("arena")
	for i in 900:
		arena.call("current", 1.0 / 60.0, 1)
		if arena.get("current_live"):
			break
	check(arena.get("current_live") and arena.get("hot_rails").size() == 1, "one of the low rails takes current")
	var rail: Rail = arena.get("hot_rails")[0]
	var on: Vector3 = rail.sample(rail.length * 0.5)
	var far: Vector3 = on + flat(center - on).normalized() * 8.0
	far.y = center.y
	for how: int in [GROUND, GRIND]:
		boss.call("_set_mode", M_IDLE)
		boss.set("_rail_ready", 0.0)
		boss.set("_rail_hurt", 0.0)
		boss.global_position = far
		for i in 600: # past the mercy that follows whatever hit him last
			if load("res://ai/ai_util.gd").can_hurt() and s.get("state") != 6:
				break
			await wait(0.02)
		g.set("hp", g.get("max_hp"))
		put(Vector3(on.x, center.y + 0.05, on.z))
		await step()
		boss.set("_rail_hurt", 0.0)
		boss.set("_rail_ready", 0.0)
		g.set("hp", g.get("max_hp"))
		s.set("state", how)
		var at := Vector3(on.x, center.y + (0.05 if how == GROUND else on.y - center.y + 0.1), on.z)
		boss.call("_rails_step", 0.0, at, at.distance_to(far), false)
		if how == GROUND:
			check(float(g.get("hp")) < float(g.get("max_hp")) and boss.get("mode") != M_STUNNED, "rolling over it bites the skater (%.0f left)" % g.get("hp"))
		else:
			check(boss.get("mode") == M_STUNNED and g.get("hp") == g.get("max_hp"), "grinding it throws the current into him from 8 m")
		s.set("state", GROUND)
	boss.call("_set_mode", M_IDLE)
	boss.set("hp", 400.0)
	boss.set("dash_dir", Vector3.FORWARD)
	boss.set("_dash_hit", false)
	boss.call("_crash")
	var window: float = boss.get("_window")
	boss.call("take_hit", 5.0, Vector3.FORWARD, "bash")
	check(400.0 - float(boss.get("hp")) >= window * 0.64, "the first blow of an opening takes most of it (%.0f of %.0f)" % [400.0 - float(boss.get("hp")), window])
	await _clear()
	(load(Boss) as GDScript).call("reset_checkpoint")


## Under the flying throne the skater sees through it by holes, not by glass: glass has no depth, and its surfaces
## changed places from frame to frame.
func _throne_gives_way() -> void:
	print("the throne over the skater")
	(load(Boss) as GDScript).set("checkpoint", 1)
	g.set("hp", g.get("max_hp"))
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	await wait(0.6)
	var near := get_nodes_in_group("crowd_stand").filter(func(st: Node3D) -> bool: return st.global_position.distance_to(center) < 40.0)
	check(near.size() >= 2 and near.all(func(st: Node3D) -> bool: return not st.visible and st.find_children("*", "CollisionShape3D", true, false).all(func(c: CollisionShape3D) -> bool: return c.disabled)), "no stand of the crowd is in the way of the fight (%d)" % near.size())
	var parts: Array = boss.get("_hull_parts")
	var solid := func() -> bool: return parts.all(func(m: MeshInstance3D) -> bool: return m.transparency == 0.0)
	var gap := func() -> float:
		var skin := parts[0].get_active_material(0) as BaseMaterial3D
		return smoothstep(skin.distance_fade_min_distance, skin.distance_fade_max_distance, 8.0) if skin.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER else -1.0
	var own := func() -> bool: return parts.all(func(m: MeshInstance3D) -> bool: return (m.get_active_material(0) as BaseMaterial3D).distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_DISABLED)
	check(own.call(), "whole, it wears its own materials")
	for i in 40:
		put(Vector3(boss.global_position.x, center.y + 0.2, boss.global_position.z))
		await step()
		await process_frame
	check(boss.get("_hull") > 0.55 and solid.call() and absf(float(gap.call()) - 0.4) < 0.02, "over him it gives way in holes and stays solid (%.2f stays)" % gap.call())
	for i in 40:
		put(boss.global_position + Vector3(7, -1.4, 0))
		await step()
		await process_frame
	check(solid.call() and own.call(), "and is whole again once he is clear")
	await _clear()
	put(Vector3(0, 0.2, 40))
	await wait(1.5)
	check(near.all(func(st: Node3D) -> bool: return st.visible and st.find_children("*", "CollisionShape3D", true, false).all(func(c: CollisionShape3D) -> bool: return not c.disabled)), "and the stands are back once it is over and he is away")
	(load(Boss) as GDScript).call("reset_checkpoint")


## Phase 1 must punish somebody who only cruises: round the ring at speed, never dodging, for 30 s.
func _cruiser_is_hit() -> void:
	print("cruising in phase 1")
	g.set("hp", g.get("max_hp"))
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	var hits := 0
	var culprits := {}
	var rams := false
	var last: float = g.get("hp")
	var end := t + 30.0
	while t < end:
		var v := {}
		steer(v, center + flat(pos() - center).normalized().rotated(Vector3.UP, 0.7) * 8.0)
		await step(v)
		rams = rams or int(boss.get("_ram")) == 2
		if float(g.get("hp")) < last - 1.0:
			hits += 1
			culprits[g.get("last_hit_by")] = true
			g.set("hp", g.get("max_hp"))
		last = g.get("hp")
	check(hits >= 2, "riding in circles is no answer to the throne (%d hits in 30 s)" % hits)
	check(rams, "and the throne rams")
	check(culprits.has("Baron Voss") and not culprits.has(""), "every blow has a name on it %s" % [culprits.keys()])
	await _clear()


## Stand in the arena and press nothing.
func _idle_loses() -> void:
	print("doing nothing")
	g.set("hp", g.get("max_hp"))
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	downs = 0
	var began := t
	while downs == 0 and t - began < 120.0:
		await step()
	check(downs == 1, "a player who does nothing loses (%.0f s, boss hp %.0f)" % [t - began, boss.get("hp")])
	check(_checkpoint() == 1, "died in phase 1: checkpoint 1")
	await create_timer(1.5, true, false, true).timeout
	main.call("_respawn")
	await wait(0.3)


func _bot_wins() -> void:
	print("the bot fights")
	var won := [false]
	crowd.connect("boss_defeated", func() -> void: won[0] = true)
	g.set("hp", g.get("max_hp"))
	g.set("special", 0.0)
	put(center + Vector3(0, 0.2, 12))
	spawn_boss()
	downs = 0
	var began := t
	var phase := 1
	var seen := {}
	var cut := 0
	var bombs := false
	var limo := false
	var next_log := t
	var arena: Node3D = boss.get("arena")
	var hurt := {1: 0.0, 2: 0.0, 3: 0.0}
	var last_hp: float = g.get("hp")
	var idle := 0.0
	var limp := 0.0 # on foot and doing nothing you could see, open or not
	var limpest := 0.0
	var dull := 0.0 # longest time on foot without an attack
	var away := 0.0
	var duel := 0
	var was := t
	var quiet := 0.0 # neither of them doing anything
	var longest := 0.0
	var press := [t]
	for sig: String in ["attacked", "blasted"]:
		s.connect(sig, func() -> void: press[0] = t)
	var duels := "" # every attack of the second phase and how far off he was: says why one of them never ran
	var turn := -1
	var rings := 0 # most circles and paths on the floor at once
	while not won[0] and t - began < 240.0:
		await step(think())
		if not is_instance_valid(boss) or not boss.get("alive"):
			continue
		var now: int = boss.get("phase")
		var his: bool = not boss.get("mode") in [M_IDLE, 7, 12, 1, 0] or boss.get("_tell") >= 0 or boss.get("_ram") > 0 or boss.get("_aim_t") > 0.0 or boss.get("_bombs").any(func(b: Dictionary) -> bool: return float(b.t) >= 0.0)
		quiet = 0.0 if his or t - press[0] < 0.2 or s.get("state") in [2, 6] else quiet + t - was
		longest = maxf(longest, quiet)
		var passive: bool = now > 1 and (boss.get("mode") == M_IDLE or boss.get("mode") == M_STUNNED and boss.get("_arms").get("kind") == "") and s.get("state") != 6
		limp = limp + t - was if passive else 0.0
		limpest = maxf(limpest, limp)
		if now > 1 and s.get("state") != 6:
			idle = idle + t - was if boss.get("mode") == M_IDLE else 0.0
			dull = maxf(dull, idle)
			away += pos().distance_to(boss.global_position)
			duel += 1
			var floor_ := [boss.get("_swipe_ring"), boss.get("_gold_ring"), boss.get("_strip"), boss.get("_limo_strip")]
			for b: Dictionary in boss.get("_bombs"):
				floor_.append(b.arc)
			var lit := floor_.filter(func(n: Variant) -> bool: return is_instance_valid(n) and (n as Node3D).visible).size()
			if lit > maxi(rings, 2):
				print("      %d warnings at %.1f s: phase %d mode %d, on the floor %s" % [lit, t - began, now, boss.get("mode"), floor_.map(func(n: Variant) -> bool: return is_instance_valid(n) and (n as Node3D).visible)])
			rings = maxi(rings, floor_.filter(func(n: Variant) -> bool: return is_instance_valid(n) and (n as Node3D).visible).size())
		else:
			idle = 0.0
		was = t
		hurt[now] += maxf(0.0, last_hp - float(g.get("hp")))
		last_hp = g.get("hp")
		seen["%d:%d" % [now, boss.get("mode")]] = true
		if now == 2 and boss.get("attack_i") != turn:
			turn = boss.get("attack_i")
			duels += " %d@%.1f" % [boss.get("mode"), pos().distance_to(boss.global_position)]
		limo = limo or float(boss.get("limo_p")) > 1.2
		for b: Dictionary in boss.get("_bombs"):
			bombs = bombs or float(b.t) >= 0.0
		if now == 1:
			cut = 3 - int(arena.call("left"))
		if now != phase:
			phase = now
			print("      phase %d at %.0f s, player hp %.0f, couplings cut %d" % [now, t - began, g.get("hp"), cut])
		if t >= next_log:
			next_log += 10.0
			print("      %3.0f s  phase %d mode %d boss %.0f player %.0f at %s state %d" % [t - began, now, boss.get("mode"), boss.get("hp"), g.get("hp"), (pos() - center).snappedf(0.1), s.get("state")])
		if downs > 0:
			downs = 0
			print("      bot went down in phase %d at %.0f s: retrying from the checkpoint" % [phase, t - began])
			var at := _checkpoint()
			await create_timer(1.5, true, false, true).timeout
			main.call("_respawn")
			await wait(0.3)
			put(center + Vector3(0, 0.2, 12))
			spawn_boss()
			arena = boss.get("arena")
			check(boss.get("phase") == at, "retry starts at phase %d" % at)
	var took := t - began
	check(cut == 3, "all three couplings ground for real")
	check(phase == 3, "reached phase 3")
	print("      damage taken by phase: %s" % hurt)
	check(dull < 1.0, "on foot he never waits a second between attacks (%.2f s at most, %.1f m away on average)" % [dull, away / maxi(1, duel)])
	check(limpest < 2.0, "and open or not, never two seconds without a move of his own (%.2f s)" % limpest)
	check(longest < 4.0, "never four seconds without either of them doing something (%.1f s)" % longest)
	check(rings in [1, 2], "and never more than two warnings on the floor (%d)" % rings)
	check(hurt[1] + hurt[2] > 0.0, "a bot that reads him still gets hit before phase 3")
	check(bombs, "phase 1: exploding coins were thrown")
	check(seen.has("2:9") and seen.has("2:4") and seen.has("2:7"), "phase 2: combo, shockwave and the open charge all ran (%s )" % duels)
	check(seen.has("3:8") and limo, "phase 3: lasers and the limo ran")
	check(won[0] and took < 240.0, "the bot beats Voss in %.0f simulated s" % took)
	await wait(2.0)


## Fired at without a pause from the start of the last phase, wherever the skater is and whatever happens to him: the
## beams and the limo come all the same, both soon, and then he can be beaten.
## Open means in sight: the pillar he ran into is gone. And a beam that goes through the skater in the picture without
## hurting him says why.
func _open_and_harmless() -> void:
	print("open and in sight, harmless and said so")
	await _clear()
	_checkpoint(1)
	g.set("hp", g.get("max_hp"))
	s.set("state", GROUND)
	put(center + Vector3(0, 0.2, 9))
	spawn_boss()
	await wait(1.0)
	boss.call("_resume", 2)
	boss.set("_ring_first", false)
	await wait(1.0)
	var arena: Node3D = boss.get("arena")
	var cam := root.get_camera_3d()
	var toward := cam.global_position - boss.global_position
	toward = Vector3(toward.x, 0, toward.z).normalized()
	arena.call("raise_pillar", Vector3(boss.global_position.x, center.y, boss.global_position.z) + toward * 1.3)
	await wait(0.6)
	boss.call("_crash")
	await wait(0.1)
	var pillar: Variant = arena.get("pillar")
	check(boss.get("mode") == M_STUNNED and (not is_instance_valid(pillar) or not (pillar as Node3D).visible), "he is open and no pillar stands between the lens and him")
	await create_timer(1.0, true, false, true).timeout # on the clock on the wall, as the player sees it
	check(get_nodes_in_group("pillar_rubble").is_empty(), "and its rubble is gone within the second")

	await _clear()
	_checkpoint(1)
	g.set("hp", g.get("max_hp"))
	s.set("state", GROUND)
	var at := center + Vector3(0, 0.2, 9)
	put(at)
	spawn_boss()
	boss.set("_attack_t", 60.0)
	boss.set("_lob_cd", 60.0)
	await wait(1.5)
	var combat := get_first_node_in_group("combat")
	cam = root.get_camera_3d()
	var chest := pos() + Vector3.UP * 0.9
	# across the line of sight, a metre and more behind him: through his waist in the picture, nowhere near him
	var behind := cam.global_position.lerp(chest, 1.22)
	var right := cam.global_basis.x
	var hp: float = g.get("hp")
	combat.call("fire_enemy", behind - right * 3.0 + right.cross(Vector3.UP) * 0.01, behind + right * 6.0, 6.0, 26.0, Color("ff2e88"), "test")
	var said := ""
	for i in 40:
		await step()
		var word: Variant = boss.get("_safe_word")
		if word is Label3D and (word as Label3D).visible:
			said = (word as Label3D).text
	check(said == "DODGED" and g.get("hp") == hp, "a tracer across him that misses says so (%s)" % said)

	await wait(1.2)
	boss.call("_resume", 3)
	boss.set("_show_on", false)
	put(at)
	await wait(1.2)
	boss.call("_set_mode", M_LASER)
	boss.set("sweep_high", false)
	boss.set("mode_t", 1.5)
	boss.set("_safe_rest", 0.0)
	var a: float = boss.get("sweep") + 1.5 / 120.0
	var over := Vector3(boss.global_position.x + cos(a) * 5.0, center.y + 1.0, boss.global_position.z + sin(a) * 5.0)
	hp = g.get("hp")
	boss.call("_laser_sweep", 1.0 / 120.0, over)
	var word: Variant = boss.get("_safe_word")
	said = (word as Label3D).text if word is Label3D and (word as Label3D).visible else ""
	check(said == "JUMPED" and g.get("hp") == hp, "a blade he is over says so (%s)" % said)


func _last_stand() -> void:
	print("the last phase cannot be held off")
	var shakes := [0]
	var hear := func(what: String, _k: String) -> void:
		if what == "HE SHAKES IT OFF":
			shakes[0] += 1
	g.connect("toast", hear)
	for where: String in ["middle", "edge", "falling", "rail", "stunned", "back"]:
		await _clear()
		g.set("hp", g.get("max_hp"))
		s.set("state", GROUND)
		var at := center + Vector3(0, 0.2, 14.0 if where == "edge" else 6.0)
		put(at)
		_checkpoint(3)
		spawn_boss()
		shakes[0] = 0
		if where == "back": # beaten in the middle of it, and from the checkpoint once more
			await wait(1.2)
			g.set("hp", 0.0)
			g.emit_signal("player_down")
			await create_timer(1.5, true, false, true).timeout
			main.call("_respawn")
			await wait(0.3)
			await _clear()
			put(at)
			g.set("hp", g.get("max_hp"))
			spawn_boss()
			shakes[0] = 0
		check(boss.get("phase") == 3, "%s: the last phase" % where)
		var began := t
		var beams := -1.0
		var limo := -1.0
		var shot := 0.0
		while t - began < 20.0 and is_instance_valid(boss) and boss.get("alive"):
			g.set("hp", g.get("max_hp"))
			match where:
				"falling":
					if s.get("state") != 6:
						s.call("force_bail", "test")
				"rail":
					s.set("state", GRIND) # for as long as he looks: right beside him
					boss.call("_foot_phase", 0.0001, boss.global_position + Vector3(2.5, 0.0, 0.0))
					s.set("state", GROUND)
				"stunned":
					boss.call("_mast_down", boss.global_position - Vector3(2, 0, 0), boss.global_position + Vector3(2, 0, 0))
			if t >= shot:
				shot = t + 0.15
				boss.call("take_hit", 60.0, Vector3(2, 2, 2), "coin")
			await step()
			if not is_instance_valid(boss) or not boss.get("alive"):
				break
			if beams < 0.0 and boss.get("mode") == M_LASER and float(boss.get("mode_t")) >= 1.5:
				beams = t - began
			if limo < 0.0 and float(boss.get("limo_p")) > 1.8:
				limo = t - began
		var took := t - began
		check(beams > 0.0 and limo > 0.0 and maxf(beams, limo) < 8.0, "%s: his beams (%.1f s) and the limo (%.1f s) come through" % [where, beams, limo])
		check(took < 15.0, "%s: and then he goes down (%.1f s)" % [where, took])
		check(shakes[0] <= 1, "%s: he says once that he shakes it off (%d)" % [where, shakes[0]])
	s.set("state", GROUND)
	g.disconnect("toast", hear)
	await _clear()
	(load(Boss) as GDScript).call("reset_checkpoint")
