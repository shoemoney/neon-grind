extends "res://tests/test_lines.gd"
## Ten fixed routes in the real city with the real camera, judged in every picture at 60 a second: is the whole rider in
## the picture and in the clear, how much of it is one surface close to the lens, how near is the lens to
## a wall. Then: does speed read?
## godot --headless --fixed-fps 120 --path . --script res://tests/test_camera.gd   (ONLY=cut_weave, TRACE=1)

const NEAR := 4.0 ## a surface this close to the lens counts as "near"
const NEAR_SHARE := 0.35 ## and may fill this much of the picture
const DEN_LEAST := 6.0 ## metres from the lens to him with four on him in a room,
const DEN_MOST := 6.4 ## and in most of the spots
const WALL_ROOM := 3.0 ## metres from a wall he is riding to the lens
const COLS := 16
const ROWS := 9

const Lens := preload("res://tests/lens_check.gd")
const KINDS: PackedStringArray = ["cruise", "fast", "grab", "grind", "wall", "hang"]

var rig: Node3D
var hero: Node3D ## the real body, for its real size in the picture
var sizes := {} ## kind of moment -> share of the picture's height he takes, every picture
var kind := ""
var kind_t := 0.0
var by_hand := false
var cam: Camera3D
var crowd: Node3D
var space: PhysicsDirectSpaceState3D
var ray := PhysicsRayQueryParameters3D.new()
var ball := PhysicsShapeQueryParameters3D.new()
var total := {"n": 0, "whole": 0, "clear": 0, "near": 0, "room": 0, "wall": 0}
var run := {}
var bad: PackedStringArray = []
var wall_t := 0.0
var lean := 0.0 ## degrees the horizon has leant, at most
var _arm := Vector3.ZERO
var _look := Vector3.FORWARD


func _run() -> void:
	root.size = Vector2i(1600, 900)
	await process_frame
	g = root.get_node("G")
	g.set("save_enabled", false)
	trace = OS.has_environment("TRACE")
	city = load("res://world/city.gd").new()
	root.add_child(city)
	city.call("build")
	g.set("city", city)
	s = load("res://player/skater.gd").new()
	s.set("use_virtual_input", true)
	s.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(s)
	s.set_physics_process(false)
	crowd = load("res://ai/crowd.gd").new()
	crowd.set("auto_populate", false)
	root.add_child(crowd)
	rig = load("res://player/camera_rig.gd").new()
	root.add_child(rig)
	rig.set_process(false)
	hero = load("res://player/rider_visual.gd").new()
	root.add_child(hero)
	hero.call("setup", s)
	seed(2089)
	(hero.get("_rng") as RandomNumberGenerator).seed = 2089
	hero.set_process(false)
	for k in KINDS:
		sizes[k] = []
	rig.call("setup", s)
	cam = rig.get("camera")
	cam.make_current()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.2
	ball.shape = sphere
	ball.collision_mask = 3
	ray.collision_mask = 3
	for i in 4:
		await physics_frame
	space = s.get_world_3d().direct_space_state
	var only := OS.get_environment("ONLY")
	for route: Callable in [r_cut_weave, r_cut_edge, r_wallride, r_halfpipe, r_bowl, r_mega, r_yard_fight, r_wall_slam, r_alley_roof, r_plaza, r_vert_grabs, r_stick, r_wall_end, r_cut_flips, r_den_pack]:
		var name := route.get_method().trim_prefix("r_")
		if only != "" and only != name:
			continue
		run = {"n": 0, "whole": 0, "clear": 0, "near": 0, "room": 0, "wall": 0, "worst": 0.0, "inside": 0, "behind": 0, "jumps": 0, "air": 0, "air_bad": 0}
		bad.clear()
		wall_t = 0.0
		await route.call()
		_verdict(name)
	if only == "" or only == "speed":
		await _speed()
	if only == "" or only == "company":
		await _company()
		await _punch()
	_size_verdict(only == "")
	print("%d checks, %d failed" % [checks, fails])
	print("ALL PASS" if fails == 0 else "FAILED")
	for node: Node in [rig, crowd, hero, s, city]:
		node.queue_free()
	await process_frame
	await process_frame
	quit(0 if fails == 0 else 1)


