extends "res://tests/play.gd"
## One line for every picture the camera makes while the filming bot plays: how fast it turns, how far it leans, how
## far off it stands, where he is in the picture and what was going on. Then the sums a viewer would feel.
## godot --headless --fixed-fps 60 --path . --script res://tests/lens_log.gd
## (SCENES=yard,cut SEEDS=2089,7,11 SECS=12 CSV=/tmp/lens to keep every picture)

var cam: Camera3D
var rig: Node3D
var body: Node3D
var rows: PackedStringArray = []
var sums := {}
var was_q := Quaternion()
var was_yaw := 0.0
var was_dist := -1.0
var was_hp := {}
var blow := 9.0 ## seconds since somebody at arm's length lost health
var yaws: Array[float] = []


func _run() -> void:
	root.size = Vector2i(1600, 900)
	if not await boot():
		quit(1)
		return
	current_scene = main
	rig = main.get("rig")
	cam = rig.get("camera")
	for n: Node in main.find_children("*", "", true, false):
		if n.get_script() != null and (n.get_script() as Script).resource_path == "res://player/rider_visual.gd":
			body = n.get("hero")
	g.connect("mission_finished", func(_id: String, _t: String, _ok: bool, _r: int) -> void: _results())
	_survey()
	physics_frame.connect(_drive)
	var names: PackedStringArray = OS.get_environment("SCENES").split(",", false)
	var seeds: PackedStringArray = OS.get_environment("SEEDS").split(",", false)
	for seed_: String in seeds if not seeds.is_empty() else PackedStringArray(["2089", "7", "11"]):
		OS.set_environment("SEED", seed_)
		for n: String in names if not names.is_empty() else PackedStringArray(["yard", "cut"]):
			await _scene(n, SCN[n])
	await _ride_out()
	for n: String in sums:
		_say(n, sums[n])
	quit()


func _watch(name: String, seconds: float, _finish: float = 0.0) -> void:
	if not sums.has(name):
		sums[name] = {"n": 0, "fight": 0, "secs": 0.0, "yaw_max": 0.0, "yaws": [] as Array[float], "turn_max": 0.0, "blow_n": 0, "blow_yaw": 0.0, "blow_max": 0.0, "roll_max": 0.0, "rolls": [] as Array[float],
			"out": 0.0, "tall": [] as Array[float], "brawl4": [] as Array[float], "small": 0, "brawl4_n": 0, "hidden": 0, "dmax": 0.0, "jumps": [] as Array[float], "air_roll": [] as Array[float], "land_roll": 0.0}
	var sum: Dictionary = sums[name]
	var file: FileAccess = null
	if OS.has_environment("CSV"):
		file = FileAccess.open("%s_%s_%s.csv" % [OS.get_environment("CSV"), name, OS.get_environment("SEED")], FileAccess.WRITE)
		file.store_line("t,film,state,scale,yaw,yaw_rate,turn_rate,pitch,roll,dist,fov,x,y,tall,hidden,foes,near4,struck,blow,ring,pick,hx,hy,hz,cx,cy,cz")
	var now := 0.0
	was_dist = -1.0
	blow = 9.0
	var dists: Array[float] = []
	var air_was := false
	while now < seconds:
		await process_frame
		var real := root.get_process_delta_time() / maxf(Engine.time_scale, 0.04)
		real = minf(real, 1.0 / 30.0) if real > 0.0 else 1.0 / 60.0
		now += real
		if rig.get("mode") != 0 or paused:
			was_dist = -1.0
			continue
		var q := cam.global_basis.get_rotation_quaternion()
		var look := -cam.global_basis.z
		var yaw := atan2(-look.x, -look.z)
		var roll := rad_to_deg(atan2(cam.global_basis.x.y, cam.global_basis.y.y))
		var eye := cam.global_position
		var hero := s.global_transform.origin
		var chest := hero + Vector3.UP * 0.9
		var dist := eye.distance_to(chest)
		var view := cam.get_viewport().get_visible_rect().size
		var at := cam.unproject_position(chest) / view
		var tall := absf(cam.unproject_position(hero).y - cam.unproject_position(hero + Vector3.UP * 1.75).y) / view.y
		var drawn := 0.0
		var hidden := false
		if body != null and is_instance_valid(body) and body.has_method("bone_position"):
			var seen := 0
			for bone: String in ["head", "spine", "foot.L", "foot.R"]:
				var p: Vector3 = body.global_transform * (body.call("bone_position", bone) as Vector3)
				seen += 1 if _clear(eye, p) else 0
			hidden = seen < 2
		var foes := 0
		var near4 := 0
		var reach4 := true
		var actors: Array = crowd.get("actors")
		blow += real
		for a: Node3D in actors:
			if not is_instance_valid(a) or not a.get("alive") or not a.get("hostile"):
				continue
			var far := a.global_position.distance_to(hero)
			foes += 1 if far < 14.0 else 0
			near4 += 1 if far < 4.0 else 0
			if "hp" in a:
				var id := a.get_instance_id()
				var hp := float(a.get("hp"))
				if hp < float(was_hp.get(id, hp)) - 0.5 and far < 5.0:
					blow = 0.0
				was_hp[id] = hp
		var fighting := foes > 0 and st() != DOWN
		var yaw_rate := 0.0
		var turn_rate := 0.0
		var d_rate := 0.0
		if was_dist >= 0.0:
			yaw_rate = rad_to_deg(angle_difference(was_yaw, yaw)) / real
			turn_rate = rad_to_deg(was_q.angle_to(q)) / real
			d_rate = (dist - was_dist) / real
		was_q = q
		was_yaw = yaw
		was_dist = dist
		var stopped := Engine.time_scale < 0.2 or blow < 0.15
		var out := at.x < 0.2 or at.x > 0.8 or at.y < 0.2 or at.y > 0.8 or cam.is_position_behind(chest)
		sum.n += 1
		sum.secs += real
		sum.roll_max = maxf(sum.roll_max, absf(roll))
		sum.rolls.append(absf(roll))
		sum.hidden += 1 if hidden else 0
		sum.out += real if out else 0.0
		var air := st() == AIR or st() == WALLRIDE
		if air:
			sum.air_roll.append(absf(roll))
		elif air_was:
			sum.land_roll = maxf(sum.land_roll, absf(roll))
		air_was = air
		if fighting:
			sum.fight += 1
			sum.yaws.append(absf(yaw_rate))
			sum.yaw_max = maxf(sum.yaw_max, absf(yaw_rate))
			sum.turn_max = maxf(sum.turn_max, turn_rate)
			sum.tall.append(tall)
			if near4 >= 1 and near4 <= 4:
				sum.brawl4_n += 1
				sum.brawl4.append(tall)
				sum.small += 1 if tall < 0.22 else 0
			if stopped:
				sum.blow_n += 1
				sum.blow_yaw += absf(yaw_rate) * real
				sum.blow_max = maxf(sum.blow_max, absf(yaw_rate))
			# the distance half a second apart: what a change of framing looks like
			dists.append(dist)
			if dists.size() > 30:
				sum.jumps.append(absf(dist - dists[dists.size() - 31]))
		else:
			dists.clear()
		if file != null:
			file.store_line("%.3f,%.3f,%d,%.2f,%.1f,%.1f,%.1f,%.1f,%.1f,%.2f,%.1f,%.3f,%.3f,%.3f,%d,%d,%d,%.2f,%.2f,%d,%d,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f" % [clock, now, st(), Engine.time_scale, rad_to_deg(yaw), yaw_rate, turn_rate,
				rad_to_deg(asin(clampf(look.y, -1.0, 1.0))), roll, dist, cam.fov, at.x, at.y, tall, int(hidden), foes, near4, float(rig.get("_struck_t")), blow, int(rig.get("_ring_on")), int(rig.get("_ring_pick")), hero.x, hero.y, hero.z, eye.x, eye.y, eye.z])


