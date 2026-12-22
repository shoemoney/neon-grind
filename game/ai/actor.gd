class_name Actor
extends CharacterBody3D
## Base for every NPC. Crowd calls think() on a budget; movement runs every physics frame.

const U := preload("ai_util.gd")
const Fx := preload("fx.gd")
const Recoil := preload("recoil.gd")
const GRAVITY := 22.0
const LIE := 0.75 ## seconds a beaten man stays on the floor before he clears away
const GONE := 0.45 ## and how long that takes
const OURS := Color("7fd4ff") ## a blow of the skater's
const UNSEEN := 0.93 ## faded this far he is not drawn at all: a ghost at the lens hides as much as a man
const ELBOW := 1.4 ## bodies come to rest at least this far apart

static var _fallen: Array[Actor] = []
static var _last_falls: PackedStringArray = [] ## the two used last: nobody goes down like the man before him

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
var _melt := 0.0 ## the fade he is on his way to, before _set_fade() takes it in steps
var _meshes: Array = []
var lie := LIE
var _fold := 0.3 ## seconds from his feet to the loose pose of the flight
var _lain := 0.0 ## seconds on the floor
var _fall := "" ## the captured fall he was given: fall_back, fall_front, fall_side, "_m" = mirrored
var _fall_yaw := INF ## the way he has to face for that fall to run along the blow
var _blow := ""
var brushed: Dictionary = {} ## who this body has already flown into
var pins := 0 ## and how many of them went down with him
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
	vis.visible = d < 80.0 and _fade < UNSEEN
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
	give(impulse, source, damage)
	U.sfx_at("coin_hit" if source == "coin" else ("punch_heavy" if damage >= 40.0 else "punch_light"), global_position)
	var at := aim_point() - impulse.normalized() * radius
	# one burst, for the man the board itself met, in the skater's own blue; the rest shed chips
	if source == "bash":
		Fx.impact(at, impulse, OURS, 1.0 if damage >= 40.0 else 0.75)
	elif source == "coin":
		Fx.impact(at, impulse, U.GOLD, 0.45)
	else:
		Fx.debris(at, impulse, hit_color())
	if hp > 0.0: # the last blow says KO, not a figure as well
		Fx.number(global_position + Vector3.UP * (height + 0.35), damage, Color.WHITE if source != "coin" else U.GOLD, 0.75, get_instance_id())
	if hp <= 0.0:
		die(impulse, source)
	else:
		knock += impulse * (0.8 if source == "bash" else 0.45)
		# lean in the direction the blow pushes, in the body's own frame
		var local := global_basis.inverse() * impulse.normalized()
		_lean = Vector2(local.z, -local.x) * 0.35
		anim(reaction(impulse))
		_squash()


## His body gives way along the blow in the very frame it lands (recoil.gd). A mate falling on him folds nobody.
func give(impulse: Vector3, source: String, damage: float) -> void:
	if far or vis == null:
		return
	var r: SkeletonModifier3D = Recoil.on(vis)
	if r == null:
		return
	var strength := clampf(0.55 + damage / 110.0, 0.6, 1.15)
	if source == "coin" or source == "pin":
		strength *= 0.7
	r.call("strike", impulse, strength, source == "bash" and (hp <= 0.0 or damage >= 40.0))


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
	knock = _launch_for(impulse, source)
	if kind == "boss":
		lie = 2.0
		# he goes in slow motion: a second of it would show him standing on air
		_freeze = 0.015
		_fold = 0.09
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


