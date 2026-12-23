extends SceneTree
## The rehearsal behind the loading screen (core/rehearsal.gd) must leave nothing behind: no score, money, heat,
## sound, toast, body, slow motion or save.
## godot --headless --fixed-fps 120 --path . --script res://tests/test_rehearsal.gd

var failures := 0


func check(ok: bool, what: String) -> void:
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
	failures += 0 if ok else 1


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	OS.set_environment("NG_REHEARSE", "1")
	_run.call_deferred()


func _state(g: Node) -> Dictionary:
	var out := {}
	for p: Dictionary in g.get_property_list():
		if int(p.usage) & PROPERTY_USAGE_SCRIPT_VARIABLE and not p.name in ["player", "city", "camera", "state"]:
			out[p.name] = str(g.get(p.name))
	return out


func _run() -> void:
	await process_frame
	var g := root.get_node("G")
	var sfx := root.get_node("Sfx")
	g.set("save_enabled", true) # as in a player's game; the rehearsal has to switch it off itself
	g.set("money", 777)
	g.set("total_score", 12345)
	g.set("best_combo", 999)
	g.set("missions_done", {"m1": true})
	g.set("collectibles", {"logos": {"3": true}, "rep": 2})
	(g.get("turf") as Dictionary)["Razorback Yard"] = 0.25
	var before := _state(g)
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	var saw := {"stage": false, "save": false, "loud": false, "downed": 0, "boss": false, "clock": false, "cops": 0}
	g.connect("enemy_downed", func(_k: String, _p: Vector3) -> void: saw.downed += 1)
	g.connect("boss_hp", func(_t: String, f: float) -> void: saw.boss = saw.boss or f > 0.0)
	g.connect("overclock_changed", func(on: bool) -> void: saw.clock = saw.clock or on)
	var bar := 0.0
	var backwards := false
	var tips := {}
	var frames := 0
	while not main.get("ready_to_play") and frames < 20000:
		await process_frame
		frames += 1
		var loader: Node = main.get("menus").get("loader") if main.get("menus") else null
		if loader:
			backwards = backwards or float(loader.get("target")) < bar - 0.001
			bar = loader.get("target")
			tips[loader.get("tip")] = true
		if main.get("combat") != null and main.get("missions") == null and g.get("state") == "play":
			saw.stage = true
			saw.save = saw.save or g.get("save_enabled")
			saw.loud = saw.loud or not AudioServer.is_bus_mute(0)
			saw.cops = maxi(saw.cops, (main.get("traffic").call("cops") as Array).size())
	check(main.get("ready_to_play"), "loading finishes (%d frames)" % frames)
	check(saw.stage and saw.downed >= 3 and saw.boss and saw.clock and saw.cops == 2, "it really played a fight, Voss, Overclock and police: %s" % saw)
	check(not saw.save, "nothing could be saved during it")
	check(not saw.loud, "nothing could be heard")
	check(not backwards and bar >= 0.9 and tips.size() >= 5, "the bar only moves forward, with changing tips (%d)" % tips.size())
	g.set("save_enabled", false)
	var after := _state(g)
	for k: String in before:
		if not k in ["save_enabled", "settings"]: # the menus add their own defaults to the settings
			check(before[k] == after[k], "G.%s is as it was: %s / %s" % [k, before[k], after[k]])
	check(g.get("settings").quality == 2 and g.get("settings").sfx == 0.9, "the settings are the player's")
	var crowd: Node = main.get("crowd")
	var skater: Node = main.get("skater")
	var hud: Node = main.get("hud")
	check((crowd.get("actors") as Array).all(func(a: Node) -> bool: return not a.get("tag") in ["warm", "rehearsal"] and a.get("kind") != "boss"), "none of its people are left")
	check((main.get("traffic").call("cops") as Array).is_empty(), "no police car is left")
	check(not crowd.get("music_lock") and str(sfx.get("_track")) == "menu", "the title track plays: %s" % sfx.get("_track"))
	check(not AudioServer.is_bus_mute(0), "sound is on again")
	check(not (sfx.get("_voice") as AudioStreamPlayer).playing and not (sfx.get("_voice_3d") as AudioStreamPlayer3D).playing, "nobody is still talking")
	check((skater.get("tricks") as Object).call("active") == false and not skater.get("overclock") and not skater.get("use_virtual_input"), "the skater stands there with an empty line and the player's own controls")
	check((hud.get("toasts") as Array).is_empty() and (hud.get("toast") as Dictionary).is_empty() and float(hud.get("boss_frac")) < 0.0 and int(hud.get("money_shown")) == 777, "a clean HUD")
	check(main.get("missions").get("active") == "" and main.get("missions").get("legends").get("active") < 0, "no mission or line is running")
	check((load("res://ai/boss.gd") as GDScript).get("checkpoint") == 1, "Voss starts from the throne")
	await create_timer(2.0, true, false, true).timeout
	check(Engine.time_scale == 1.0 and root.get_node("Juice").get("trauma") == 0.0, "no slow motion or shake left, two seconds on")
	check(_state(g).money == before.money and g.get("heat") == 0.0, "and still nothing earned")
	print("test_rehearsal: %d failure(s)" % failures)
	quit(1 if failures else 0)