func _verdict(name: String) -> void:
	var n := maxi(1, run.n)
	print("%-11s %4d pictures | rider whole %3.0f%% | in the clear %3.0f%% | near surface over 35%%: %2.0f%% (worst %.0f%%) | wall %d, lens under 3 m: %d | inside: %d, jumps: %d" % [name, run.n, 100.0 * run.whole / n, 100.0 * run.clear / n,
			100.0 * run.near / n, 100.0 * run.worst, run.wall, run.room, run.inside, run.jumps])
	for line: String in bad.slice(0, 8 if trace else 3):
		print("      ", line)
	check(run.n > 150, "%s: %d pictures" % [name, run.n])
	check(run.whole >= n * 0.97, "%s: whole rider in the picture in %.0f%%" % [name, 100.0 * run.whole / n])
	check(run.clear >= n * 0.97, "%s: nothing in front of him in %.0f%%" % [name, 100.0 * run.clear / n])
	check(run.near <= n * 0.02, "%s: one near surface fills over 35%% of %.0f%% of pictures" % [name, 100.0 * run.near / n])
	check(run.room <= run.wall * 0.05, "%s: lens under 3 m from the wall he rides in %d of %d" % [name, run.room, run.wall])
	check(run.jumps <= n * 0.005, "%s: %d jumps between two pictures" % [name, run.jumps])
	if run.air > 20:
		check(run.air_bad <= run.air * 0.03, "%s: in the air head, board and landing are in the picture, with room (%d of %d not)" % [name, run.air_bad, run.air])
	check(run.inside == 0, "%s: lens inside something in %d" % [name, run.inside])
	check(run.behind == 0, "%s: lens behind a wall or in a ramp's hollow in %d" % [name, run.behind])
	check(lean < 6.5, "%s: the horizon leans %.1f degrees at most" % [name, lean])
	lean = 0.0


## Drive for up to `limit` seconds, looking at every picture (60 a second).
func film(limit: float, drive: Callable, done: Callable = Callable()) -> void:
	for i in int(limit / DT):
		await physics_frame
		tick(drive.call())
		hero.call("step", DT)
		rig.call("_process", DT)
		if i > 24 and i % 2 == 0:
			_judge()
			_judge_calm(i > 26)
			_judge_size()
		if done.is_valid() and done.call():
			return


## How tall he really is on screen, sole to crown, by what he is doing. Only settled moments count.
func _judge_size() -> void:
	if by_hand: # somebody is turning the lens: not the picture we chose
		return
	var now := ""
	var up: Vector3 = s.get("up_normal")
	var near_foe: bool = rig.get("_hostile_near")
	if st() == GROUND and up.y > 0.9 and spd() > 2.0 and not near_foe:
		now = "cruise" if spd() < 10.5 else "fast"
	elif st() == GRIND:
		now = "grind"
	elif st() == AIR and str(s.get("grab_kind")) != "":
		now = "hang" if s.get("vert") else "grab"
	elif (st() == GROUND and up.y < 0.7) or st() == WALLRIDE:
		now = "wall"
	kind_t = kind_t + 2.0 * DT if now == kind else 0.0
	kind = now
	if now == "" or kind_t < (0.1 if now == "grab" or now == "hang" else 0.25):
		return
	var body: Node3D = hero.get("hero")
	var top := INF
	var low := -INF
	var left := INF
	var right := -INF
	for bone: String in ["head", "foot.L", "foot.R", "hand.L", "hand.R", "hips"]:
		var p: Vector3 = body.global_transform * (body.call("bone_position", bone) as Vector3)
		var pad := (0.2 if bone == "head" else 0.08) * cam.global_basis.y
		top = minf(top, cam.unproject_position(p + pad).y)
		low = maxf(low, cam.unproject_position(p - (pad if bone != "head" else Vector3.ZERO)).y)
		left = minf(left, cam.unproject_position(p).x)
		right = maxf(right, cam.unproject_position(p).x)
	# over a ramp he points at the lens: how wide he is says more than how tall
	var span := maxf(low - top, right - left) if now == "hang" else low - top
	(sizes[now] as Array).append(span / cam.get_viewport().get_visible_rect().size.y)


func _size_verdict(judge: bool) -> void:
	var mid := {}
	for k in KINDS:
		var all: Array = sizes[k]
		all.sort()
		mid[k] = all[all.size() / 2] if not all.is_empty() else 0.0
		if not all.is_empty():
			print("size %-7s %5d pictures | %2.0f%% of the height (a tenth under %.0f%%, a tenth over %.0f%%)" % [k, all.size(), mid[k] * 100.0, all[all.size() / 10] * 100.0, all[all.size() * 9 / 10] * 100.0])
	if not judge:
		return
	check(mid.cruise > 0.32 and mid.cruise < 0.42, "cruising he is about a third of the picture (%.0f%%)" % (mid.cruise * 100.0))
	check(mid.fast > 0.26 and mid.fast < mid.cruise - 0.03, "flat out the lens gives him room (%.0f%%)" % (mid.fast * 100.0))
	check(mid.grab > 0.33, "a grab is seen (%.0f%%)" % (mid.grab * 100.0))
	check(mid.hang > 0.3 and mid.hang < 0.7, "over a ramp too (%.0f%% at his longest)" % (mid.hang * 100.0))
	check(mid.grind > 0.32, "so is a grind (%.0f%%)" % (mid.grind * 100.0))
	check(mid.wall > 0.24, "on a wall, from three metres out, a quarter (%.0f%%)" % (mid.wall * 100.0))


