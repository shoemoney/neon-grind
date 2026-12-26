extends SceneTree
## The audience at the skate spots: its places are off every riding line, it comes and goes with the skater, takes its numbers
## from the walkers, answers what he does, dodges him and runs from a fight.
## godot --headless --fixed-fps 120 --path . --script res://tests/test_audience.gd

const DT := 1.0 / 120.0
var AudienceT: GDScript
var g: Node
var city: Node3D
var player: Node3D
var crowd: Node3D
var aud: Node3D
var cam: Camera3D
var failures := 0
var twins := 0 ## samples in which two neighbours did the same thing
var samples := 0
var empty := 0 ## frames in which a chair stood there for nobody
var _t := 0.0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func wait(seconds: float, each: Callable = Callable()) -> void:
	for i in ceili(seconds / DT):
		if each.is_valid():
			each.call()
		await process_frame
		_t += DT
		if i % 30 == 0:
			_neighbours()
		_empty_chairs()


## A chair is never there without the man who sits on it: not before he is, not after he has gone or run off.
func _empty_chairs() -> void:
	if aud == null:
		return
	var chairs: Dictionary = aud.get("_chairs")
	var stray := aud.get_child_count() - chairs.size() # a chair nobody owns
	for f: Variant in chairs:
		var c: Node3D = chairs[f]
		# a dodge takes him a few steps; running off or going home must take the chair along, and one he is shoved far from
		# is not shown until he is back
		if not is_instance_valid(f) or not f in aud.get("fans") or f.get("mode") == 4 or c.visible and Vector2(f.global_position.x - c.global_position.x, f.global_position.z - c.global_position.z).length() > 5.0:
			stray += 1
	empty += maxi(stray, 0)


func until(cond: Callable, seconds: float) -> bool:
	var end := _t + seconds
	while _t < end:
		if cond.call():
			return true
		await wait(0.1)
	return cond.call()


func _neighbours() -> void:
	var fans: Array = aud.get("fans") if aud else []
	for i in fans.size():
		for j in range(i + 1, fans.size()):
			var a: Node3D = fans[i]
			var b: Node3D = fans[j]
			if not a.get("clip") in ["", "fan_five", "clap"] and a.call("at_ease") and b.call("at_ease") and a.global_position.distance_to(b.global_position) < 1.9:
				samples += 1
				twins += int(a.get("clip") == b.get("clip"))


## Stand the skater there; the camera looks the other way from `from`.
func put(at: Vector3, from: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	var away := (at - from) * Vector3(1, 0, 1)
	away = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
	cam.look_at_from_position(at + Vector3.UP * 2.5, at + away * 10.0 + Vector3.UP * 2.0)


## That far from the first knot of the spot, on a side from which no other spot is nearer; from 32 m on also from every other
## knot of its own, so that they may gather.
func beside(i: int, dist: float) -> Vector3:
	var c: Vector3 = AudienceT.call("knots", i)[0]
	var spots: Array = AudienceT.get_script_constant_map()["SPOTS"]
	for further in 12:
		for turn in 16:
			var at := c + Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 16.0) * (dist + further * 3.0)
			var mine: float = AudienceT.call("gap", i, at)
			if (dist < 32.0 or mine > 32.0) and range(spots.size()).all(func(o: int) -> bool: return o == i or float(AudienceT.call("gap", o, at)) > mine + 1.0):
				if aud != null:
					put(at, c) # two spots may share a terrace: from here the game has to choose this one
					if int(aud.call("_best", at)) != i:
						continue
				return at
	return c + Vector3.FORWARD * dist


func present(i: int) -> bool:
	var n: int = aud.get("wanted")
	return aud.get("spot") == i and n >= 6 and (aud.get("fans") as Array).size() == n


