class_name Actor
extends CharacterBody3D
## Base for every NPC. Crowd calls think() on a budget; movement runs every physics frame.

const U := preload("ai_util.gd")
const GRAVITY := 22.0

var kind := "thug"
var tag := ""
var hp := 40.0
var max_hp := 40.0
var alive := true
var hostile := false
var crowd: Node3D
var vis: Node3D
var height := 1.8
var radius := 0.35
var think_accum := 0.0
var knock := Vector3.ZERO
var dead_t := 0.0
var _self_ragdoll := false
var far := false ## beyond LOD range or behind the camera: no skeleton work


func _init() -> void:
	collision_layer = 4
	collision_mask = 1
	floor_snap_length = 0.3


func _ready() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius
	cap.height = height
	col.shape = cap
	col.position.y = height * 0.5
	add_child(col)
	vis = make_visual()
	add_child(vis)


## Skip skeleton updates past 45 m or behind the camera; thin them out past 18 m.
func lod() -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else U.player_pos()
	var to := global_position - eye
	var d := to.length()
	var behind := cam != null and d > 10.0 and to.dot(-cam.global_basis.z) < 0.0
	var off := d > 45.0 or behind
	if off != far:
		far = off
		vis.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT
	vis.visible = d < 80.0
	vis.set("update_rate", 1 if d < 18.0 else 3)


func make_visual() -> Node3D:
	return U.humanoid(kind)


func aim_point() -> Vector3:
	return global_position + Vector3.UP * height * 0.6


func anim(action: String) -> void:
	if vis and vis.has_method("play_action"):
		vis.call("play_action", action)


## Stand up again after a fall.
func recover() -> void:
	if vis and vis.has_method("revive"):
		vis.call("revive")


func pose_move(speed: float, delta: float) -> void:
	if vis and vis.has_method("locomotion"):
		vis.call("locomotion", speed, delta)


func face(dir: Vector3, delta: float, rate: float = 10.0) -> void:
	dir.y = 0.0
	if dir.length_squared() < 0.0004:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-rate * delta))


func think(_dt: float) -> void:
	pass


func step(_delta: float) -> void:
	pass


func take_hit(damage: float, impulse: Vector3, source: String) -> void:
	if not alive:
		return
	hp -= damage
	U.sfx_at("coin_hit" if source == "coin" else "hit", global_position)
	U.burst(aim_point(), "hit" if source == "bash" else "ricochet")
	if hp <= 0.0:
		die(impulse, source)
	else:
		knock += impulse * 0.35
		anim("hit")


func die(impulse: Vector3, source: String) -> void:
	alive = false
	hp = 0.0
	collision_layer = 0
	dead_t = 0.0
	var fling := impulse
	fling.y = maxf(fling.y, 4.0 + fling.length() * 0.18)
	knock = fling
	if vis.has_method("ragdoll_launch"):
		_self_ragdoll = true
		# the ragdoll moves itself every rendered frame
		vis.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		vis.set("update_rate", 1)
		vis.process_mode = Node.PROCESS_MODE_INHERIT
		vis.visible = true
		vis.call("ragdoll_launch", fling)
	_on_death(source)
	if crowd:
		crowd.call("notify_down", self, source)


func _on_death(_source: String) -> void:
	pass


func _physics_process(delta: float) -> void:
	if alive:
		step(delta)
	else:
		_fly(delta)


## Knock-back flight, a short rest, then fade out.
func _fly(delta: float) -> void:
	dead_t += delta
	if not _self_ragdoll:
		knock.y -= GRAVITY * delta
		velocity = knock
		move_and_slide()
		if is_on_floor():
			knock.x = move_toward(knock.x, 0.0, 30.0 * delta)
			knock.z = move_toward(knock.z, 0.0, 30.0 * delta)
			knock.y = 0.0
		vis.rotation.x = minf(PI * 0.5, vis.rotation.x + 8.0 * delta)
		vis.position.y = 0.3 * vis.rotation.x / (PI * 0.5)
	if dead_t > 2.2:
		var t := clampf(dead_t - 2.2, 0.0, 1.0)
		for g: Node in vis.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).transparency = t
	if dead_t > 3.2:
		queue_free()
