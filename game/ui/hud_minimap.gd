extends Control
## Diamond minimap: rotates with the camera; enemies, mission rings and the waypoint clamp to the frame.

const Kit := preload("res://ui/ui_kit.gd")
const PX_PER_M := 1.9

var waypoint_active := false
var waypoint := Vector3.ZERO

var _mask := Control.new()
var _map := Control.new()
var _marks := Control.new()
var _missions: Array = []
var _missions_t := 0.0


func _ready() -> void:
	_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_mask.draw.connect(func() -> void: _mask.draw_colored_polygon(shape(), Color.WHITE))
	for c: Control in [_mask, _map, _marks]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_mask)
	_mask.add_child(_map)
	add_child(_marks)
	_map.draw.connect(_draw_map)
	_marks.draw.connect(_draw_marks)


## Round-cut diamond: the logo outline with its tips clipped.
func shape() -> PackedVector2Array:
	var src := Kit.diamond_points(Rect2(Vector2.ZERO, size))
	var out := PackedVector2Array()
	for i in src.size():
		var p := src[i]
		out.append(p.lerp(src[(i - 1 + src.size()) % src.size()], 0.08))
		out.append(p.lerp(src[(i + 1) % src.size()], 0.08))
	return out


func tick(delta: float) -> void:
	_missions_t -= delta
	if _missions_t <= 0.0:
		_missions_t = 0.5
		var m := get_tree().get_first_node_in_group("missions")
		_missions = m.call("list") if m and m.has_method("list") else []
	_map.queue_redraw()
	_marks.queue_redraw()


func _centre() -> Vector2:
	return size * Vector2(0.52, 0.46)


func _rot() -> float:
	if not is_instance_valid(G.camera):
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
	var limit := size.y * 0.27
	return _centre() + rel.limit_length(limit)


func _draw_map() -> void:
	_map.draw_rect(Rect2(Vector2.ZERO, size), Color(0.012, 0.02, 0.038, 0.94))
	_map.draw_set_transform_matrix(_xf())
	Kit.district_map(_map, G.turf)


func _draw_marks() -> void:
	var pts := shape()
	Kit.outline(_marks, pts, Color(0, 0, 0, 0.8), 7.0)
	Kit.outline(_marks, pts, Kit.BLUE, 2.5)
	for m: Dictionary in _missions:
		if m.get("unlocked", true) and not m.get("done", false) and m.has("pos"):
			var p := _project(m.pos)
			_marks.draw_arc(p, 7.0, 0, TAU, 20, Kit.WHITE, 2.5, true)
			_marks.draw_circle(p, 2.0, Kit.BLUE)
	var o := _origin()
	for n in get_tree().get_nodes_in_group("npcs"):
		var a := n as Node3D
		if a == null or a.get("dead") == true:
			continue
		var kind := str(a.get("kind"))
		if kind.begins_with("ped") or a.global_position.distance_to(o) > 70.0:
			continue
		var col := Kit.AMBER if kind in ["cop", "drone"] else (Kit.CRIMSON if kind == "boss" else Kit.MAGENTA)
		var q := _project(a.global_position)
		_marks.draw_circle(q, 6.0 if kind == "boss" else 4.5, Color.BLACK)
		_marks.draw_circle(q, 4.5 if kind == "boss" else 3.2, col)
	if waypoint_active:
		var w := _project(waypoint)
		var d := PackedVector2Array([w + Vector2(0, -10), w + Vector2(8, 0), w + Vector2(0, 10), w + Vector2(-8, 0)])
		_marks.draw_colored_polygon(d, Kit.WHITE)
		Kit.outline(_marks, d, Kit.BLUE, 2.0)
	# North tick
	var n_dir := Vector2.from_angle(_rot() - PI / 2)
	var np := _centre() + n_dir * size.y * 0.39
	Kit.text(_marks, np + Vector2(0, 6), "N", 16, Kit.WHITE, Kit.BOLD, 1)
	# Player arrow
	var heading := Vector3.FORWARD
	if is_instance_valid(G.player):
		var h: Variant = G.player.get("heading")
		if h is Vector3:
			heading = h
	var a_rot := Vector2(heading.x, heading.z).angle() + _rot()
	var c := _centre()
	var arrow := PackedVector2Array([c + Vector2(11, 0).rotated(a_rot), c + Vector2(-8, 8).rotated(a_rot), c + Vector2(-3, 0).rotated(a_rot), c + Vector2(-8, -8).rotated(a_rot)])
	_marks.draw_colored_polygon(arrow, Kit.BLUE)
	Kit.outline(_marks, arrow, Kit.WHITE, 1.5)
