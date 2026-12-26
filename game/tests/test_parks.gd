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
	var slabs: Array = [[Vector3(-28, 6.0, -116), Vector2(36, 84)], [Vector3(28, 6.0, -116), Vector2(36, 84)], [Vector3(-7.5, 0.15, -154), Vector2(5, 6)],
			[Vector3(-50.5, 0.15, 0), Vector2(5, 60)], [Vector3(50.5, 0.15, 0), Vector2(5, 60)]]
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
				# a ray that runs exactly down the seam between two triangles can slip through: ask again 3 cm over
				if ray(Vector3(x, 60.0, z), Vector3(x, -12.0, z)).is_empty() and ray(Vector3(x + 0.03, 60.0, z + 0.017), Vector3(x + 0.03, -12.0, z + 0.017)).is_empty():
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
	var draws := 0
	for m: Node in parks.find_children("*", "MeshInstance3D", true, false):
		draws += (m as MeshInstance3D).mesh.get_surface_count()
	check(draws <= 187, "merged meshes: %d draw calls for all the parks (budget 187: 172 plus 15 for construction and wear)" % draws)
	# the Yard is told from the plaza by its own steel and its own ground
	var own := func(m: Node) -> bool: return String(m.name).begins_with("Yard_yard_rail") or String(m.name).begins_with("Yard_yard_dark")
	var lent := func(m: Node) -> bool: return String(m.name) in ["Yard_rail_metal", "Yard_concrete_dark"]
	var meshes := parks.find_children("*", "MeshInstance3D", true, false)
	check(meshes.filter(own).size() == 2 and not meshes.any(lent), "the Yard has rails and ground of its own")
	# the plaza logo is a logo from both sides
	var faces: Array = meshes.filter(func(m: Node) -> bool: return (m as MeshInstance3D).mesh.resource_path.contains("statue") and String(m.name).begins_with("dollar"))
	check(faces.size() == 2 and (faces[0] as Node3D).global_basis.z.dot((faces[1] as Node3D).global_basis.z) < -0.9, "plaza logo faces both ways (%d faces)" % faces.size())
	# Voss charges to 14 m from the middle of his terrace. The rails round it have no body, stay clear of the ledges at three and
	# nine o'clock where his couplings go, and let a rider go toward the middle from either end, never over the edge
	var middle: Vector3 = city.marks["boss_arena"]
	var bowed := 0
	var hub := 0
	for r: Rail in city.rails:
		var far := 0.0
		for p: Vector3 in r.points:
			far = maxf(far, Vector2(p.x - middle.x, p.z - middle.z).length())
		if r.kind != "rail" or far > 16.5:
			continue
		var n := r.points.size()
		if far < 9.0: # the wheel at the hub: clear of the fight's own ramps, and there is floor enough left to turn in
			hub += 1
			for e: Array in [[r.points[0], r.points[1]], [r.points[n - 1], r.points[n - 2]]]:
				var end: Vector3 = e[0]
				var way := Vector2(end.x - (e[1] as Vector3).x, end.z - (e[1] as Vector3).z).normalized()
				var at := Vector2(end.x - middle.x, end.z - middle.z)
				var along := at.dot(way)
				var room := -along + sqrt(along * along + 16.5 * 16.5 - at.length_squared())
				var ramp := minf(absf(at.angle()), PI - absf(at.angle()))
				check(room > 11.0 and (at.length() < 7.0 or ramp > 0.3), "hub rail lets go with %.1f m of terrace ahead, %.2f rad from a ramp" % [room, ramp])
			continue
		bowed += 1
		for e: Array in [[r.points[0], r.points[1]], [r.points[n - 1], r.points[n - 2]]]:
			var end: Vector3 = e[0]
			var out := Vector2(end.x - middle.x, end.z - middle.z)
			var leave := Vector2(end.x - (e[1] as Vector3).x, end.z - (e[1] as Vector3).z).normalized()
			check(out.length() > 13.5 and leave.dot(out.normalized()) < -0.3 and absf(end.z - middle.z) > 5.0, "arena rail ends %.1f m out, leaving inward (%.2f), %.1f m from the coupling line" % [out.length(), leave.dot(out.normalized()), absf(end.z - middle.z)])
	check(bowed == 4 and hub == 3, "a rail in each corner of the arena and three round its hub (%d, %d)" % [bowed, hub])
	# no two pieces of graffiti alike in one view: the same one is never up twice within thirty steps
	var tags: GDScript = load("res://world/tags.gd")
	var up: Array = (tags.get("_used") as Dictionary).get("rival", [])
	var closest := INF
	for i in up.size():
		for j in i:
			if up[i][1] == up[j][1]:
				closest = minf(closest, (up[i][0] as Vector3).distance_to(up[j][0]))
	check(up.size() > 40 and closest > 12.0, "%d rival pieces up, the nearest two alike %.1f m apart" % [up.size(), closest])
	_same_without_props(parks, city)
	_density(city)
	_no_floating_floor()
	_no_walled_rails(city)
	parks.queue_free()
	await physics_frame
	await _clear_lines()
	city.queue_free()
	await process_frame
	await _ride_lines()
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


