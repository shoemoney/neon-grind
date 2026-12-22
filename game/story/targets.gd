class_name MissionTargets
extends RefCounted
## Physics actors missions create: loot crates (npc layer) and the limo (vehicle layer).

class Crate extends StaticBody3D:
	signal smashed(crate: Crate)
	var hp := 1.0

	func _init() -> void:
		collision_layer = 4
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(1.2, 1.2, 1.2)
		cs.shape = b
		cs.position.y = 0.6
		add_child(cs)
		Markers.crate_mesh(self)

	func take_hit(damage: float, _impulse: Vector3, _source: String) -> void:
		if hp <= 0.0:
			return
		hp -= maxf(damage, 1.0)
		VFX.burst(global_position + Vector3.UP * 0.6, "explosion")
		collision_layer = 0
		visible = false
		smashed.emit(self)

class Limo extends AnimatableBody3D:
	var speed := 9.0
	var forward := Vector3.FORWARD
	var bumper: Marker3D
	var lane: Rail
	var dist := 0.0

	func _init(path: Rail) -> void:
		lane = path
		collision_layer = 2
		collision_mask = 0
		sync_to_physics = false
		add_to_group("vehicles")
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(2.1, 1.3, 7.0)
		cs.shape = b
		cs.position.y = 0.85
		add_child(cs)
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b.size
		body.mesh = bm
		body.position.y = 0.85
		body.material_override = Look.mat("metal_dark")
		add_child(body)
		for x: float in [-1.07, 1.07]:
			var strip := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(0.06, 0.08, 6.8)
			strip.mesh = sm
			strip.position = Vector3(x, 0.6, 0)
			strip.material_override = Markers.holo(Color("#C89A2C"), 1.2)
			add_child(strip)
		bumper = Marker3D.new()
		bumper.position = Vector3(0, 0.8, 3.6)
		add_child(bumper)

	func _ready() -> void:
		advance(0.0)
		reset_physics_interpolation()

	func _physics_process(delta: float) -> void:
		advance(delta)

	func advance(delta: float) -> void:
		dist = lane.wrap_dist(dist + speed * delta)
		var t := lane.tangent(dist)
		t.y = 0.0
		if t.length_squared() > 0.001:
			forward = t.normalized()
		global_transform = Transform3D(Basis.looking_at(forward), lane.sample(dist))

	func take_hit(_damage: float = 0.0, _impulse: Vector3 = Vector3.ZERO, _source: String = "") -> void:
		pass
