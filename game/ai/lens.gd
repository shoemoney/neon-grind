extends RefCounted
## Keeps the view free in the boss fight: whatever stands at the lens or on the line from it to the skater, a wing of
## the fallen throne, a brazier, a ramp, melts away within a tenth of a second and comes back when he is past it.

const AT_LENS := 2.2 ## metres round the camera that stay empty
const BY_LINE := 0.2 ## and round the line of sight

var _parts: Array[MeshInstance3D] = []
var _boxes: Array[AABB] = []
var _level: PackedFloat32Array = []
var _turn := 0


func add(home: Node) -> void:
	if home == null:
		return
	for n: Node in home.find_children("*", "MeshInstance3D", true, false) + ([home] if home is MeshInstance3D else []):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi in _parts:
			continue
		# floor rings, decals and the wall of light far out are no obstacle
		var box := mi.global_transform * mi.get_aabb()
		if box.size.y < 0.3 or box.size.length() > 26.0:
			continue
		_parts.append(mi)
		_boxes.append(box)
		_level.append(0.0)


func step(eye: Vector3, hero: Vector3, real: float) -> void:
	_turn += 1
	for i in _parts.size():
		var mi: Variant = _parts[i]
		if not is_instance_valid(mi):
			continue
		var part := mi as MeshInstance3D
		if (i + _turn) % 6 == 0: # they tip over and roll
			_boxes[i] = part.global_transform * part.get_aabb()
		var want := 1.0 if in_the_way(_boxes[i], eye, hero) else 0.0
		if want == _level[i]:
			continue
		_level[i] = move_toward(_level[i], want, real * 10.0)
		part.transparency = _level[i]


static func in_the_way(box: AABB, eye: Vector3, hero: Vector3) -> bool:
	var near := eye.clamp(box.position, box.end)
	if near.distance_squared_to(eye) < AT_LENS * AT_LENS:
		return true
	# stop short of him: what he stands on or grinds is not in his way
	var stop := eye + (hero - eye) * maxf(0.0, 1.0 - 1.6 / maxf(1.6, eye.distance_to(hero)))
	return box.grow(BY_LINE).intersects_segment(eye, stop) != null
