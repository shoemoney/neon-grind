class_name City
extends Node3D
## The open district. Owns every grindable rail, the traffic/pedestrian loops, marks and tag spots.

signal built

const BLOCKS := "res://world/city_blocks.gd"
const PARKS := "res://world/skate_parks.gd"
const CELL := 8.0
## [district, rect in x/z]. First containing rect wins, otherwise the nearest.
const AREAS: Array = [
	["The Cut", Rect2(-175, -175, 103, 350)],
	["Diamond Plaza", Rect2(-53, -53, 106, 106)],
	["Neon Row", Rect2(-72, -175, 125, 108)],
	["Chrome Heights", Rect2(53, -175, 122, 175)],
	["Razorback Yard", Rect2(53, 0, 122, 175)],
	["Diamond Plaza", Rect2(-53, 53, 106, 122)],
]

var rails: Array[Rail] = []
var posts: Array[Vector4] = [] ## what stands thin and upright and stops nobody: x, foot, z, radius. A falling man goes round it
var lanes: Array[Rail] = []
var walks: Array[Rail] = []
var marks: Dictionary[String, Vector3] = {}
var tag_spots: Array[Dictionary] = []

var _grid: Dictionary = {} ## Vector2i -> PackedInt32Array of (rail << 12 | segment)
var _indexed := 0
var _blocks: Node3D

func _ready() -> void:
	G.city = self
	(load("res://world/tags.gd") as GDScript).call("reset")

var breathe := Callable() ## main.gd sets it on a start with a window: awaited between the parts

func build() -> void:
	G.city = self
	var script: GDScript = load(BLOCKS)
	# the parks are a third of the work and only need our tag spots: they are laid on a thread, for a city of their own,
	# and handed over below in the order they always had
	var parks: Node = null
	var beside: Thread = null
	var lent := City.new()
	if ResourceLoader.exists(PARKS):
		var made: GDScript = load(PARKS)
		if made != null and made.can_instantiate():
			parks = made.new()
			parks.name = "SkateParks"
			for t: Array in script.get_script_constant_map()["TAGS"]:
				lent.tag_spots.append({"pos": t[0], "normal": t[1], "district": t[2]})
			# On the main thread, on purpose. The parks make materials, meshes and particles as they go, and doing that on
			# a thread while the streets do the same corrupted memory: a run died with "double free" in den.gd's _smoke.
			# It saves about a second. NG_THREADS=1 brings it back for experiments only; never ship it switched on.
			if OS.get_environment("NG_THREADS") == "1" and DisplayServer.get_name() != "headless":
				beside = Thread.new()
				if beside.start(parks.call.bind("lay", lent)) != OK:
					beside = null
			if beside == null:
				await parks.call("lay", lent, breathe)
	_blocks = script.new()
	_blocks.name = "CityBlocks"
	add_child(_blocks)
	if parks:
		_blocks.set("beside", lent.rails)
	await _blocks.call("build", self)
	if parks:
		if beside:
			beside.wait_to_finish()
		for rail in lent.rails:
			add_rail(rail)
		posts.append_array(lent.posts)
		marks.merge(lent.marks, true)
		tag_spots.append_array(lent.tag_spots.slice(tag_spots.size()))
		add_child(parks)
		parks.call("finish")
	lent.free()
	_blocks.call("finish_tags")
	built.emit()

## owner is "rival" or "shoe".
func set_tag(index: int, owner: String) -> void:
	if _blocks != null:
		_blocks.call("set_tag", index, owner)

func add_rail(rail: Rail) -> void:
	rails.append(rail)
	_index_new()

func _index_new() -> void:
	while _indexed < rails.size():
		var p := rails[_indexed].points
		for s in p.size() - 1:
			var a := p[s]
			var b := p[s + 1]
			var steps := maxi(1, ceili(Vector2(b.x - a.x, b.z - a.z).length() / (CELL * 0.5)))
			var key := (_indexed << 12) | s
			for i in steps:
				var u := a.lerp(b, float(i) / steps)
				var v := a.lerp(b, float(i + 1) / steps)
				for cx in range(floori(minf(u.x, v.x) / CELL), floori(maxf(u.x, v.x) / CELL) + 1):
					for cz in range(floori(minf(u.z, v.z) / CELL), floori(maxf(u.z, v.z) / CELL) + 1):
						var c := Vector2i(cx, cz)
						var list: PackedInt32Array = _grid.get(c, PackedInt32Array())
						if list.is_empty() or list[list.size() - 1] != key:
							list.append(key)
							_grid[c] = list
		_indexed += 1

## Best rail within radius: favours ones lined up with vel, below and ahead. {rail, dist, point, gap} or {}.
func find_rail(pos: Vector3, vel: Vector3, radius: float) -> Dictionary:
	if _indexed < rails.size():
		_index_new()
	var dir := Vector3.ZERO
	if vel.length_squared() > 0.04:
		dir = vel.normalized()
	var best := INF
	var best_key := -1
	var best_point := Vector3.ZERO
	var best_gap := 0.0
	var best_t := 0.0
	var r2 := radius * radius
	for cx in range(floori((pos.x - radius) / CELL), floori((pos.x + radius) / CELL) + 1):
		for cz in range(floori((pos.z - radius) / CELL), floori((pos.z + radius) / CELL) + 1):
			var list: Variant = _grid.get(Vector2i(cx, cz))
			if list == null:
				continue
			for key: int in (list as PackedInt32Array):
				var pts := rails[key >> 12].points
				var s := key & 4095
				var a := pts[s]
				var ab := pts[s + 1] - a
				var t := clampf((pos - a).dot(ab) / maxf(0.0001, ab.length_squared()), 0.0, 1.0)
				var q := a + ab * t
				var d2 := q.distance_squared_to(pos)
				if d2 > r2:
					continue
				var gap := sqrt(d2)
				var score := gap + maxf(0.0, q.y - pos.y - 0.35) * 1.5
				if dir != Vector3.ZERO:
					score += (1.0 - absf(ab.normalized().dot(dir))) * 1.1
					score += maxf(0.0, -(q - pos).dot(dir)) * 0.4
				if score < best:
					best = score
					best_key = key
					best_point = q
					best_gap = gap
					best_t = t
	if best_key < 0:
		return {}
	var rail := rails[best_key >> 12]
	var seg := best_key & 4095
	return {"rail": rail, "dist": lerpf(rail.cum[seg], rail.cum[seg + 1], best_t), "point": best_point, "gap": best_gap}

func district_at(pos: Vector3) -> String:
	var p := Vector2(pos.x, pos.z)
	var out := "Diamond Plaza"
	var best := INF
	for area: Array in AREAS:
		var r: Rect2 = area[1]
		var d := p.distance_squared_to(p.clamp(r.position, r.end))
		if d < best:
			best = d
			out = area[0]
			if d <= 0.0:
				break
	return out

## Highest solid surface under y = 40 (needs a physics frame after build).
func ground_height(x: float, z: float) -> float:
	if is_inside_tree():
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 40.0, z), Vector3(x, -20.0, z), 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			return (hit.position as Vector3).y
	var road := absf(absf(x) - 60.0) < 7.0 or absf(absf(z) - 60.0) < 7.0
	return 0.0 if road else 0.15
