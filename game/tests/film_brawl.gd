extends "res://tests/play_boss.gd"
## A street brawl as the player has it, chase camera: eight of the gang (a brute and a thrower among them) and three of Nova in
## the yard. He stands off and watches them, rolls through them hitting what he meets, stands off again.
##   SCRIPT=res://tests/film_brawl.gd tools/film.sh /abs/brawl.mp4 yard 50
## Prints which paired moves ran.

var _pairs_seen := 0


func _run() -> void:
	if not await boot():
		quit(1)
		return
	var secs := float(OS.get_environment("SECS")) if OS.has_environment("SECS") else 50.0
	var yard: Vector3 = city.get("marks")["yard"]
	var combat: Node = main.get("combat")
	combat.set("police_enabled", false)
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.set("scenes", false)
	crowd.call("clear", "")
	put(yard + Vector3(0, 0.2, 9.0), Vector3.FORWARD)
	await wait(1.0)
	var kinds := ["", "", "brute", "", "pistol", "", "", ""]
	for i in 8:
		var a := i * TAU / 8.0
		crowd.call("spawn", "thug", yard + Vector3(sin(a) * 4.0, 0.2, cos(a) * 3.0), {"tag": "ambient", "variant": kinds[i]})
	for i in 3:
		crowd.call("spawn", "enforcer", yard + Vector3((i - 1) * 4.0, 0.2, -5.5), {"tag": "police"})
	for m: Node3D in crowd.get("actors").duplicate():
		if m.has_method("alert"):
			m.call("alert", false)
	g.set("heat", 2.0)
	var cut := Engine.get_process_frames()
	print("FILM cut=%.3f" % (cut / 60.0))
	var from := t
	var swung := 0.0
	var said := 0.0
	while t - from < secs:
		g.set("heat", 2.0)
		g.set("hp", g.get("max_hp"))
		var now := t - from
		var v := {}
		var foe: Node3D = null
		var best := 99.0
		var mid := Vector3.ZERO
		var n := 0
		for m: Node3D in crowd.get("actors"):
			if m.get("alive") == true and m.has_method("winding"):
				var d := pos().distance_to(m.global_position)
				mid += m.global_position
				n += 1
				if d < best:
					best = d
					foe = m
		mid = mid / n if n > 0 else yard
		# watching: 0 to 17 s and 34 to 42 s; the rest of the time he is in among them
		var watching := now < 17.0 or now > 34.0 and now < 42.0
		var pair := Vector3.INF
		for m: Node3D in crowd.get("actors"):
			if load("res://ai/duet.gd").call("busy", m) and (not pair.is_finite() or pos().distance_to(m.global_position) < pos().distance_to(pair)):
				pair = m.global_position
		if watching and pair.is_finite():
			# come to some seven metres of them, facing them, and stand
			if pos().distance_to(pair) > 8.0:
				steer(v, pair)
			elif pos().distance_to(pair) < 4.5:
				steer(v, pos() * 2.0 - pair)
			elif flat(s.get("velocity")).length() > 1.0:
				v["back"] = 1.0
			elif absf(flat(s.get("heading")).signed_angle_to(flat(pair - pos()), Vector3.UP)) > 0.35:
				steer(v, pair)
		elif watching:
			if best < 4.5 and foe:
				steer(v, pos() * 2.0 - foe.global_position)
			elif pos().distance_to(mid) > 9.0:
				steer(v, mid)
		elif foe:
			steer(v, foe.global_position)
			if best < 2.6 and t - swung > 1.4:
				swung = t
				v["attack"] = 1.0
		if flat(s.get("velocity")).length() > 4.0:
			v.erase("fwd")
		if now - said >= 1.0:
			said = now
			var busy := 0
			for m: Node3D in crowd.get("actors"):
				busy += int(load("res://ai/duet.gd").call("busy", m))
			print("FILM t=%2.0f men %d in pairs %d nearest %.1f pairs so far %s" % [now, n, busy, best, crowd.get("pair_log")])
		var cam := root.get_camera_3d()
		if Engine.get_process_frames() % 30 < 1 or (Engine.get_process_frames() - cut) % 30 == 0:
			for m: Node3D in crowd.get("actors"):
				if load("res://ai/duet.gd").call("busy", m) and not cam.is_position_behind(m.global_position):
					var at := cam.unproject_position(m.global_position + Vector3.UP) / root.get_visible_rect().size
					print("FILM PAIR %.2f %s %.3f %.3f %.1f" % [(Engine.get_process_frames() - cut) / 60.0, load("res://ai/duet.gd").call("of", m).name_, at.x, at.y, pos().distance_to(m.global_position)])
		await step(v)
	print("FILM done")
	quit()
