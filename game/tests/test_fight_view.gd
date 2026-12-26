extends "res://tests/play.gd"
## Fights in the yard with the real camera, judged 60 times a second: is the hero covered, is the man who attacks in the
## picture and in the clear, is the point between them seen, does a wall fill the picture, and how fast does the lens turn
## and move. Half the fights are ridden by the filming bot, half are fought almost standing.
## godot --headless --fixed-fps 120 --path . --script res://tests/test_fight_view.gd   (FIGHTS=40 PART=0/3 SECS=6)

const RANGE := 12.0
const WALL := 0.20 ## share of the picture one wall may take before it counts
const TURN_MOST := 5.8 ## rad/s
const MOVE_MOST := 30.0 ## m/s of the lens against him

var cam: Camera3D
var standing := false
var made := 0
var wrong := 0
var sum := {"n": 0, "hero": 0, "an": 0, "out": 0, "att": 0, "cn": 0, "contact": 0, "wall": 0, "part": 0}
var turn_most := 0.0
var move_most := 0.0
var turns: Array[float] = []
var _beat := 0.0
var _frame := 0
var _now := ""
var _after := After.new()


## Last in every picture: the lens and the rider as they stand in it, after everything has moved. (Read between two pictures
## the rider was one step ahead of the lens, and every sudden stop of his counted as a hop of the camera.)
class After extends Node:
	var rig_cam: Camera3D
	var rider: Node3D
	var look := Vector3.FORWARD
	var out := Vector3.ZERO

	func _init() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		if rig_cam != null:
			look = -rig_cam.global_basis.z
			out = rig_cam.global_position - rider.get_global_transform_interpolated().origin


func _run() -> void:
	root.size = Vector2i(1600, 900)
	if not await boot():
		quit(1)
		return
	current_scene = main
	_after.rider = s
	root.add_child(_after)
	cam = (main.get("rig") as Node).get("camera")
	_after.rig_cam = cam
	g.connect("mission_finished", func(_id: String, _t: String, _ok: bool, _r: int) -> void: _results())
	_survey()
	physics_frame.connect(_drive)
	var fights := int(OS.get_environment("FIGHTS")) if OS.has_environment("FIGHTS") else 32
	var part := OS.get_environment("PART").split("/", false)
	var yard: Vector3 = city.get("marks")["yard"]
	for i in fights:
		if part.size() == 2 and i % int(part[1]) != int(part[0]):
			continue
		OS.set_environment("SEED", str(100 + i))
		# the dice that seed themselves, or no two runs fight the same fight
		(load("res://ai/fold.gd") as GDScript).get("_dice").seed = 100 + i
		for n: Node in [s, root.get_node("Sfx")] + main.find_children("*", "", true, false):
			for own: String in ["_rng", "_dice"]:
				var dice: Variant = n.get(own)
				if dice is RandomNumberGenerator:
					(dice as RandomNumberGenerator).seed = 100 + i
		standing = i % 2 == 1
		var face := Vector3.BACK.rotated(Vector3.UP, i * 2.4)
		var at := yard + Vector3(sin(i * 1.7), 0, cos(i * 2.3)) * 7.0
		at.y = 0.2
		if not cast(at + Vector3.UP * 4.0, at + Vector3.UP * 0.4).is_empty():
			at = yard
		var before := sum.duplicate()
		await _scene("fight%d" % i, {"mark": "yard", "at": at, "face": face, "secs": float(OS.get_environment("SECS")) if OS.has_environment("SECS") else 6.0, "crew": 6, "near": 5.0})
		var d := func(k: String) -> int: return int(sum.get(k, 0)) - int(before.get(k, 0))
		print("FIGHT %d stand %d attacker %d outside %d behind_world %d behind_man %d behind_him %d" % [i, int(standing), d.call("an"), d.call("out"), d.call("by_world"), d.call("by_man"), d.call("by_him")])
	_report()
	await _ride_out()
	if fights < 40 and not OS.has_environment("NORING"): # (a measuring run of 40 or more skips it, a film too)
		await _ring()
	print("%d checks, %d failed" % [made, wrong])
	print("ALL PASS" if wrong == 0 else "FAILED")
	quit(0 if wrong == 0 else 1)


