extends "res://tests/play.gd"
## How long does the world hide him? The filming bot rides all five districts (and the fights at Shoe HQ) and every
## picture the drawn triangles of the city are asked, not only its colliders: awnings, shutters, beams, leaves.
## hidden: his head and chest, or three of head, chest and feet, behind something the see-through hole does not open.
## panel: half the upper middle of the picture is one thing nearer than 2 m.
## Needs a picture: headless keeps no instance transforms, and most walls are instances. Run it as a film:
## SCRIPT=res://tests/measure_hidden.gd m5film.sh <tree> out.mp4 x x   (PASS="TRACE=1" for every covered picture)

const Index := preload("res://look/sight_index.gd")
const RIDE: Array = [["plaza", 10.0], ["row", 10.0], ["roof", 7.0], ["cut", 12.0], ["yard", 10.0], ["heights", 8.0], ["street", 8.0], ["tag", 12.0]]
const PANEL_FAR := 2.0
const SHEET_FAR := 2.5 ## metres: "near the lens" for a flat panel over a fifth of the picture
const Hole := preload("res://look/lens_hole.gd")

var idx: RefCounted
var cam: Camera3D
var body: Node3D
var total := {"n": 0, "covered": 0, "hidden": 0, "panel": 0, "sheet": 0, "over": 0, "wall": 0}
var spells: Array = [] ## every stretch of pictures in which he stayed hidden or a panel stood: [pictures, kind, scene, clock, pos, lens]
var lines := PackedStringArray()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	OS.unset_environment("SECS") # (the film script sets it; each district has its own here)
	if not await boot():
		quit(1)
		return
	current_scene = main
	cam = (main.get("rig") as Node).get("camera")
	for n: Node in main.find_children("*", "", true, false):
		if n.get_script() != null and (n.get_script() as Script).resource_path == "res://player/rider_visual.gd":
			body = n.get("hero")
	for i in 30: # anything that dresses materials does it on the first pictures
		await process_frame
	idx = Index.new()
	idx.setup(city)
	while not idx.done():
		idx.build(pos(), 100.0)
	g.connect("mission_finished", func(_id: String, _t: String, _ok: bool, _r: int) -> void: _results())
	_survey()
	physics_frame.connect(_drive)
	var names: PackedStringArray = OS.get_environment("SCENES").split(",", false)
	for r: Array in RIDE:
		if not names.is_empty() and not names.has(r[0]):
			continue
		var c: Dictionary = (SCN[r[0]] as Dictionary).duplicate()
		c.secs = r[1]
		await _scene(r[0], c)
	await _ride_out()
	if names.is_empty() or names.has("tour"):
		driving = false
		await _tour()
	if names.has("neon"):
		driving = false
		await _neon()
	var n := maxf(1.0, total.n)
	print("BOT SHEET flat panel over a fifth, near the lens: %.2f%% of %d pictures" % [100.0 * total.sheet / n, total.n])
	print("BOT THIN flat panel over a fifth that is not a building wall: %.2f%%" % [100.0 * _thin_n / n])
	print("BOT HIDDEN pictures=%d covered=%.2f%% hidden=%.2f%% panel=%.2f%% over_quarter_second=%d wallride=%d" % [total.n, 100.0 * total.covered / n, 100.0 * total.hidden / n, 100.0 * total.panel / n, total.over, total.wall])
	spells.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("BOT WORST ten:")
	for s_: Array in spells.slice(0, 10):
		print("BOT   %.2f s %s %s at %.1f s, him %s lens %s film %.2f" % [s_[0] / 60.0, s_[1], s_[2], s_[3], str((s_[4] as Vector3).snappedf(0.1)), str((s_[5] as Vector3).snappedf(0.1)), s_[6]])
	for l in lines: # (last: the film script shows only the first sixty lines)
		print("BOT ", l)
	quit()


func _points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if is_instance_valid(body) and body.is_inside_tree():
		for bone: String in ["head", "spine", "foot.L", "foot.R"]:
			out.append(body.global_transform * (body.call("bone_position", bone) as Vector3))
	if out.is_empty() or out[1].distance_to(pos() + Vector3.UP * 0.8) > 1.6:
		out = [pos() + Vector3.UP * 1.6, pos() + Vector3.UP * 1.05, pos() + Vector3.UP * 0.3, pos() + Vector3.UP * 0.3]
	return out


func _lost_behind(eye: Vector3, points: Array[Vector3], open: bool) -> bool:
	var hit: Array[bool] = []
	for p in points:
		hit.append(idx.covers(eye, p, open))
	return hit[0] and hit[1] or hit.count(true) >= 3


func _panel(eye: Vector3) -> bool:
	var size := Vector2(1280, 720)
	var near := 0
	for x in 6:
		for y: float in [0.12, 0.3, 0.48]:
			var ray := cam.project_ray_normal(Vector2((x + 0.5) / 6.0, y) * size)
			near += 1 if idx.first(eye, eye + ray * PANEL_FAR) < INF else 0
	return near >= 9


