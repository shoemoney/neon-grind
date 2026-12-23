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
