extends SceneTree
## godot --headless --path . --script res://tests/test_city.gd

var _fails := 0

## Milliseconds. Shared CI runners are several times slower than a player's machine.
var BUDGET := 20000 if OS.has_environment("CI") else 6000

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1

func _hit(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))

func _run() -> void:
	var City_: GDScript = load("res://world/city.gd")
	var Blocks: GDScript = load("res://world/city_blocks.gd")
	# CityBlocks alone: the parks may cover sidewalks with their own ramps
	var city: Node3D = City_.new()
	root.add_child(city)
	var t0 := Time.get_ticks_msec()
	var blocks: Node3D = Blocks.new()
	city.add_child(blocks)
	blocks.call("build", city)
	var ms := Time.get_ticks_msec() - t0
	_check(ms < BUDGET, "CityBlocks build %d ms < %d" % [ms, BUDGET])
	for i in 4:
		await physics_frame
	var space := city.get_world_3d().direct_space_state

	var samples := 0
	var holes: Array[Vector2] = []
	var x := -166.83
	while x < 167.0:
		var z := -166.83
		while z < 167.0:
			if Blocks.is_road(x, z) or Blocks.is_sidewalk(x, z):
				samples += 1
				var h := _hit(space, Vector3(x, 0.4, z), Vector3(x, -0.3, z))
				if h.is_empty() or (h.position as Vector3).y < -0.02 or (h.position as Vector3).y > 0.17:
					holes.append(Vector2(x, z))
			z += 1.7
		x += 1.7
	_check(samples > 5000 and holes.is_empty(), "ground on roads+sidewalks: %d rays, %d misses %s" % [samples, holes.size(), str(holes.slice(0, 6))])

	var worst := 0.0
	var curb_n := 0
	var missed := 0
	for c: float in [-60.0, 60.0]:
		for edge: float in [c - 7.0, c + 7.0]:
			var out := signf(edge - c)
			var t := -163.93
			while t < 165.0:
				for ns: bool in [true, false]:
					for off: float in [0.03, 0.075, 0.12]:
						var p := Vector3(edge + out * off, 0, t) if ns else Vector3(t, 0, edge + out * off)
						var road_side := Vector3(edge - out * 0.3, 0, t) if ns else Vector3(t, 0, edge - out * 0.3)
						if Blocks.is_cut(p.x, p.z) or not Blocks.is_sidewalk(p.x, p.z) or not Blocks.is_road(road_side.x, road_side.z):
							continue
						var h := _hit(space, p + Vector3(0, 0.3, 0), p + Vector3(0, -0.3, 0))
						if h.is_empty():
							missed += 1
							print("  curb miss ", p)
							continue
						curb_n += 1
						worst = maxf(worst, rad_to_deg((h.normal as Vector3).angle_to(Vector3.UP)))
				t += 3.3
	_check(curb_n > 500 and missed == 0 and worst <= 50.0 and worst > 30.0, "curb bevel: %d hits, %d misses, steepest %.1f deg (<= 50)" % [curb_n, missed, worst])

	for label: String in ["lanes", "walks"]:
		var list: Array = city.get(label)
		var ok := list.size() >= (2 if label == "lanes" else 4)
		var shortest := INF
		for r: Rail in list:
			shortest = minf(shortest, r.length)
			ok = ok and r.closed and r.points.size() > 8 and r.points[0].distance_to(r.points[r.points.size() - 1]) < 0.05
		_check(ok, "%s: %d loops, closed, shortest %.0f m" % [label, list.size(), shortest])
	var turns: Array[float] = []
	for r: Rail in city.lanes:
		var area := 0.0
		for i in r.points.size() - 1:
			area += r.points[i].x * r.points[i + 1].z - r.points[i + 1].x * r.points[i].z
		turns.append(signf(area))
	_check(turns.has(1.0) and turns.has(-1.0), "lanes run both directions")
	var off_road := 0
	for r: Rail in city.lanes:
		for p in r.points:
			if not Blocks.is_road(p.x, p.z):
				off_road += 1
	_check(off_road == 0, "lane points all on road (%d off)" % off_road)

	var marks: Dictionary = city.get("marks")
	for id: String in ["neon_row", "roof_west", "roof_east"]:
		_check(marks.has(id), "mark %s = %s" % [id, str(marks.get(id))])
	for id: String in ["roof_west", "roof_east"]:
		var m: Vector3 = marks[id]
		var h := _hit(space, m + Vector3(0, 0.5, 0), m + Vector3(0, -0.5, 0))
		_check(not h.is_empty() and absf((h.position as Vector3).y - 6.0) < 0.01, "%s roof at exactly y=6" % id)

	# the riding lane down the middle of every pavement: a board and shoulders wide, bus shelters apart
	var body := BoxShape3D.new()
	body.size = Vector3(1.2, 0.9, 1.2)
	var q3 := PhysicsShapeQueryParameters3D.new()
	q3.shape = body
	q3.collision_mask = 1
	var lane_n := 0
	var lane_hit := 0
	for c: float in [-60.0, 60.0]:
		for side: float in [-1.0, 1.0]:
			for ns: bool in [true, false]:
				var t := -158.0
				while t < 158.0:
					var p := Vector3(c + side * 9.35, 0.85, t) if ns else Vector3(t, 0.85, c + side * 9.35)
					t += 1.3
					if Blocks.is_cut(p.x, p.z) or Blocks.is_road(p.x, p.z) or absf(absf(p.x) - 60.0) < 7.7 or absf(absf(p.z) - 60.0) < 7.7:
						continue
					lane_n += 1
					q3.transform = Transform3D(Basis.IDENTITY, p)
					if not space.intersect_shape(q3, 1).is_empty():
						lane_hit += 1
	_check(lane_n > 1200 and lane_hit < lane_n * 0.05, "pavement riding lane clear: %d of %d boxes blocked (< 5%%)" % [lane_hit, lane_n])

	# nothing over head height within reach of a rider on the Crosstown cable
	var high: PackedVector3Array = blocks.get("tall")
	var nearest := INF
	for p in high:
		var flat := Vector2(p.x, p.z)
		nearest = minf(nearest, flat.distance_to(Geometry2D.get_closest_point_to_segment(flat, Vector2(48, -88), Vector2(72.9, -113))))
	_check(high.size() > 100 and nearest > 2.8, "Crosstown cable clear of tall props: nearest %.1f m of %d" % [nearest, high.size()])
	var blocked := 0
	for i in 41:
		var on := Vector3(48, 6.8, -88).lerp(Vector3(72.9, 4.0, -113), i / 40.0)
		q3.transform = Transform3D(Basis.IDENTITY, on + Vector3(0, 0.9, 0))
		blocked += space.intersect_shape(q3, 1).size()
	_check(blocked == 0, "rider's body clear along the cable (%d hits)" % blocked)
	# neighbouring pavement solids either touch or leave room to ride: a slot in between holds a rider fast
	var solids: Array[AABB] = []
	for node: Node in blocks.find_children("*", "CollisionShape3D", true, false):
		var cs := node as CollisionShape3D
		var shape := cs.shape as BoxShape3D
		if shape == null or not (Blocks.is_sidewalk(cs.global_position.x, cs.global_position.z)) or shape.size.x > 3.2 or shape.size.z > 3.2:
			continue
		var box := cs.global_transform * AABB(-shape.size * 0.5, shape.size)
		if box.position.y < 0.6 and box.end.y > 0.4:
			solids.append(box)
	var slots := 0
	for i in solids.size():
		for j in range(i + 1, solids.size()):
			var a := solids[i]
			var b := solids[j]
			var gx := maxf(a.position.x, b.position.x) - minf(a.end.x, b.end.x)
			var gz := maxf(a.position.z, b.position.z) - minf(a.end.z, b.end.z)
			if (gx > 0.02 and gx < 0.3 and gz < -0.2) or (gz > 0.02 and gz < 0.3 and gx < -0.2):
				slots += 1
				print("  slot ", a.get_center().snappedf(0.1), " ", b.get_center().snappedf(0.1), " gap ", snappedf(maxf(gx, gz), 0.01))
	_check(solids.size() > 200 and slots <= 3, "no slots between pavement solids (%d among %d)" % [slots, solids.size()])
	# no slot between the alley machines and the wall behind them
	_check(not _hit(space, Vector3(-9.75, 3.0, -96.0), Vector3(-9.75, 0.4, -96.0)).is_empty(), "alley machine closed against the wall")

	# street art budget: everything merged, so the whole city stays a few hundred surfaces
	var surfaces := 0
	for node: Node in blocks.find_children("*", "GeometryInstance3D", true, false):
		if node is MeshInstance3D:
			surfaces += (node as MeshInstance3D).mesh.get_surface_count()
		elif node is MultiMeshInstance3D:
			var mm := (node as MultiMeshInstance3D).multimesh
			surfaces += mm.mesh.get_surface_count()
		else:
			surfaces += 1
	_check(surfaces < 900, "city is %d drawable surfaces (< 900)" % surfaces)
	var props: int = (blocks.get("street") as RefCounted).get("count")
	_check(props > 400, "%d baked street props placed" % props)
	var rooms: Dictionary = (blocks.get("shops") as RefCounted).get("used")
	_check(rooms.size() >= 14, "%d different shop interiors behind the glass" % rooms.size())
	var trades := 0
	var shops: Dictionary = (load("res://world/city_shops.gd") as GDScript).get_script_constant_map()
	for id: String in shops.ZONES:
		for room: String in shops.ZONES[id].rooms:
			trades += 1 if (shops.ROOMS as PackedStringArray).has(room) and (shops.NAMES as Dictionary).has(room) else -1000
	_check((shops.ZONES as Dictionary).size() == 5 and trades > 20, "five districts, each with its own trades (%d)" % trades)

	var spots: Array = city.get("tag_spots")
	var unreachable := 0
	var districts: Dictionary = {}
	for s: Dictionary in spots:
		var p: Vector3 = s.pos
		var n: Vector3 = s.normal
		districts[s.district] = true
		var wall := _hit(space, p + n * 0.5, p - n * 0.6)
		var stand := p + n * 1.3
		var free := _hit(space, p + n * 1.6, p + n * 0.05)
		var floor_ := _hit(space, Vector3(stand.x, 1.0, stand.z), Vector3(stand.x, -0.3, stand.z))
		if wall.is_empty() or not free.is_empty() or floor_.is_empty() or (floor_.position as Vector3).y > 0.2:
			unreachable += 1
			print("  tag blocked: ", p, " wall=", not wall.is_empty(), " free=", free.is_empty(), " floor=", floor_.get("position"))
	_check(spots.size() >= 14 and unreachable == 0 and districts.size() == 5, "tag spots: %d in %d districts, %d unreachable" % [spots.size(), districts.size(), unreachable])
	city.call("set_tag", 0, "shoe")

	var rails: Array = city.get("rails")
	_check(rails.size() >= 40, "%d rails from streets" % rails.size())
	var r0: Rail = rails[0]
	var probe := r0.sample(r0.length * 0.5) + Vector3(0.2, 0.3, 0.0)
	var found: Dictionary = city.call("find_rail", probe, r0.tangent(r0.length * 0.5) * 8.0, 1.5)
	_check(not found.is_empty() and float(found.gap) < 0.5 and absf((found.rail as Rail).sample(found.dist).distance_to(found.point)) < 0.01, "find_rail hits the rail under the probe")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var q: Array[Vector3] = []
	for i in 3000:
		var r: Rail = rails[rng.randi() % rails.size()]
		q.append(r.sample(rng.randf() * r.length) + Vector3(rng.randf(), rng.randf(), rng.randf()))
	var u0 := Time.get_ticks_usec()
	for p in q:
		city.call("find_rail", p, Vector3(5, 0, 3), 1.6)
	var per := float(Time.get_ticks_usec() - u0) / q.size()
	var got := 0
	for p in q:
		if not (city.call("find_rail", p, Vector3(5, 0, 3), 1.6) as Dictionary).is_empty():
			got += 1
	_check(per < 100.0 and got > q.size() / 2, "find_rail %.1f us per call (< 100), %d of %d probes found a rail" % [per, got, q.size()])
	_check(city.call("district_at", Vector3(0, 0, -110)) == "Neon Row" and city.call("district_at", Vector3(-125, 0, 0)) == "The Cut" and city.call("district_at", Vector3(110, 0, 110)) == "Razorback Yard" and city.call("district_at", Vector3(110, 0, -110)) == "Chrome Heights" and city.call("district_at", Vector3.ZERO) == "Diamond Plaza", "district_at")

	city.free()
	await physics_frame
	var full: Node3D = City_.new()
	root.add_child(full)
	t0 = Time.get_ticks_msec()
	full.call("build")
	ms = Time.get_ticks_msec() - t0
	_check(ms < BUDGET, "full City.build() %d ms < %d (parks script %s)" % [ms, BUDGET, "present" if ResourceLoader.exists("res://world/skate_parks.gd") else "absent"])
	var all: Array = full.get("tag_spots")
	full.call("set_tag", all.size() - 1, "shoe")
	var quads: int = (full.get_node("CityBlocks").get("_tag_nodes") as Array).size()
	_check(quads == all.size(), "set_tag covers every spot: %d quads for %d spots" % [quads, all.size()])
	var fades := 0
	for node: Node in full.find_children("*", "MeshInstance3D", true, false):
		var statue := node as MeshInstance3D
		if statue.mesh != null and statue.mesh.resource_path.contains("statue"):
			for i in statue.mesh.get_surface_count():
				var m := statue.get_active_material(i) as BaseMaterial3D
				if m != null and m.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_OBJECT_DITHER:
					fades += 1
	_check(fades > 0, "plaza logo dithers away close to the camera (%d surfaces)" % fades)
	print("lanes %d walks %d rails %d tags %d marks %s" % [full.get("lanes").size(), full.get("walks").size(), full.get("rails").size(), full.get("tag_spots").size(), str(full.get("marks").keys())])
	print("RESULT: %d failure(s)" % _fails)
	quit(1 if _fails > 0 else 0)
