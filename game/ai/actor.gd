class_name Actor
extends CharacterBody3D
## Base for every NPC. Crowd calls think() on a budget; movement runs every physics frame.

const U := preload("ai_util.gd")
const Fx := preload("fx.gd")
const GRAVITY := 22.0

var kind := "thug"
var tag := ""
var hp := 40.0
var max_hp := 40.0
var alive := true
var hostile := false
var crowd: Node3D
var vis: Node3D
var model := "" ## which body to wear; defaults to the kind
var height := 1.8
var radius := 0.35
var think_accum := 0.0
var knock := Vector3.ZERO
var dead_t := 0.0
var _lean := Vector2.ZERO
var _down_pose := "fall"
var _freeze := 0.0
var _landed := false
var _squashed := false
var _size := 1.0
var _slammed := false
var _fade := 0.0
var _meshes: Array = []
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
	return U.humanoid(model if model != "" else kind)


func aim_point() -> Vector3:
	return global_position + Vector3.UP * height * 0.6


func anim(action: String) -> void:
	if vis and vis.has_method("play_action"):
		vis.call("play_action", action)


## Ask for a motion-capture clip by id, with the procedural action for a Humanoid that cannot play
## one by id (it maps actions to clips itself). True when the clip id was used.
func act(clip: String, fallback: String) -> bool:
	if vis and vis.has_method("play_clip") and ResourceLoader.exists("res://player/mocap.gd") and load("res://player/mocap.gd").call("has", clip):
		vis.call("play_clip", clip)
		return true
	if fallback != "":
		anim(fallback)
	return false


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
	U.sfx_at("coin_hit" if source == "coin" else ("punch_heavy" if damage >= 40.0 else "punch_light"), global_position)
	var at := aim_point() - impulse.normalized() * radius
	Fx.impact(at, impulse, hit_color(), 1.0 if source == "bash" or source == "pin" else 0.55)
	Fx.number(aim_point() + Vector3.UP * 0.7, str(roundi(minf(damage, hp + damage))), Color.WHITE if source != "coin" else U.GOLD, 0.8)
	if hp <= 0.0:
		die(impulse, source)
	else:
		knock += impulse * (0.8 if source == "bash" else 0.45)
		# lean in the direction the blow pushes, in the body's own frame
		var local := global_basis.inverse() * impulse.normalized()
		_lean = Vector2(local.z, -local.x) * 0.35
		anim(reaction(impulse))
		_squash()


## The body gives for a few frames: weight you see before the flinch has even started.
func _squash() -> void:
	var full := vis.scale
	if full.y < 0.5 or _squashed:
		return
	_squashed = true
	vis.scale = Vector3(full.x * 1.12, full.y * 0.86, full.z * 1.12)
	var t := vis.create_tween()
	t.tween_property(vis, "scale", full, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void: _squashed = false)


## Which flinch fits the blow: struck from the left, the right, behind or in front.
func reaction(impulse: Vector3) -> String:
	var local := global_basis.inverse() * impulse.normalized()
	if absf(local.x) > absf(local.z):
		return "hit_l" if local.x > 0.0 else "hit_r"
	if local.z < 0.0:
		return "hit_back"
	return "hit" if randf() < 0.6 else "stagger"


func hit_color() -> Color:
	var c: Variant = get("color")
	return c if c is Color else U.AMBER


## Knocked out: a beat of reeling, then the captured fall along the blow's arc. The clip does all the
## turning; the body only pitches a little with its flight, slams into walls and bowls mates over.
func die(impulse: Vector3, source: String) -> void:
	alive = false
	hp = 0.0
	collision_layer = 0
	collision_mask = 7 # a flying body also hits cars, crates and bystanders
	dead_t = 0.0
	var fling := impulse
	fling.y = maxf(fling.y, 4.0 + fling.length() * 0.14)
	knock = fling
	# reel on the spot for a few frames, then launch along the blow
	_freeze = 0.07
	_size = vis.scale.z if not _squashed else (vis.scale.x + vis.scale.y) * 0.505
	var flinch := reaction(impulse)
	_down_pose = "fall"
	if vis.has_method("play_action"):
		vis.set("update_rate", 1)
		vis.process_mode = Node.PROCESS_MODE_INHERIT
		vis.visible = true
		anim(flinch)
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