func _run() -> void:
	await process_frame
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 7)
	var t0 := Time.get_ticks_msec()
	g = root.get_node("G")
	g.save_enabled = false
	g.state = "play"
	AudienceT = load("res://ai/audience.gd")
	city = load("res://world/city.gd").new()
	root.add_child(city)
	city.build()
	var stub: GDScript = load("res://tests/ai_stub.gd")
	player = stub.StubPlayer.new()
	root.add_child(player)
	g.player = player
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	for i in 3:
		await physics_frame
	crowd = load("res://ai/crowd.gd").new()
	crowd.ambient_gangs = false
	root.add_child(crowd)
	aud = crowd.get("audience")
	var spots: Array = AudienceT.get_script_constant_map()["SPOTS"]

	_posts(spots)

	for i in spots.size():
		var name_: String = spots[i][0]
		put(beside(i, 45.0), AudienceT.call("centre", i))
		var came := await until(present.bind(i), 5.0)
		check(came, "%s: %d of %d gather as he comes within 45 m" % [name_, (aud.get("fans") as Array).size(), aud.get("wanted")])
		if not came:
			continue
		await wait(0.5)
		var off := 0.0
		for k in (aud.get("fans") as Array).size():
			var f: Node3D = aud.get("fans")[k]
			var post: Vector3 = f.get("post")
			off = maxf(off, Vector2(f.global_position.x - post.x, f.global_position.z - post.z).length())
		check(off < 0.7, "%s: everybody in his place (%.2f m at most)" % [name_, off])
		for k: Vector3 in AudienceT.call("knots", i): # one knot after the other: nobody is posed behind the lens
			cam.look_at_from_position(k + Vector3(6, 3, 6), k + Vector3.UP)
			await wait(1.0)
		var sat := 0
		var high := 0.0
		var last: Vector3 = AudienceT.call("knots", i)[-1]
		for f: Node3D in aud.get("fans"):
			if f.get("seated") and f.global_position.distance_to(last) < 8.0:
				sat += 1
				high = maxf(high, _sole(f))
		check(high < 0.05, "%s: %d sit with their feet on the ground (%.2f m over it at most)" % [name_, sat, high])
		var held := (aud.get("fans") as Array).filter(func(f: Node3D) -> bool: return f.call("holds") != "").size()
		check(held >= 2 or load("res://player/held.gd").call("mesh", "flag") == null, "%s: %d of them carry something" % [name_, held])
		put((AudienceT.call("centre", i) as Vector3) + Vector3(0, 0, 500), AudienceT.call("centre", i))
		var went := await until(func() -> bool: return aud.get("spot") == -1, 2.0)
		await process_frame
		var chairs := aud.get_children().size()
		check(went and (aud.get("fans") as Array).is_empty() and chairs == 0, "%s: gone with their chairs once he is far (%d chairs left)" % [name_, chairs])

	await _headcount()
	await _reactions()
	await _room_for_him()
	await _fight()
	await _cleared()
	await _bare()
	await _bodies()
	await _bearing()

	check(empty == 0, "no chair without its sitter in any frame (%d)" % empty)
	check(samples > 500 and twins == 0, "neighbours never do the same thing at once (%d of %d samples)" % [twins, samples])
	print("%d failures, %.0f s" % [failures, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if failures else 0)


# ---------------------------------------------------------------- the places

func _flat(a: Vector3, b: Vector3, p: Vector3) -> float:
	var ab := Vector2(b.x - a.x, b.z - a.z)
	var t := clampf(Vector2(p.x - a.x, p.z - a.z).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
	return Vector2(a.x, a.z).lerp(Vector2(b.x, b.z), t).distance_to(Vector2(p.x, p.z))


func _line_gap(p: Vector3, lines: Array) -> float:
	var d := 99.0
	for r: Rail in lines:
		for i in r.points.size() - 1:
			var a := r.points[i]
			var b := r.points[i + 1]
			if minf(a.y, b.y) - p.y < 3.0 and p.y - maxf(a.y, b.y) < 2.0:
				d = minf(d, _flat(a, b, p))
	return d


func _posts(spots: Array) -> void:
	var space: PhysicsDirectSpaceState3D = city.get_world_3d().direct_space_state
	var shape := CylinderShape3D.new()
	shape.radius = 0.45
	shape.height = 1.8
	var joins: Array = city.get_node("SkateParks").get("kit").joins
	check(spots.size() >= 4 and spots.size() <= 6, "%d spots" % spots.size())
	for spot: Array in spots:
		var bad: PackedStringArray = []
		var posts: Array = spot[3]
		var chairs := 0
		for k in posts.size():
			var post: Array = posts[k]
			chairs += int(post[2])
			var p: Vector3 = AudienceT.call("post_at", spots.find(spot), post)
			var down := func(at: Vector3) -> float:
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN * 3.0, 1))
				return -99.0 if hit.is_empty() else (hit.position as Vector3).y
			var y: float = down.call(p)
			var why := ""
			if absf(y - p.y) > 0.1:
				why = "ground at %.2f" % y
			p.y = y
			for r: float in ([] if post.size() > 4 else [0.6, 1.3, 2.0]): # on a stand the drop behind is the point
				for i in 12:
					if absf(float(down.call(p + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * i / 12.0))) - y) > 0.08 and why == "":
						why = "no level ground %.1f m round" % r
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = shape
			q.transform = Transform3D(Basis(), p + Vector3.UP * 1.02)
			q.collision_mask = 1
			if post.size() > 4: # the steps of his own stand are round him
				q.exclude = get_nodes_in_group("crowd_stand").map(func(n: Node) -> RID: return (n as StaticBody3D).get_rid())
			if not space.intersect_shape(q, 1).is_empty():
				why = "something stands there"
			if _line_gap(p, city.rails) < 3.0:
				why = "%.1f m from a rail" % _line_gap(p, city.rails)
			if _line_gap(p, city.walks) < 2.0:
				why = "on the pavement loop"
			if _line_gap(p, city.lanes) < 5.0:
				why = "on the road"
			for j: Dictionary in joins:
				if absf(j.foot.y - y) < 2.0 and Vector2(j.foot.x - p.x, j.foot.z - p.z).length() < 3.5:
					why = "at a ramp's foot"
			for m: Node in get_nodes_in_group("launchers"):
				var lip: Vector3 = (m as Node3D).global_position
				var fwd: Vector3 = m.get_meta("forward")
				var to: Vector3 = lip + fwd * 8.0 if m.has_meta("rail") else m.get_meta("target")
				if _flat(lip - fwd * 8.0, to + fwd * 4.0, p) < maxf(3.5, float(m.get_meta("half")) + 2.5): # a wide jump wants more room
					why = "in a take-off or landing"
			var line: Array = spot[1]
			for j in line.size() - 1:
				if _flat(line[j], line[j + 1], p) < 3.2 and absf(line[j].y - p.y) < 2.0:
					why = "in the lane he rides past them"
			for j in posts.size():
				if j != k and Vector2(posts[j][0] - post[0], posts[j][1] - post[1]).length() < 0.7:
					why = "on top of post %d" % j
			if why != "":
				bad.append("%d (%.1f, %.1f) %s" % [k, p.x, p.z, why])
		var thin := false # a knot of fewer than three is no crowd
		for k: Vector3 in AudienceT.call("knots", spots.find(spot)):
			thin = thin or posts.filter(func(o: Array) -> bool: return Vector2(o[0] - k.x, o[1] - k.z).length() < 6.0).size() < 3
		check(bad.is_empty() and not thin and posts.size() >= 10 and posts.size() <= (20 if spot[0] == "plaza" else 14) and chairs >= 2 and chairs <= 4, "%s: %d posts, %d chairs, all clear %s" % [spot[0], posts.size(), chairs, ", ".join(bad)])


