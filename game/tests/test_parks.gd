## godot --headless --path . --script res://tests/test_parks.gd
extends SceneTree

const MARKS: Array = ["spawn", "plaza", "cut", "cut_north", "cut_south", "yard", "heights", "boss_arena", "mega_top", "hq", "shop", "roof_west", "roof_east", "loop_a", "loop_b", "loop_c", "loop_d"]
const OWNED: Array = [Rect2(-48, -48, 96, 96), Rect2(-139, -165, 28, 330), Rect2(72, 72, 88, 88), Rect2(72, -160, 88, 88), Rect2(-48, 72, 96, 88)]


class StubCity extends Node3D:
	var rails: Array[Rail] = []
	var marks: Dictionary[String, Vector3] = {}
	var tag_spots: Array[Dictionary] = []

	func add_rail(rail: Rail) -> void:
		rails.append(rail)


var fails := 0
var space: PhysicsDirectSpaceState3D


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.hit_back_faces = false
	q.hit_from_inside = false
	return space.intersect_ray(q)


## Ground that CityBlocks owns, only where a ramp of ours stands on it.
func _stand_ins(city: Node3D) -> void:
	var slabs: Array = [[Vector3(-28, 6.0, -116), Vector2(36, 84)], [Vector3(28, 6.0, -116), Vector2(36, 84)], [Vector3(-7.5, 0.15, -154), Vector2(5, 6)]]
	for i in 4:
		var foot := Basis(Vector3.UP, -PI * 0.5 * i) * Vector3(49.8, 0.15, 42)
		slabs.append([foot, Vector2(4, 4)])
	for s: Array in slabs:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var size: Vector2 = s[1]
		box.size = Vector3(size.x, 0.2, size.y)
		cs.shape = box
		body.add_child(cs)
		body.position = (s[0] as Vector3) + Vector3.DOWN * 0.101
		city.add_child(body)