## The bought props are not in the public repo: with and without them every collider and rail must be the same.
func _same_without_props(parks: Node3D, city: StubCity) -> void:
	var before := OS.get_environment("NOPROPS")
	OS.set_environment("NOPROPS", "" if before != "" else "1")
	var other := StubCity.new()
	root.add_child(other)
	var twin: Node3D = (load("res://world/skate_parks.gd") as GDScript).new()
	other.add_child(twin)
	twin.call("build", other)
	OS.set_environment("NOPROPS", before)
	var print_of := func(p: Node3D, c: StubCity) -> Array:
		var faces: Array = []
		for n: Node in p.find_children("*", "CollisionShape3D", true, false):
			var cs := n as CollisionShape3D
			var of: Variant = (cs.shape as ConcavePolygonShape3D).get_faces() if cs.shape is ConcavePolygonShape3D else ((cs.shape as BoxShape3D).size if cs.shape is BoxShape3D else (cs.shape as CylinderShape3D).height)
			faces.append(hash([of, cs.transform]))
		var lines: Array = c.rails.map(func(r: Rail) -> int: return hash([r.points, r.kind, r.closed]))
		return [faces.size(), hash(faces), lines.size(), hash(lines)]
	var a: Array = print_of.call(parks, city)
	var b: Array = print_of.call(twin, other)
	var has := (parks.get("kit") as RefCounted).get("props") != null or (twin.get("kit") as RefCounted).get("props") != null
	check(a == b, "with and without the bought props (%s): %d colliders and %d rails, the same" % ["installed" if has else "not installed here", a[0], a[2]])
	twin.free()
	other.free()


# ---------------------------------------------------------------- ground plan

const DISTRICTS: Dictionary = {"Plaza": Rect2(-48, -48, 96, 96), "Yard": Rect2(72, 72, 88, 88), "Heights": Rect2(72, -160, 88, 88), "HQ": Rect2(-48, 72, 96, 68)}
const REACH := 13.5 ## 1.5 s at cruising speed


## From every rail and ledge near the ground, at least two others lie ahead within 1.5 s of travel,
## and nowhere on the open floor is further than 8.5 m from something to skate.
func _density(city: Node3D) -> void:
	for name: String in DISTRICTS:
		var area: Rect2 = DISTRICTS[name]
		var here: Array[Rail] = []
		for r: Rail in city.rails:
			var m := r.sample(r.length * 0.5)
			if area.has_point(Vector2(m.x, m.z)) and r.kind != "wire" and r.kind != "post" and r.length > 1.5:
				here.append(r)
		var poor := 0
		for r: Rail in here:
			var best := 0
			for at_end: bool in [false, true]:
				var e := r.sample(r.length if at_end else 0.0)
				var d := r.tangent(r.length if at_end else 0.0) * (1.0 if at_end else -1.0)
				var n := 0
				for o: Rail in here:
					if o == r:
						continue
					var hit := false
					for k in 5:
						var v := o.sample(o.length * k / 4.0) - e
						v.y = 0.0
						hit = hit or (v.length() > 0.8 and v.length() < REACH and v.normalized().dot(d) > 0.4)
					n += int(hit)
				best = maxi(best, n)
			poor += int(best < 2)
			if best < 2:
				print("      %s: only %d ahead of the %s at %s" % [name, best, r.kind, str(r.sample(r.length * 0.5).snappedf(0.1))])
		check(poor <= here.size() / 20, "%s links: %d of %d rails have two or more ahead within %.1f m" % [name, here.size() - poor, here.size(), REACH])


## A rail with a wall just past both ends is a trap: he rebounds, catches it backwards and never leaves.
func _no_walled_rails(city: Node3D) -> void:
	var bad: PackedStringArray = []
	for r: Rail in city.get("rails"):
		if r.closed or r.kind == "post":
			continue
		var walled := 0
		for e: Array in [[r.points[0], -r.tangent(0.0)], [r.points[r.points.size() - 1], r.tangent(r.length)]]:
			var d: Vector3 = Vector3(e[1].x, 0, e[1].z).normalized()
			var from: Vector3 = e[0] + Vector3.UP * 0.7 - d * 0.1
			var hit := ray(from, from + d * 1.1)
			walled += int(not hit.is_empty() and (hit.normal as Vector3).dot(d) < -0.7)
		if walled == 2:
			bad.append("%s %s" % [r.kind, str(r.sample(r.length * 0.5).snappedf(0.1))])
	check(bad.is_empty(), "no rail is walled in at both ends %s" % str(bad))


## Paint and wear must not hang in the air over the sunken pools.
func _no_floating_floor() -> void:
	var ground: GDScript = load("res://world/parks/ground.gd")
	var plaza: GDScript = load("res://world/parks/plaza.gd")
	var hq: GDScript = load("res://world/parks/hq.gd")
	for r: Rect2 in [plaza.get("POOL"), plaza.get("PIT"), hq.get("DOCK")]:
		check(height(Vector3(r.get_center().x, 0.15, r.position.y + 4.0)) < -0.9, "sunken at %s" % str(r.get_center()))
	check((ground.get("SKIP") as Array).any(func(q: Rect2) -> bool: return q.encloses(hq.get("DOCK"))), "ground wear keeps off the dry dock")


# ---------------------------------------------------------------- new lines, ridden by the real skater

const DT := 1.0 / 120.0
var sk: CharacterBody3D
var bails: Array = []