## No cuts: from one picture to the next the lens may not jump round him or snap to a new direction.
func _judge_calm(have: bool) -> void:
	var arm := cam.global_position - pos()
	var look := -cam.global_basis.z
	if have:
		var jump := arm.distance_to(_arm)
		var turn := rad_to_deg(look.angle_to(_look))
		if jump > 0.6 or turn > 9.0:
			run.jumps += 1
			bad.append("t %.2f lens jumps %.2f m, turns %.0f deg | st %d at %s" % [t, jump, turn, st(), str(pos().snappedf(0.1))])
	_arm = arm
	_look = look


func _hit(from: Vector3, to: Vector3) -> Dictionary:
	ray.from = from
	ray.to = to
	return space.intersect_ray(ray)


func _judge() -> void:
	var eye := cam.global_position
	lean = maxf(lean, absf(rad_to_deg(atan2(cam.global_basis.x.y, cam.global_basis.y.y))))
	var up: Vector3 = s.global_basis.y
	var view := cam.get_viewport().get_visible_rect()
	run.n += 1
	var why: PackedStringArray = []
	var whole := true
	var seen := 0
	for h: float in [0.1, 0.9, 1.6]:
		var p := pos() + up * h
		whole = whole and not cam.is_position_behind(p) and view.has_point(cam.unproject_position(p))
		var hit := _hit(eye, p)
		if hit.is_empty() or (hit.position as Vector3).distance_to(p) < 0.35:
			seen += 1
	run.whole += 1 if whole else 0
	if not whole:
		why.append("cropped")
	run.clear += 1 if seen >= 2 else 0
	# one-sided shells (ramps, cladding): only a ray from his side meets the face the lens has gone behind
	var walled := 0
	for h: float in [0.9, 1.3, 1.6]:
		walled += 1 if not _hit(pos() + up * h, eye).is_empty() and _hit(eye, pos() + up * h).is_empty() else 0
	if walled == 3:
		run.behind += 1
		why.append("behind a wall")
	if seen < 2:
		why.append("hidden")
	# how much of the picture is one steep face close by
	var faces := {}
	var most := 0
	for cx in COLS:
		for cy in ROWS:
			var at := Vector2((cx + 0.5) / COLS, (cy + 0.5) / ROWS) * view.size
			var hit := _hit(eye, eye + cam.project_ray_normal(at) * NEAR)
			if hit.is_empty() or (hit.normal as Vector3).y > 0.8:
				continue
			var id := hash([hit.collider_id, hit.shape])
			faces[id] = int(faces.get(id, 0)) + 1
			most = maxi(most, faces[id])
	var share := float(most) / (COLS * ROWS)
	run.worst = maxf(run.worst, share)
	if share > NEAR_SHARE:
		run.near += 1
		why.append("%.0f%% one surface" % (share * 100.0))
	# the wall he is on
	var n: Vector3 = s.get("up_normal")
	if s.get("vert"):
		n = s.get("vert_normal")
	if (n.y < 0.7 and st() != BAIL) and spd() > 1.0:
		wall_t += 2.0 * DT
		if wall_t > 0.3:
			run.wall += 1
			var flat := Vector3(n.x, 0, n.z).normalized()
			var hit := _hit(eye, eye - flat * WALL_ROOM)
			if not hit.is_empty() and (hit.normal as Vector3).dot(flat) > 0.5:
				run.room += 1
				why.append("%.1f m from the wall" % eye.distance_to(hit.position))
	else:
		wall_t = 0.0
	# room round the lens
	ball.transform = Transform3D(Basis.IDENTITY, eye)
	if not space.intersect_shape(ball, 1).is_empty():
		run.inside += 1
		why.append("lens inside something")
	if st() == AIR:
		run.air += 1
		var faults := Lens.air(cam, space, hero, pos())
		run.air_bad += 1 if not faults.is_empty() else 0
		why.append_array(faults)
	if not why.is_empty():
		bad.append("t %.1f %s | st %d at %s up %s v %s | lens %s fov %.0f" % [t, ", ".join(why), st(), str(pos().snappedf(0.1)), str(n.snappedf(0.1)), str(vel().snappedf(1)), str((eye - pos()).snappedf(0.1)), cam.fov])


