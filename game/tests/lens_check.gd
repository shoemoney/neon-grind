extends RefCounted
## What the picture must hold while he is in the air, shared by the two camera tests: his head and all of the
## board as drawn, half a metre of something to land on, and room around him.

const FILLS := 0.72 ## share of the picture's height, sole to crown


static func air(cam: Camera3D, space: PhysicsDirectSpaceState3D, visual: Node3D, pos: Vector3) -> PackedStringArray:
	var out: PackedStringArray = []
	var size := cam.get_viewport().get_visible_rect().size
	var frame := Rect2(Vector2.ZERO, size)
	var body: Node3D = visual.get("hero")
	var board: Node3D = visual.get("board")
	var head: Vector3 = body.global_transform * (body.call("bone_position", "head") as Vector3)
	var up := cam.global_basis.y
	var top := INF
	var low := -INF
	for p: Vector3 in [head + up * 0.1, head - up * 0.1]:
		if cam.is_position_behind(p) or not frame.has_point(cam.unproject_position(p)):
			if not out.has("head cut"):
				out.append("head cut")
		top = minf(top, cam.unproject_position(p).y)
		low = maxf(low, cam.unproject_position(p).y)
	for x: float in [-0.1, 0.1]:
		for z: float in [-0.4, 0.4]:
			var p := board.global_transform * Vector3(x, 0.09, z)
			if (cam.is_position_behind(p) or not frame.has_point(cam.unproject_position(p))) and not out.has("board cut"):
				out.append("board cut")
			top = minf(top, cam.unproject_position(p).y)
			low = maxf(low, cam.unproject_position(p).y)
	if low - top > size.y * FILLS:
		out.append("fills the picture")
	# ground or ramp: anything solid no higher than his wheels, as wide or as deep as half a metre
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	var from := Vector3.INF
	for i in 160:
		var at := Vector2((i % 16 + 0.5) / 16.0, 1.0 - (i / 16 + 0.5) / 20.0) * size # the lower half, from the bottom
		ray.from = cam.global_position
		ray.to = ray.from + cam.project_ray_normal(at) * 60.0
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or (hit.position as Vector3).y > pos.y + 0.05:
			continue
		if from == Vector3.INF:
			from = hit.position
		elif from.distance_to(hit.position) >= 0.5:
			return out
	out.append("no ground")
	return out


## Does the flying throne stand between the lens and him? Two of head, waist and feet behind its box count.
static func behind_throne(cam: Camera3D, throne: Node3D, pos: Vector3) -> bool:
	if not is_instance_valid(throne) or not throne.is_visible_in_tree():
		return false
	var into := throne.global_transform.affine_inverse()
	if not throne.has_meta("lens_box"):
		var whole := AABB()
		for m: MeshInstance3D in throne.find_children("*", "MeshInstance3D", true, false):
			var box := into * m.global_transform * m.get_aabb()
			whole = box if whole.size == Vector3.ZERO else whole.merge(box)
		throne.set_meta("lens_box", whole.grow(-0.15))
	var hidden := 0
	for h: float in [0.2, 0.9, 1.6]:
		if (throne.get_meta("lens_box") as AABB).intersects_segment(into * cam.global_position, into * (pos + Vector3.UP * h)):
			hidden += 1
	return hidden >= 2