func _go(at: Vector3, facing: Vector3, speed: float, limit: float, drive: Callable, done: Callable) -> bool:
	sk.set("virtual_input", {})
	sk.call("step", DT)
	sk.call("teleport", at, facing)
	sk.set("velocity", facing.normalized() * speed)
	sk.set("_invuln", 0.0)
	sk.set("_rail_cool", 0.0)
	bails.clear()
	var was := 0
	for i in int(limit / DT):
		sk.set("virtual_input", drive.call(i * DT))
		sk.call("step", DT)
		var now: int = sk.get("state")
		if now == 6 and was != 6:
			bails.append("%s at %s" % [sk.get("bail_reason"), str(sk.global_position.snappedf(0.1))])
		was = now
		if done.call():
			return true
	return false


func _hold(v: Dictionary) -> Dictionary:
	if int(sk.get("state")) == 2:
		var b: float = sk.get("balance")
		if absf(b) > 0.15:
			v["left" if b > 0.0 else "right"] = 1.0
	return v


func _ride_lines() -> void:
	var secrets_only := OS.get_environment("SECRET") != "" ## SECRET=id,id traces just those rides
	root.get_node("G").set("save_enabled", false)
	var city: Node3D = load("res://world/city.gd").new()
	root.add_child(city)
	city.call("build")
	sk = load("res://player/skater.gd").new()
	sk.set("use_virtual_input", true)
	root.add_child(sk)
	sk.set_physics_process(false)
	for i in 4:
		await physics_frame
	var roll := func(_t: float) -> Dictionary: return {"fwd": 1.0}
	var where := func() -> String: return "%s state %d speed %.1f bails %s" % [str(sk.global_position.snappedf(0.1)), int(sk.get("state")), (sk.get("velocity") as Vector3).length(), str(bails)]

	if secrets_only:
		_ride_secrets(where)
		return
	# The Crown: ollie on, a full climbing turn, down into the bowl
	var top := [0.0]
	var bowl := _go(Vector3(-7, 0.2, 19), Vector3.FORWARD, 9.0, 14.0, func(t: float) -> Dictionary:
		var v := {"fwd": 1.0}
		if t < 0.28:
			v["ollie"] = 1.0
		elif top[0] < 4.0 or int(sk.get("state")) == 2:
			v["grind"] = 1.0
		return _hold(v), func() -> bool:
		if int(sk.get("state")) == 2:
			top[0] = maxf(top[0], sk.global_position.y)
		return sk.global_position.y < -1.5 and int(sk.get("state")) == 0)
	check(bowl and top[0] > 4.4 and bails.is_empty(), "Crown: full turn to %.1f m and into the bowl (%s)" % [top[0], where.call()])

	for line: Array in [
			["Plaza west decks", Vector3(-28, 0.2, 40.5), Vector3.FORWARD, 7.0, func() -> bool: return sk.global_position.z < -12.0],
			["Plaza pit", Vector3(23.6, 0.2, 40), Vector3.FORWARD, 8.0, func() -> bool: return sk.global_position.z < 17.0 and sk.global_position.y > 0.1],
			["Plaza kidney pool", Vector3(-30, 0.2, -20.5), Vector3.FORWARD, 8.0, func() -> bool: return sk.global_position.z < -37.0],
			["Plaza cascade", Vector3(36.5, 0.2, 12.5), Vector3.FORWARD, 8.0, func() -> bool: return sk.global_position.z < -14.0],
			["Yard dock drop", Vector3(110, 0.2, 129), Vector3.FORWARD, 8.0, func() -> bool: return sk.global_position.z < 109.0 and int(sk.get("state")) == 0],
			["Yard high bridge", Vector3(140.8, 4.2, 104), Vector3.FORWARD, 3.0, func() -> bool: return sk.global_position.z < 98.0],
			["Hog's Throat", Vector3(144.4, 0.2, 116), Vector3.BACK, 8.0, func() -> bool: return sk.global_position.z > 149.0],
			["HQ porch gap", Vector3(-28.4, 0.2, 116), Vector3.FORWARD, 8.0, func() -> bool: return sk.global_position.z < 91.0],
			["HQ dry dock", Vector3(33, 0.2, 90), Vector3.BACK, 9.0, func() -> bool: return sk.global_position.z > 114.0],
			["Plaza north-east gallery deck", Vector3(36.0, 0.2, -16.5), Vector3.FORWARD, 8.0, func() -> bool: return sk.global_position.z < -40.5 and int(sk.get("state")) == 0],
			["Heights tower court", Vector3(132.9, 0.2, -130.6), Vector3.RIGHT, 8.0, func() -> bool: return sk.global_position.x > 154.5 and int(sk.get("state")) == 0],
			["Yard gate hump", Vector3(136.6, 0.2, 77.5), Vector3.BACK, 8.0, func() -> bool: return sk.global_position.z > 89.0 and int(sk.get("state")) == 0],
			["Yard rollers", Vector3(86.0, 0.2, 77.6), Vector3.RIGHT, 8.0, func() -> bool: return sk.global_position.x > 106.0 and int(sk.get("state")) == 0],
			["HQ banked turn", Vector3(11.0, 0.2, 91.5), Vector3(0.8, 0, -0.6), 8.0, func() -> bool: return Vector2(sk.global_position.x - 7.0, sk.global_position.z - 94.0).length() > 15.0 and int(sk.get("state")) == 0],
			["Plaza island to the Crown side", Vector3(-5.6, 0.2, 35.0), Vector3.FORWARD, 8.0, func() -> bool: return sk.global_position.z < 22.0 and int(sk.get("state")) == 0],
			["Portable a-frame to the flat rail", Vector3(-10.4, 0.2, 38.0), Vector3.FORWARD, 7.0, func() -> bool: return sk.global_position.z < 27.5 and int(sk.get("state")) == 0],
			["Portable funbox, along", Vector3(8.2, 0.2, 41.0), Vector3.FORWARD, 7.0, func() -> bool: return sk.global_position.z < 30.5 and int(sk.get("state")) == 0],
			["Portable funbox, up the side", Vector3(14.0, 0.2, 35.8), Vector3.LEFT, 6.0, func() -> bool: return sk.global_position.x < 9.0 and sk.global_position.y > 0.6],
			["Portable pyramid", Vector3(-35.2, 0.2, 20.0), Vector3.FORWARD, 7.0, func() -> bool: return sk.global_position.z < 10.2 and int(sk.get("state")) == 0],
			["Terrace corner quarter, up and back", Vector3(38.0, 0.2, 44.6), Vector3.RIGHT, 7.0, func() -> bool: return sk.global_position.x > 45.0 and sk.global_position.y > 1.2],
			["Yard pyramid", Vector3(99.6, 0.2, 94.2), Vector3.RIGHT, 7.0, func() -> bool: return sk.global_position.x > 109.0 and int(sk.get("state")) == 0],
			["Pyramid under the mega gap", Vector3(111.0, 0.2, -90.5), Vector3.BACK, 7.0, func() -> bool: return sk.global_position.z > -79.5 and int(sk.get("state")) == 0],
			["Mega street a-frame to the rollers", Vector3(101.2, 0.2, -75.9), Vector3.RIGHT, 7.0, func() -> bool: return sk.global_position.x > 116.0 and int(sk.get("state")) == 0],
			["Pyramid below the statue, across", Vector3(-4.4, 0.2, -9.4), Vector3(1, 0, -0.1), 6.0, func() -> bool: return sk.global_position.x > 3.5 and int(sk.get("state")) == 0],
			["Bowl side a-frame", Vector3(9.8, 0.2, -1.6), Vector3(-0.12, 0, -1), 7.0, func() -> bool: return sk.global_position.z < -10.8 and int(sk.get("state")) == 0],
			["Plaza stone median, end to end", Vector3(0.2, 0.2, 26.6), Vector3(0.25, 0, -1), 7.0, func() -> bool: return sk.global_position.z < 17.0 and int(sk.get("state")) == 0],
			["Plaza stone median, across", Vector3(-3.5, 0.2, 17.0), Vector3.RIGHT, 7.0, func() -> bool: return sk.global_position.x > 9.0 and int(sk.get("state")) == 0],
			["Plaza north bump", Vector3(-6.4, 0.2, -43.45), Vector3.RIGHT, 6.0, func() -> bool: return sk.global_position.x > 4.0 and int(sk.get("state")) == 0],
			["Heights wall bank", Vector3(107.6, 0.2, -99.5), Vector3(-0.35, 0, -1), 7.0, func() -> bool: return sk.global_position.z > -104.0 and sk.global_position.x < 106.0],
			["Plaza from the street, over the quarter", Vector3(54.5, 0.3, -0.7), Vector3.LEFT, 10.0, func() -> bool: return sk.global_position.x < 43.0],
			["Plaza four-way hip", Vector3(-1.9, 0.2, 21.0), Vector3.FORWARD, 8.0, func() -> bool: return sk.global_position.z < 8.5 and int(sk.get("state")) == 0],
			["Plaza hip by the pit", Vector3(8.9, 0.2, 36.0), Vector3.FORWARD, 8.0, func() -> bool: return sk.global_position.z < 21.0 and int(sk.get("state")) == 0],
			["Heights hip past the quarter", Vector3(81.2, 0.2, -88.6), Vector3.FORWARD, 7.0, func() -> bool: return sk.global_position.z < -97.5 and int(sk.get("state")) == 0],
			["Heights marble", Vector3(89, 0.2, -87), Vector3.FORWARD, 7.0, func() -> bool: return sk.global_position.z < -104.0],
		]:
		var ok := _go(line[1], line[2], line[3], 7.0, roll, line[4])
		check(ok and bails.is_empty(), "%s rolls through (%s)" % [line[0], where.call()])

	# the Shoe: once round the sole without coming off
	var lap := {"west": false, "east": false, "toe": false, "heel": false}
	var sole := _go(Vector3(-3.3, 0.8, 110.5), Vector3.FORWARD, 9.0, 9.0, func(t: float) -> Dictionary: return _pop_grind(t, 0.0, 0.1), func() -> bool:
		var p := sk.global_position
		if int(sk.get("state")) == 2 and p.y > 1.0 and p.y < 1.4:
			lap.west = lap.west or p.x < -2.0
			lap.toe = lap.toe or p.z < 98.6
			lap.east = lap.east or p.x > 2.0
			lap.heel = lap.heel or (lap.east and p.z > 111.0)
		return lap.heel and p.x < -1.0 and int(sk.get("state")) == 2)
	check(sole and bails.is_empty(), "HQ Shoe sole: once round, toe and heel %s (%s)" % [str(lap), where.call()])

	# kidney pool: out over the lip, then the love seat gap into the big bowl
	var air := [0.0]
	var gap := _go(Vector3(-31.0, -1.2, -29.5), Vector3.RIGHT, 10.0, 8.0, func(_t: float) -> Dictionary:
		var x := sk.global_position.x
		if x > -23.6 and x < -21.0 and int(sk.get("state")) != 0:
			return {"fwd": 1.0}
		if x > -23.4 and x < -21.5: # tap forward at the lip to come out onto the deck
			return {"fwd": 1.0} if sk.global_position.y > -0.7 else {}
		return {"fwd": 1.0, "ollie": 1.0} if x > -21.2 and x < -20.2 else {"fwd": 1.0}, func() -> bool:
		if int(sk.get("state")) == 1 and sk.global_position.x > -20.5:
			air[0] = maxf(air[0], sk.global_position.y)
		return sk.global_position.x > -9.5 and sk.global_position.y < -0.8 and int(sk.get("state")) == 0)
	check(gap and air[0] > 1.0 and bails.is_empty(), "Plaza kidney pool to bowl transfer, %.1f m up (%s)" % [air[0], where.call()])

	# new street furniture: ollie onto a picnic table and a barrier, grind them, ride away
	for g: Array in [["picnic table", Vector3(-20.6, 0.2, 18.4), Vector3(0.05, 0, -1), 0.9], ["jersey barrier", Vector3(75.4, 0.2, -95.6), Vector3.BACK, 0.98]]:
		var held := [0.0]
		var ok := _go(g[1], g[2], 9.0, 4.0, func(t: float) -> Dictionary: return _pop_grind(t, 0.0, 0.42), func() -> bool:
			if int(sk.get("state")) == 2:
				held[0] = maxf(held[0], sk.global_position.y)
			return held[0] > 0.5 and int(sk.get("state")) == 0)
		check(ok and held[0] > 0.85 and bails.is_empty(), "%s: ground at %.2f m and ridden away (%s)" % [g[0], held[0], where.call()])

	# the second way down the mega ramp: kicker, rail down the face, lip, ring, landing
	var held := [0.0]
	var flown := [0.0]
	var mega := _go(Vector3(153.0, 16.1, -81.1), Vector3.LEFT, 6.0, 9.0, func(_t: float) -> Dictionary:
		return _hold({"fwd": 1.0, "grind": 1.0} if sk.global_position.x > 131.0 and sk.global_position.x < 146.6 else {"fwd": 1.0}), func() -> bool:
		if int(sk.get("state")) == 2:
			held[0] += DT
		if sk.global_position.x < 117.0 and sk.global_position.x > 105.0:
			flown[0] = maxf(flown[0], sk.global_position.y)
		return sk.global_position.x < 98.0)
	check(mega and held[0] > 0.4 and flown[0] > 3.0 and bails.is_empty(), "Mega ramp by the rail: %.1f s on it, %.1f m over the gap (%s)" % [held[0], flown[0], where.call()])

	var low := [9.0]
	var freight := _go(Vector3(153, 0.2, 80), Vector3.BACK, 9.0, 8.0, func(_t: float) -> Dictionary:
		var v := {"fwd": 1.0}
		var z := fmod(sk.global_position.z - 96.6, 9.0)
		if sk.global_position.z > 97.0 and z > 3.2 and z < 5.8 and int(sk.get("state")) == 0:
			v["ollie"] = 1.0
		return v, func() -> bool:
		if sk.global_position.z > 98.0 and sk.global_position.z < 119.0:
			low[0] = minf(low[0], sk.global_position.y)
		return sk.global_position.z > 119.0)
	check(freight and low[0] > 2.6 and bails.is_empty(), "Yard freight line: three boxes, two gaps, never lower than %.1f m (%s)" % [low[0], where.call()])

	# out of HQ to the street past the planter and the landing bank: nobody is held on the spot (playtest, x 41.8)
	for x: float in [39.5, 40.6, 41.2, 41.8, 42.4]:
		for side: float in [-1.0, 1.0]:
			var clear := _go(Vector3(side * x, 0.2, 86), Vector3.FORWARD, 8.0, 5.0, roll, func() -> bool: return sk.global_position.z < 70.0)
			check(clear, "HQ to the street at x %.1f (%s)" % [side * x, where.call()])

	# pumping across the ribs, and the vert extension
	var airs := [0, false, 0.0]
	_go(Vector3(144.4, 0.2, 137), Vector3.RIGHT, 8.0, 10.0, roll, func() -> bool:
		if bool(sk.get("vert")) and not airs[1]:
			airs[0] += 1
		airs[1] = sk.get("vert")
		return airs[0] >= 3)
	check(airs[0] >= 3 and bails.is_empty(), "Hog's Throat pumps wall to wall: %d airs (%s)" % [airs[0], where.call()])
	airs = [0, false, 0.0]
	# a grab in every air: since round 4 somebody who only pushes is let out over the top the third time (l_plain in test_lines holds that)
	var airing := func(_t: float) -> Dictionary: return _hold({"fwd": 1.0, "grab": 1.0} if bool(sk.get("vert")) and sk.velocity.y > 0.0 else {"fwd": 1.0})
	_go(Vector3(128, 0.2, 120), Vector3.RIGHT, 12.0, 14.0, airing, func() -> bool:
		airs[2] = maxf(airs[2], sk.global_position.y)
		if bool(sk.get("vert")) and not airs[1]:
			airs[0] += 1
		airs[1] = sk.get("vert")
		return airs[0] >= 5)
	check(airs[0] >= 5 and bails.is_empty(), "vert extension: %d airs, top %.1f m (%s)" % [airs[0], airs[2], where.call()])

	# the mega jump passes cleanly through the Halo
	var miss := [99.0]
	_go((city.get("marks") as Dictionary)["mega_top"], Vector3.LEFT, 0.0, 9.0, roll, func() -> bool:
		if absf(sk.global_position.x - 106.5) < 0.4:
			miss[0] = Vector2(sk.global_position.y + 0.9 - 6.7, sk.global_position.z + 84.0).length()
		return sk.global_position.x < 98.0)
	check(miss[0] < 5.6, "Halo: rider passes %.1f m from its centre (bore 6.5)" % miss[0])
	_ride_secrets(where)
	sk.queue_free()
	city.queue_free()
	await process_frame


