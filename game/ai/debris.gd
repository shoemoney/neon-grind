extends Node3D
## A weapon or hover-board knocked loose: flies, spins, clangs off the ground, fades out.

const U := preload("ai_util.gd")

var velocity := Vector3.ZERO
var spin := Vector3.ZERO
var floor_y := 0.0
var t := 0.0
var bounces := 0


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
	part.transform = Transform3D(at.basis, Vector3.ZERO)
	part.visible = true
	d.set("velocity", vel + Vector3(randf_range(-2, 2), randf_range(3, 6), randf_range(-2, 2)))
	d.set("spin", Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12)))
	d.set("floor_y", U.ground_y(d, at.origin) + 0.1)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _process(delta: float) -> void:
	t += delta
	velocity.y -= 18.0 * delta
	global_position += velocity * delta
	rotation += spin * delta
	if global_position.y < floor_y:
		global_position.y = floor_y
		if velocity.y < -2.0 and bounces < 3:
			bounces += 1
			U.sfx_at("board_clang", global_position, -8.0, 1.3)
			velocity = Vector3(velocity.x * 0.6, -velocity.y * 0.4, velocity.z * 0.6)
			spin *= 0.6
		else:
			velocity = Vector3.ZERO
			spin = Vector3.ZERO
	if t > 3.0:
		queue_free()