## Six brawlers round a man who stands: those who wait keep their distance, keep the line to whoever has the turn free,
## never stand like posts and never all do the same; no more than two attack.
func _ring() -> void:
	driving = false
	for tag: String in ["bot", "mission", "boss_wave", "raid"]:
		crowd.call("clear", tag)
	var at: Vector3 = city.get("marks")["yard"]
	seed(7)
	put(at + Vector3.UP * 0.2, Vector3.BACK)
	var men: Array = []
	for i in 6:
		men.append(crowd.call("spawn", "thug", at + Vector3(sin(i * 1.05), 0, cos(i * 1.05)) * 5.0 + Vector3.UP * 0.3, {"tag": "bot"}))
	var still := {}
	var longest := 0.0
	var waits := 0
	var close := 0
	var pairs := 0
	var lane := 0
	var laned := 0
	var most := 0
	var alike := 0
	var looks := 0
	for i in 20 * 120:
		await physics_frame
		g.set("hp", g.get("max_hp"))
		s.set("virtual_input", {"back": 1.0} if flat(vel()).length() > 0.3 else {})
		if i < 4 * 120 or i % 12 != 0:
			continue
		var tokens: Array = crowd.get("_tokens")
		most = maxi(most, tokens.size())
		var waiting: Array = men.filter(func(a: Variant) -> bool: return is_instance_valid(a) and a.get("alive") and a.get("mode") == 2 and float(a.get("engage_t")) < 0.0 \
			and load("res://ai/duet.gd").call("of", a) == null) # in a move with another man he is not waiting
		var doing := {}
		for a: Node3D in waiting:
			var id := a.get_instance_id()
			still[id] = float(still.get(id, 0.0)) + 0.1 if (a.get("velocity") as Vector3).length() < 0.25 else 0.0
			longest = maxf(longest, still[id])
			waits += 1
			doing[a.get("pastime")] = int(doing.get(a.get("pastime"), 0)) + 1
			for b: Node3D in waiting:
				if b != a and b.get_instance_id() > id:
					pairs += 1
					close += 1 if a.global_position.distance_to(b.global_position) < 1.8 else 0
			for man: Variant in tokens:
				if is_instance_valid(man) and man != a:
					var p := pos() * Vector3(1, 0, 1)
					var on := Geometry3D.get_closest_point_to_segment(a.global_position * Vector3(1, 0, 1), p, (man as Node3D).global_position * Vector3(1, 0, 1))
					laned += 1
					lane += 1 if on.distance_to(a.global_position * Vector3(1, 0, 1)) < 0.8 else 0
		if waiting.size() >= 4:
			looks += 1
			alike += 1 if doing.size() < 3 else 0
	print("ring: two waiting closer than 1.8 m %.1f%%, in the attacker's line %.1f%%, longest a man stood still %.1f s, most attackers %d, under three kinds of waiting %.1f%%" % [100.0 * close / maxf(1, pairs), 100.0 * lane / maxf(1, laned), longest, most, 100.0 * alike / maxf(1, looks)])
	_want(waits > 200, "there were men waiting (%d looks)" % waits)
	_want(close <= pairs * 0.04, "men who wait keep their distance (%.1f%% closer than 1.8 m)" % (100.0 * close / maxf(1, pairs)))
	_want(lane <= laned * 0.05, "the line to the attacker is free (%.1f%%)" % (100.0 * lane / maxf(1, laned)))
	_want(longest < 2.5, "nobody who waits stands like a post (%.1f s)" % longest)
	_want(most <= 2, "no more than two attack at once (%d)" % most)
	_want(alike <= looks * 0.1, "they do different things (%.1f%% of looks fewer than three)" % (100.0 * alike / maxf(1, looks)))


func _want(ok: bool, what: String) -> void:
	made += 1
	wrong += 0 if ok else 1
	print("  %s: %s" % ["ok" if ok else "FAIL", what])