## Pop between two moments of the clock or of a condition, then grind and keep the balance.
func _pop_grind(t: float, from: float, to: float, extra: String = "") -> Dictionary:
	var v := {"fwd": 1.0}
	if t >= from and t < to:
		v["ollie"] = 1.0
	elif t >= to:
		v["grind"] = 1.0
	if extra != "" and t >= to - 0.1 and int(sk.get("state")) != 2:
		v[extra] = 1.0
	return _hold(v)


## Every secret in world/parks/secrets.gd, earned the way its `how` says.
func _ride_secrets(where: Callable) -> void:
	var list: Array = load("res://world/parks/secrets.gd").get("LIST")
	var per := {}
	var seen := {}
	for e: Dictionary in list:
		per[e.district] = int(per.get(e.district, 0)) + 1
		seen[e.id] = e
	check(seen.size() == list.size() and per.keys().filter(func(d: String) -> bool: return int(per[d]) >= 3).size() == 5, "three secrets in each district: %s" % str(per))
	var roll := func(_t: float) -> Dictionary: return _hold({"fwd": 1.0})
	var rides := {
		"tightrope": [Vector3(-7, 0.2, 19), Vector3.FORWARD, 9.0, 16.0, func(t: float) -> Dictionary:
			var p := sk.global_position
			if int(sk.get("state")) == 2 and p.y > 4.4 and p.x < -5.0 and p.z < 4.6 and p.z > -3.0 and p.distance_to(Vector3(-9.3, 4.9, -1)) > 1.5:
				return {"fwd": 1.0, "left": 1.0, "ollie": 1.0} if p.z > 0.6 else {"fwd": 1.0, "left": 1.0, "grind": 1.0}
			return _pop_grind(t, 0.0, 0.28)],
		"blade_walk": [Vector3(28.2, 1.7, -28.0), Vector3.FORWARD, 8.0, 7.0, func(t: float) -> Dictionary: return _pop_grind(t, 0.1, 0.3)],
		"noodle_roof": [Vector3(-33, 1.3, 33), Vector3(-2, 0, 1), 9.0, 3.0, func(t: float) -> Dictionary: return {"fwd": 1.0, "ollie": 1.0} if t < 0.68 else {"fwd": 1.0}],
		"sluice_bar": [Vector3(-138.7, 0.3, 14), Vector3.FORWARD, 9.0, 8.0, func(t: float) -> Dictionary:
			var z := sk.global_position.z
			if z < -4.0 and z > -9.6 and int(sk.get("state")) == 2:
				return _hold({"fwd": 1.0, "ollie": 1.0})
			if z <= -9.6:
				return _hold({"grind": 1.0, "right": 1.0} if int(sk.get("state")) != 2 or z > -11.5 else {"grind": 1.0})
			return _pop_grind(t, 0.0, 0.12)],
		"underpass": [Vector3(-130.2, -4.9, 37), Vector3.BACK, 9.0, 7.0, func(t: float) -> Dictionary: return _pop_grind(t, 0.1, 0.35)],
		"high_water": [Vector3(-129, -4.9, 40), Vector3(-1, 0, -0.35), 14.0, 5.0, func(_t: float) -> Dictionary: return _hold({"fwd": 1.0, "grind": 1.0} if sk.global_position.y > 1.0 else {"fwd": 1.0})],
		"hogback": [Vector3(140.8, 4.3, 103), Vector3.BACK, 8.0, 8.0, roll],
		"sign_writer": [Vector3(104.0, 4.6, 137.7), Vector3.RIGHT, 9.0, 6.0, roll],
		"top_shelf": [Vector3(123.2, 4.3, 112), Vector3.FORWARD, 9.0, 6.0, func(t: float) -> Dictionary: return _pop_grind(t, 0.7, 0.95)],
		"golden_line": [Vector3(158.0, 16.1, -87.1), Vector3.LEFT, 8.0, 9.0, func(t: float) -> Dictionary: return _pop_grind(t, 0.1, 0.35)],
		"gold_lip": [Vector3(111.0, 6.1, -131.4), Vector3.RIGHT, 9.0, 8.0, roll],
		"backstage": [Vector3(125.0, 0.2, -84), Vector3.RIGHT, 8.0, 6.0, func(t: float) -> Dictionary: return _pop_grind(t, 0.1, 0.3)],
		"fire_escape": [Vector3(-23.2, 0.2, 135), Vector3.BACK, 9.0, 9.0, func(t: float) -> Dictionary: return _pop_grind(t, 0.25, 0.5)],
		"acid_drop": [Vector3(10, 7.6, 152), Vector3.FORWARD, 8.0, 6.0, roll],
		"top_of_the_shoe": [Vector3(0, 0.3, 83), Vector3.BACK, 10.0, 7.0, roll],
		"crosstown": [Vector3(36, 6.1, -86.2), Vector3.RIGHT, 9.0, 9.0, func(t: float) -> Dictionary: return _pop_grind(t, 0.1, 0.45)],
	}
	var only := OS.get_environment("SECRET")
	for id: String in rides:
		if only != "" and not id in only.split(","):
			continue
		var e: Dictionary = seen.get(id, {})
		if e.is_empty():
			check(false, "secret %s is not in the list" % id)
			continue
		var r: Array = rides[id]
		var near := [INF]
		# earned, then ridden out without a fall: until he rolls again, or grinds on for 2.5 s
		var since := [0]
		var n := [0]
		var ok := _go(r[0], r[1], r[2], r[3], r[4], func() -> bool:
			var d := sk.global_position.distance_to(e.pos)
			n[0] += 1
			if only != "" and n[0] % 12 == 0:
				print("   %.2f %s v %s state %d" % [n[0] * DT, str(sk.global_position.snappedf(0.01)), str((sk.get("velocity") as Vector3).snappedf(0.1)), int(sk.get("state"))])
			near[0] = minf(near[0], d)
			if d < float(e.radius) or since[0] > 0:
				since[0] += 1
			return since[0] > 60 and int(sk.get("state")) == 0 or since[0] > 300 or not bails.is_empty())
		check(ok and bails.is_empty(), "secret %s: %.1f m from its star, ridden out (%s)" % [e.name, near[0], where.call()])
	check(rides.size() == list.size(), "every secret has a ride (%d of %d)" % [rides.size(), list.size()])