func _fly(delta: float) -> void:
	if _freeze > 0.0:
		_freeze -= delta
		if _freeze <= 0.0:
			_topple()
			U.burst(global_position, "land")
		return
	dead_t += delta
	if not _landed:
		knock.y -= GRAVITY * delta
		velocity = knock
		move_and_slide()
		if is_on_wall():
			var n := get_wall_normal()
			var into := maxf(0.0, -Vector3(knock.x, 0, knock.z).dot(n))
			var force := into if not _slammed else 0.0
			# flattened against it, then he slides down: walls stop bodies, they are not trampolines
			knock = knock.slide(n) * 0.4 + n * minf(into * 0.12, 1.5)
			knock.y = minf(knock.y, 1.0)
			# the second hit: they slam into the wall or container
			if force > 4.0:
				_slammed = true
				var hit := get_last_slide_collision()
				var what: Object = hit.get_collider() if hit else null
				if what and what.has_method("take_hit"):
					what.call("take_hit", 0.0 if what.has_method("explode") else 30.0, -n * force, "body")
				var at := global_position + Vector3.UP * 1.1 - n * 0.3
				Fx.impact(at, n, hit_color(), clampf(force / 12.0, 0.5, 1.1))
				# the yard's walls are shipping containers
				var steel: bool = G.city != null and G.city.has_method("district_at") and G.city.call("district_at", global_position) == "Razorback Yard"
				U.sfx_at("body_container" if steel else "body_wall", global_position, 2.0)
				Juice.shake(0.2)
				_wall_slam(force)
		if crowd and Vector2(knock.x, knock.z).length() > 4.0:
			crowd.call("bowl", self, knock)
		if is_on_floor() and dead_t > 0.1:
			if knock.y < -7.0:
				knock = Vector3(knock.x * 0.6, -knock.y * 0.3, knock.z * 0.6)
				Fx.pop(global_position + Vector3.UP * 0.2, U.MAGENTA)
				U.sfx_at("land", global_position)
			else:
				_landed = true
	else:
		knock = knock.move_toward(Vector3.ZERO, 22.0 * delta)
		knock.y = 0.0
		velocity = knock + Vector3.DOWN
		move_and_slide()
	# pitch gently with the flight, about the hips, and lie flat once down
	var want := 0.0 if _landed else clampf(knock.y * 0.03, -0.3, 0.3)
	_pitch = lerpf(_pitch, want, 1.0 - exp(-9.0 * delta))
	var along := Vector3(knock.x, 0, knock.z)
	if along.length_squared() > 1.0:
		_pitch_axis = (global_basis.inverse() * Vector3.UP.cross(along.normalized())).normalized()
	var c := Vector3(0, 0.9, 0)
	var turn := Basis(_pitch_axis, -_pitch)
	vis.basis = turn.scaled_local(Vector3.ONE * _size)
	vis.position = c - turn * c
	if dead_t > 2.2:
		_set_fade(clampf(dead_t - 2.2, 0.0, 1.0))
	if dead_t > 3.2:
		queue_free()


var _pitch := 0.0
var _pitch_axis := Vector3.RIGHT


## Start the captured fall that matches the blow, paced so the body meets the ground when the arc does.
func _topple() -> void:
	if "_fell" in vis:
		var local := global_basis.inverse() * Vector3(knock.x, 0, knock.z)
		vis.set("_fell", "side" if absf(local.x) > absf(local.z) else ("front" if local.z < 0.0 else "back"))
	anim(_down_pose)
	var clip: Variant = vis.get("_clip")
	if clip is Dictionary and (clip as Dictionary).has("ground"):
		var air := 2.0 * maxf(knock.y, 1.0) / GRAVITY
		var left := float((clip as Dictionary).ground) - float(vis.get("_clip_t"))
		vis.set("_rate", clampf(left / maxf(air, 0.15), 0.7, 2.4))


## A body met a wall or a car at speed.
func _wall_slam(_force: float) -> void:
	pass


func _set_fade(t: float) -> void:
	if absf(t - _fade) < 0.04:
		return
	_fade = t
	if _meshes.is_empty():
		_meshes = find_children("*", "GeometryInstance3D", true, false)
	# untyped: shields and boards get freed under us, and a typed loop var chokes on that
	for g: Variant in _meshes:
		if is_instance_valid(g):
			(g as GeometryInstance3D).transparency = t


## Sideways velocity that takes this body out of the cone between the camera and the skater.
func camera_steer() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_instance_valid(G.player):
		return Vector3.ZERO
	var a := cam.global_position
	var ab := U.player_pos() - a
	ab.y = 0.0
	var len2 := ab.length_squared()
	if len2 < 0.5:
		return Vector3.ZERO
	var rel := global_position - a
	rel.y = 0.0
	var t := rel.dot(ab) / len2
	if t > 0.9 or t < -0.4:
		return Vector3.ZERO
	var off := rel - ab * clampf(t, 0.0, 1.0)
	# wider near the lens: that is where a body covers the most screen
	var lim := radius + 0.7 + (1.0 - clampf(t, 0.0, 1.0)) * 1.1
	var d := off.length()
	if d >= lim:
		return Vector3.ZERO
	var side := off / d if d > 0.05 else Vector3(-ab.z, 0, ab.x).normalized()
	return side * (lim - d) * 7.0


## Fade anything crowding the lens or standing between it and the skater.
func _process(_delta: float) -> void:
	if not alive and dead_t > 2.2:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var rel := at - global_position
	if rel.length_squared() > 144.0:
		if _fade > 0.0:
			_set_fade(0.0)
		return
	var near := Vector3(rel.x, rel.y - clampf(rel.y, 0.0, height), rel.z).length() - radius
	var fade := clampf((1.6 - near) / 0.6, 0.0, 1.0)
	if alive and kind != "boss" and is_instance_valid(G.player) and near < at.distance_to(U.player_pos()) - 1.2 and camera_steer() != Vector3.ZERO:
		fade = maxf(fade, 0.7)
	_set_fade(fade)
