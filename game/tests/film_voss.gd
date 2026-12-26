extends "res://tests/play_boss.gd"
## The whole Voss fight as a player sees it, forty seconds, every attack called in turn (the game's own camera and HUD).
##   SCRIPT=res://tests/film_voss.gd LIMIT=600 m5film.sh <tree> out.mp4 voss 1
## Prints "FILM at=<seconds> <what>" so stills can be cut from it.

var _cut := 0


func _run() -> void:
	if not await boot():
		quit(1)
		return
	put(center + Vector3(0, 0.2, 12))
	spawn_boss()
	await _live(1.2)
	_cut = Engine.get_process_frames()
	print("FILM cut=%.3f" % (_cut / 60.0))
	# the throne: its crew, the coins, the gun and the ram
	await _call("coins", func() -> void: _tell_him(1), 2.4)
	await _call("shots", func() -> void: _tell_him(2), 3.4)
	await _call("ram", func() -> void: _tell_him(3), 2.6)
	await _call("crew", func() -> void:
		boss.set("_crew_t", 0.0)
		_tell_him(0), 1.6)
	await _call("cut", func() -> void:
		var arena: Node3D = boss.get("arena")
		for i in 3:
			arena.call("break_coupling", i)
		boss.call("_drop_shield"), 2.2)
	# the knock down and the duel
	await _call("down", func() -> void: boss.call("_apply", 600.0), 3.6)
	await _call("slam", func() -> void:
		boss.set("_ring_first", false)
		_next(2), 3.0)
	await _call("charge", func() -> void: _next(0), 3.8)
	await _call("combo", func() -> void:
		_near(4.0)
		_next(1), 2.8)
	await _call("grab", func() -> void:
		_near(5.0)
		boss.call("_set_mode", 10), 2.0)
	# everything burns
	await _call("burns", func() -> void:
		boss.set("hp", 201.0)
		boss.call("_apply", 1.0), 1.0)
	await _call("low", func() -> void:
		boss.set("_high_next", false)
		boss.set("_show_on", false)
		_near(7.0)
		_next(0), 3.6)
	await _call("high", func() -> void:
		boss.set("_high_next", true)
		_next(4), 3.4)
	await _call("limo", func() -> void:
		boss.call("_end_limo")
		boss.set("limo_t", 0.05), 2.6)
	await _call("finish", func() -> void:
		boss.set("_show_on", false)
		boss.set("_warned_finish", true)
		boss.set("hp", 1.0)
		boss.call("_set_mode", 7)
		boss.call("take_hit", 9999.0, Vector3.ZERO, "coin")
		boss.call("_apply", 9999.0), 2.6)
	print("FILM done=%.2f" % ((Engine.get_process_frames() - _cut) / 60.0))
	quit()


func _live(seconds: float) -> void:
	var end := t + seconds
	while t < end:
		g.set("hp", g.get("max_hp"))
		await step(think())


## Start something of his and watch it out. Nothing else of his starts meanwhile.
func _call(what: String, start: Callable, seconds: float) -> void:
	print("FILM at=%.2f %s" % [(Engine.get_process_frames() - _cut) / 60.0, what])
	if is_instance_valid(boss) and boss.get("alive"):
		start.call()
	var end := t + seconds
	while t < end:
		g.set("hp", g.get("max_hp"))
		if is_instance_valid(boss) and boss.get("alive"):
			boss.set("_attack_t", 9.0)
			boss.set("_crew_t", 9.0)
			if what != "coins":
				boss.set("_lob_cd", 9.0)
		await step(think())


func _tell_him(pick: int) -> void:
	boss.set("_tell", pick)
	boss.set("_tell_t", 0.45)
	(boss.get("_arms") as Node).call("show_", ["crew", "coins", "aim", "ram"][pick])
	if pick == 1:
		boss.set("_lob_cd", 0.45)


## Attack number `i` of his order, now.
func _next(i: int) -> void:
	boss.set("attack_i", i - 1)
	boss.set("_rang", false)
	boss.call("_next_attack", pos())


## He stands `far` metres from the skater, toward the middle.
func _near(far: float) -> void:
	var to := center - pos()
	to.y = 0.0
	var way := to.normalized() if to.length() > 1.0 else Vector3.FORWARD
	var at := center + (pos() + way * far - center).limit_length(13.0)
	boss.global_position = Vector3(at.x, center.y, at.z)
	boss.reset_physics_interpolation()
