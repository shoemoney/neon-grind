extends Node3D
## A weapon or hover-board knocked loose: flies, spins, clangs off the ground, fades out.

const U := preload("ai_util.gd")

var velocity := Vector3.ZERO
var spin := Vector3.ZERO
var floor_y := 0.0
var t := 0.0
var bounces := 0
var half := Vector3(0.1, 0.1, 0.1) ## half its size, about `middle`
var middle := Vector3.ZERO


## Take `part` off its owner, keeping where it is, and throw it.
static func fling(part: Node3D, vel: Vector3) -> void:
	if part == null or not is_instance_valid(part) or not part.is_inside_tree():
		return
	var root := (Engine.get_main_loop() as SceneTree).root
	var at := part.global_transform
	var d: Node3D = (load("res://ai/debris.gd") as GDScript).new()
	root.add_child(d)
	d.global_position = at.origin
	part.get_parent().remove_child(part)
	d.add_child(part)
	part.top_level = false
	d.global_basis = at.basis.orthonormalized()
	part.transform = Transform3D(Basis.from_scale(at.basis.get_scale()), Vector3.ZERO)
	d.call("_measure", part)
	part.visible = true
	d.set("velocity", vel + Vector3(randf_range(-2, 2), randf_range(3, 6), randf_range(-2, 2)))
	d.set("spin", Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12)))
	d.set("floor_y", U.ground_y(d, at.origin) + 0.01)


## Its real size, so that a door-sized shield lies on the floor instead of standing half sunk in it.
func _measure(part: Node3D) -> void:
	var box := AABB()
	var first := true
	for n: Node in part.find_children("*", "MeshInstance3D", true, false) + ([part] if part is MeshInstance3D else []):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var b := (global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if not first:
		half = box.size * 0.5
		middle = box.get_center()


## How far its lowest corner hangs below its origin, as it is turned now.
func _reach() -> float:
	var b := global_basis.orthonormalized()
	return absf(b.x.y) * half.x + absf(b.y.y) * half.y + absf(b.z.y) * half.z - (b * middle).y


## Turn the thinnest side to the floor.
func _lie_flat(delta: float) -> void:
	var thin := 0 if half.x <= half.y and half.x <= half.z else (1 if half.y <= half.z else 2)
	var up := global_basis[thin].normalized()
	var side := 1.0 if up.y >= 0.0 else -1.0
	# a thing held by one face (a shield on its grip) comes down on that face, or it lies propped a hand above the floor
	if absf(middle[thin]) > half[thin] * 0.3:
		side = signf(middle[thin])
	var want := Vector3.UP * side
	var axis := up.cross(want)
	if axis.length() > 0.001:
		global_basis = (Basis(axis.normalized(), up.angle_to(want) * (1.0 - exp(-14.0 * delta))) * global_basis).orthonormalized()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(delta: float) -> void:
	t += delta
	velocity.y -= 18.0 * delta
	global_position += velocity * delta
	if spin.length() > 0.01:
		global_basis = (Basis(spin.normalized(), spin.length() * delta) * global_basis).orthonormalized()
	if bounces > 0 or spin == Vector3.ZERO: # from the first touch on it settles: thrown high it had no time left to
		_lie_flat(delta)
	var low := floor_y + _reach()
	if global_position.y < low:
		global_position.y = low
		if velocity.y < -2.0 and bounces < 3:
			bounces += 1
			U.sfx_at("board_clang", global_position, -8.0, 1.3)
			velocity = Vector3(velocity.x * 0.6, -velocity.y * 0.4, velocity.z * 0.6)
			spin *= 0.3
		else:
			velocity = Vector3.ZERO
			spin = Vector3.ZERO
	# a pipe tumbling past the lens would bar the whole picture
	var cam := get_viewport().get_camera_3d()
	visible = cam == null or cam.global_position.distance_to(global_position) > 2.0 + maxf(half.x, maxf(half.y, half.z))
	if t > 1.7:
		scale = Vector3.ONE * maxf(0.02, 1.0 - (t - 1.7) / 0.3)
	if t > 2.0:
		queue_free()