# ---------------------------------------------------------------- how they stand

## Nobody in anybody, nobody stands like the one beside him, and a noise maker hangs while nothing happens.
func _bearing() -> void:
	aud.set("enabled", true)
	aud.set("_shunned", {})
	crowd.set("ambient_gangs", false)
	put(beside(0, 14.0), AudienceT.call("centre", 0))
	await until(present.bind(0), 8.0)
	cam.look_at_from_position(AudienceT.call("knots", 0)[2] + Vector3(5, 3, 5), AudienceT.call("knots", 0)[2])
	aud.set("mood", 0.0)
	await wait(4.0)
	var fans: Array = aud.get("fans")
	var up := fans.filter(func(f: Node3D) -> bool: return not f.get("seat"))
	(up[1] as Node3D).set("post", (up[0].get("post") as Vector3) + Vector3(0.3, 0, 0)) # one is given a place inside another
	await wait(8.0)
	var least := 99.0
	var alike := 0
	var ways := {}
	var noisy := 0
	var high := 0.0
	for f: Node3D in fans:
		var vis := f.get("vis") as Humanoid
		ways[vis.stand_as] = true
		for o: Node3D in fans:
			if o == f or f.global_position.distance_to(o.global_position) > 3.0:
				continue
			alike += int((o.get("vis") as Humanoid).stand_as == vis.stand_as)
			if not f.get("seated"):
				least = minf(least, Vector2(f.global_position.x - o.global_position.x, f.global_position.z - o.global_position.z).length())
		if f.call("holds") in ["sticks", "stick"]:
			noisy += 1
			var hand := vis.skeleton.global_transform * vis.skeleton.get_bone_global_pose(vis.skeleton.find_bone("hand.R")).origin
			high = maxf(high, hand.y - f.global_position.y)
	check(fans.size() >= 6 and least > 0.75, "whoever stands has room: %.2f m to the nearest at the least" % least)
	check(ways.size() >= 6 and alike == 0, "%d ways to stand, and no two within 3 m stand the same way (%d)" % [ways.size(), alike])
	check(noisy == 0 or high < 1.15, "%d noise makers hang while nothing happens (hand %.2f m up at most)" % [noisy, high])


