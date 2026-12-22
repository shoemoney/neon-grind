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
	Engine.time_scale = SPEED
	Engine.physics_ticks_per_second = int(120 * SPEED)
	Engine.max_physics_steps_per_frame = 4
	await _rules()
	await _scout()
	await _cruiser_is_hit()
	await _idle_loses()
	await _bot_wins()
	print("test_boss: %d failure(s), %.0f s wall" % [fails, Time.get_ticks_msec() / 1000.0])
	main.queue_free()
	await process_frame
	quit(1 if fails > 0 else 0)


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
	spawn_boss()
	await wait(0.1)
	boss.set("phase", 3)
	boss.set("hp", 1.0)
	boss.call("_apply", 5.0)
	check(not boss.get("alive") and sfx.get("_track") == "cruise", "and so does beating him")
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
	s.set("overclock", true)
	await combat.call("slowmo", 0.22, 0.1)
	check(is_equal_approx(juice.get("_slow_target"), 0.45), "slow motion in Overclock ends at 0.45 (%.2f)" % juice.get("_slow_target"))
	s.set("overclock", false)
	await combat.call("slowmo", 0.22, 0.1)
	check(is_equal_approx(juice.get("_slow_target"), 1.0), "and at full speed outside it")
	_checkpoint(3)
	(load(Boss) as GDScript).call("reset_checkpoint")
	check(_checkpoint() == 1, "the checkpoint can be reset for a new game")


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
	while not won[0] and t - began < 240.0:
		await step(think())
		if not is_instance_valid(boss) or not boss.get("alive"):
			continue
		var now: int = boss.get("phase")
		hurt[now] += maxf(0.0, last_hp - float(g.get("hp")))
		last_hp = g.get("hp")
		seen["%d:%d" % [now, boss.get("mode")]] = true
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
	check(hurt[1] + hurt[2] > 0.0, "a bot that reads him still gets hit before phase 3")
	check(bombs, "phase 1: exploding coins were thrown")
	check(seen.has("2:9") and seen.has("2:4") and seen.has("2:7"), "phase 2: combo, shockwave and the open charge all ran")
	check(seen.has("3:8") and limo, "phase 3: lasers and the limo ran")
	check(won[0] and took < 240.0, "the bot beats Voss in %.0f simulated s" % took)
	await wait(2.0)
