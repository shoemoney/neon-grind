extends "res://tests/play.gd"
## The camera in the five scenes the game is judged by, played by the filming bot with everything running: is the
## lens ever inside something, does one near surface or a passer-by fill the picture, can the rider be seen?
## The bot rides a little differently every time, so the limits are looser than on the fixed routes of test_camera.
## godot --headless --fixed-fps 120 --path . --script res://tests/test_camera_film.gd   (SCENES=yard,boss SECS=8 TRACE=1)

const Lens := preload("res://tests/lens_check.gd")
const JURY: PackedStringArray = ["yard", "plaza", "mega", "cut", "boss"]
const NEAR := 4.0 ## as in test_camera
const NEAR_SHARE := 0.35
const FIGHT := 12.0 ## metres: an enemy this near that he could see makes it a fight
const WALL_SEEN := 12.0 ## how far off one steep face still counts as filling a fight picture, and how much of it
const WALL_SHARE := 1.0 / 3.0
const HERO_SHARE := 0.18 ## of the picture's height, standing
const LOOM := 1.5 ## metres: closer than this a body in the picture is all anyone sees

var made := 0
var wrong := 0
var cam: Camera3D
var off := "" ## the part of him that was cut
var body: Node3D ## the hero as drawn
var brawl := {} ## what the pictures of a fight show
var turns: Array[float] = [] ## rad/s the view turns in a fight
var looked := Vector3.ZERO
var nearest := 99.0 ## how close anybody came to the lens: proof that they are looked at


func _run() -> void:
	root.size = Vector2i(1600, 900)
	if not await boot():
		quit(1)
		return
	current_scene = main
	cam = (main.get("rig") as Node).get("camera")
	for n: Node in main.find_children("*", "", true, false):
		if n.get_script() != null and (n.get_script() as Script).resource_path == "res://player/rider_visual.gd":
			body = n.get("hero")
	print("the drawn hero: ", body)
	g.connect("mission_finished", func(_id: String, _t: String, _ok: bool, _r: int) -> void: _results())
	_survey()
	physics_frame.connect(_drive)
	var names: PackedStringArray = OS.get_environment("SCENES").split(",", false)
	for n: String in names if not names.is_empty() else JURY:
		await _scene(n, SCN[n])
	await _ride_out()
	print("%d checks, %d failed" % [made, wrong])
	print("ALL PASS" if wrong == 0 else "FAILED")
	quit(0 if wrong == 0 else 1)


var throne_caught := 0


func _want(ok: bool, what: String) -> void:
	made += 1
	wrong += 0 if ok else 1
	print("  %s: %s" % ["ok" if ok else "FAIL", what])


func _watch(name: String, seconds: float, _finish: float = 0.0) -> void:
	nearest = 99.0
	brawl = {"n": 0, "both": 0, "next": 0, "nexts": 0, "wall": 0, "small": 0}
	turns.clear()
	looked = Vector3.ZERO
	var sum := {"n": 0, "inside": 0, "near": 0, "lost": 0, "cropped": 0, "loom": 0, "blocked": 0, "air": 0, "throne": 0, "behind": 0}
	var notes: PackedStringArray = []
	var left := int(seconds * 60.0)
	while left > 0:
		await process_frame
		await process_frame
		left -= 1
		if (main.get("rig") as Node).get("mode") != 0 or paused:
			continue
		var why := _judge()
		_judge_fight(why)
		sum.n += 1
		for k: String in why:
			sum[k] += 1
		if not why.is_empty():
			notes.append("%.1f %s | st %d hero %s lens %s" % [clock, ", ".join(PackedStringArray(why)) + (" (%s)" % off if why.has("cropped") or why.has("air") else ""), st(), str(pos().snappedf(0.1)), str((cam.global_position - pos()).snappedf(0.1))])
	print("%-6s %s nearest body %.1f m" % [name, str(sum), nearest])
	_fight_verdict(name)
	if OS.has_environment("TRACE"):
		print("    ", "\n    ".join(notes))
	var n := maxf(1.0, sum.n)
	_want(sum.n > seconds * 40.0, "%s: %d pictures" % [name, sum.n])
	_want(sum.inside == 0, "%s: the lens is inside something in %d" % [name, sum.inside])
	_want(sum.behind == 0, "%s: the lens is behind a wall or in a ramp's hollow in %d" % [name, sum.behind])
	_want(sum.near <= n * 0.06, "%s: one near surface over 35%% in %.1f%%" % [name, 100.0 * sum.near / n])
	_want(sum.lost <= n * 0.03, "%s: he is hidden by the world in %.1f%%" % [name, 100.0 * sum.lost / n])
	_want(sum.cropped <= n * 0.03, "%s: he is cut by the edge in %.1f%%" % [name, 100.0 * sum.cropped / n])
	_want(sum.air <= n * 0.03, "%s: in the air his head, the board or the landing is out of the picture, or he fills it, in %.1f%%" % [name, 100.0 * sum.air / n])
	if name == "boss":
		_want(throne_caught > n * 0.2, "%s: the throne check sees the throne when it looks at it (%d times)" % [name, throne_caught])
	_want(sum.throne <= n * 0.01, "%s: Voss's throne covers him in %.1f%%" % [name, 100.0 * sum.throne / n])
	_want(sum.loom <= n * 0.03, "%s: somebody stands right in front of the lens in %.1f%%" % [name, 100.0 * sum.loom / n])
	_want(sum.blocked <= n * 0.06, "%s: he is hidden by somebody in %.1f%%" % [name, 100.0 * sum.blocked / n])


