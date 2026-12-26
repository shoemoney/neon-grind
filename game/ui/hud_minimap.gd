extends Control
## Minimap in the house panel shape: turns with the camera or stays north-up; markers clamp to the frame.

const Kit := preload("res://ui/ui_kit.gd")
const Rails := preload("res://ui/rail_layer.gd")
const PX_PER_M := 2.0
const CUT := 34.0

var waypoint_active := false
var waypoint := Vector3.ZERO

var district := ""
var district_t := 0.0 ## seconds left on the "entering" label

var _mask := Control.new()
var _back := ColorRect.new()
var _map := Node2D.new()
var _rails: MeshInstance2D = Rails.new(16.0, 3.0, 1.2, 0.0)
var _rim := Control.new() ## the frame never changes: drawn once, under the marks
var _marks := Control.new()
var _missions: Array = []
var _jobs: Array = []
var _slow_t := 0.0
var _turf_seen := ""


func _ready() -> void:
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_mask.draw.connect(func() -> void: _mask.draw_colored_polygon(shape(), Color.WHITE))
	_back.color = Color(0.012, 0.02, 0.038, 0.94)
	for c: Control in [_mask, _back, _rim, _marks]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mask)
	_mask.add_child(_back)
	_mask.add_child(_map)
	_map.add_child(_rails)
	(_rails as Rails).set_scale_px(PX_PER_M)
	add_child(_rim)
	add_child(_marks)
	_rim.draw.connect(_draw_rim)
	# Drawn once in world metres; only its transform changes per frame.
	_map.draw.connect(func() -> void: Kit.district_map(_map, G.turf, true))
	_marks.draw.connect(_draw_marks)


func shape() -> PackedVector2Array:
	return Kit.panel_points(Rect2(Vector2.ZERO, size), CUT)


func tick(delta: float, hold_label: bool = false) -> void:
	_slow_t -= delta
	if not hold_label:
		district_t = maxf(0.0, district_t - delta)
	if _slow_t <= 0.0:
		_slow_t = 0.4
		var m := get_tree().get_first_node_in_group("missions")
		_missions = m.call("list") if m and m.has_method("list") else []
		_jobs = m.call("list_jobs") if m and m.has_method("list_jobs") else []
		var turf := str(G.turf)
		if Kit.city_geo(G.city) or turf != _turf_seen:
			_turf_seen = turf
			_map.queue_redraw()
			_rails.refresh()
		if G.city and G.city.has_method("district_at") and is_instance_valid(G.player):
			var here: String = G.city.call("district_at", G.player.global_position)
			if here != district:
				district = here
				district_t = 3.5 if not here.is_empty() else 0.0
	_map.transform = _xf()
	_marks.queue_redraw()


func _centre() -> Vector2:
	return size * Vector2(0.5, 0.54)


func _rot() -> float:
	if not is_instance_valid(G.camera) or G.settings.get("north_up", false):
		return 0.0
	var f := -G.camera.global_basis.z
	if Vector2(f.x, f.z).length() < 0.05:
		return 0.0
	return -PI / 2 - Vector2(f.x, f.z).angle()


func _origin() -> Vector3:
	return G.player.global_position if is_instance_valid(G.player) else Vector3.ZERO


func _xf() -> Transform2D:
	var o := _origin()
	return Transform2D(0.0, _centre()) * Transform2D(_rot(), Vector2.ZERO) * Transform2D(0.0, Vector2.ONE * PX_PER_M, 0.0, Vector2.ZERO) * Transform2D(0.0, -Vector2(o.x, o.z))


func _project(world: Vector3) -> Vector2:
	var p := _xf() * Vector2(world.x, world.z)
	var rel := p - _centre()
	# Slide along the ray to the frame, inside the cut corners.
	var k := 1.0
	for axis in 2:
		var room := (size[axis] - _centre()[axis] if rel[axis] > 0.0 else _centre()[axis]) - 20.0
		if absf(rel[axis]) > room:
			k = minf(k, room / absf(rel[axis]))
	var q := rel * k
	var corner := size.x * 0.5 + size.y * 0.5 - CUT * 1.9
	if signf(q.x) == signf(q.y) and absf(q.x) + absf(q.y) > corner:
		q *= corner / (absf(q.x) + absf(q.y))
	return _centre() + q


