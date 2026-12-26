extends "res://tests/play_boss.gd"
## Everybody on the pavement stands on it, moves, and is nobody's double, in the real city.
## 1. Where he walks and where he waits there is ground under his soles, also while he dodges, steps back or watches.
## 2. Nobody hangs in the air: the lower of his two soles is never further than a hand's breadth from the ground.
## 3. Nobody is a statue: within 20 m of the camera head or hands of everybody move, second after second.
## 4. At most one umbrella to three people, and no two of one body in one picture or within 25 m of each other in sight.
## godot --headless --fixed-fps 120 --path . --script res://tests/test_ped_feet.gd      (SEED=n, SECS=n for each place, HOP=1 must fail)

const PLACES := {"cut": Vector3(-121, 0, -57), "neon_row": Vector3(0, 0.2, -77), "plaza": Vector3.INF} ## INF: where the game starts
const HIGH := 0.09 ## the lower sole over the ground: a walker's heel, a kerb, a ramp's foot
const DODGE := 0.13 ## and in the quick side steps of a dodge or at a run, where for a moment neither foot is down
const LOW := -0.12
const STILL := 0.012 ## metres a head or a hand has to go in STATUE seconds
const STATUE := 2.0
const KINDS: PackedStringArray = ["ped", "ped2", "ped3", "ped4", "ped5", "ped6", "ped7", "ped8", "ped9", "ped10", "ped11", "ped12", "ped13"]
const FLEE_PACE := 4.5

var _bad: PackedStringArray = []
var _high: Dictionary = {} # person -> seconds in the air
var _was: Dictionary = {} # person -> [since, positions]
var _stats := {"air": 0.0, "looked": 0.0, "statue": 0.0, "worst": 0.0, "through": 0.0, "dodged": 0.0, "hop": 0.0, "views": 0.0, "doubles": 0.0, "kin": 0.0, "touch": 0.0}


func _run() -> void:
	if not await boot():
		print("FAIL no city")
		quit(1)
		return
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 3)
	var secs := float(OS.get_environment("SECS")) if OS.has_environment("SECS") else 14.0
	var marks: Dictionary = city.get("marks")
	_gait()
	await _watchers()
	if OS.has_environment("GAIT"):
		for b in _bad:
			print("FAIL ", b)
		quit(0 if _bad.is_empty() else 1)
		return
	_walks()
	for place: String in PLACES:
		var at: Vector3 = PLACES[place] if (PLACES[place] as Vector3).is_finite() else marks["spawn"]
		var walk: Rail = null
		for w: Rail in city.get("walks"):
			if walk == null or float(w.closest(at).gap) < float(walk.closest(at).gap):
				walk = w
		var from: float = walk.closest(at).dist
		put(walk.sample(from) + Vector3.UP * 0.2)
		await wait(5.0)
		var near := 0.0
		var wet := 0.0
		var frames := 0
		var t0 := t
		while t - t0 < secs:
			# he goes by, in the air over their heads half of the time, close enough to make them dodge the other half
			var k := t - t0
			var d := walk.wrap_dist(from - 14.0 + fmod(k * 7.0, 28.0))
			var high := fmod(k, 8.0) < 4.0
			var right := walk.tangent(d).cross(Vector3.UP)
			put(walk.sample(d) + right * (2.4 if high else 0.6) + Vector3.UP * (2.2 if high else 0.1))
			s.set("velocity", walk.tangent(d) * 7.0)
			if high:
				s.set("state", 1)
			await step()
			frames += 1
			_look(place)
			if frames % 30 == 0:
				_doubles(place)
			var here := _folk(30.0)
			near += here.size()
			wet += here.filter(func(p: Node3D) -> bool: return p.brolly() != null and p.brolly().visible).size()
		print("%s: %.1f people within 30 m, %.1f umbrellas" % [place, near / frames, wet / frames])
		if wet > maxf(near / 3.0 + frames * 0.75, frames):
			_bad.append("%s: %.1f umbrellas for %.1f people" % [place, wet / frames, near / frames])
	print("in the air %.2f of %.0f person-seconds, worst %.2f m; a foot in a box or a bench %.2f s; standing like statues %.1f s" % [_stats.air, _stats.looked, _stats.worst, _stats.through, _stats.statue])
	if _stats.through > _stats.looked * 0.01:
		_bad.append("they walk through things")
	if _stats.air > _stats.looked * 0.005: # a step down a kerb takes a few frames
		_bad.append("they hang in the air")
	if _stats.statue > _stats.looked * 0.02:
		_bad.append("they stand like statues")
	print("both feet high in %.2f of %.1f s of dodging" % [_stats.hop, _stats.dodged])
	if _stats.hop > _stats.dodged * 0.04:
		_bad.append("they hop instead of stepping aside")
	print("twins in %.1f of %.1f s, the same coat or face within 10 m in %.1f s" % [_stats.doubles, _stats.views, _stats.kin])
	if _stats.doubles > _stats.views * 0.1:
		_bad.append("doubles in one picture")
	if _stats.looked < 25.0:
		_bad.append("nobody there to look at")
	for b in _bad.slice(0, 20):
		print("FAIL ", b)
	print("ok" if _bad.is_empty() else "%d faults" % _bad.size())
	quit(0 if _bad.is_empty() else 1)