## Four ways to go down, by what hit him: swept off his feet by a flying mate, folded over a coin, driven
## into the floor from above, or thrown by a swing. Each reels, flies and lands in its own time.
func _launch_for(impulse: Vector3, source: String) -> Vector3:
	var fling := impulse
	if source == "pin":
		_blow = "swept"
		_freeze = 0.03
		fling.y = 3.0
	elif source == "coin":
		_blow = "folded"
		_freeze = 0.08
		fling = Vector3(fling.x * 0.5, 2.4, fling.z * 0.5)
	elif source == "bash" and impulse.y < 1.6:
		_blow = "driven"
		_freeze = 0.035
		fling = Vector3(fling.x * 0.85, 1.6, fling.z * 0.85)
	else:
		_blow = "thrown"
		_freeze = 0.04
		fling.y = maxf(fling.y, 4.0 + fling.length() * 0.14)
	return fling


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
		if _fallen.size() > 16 or not _fallen.has(self):
			_fallen = _fallen.filter(func(a: Variant) -> bool: return is_instance_valid(a) and not (a as Actor).alive)
			_fallen.append(self)
		if _freeze <= 0.0:
			_topple()
		return
	dead_t += delta
	if _fall_yaw != INF:
		rotation.y = lerp_angle(rotation.y, _fall_yaw, 1.0 - exp(-16.0 * delta))
	if _landed:
		_lain += delta
	if _lain < 0.3:
		_make_room(delta)
	if not _landed:
		knock.y -= GRAVITY * delta
		velocity = knock
		move_and_slide()
		_pace_fall()
		var met := get_last_slide_collision()
		# somebody on his feet is no wall: bowl() deals with him
		if met and met.get_collider() is Actor:
			add_collision_exception_with(met.get_collider())
		elif is_on_wall():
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
				# somebody still on his feet is no floor: slide off him
				var under := get_last_slide_collision()
				if under and under.get_collider() is Actor:
					add_collision_exception_with(under.get_collider())
				else:
					_landed = true
					vis.set("_rate", 1.0)
					# the floor gets its dust when he meets it, not when he leaves it
					U.sfx_at("land_hard", global_position, -5.0, 0.75)
					if not far:
						U.burst(global_position, "bail_dust")
	else:
		knock = knock.move_toward(Vector3.ZERO, 22.0 * delta)
		knock.y = 0.0
		# slid over an edge: he falls like anything else
		velocity = knock + Vector3.UP * (-1.0 if is_on_floor() else velocity.y - GRAVITY * delta)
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
	if _clearing():
		_set_fade(clampf((_lain - lie) / GONE, 0.0, 1.0) if dead_t < 4.0 else 1.0)
	if _lain > lie + GONE or dead_t > 4.0:
		_fallen.erase(self)
		queue_free()


func _clearing() -> bool:
	return not alive and (_lain > lie or dead_t > 4.0)


## Nobody lands on top of the last one: the later body is nudged aside while it is still moving.
func _make_room(delta: float) -> void:
	for a: Variant in _fallen:
		if not is_instance_valid(a) or a == self or (a as Actor).dead_t < dead_t:
			continue
		var off := global_position - (a as Actor).global_position
		off.y = 0.0
		var gap := off.length()
		if gap < ELBOW:
			var way := off / gap if gap > 0.05 else Vector3(cos(slot_seed()), 0, sin(slot_seed()))
			var step_ := way * minf((ELBOW - gap) * 9.0, 5.0) * delta
			if not test_move(global_transform, step_):
				global_position += step_


func slot_seed() -> float:
	return float(_fallen.find(self)) * 2.4


var _pitch := 0.0
var _pitch_axis := Vector3.RIGHT


## Start the captured fall that matches the blow, paced so the body meets the ground when the arc does.
func _topple() -> void:
	var along := Vector3(knock.x, 0, knock.z)
	if along.length_squared() > 0.25:
		_choose_fall(along.normalized())
	if "_fell" in vis and _fall != "":
		vis.set("_fell", _fall.trim_prefix("fall_").trim_suffix("_m"))
	anim(_down_pose)
	if _fall != "" and vis.has_method("_baked") and vis.get("_clip") is Dictionary and not (vis.get("_clip") as Dictionary).is_empty():
		var picked: Dictionary = vis.call("_baked", _fall)
		if not picked.is_empty():
			vis.set("_clip", picked)
			vis.set("_clip_t", picked.get("onset", 0.0))
	_pace_fall()


## Keep the captured fall in step with the real one. How long he has until the floor follows from where he is
## and how fast he moves, every step: a man thrown high, off a roof or knocked back up by a bounce folds and
## flails for as long as he is up there, and only lies down on something.
func _pace_fall() -> void:
	var clip: Variant = vis.get("_clip")
	if not (clip is Dictionary and (clip as Dictionary).has("ground")):
		return
	var due := float((clip as Dictionary).ground)
	var at := float(vis.get("_clip_t"))
	var drop := maxf(0.0, global_position.y - U.ground_y(self, global_position))
	var air := (knock.y + sqrt(maxf(0.0, knock.y * knock.y + 2.0 * GRAVITY * drop))) / GRAVITY
	var folded := due - 0.13 # off his feet and loose, not yet lying: the pose of the flight itself
	if at < folded and air > 0.13:
		vis.set("_rate", clampf((folded - at) / minf(air - 0.12, _fold), 0.0, 6.0))
	elif air > 0.13:
		vis.set("_rate", 0.0)
	elif at < due - 0.02:
		vis.set("_rate", clampf((due - at) / maxf(air, 0.04), 0.0, 3.5))
	elif drop > 0.25:
		vis.set("_rate", 0.0)