## In a fight the picture has to show it: him, big enough, and at least one of them; and not mostly a wall.
func _judge_fight(why: Array[String]) -> void:
	var look := -cam.global_basis.z
	var turned := looked.angle_to(look) * 60.0 if looked != Vector3.ZERO else 0.0
	looked = Vector3.ZERO
	if st() == DOWN or bossing or s.get("vert"):
		return
	var eye := cam.global_position
	var view := cam.get_viewport().get_visible_rect().size
	var near := 0
	var shown := 0
	var next: Node3D = null
	var next_shown := false
	for a: Node3D in crowd.get("actors"):
		if not is_instance_valid(a) or not a.is_visible_in_tree() or not a.get("alive") or not a.get("hostile") or a.global_position.distance_to(pos()) > FIGHT or absf(a.global_position.y - pos().y) > 3.0:
			continue # (high over the ramp the picture is the air, not the men below)
		var at := a.global_position + Vector3.UP * 1.3
		if not _ray(pos() + Vector3.UP * 1.3, at).is_empty():
			continue
		near += 1
		var here := cam.is_position_in_frustum(at) and _ray(eye, at).is_empty()
		shown += 1 if here else 0
		if a.has_method("winding") and a.call("winding") and (next == null or float(a.call("urgency")) > float(next.call("urgency"))):
			next = a
			next_shown = here
	if near == 0:
		return
	looked = look
	if turned > 0.0:
		turns.append(turned)
	brawl.n += 1
	brawl.both += 1 if shown > 0 and not why.has("lost") and not why.has("cropped") else 0
	if next != null:
		brawl.nexts += 1
		brawl.next += 1 if next_shown else 0
	var tall := absf(cam.unproject_position(pos()).y - cam.unproject_position(pos() + Vector3.UP * 1.75).y) / view.y
	brawl.small += 1 if tall < HERO_SHARE else 0
	var faces := {}
	var most := 0
	for i in 144:
		var hit := _ray(eye, eye + cam.project_ray_normal(Vector2((i % 16 + 0.5) / 16.0, (i / 16 + 0.5) / 9.0) * view) * WALL_SEEN)
		if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.5:
			var id := hash([hit.collider_id, hit.shape])
			faces[id] = int(faces.get(id, 0)) + 1
			most = maxi(most, faces[id])
	brawl.wall += 1 if most > 144 * WALL_SHARE else 0
	if OS.has_environment("TRACE") and (shown == 0 or most > 144 * WALL_SHARE or tall < HERO_SHARE or turned > 4.0):
		print("FIGHT %.2f hero %s v %.1f lens %s look %s shown %d of %d wall %.0f%% tall %.2f turn %.1f" % [clock, pos().snappedf(0.1), s.get("speed"), (eye - pos()).snappedf(0.1), look.snappedf(0.01), shown, near, most / 1.44, tall, turned])