## Every body walks at the pace it would pick and runs from trouble: the planted foot stays put, the heel lands first and
## the arms swing against the legs.
func _gait() -> void:
	const DT := 1.0 / 120.0
	for kind: String in KINDS:
		for pace: float in [1.0, 1.3, 1.7, FLEE_PACE]:
			var h := Humanoid.create(kind, KINDS.find(kind) * 3 + 1)
			root.add_child(h)
			h.set_process(false)
			var run := pace == FLEE_PACE
			var speed: float = h.call("own_pace", pace) if h.has_method("own_pace") and not run else pace
			var slide := PackedFloat32Array()
			var was: Array = [Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF]
			var up: Array = [false, false]
			var strikes := 0
			var heels := 0
			var lo := 9.0
			var high := -9.0
			var with := 0.0
			var arm: PackedFloat32Array = []
			var leg: PackedFloat32Array = []
			for i in 1080:
				h.global_position.z -= speed * DT
				h.locomotion(speed, DT)
				h.advance(DT)
				if i < 240:
					continue
				var world := h._space()
				for side in 2:
					var bone := 10 if side == 0 else 16
					# the two points of his sole: whichever of them is on the ground in two frames running must not have gone anywhere
					var sole: Array[Vector3] = []
					for on: float in [0.07, -0.13]:
						sole.append(world * (h.solved(bone) + h._delta[bone] * Vector3(0, -h._rest_p[bone].y, on)))
					for k in 2:
						var key := side * 2 + k
						if sole[k].y < 0.015:
							if (was[key] as Vector3).is_finite():
								slide.append(Vector2(sole[k].x - was[key].x, sole[k].z - was[key].z).length() / DT)
							was[key] = sole[k]
						else:
							was[key] = Vector3.INF
					if minf(sole[0].y, sole[1].y) > 0.035:
						up[side] = true
					elif up[side] and minf(sole[0].y, sole[1].y) < 0.015:
						up[side] = false
						strikes += 1
						heels += int(sole[0].y < sole[1].y)
				var z := h.solved(13).z - h.solved(2).z
				lo = minf(lo, z)
				high = maxf(high, z)
				arm.append(z)
				leg.append(h.solved(10).z - h.solved(16).z) # right hand forward with the left foot
			var mean := 0.0
			var sorted := Array(slide)
			sorted.sort()
			for v in slide:
				mean += v / slide.size()
			var p95: float = sorted[int(sorted.size() * 0.95)] if not sorted.is_empty() else 9.0
			var am := 0.0
			var lm := 0.0
			for i in arm.size():
				am += arm[i] / arm.size()
				lm += leg[i] / leg.size()
			var ab := 0.0
			var aa := 0.0
			var bb := 0.0
			for i in arm.size():
				ab += (arm[i] - am) * (leg[i] - lm)
				aa += (arm[i] - am) * (arm[i] - am)
				bb += (leg[i] - lm) * (leg[i] - lm)
			with = ab / maxf(sqrt(aa * bb), 0.00001)
			print("GAIT %s pace %.1f -> %.2f: slide mean %.3f p95 %.3f (%d), heel first %d of %d, hand %.2f m, with the other leg %.2f" % [kind, pace, speed, mean, p95, slide.size(), heels, strikes, high - lo, with])
			if slide.size() < 40:
				_bad.append("%s at %.2f: no planted foot" % [kind, speed])
			elif run and mean > 0.4:
				_bad.append("%s running: the planted foot slides %.2f m/s" % [kind, mean])
			elif not run and (mean > 0.12 or p95 > 0.3):
				_bad.append("%s at %.2f: the planted foot slides %.2f m/s, p95 %.2f" % [kind, speed, mean, p95])
			if not run and (heels < strikes * 0.9 or strikes < 6):
				_bad.append("%s at %.2f: heel first in %d of %d steps" % [kind, speed, heels, strikes])
			if pace == 1.3 and (high - lo < 0.25 or high - lo > 0.4 or with < 0.7):
				_bad.append("%s: hand travels %.2f m, %.2f with the other leg" % [kind, high - lo, with])
			h.free()