func begin(at: Vector3, facing: Vector3, speed: float) -> void:
	place(at, facing, speed)
	rig.call("follow")


func along(way: Array, near: float = 3.5) -> Callable:
	var i := [0]
	return func() -> Dictionary:
		var v := {"fwd": 1.0}
		var w: Vector3 = way[i[0]]
		if Vector2(pos().x - w.x, pos().z - w.z).length() < near:
			i[0] = (i[0] + 1) % way.size()
		if st() == GRIND:
			return balance(v)
		return steer(v, way[i[0]])


# --- routes ---------------------------------------------------------------------

## High up each wall of the drain in turn.
func r_cut_weave() -> void:
	begin(mark("cut_south") + Vector3(0, 0, 20), Vector3.FORWARD, 12.0)
	g.set("special", 1.0)
	await film(12.0, func() -> Dictionary:
		var side := 1.0 if int(floorf((152.0 - pos().z) / 26.0)) % 2 == 0 else -1.0
		return steer({"fwd": 1.0, "boost": 1.0}, Vector3(CX + side * 15.0, -5, pos().z - 8.0)))


## Fast and slanting: out over the coping and back, and pops off the face.
func r_cut_edge() -> void:
	for side: float in [1.0, -1.0]:
		g.set("special", 1.0)
		begin(Vector3(CX, -4.9, 100.0), Vector3(side * 0.75, 0, -1).normalized(), 13.0)
		await film(6.0, func() -> Dictionary:
			var v := {"fwd": 1.0, "boost": 1.0}
			ollie(v, st() == GROUND and (s.get("up_normal") as Vector3).y < 0.6 and fmod(t, 0.8) < 0.4)
			return steer(v, Vector3(CX + side * 19.0, -5, pos().z - 9.0)))


func r_wallride() -> void:
	for run_no in 2:
		begin(Vector3(95.5, 0.2, 88.4), Vector3(1, 0, -0.42).normalized(), 9.0)
		var rode := [0.0]
		await film(3.0, func() -> Dictionary:
			var v := {"fwd": 1.0}
			ollie(v, t < 0.12)
			if st() == AIR or st() == WALLRIDE:
				v["grind"] = 1.0
			if st() == WALLRIDE:
				rode[0] += DT
				if run_no == 1 and rode[0] > 0.45:
					v["ollie"] = 1.0 if rode[0] < 0.5 else 0.0
			return v)


func r_halfpipe() -> void:
	begin(Vector3(132, 0.2, 112), Vector3(1, 0, 0.25).normalized(), 9.0)
	await film(10.0, func() -> Dictionary: return {"fwd": 1.0, "grab": 1.0 if st() == AIR and vel().y > -4.0 else 0.0})


func r_bowl() -> void:
	begin(Vector3(0, 0.2, -9), Vector3.FORWARD, 7.0)
	await film(12.0, func() -> Dictionary:
		var rel := pos() - Vector3(0, 0, -28)
		rel.y = 0.0
		if pos().y > -0.6 and t < 3.0:
			return {"fwd": 1.0}
		return steer({"fwd": 1.0}, Vector3(0, 0, -28) + rel.rotated(Vector3.UP, 0.7).normalized() * 11.5))


func r_mega() -> void:
	begin(mark("mega_top"), Vector3(-1, 0, 0), 2.0)
	await film(9.0, func() -> Dictionary: return {"fwd": 1.0, "grab": 1.0 if st() == AIR and float(s.get("air_height")) > 0.6 and vel().y > -5.0 else 0.0})


## Six thugs in the lane between containers and halfpipe, in and out from under the walkway.
func r_yard_fight() -> void:
	for i in 6:
		crowd.call("spawn", "thug", Vector3(98 + i * 4.0, 0.3, 98 + (i % 3) * 5.0), {"tag": "cam", "radius": 6.0})
	begin(Vector3(84, 0.2, 104), Vector3(1, 0, -0.2).normalized(), 8.0)
	await film(12.0, along([Vector3(100, 0, 99), Vector3(116, 0, 101), Vector3(118, 0, 92), Vector3(100, 0, 90), Vector3(86, 0, 96), Vector3(92, 0, 110)]))
	crowd.call("clear", "")
	# and in under the roof and the loft of the warehouse
	for i in 4:
		crowd.call("spawn", "thug", Vector3(107 + i * 4.0, 0.3, 147 + (i % 2) * 4.0), {"tag": "cam", "radius": 6.0})
	begin(Vector3(114, 0.2, 128), Vector3.BACK, 8.0)
	await film(12.0, along([Vector3(114, 0, 147), Vector3(107, 0, 150), Vector3(106, 0, 141), Vector3(114, 0, 141), Vector3(122, 0, 141), Vector3(122, 0, 151)]))
	crowd.call("clear", "")