# ---------------------------------------------------------------- numbers

func walking() -> int:
	var n := 0
	for a: Node in crowd.get("actors"):
		n += int(str(a.get("kind")).begins_with("ped") and not a.get("loiter"))
	return n


func _headcount() -> void:
	aud.set("enabled", false)
	var at := Vector3(20, 0.2, 22) # in the middle of the plaza, pavements all round, looking away from both its knots
	put(at, at + Vector3(0, 0, 20))
	await wait(15.0)
	var without := walking()
	var usual := int(crowd.call("walkers"))
	aud.set("enabled", true)
	var came := await until(present.bind(0), 5.0)
	await wait(6.0)
	var there := (aud.get("fans") as Array).size()
	check(came and there >= 6 and without >= usual - 4 and walking() + there <= usual,
		"%d walk and %d watch, of %d who walked without them (%d walk as a rule)" % [walking(), there, without, usual])


# ---------------------------------------------------------------- what they make of him

func _told(what: Callable, name_: String, least: int) -> void:
	for f: Node in aud.get("fans"):
		f.set("reacted_at", -1.0)
	var t0: float = aud.get("clock")
	what.call()
	await wait(1.0)
	var times: Array[float] = []
	for f: Node in aud.get("fans"):
		var at: float = f.get("reacted_at")
		if at >= t0:
			times.append(at - t0)
	times.sort()
	var spread := 0.0 if times.is_empty() else times[-1] - times[0]
	var kinds := {}
	for f: Node in aud.get("fans"):
		kinds[f.get("clip")] = true
	check(times.size() >= least and spread > 0.25 and kinds.size() >= 3,
		"%s: %d answer within a second, %.2f s apart, %d different things" % [name_, times.size(), spread, kinds.size()])


func _reactions() -> void:
	put(beside(0, 14.0), AudienceT.call("centre", 0) + Vector3(0, 0, 0))
	await until(present.bind(0), 5.0)
	await wait(2.0)
	aud.set("mood", 0.0)
	g.trick_landed.emit("Kickflip", 600)
	g.air_ended.emit(1.2, 2.0)
	g.grind_started.emit("rail")
	var up: float = aud.get("mood")
	check(up > 0.25, "tricks, air and grinds near them lift the mood (%.2f)" % up)
	await wait(12.5)
	check(float(aud.get("mood")) == 0.0, "and it is over 12 s later")
	g.combo_updated.emit("x", 500, 3)
	await wait(1.0)
	var tense := 0
	for f: Node in aud.get("fans"):
		tense += int(str(f.get("clip")) in ["watch_a", "watch_b", "crossed", "film", "", "fan_tight", "sit_fist", "sit_elbows", "sit_spread"])
	check(tense >= (aud.get("fans") as Array).size() - 2, "a live combo keeps them tense (%d of them)" % tense)
	await _told(func() -> void: g.combo_banked.emit(8000, "x"), "a big combo banked", 6)
	check(float(aud.get("mood")) > 0.9, "and they are on their feet (mood %.2f)" % float(aud.get("mood")))
	await wait(4.0)
	player.state = 6
	await _told(func() -> void: g.bailed.emit(), "a bail", 6)
	await wait(1.0)
	for f: Node in aud.get("fans"):
		f.set("reacted_at", -1.0)
	player.state = 0
	await _claps("he gets up and they clap him on", 3, 3.0)
	await wait(1.0)
	await _told(func() -> void: g.combo_lost.emit(), "a combo lost", 3)
	await wait(4.0)
	g.combo_banked.emit(500, "x")
	await _claps("a small bank is clapped", 3, 2.5)