## Trim lying against a wall, a container or a run of fence is no obstacle of its own: whoever reaches it has reached the wall.
func _on_a_wall(air: PhysicsDirectSpaceState3D, b: AABB) -> bool:
	var shape := BoxShape3D.new()
	var lo := b.position.y + 0.5
	shape.size = Vector3(b.size.x + 0.7, maxf(b.end.y - 0.1 - lo, 0.1), b.size.z + 0.7)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, Vector3(b.get_center().x, (lo + b.end.y - 0.1) * 0.5, b.get_center().z))
	q.collision_mask = 1
	for h: Dictionary in air.intersect_shape(q, 16):
		var body := h.collider as CollisionObject3D
		var cs: CollisionShape3D = body.shape_owner_get_owner(body.shape_find_owner(h.shape))
		if cs.shape is ConcavePolygonShape3D:
			return true
		if cs.shape is BoxShape3D:
			var s := (cs.shape as BoxShape3D).size
			if minf(s.x, s.z) > 0.45 or maxf(s.x, s.z) >= 2.5:
				return true
	return false

## Trim a line may pass close by: [where, how far around, what it is].
const ALLOWED: Array = []

## Nothing thin and upright, drawn or solid, where a rider on a rail has his body, nor in the 4 m he flies on from its end.
## Takes the whole city: the signs, shelters and lamps of the streets stand beside the same lines.
func _clear_lines() -> void:
	var city: Node3D = (load("res://world/city.gd") as GDScript).new()
	root.add_child(city)
	city.call("build")
	for i in 4:
		await physics_frame
	var things: Array[AABB] = []
	var who: PackedStringArray = []
	var kit: RefCounted = city.get_node("SkateParks").get("kit")
	var drawn: Array = kit.get("thin")
	for i in drawn.size():
		var u: PackedVector3Array = drawn[i]
		var r := maxf(u[2].x, 0.02)
		# stanchions and fittings are trim: hair thin and no taller than a rail's own post
		# (a hairline stanchion no taller than a rail's own post, and the flat dressing on a wall's face, are trim)
		if (r < 0.06 and u[1].y - u[0].y < 1.3) or String(kit.get("thin_of")[i]).begins_with("Walls"):
			continue
		things.append(AABB(u[0] - Vector3(r, 0, r), Vector3(r * 2.0, u[1].y - u[0].y, r * 2.0)))
		who.append(kit.get("thin_of")[i])
	for n: Node in city.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		var box := AABB()
		if cs.shape is BoxShape3D:
			box = cs.global_transform * AABB(-(cs.shape as BoxShape3D).size * 0.5, (cs.shape as BoxShape3D).size)
		elif cs.shape is CylinderShape3D:
			var c := cs.shape as CylinderShape3D
			box = cs.global_transform * AABB(Vector3(-c.radius, -c.height * 0.5, -c.radius), Vector3(c.radius * 2.0, c.height, c.radius * 2.0))
		else:
			continue
		if minf(box.size.x, box.size.z) <= 0.45 and maxf(box.size.x, box.size.z) <= 5.0 and box.size.y >= 0.7:
			things.append(box)
			who.append("solid:" + String(cs.get_parent().get_parent().name))
	var cells: Dictionary = {}
	for i in things.size():
		var b := things[i].grow(0.8)
		for x in range(floori(b.position.x * 0.5), floori(b.end.x * 0.5) + 1):
			for z in range(floori(b.position.z * 0.5), floori(b.end.z * 0.5) + 1):
				(cells.get_or_add(Vector2i(x, z), []) as Array).append(i)
	var found: Dictionary = {} ## thing -> [rail index, metres past an end]
	var samples := 0
	var air := city.get_world_3d().direct_space_state
	var rails: Array = city.get("rails")
	for ri in rails.size():
		var rail: Rail = rails[ri]
		if rail.kind == "post" or rail.length < 2.0:
			continue
		var line: Array = []
		var d := 0.0
		while d <= rail.length:
			line.append([rail.sample(d), 0.0])
			d += 0.35
		if not rail.closed:
			for e: float in [0.0, rail.length]:
				var out := rail.tangent(clampf(e, 0.3, rail.length - 0.3)) * (-1.0 if e == 0.0 else 1.0)
				out = Vector3(out.x, 0, out.z).normalized()
				# nobody flies through a wall: the four metres stop at the first one
				var from := rail.sample(e) + Vector3(0, 1.1, 0)
				var wall := air.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + out * 4.0, 1))
				var reach := 4.0
				if not wall.is_empty() and absf((wall.normal as Vector3).y) < 0.4:
					var at: Vector3 = wall.position
					if from.distance_to(at) > 0.3:
						reach = from.distance_to(at) - 0.9
				var past := 0.35
				while past <= reach:
					line.append([rail.sample(e) + out * past, past])
					past += 0.35
		for s: Array in line:
			var p: Vector3 = s[0]
			samples += 1
			for i: int in cells.get(Vector2i(floori(p.x * 0.5), floori(p.z * 0.5)), []):
				var b := things[i]
				if b.end.y > p.y + 0.6 and b.position.y < p.y + 1.6:
					var near := Vector2(p.x, p.z).distance_to(Vector2(clampf(p.x, b.position.x, b.end.x), clampf(p.z, b.position.z, b.end.z)))
					if near < 0.8 and not found.has(i) and not _on_a_wall(air, b):
						found[i] = [ri, s[1]]
	var bad := 0
	for i: int in found:
		var c := things[i].get_center()
		var allowed := false
		for a: Array in ALLOWED:
			allowed = allowed or Vector2(c.x - (a[0] as Vector3).x, c.z - (a[0] as Vector3).z).length() < float(a[1]) and absf(c.y - (a[0] as Vector3).y) < 3.0
		if not allowed:
			bad += 1
			print("      in a line: %s at %s size %s, rail %d %s, %.1f m past its end" % [who[i], str(c.snappedf(0.1)), str(things[i].size.snappedf(0.01)), found[i][0], (rails[found[i][0]] as Rail).kind, found[i][1]])
			var rr: Rail = rails[found[i][0]]
			print("      rail %d from %s to %s" % [found[i][0], str(rr.points[0].snappedf(0.1)), str(rr.points[rr.points.size() - 1].snappedf(0.1))])
	check(bad == 0 and samples > 5000, "lines clear of posts and boards: %d things in %d places looked at, %d in the way" % [things.size(), samples, bad])
	# ad panels and scaffolds are no thin posts, and a ray ahead of a line takes a panel for a wall: eight metres past every
	# end, where he comes off at speed, and along the line itself
	var ads: Array = city.get_node("CityBlocks").get("ads")
	var members: Array = kit.get_meta("scaffold", [])
	var walled: Dictionary = {}
	for ri in rails.size():
		var rail: Rail = rails[ri]
		if rail.kind == "post" or rail.length < 2.0:
			continue
		var line: Array = [] ## [point, lowest his body can be there]
		var d := 0.0
		while d <= rail.length:
			line.append([rail.sample(d), rail.sample(d).y + 0.2])
			d += 0.5
		if not rail.closed:
			for e: float in [0.0, rail.length]:
				var out := rail.tangent(clampf(e, 0.3, rail.length - 0.3)) * (-1.0 if e == 0.0 else 1.0)
				out = Vector3(out.x, 0, out.z).normalized()
				var past := 0.5
				while past <= 8.0:
					var at := rail.sample(e) + out * past
					# off the end he sinks to whatever floor there is: a ramp or a deck under him holds him up
					var under := city.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.1, at + Vector3.DOWN * 30.0, 1))
					var floor_y: float = (under.position as Vector3).y if not under.is_empty() else 0.0
					line.append([at, maxf(at.y - past * 0.6, floor_y + 0.45)])
					past += 0.5
		for s: Array in line:
			var p: Vector3 = s[0]
			for a: Vector3 in ads:
				if Vector2(p.x - a.x, p.z - a.z).length() < 1.1 and a.y + 0.85 > float(s[1]) and a.y - 0.85 < p.y + 1.6:
					walled["panel at %s, rail %d" % [a.snappedf(0.1), ri]] = true
			for m: Array in members:
				var from: Vector3 = m[0]
				var to: Vector3 = m[1]
				var flat := Vector2(to.x - from.x, to.z - from.z)
				var u := clampf(Vector2(p.x - from.x, p.z - from.z).dot(flat) / flat.length_squared(), 0.0, 1.0) if flat.length_squared() > 0.0001 else 0.0
				var near := from.lerp(to, u)
				var low := near.y if flat.length_squared() > 0.0001 else minf(from.y, to.y)
				var high := near.y if flat.length_squared() > 0.0001 else maxf(from.y, to.y)
				if Vector2(p.x - near.x, p.z - near.z).length() < 0.6 and high > float(s[1]) and low < p.y + 1.6:
					# what holds up a floor he is riding over is under it: not in his way
					var over := city.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(near.x, p.y + 0.3, near.z), Vector3(near.x, high - 0.05, near.z), 1))
					if not over.is_empty() and p.y + 0.3 > high:
						continue
					walled["scaffold at x %.1f z %.1f, rail %d" % [near.x, near.z, ri]] = true
	for what: String in walled.keys().slice(0, 40):
		print("      in a line: ", what)
	check(walled.is_empty() and ads.size() > 5 and members.size() > 100, "lines clear of panels and scaffolds: %d panels, %d scaffold members, %d in the way" % [ads.size(), members.size(), walled.size()])
	city.queue_free()
