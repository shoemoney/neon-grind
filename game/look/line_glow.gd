extends MeshInstance3D
## The line ahead: a thin pulse of light running along the rail the rider is heading for, so the next
## grind reads before the city does. Gone while grinding, bailing or standing still.

const REACH := 15.0
const STEP := 0.6

var _mesh := ImmediateMesh.new()
var _rail: Object
var _start := 0.0
var _way := 1.0
var _strength := 0.0
var _wait := 0.0

func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = Look.light("ribbon", {"energy": 1.5, "pulse": 1.0})

func _process(delta: float) -> void:
	var g := get_node_or_null("/root/G")
	var p: Variant = g.get("player") if g else null
	var city: Variant = g.get("city") if g else null
	var cam := get_viewport().get_camera_3d()
	if not (p is Node3D and is_instance_valid(p) and city is Node and is_instance_valid(city)) or cam == null or not (p as Node3D).is_inside_tree():
		visible = false
		return
	var player := p as Node3D
	var vel: Vector3 = player.get("velocity") if player.get("velocity") != null else Vector3.ZERO
	var state := int(player.get("state")) if player.get("state") != null else 0
	var live: bool = (state == 0 or state == 1 or state == 3) and vel.length() > 3.0 and g.get("state") == "play"
	_wait -= delta
	if live and _wait <= 0.0:
		_wait = 0.2
		var flat := Vector3(vel.x, 0.0, vel.z)
		var hit: Dictionary = city.call("find_rail", player.global_position + flat.limit_length(9.0) * 0.75, vel, 4.5)
		live = not hit.is_empty()
		if live:
			_rail = hit.rail
			_start = hit.dist
			_way = 1.0 if (_rail.call("tangent", _start) as Vector3).dot(vel) >= 0.0 else -1.0
		else:
			_rail = null
	_strength = move_toward(_strength, 1.0 if live and _rail != null else 0.0, delta * 5.0)
	visible = _strength > 0.01 and _rail != null
	_mesh.clear_surfaces()
	if not visible:
		return
	var eye := cam.global_position
	var length: float = _rail.get("length")
	var closed: bool = _rail.get("closed")
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var from := -4.0
	for i in int((REACH - from) / STEP) + 1:
		var run := from + i * STEP
		var d := _start + run * _way
		if not closed:
			d = clampf(d, 0.0, length)
		var at: Vector3 = _rail.call("sample", d)
		var along: Vector3 = _rail.call("tangent", d)
		at.y += 0.05
		# never thinner than a pixel and a half either way, or it boils at the far end
		var pixel := 2.0 * eye.distance_to(at) / (cam.get_camera_projection().y.y * get_viewport().get_visible_rect().size.y)
		var side := along.cross(eye - at).normalized() * maxf(0.055, pixel * 0.75)
		var fade := smoothstep(from, 0.0, run) * smoothstep(REACH, 5.0, run) * _strength * lerpf(1.0, 0.25, Look.fight) # with men about, the lines on the floor are theirs
		_mesh.surface_set_color(Color(0.42, 0.82, 1.0, fade * 0.6))
		for v in 2:
			_mesh.surface_set_uv(Vector2(run, float(v)))
			_mesh.surface_add_vertex(at + side * (float(v) * 2.0 - 1.0))
	_mesh.surface_end()