## Four on him in the den, a room: the lens stands well off, outside its walls, with all of him in the picture, and
## nobody is left standing in front of it.
func r_den_pack() -> void:
	var far: Array[float] = []
	var left_in := 0
	for spot: Vector3 in [Vector3(112, 0.2, 148), Vector3(110, 0.2, 143), Vector3(118, 0.2, 149), Vector3(117, 0.2, 142)]:
		begin(spot, Vector3.RIGHT, 0.0)
		for way: Vector3 in [Vector3(2.4, 0, 1.2), Vector3(-2.2, 0, 1.6), Vector3(0.6, 0, -2.8), Vector3(2.6, 0, -1.6)]:
			var a: Node3D = crowd.call("spawn", "thug", spot + way, {"tag": "cam"})
			a.set_physics_process(false)
			a.set("mode", 2)
		await film(5.0, func() -> Dictionary: return {})
		for i in 3:
			await process_frame
		far.append(cam.global_position.distance_to(pos() + Vector3.UP))
		for a: Node3D in crowd.get("actors"):
			var in_way: bool = load("res://ai/lens.gd").Clear.blocks(cam.global_position, pos() + Vector3.UP, a.global_position, a.get("radius"), a.get("height"), false)
			left_in += int(in_way and float(a.get("_fade")) < 0.93)
		crowd.call("clear", "")
		await process_frame
	# A brute winding up right before the lens: actor.gd alone leaves him solid, and his fist was a third of the picture.
	var eye := cam.global_position
	var near_: Vector3 = eye.move_toward(pos(), 1.5)
	var big: Node3D = crowd.call("spawn", "brute", Vector3(near_.x, pos().y, near_.z), {"tag": "cam"})
	big.set_physics_process(false)
	big.set("_seen_until", 1.0e12)
	for i in 40:
		await process_frame
	var gone := float(big.get("_fade"))
	big.global_position = pos() + (pos() - eye).slide(Vector3.UP).normalized() * 1.2
	for i in 120:
		await process_frame
	check(gone >= 0.93 and float(big.get("_fade")) < 0.05, "den_pack: a brute at the lens goes, and is back once he is behind the skater (%.2f, %.2f)" % [gone, big.get("_fade")])
	crowd.call("clear", "")
	await process_frame
	print("den pack: lens %s m from him, %d left in the way" % [far.map(func(v: float) -> String: return "%.2f" % v), left_in])
	far.sort()
	check(far[0] > DEN_LEAST and far[1] + far[2] > 2.0 * DEN_MOST, "den_pack: the lens stands well off (%.2f at least, %.2f in the middle)" % [far[0], (far[1] + far[2]) * 0.5])
	check(left_in == 0, "den_pack: nobody is left in front of the lens (%d)" % left_in)


## Straight into walls, at the wall's foot, and up again.
func r_wall_slam() -> void:
	for spot: Array in [[Vector3(95.0, 0.2, 98.0), Vector3(0.2, 0, -1)], [Vector3(-3, 0.2, 60), Vector3(0.1, 0, 1)], [Vector3(-118, -4.9, 20), Vector3(-0.3, 0, -1)]]:
		begin(spot[0], (spot[1] as Vector3).normalized(), 13.0)
		await film(1.3, func() -> Dictionary: return {"fwd": 1.0})
		s.call("force_bail", "wall")
		await film(1.7, func() -> Dictionary: return {"fwd": 1.0})


func r_alley_roof() -> void:
	begin(Vector3(-7.5, 0.2, -157.5), Vector3.BACK, 4.0)
	await film(10.0, along([Vector3(-7.5, 0, -130), Vector3(-7.7, 0, -117), Vector3(-14, 0, -106), Vector3(-23, 0, -106), Vector3(-25, 0, -112), Vector3(-19, 0, -114.2), Vector3(-6, 0, -114)], 2.6))
	begin(Vector3(4, 0.2, -150), Vector3.BACK, 9.0)
	await film(5.0, along([Vector3(8.0, 0, -138), Vector3(2, 0, -120), Vector3(8.2, 0, -104), Vector3(0, 0, -80)]))