## The share of the picture one flat surface takes within SHEET_FAR of the lens. The ground is none (flat, and well under
## the lens); what the lens dissolves close to itself (look/lens_hole.gd) is looked through.
var _why := ""
var _thin := 0.0 ## the share of the biggest near panel that is not the wall of a building
var _thin_n := 0


func _sheet_share(eye: Vector3) -> float:
	var script: Script = Hole
	var gone: float = float(script.get_script_constant_map().get("GONE", 0.0)) + float(script.get_script_constant_map().get("BAND", 0.0)) * 0.5 # (the middle of the band)
	var planes := {}
	var most := 0
	var thin := {} # the same without the walls of buildings
	var most_thin := 0
	for x in 16:
		for y in 9:
			var ray := cam.project_ray_normal(Vector2((x + 0.5) / 16.0, (y + 0.5) / 9.0) * Vector2(1280, 720))
			var from := eye
			var hit: float = idx.first(from, eye + ray * SHEET_FAR)
			if hit < gone and not idx.hit_part.contains("wall=true") and ((eye + ray * hit).y > eye.y - 0.7 or absf(idx.hit_normal.y) < 0.35): # (as the shader has it)
				from = eye + ray * gone
				hit = idx.first(from, eye + ray * SHEET_FAR)
			if hit == INF:
				continue
			var at := from + ray * hit
			var way: Vector3 = idx.hit_normal
			if way.dot(ray) > 0.0:
				way = -way
			if way.y > 0.97 and at.y < eye.y - 0.7:
				continue
			var key := [way.snappedf(0.2), snappedf(way.dot(at), 0.25)]
			if not idx.hit_part.contains("wall=true"):
				thin[key] = int(thin.get(key, 0)) + 1
				most_thin = maxi(most_thin, thin[key])
			planes[key] = int(planes.get(key, 0)) + 1
			if planes[key] == 30 and OS.has_environment("TRACE"):
				_why = "n %s at %.1f m dy %.1f %s" % [str(way.snappedf(0.1)), eye.distance_to(at), at.y - eye.y, idx.hit_part]
			most = maxi(most, planes[key])
	_thin = most_thin / 144.0
	return most / 144.0


## Neon Row on purpose: up and down the arcade at x = -46, and set down among the stalls, riding every way.
func _neon() -> void:
	var space := (city as Node3D).get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.4
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = ball
	room.collision_mask = 1
	var starts: Array = []
	for x: float in [-47.2, -46.0, -44.8]:
		for z: float in [-118.0, -126.0, -134.0, -142.0]:
			for way: float in [-1.0, 1.0]:
				starts.append([Vector3(x, 2.0, z), Vector3(0.08 * way, 0, way)])
	var dice := RandomNumberGenerator.new()
	dice.seed = 46
	for i in 400:
		if starts.size() >= 60:
			break
		var at := Vector3(dice.randf_range(-45, 45), 2.0, dice.randf_range(-100, -68))
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 6.0, 1))
		if down.is_empty():
			continue
		at = down.position + Vector3.UP * 1.4
		var near := 0
		var way := Vector3.FORWARD
		for k in 4:
			var d := Vector3(sin(TAU * k / 4.0), 0, cos(TAU * k / 4.0))
			var reach: float = idx.first(at, at + d * 12.0)
			near += 1 if reach < 3.5 else 0
			if reach > 6.0:
				way = d
		if near >= 1:
			starts.append([at, way])
	_begin()
	var n := 0
	for start: Array in starts:
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(start[0], (start[0] as Vector3) + Vector3.DOWN * 6.0, 1))
		if down.is_empty():
			continue
		room.transform = Transform3D(Basis.IDENTITY, (down.position as Vector3) + Vector3.UP * 0.8)
		if not space.intersect_shape(room, 1).is_empty():
			continue
		n += 1
		put((down.position as Vector3) + Vector3.UP * 0.1, (start[1] as Vector3).normalized())
		var t := 0.0
		while t < 2.2:
			await process_frame
			t += 1.0 / 60.0
			s.set("virtual_input", {"fwd": 1.0, "right" if n % 2 == 0 else "left": 1.0 if t > 1.0 and t < 1.5 else 0.0})
			if t > 0.5:
				_look_once("neon %d" % n, t)
		for kind: String in run:
			if not (run[kind] as Array).is_empty():
				_end(run[kind], sum)
				run[kind] = []
	lines.append("neon: %d starts" % n)
	_finish_scene("neon")


func _watch(name: String, seconds: float, _finish: float = 0.0) -> void:
	var now := 0.0
	_begin()
	while now < seconds:
		await process_frame
		now += root.get_process_delta_time() / maxf(Engine.time_scale, 0.01)
		if (main.get("rig") as Node).get("mode") != 0 or paused:
			continue
		_look_once(name, now)
	_finish_scene(name)


var run := {}
var sum := {}


func _begin() -> void:
	run = {"hidden": [], "panel": [], "sheet": []}
	sum = {"n": 0, "covered": 0, "hidden": 0, "panel": 0, "sheet": 0, "over": 0, "wall": 0}