## The audience stands and sits; somebody's way leads straight through each of them. He goes round.
func _watchers() -> void:
	var made: GDScript = load("res://ai/audience.gd")
	var aud: Node3D = crowd.get("audience")
	crowd.set("ambient_gangs", false)
	var spots: Array = made.get_script_constant_map()["SPOTS"]
	var shunned := {}
	for o in range(1, spots.size()):
		shunned[o] = 1e9
	aud.set("_shunned", shunned)
	var knot: Vector3 = made.call("knots", 0)[2]
	var line: Array = spots[0][1]
	var near := knot + Vector3.FORWARD * 99.0
	for k in line.size() - 1:
		var p := Geometry3D.get_closest_point_to_segment(knot, line[k], line[k + 1])
		if knot.distance_to(p) < knot.distance_to(near):
			near = p
	var front := ((near - knot) * Vector3(1, 0, 1)).normalized()
	put(knot + front * 45.0 + Vector3.UP * 0.3)
	var t0 := t
	while (aud.get("spot") != 0 or (aud.get("fans") as Array).size() < aud.get("wanted")) and t - t0 < 15.0:
		await wait(0.2)
	put(knot + front * 9.0 + Vector3.UP * 0.3)
	s.set("velocity", Vector3.ZERO)
	await wait(3.0)
	# those in chairs: they step out of nobody's way, so it is all the passer-by's doing
	var watching: Array = (aud.get("fans") as Array).filter(func(f: Node3D) -> bool: return f.get("seated"))
	if watching.is_empty(): # the public build has no chairs: then those who stand
		watching = (aud.get("fans") as Array).filter(func(f: Node3D) -> bool: return f.global_position.distance_to(knot) < 6.0).slice(0, 2)
	var passing: Array = (crowd.get("actors") as Array).filter(func(a: Node3D) -> bool: return a.has_method("brolly") and not a.loiter and a.walk != null)
	var sent: Array[Node3D] = []
	var across := front.cross(Vector3.UP)
	for i in mini(watching.size() * 2, passing.size()): # one from each side, one after the other
		var f: Node3D = watching[i / 2]
		var w: Node3D = passing[i]
		var side := across * (1.0 if i % 2 == 0 else -1.0)
		var from: Vector3 = f.global_position - side * (2.5 + (i % 2) * 2.5)
		# he walks right of his line: laid so that left to himself he would go through the chair
		var off: Vector3 = Vector3(-side.z, 0, side.x) * float(w._home())
		w.walk = Rail.new(PackedVector3Array([from - off, f.global_position + side * 6.0 - off]))
		w._aside = w._home()
		w._want = w._home()
		w.walk_dir = 1.0
		w.dist = 0.0
		w.global_position = from
		sent.append(w)
	var least := 99.0
	var met := 0
	t0 = t
	while t - t0 < 8.0:
		put(knot + front * 9.0 + Vector3.UP * 0.3)
		await step()
		for w in sent:
			for f: Node3D in watching:
				var gap: Vector3 = w.global_position - f.global_position
				if absf(gap.y) < 1.0:
					least = minf(least, Vector2(gap.x, gap.z).length())
					met += int(Vector2(gap.x, gap.z).length() < 1.2)
	print("WATCHERS %d walk at %d watchers: least %.2f m, %d ticks near" % [sent.size(), watching.size(), least, met])
	if sent.size() < 2 or met < 60:
		_bad.append("nobody went by the watchers")
	elif least < 0.45:
		_bad.append("a passer-by walks into a watcher (%.2f m)" % least)
	aud.set("_shunned", {})


## The lines they walk on: how far each is from the ground under it.
func _walks() -> void:
	var off := 0
	var n := 0
	for w: Rail in city.get("walks"):
		for i in int(w.length / 2.0):
			var p := w.sample(i * 2.0)
			n += 1
			if absf(U_ground(p) - p.y) > 0.4:
				off += 1
	print("pavements: %d of %d places have no ground at their height" % [off, n])


func U_ground(p: Vector3) -> float:
	return (load("res://ai/ai_util.gd") as GDScript).call("ground_y", crowd, p)