## He lies with his head pointing away from whoever hit him. Two of the captured falls end head-back (on
## his back, or spun round onto his chest), one ends over his left shoulder; each also exists mirrored. Pick
## one that suits the blow and turn him the few degrees that put it exactly on the blow's line.
func _choose_fall(along: Vector3) -> void:
	var local := global_basis.inverse() * along
	var fits: Array[String] = []
	if local.z > 0.5 and _blow != "swept":
		fits.assign(["fall_front", "fall_front_m"] if _blow == "driven" else ["fall_back", "fall_back_m", "fall_front", "fall_front_m"])
	elif absf(local.x) > 0.35:
		# struck from the side he goes over that shoulder
		fits.assign(["fall_side_m" if local.x > 0.0 else "fall_side"])
	else:
		# from behind (or off his feet) either shoulder will do
		fits.assign(["fall_side", "fall_side_m"])
	var fresh := fits.filter(func(f: String) -> bool: return not _last_falls.has(f))
	if fresh.is_empty():
		fresh = fits.filter(func(f: String) -> bool: return _last_falls.is_empty() or f != _last_falls[-1])
	_fall = (fits if fresh.is_empty() else fresh).pick_random()
	_last_falls.append(_fall)
	if _last_falls.size() > 2:
		_last_falls.remove_at(0)
	# where that fall lays his head, as a yaw from straight back
	var head := 0.0 if not _fall.begins_with("fall_side") else (PI * 0.5 if _fall.ends_with("_m") else -PI * 0.5)
	_fall_yaw = atan2(along.x, along.z) - head + randf_range(-0.2, 0.2)


## A body met a wall or a car at speed.
func _wall_slam(_force: float) -> void:
	pass


func _set_fade(t: float) -> void:
	# small steps are skipped, but never the last one: a body left three per cent see-through is drawn without
	# depth, and the line round it then shows as a solid coloured figure
	if absf(t - _fade) < 0.04 and not (t == 0.0 and _fade != 0.0):
		return
	_fade = t
	vis.visible = t < UNSEEN
	if _meshes.is_empty():
		_meshes = find_children("*", "GeometryInstance3D", true, false)
	# untyped: shields and boards get freed under us, and a typed loop var chokes on that
	for g: Variant in _meshes:
		if is_instance_valid(g):
			(g as GeometryInstance3D).transparency = t


## Sideways velocity that takes this body out of the cone between the camera and the skater, and in the
## boss fight out of the line between the skater and Voss as well.
func camera_steer() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not is_instance_valid(G.player):
		return Vector3.ZERO
	var out := _steer_off(cam.global_position, U.player_pos(), 1.6 if tag == "boss_wave" else 0.7, 1.3)
	if tag == "boss_wave" and crowd:
		var voss: Node3D = crowd.call("boss")
		if voss:
			out += _steer_off(cam.global_position, voss.global_position, 1.3, 0.0)
	return out.limit_length(9.0)


## Push away from the line a-b; `near` widens it at the end next to the lens, where a body covers most.
func _steer_off(a: Vector3, b: Vector3, room: float, near: float) -> Vector3:
	var ab := b - a
	ab.y = 0.0
	var len2 := ab.length_squared()
	if len2 < 0.5:
		return Vector3.ZERO
	var rel := global_position - a
	rel.y = 0.0
	var t := rel.dot(ab) / len2
	if t > 0.9 or t < (-0.4 if near > 0.0 else 0.15):
		return Vector3.ZERO
	var off := rel - ab * clampf(t, 0.0, 1.0)
	var lim := radius + room + (1.0 - clampf(t, 0.0, 1.0)) * near
	var d := off.length()
	if d >= lim:
		return Vector3.ZERO
	var side := off / d if d > 0.05 else Vector3(-ab.z, 0, ab.x).normalized()
	return side * (lim - d) * 7.0


## Fade anything crowding the lens or standing between it and the skater: quickly, and all the way.
func _process(delta: float) -> void:
	if _clearing():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var rel := at - global_position
	if rel.length_squared() > 144.0:
		_melt = 0.0
		if _fade > 0.0:
			_set_fade(0.0)
		return
	var near := Vector3(rel.x, rel.y - clampf(rel.y, 0.0, height), rel.z).length() - radius
	# begins to go at three metres and a bit from the lens, gone at two and a half: nobody looms over the picture
	var fade := clampf((3.4 - near) / 0.9, 0.0, 1.0)
	if kind == "boss":
		fade = clampf((1.6 - near) / 0.6, 0.0, 1.0)
	if alive and kind != "boss" and is_instance_valid(G.player) and near < at.distance_to(U.player_pos()) - 1.2 and camera_steer() != Vector3.ZERO:
		fade = maxf(fade, 1.0 if near < 4.5 else 0.7)
	elif alive and tag == "boss_wave" and crowd:
		var voss: Node3D = crowd.call("boss")
		if voss and _steer_off(at, voss.global_position, 0.6, 0.0) != Vector3.ZERO:
			fade = maxf(fade, 0.65)
	# by the real clock: he must be out of the way before the stop on impact shows the blow
	_melt = move_toward(_melt, fade, delta / clampf(Engine.time_scale, 0.02, 1.0) * 6.0)
	_set_fade(_melt)