## Round the statue on the long rail, then the wall side of the terrace.
func r_plaza() -> void:
	for ride in 5: # how he holds his arms is drawn at the take-off: always the same five
		(hero.get("_rng") as RandomNumberGenerator).seed = ride + 1
		begin(mark("spawn"), Vector3.FORWARD, 3.0)
		await film(8.0, func() -> Dictionary:
			var v := {"fwd": 1.0}
			if st() == GRIND:
				return balance(v)
			if pos().z > 29.0:
				steer(v, Vector3(0, 0, 26))
			ollie(v, st() == GROUND and pos().z < 33.0 and pos().z > 30.2)
			if st() == AIR and pos().z > 0.0:
				v["grind"] = 1.0
			return v)


## Every grab over the halfpipe, each held from the lip to the way down.
func r_vert_grabs() -> void:
	var lips := [0, 0]
	for key: String in ["", "right", "left", "fwd", "back"]:
		begin(Vector3(132, 0.2, 112), Vector3.RIGHT, 9.0)
		var held := [0.0]
		await film(3.6, func() -> Dictionary:
			if s.get("vert") and float(s.get("air_time")) > 0.12 and held[0] < 0.6:
				held[0] += DT
				return {"grab": 1.0, key: 1.0} if key != "" and held[0] < 0.05 else {"grab": 1.0}
			if held[0] > 0.1 and s.get("vert") and pos().y - (s.get("_vert_point") as Vector3).y < 2.5:
				var at := cam.unproject_position(s.get("_vert_point"))
				lips[0] += 1
				lips[1] += 1 if cam.get_viewport().get_visible_rect().has_point(at) else 0
			return {"fwd": 1.0}, func() -> bool: return held[0] > 0.1 and st() == GROUND)
	check(lips[0] > 60 and lips[1] >= lips[0] * 0.95, "vert_grabs: the lip under him is in the picture (%d of %d)" % [lips[1], lips[0]])


## The right stick turns the lens wherever he is: on the flat, up a wall and high over the ramp.
func r_stick() -> void:
	by_hand = true
	for where: String in ["flat", "wall", "air"]:
		for way: String in ["cam_left", "cam_right"]:
			var turned: Array[float] = []
			for push: float in [0.0, 1.0]:
				if where == "flat":
					begin(mark("cut_south") + Vector3(0, 0, 10), Vector3.FORWARD, 9.0)
				else:
					begin(Vector3(132, 0.2, 112), Vector3(1, 0, 0.2).normalized(), 9.0)
				var held := [0.0, 0.0]
				await film(5.0, func() -> Dictionary:
					var up: float = (s.get("up_normal") as Vector3).y
					var on: bool = {"flat": t > 0.5, "wall": st() == GROUND and up < 0.7, "air": bool(s.get("vert")) and float(s.get("air_time")) > 0.15}[where]
					if (on or held[0] > 0.0) and held[0] < 0.35:
						held[0] += DT
						if push > 0.0:
							Input.action_press(way, push)
						var look := -cam.global_basis.z
						held[1] = atan2(-look.x, -look.z)
					else:
						Input.action_release(way)
					return {"fwd": 1.0, "grab": 1.0 if s.get("vert") and vel().y > 0.0 else 0.0}, func() -> bool: return held[0] >= 0.35)
				Input.action_release(way)
				turned.append(held[1])
			var by := rad_to_deg(angle_difference(turned[0], turned[1]))
			check(absf(by) > 25.0 and signf(by) == (1.0 if way == "cam_left" else -1.0), "stick: a third of a second of %s turns the lens %.0f degrees (%s)" % [way, by, where])
	# in a fight too: the lens finds its own side of him, but not against the stick, and it lets it stand for a while
	for way: String in ["cam_left", "cam_right"]:
		var foe: Node3D = crowd.call("spawn", "thug", Vector3(-60, 0.05, 146), {"tag": "cam"})
		foe.set_physics_process(false)
		begin(Vector3(-60, 0.05, 150), Vector3.FORWARD, 0.0)
		await _stand(60)
		var seen: Array[float] = []
		for part: Array in [[1, 0.0], [20, 1.0], [40, 0.0]]:
			if part[1] > 0.0:
				Input.action_press(way, part[1])
			await _stand(part[0])
			Input.action_release(way)
			var look := -cam.global_basis.z
			seen.append(atan2(-look.x, -look.z))
		var by := rad_to_deg(angle_difference(seen[0], seen[1]))
		var back := rad_to_deg(angle_difference(seen[1], seen[2]))
		check(absf(by) > 25.0 and signf(by) == (1.0 if way == "cam_left" else -1.0), "stick: and %.0f degrees in a fight (%s)" % [by, way])
		check(absf(back) < 15.0, "stick: where it stays for a while (%.0f degrees back)" % back)
		crowd.call("clear", "cam")
		await physics_frame
	by_hand = false


