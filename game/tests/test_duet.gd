extends SceneTree
## godot --headless --path game --script res://tests/test_duet.gd
## Two people on one clock (ai/duet.gd). Without the bought files only the fallback is tested.

const STEP := 1.0 / 60.0
## the other one's trunk, head and thighs as capsules: [from, to, thickness]
const FLESH := [["hips", "chest", 0.15], ["neck", "head", 0.11], ["thigh.L", "shin.L", 0.09], ["thigh.R", "shin.R", 0.09]]

var _failed := 0
var _checks := 0
var _floor: StaticBody3D
var _id := 0


class Man:
	extends Node3D
	var vis: Humanoid
	var alive := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("FAIL ", what)


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at
	root.add_child(body)
	return body


func _person(kind: String, at: Vector3, faces: Vector3, id: int = -1) -> Humanoid:
	_id += 1
	var h := Humanoid.create(kind, id if id >= 0 else 7)
	root.add_child(h)
	h.set_process(false)
	h.position = at
	h.rotation.y = atan2(-faces.x, -faces.z)
	for i in 10:
		h.advance(STEP)
	return h


## Two in front of each other, `apart` metres, the first at the origin looking -Z.
func _two(apart: float, kinds: Array = ["gunner", "gunner"]) -> Array:
	var a := _person(kinds[0], Vector3.ZERO, Vector3.FORWARD)
	var b := _person(kinds[1], Vector3(0, 0, -apart), Vector3.BACK)
	return [a, b]


func _free(two: Array) -> void:
	for h: Node in two:
		h.free()
	for d in root.get_children():
		if d is Duet:
			d.free()


func _run_duet(d: Duet, two: Array, secs: float = -1.0) -> void:
	var left := secs if secs >= 0.0 else d.length + 0.3
	while left > 0.0:
		left -= STEP
		if is_instance_valid(d) and not d.is_queued_for_deletion():
			d.step(STEP)
		for h: Node in two:
			(h.vis if h is Man else h).advance(STEP)


func _joint(h: Humanoid, bone: String) -> Vector3:
	return h.global_transform * h.bone_position(bone)


## Metres from a point to the skin of the other one (roughly): 0 is touching.
func _gap(p: Vector3, b: Humanoid, parts: int = 4) -> float:
	var best := INF
	for c: Array in FLESH.slice(0, parts):
		var near := Geometry3D.get_closest_point_to_segment(p, _joint(b, c[0]), _joint(b, c[1]))
		best = minf(best, p.distance_to(near) - float(c[2]))
	return best


