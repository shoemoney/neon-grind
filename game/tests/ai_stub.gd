extends RefCounted
## Stand-ins for the skater and city so the AI module runs alone.


class StubTricks extends Node:
	var log_: Array = []
	func add(trick_name: String, points: int) -> void:
		log_.append([trick_name, points])


class StubPlayer extends Node3D:
	signal attacked
	signal blasted
	var velocity := Vector3.ZERO
	var state := 0
	var air_time := 0.0
	var attacking_t := 0.0
	var heading := Vector3.FORWARD
	var launched := 0
	var hits := 0

	func _init() -> void:
		var t := StubTricks.new()
		t.name = "Tricks"
		add_child(t)

	func launch(_v: Vector3) -> void:
		launched += 1

	func force_bail(_r: String) -> void:
		pass

	func on_hit(_a: float, _f: Vector3) -> void:
		hits += 1


class StubCity extends Node3D:
	var lanes: Array[Rail] = []
	var walks: Array[Rail] = []
	var marks: Dictionary = {}
	var rails: Array[Rail] = []

	func add_rail(r: Rail) -> void:
		rails.append(r)

	func _init() -> void:
		# two right-hand loops round the centre block, and a sidewalk loop inside them
		lanes.append(_loop(56.5, false))
		lanes.append(_loop(63.5, true))
		walks.append(_loop(50.0, false))
		marks = {"boss_arena": Vector3(0, 0, 0)}
		var floor_body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(400, 1, 400)
		shape.shape = box
		shape.position.y = -0.5
		floor_body.add_child(shape)
		add_child(floor_body)

	func _loop(half: float, reverse: bool) -> Rail:
		var pts := PackedVector3Array()
		var r := 8.0
		for c: Array in [[1, 1, 0.0], [-1, 1, 90.0], [-1, -1, 180.0], [1, -1, 270.0]]:
			for i in 7:
				var a := deg_to_rad(float(c[2]) + i * 15.0)
				pts.append(Vector3(c[0] * (half - r) + cos(a) * r, 0, c[1] * (half - r) + sin(a) * r))
		if reverse:
			pts.reverse()
		return Rail.new(pts, "rail", true)

	func find_rail(_pos: Vector3, _vel: Vector3, _radius: float) -> Dictionary:
		return {}

	func ground_height(_x: float, _z: float) -> float:
		return 0.0