## Almost standing: braking, turning to the nearest man, a swing every second and a half.
func _drive() -> void:
	if not standing:
		super()
		return
	if not driving or paused:
		return
	clock += TICK
	t += TICK
	var v := {}
	var near: Node3D = null
	for a: Node3D in crowd.get("actors"):
		if is_instance_valid(a) and a.get("alive") and a.get("hostile") and (near == null or a.global_position.distance_to(pos()) < near.global_position.distance_to(pos())):
			near = a
	var speed := flat(vel()).length()
	if speed > 2.0:
		v["back"] = 1.0
	_beat += TICK
	if near != null:
		if speed < 2.5 and fmod(_beat, 1.4) < 0.5:
			steer(v, near.global_position)
		if fmod(_beat, 1.4) > 0.45 and fmod(_beat, 1.4) < 0.5 and near.global_position.distance_to(pos()) < 3.5:
			tap(v, "attack")
	s.set("virtual_input", v)


func _watch(_name: String, seconds: float, _finish: float = 0.0) -> void:
	_now = _name
	var looked := Vector3.ZERO
	var arm := Vector3.ZERO
	var was := pos()
	var settle := 0
	for i in int(seconds * 60.0):
		for k in 2:
			await process_frame
			# FRAMES=dir (windowed, --fixed-fps 60): every picture as drawn, for a film without the movie writer
			if OS.has_environment("FRAMES"):
				root.get_texture().get_image().save_jpg("%s/%05d.jpg" % [OS.get_environment("FRAMES"), _frame], 0.92)
				_frame += 1
		g.set("hp", g.get("max_hp"))
		if paused or (main.get("rig") as Node).get("mode") != 0:
			looked = Vector3.ZERO
			continue
		var look := _after.look
		var out := _after.out
		var jumped := was.distance_to(pos()) > 0.5 # thrown back to the street by the game: no move of the lens
		# (nor is the highlight cut of a big combo, rider alone: an edit on purpose, there and back)
		settle = 8 if jumped or float((main.get("rig") as Node).get("_cut_t")) > 0.0 else maxi(0, settle - 1)
		was = pos()
		if looked != Vector3.ZERO and i > 20 and settle == 0 and Engine.time_scale > 0.99 and st() != DOWN:
			var turned := looked.angle_to(look) * 60.0
			turns.append(turned)
			turn_most = maxf(turn_most, turned)
			move_most = maxf(move_most, arm.distance_to(out) * 60.0)
			if turned > TURN_MOST * 1.1 or arm.distance_to(out) * 60.0 > MOVE_MOST: # always said: it is rare and hard to call back
				var r: Node = main.get("rig")
				print("JUMP %s %d turn %.1f move %.1f st %d lens %s was %s brawl %s ring %s wallw %.2f vertw %.2f vert %s moment %.2f cut %.2f mode %d hero %s scale %.2f orbit %.2f struck %.2f ringtight %s aside %.2f" % [_name, i, turned, arm.distance_to(out) * 60.0, st(), out.snappedf(0.01), arm.snappedf(0.01),
						r.get("_in_brawl"), r.get("_ring_on"), r.get("_wall_w"), r.get("_vert_w"), s.get("vert"), r.get("_moment"), r.get("_cut_t"), r.get("mode"), pos().snappedf(0.1), Engine.time_scale, r.get("_orbit_idle"), r.get("_struck_t"), r.get("_ring_tight"), r.get("_aside")])
		looked = look
		arm = out
		if i > 30:
			_judge()
		if OS.has_environment("OUTDIR") and i % 45 == 40 and DisplayServer.get_name() != "headless":
			root.get_texture().get_image().save_jpg("%s/%s_%03d.jpg" % [OS.get_environment("OUTDIR"), _name, i], 0.85)


## Counted for all fights, and once more (s_) for the standing ones, which are the brawls a player looks at longest.
func _add(key: String, by: int = 1) -> void:
	sum[key] = int(sum.get(key, 0)) + by
	if standing:
		sum["s_" + key] = int(sum.get("s_" + key, 0)) + by