func _folk(reach: float) -> Array:
	var eye := root.get_camera_3d().global_position
	return (crowd.get("actors") as Array).filter(func(a: Node3D) -> bool:
		return a.has_method("brolly") and not a.far and a.global_position.distance_to(eye) < reach)


func _look(place: String) -> void:
	const DT := 1.0 / 120.0
	for a: Node3D in _folk(20.0):
		var h := a.vis as Humanoid
		if h == null or h.skeleton == null or not h._visible_now or h.downed or a._knocked:
			_was.erase(a)
			continue
		_stats.looked += DT
		var id := a.get_instance_id()
		var world := h._space()
		var sole := 9.0
		for i: int in [10, 16]:
			var foot := world * h.solved(i)
			sole = minf(sole, foot.y - U_ground(foot) - h._rest_p[i].y * h.scale.y * h._build_scale.y)
		if a.mode == 1 and OS.has_environment("HOP"): # how it was: both feet at once. The check has to see that
			h._data = h._data.merged({"hop": true})
		_stats.dodged += DT if a.mode == 1 else 0.0
		if sole < -0.4: # that is no ground, that is a box or a bench he brushes against
			if fmod(_stats.through, 0.5) < DT:
				print("  %s: %s mode %d, %s, a foot %.2f m inside something at %s" % [place, a.model, a.mode, h._action, -sole, a.global_position.snappedf(0.1)])
			_stats.through += DT
		elif sole > (DODGE if a.mode in [1, 4] else HIGH) or sole < LOW:
			_stats.air += DT
			_stats.hop += DT if a.mode == 1 else 0.0
			_high[id] = float(_high.get(id, 0.0)) + DT
			if absf(sole) > absf(_stats.worst):
				_stats.worst = sole
				print("  %s: %s mode %d, %s, sole %.2f m off the ground at %s" % [place, a.model, a.mode, h._action, sole, a.global_position.snappedf(0.1)])
		# in his own frame, so that being carried along does not count
		var parts: Array = [h.solved(4) + h._delta[4] * Vector3(0, 0, -0.2), h.solved(7), h.solved(13), h._pos[0]]
		if not _was.has(a):
			_was[a] = [t, parts, 0.0]
			continue
		var most: float = _was[a][2]
		for i in parts.size():
			most = maxf(most, (parts[i] as Vector3).distance_to(_was[a][1][i]))
		_was[a][2] = most
		if t - float(_was[a][0]) > STATUE:
			if most < STILL and a.mode != 0 or most < STILL and h._speed < 0.1:
				_stats.statue += STATUE
				print("  %s: %s mode %d, %s, moved %.3f m in 2 s" % [place, a.model, a.mode, h._action, most])
			_was[a] = [t, parts, 0.0]


## Two of one body in one kind of clothes, both on the screen and near enough to know a face, or within 25 m of each other.
func _doubles(place: String) -> void:
	var eye := root.get_camera_3d()
	var here := _folk(40.0)
	_stats.views += 0.25
	var twice := ""
	for i in here.size():
		if People.ready() and People.cast(here[i].model, here[i].vis._seed) == "" and not "own %s" % here[i].model in _bad:
			_bad.append("own %s" % here[i].model)
		for j in range(i + 1, here.size()):
			var alike := People.likeness(here[i].look, here[j].look)
			var d: float = here[i].global_position.distance_to(here[j].global_position)
			var shown: bool = [here[i], here[j]].all(func(p: Node3D) -> bool: return eye.is_position_in_frustum(p.global_position + Vector3.UP * 1.5) and p.global_position.distance_to(eye.global_position) < 25.0)
			if alike <= 1.0 and (shown or d < 25.0 and _seen(here[i], eye) and _seen(here[j], eye)):
				var about: Array = (crowd.get("actors") as Array).filter(func(a: Node3D) -> bool: return a.has_method("brolly"))
				var who := {}
				for a: Node in about:
					who[(a.get("look") as Array)[2]] = true
				twice = "%s twice, %.0f m apart (%s, %s), %d people about, %d different" % [here[i].look[2], d,
						"stands" if here[i].loiter else "walks", "stands" if here[j].loiter else "walks", about.size(), who.size()]
			elif shown and alike < 2.0 and d < 10.0:
				_stats.kin += 0.25
	if twice != "":
		if fmod(_stats.doubles, 1.0) == 0.0:
			print("  %s: %s" % [place, twice])
		_stats.doubles += 0.25


func _seen(p: Node3D, eye: Camera3D) -> bool:
	return eye.is_position_in_frustum(p.global_position + Vector3.UP * 1.5)