# ---------------------------------------------------------------- feet

## How far the lower of his two soles is over the ground he is posted on.
func _sole(f: Node3D) -> float:
	var vis: Node3D = f.get("vis")
	var skeleton: Skeleton3D = vis.get("skeleton")
	var rest: PackedVector3Array = vis.get("_rest_p")
	var low := 9.0
	for i: int in [10, 16]:
		var foot: Vector3 = (vis.call("_space") as Transform3D) * (vis.call("solved", i) as Vector3)
		low = minf(low, foot.y - (f.get("post") as Vector3).y - rest[i].y * vis.scale.y * (vis.get("_build_scale") as Vector3).y)
	return low


# ---------------------------------------------------------------- hands

## From his left palm to his right, along his own right: below nothing, one hand has gone through the other.
func _palms(vis: Node3D) -> float:
	var skeleton: Skeleton3D = vis.get("skeleton")
	var at: Array[Vector3] = []
	for side: String in ["L", "R"]:
		var t := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("hand." + side))
		at.append(t.origin + t.basis.y.normalized() * 0.085 * float(vis.get("height")) / 1.8)
	return (at[0].distance_to(at[1])) * signf((at[1] - at[0]).dot(vis.global_transform.basis.x))


## Nearest and widest of everybody in `bodies` who claps, over `seconds`.
func _measure(bodies: Callable, seconds: float) -> Dictionary:
	var seen := {} ## body -> [nearest, widest]
	await wait(seconds, func() -> void:
		for vis: Node3D in bodies.call():
			if vis.call("clapping") and float(vis.get("_clap_w")) >= 1.0: # on the way there it starts from whatever he did before
				var d := _palms(vis)
				var both: Array = seen.get(vis, [9.0, -9.0])
				seen[vis] = [minf(both[0], d), maxf(both[1], d)])
	return seen


func _judge(seen: Dictionary, name_: String, least: int) -> void:
	var shut := [9.0, -9.0]
	var wide := 9.0
	for vis: Variant in seen:
		shut = [minf(shut[0], seen[vis][0]), maxf(shut[1], seen[vis][0])]
		wide = minf(wide, seen[vis][1])
		if OS.has_environment("HANDS") and (seen[vis][0] < 0.015 or seen[vis][0] > 0.045):
			print("    %s %s h=%.2f %.3f .. %.3f %s" % [vis.get("kind"), vis.get("model_kind"), vis.get("height"), seen[vis][0], seen[vis][1], vis.get("_holds")])
	check(seen.size() >= least and shut[0] > 0.015 and shut[1] < 0.045 and wide > 0.08,
		"%s: %d pairs of hands, palms meet at %.3f to %.3f m and part to %.2f m or more" % [name_, seen.size(), shut[0], shut[1], wide])


func _claps(name_: String, least: int, seconds: float) -> void:
	cam.look_at(AudienceT.call("nearest", aud.get("spot"), player.global_position) + Vector3.UP) # nobody is posed behind the lens
	_judge(await _measure(func() -> Array: return (aud.get("fans") as Array).map(func(f: Node) -> Node3D: return f.get("vis")), seconds), name_, least)


## Every body there is, not only those who happened to come.
func _bodies() -> void:
	var people: GDScript = load("res://player/people.gd")
	var humanoid: GDScript = load("res://player/humanoid.gd")
	var list: Array = []
	for e: Array in people.call("everybody"):
		var h: Node3D = humanoid.call("create", e[0], e[1])
		root.add_child(h)
		h.position = player.global_position + Vector3(list.size() % 12, 0, list.size() / 12)
		if h.get("_brolly"):
			h.get("_brolly").set("away", true)
		list.append(h)
	var middle := player.global_position + Vector3(6, 1, 4)
	cam.look_at_from_position(middle + Vector3(0, 9, -14), middle)
	await wait(0.2)
	for h: Node3D in list:
		h.call("play_action", "clap" if h.get_index() % 2 else "clap_wild")
	var seen := await _measure(func() -> Array: return list, 1.6)
	_judge(seen, "all %d bodies can" % list.size(), list.size())
	for h: Node in list:
		h.queue_free()