func _judge() -> void:
	if st() == DOWN or s.get("vert"):
		return
	var eye := cam.global_position
	var men: Array[Node3D] = []
	var attacker: Node3D = null
	var most := -1.0
	for a: Node3D in crowd.get("actors"):
		if not is_instance_valid(a) or not a.is_visible_in_tree() or not a.get("alive") or not a.get("hostile") or a.global_position.distance_to(pos()) > RANGE or absf(a.global_position.y - pos().y) > 3.0:
			continue
		if not _ray(pos() + Vector3.UP * 1.3, a.global_position + Vector3.UP * 1.3).is_empty():
			continue
		men.append(a)
		if a.has_method("winding") and (a.call("winding") or float(a.get("engage_t")) >= 0.0):
			var due := 1.0 + float(a.call("urgency")) if a.call("winding") else 0.5 - 0.02 * a.global_position.distance_to(pos())
			if due > most:
				most = due
				attacker = a
	if men.is_empty():
		return
	_add("n")
	var hidden := 0
	for h: float in [0.7, 1.15, 1.6]:
		hidden += 1 if _covered(eye, pos() + Vector3.UP * h, null, false) else 0
	_add("hero", int(hidden >= 2))
	_add("part", int(hidden >= 1))
	if attacker != null:
		var tall: float = attacker.get("height")
		var chest := attacker.global_position + Vector3.UP * tall * 0.65
		var head := attacker.global_position + Vector3.UP * tall * 0.9
		_add("an")
		if not cam.is_position_in_frustum(chest):
			_add("out")
			_add("att")
			if OS.has_environment("TRACE"):
				var rig: Node = main.get("rig")
				var rel := attacker.global_position - eye
				print("OUT stand %d dist %.1f mode %d engage %.2f ring %s wall_w %.1f vert_w %.1f yawoff %.0f pitchoff %.0f behind %s speed %.1f foes %d gunner %s" % [int(standing), attacker.global_position.distance_to(pos()), attacker.get("mode"), attacker.get("engage_t"), rig.get("_ring_on"), rig.get("_wall_w"), rig.get("_vert_w"),
						rad_to_deg(Vector2(-cam.global_basis.z.x, -cam.global_basis.z.z).angle_to(Vector2(rel.x, rel.z))), rad_to_deg(asin(clampf(rel.normalized().y, -1.0, 1.0)) - asin(clampf(-cam.global_basis.z.y, -1.0, 1.0))), cam.is_position_behind(chest), flat(vel()).length(), rig.get("_foes").size(), attacker.get("gunner")])
		elif _covered(eye, chest, attacker, true) and _covered(eye, head, attacker, true):
			_add("att")
			# (for the print only: a wall, else another man, else the hero himself)
			var by := "by_world" if not _ray(chest, eye).is_empty() or not _ray(head, eye).is_empty() else "by_man" if _covered(eye, chest, attacker, false) or _covered(eye, head, attacker, false) else "by_him"
			_add(by)
		if attacker.global_position.distance_to(pos()) < 3.5:
			var mid := (chest + pos() + Vector3.UP * 1.15) * 0.5
			_add("cn")
			_add("contact", int(not cam.is_position_in_frustum(mid) or _covered(eye, mid, attacker, false)))
	var view := cam.get_viewport().get_visible_rect().size
	# how big he stands, and whether the city still shows
	_add("tall", roundi(1000.0 * absf(cam.unproject_position(pos()).y - cam.unproject_position(pos() + Vector3.UP * 1.75).y) / view.y))
	# where the horizon stands: at a fifth of the height or lower there is a strip of city and neon above the ground
	var down := asin(clampf(cam.global_basis.z.y, -1.0, 1.0))
	_add("sky", int(0.5 - tan(down) / (2.0 * tan(deg_to_rad(cam.fov) * 0.5)) >= 0.2))
	_add("pitch", roundi(rad_to_deg(down) * 10.0))
	var faces := {}
	var big := 0
	for i in 144:
		var hit := _ray(eye, eye + cam.project_ray_normal(Vector2((i % 16 + 0.5) / 16.0, (i / 16 + 0.5) / 9.0) * view) * RANGE)
		if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.5:
			var id := hash([hit.collider_id, hit.shape])
			faces[id] = int(faces.get(id, 0)) + 1
			big = maxi(big, faces[id])
	_add("wall", int(big > 144 * WALL))
	if standing and big > 144 * WALL and OS.has_environment("TRACE"):
		var r: Node = main.get("rig")
		print("WALL %s share %.0f hero %s lens %s ring %s pick %s wallshare %.2f room %.2f wallw %.2f foes %d" % [_now, big / 1.44, pos().snappedf(0.1), (eye - pos()).snappedf(0.1), r.get("_ring_on"), r.get("_ring_pick"), r.get("_ring_wall")[r.get("_ring_pick")] if r.get("_ring_wall").size() > 0 else -1.0, r.get("_room"), r.get("_wall_w"), r.get("_foes").size()])


