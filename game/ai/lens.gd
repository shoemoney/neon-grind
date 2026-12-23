extends RefCounted
## Keeps the view free in the boss fight: whatever stands at the lens or on the line from it to the skater, a wing of
## the fallen throne, a brazier, a ramp, melts away within a tenth of a second and comes back when he is past it.

const AT_LENS := 2.2 ## metres round the camera that stay empty
const BY_LINE := 0.2 ## and round the line of sight

var _parts: Array[MeshInstance3D] = []
var _boxes: Array[AABB] = []
var _level: PackedFloat32Array = []
var _turn := 0
var _until: PackedFloat32Array = [] ## seconds a part stays away after it last covered him
var _skins := {} ## mesh -> its triangles, made when first needed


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
		_until.append(0.0)


func step(eye: Vector3, hero: Vector3, real: float) -> void:
	_turn += 1
	for i in _parts.size():
		var mi: Variant = _parts[i]
		if not is_instance_valid(mi):
			continue
		var part := mi as MeshInstance3D
		if (i + _turn) % 6 == 0: # they tip over and roll
			_boxes[i] = part.global_transform * part.get_aabb()
		# Near him the box says too much: a ramp he stands on, a rail under him. There the surface itself is asked, so the
		# wreck he rides through opens up in front of him and the ramp stays.
		_until[i] = 0.25 if _covers(part, _boxes[i], eye, hero) else maxf(0.0, _until[i] - real)
		var want := 1.0 if _until[i] > 0.0 or in_the_way(_boxes[i], eye, hero) else 0.0
		if want == _level[i]:
			continue
		_level[i] = move_toward(_level[i], want, real * (20.0 if want > 0.0 else 10.0))
		part.transparency = _level[i]


## Is a surface of this part between the lens and his head, his chest or his knees?
func _covers(part: MeshInstance3D, box: AABB, eye: Vector3, hero: Vector3) -> bool:
	if box.end.y < hero.y + 0.2 or box.grow(0.3).intersects_segment(eye, hero) == null:
		return false
	var skin: TriangleMesh = _skins.get(part.mesh)
	if skin == null:
		skin = part.mesh.generate_triangle_mesh()
		_skins[part.mesh] = skin
	if skin == null:
		return false
	var into := part.global_transform.affine_inverse()
	for up: float in [0.5, 0.0, -0.5]:
		if not skin.intersect_segment(into * eye, into * (hero + Vector3.UP * up)).is_empty():
			return true
	return false


static func in_the_way(box: AABB, eye: Vector3, hero: Vector3) -> bool:
	var near := eye.clamp(box.position, box.end)
	if near.distance_squared_to(eye) < AT_LENS * AT_LENS:
		return true
	# stop short of him: what he stands on or grinds is not in his way
	var stop := eye + (hero - eye) * maxf(0.0, 1.0 - 1.6 / maxf(1.6, eye.distance_to(hero)))
	return box.grow(BY_LINE).intersects_segment(eye, stop) != null