func _fight_verdict(name: String) -> void:
	if brawl.n < 60:
		return
	var n := float(brawl.n)
	turns.sort()
	print("%-6s FIGHT %d pictures: him and an enemy %.1f%%, the next attacker %.1f%% of %d, a wall over a third %.1f%%, him under %.0f%% of the height %.1f%%, the view turns %.1f rad/s (95 of 100), %.1f at most" % [name, brawl.n, 100.0 * brawl.both / n,
			100.0 * brawl.next / maxf(1.0, brawl.nexts), brawl.nexts, 100.0 * brawl.wall / n, 100.0 * HERO_SHARE, 100.0 * brawl.small / n, turns[int(turns.size() * 0.95)], turns[-1]])
	_want(brawl.both >= n * 0.7, "%s: in a fight he and an enemy are in the picture in %.1f%%" % [name, 100.0 * brawl.both / n])
	_want(brawl.wall <= n * 0.15, "%s: in a fight a wall takes over a third of %.1f%%" % [name, 100.0 * brawl.wall / n])
	_want(brawl.small <= n * 0.15, "%s: in a fight he is under %.0f%% of the height in %.1f%%" % [name, 100.0 * HERO_SHARE, 100.0 * brawl.small / n])
	_want(turns[int(turns.size() * 0.95)] < 6.0, "%s: in a fight the view turns slower than 6 rad/s in 95 of 100 (%.1f)" % [name, turns[int(turns.size() * 0.95)]])


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _judge() -> Array[String]:
	var why: Array[String] = []
	var eye := cam.global_position
	var view := cam.get_viewport().get_visible_rect().size
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	(ball.shape as SphereShape3D).radius = 0.12
	ball.transform.origin = eye
	ball.collision_mask = 1
	if not root.world_3d.direct_space_state.intersect_shape(ball, 1).is_empty():
		why.append("inside")
	var seen := 0
	var whole := true
	var up := s.global_basis.y if st() != DOWN else Vector3.UP
	for h: float in [0.1, 0.9, 1.6]:
		var p := pos() + up * h
		whole = whole and not cam.is_position_behind(p) and Rect2(Vector2.ZERO, view).has_point(cam.unproject_position(p))
		var hit := _ray(eye, p)
		seen += 1 if hit.is_empty() or (hit.position as Vector3).distance_to(p) < 0.35 else 0
	if seen < 2:
		why.append("lost")
	# Ramps and wall cladding are one-sided shells: from behind such a face the rays above go straight out through it and
	# all seems well, while the picture shows the dark inside. From his side the face is there.
	var walled := 0
	for h: float in [0.9, 1.3, 1.6]:
		var p := pos() + up * h
		walled += 1 if not _ray(p, eye).is_empty() and _ray(eye, p).is_empty() else 0
	if walled == 3:
		why.append("behind")
	off = "body line"
	# and where he is really drawn: a tuck or a grab hangs lower than the body line says
	if body != null and body.has_method("bone_position"):
		for bone: String in ["head", "foot.L", "foot.R"]:
			var p: Vector3 = body.global_transform * (body.call("bone_position", bone) as Vector3)
			var here := not cam.is_position_behind(p) and Rect2(Vector2.ZERO, view).has_point(cam.unproject_position(p))
			if not here:
				off = "%s at %s" % [bone, str((cam.unproject_position(p) / view).snappedf(0.01))]
			whole = whole and here
	if st() == AIR and body != null:
		var faults := Lens.air(cam, root.world_3d.direct_space_state, main.get("visual"), pos())
		if not faults.is_empty():
			why.append("air")
			off = ", ".join(faults)
	if not whole:
		why.append("cropped")
	var faces := {}
	var most := 0
	for i in 144:
		var at := Vector2((i % 16 + 0.5) / 16.0, (i / 16 + 0.5) / 9.0) * view
		var hit := _ray(eye, eye + cam.project_ray_normal(at) * NEAR)
		if not hit.is_empty() and (hit.normal as Vector3).y <= 0.8:
			var id := hash([hit.collider_id, hit.shape])
			faces[id] = int(faces.get(id, 0)) + 1
			most = maxi(most, faces[id])
	if most > 144 * NEAR_SHARE:
		why.append("near")
	for a: Node3D in crowd.get("actors"):
		if is_instance_valid(a) and "_throne" in a and is_instance_valid(a.get("_throne")):
			var throne: Node3D = a.get("_throne")
			if Lens.behind_throne(cam, throne, pos()):
				why.append("throne")
			# and the check itself: a line right through the throne must be caught
			if throne.has_meta("lens_parts") and Lens.in_the_way(throne, eye, throne.global_position + (throne.global_position - eye).normalized() * 6.0):
				throne_caught += 1
	# people: right at the lens, or on the line from it to him
	var chest := pos() + up * 0.9
	for a: Node3D in crowd.get("actors"):
		if not is_instance_valid(a) or not a.is_visible_in_tree() or a.get("dead") == true:
			continue
		var tall: float = a.get("height") if "height" in a else 1.8
		var foot := a.global_position
		var close := Geometry3D.get_closest_points_between_segments(foot, foot + Vector3.UP * tall, eye, chest)
		if close[0].distance_to(close[1]) < 0.3 and close[1].distance_to(eye) < eye.distance_to(chest) - 0.9 and not why.has("blocked"):
			why.append("blocked")
		var near_him := foot + Vector3.UP * clampf(eye.y - foot.y, 0.3, tall)
		nearest = minf(nearest, near_him.distance_to(eye))
		if near_him.distance_to(eye) < LOOM and not why.has("loom") and cam.is_position_in_frustum(near_him):
			why.append("loom")
	return why