## Past the end of the halfpipe's back wall with the man he was after gone and the next one behind him: the view turns
## half round, by way of the wall, while blows land. It goes round the end of it, never through.
func r_wall_end() -> void:
	for lane: float in [121.6, 120.9]:
		for turn_at: float in [103.0, 101.5, 100.0, 98.5]:
			for back: Vector3 in [Vector3(-2.5, 0.0, 6.0), Vector3(-1.0, 0.0, 5.0)]:
				var ahead: Node3D = crowd.call("spawn", "thug", Vector3(lane - 2.5, 0.3, 92), {"tag": "cam"})
				begin(Vector3(lane, 0.2, 118), Vector3.FORWARD, 10.0)
				var turned := false
				for i in 260: # as on screen: two ticks to a picture. The first 0.6 s only let the view settle
					await physics_frame
					if not turned and pos().z < turn_at:
						turned = true
						crowd.call("clear", "cam")
						crowd.call("spawn", "thug", pos() + back, {"tag": "cam"})
					if not turned and is_instance_valid(ahead):
						ahead.global_position = pos() + Vector3(-1.5, 0.0, -4.0)
					tick({"fwd": 1.0} if spd() < 10.0 else {})
					hero.call("step", DT)
					if i % 2 == 0:
						continue
					# a blow freezes time after `delta` was counted, before the camera has its turn
					Engine.time_scale = 0.05 if turned and i % 18 == 1 else 1.0
					rig.call("_process", 2.0 * DT)
					Engine.time_scale = 1.0
					if i > 72:
						_judge()
						_judge_calm(i > 74)
				crowd.call("clear", "cam")
				await physics_frame


## Flips off the flat of the drain, regular and switch.
func r_cut_flips() -> void:
	for key: String in ["left", "back", "", "fwd"]:
		for switched: bool in [false, true]:
			begin(mark("cut_south") + Vector3(0, 0, 10), Vector3.FORWARD, 10.0)
			s.set("switch_stance", switched)
			await film(2.2, func() -> Dictionary:
				var v := {"fwd": 1.0}
				ollie(v, t > 0.3 and t < 0.65)
				if st() == AIR and float(s.get("air_time")) > 0.08 and float(s.get("air_time")) < 0.12:
					v["flip"] = 1.0
					if key != "":
						v[key] = 1.0
				return v)


## Somebody standing right in front of the lens: it goes round him. And Voss, across the terrace, is still a man and not a dot.
func _company() -> void:
	for spot: Vector2 in [Vector2(-0.5, 1.2), Vector2(0.5, 1.2), Vector2(0.1, 1.6), Vector2(-0.9, 0.7)]:
		begin(Vector3(-60, 0.05, 150), Vector3.FORWARD, 0.0)
		await _stand(40)
		var chest := pos() + Vector3.UP * 1.35
		var ahead := chest - cam.global_position
		ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
		var foe: Node3D = crowd.call("spawn", "thug", cam.global_position + ahead * spot.y + ahead.cross(Vector3.UP) * spot.x, {"tag": "cam"})
		await physics_frame
		foe.set_physics_process(false)
		foe.set_process(false)
		foe.global_position = Vector3(cam.global_position.x, 0.05, cam.global_position.z) + ahead * spot.y + ahead.cross(Vector3.UP) * spot.x
		await _stand(8)
		var before: float = rig.call("_bodies", cam.global_position, chest, Vector3.ZERO, 0.0)
		await _stand(110)
		var after: float = rig.call("_bodies", cam.global_position, chest, Vector3.ZERO, 0.0)
		check(after < 0.35, "a man %.1f m before the lens, %.1f to the side: it moves clear of him (in the way %.2f, was %.2f, lens %s)" % [spot.y, spot.x, after, before, str((cam.global_position - pos()).snappedf(0.1))])
		crowd.call("clear", "")
		await physics_frame
	var arena: Vector3 = mark("boss_arena")
	var voss: Node3D = crowd.call("spawn", "boss", arena, {"center": arena})
	for i in 30:
		await physics_frame
	voss.set_physics_process(false)
	voss.set_process(false)
	voss.global_position = arena
	var tall: float = float(voss.get("height")) * (voss.get("vis") as Node3D).scale.y
	for away: float in [3.0, 8.0, 14.0]:
		begin(arena + Vector3(0, 0.05, away), Vector3.FORWARD, 0.0)
		await _stand(110)
		var high := cam.get_viewport().get_visible_rect().size.y
		var his := absf(cam.unproject_position(arena).y - cam.unproject_position(arena + Vector3.UP * tall).y) / high
		var own := absf(cam.unproject_position(pos()).y - cam.unproject_position(pos() + Vector3.UP * 1.75).y) / high
		print("duel at %.0f m: he takes %.0f%% of the height, Voss %.0f%%, lens %.0f degrees" % [away, own * 100.0, his * 100.0, cam.fov])
		check(own > 0.2 and own < 0.45 and his > 0.12, "across %.0f m both can be read (%.2f, Voss %.2f)" % [away, own, his])
	crowd.call("clear", "")
	await physics_frame