func _look_once(name: String, now: float) -> void:
	var eye := cam.global_position
	var points := _points()
	var look := _look()
	var open: bool = look != null and float(look.get("_hidden")) > 0.5
	var is_hidden := _lost_behind(eye, points, open)
	var panel := _panel(eye)
	sum.n += 1
	sum.covered += 1 if _lost_behind(eye, points, false) else 0
	sum.hidden += 1 if is_hidden else 0
	sum.panel += 1 if panel else 0
	_why = ""
	var sheet := _sheet_share(eye) > 0.2
	if sheet and OS.has_environment("TRACE") and sum.sheet % 4 == 0:
		lines.append("WHY %s %.2f film %.2f %s" % [name, now, _film_time(), _why])
	sum.sheet += 1 if sheet else 0
	_thin_n += 1 if _thin > 0.2 else 0
	sum.wall += 1 if st() == WALLRIDE else 0
	for kind: String in run:
		var on: bool = is_hidden if kind == "hidden" else (panel if kind == "panel" else sheet)
		var spell: Array = run[kind]
		if on:
			if spell.is_empty():
				spell.append_array([0, kind, name, now, pos(), eye, _film_time()])
			spell[0] += 1
		elif not spell.is_empty():
			_end(spell, sum)
			run[kind] = []


func _finish_scene(name: String) -> void:
	for kind: String in run:
		if not (run[kind] as Array).is_empty():
			_end(run[kind], sum)
	for k: String in sum:
		total[k] += sum[k]
	var n := maxf(1.0, sum.n)
	lines.append("SHEET %-8s %.2f%% of %d pictures" % [name, 100.0 * sum.sheet / n, sum.n])
	lines.append("SCENE %-8s pictures=%d covered=%.1f%% hidden=%.1f%% panel=%.1f%% over_quarter_second=%d wallride=%d" % [name, sum.n, 100.0 * sum.covered / n, 100.0 * sum.hidden / n, 100.0 * sum.panel / n, sum.over, sum.wall])


## The riding bot keeps to open lines. So he is also set down where things crowd him, in every district: under awnings,
## by walls, between posts. He rolls off into the most open way, turns, and is watched for a second and a half.
func _tour() -> void:
	const MARKS: Array = ["spawn", "hq", "neon_row", "shop", "cut", "cut_south", "yard", "heights", "loop_b"]
	const PER := 5
	var dice := RandomNumberGenerator.new()
	var marks: Dictionary = city.get("marks")
	var space := (city as Node3D).get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.45
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = ball
	room.collision_mask = 1
	crowd.call("clear", "bot")
	crowd.call("clear", "mission")
	_begin()
	for mark: String in MARKS:
		dice.seed = hash(mark)
		var found := 0
		for attempt in 600:
			if found >= PER:
				break
			var at: Vector3 = marks[mark] + Vector3(dice.randf_range(-25, 25), 0, dice.randf_range(-25, 25))
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 6.0, 1))
			if down.is_empty() or (down.normal as Vector3).y < 0.95:
				continue
			at = down.position
			room.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.8)
			if not space.intersect_shape(room, 1).is_empty():
				continue
			var near := 0
			var open_way := Vector3.FORWARD
			var far := 0.0
			for i in 8:
				var way := Vector3(sin(TAU * i / 8.0), 0, cos(TAU * i / 8.0))
				var from := at + Vector3.UP * 1.4
				var reach: float = minf(idx.first(from, from + way * 12.0), 12.0)
				near += 1 if reach < 3.5 else 0
				if reach > far:
					far = reach
					open_way = way
			if near < 3 or far < 5.0:
				continue
			found += 1
			if OS.has_environment("TRACE"):
				lines.append("START %s %d at %s face %s" % [mark, found, str(at.snappedf(0.01)), str(open_way.snappedf(0.001))])
			put(at + Vector3.UP * 0.1, open_way)
			var t := 0.0
			while t < 2.0:
				await process_frame
				t += 1.0 / 60.0
				s.set("virtual_input", {"fwd": 1.0, "right" if found % 2 == 0 else "left": 1.0 if t > 0.7 and t < 1.3 else 0.0})
				if t > 0.5:
					_look_once("tour " + mark, t)
			for kind: String in run:
				if not (run[kind] as Array).is_empty():
					_end(run[kind], sum)
					run[kind] = []
		lines.append("tour %s: %d spots" % [mark, found])
	_finish_scene("tour")


func _end(spell: Array, sum: Dictionary) -> void:
	spells.append(spell)
	if spell[1] == "hidden" and spell[0] > 15:
		sum.over += 1


var _look_node: Node


func _look() -> Node:
	if not is_instance_valid(_look_node):
		for n: Node in main.find_children("*", "Node3D", true, false):
			if n.get_script() != null and (n.get_script() as Script).resource_path == "res://look/look.gd":
				_look_node = n
				break
	return _look_node
