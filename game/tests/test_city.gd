extends SceneTree
## godot --headless --path . --script res://tests/test_city.gd

var _fails := 0

## Milliseconds. Shared CI runners are several times slower than a player's machine.
var BUDGET := 20000 if OS.has_environment("CI") else 6000

## How much slower than a free desktop core this process runs right now: a build limit in wall time says nothing on a box
## that is busy with ten other suites.
const YARDSTICK := 30.0 ## ms for the loop below on a free core
func _slowdown() -> float:
	var t := Time.get_ticks_usec()
	var x := 0.0
	for i in 1000000:
		x += sin(float(i))
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	print("  yardstick %.0f ms" % ms)
	return clampf(ms / YARDSTICK, 1.0, 5.0) if absf(x) < 1e9 else 1.0

func _initialize() -> void:
	_run.call_deferred()

## Where everything under a scene is, bones included.
func _poses(node: Node3D) -> String:
	var out := ""
	for n: Node in node.find_children("*", "Node3D", true, false):
		out += str((n as Node3D).transform)
		if n is Skeleton3D:
			for i in (n as Skeleton3D).get_bone_count():
				out += str((n as Skeleton3D).get_bone_pose_rotation(i))
	return out

func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1

func _hit(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1))

## Statements in the vertex() of a spatial shader that size things by the screen without asking first whether the camera
## is a real lens. SDFGI and shadow maps draw with flat cameras: there such a sum can grow a mesh without end.
func _screen_sums(code: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var comment := RegEx.create_from_string("(?s)//[^\\n]*|/\\*.*?\\*/")
	for part: String in code.split("shader_type spatial").slice(1):
		var text := comment.sub(part.get_slice("\"\"\"", 0), "", true)
		var at := text.find("void vertex()")
		if at < 0:
			continue
		var from := text.find("{", at)
		var depth := 0
		var to := from
		while to < text.length():
			depth += int(text[to] == "{") - int(text[to] == "}")
			if depth == 0:
				break
			to += 1
		for line: String in text.substr(from, to - from).split(";"):
			if line.contains("VIEWPORT_SIZE") and not line.contains("PROJECTION_MATRIX[3][3]"):
				out.append(line.strip_edges())
	return out

func _sources(dir: String, out: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in ["gd", "gdshader", "gdshaderinc", "tres", "tscn"]:
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and d not in ["tests", "build"]:
			_sources(dir.path_join(d), out)

func _check_shaders() -> void:
	var files: PackedStringArray = []
	_sources("res://", files)
	var spatial := 0
	var bad: PackedStringArray = []
	for path in files:
		var code := FileAccess.get_file_as_string(path)
		spatial += code.count("shader_type spatial")
		for line in _screen_sums(code):
			bad.append(path.get_file() + ": " + line)
	_check(spatial > 20 and bad.is_empty(), "no vertex() sizes by the screen without a lens check: %d spatial shaders %s" % [spatial, str(bad)])
	var trap := "shader_type spatial;\nvoid vertex() { if (true) { VERTEX *= 2.0; }\n\tfloat px = 1.0 / VIEWPORT_SIZE.y; // PROJECTION_MATRIX[3][3]\n}\nvoid fragment() { ALBEDO.r = VIEWPORT_SIZE.x; }"
	_check(_screen_sums(trap).size() == 1 and _screen_sums(trap.replace("1.0 / V", "PROJECTION_MATRIX[3][3] < 0.5 ? 1.0 / V")).is_empty(), "and the check itself finds a bad one and passes a good one")

func _run() -> void:
	_check_shaders()
	var City_: GDScript = load("res://world/city.gd")
	var Blocks: GDScript = load("res://world/city_blocks.gd")
	# CityBlocks alone: the parks may cover sidewalks with their own ramps
	var city: Node3D = City_.new()
	root.add_child(city)
	var slow := _slowdown()
	var t0 := Time.get_ticks_msec()
	var blocks: Node3D = Blocks.new()
	city.add_child(blocks)
	blocks.call("build", city)
	var ms := Time.get_ticks_msec() - t0
	var limit := int(BUDGET * maxf(slow, _slowdown()))
	_check(ms < limit, "CityBlocks build %d ms < %d" % [ms, limit])
	for i in 4:
		await physics_frame
	var space := city.get_world_3d().direct_space_state

	# the skyline: each district has forms and a window language of its own, all of them built
	var massing: GDScript = load("res://world/city_massing.gd")
	var seen: Dictionary = {}
	var shared := 0
	for zone: String in massing.KINDS:
		for form: String in massing.KINDS[zone]:
			if seen.has(form) and seen[form] != zone:
				shared += 1
			seen[form] = zone
	_check(shared == 0 and seen.size() >= 21, "%d building forms, none shared between districts" % seen.size())
	var raised: Dictionary = blocks.massing.raised
	var missing: Array[String] = []
	for zone: String in massing.KINDS:
		for form: String in massing.KINDS[zone]:
			if not raised.has(form):
				missing.append(form)
	_check(missing.is_empty(), "every form stands somewhere: %s, missing %s" % [str(raised), str(missing)])
	# the canyon stands behind the ridden roofs, not on them
	var roof_body := BoxShape3D.new()
	roof_body.size = Vector3(1.0, 1.4, 1.0)
	var rq := PhysicsShapeQueryParameters3D.new()
	rq.shape = roof_body
	rq.collision_mask = 1
	var roof_hits: Array[Vector3] = []
	for sx: float in [-1.0, 1.0]:
		for rx in range(11, 42, 2):
			for rz in range(76, 157, 2):
				var at := Vector3(sx * rx, 6.95, -float(rz))
				rq.transform = Transform3D(Basis.IDENTITY, at)
				if not space.intersect_shape(rq, 1).is_empty():
					roof_hits.append(at)
	_check(roof_hits.is_empty(), "Neon Row roofs clear for riding %s" % str(roof_hits.slice(0, 5)))
	var walls := 0
	for wz: float in [-110.0, -130.0, -150.0]:
		for sx: float in [-1.0, 1.0]:
			if not _hit(space, Vector3(sx * 30.0, 20.0, wz), Vector3(sx * 60.0, 20.0, wz)).is_empty():
				walls += 1
	_check(walls == 6, "tall blocks behind both roofs (%d of 6 rays)" % walls)

	# pigeons: sit until the rider comes, fly, and settle once he has gone
	var life: Node = blocks.life
	var flocks: Array = life.get("flocks")
	_check(flocks.size() >= 12, "%d flocks" % flocks.size())
	var home: Vector3 = flocks[0].home
	life.call("rider_at", home + Vector3(0, 0, 40), Vector3(0, 0, -11))
	life.call("_process", 0.02)
	var sat: bool = float(flocks[0].t) < 0.0
	life.call("rider_at", home + Vector3(0, 0, 8), Vector3(0, 0, -11))
	life.call("_process", 0.02)
	for i in 60:
		life.call("rider_at", home + Vector3(0, 0, 8 - i), Vector3(0, 0, -11))
		life.call("_process", 0.02)
	var up: float = float(flocks[0].t)
	for i in 300:
		life.call("rider_at", home + Vector3(0, 0, -60), Vector3(0, 0, -11))
		life.call("_process", 0.05)
	_check(sat and up > 1.0 and float(flocks[0].t) < 0.0, "pigeons fly up ahead of the rider (%.1f s in the air) and come back" % up)
	var wake: PackedVector4Array = (blocks.signs.material("steam") as ShaderMaterial).get_shader_parameter("wake")
	_check(wake.size() == 10 and wake[0].w > 0.5, "steam, litter, cloth and puddles know where the rider is")

	# additive surfaces must ignore fog: it is added to them as light, and far lamp cones turned into pale tents
	var signs_gd: GDScript = load("res://world/signs.gd")
	var foggy: Array[String] = []
	for id: String in signs_gd.get_script_constant_map():
		if id.begins_with("SHADER_"):
			var code := str(signs_gd.get_script_constant_map()[id])
			if code.contains("blend_add") and not code.contains("fog_disabled"):
				foggy.append(id)
	_check(foggy.is_empty(), "no additive city shader takes fog %s" % str(foggy))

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

	# the road from kerb to kerb inside the traffic ring, and the places riders come up off it
	body.size = Vector3(0.8, 0.9, 0.8)
	var road_n := 0
	var road_hit: Array[Vector3] = []
	for c: float in [-60.0, 60.0]:
		for ns: bool in [true, false]:
			var t := -66.0
			while t <= 66.0:
				for off: float in [-6.6, -5.2, -3.9, -2.6, -1.3, 0.0, 1.3, 2.6, 3.9, 5.2, 6.6]:
					var p := Vector3(c + off, 0.65, t) if ns else Vector3(t, 0.65, c + off)
					if not Blocks.is_road(p.x, p.z):
						continue
					road_n += 1
					q3.transform = Transform3D(Basis.IDENTITY, p)
					if not space.intersect_shape(q3, 1).is_empty():
						road_hit.append(p)
				t += 0.8
	_check(road_n > 5000 and road_hit.is_empty(), "road clear kerb to kerb: %d boxes, %d blocked %s" % [road_n, road_hit.size(), str(road_hit.slice(0, 8))])
	var kerb_hit: Array[Vector3] = []
	for spot: Vector3 in Blocks.KERB_CLEAR:
		for along: float in [-0.8, 0.0, 0.8]:
			for over in 9:
				var p := Vector3(spot.x + along, 0.65, spot.z - 1.2 + over * 0.4)
				q3.transform = Transform3D(Basis.IDENTITY, p)
				if not space.intersect_shape(q3, 1).is_empty():
					kerb_hit.append(p)
	_check(kerb_hit.is_empty(), "no city object where riders come up off the road %s" % str(kerb_hit.slice(0, 4)))

	# the Cut's promenade over both roads, from pavement to pavement: four kerbs, all open to a rider
	var cross_n := 0
	var cross_hit: Array[Vector3] = []
	for side: float in [-60.0, 60.0]:
		var pz := -11.0
		while pz <= 11.0:
			var px := -108.4
			while px <= -103.6:
				var p := Vector3(px, 0.66, side + pz)
				cross_n += 1
				q3.transform = Transform3D(Basis.IDENTITY, p)
				if not space.intersect_shape(q3, 1).is_empty():
					cross_hit.append(p)
				px += 0.4
			pz += 0.4
	_check(cross_n > 1000 and cross_hit.is_empty(), "the Cut's four road crossings clear: %d boxes, %d blocked %s" % [cross_n, cross_hit.size(), str(cross_hit.slice(0, 6))])

	# a rider sliding along a park wall into the end of a tag wall is turned out, not stopped square
	var square := 0
	var ends := 0
	for t: Array in Blocks.TAGS:
		if not t[3] or (t[0] as Vector3).x == -108.0:
			continue
		var n: Vector3 = t[1]
		var along := Vector3.UP.cross(n)
		for s: float in [-1.0, 1.0]:
			var from: Vector3 = t[0] - n * 0.55 + along * s * 5.5
			var hit := _hit(space, from, from - along * s * 4.0)
			if not hit.is_empty():
				ends += 1
				square += 1 if absf((hit.normal as Vector3).dot(along)) > 0.9 else 0
	_check(ends >= 12 and square == 0, "ends of tag walls turn a rider out: %d met, %d square" % [ends, square])

	# his mark belongs on the plaza statue and the south landmark: shops, lamps and screens carry the city's own names
	var skins: Array = (blocks.get("signs") as Object).get("_mats").keys()
	var branded := skins.filter(func(id: String) -> bool: return id.contains("ad_skate") or id.begins_with("logo:"))
	_check(skins.has("logofar") and branded.is_empty(), "his emblem only on the landmark, not on street signs %s" % str(branded))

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

	# street life: two scenes to a district, none where he rides, people only once he is near
	var street: Node = blocks.life.get("street")
	var zones_of: Dictionary = {}
	var close: Array[String] = []
	for sc: Dictionary in street.get("scenes"):
		var at: Vector3 = (sc.node as Node3D).global_position
		var zone: String = city.call("district_at", at)
		zones_of[zone] = int(zones_of.get(zone, 0)) + 1
		for list: Array in [city.get("rails"), city.get("lanes"), city.get("walks")]:
			for r: Rail in list:
				var c: Dictionary = r.closest(at)
				var p: Vector3 = c.point
				if absf(p.y - at.y) < 3.0 and Vector2(p.x - at.x, p.z - at.z).length() < 2.6:
					close.append("%s %.1f m" % [sc.id, Vector2(p.x - at.x, p.z - at.z).length()])
	_check((street.get("scenes") as Array).size() == 10 and zones_of.size() == 5 and zones_of.values().all(func(n: int) -> bool: return n == 2), "ten street scenes, two to a district %s" % str(zones_of))
	_check(close.is_empty(), "and none stands in a riding line %s" % str(close.slice(0, 5)))
	var waiting := 0
	var built := 0
	for sc: Dictionary in street.get("scenes"):
		waiting += (sc.people as Array).size()
		built += (sc.cast as Array).size()
	_check(waiting == 0 and built >= 10, "%d people built with the city, %d left for later" % [built, waiting])
	var still := 0
	for sc: Dictionary in street.get("scenes"):
		var node: Node3D = sc.node
		street.call("play", sc.id, 0.3)
		var before := _poses(node)
		street.call("play", sc.id, 1.7)
		if before == _poses(node):
			still += 1
			print("  does not move: ", sc.id)
	_check(still == 0, "every scene moves")
	# nobody is skated through: he rides at each of them and they are out of his way, then back in their places
	var through: Array[String] = []
	var lost: Array[String] = []
	var bodies := 0
	for sc: Dictionary in street.get("scenes"):
		for man: Dictionary in sc.aside:
			var one: Node3D = man.body
			var stood := one.global_position
			for n in 6: # a few steps of a ride right over where they stand
				street.call("give_way", stood + Vector3(0, 0, 0.1), Vector3(0, 0, -8), 1.0 / 60.0)
			var off := one.global_position - stood
			bodies += 1
			if Vector2(off.x, off.z - 0.1).length() < 0.85:
				through.append("%s %.2f" % [sc.id, Vector2(off.x, off.z - 0.1).length()])
			for n in 200:
				street.call("give_way", stood + Vector3(0, 0, 3.0), Vector3.ZERO, 1.0 / 60.0)
			if one.global_position.distance_to(stood) > 0.05:
				lost.append(str(sc.id))
	# what a man holds is his: it steps aside with him
	var loose := 0
	for sc: Dictionary in street.get("scenes"):
		for nth: int in sc.held:
			for tool: Node3D in sc.held[nth]:
				loose += int(tool.get_parent() != (sc.cast[nth].way as Dictionary).node)
	_check(loose == 0, "guitar, hammer and the rest move with whoever holds them (%d left behind)" % loose)
	_check(bodies >= 16 and through.is_empty() and lost.is_empty(), "%d people, cats and a robot get out of his way %s and come back %s" % [bodies, str(through), str(lost)])
	# and every solid thing of a scene has a body, clear of where the pavement is ridden
	var things := 0
	for sc: Dictionary in street.get("scenes"):
		things += (sc.node as Node3D).find_children("*", "CollisionShape3D", true, false).size()
	_check(things >= 20, "%d solid things in the scenes" % things)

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
	slow = _slowdown()
	t0 = Time.get_ticks_msec()
	full.call("build")
	ms = Time.get_ticks_msec() - t0
	limit = int(BUDGET * maxf(slow, _slowdown()))
	_check(ms < limit, "full City.build() %d ms < %d (parks script %s)" % [ms, limit, "present" if ResourceLoader.exists("res://world/skate_parks.gd") else "absent"])
	var all: Array = full.get("tag_spots")
	full.call("set_tag", all.size() - 1, "shoe")
	var quads: int = (full.get_node("CityBlocks").get("_tag_nodes") as Array).size()
	_check(quads == all.size(), "set_tag covers every spot: %d quads for %d spots" % [quads, all.size()])
	# Voss's towers go quiet behind him while he fights, and come back
	var own: Node = full.get_node("CityBlocks")
	var glow := (own.get("signs") as Object).call("_part_material", "glow") as ShaderMaterial
	var levels: Array[float] = []
	for step: Array in [["FLOOD  12 m", 0.5], ["BARON VOSS  //  THE THRONE", 1.0], ["BARON VOSS", -1.0]]:
		root.get_node("G").emit_signal("boss_hp", step[0], step[1])
		for i in 8:
			own.call("_process", 0.25)
		var now: Variant = glow.get_shader_parameter("hush")
		levels.append(0.0 if now == null else float(now))
	var told := 0
	for id: String in ["vface", "vbeam", "vland"]:
		told += 1 if ((own.get("signs") as Object).call("material", id) as ShaderMaterial).get_shader_parameter("hush") != null else 0
	_check(told == 3, "windows, trim and landmark columns all listen (%d of 3)" % told)
	_check(levels[0] == 0.0 and levels[1] > 0.5 and levels[2] == 0.0, "the towers behind the arena dim for Voss alone and come back %s" % str(levels))
	var fades := 0
	for node: Node in full.find_children("*", "MeshInstance3D", true, false):
		var statue := node as MeshInstance3D
		if statue.mesh != null and statue.mesh.resource_path.contains("statue"):
			for i in statue.mesh.get_surface_count():
				var m := statue.get_active_material(i) as BaseMaterial3D
				if m != null and m.distance_fade_mode in [BaseMaterial3D.DISTANCE_FADE_OBJECT_DITHER, BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER]:
					fades += 1
	_check(fades > 0, "plaza logo dithers away close to the camera (%d surfaces)" % fades)
	print("lanes %d walks %d rails %d tags %d marks %s" % [full.get("lanes").size(), full.get("walks").size(), full.get("rails").size(), full.get("tag_spots").size(), str(full.get("marks").keys())])
	print("RESULT: %d failure(s)" % _fails)
	quit(1 if _fails > 0 else 0)