## A big hit pushes the picture in within 0.08 s and lets it go again, in real time however slow the world runs.
func _punch() -> void:
	begin(Vector3(-60, 0.05, 150), Vector3.FORWARD, 0.0)
	await _stand(120)
	var wide := cam.fov
	var at := cam.global_position
	Engine.time_scale = 0.1
	rig.call("punch_in", pos() + Vector3(2.0, 1.0, -3.0), 0.45)
	var narrow := wide
	var soon := wide
	for i in 60: # half a second of real time, one picture each 1/120 s
		rig.call("_process", DT * Engine.time_scale)
		narrow = minf(narrow, cam.fov)
		if i == 9:
			soon = cam.fov
	var after := cam.fov
	Engine.time_scale = 1.0
	check(wide - soon > 10.0, "punch: in within 0.08 s of real time (%.1f degrees)" % (wide - soon))
	check(wide - narrow < 13.0 and absf(after - wide) < 0.5, "punch: and out again (%.1f at most, %.1f left)" % [wide - narrow, after - wide])
	check(cam.global_position.distance_to(at) < 0.05, "punch: the lens has not moved, so it cannot have gone through anything")
	g.get("settings")["shake"] = 0.0
	rig.call("punch_in", pos(), 0.45)
	await _stand(8)
	check(absf(cam.fov - wide) < 0.5, "punch: none with camera shake off (%.1f degrees)" % (wide - cam.fov))
	g.get("settings")["shake"] = 1.0


func _stand(pictures: int) -> void:
	for i in pictures:
		await physics_frame
		await physics_frame
		s.set("velocity", Vector3.ZERO)
		tick({})
		rig.call("_process", 2.0 * DT)


## The lens opens with speed, falls behind when he takes off and catches up when he brakes.
func _speed() -> void:
	var fov: Array[float] = []
	var away: Array[float] = []
	for v: float in [0.0, 4.0, 9.0, 13.0, 16.0]:
		begin(Vector3(-60, 0.05, 150), Vector3.FORWARD, v)
		for i in 150:
			await physics_frame
			s.set("velocity", Vector3(0, 0, -v))
			s.set("virtual_input", {})
			s.call("step", DT)
			rig.call("_process", DT)
		fov.append(cam.fov)
		away.append(Vector2(cam.global_position.x - pos().x, cam.global_position.z - pos().z).length())
	print("speed       lens %s, metres behind %s at 0 4 9 13 16 m/s" % [str(fov.map(func(x: float) -> float: return snappedf(x, 1))), str(away.map(func(x: float) -> float: return snappedf(x, 0.1)))])
	var rising := true
	for i in fov.size() - 1:
		rising = rising and fov[i + 1] > fov[i] + 2.0
	check(rising and fov[-1] - fov[0] >= 22.0, "the lens opens with every step of speed (%s)" % str(fov))
	var k: Dictionary = (rig.get_script() as Script).get_script_constant_map()
	var lag := [0.0, 0.0, 0.0]
	begin(Vector3(-60, 0.05, 150), Vector3.FORWARD, 0.0)
	g.set("special", 1.0)
	for i in 420:
		await physics_frame
		tick({"fwd": 1.0, "boost": 1.0} if i < 240 else {"back": 1.0})
		rig.call("_process", DT)
		var d := Vector2(cam.global_position.x - pos().x, cam.global_position.z - pos().z).length()
		var plain := float(k.HERO_HEIGHT) / (2.0 * lerpf(k.MIN_HERO, k.MIN_HERO_FAST, smoothstep(9.0, 15.0, spd())) * tan(deg_to_rad(cam.fov) * 0.5))
		if i > 20 and i < 200:
			lag[0] = maxf(lag[0], d - minf(k.DIST, plain))
		elif i > 260:
			lag[1] = minf(lag[1], d - minf(k.DIST, plain))
	check(lag[0] > 0.2, "taking off leaves the lens behind (%.2f m)" % lag[0])
	check(lag[1] < -0.12, "braking brings it up behind him (%.2f m)" % lag[1])