## Is `at` hidden from `eye` by the world, by a standing body (not `of`), or, with `by_him`, by the hero's own?
func _covered(eye: Vector3, at: Vector3, of: Node3D, by_him: bool) -> bool:
	if not _ray(at, eye).is_empty():
		return true
	var far := eye.distance_to(at)
	for a: Node3D in crowd.get("actors"):
		if a == of or not is_instance_valid(a) or not a.is_visible_in_tree() or float(a.get("_fade")) >= 0.5 or a.get("mode") == 11 and a.get("alive") or not a.get("alive"):
			continue
		var tall: float = a.get("height") if "height" in a else 1.8
		var close := Geometry3D.get_closest_points_between_segments(a.global_position + Vector3.UP * 0.2, a.global_position + Vector3.UP * (tall - 0.15), eye, at)
		if close[0].distance_to(close[1]) < 0.28 and close[1].distance_to(eye) < far - 0.4:
			return true
	if by_him:
		var close := Geometry3D.get_closest_points_between_segments(pos() + Vector3.UP * 0.2, pos() + Vector3.UP * 1.6, eye, at)
		if close[0].distance_to(close[1]) < 0.26 and close[1].distance_to(eye) < far - 0.4:
			return true
	return false


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _report() -> void:
	turns.sort()
	var t95: float = turns[int(turns.size() * 0.95)] if not turns.is_empty() else 0.0
	print("RAW ", JSON.stringify(sum.merged({"turn": turn_most, "turn95": t95, "move": move_most})))
	var n := maxf(1.0, sum.n)
	var an := maxf(1.0, sum.an)
	print("pictures %d | hero covered %.1f%% (in part %.1f%%) | attacker outside %.1f%%, outside or covered %.1f%% of %d | contact unseen %.1f%% of %d | wall over 20%% in %.1f%% | most turn %.2f rad/s (95 of 100: %.2f), most move %.1f m/s" % [sum.n,
			100.0 * sum.hero / n, 100.0 * sum.part / n, 100.0 * sum.out / an, 100.0 * sum.att / an, sum.an, 100.0 * sum.contact / maxf(1.0, sum.cn), sum.cn, 100.0 * sum.wall / n, turn_most, t95, move_most])
	_want(sum.n > 500, "%d pictures of fights" % sum.n)
	# Guards against a fall back, set above the spread of short samples: the figure to judge by is that of 40 fights or more.
	# the brawls on foot, where a player looks longest; on the board the man behind a rider is behind the lens
	var mine := maxf(1.0, float(sum.get("s_n", 0)))
	var theirs := maxf(1.0, float(sum.get("s_an", 0)))
	_want(int(sum.get("s_hero", 0)) <= mine * 0.02, "standing: he is covered in %.1f%%" % (100.0 * int(sum.get("s_hero", 0)) / mine))
	_want(int(sum.get("s_att", 0)) <= theirs * 0.16, "standing: the attacker is outside or covered in %.1f%%" % (100.0 * int(sum.get("s_att", 0)) / theirs))
	_want(int(sum.get("s_wall", 0)) <= mine * 0.10, "standing: a wall takes over a fifth in %.1f%%" % (100.0 * int(sum.get("s_wall", 0)) / mine))
	_want(turn_most <= TURN_MOST * 1.1, "the largest turn of the view is %.2f rad/s" % turn_most)
	_want(move_most <= MOVE_MOST, "the largest move of the lens round him is %.1f m/s" % move_most)