func _draw_rim() -> void:
	Kit.outline(_rim, shape(), Color(0, 0, 0, 0.7), 6.0)
	Kit.outline(_rim, shape(), Kit.BLUE, 2.5)


var _pinned: Array[Vector2] = []

## One sign to a spot: what would lie on another is left out. North is there first, then the next mission.
func _pin(at: Vector2, symbol: String, fill: Color, ink: Color, r: float) -> void:
	if _pinned.any(func(q: Vector2) -> bool: return q.distance_to(at) < 26.0):
		return
	_pinned.append(at)
	Kit.pin(_marks, at, symbol, fill, ink, r)


func _draw_marks() -> void:
	var o := _origin()
	_pinned = [_project(o + Vector3(0, 0, -400))]
	for m: Dictionary in _missions:
		if m.get("unlocked", true) and not m.get("done", false) and m.has("pos"):
			_pin(_project(m.pos), "!", Kit.BLUE, Color(0.01, 0.03, 0.08), 14.0)
	if G.city:
		var marks: Variant = G.city.get("marks")
		if marks is Dictionary and (marks as Dictionary).has("shop"):
			_pin(_project(marks["shop"]), "$", Kit.WHITE, Kit.BLUE_DEEP, 13.0)
	for j: Dictionary in _jobs:
		if j.has("pos") and not str(j.get("id", "")).begins_with("daily_") and not j.get("done", false) and (j.pos as Vector3).distance_to(o) < 90.0:
			_pin(_project(j.pos), "J", Color(0.62, 0.72, 0.86), Color(0.01, 0.03, 0.08), 10.0)
	for n in Kit.npcs(get_tree()):
		var a := n as Node3D
		if a == null:
			continue
		var kind := str(a.get("kind"))
		if kind.begins_with("ped") or a.global_position.distance_to(o) > 70.0:
			continue
		# Shape carries the faction as well as colour: gang triangle, Nova square, boss diamond.
		var q := _project(a.global_position)
		var nova := kind in ["cop", "drone", "enforcer", "gunship"]
		var col := Kit.CRIMSON if kind == "boss" else (Kit.AMBER if nova else Kit.MAGENTA)
		var r := 11.0 if kind == "boss" else 8.0
		var pts_in := PackedVector2Array([Vector2(0, -r), Vector2(r, r * 0.85), Vector2(-r, r * 0.85)])
		if kind == "boss":
			pts_in = PackedVector2Array([Vector2(0, -r), Vector2(r, 0), Vector2(0, r), Vector2(-r, 0)])
		elif nova:
			pts_in = PackedVector2Array([Vector2(-r, -r) * 0.8, Vector2(r, -r) * 0.8, Vector2(r, r) * 0.8, Vector2(-r, r) * 0.8])
		var mark := Transform2D(0.0, q) * pts_in
		Kit.outline(_marks, mark, Color.BLACK, 5.0)
		_marks.draw_colored_polygon(mark, col)
	if waypoint_active:
		var w := _project(waypoint)
		var d := PackedVector2Array([w + Vector2(0, -15), w + Vector2(12, 0), w + Vector2(0, 15), w + Vector2(-12, 0)])
		_marks.draw_colored_polygon(d, Kit.WHITE)
		Kit.outline(_marks, d, Kit.BLUE, 4.0)
	# North tick
	var np := _project(_origin() + Vector3(0, 0, -400))
	_marks.draw_circle(np, 12.0, Color(0.01, 0.03, 0.08, 0.85))
	Kit.text(_marks, np + Vector2(0, 7), "N", 20, Kit.WHITE, Kit.BOLD, 1, 0.0)
	# Player arrow
	var heading := Vector3.FORWARD
	if is_instance_valid(G.player):
		var h: Variant = G.player.get("heading")
		if h is Vector3:
			heading = h
	var a_rot := Vector2(heading.x, heading.z).angle() + _rot()
	var c := _centre()
	var arrow := PackedVector2Array([c + Vector2(18, 0).rotated(a_rot), c + Vector2(-12, 13).rotated(a_rot), c + Vector2(-5, 0).rotated(a_rot), c + Vector2(-12, -13).rotated(a_rot)])
	Kit.outline(_marks, arrow, Color(0, 0, 0, 0.8), 7.0)
	_marks.draw_colored_polygon(arrow, Kit.WHITE)
	Kit.outline(_marks, arrow, Kit.BLUE, 2.5)