## Surface height just around y, or NAN.
func height(p: Vector3, above: float = 0.6) -> float:
	var h := ray(p + Vector3.UP * above, p + Vector3.DOWN * 2.0)
	return NAN if h.is_empty() else (h.position as Vector3).y


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city := StubCity.new()
	root.add_child(city)
	var t0 := Time.get_ticks_msec()
	var script: GDScript = load("res://world/skate_parks.gd")
	var parks: Node3D = script.new()
	city.add_child(parks)
	parks.call("build", city)
	print("built in %d ms" % (Time.get_ticks_msec() - t0))
	_stand_ins(city)
	for i in 4:
		await physics_frame
	space = city.get_world_3d().direct_space_state
	var kit: RefCounted = parks.get("kit")

	var missing: Array = MARKS.filter(func(m: String) -> bool: return not city.marks.has(m))
	check(missing.is_empty(), "marks: %d set, missing %s" % [city.marks.size(), str(missing)])
	check(city.rails.size() >= 90, "rails: %d" % city.rails.size())
	var posts := city.rails.filter(func(r: Rail) -> bool: return r.kind == "post")
	check(posts.size() >= 6, "natas posts: %d" % posts.size())
	check(city.tag_spots.size() >= 10, "tag spots: %d" % city.tag_spots.size())
	check(int(kit.get("light_count")) <= 24, "real lights: %d" % int(kit.get("light_count")))

	var holes := 0
	var rays := 0
	var first := ""
	for r: Rect2 in OWNED:
		var x := r.position.x + 0.5
		while x < r.end.x:
			var z := r.position.y + 0.5
			while z < r.end.y:
				rays += 1
				if ray(Vector3(x, 60.0, z), Vector3(x, -12.0, z)).is_empty():
					holes += 1
					if first == "":
						first = "%.1f, %.1f" % [x, z]
				z += 1.0
			x += 1.0
	check(holes == 0, "floor grid: %d rays, %d holes %s" % [rays, holes, first])

	var joins: Array = kit.get("joins")
	var worst := 0.0
	var bad := 0
	for j: Dictionary in joins:
		var foot: Vector3 = j.foot
		var d: Vector3 = j.dir
		var a := height(foot - d * 0.03)
		var b := height(foot + d * 0.03)
		var step := INF if is_nan(a) or is_nan(b) else absf(a - b)
		if step >= 0.02:
			bad += 1
			print("      step %.3f at %s dir %s (%.3f %.3f)" % [step, str(foot), str(d), a, b])
		else:
			worst = maxf(worst, step)
	check(bad == 0, "ramp joins: %d checked, %d over 2 cm, worst %.4f m" % [joins.size(), bad, worst])

	var trans: Array = kit.get("transitions")
	var nbad := 0
	for t: Dictionary in trans:
		var d: Vector3 = t.dir
		# a few mm off centre so the ray never runs exactly along a triangle edge
		var foot: Vector3 = t.foot + d.cross(Vector3.UP) * 0.013
		var run: float = t.run
		var prev := 1.001
		for i in 40:
			var s := run * 0.985 * float(i + 1) / 40.0
			var p := foot + d * s
			var h := ray(Vector3(p.x, foot.y + 6.5, p.z), Vector3(p.x, foot.y - 0.5, p.z))
			if h.is_empty() or (h.normal as Vector3).y > prev + 0.002:
				nbad += 1
				print("      normal break at %s s=%.2f/%.2f" % [str(foot), s, run])
				break
			prev = (h.normal as Vector3).y
	check(nbad == 0, "quarter normals monotonic: %d transitions, %d bad" % [trans.size(), nbad])

	# rolling lines: walk across a halfpipe and across the Cut and follow the surface
	check(_rollable(Vector3(123.0, 0.15, 112), Vector3(1, 0, 0), 18.0), "yard halfpipe rollable (z=112)")
	for z: float in [-140.0, -45.0, 0.0, 60.0, 140.0]:
		check(_rollable(Vector3(-138.5, 0.15, z), Vector3(1, 0, 0), 27.0), "Cut rollable rim to rim (z=%d)" % int(z))
	check(_rollable(Vector3(-125, -5, -164.0), Vector3(0, 0, 1), 8.0), "Cut end wall rollable")
	check(_rollable(Vector3(-11, -2.45, -28), Vector3(1, 0, 0), 22.0), "plaza bowl rollable")
	print("RESULT: %s (%d failures)" % ["OK" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)


## No step: each 5 cm sample must follow from the previous surface slope.
func _rollable(from: Vector3, dir: Vector3, length: float) -> bool:
	var prev_y := NAN
	var prev_n := Vector3.UP
	var s := 0.0
	while s <= length:
		var p := from + dir * s
		var h := ray(Vector3(p.x, from.y + 6.0, p.z), Vector3(p.x, -8.0, p.z))
		# under a bridge deck the surface is below the first hit
		if not h.is_empty() and (h.position as Vector3).y > -0.3 and absf(absf(p.z) - 60.0) < 12.0:
			h = ray(Vector3(p.x, -0.65, p.z), Vector3(p.x, -8.0, p.z))
			if h.is_empty():
				prev_y = NAN
				s += 0.05
				continue
		if h.is_empty():
			print("      hole at %s" % str(p))
			return false
		var y: float = (h.position as Vector3).y
		var n: Vector3 = h.normal
		if not is_nan(prev_y) and n.y > 0.3 and prev_n.y > 0.3:
			var limit := 0.05 * maxf(sqrt(1.0 - n.y * n.y) / n.y, sqrt(1.0 - prev_n.y * prev_n.y) / prev_n.y) + 0.02
			if absf(y - prev_y) > limit or n.angle_to(prev_n) > 0.45:
				print("      break at %s: dy %.3f (limit %.3f) turn %.1f deg" % [str(p), y - prev_y, limit, rad_to_deg(n.angle_to(prev_n))])
				return false
		prev_y = y
		prev_n = n
		s += 0.05
	return true
