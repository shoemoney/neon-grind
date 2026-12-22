extends RefCounted
## Code-built test park: floor, radius 3 quarterpipe with deck, rail, bank ramp, wall, stairs.

const RailScript := preload("res://core/rail.gd")

const QP_X := -30.0
const QP_Z := -20.0 ## foot of the transition; the lip is QP_R further toward -Z
const QP_R := 3.0
const WALL_X := 44.0


class StubCity extends Node3D:
	var rails: Array = []

	func find_rail(pos: Vector3, _vel: Vector3, radius: float) -> Dictionary:
		var best: Dictionary = {}
		for r: Variant in rails:
			var c: Dictionary = r.closest(pos)
			if float(c.gap) <= radius and (best.is_empty() or float(c.gap) < float(best.gap)):
				best = {"rail": r, "dist": c.dist, "point": c.point, "gap": c.gap}
		return best


static func build() -> StubCity:
	var city := StubCity.new()
	_box(city, Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	_quarterpipe(city)
	_box(city, Vector3(QP_X, QP_R * 0.5, QP_Z - QP_R - 2.0), Vector3(8, QP_R, 4))
	city.rails.append(RailScript.new(PackedVector3Array([Vector3(0, 0.5, -8), Vector3(0, 0.5, -26)]), "rail"))
	# A parallel rail for switches, and the quarterpipe coping for lip tricks.
	city.rails.append(RailScript.new(PackedVector3Array([Vector3(2.6, 0.5, -8), Vector3(2.6, 0.5, -40)]), "rail"))
	city.rails.append(RailScript.new(PackedVector3Array([Vector3(QP_X - 4, QP_R + 0.03, QP_Z - QP_R), Vector3(QP_X + 4, QP_R + 0.03, QP_Z - QP_R)]), "ledge"))
	# Bank ramp (about 20 degrees) at x = 20.
	_mesh(city, PackedVector3Array([
		Vector3(17, 0, -10), Vector3(17, 1.5, -14), Vector3(23, 1.5, -14),
		Vector3(17, 0, -10), Vector3(23, 1.5, -14), Vector3(23, 0, -10)]))
	_box(city, Vector3(20, 0.75, -16), Vector3(6, 1.5, 4))
	_box(city, Vector3(WALL_X + 0.5, 2.0, -20), Vector3(1, 4, 80))
	for i in 6:
		_box(city, Vector3(-60, 0.09 * (6 - i), -10.0 - 0.4 * i), Vector3(6, 0.18 * (6 - i), 0.4))
	return city


static func _quarterpipe(parent: Node3D) -> void:
	var tris := PackedVector3Array()
	var steps := 24
	for i in steps:
		var a := PI * 0.5 * i / steps
		var b := PI * 0.5 * (i + 1) / steps
		var pa := Vector3(0, QP_R - QP_R * cos(a), QP_Z - QP_R * sin(a))
		var pb := Vector3(0, QP_R - QP_R * cos(b), QP_Z - QP_R * sin(b))
		var l := Vector3(QP_X - 4.0, 0, 0)
		var r := Vector3(QP_X + 4.0, 0, 0)
		tris.append_array(PackedVector3Array([pa + l, pb + l, pb + r, pa + l, pb + r, pa + r]))
	_mesh(parent, tris)


static func _box(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(parent, shape, at)


static func _mesh(parent: Node3D, tris: PackedVector3Array) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(tris)
	_body(parent, shape, Vector3.ZERO)


static func _body(parent: Node3D, shape: Shape3D, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.position = at
	parent.add_child(body)