func _run() -> void:
	_floor = _box(Vector3(60, 1, 60), Vector3(0, -0.5, 0))
	await physics_frame
	await physics_frame
	_absent()
	if Moves.ready() and Moves.has("jaw"):
		_every_pair()
		_refusals()
		await _walls()
		_endings()
		_ridden()
		_single()
		_cost()
		await _streets()
	else:
		# no folder, or one made by an importer that knew no pairs yet
		print("no bought pairs here: fallback only")
	print("%d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)


func _absent() -> void:
	Moves.off = true
	var two := _two(1.0)
	_check(Duet.try_start(two[0], two[1]) == null and Duet.pairs().is_empty(), "without the files there are no pairs")
	_check(not Duet.busy(two[0]) and Duet.of(two[1]) == null, "and nobody is busy")
	_check(Moves.fight(two[0], "cross", 0.3), "the free punch is still thrown")
	_free(two)
	Moves.off = false


func _every_pair() -> void:
	var all := PackedStringArray()
	for holds: String in ["", "bat", "board"]:
		for n in Duet.pairs(["punch", "combo", "kick", "throw", "takedown", "finisher", "dodge", "baton", "arrest"], holds):
			if not n in all:
				all.append(n)
	_check(all.size() >= 25, "%d pairs" % all.size())
	var worst_gap := 0.0
	for n in all:
		var info := Moves.about(n + "_a")
		var two := _two(float(info.reach))
		two[1].position.z = -Duet._apart(info, two[0], two[1])
		var a: Humanoid = two[0]
		var b: Humanoid = two[1]
		var got := {"contacts": 0, "at": -1.0, "gap": INF, "result": {}}
		var holds: String = "bat" if not "" in info.holds else ""
		var d := Duet.try_start(a, b, info.tags, {"only": n, "manual": true, "holds": holds})
		_check(d != null, n + " starts")
		if d == null:
			_free(two)
			continue
		_check(Duet.busy(a) and Duet.busy(b) and Duet.try_start(a, b) == null, n + ": both are spoken for")
		d.contact.connect(func(_x: Node3D, _y: Node3D, blow: Dictionary) -> void:
			got.contacts += 1
			got.at = d.t
			got.blow = blow)
		d.done.connect(func(r: Dictionary) -> void: got.result = r)
		var start := [a.global_position, b.global_position]
		var drawn := 0.0
		var low := 0.0
		var far := 0.0
		var time := 0.0
		var length := d.length
		while time < length + 0.3:
			time += STEP
			if is_instance_valid(d) and not d.is_queued_for_deletion():
				d.step(STEP)
			a.advance(STEP)
			b.advance(STEP)
			if time <= 0.25:
				drawn = maxf(drawn, maxf(a.global_position.distance_to(start[0]), b.global_position.distance_to(start[1])))
			for h: Humanoid in [a, b]:
				for bone: String in ["foot.L", "foot.R", "hips", "head"]:
					low = minf(low, _joint(h, bone).y)
				far = maxf(far, Vector2(_joint(h, "hips").x - h.global_position.x, _joint(h, "hips").z - h.global_position.z).length())
			# the fist, the foot or the baton, a frame or two around the moment
			if info.kind == "duet" and not info.grip and absf(time - float(info.at)) < 0.07:
				var limb: String = info.limb
				var tip := _joint(a, limb)
				if float(info.rod) > 0.0:
					tip += (tip - _joint(a, limb.replace("hand", "forearm"))).normalized() * float(info.rod)
				got.gap = minf(got.gap, _gap(tip, b, 2 if "dodge" in info.tags else 4) - 0.07)
		var r: Dictionary = got.result
		_check(got.contacts == 1 and absf(got.at - float(info.at)) < 0.05, "%s: one contact at %.2f s (%d, %.2f)" % [n, info.at, got.contacts, got.at])
		_check(r.get("ok", false), "%s ends by itself (%s)" % [n, r.get("why", "never")])
		_check(not Duet.busy(a) and not Duet.busy(b), n + ": and both are free")
		_check(drawn < 0.75, "%s: drawn %.2f m to the marks, with the step of the move" % [n, drawn])
		_check(low > -0.08, "%s: nothing below the floor (%.2f)" % [n, low])
		_check(far < 0.6, "%s: the body stays where the man is (%.2f m)" % [n, far])
		if not info.grip:
			if "dodge" in info.tags:
				_check(got.gap > -0.02, "%s: the dodged blow misses (%.2f m)" % [n, got.gap])
			else:
				_check(got.gap < 0.12, "%s: it lands on him (%.2f m off)" % [n, got.gap])
				worst_gap = maxf(worst_gap, got.gap)
		# he is left on the floor or on his feet, never in between: a clip cut in the middle of getting up pops him upright
		var end_high := float((Moves.clip(n + "_b", false).hips as PackedVector3Array)[-1].y) + 0.93
		_check(end_high < 0.45 or end_high > 0.72 or "arrest" in info.tags, "%s: ends half way up (hips at %.2f m)" % [n, end_high])
		if info.ends_down:
			var lie := _joint(b, "head") - _joint(b, "hips")
			_check(b.downed and r.down and lie.y < 0.45, "%s: he is left lying (%.2f)" % [n, lie.y])
			var said := Vector3.FORWARD.rotated(Vector3.UP, float(r.yaw))
			lie.y = 0.0
			_check(lie.length() < 0.15 or said.angle_to(lie) < 0.6, "%s: and the result says which way his head is (%.0f degrees off)" % [n, rad_to_deg(said.angle_to(lie))])
		else:
			_check(not b.downed and Moves.playing(b) == "", n + ": he stands and has himself back")
		_free(two)
	print("worst gap at a blow %.2f m" % worst_gap)


func _refusals() -> void:
	var cases := {
		"too far": [_two(3.4), ["takedown"], {}],
		"behind him": [[_person("gunner", Vector3.ZERO, Vector3.FORWARD), _person("gunner", Vector3(0, 0, -0.9), Vector3.FORWARD)], ["takedown"], {}],
		"looking away": [[_person("gunner", Vector3.ZERO, Vector3.BACK), _person("gunner", Vector3(0, 0, -0.9), Vector3.BACK)], ["takedown"], {}],
		"gun in his hand": [_two(0.8), [], {"holds": "gun"}],
		"a baton without one": [_two(0.55), ["baton"], {"holds": ""}],
		"a step up": [[_person("gunner", Vector3.ZERO, Vector3.FORWARD), _person("gunner", Vector3(0, 0.5, -0.8), Vector3.BACK)], ["takedown"], {}],
		"off the edge": [[_person("gunner", Vector3(0, 0, -29.6), Vector3.FORWARD), _person("gunner", Vector3(0, 0, -30.4), Vector3.BACK)], ["takedown"], {}],
		"in the pool": [[_person("gunner", Vector3(142, 0, -112), Vector3.FORWARD), _person("gunner", Vector3(142, 0, -112.8), Vector3.BACK)], ["takedown"], {}],
	}
	_box(Vector3(20, 1, 20), Vector3(142, -0.5, -112))
	for what: String in cases:
		var two: Array = cases[what][0]
		var opts: Dictionary = cases[what][2]
		opts.manual = true
		var d := Duet.try_start(two[0], two[1], cases[what][1], opts)
		_check(d == null, "no duet: " + what)
		_free(two)
		for o: Node in opts.get("others", []):
			o.free()
	var two := _two(0.8)
	two[1].downed = true
	_check(Duet.try_start(two[0], two[1], [], {"manual": true}) == null, "no duet with one who lies there")
	two[1].downed = false
	_check(Duet.try_start(two[0], two[0], []) == null and Duet.try_start(two[0], null) == null, "nor with himself or nobody")
	var d := Duet.try_start(two[0], two[1], ["punch"], {"manual": true})
	_check(d != null, "and the plain case starts: the refusals above mean something")
	_free(two)
	two = _two(0.8, ["gunner", "hero"])
	_check(Duet.try_start(two[0], two[1], [], {"manual": true}) == null, "nothing is done to the hero")
	_free(two)


## Where the man of the "jaw" pair ends up: somebody there, or a wall on the way there, and it is not done.
func _walls() -> void:
	var opts := {"only": "jaw", "manual": true}
	var two := _two(0.75)
	var d := Duet.try_start(two[0], two[1], [], opts)
	_run_duet(d, two)
	var from := Vector3(0, 0, -0.75)
	var end: Vector3 = two[1].global_position
	_check(end.distance_to(from) > 0.1, "the blow sends him %.2f m" % end.distance_to(from))
	_free(two)
	two = _two(0.75)
	var other := _person("gunner", end, Vector3.BACK)
	opts.others = [other]
	_check(Duet.try_start(two[0], two[1], [], opts) == null, "no duet: somebody is where he would land")
	other.free()
	opts.others = []
	var out := (end - from).normalized()
	var wall := _box(Vector3(4, 3, 0.1), from + out * (end.distance_to(from) * 0.6 + 0.1) + Vector3.UP * 1.5)
	wall.rotation.y = atan2(out.x, out.z)
	await physics_frame
	await physics_frame
	_check(Duet.try_start(two[0], two[1], [], opts) == null, "no duet through a wall")
	wall.free()
	await physics_frame
	await physics_frame
	d = Duet.try_start(two[0], two[1], [], opts)
	_check(d != null, "and with neither it starts")
	_free(two)


func _endings() -> void:
	for what: String in ["hit", "he is hit", "dead", "cancel", "ragdoll", "floor", "lethal"]:
		var a := Man.new()
		var b := Man.new()
		for m: Man in [a, b]:
			root.add_child(m)
		a.vis = Humanoid.create("gunner", 7)
		b.vis = Humanoid.create("gunner", 7)
		b.position = Vector3(0, 0, -0.75)
		b.rotation.y = PI
		for m: Man in [a, b]:
			m.add_child(m.vis)
			m.vis.set_process(false)
			m.vis.advance(STEP)
		var d := Duet.try_start(a, b, ["takedown"], {"only": "jaw", "manual": true, "lethal": what == "lethal"})
		_check(d != null, what + ": starts with actors")
		if d == null:
			continue
		var got := {}
		d.done.connect(func(r: Dictionary) -> void: got.merge(r))
		_run_duet(d, [a, b], 0.3)
		_check(a.position.distance_to(Vector3.ZERO) > 0.01 and a.vis.position.length() < 0.001, what + ": the actor is what moves")
		match what:
			"hit":
				Moves.struck(a.vis, Vector3.BACK)
			"he is hit":
				b.vis.play_action("flinch")
			"dead":
				b.alive = false
			"cancel":
				d.cancel()
			"ragdoll":
				b.vis.ragdoll_launch(Vector3(0, 2, -3))
			"floor":
				_floor.position.y = -40.0
				PhysicsServer3D.body_set_state(_floor.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, _floor.transform)
				_floor.force_update_transform()
			"lethal":
				_run_duet(d, [a, b], 0.5)
				b.alive = false
		if what == "floor":
			_floor.free()
		_run_duet(d, [a, b], 3.5)
		var why: String = {"hit": "interrupted", "he is hit": "interrupted", "dead": "dead", "cancel": "cancelled", "ragdoll": "knocked", "floor": "floor", "lethal": ""}[what]
		_check(got.get("why", "-") == why, "%s ends it: %s" % [what, got.get("why", "-")])
		_check(not Duet.busy(a) and not Duet.busy(b), what + ": both are free")
		if what == "hit":
			_check(Moves.playing(b.vis) == "", "the other one does not go on alone")
		a.free()
		b.free()
		if what == "floor":
			_floor = _box(Vector3(60, 1, 60), Vector3(0, -0.5, 0))


## The skater rides past and finishes a man off: only the man plays, and the skater stays where the player has him.
func _ridden() -> void:
	var two := _two(1.0, ["hero", "gunner"])
	var hero: Humanoid = two[0]
	hero.manual = true
	_check(Duet.try_start(hero, two[1], ["takedown"], {"manual": true}) == null, "a ridden hero takes part in nothing but a finisher")
	var before := hero.global_transform
	var d := Duet.try_start(hero, two[1], ["finisher"], {"manual": true})
	_check(d != null, "finisher from the board")
	if d:
		var n := d.name_
		_check("board" in Moves.about(n + "_a").holds, n + " keeps the board")
		for i in 60:
			d.step(STEP)
			two[1].advance(STEP)
		_check(hero.global_transform == before and Moves.playing(hero) == "" and not Duet.busy(two[0]) == false, "and nothing of the skater is moved")
	_free(two)
	two = _two(1.0, ["hero", "gunner"])
	var out := PackedStringArray()
	for n in Duet.pairs(["finisher"], "board"):
		out.append(n)
	_check(out.size() >= 5, "%d finishers with a board: %s" % [out.size(), ", ".join(out)])
	d = Duet.try_start(two[0], two[1], ["finisher"], {"manual": true})
	_check(d != null and Moves.playing(two[0]) == d.name_ + "_a", "a hero on his feet does it himself")
	_free(two)


## The riot pieces that are one man's: loops say how fast they walk, throws when they let go.
func _single() -> void:
	for id: String in ["shield_walk", "shield_creep", "march", "march_sign", "march_fist"]:
		var info := Moves.about(id)
		_check(bool(info.get("loop", false)) and float(info.get("speed", 0.0)) > 0.25, "%s walks at %.2f m/s" % [id, info.get("speed", 0.0)])
	for id: String in ["throw_bottle", "throw_rock"]:
		var info := Moves.about(id)
		_check(float(info.get("at", 0.0)) > 0.2 and float(info.at) < Moves.length(id), "%s lets go at %.2f s" % [id, info.get("at", 0.0)])
	for id: String in ["shield_face", "clamour", "protest", "kip_up", "hand_up"]:
		_check(Moves.length(id) > 1.0, id + " is there")


func _cost() -> void:
	var two := _two(0.8)
	var d := Duet.try_start(two[0], two[1], ["takedown"], {"manual": true})
	var spent := 0
	var n := 0
	while d and is_instance_valid(d) and not d.is_queued_for_deletion() and n < 200:
		var t0 := Time.get_ticks_usec()
		d.step(STEP)
		spent += Time.get_ticks_usec() - t0
		n += 1
		two[0].advance(STEP)
		two[1].advance(STEP)
	_check(n > 30 and spent / maxf(n, 1) < 300.0, "%.0f us a frame for one duet" % (spent / maxf(n, 1)))
	_free(two)


## The scenes of ai/crowd.gd: the arrest runs by itself, the march gets on down its pavement, and both are cheap.
func _streets() -> void:
	await physics_frame
	var at := Vector3(8, 0, 8)
	var street: GDScript = (load("res://ai/crowd.gd") as GDScript).get_script_constant_map().Street # it needs the autoloads
	var holder := Node3D.new()
	root.add_child(holder)
	var walk := Rail.new(PackedVector3Array([Vector3(-20, 0, -20), Vector3(20, 0, -20), Vector3(20, 0, 20), Vector3(-20, 0, 20)]), "curb", true)
	var arrest: Node3D = street.arrest(holder, at)
	var march: Node3D = street.march(holder, walk, 2.0)
	for i in 4:
		arrest.step(STEP)
		march.step(STEP)
	_check(arrest.people.size() == 3 and march.people.size() == street.MARCHERS, "one body a frame, and all there after four")
	_check(arrest.duet != null and not arrest.over(at + Vector3(30, 0, 0)), "the arrest is under way")
	_check(holder.get_tree().get_nodes_in_group("npcs").is_empty(), "and nobody in either is anybody a fight counts")
	# whoever is drawn for it: this guard stands 22 cm over this man
	var odd: Node3D = street.arrest(holder, at + Vector3(0, 0, 8))
	odd._make = [["enforcer", 32], ["thug", 35], ["enforcer", 33]]
	for i in 4:
		odd.step(STEP)
	_check(odd.duet != null, "a tall guard still gets his man")
	odd.free()
	for s: Node in [arrest, march]:
		for h: Humanoid in s.people:
			h.set_process(false)
	var was: Vector3 = march.people[0].position
	var spent := 0
	for i in 600:
		var t0 := Time.get_ticks_usec()
		arrest.step(STEP)
		march.step(STEP)
		if is_instance_valid(arrest.duet) and not arrest.duet.is_queued_for_deletion():
			arrest.duet.step(STEP)
		spent += Time.get_ticks_usec() - t0
		# as player/humanoid.gd does far off: every third frame
		if i % 3 == 0:
			t0 = Time.get_ticks_usec()
			for s: Node in [arrest, march]:
				for h: Humanoid in s.people:
					h.advance(STEP * 3.0)
			spent += Time.get_ticks_usec() - t0
		if i % 120 == 0:
			await process_frame
	var man: Humanoid = arrest.people[1]
	_check(man.downed or Moves.playing(man) != "", "the man is left as the arrest left him")
	_check(march.people[0].position.distance_to(was) > 5.0 and Moves.playing(march.people[0]) == "march_sign", "the march got %.1f m" % march.people[0].position.distance_to(was))
	_check(arrest.over(at + Vector3(90, 0, 0)), "and it is done with when he is far away")
	print("street scenes %.0f us a frame for %d bodies" % [spent / 600.0, 3 + street.MARCHERS])
	_check(spent / 600.0 < 1000.0, "they are cheap")
	holder.free()