# ---------------------------------------------------------------- never in his way

func _close(time: Dictionary) -> void:
	for f: Node3D in aud.get("fans"):
		var gap := f.global_position - player.global_position
		if Vector2(gap.x, gap.z).length() < 1.2 and absf(gap.y) < 2.0 and f.call("at_ease"):
			time[f] = float(time.get(f, 0.0)) + DT


func _room_for_him() -> void:
	await wait(4.0)
	var inside := {}
	for speed: float in [9.0, 4.0, 1.0]:
		var fans: Array = aud.get("fans")
		# through the row of them, then up to one in his place
		var low := fans.filter(func(f: Node3D) -> bool: return (f.get("post") as Vector3).y < 1.0) # those on a deck he rides under
		var a: Vector3 = low[0].get("post")
		var b: Vector3 = low[2].get("post")
		var way := (b - a).normalized()
		var from := a - way * 6.0
		player.global_position = from
		player.velocity = way * speed
		await wait(14.0 / speed if speed > 1.0 else 9.0, func() -> void:
			player.global_position += player.velocity * DT
			_close(inside))
		player.velocity = Vector3.ZERO
		await wait(1.0, _close.bind(inside))
		player.global_position = from
		await wait(3.0)
	var worst := 0.0
	for f: Node in inside:
		worst = maxf(worst, inside[f])
	check(worst < 0.25, "nobody stays within 1.2 m of him without getting out of the way (%.2f s at worst)" % worst)


# ---------------------------------------------------------------- trouble

func _fight() -> void:
	put(beside(0, 20.0), AudienceT.call("centre", 0))
	await until(present.bind(0), 5.0)
	await wait(3.0)
	var at: Vector3 = AudienceT.call("centre", 0)
	var thug: Node3D = crowd.call("spawn", "thug", at + Vector3(-6, 0.1, 0), {"tag": "mission"})
	thug.set_physics_process(false)
	thug.set("alive", true)
	await wait(1.5)
	var away := 0
	var n := (aud.get("fans") as Array).size()
	for f: Node3D in aud.get("fans"):
		away += int(f.get("mode") == 4 or f.global_position.distance_to(f.get("post")) > 2.0)
	check(n >= 6 and away >= n - 1, "a fight breaks out: %d of %d get up and run" % [away, n])
	check(aud.get_child_count() == 0, "and take their chairs with them")
	crowd.call("clear", "mission")
	put(at + Vector3(0, 0, 500), at)
	await until(func() -> bool: return aud.get("spot") == -1, 3.0)
	put(beside(0, 45.0), at)
	await wait(2.0)
	check(aud.get("spot") != 0, "and the place stays empty for a while")


# ---------------------------------------------------------------- the public build

func _cleared() -> void:
	put(beside(3, 45.0), AudienceT.call("centre", 3))
	var came := await until(present.bind(3), 8.0)
	var chairs := aud.get_child_count()
	crowd.call("clear", "civ")
	await wait(0.1)
	check(came and (chairs >= 2 or load("res://player/held.gd").call("mesh", "chair") == null) and aud.get_child_count() == 0, "a mission clears the street: %d chairs go with their people" % chairs)


func _bare() -> void:
	var moves: GDScript = load("res://player/moves.gd")
	moves.set("off", true)
	put(beside(1, 45.0), AudienceT.call("centre", 1))
	var came := await until(present.bind(1), 8.0)
	await wait(3.0)
	var sits := 0
	for f: Node in aud.get("fans"):
		sits += int(f.get("seated"))
	check(came and sits == 0 and aud.get_child_count() == 0, "without the bought moves %d stand, nobody sits, no chairs" % (aud.get("fans") as Array).size())
	put(beside(1, 14.0), AudienceT.call("centre", 1))
	await wait(2.0)
	await _told(func() -> void: g.combo_banked.emit(8000, "x"), "and they still go wild", 5)
	await wait(4.0)
	g.combo_banked.emit(500, "x")
	await _claps("and clap a small bank", 3, 2.5)
	moves.set("off", false)
