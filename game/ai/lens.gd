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


## The same for people, in any fight (the rig holds one). An enemy within CLOSE of the lens, or well in front of him on
## the line to it, goes: all of him, shield and iron too, in a tenth of a second, dissolving as anybody does there
## (look/characters.gd). Actors spare whoever is hitting him until the lens is all but inside, and that was the brute's
## fist over a third of the picture: this has the last word, after them and before they are drawn.
class Clear extends Node:
	const CLOSE := 1.8 ## metres from the lens to his body
	const BACK := 2.1 ## and this far before he returns, or he flickers on the edge
	const BEFORE := 1.2 ## metres nearer the lens than the skater, to count as in front of him

	var rig: Node3D
	var _gone := {} ## actor id -> 0..1

	func _init(rig_: Node3D = null) -> void:
		rig = rig_
		process_priority = 45 # after the camera and every actor, before look/characters.gd at 50

	func _process(delta: float) -> void:
		var cam: Camera3D = rig.get("camera")
		var hero: Node3D = G.player
		var crowd := get_tree().get_first_node_in_group("crowd")
		var list: Variant = crowd.get("actors") if crowd else null
		if not list is Array or cam == null or not cam.current or hero == null or not is_instance_valid(hero) or rig.get("mode") != 0:
			_gone.clear()
			return
		var eye := cam.global_position
		var chest := hero.global_position + Vector3.UP
		var step_ := delta / maxf(Engine.time_scale, 0.05) * 10.0
		for a: Variant in list:
			if not is_instance_valid(a) or not a.has_method("_set_fade"):
				continue
			var id: int = a.get_instance_id()
			var was: float = _gone.get(id, 0.0)
			var want := 0.0
			# (Voss is the scene and the dead clear away by themselves)
			if a.get("alive") == true and a.get("hostile") == true and a.get("kind") != "boss":
				want = float(blocks(eye, chest, (a as Node3D).global_position, a.get("radius"), a.get("height"), was > 0.0))
			if want == 0.0 and was == 0.0:
				continue
			var now := move_toward(was, want, step_)
			_gone[id] = now
			if now <= 0.0:
				_gone.erase(id)
			if now > float(a.get("_fade")):
				a.set("_melt", now)
				a.call("_set_fade", now)
			# the light on what he will hit with is a thing of its own: without him it hung in the air
			var spark: Variant = a.get("_threat_light")
			if now > 0.5 and is_instance_valid(spark):
				spark.visible = false

	## Is this man, feet at `at`, in the way of a lens at `eye` that looks at `chest`?
	static func blocks(eye: Vector3, chest: Vector3, at: Vector3, radius: float, height: float, already: bool) -> bool:
		var body := Vector3(at.x, clampf(eye.y, at.y, at.y + height), at.z)
		if eye.distance_to(body) - radius < (BACK if already else CLOSE):
			return true
		var line := Vector2(chest.x - eye.x, chest.z - eye.z)
		var far := line.length()
		if far < 0.5:
			return false
		var rel := Vector2(at.x - eye.x, at.z - eye.z)
		var along := rel.dot(line) / far
		if along <= 0.0 or along > far - BEFORE or absf(rel.cross(line)) / far > radius + 0.25:
			return false
		var y := lerpf(eye.y, chest.y, along / far)
		return y > at.y - 0.1 and y < at.y + height + 0.2