func _clear(eye: Vector3, p: Vector3) -> bool:
	var hit := s.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, p, 1))
	return hit.is_empty() or (hit.position as Vector3).distance_to(p) < 0.35


static func _at(list: Array, part: float) -> float:
	if list.is_empty():
		return 0.0
	list.sort()
	return list[mini(list.size() - 1, int(list.size() * part))]


func _say(name: String, sum: Dictionary) -> void:
	var over := 0
	for v: float in sum.yaws:
		over += 1 if v > 95.0 else 0
	var f := maxf(1.0, sum.fight)
	print("LOG %-5s pictures %d (%.0f s), in a fight %d" % [name, sum.n, sum.secs, sum.fight])
	print("LOG %-5s yaw deg/s in a fight: median %.0f, 95th %.0f, max %.0f, over 95 in %.1f%%; whole view turns %.0f at most" % [name, _at(sum.yaws, 0.5), _at(sum.yaws, 0.95), sum.yaw_max, 100.0 * over / f, sum.turn_max])
	print("LOG %-5s yaw during a blow (hit-stop and 0.15 s): mean %.0f deg/s, max %.0f, %d pictures" % [name, sum.blow_yaw * 60.0 / maxf(1.0, sum.blow_n), sum.blow_max, sum.blow_n])
	print("LOG %-5s roll deg: 95th %.1f, max %.1f; off the ground 95th %.1f max %.1f; at touchdown max %.1f" % [name, _at(sum.rolls, 0.95), sum.roll_max, _at(sum.air_roll, 0.95), _at(sum.air_roll, 1.0), sum.land_roll])
	print("LOG %-5s outside the middle 60%%: %.2f s of %.0f s (%.1f%%); hidden %.2f%%" % [name, sum.out, sum.secs, 100.0 * sum.out / maxf(1.0, sum.secs), 100.0 * sum.hidden / maxf(1.0, sum.n)])
	print("LOG %-5s distance change over 0.5 s: 95th %.2f m, max %.2f m" % [name, _at(sum.jumps, 0.95), _at(sum.jumps, 1.0)])
	print("LOG %-5s height in a fight: median %.3f, 10th %.3f; 1-4 men within 4 m: median %.3f, under 0.22 in %.1f%% of %d" % [name, _at(sum.tall, 0.5), _at(sum.tall, 0.1), _at(sum.brawl4, 0.5), 100.0 * sum.small / maxf(1.0, sum.brawl4_n), sum.brawl4_n])
