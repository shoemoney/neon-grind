class_name Actor
extends CharacterBody3D
## Base for every NPC. Crowd calls think() on a budget; movement runs every physics frame.

const U := preload("ai_util.gd")
const Fx := preload("fx.gd")
const Recoil := preload("recoil.gd")
const Fold := preload("fold.gd")
const GRAVITY := 22.0
const LIE := 0.75 ## seconds a beaten man stays on the floor before he clears away
const GONE := 0.45 ## and how long that takes
const OURS := Color("7fd4ff") ## a blow of the skater's
const UNSEEN := 0.93 ## faded this far he is not drawn at all: a ghost at the lens hides as much as a man
const ELBOW := 1.4 ## bodies come to rest at least this far apart
const OFF_LINE := 0.87 ## radians a throw at speed keeps off the skater's line, at least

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
var _air_drag := 0.0 ## per second off the throw while he is in the air
var _fade := 0.0
var _melt := 0.0 ## the fade he is on his way to, before _set_fade() takes it in steps
var _meshes: Array = []
var lie := LIE
var _fold := 0.3 ## seconds from his feet to the loose pose of the flight
var _lain := 0.0 ## seconds on the floor
var _fall := "" ## the captured fall he was given: fall_back, fall_front, fall_side, "_m" = mirrored
var _fall_yaw := INF ## the way he has to face for that fall to run along the blow
var _blow := ""
var _brake := 48.0 ## how fast the floor stops him
var _whirl := 0.0 ## radians he still has to turn while he flies: somebody hit round the side goes round
var beside := false ## the blow was for the man next to him: he is swept along, without a flash of his own
var caught := 0.0 ## until then the blow that is coming at him decides where he stands
var _seen_until := 0.0 ## the blow and what it does to him are shown, however near the lens he is
static var _last_blow := ""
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
	unpair("hit") # no man is held in a paired move against the skater's blow
	hp -= damage
	caught = U.clock + 0.05 # the fist stays on him for as long as a beaten man's fall waits, then nothing holds him
	_seen_until = U.clock + 0.7
	give(impulse, source, damage)
	U.sfx_at("coin_hit" if source == "coin" else ("punch_heavy" if damage >= 40.0 else "punch_light"), global_position)
	var at := aim_point() - impulse.normalized() * radius
	# one burst, for the man the board itself met, in the skater's own blue; the rest shed chips
	if source == "bash":
		var fist: Variant = null
		var arm := get_tree().get_first_node_in_group("combat")
		if arm and not beside:
			fist = arm.call("contact", self)
		if fist is Vector3:
			# (not Voss, who barely gives, nor a rider, whose feet are on his board)
			var hit_: SkeletonModifier3D = Recoil.on(vis) if kind != "boss" and get("mounted") != true else null
			if hit_:
				var bone: String = {"jaw": "head", "belly": "hips", "knee": "shin.L"}.get(arm.get("hitting"), "chest")
				hit_.call("pin", fist, bone)
			Fx.impact(fist, impulse, OURS, clampf(0.45 + damage / 160.0, 0.55, 1.0))
		else:
			Fx.debris(at, impulse, OURS, 0.3)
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
		flinch(impulse, damage >= 40.0)
		_squash()
		var r: SkeletonModifier3D = Recoil.on(vis) if not far and get("mounted") != true and kind != "boss" else null
		if r:
			r.call("catch_feet")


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
	var how := ""
	var combat := get_tree().get_first_node_in_group("combat") if source == "bash" else null
	if combat:
		# by the way the board came: from above, straight through him, or round the side
		how = {"air": "chop", "heavy": "whip", "light": "hook"}.get(combat.get("strike"), "")
		if how == "whip" and combat.get("hitting") in ["belly", "knee"]:
			how = "" # low: he doubles up over it
	r.call("strike", impulse, strength, source == "bash" and how != "hook" and (hp <= 0.0 or damage >= 40.0), how, _side_of(impulse))


## Where on him a blow of that kind lands, on the side it comes from: the jaw, the ribs he folds over, the shoulder a blow
## from above drives down. Follows him from frame to frame.
func mark(how: String, from: Vector3) -> Vector3:
	var at := Vector3.INF
	if kind == "boss":
		at = U.skin(vis, "chest" if how == "air" else "hips", 0.0, 0.17, from)
	elif how == "air":
		at = U.skin(vis, "chest", 0.26, 0.1, from)
	elif how == "jaw":
		at = U.skin(vis, "head", 0.02, 0.1, from)
	elif how == "heavy":
		at = U.skin(vis, "chest", 0.02, 0.16, from)
	elif how == "belly":
		at = U.skin(vis, "hips", 0.05, 0.15, from)
	elif how == "knee":
		at = U.skin(vis, "shin.L", 0.0, 0.07, from)
	else:
		at = U.skin(vis, "chest", 0.14, 0.16, from)
	return at if at.is_finite() else aim_point()


## Which way round a blow turns him: 1 to his left, seen from above against the clock.
func _side_of(impulse: Vector3) -> float:
	var combat := get_tree().get_first_node_in_group("combat")
	var local := global_basis.inverse() * impulse
	if absf(local.x) > absf(local.z) * 0.5:
		return signf(local.x)
	return 1.0 if combat and int(combat.get("_chain_n")) % 2 == 0 else -1.0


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


## Feet and trunk of somebody who really was hit from there (Moves), or our own flinch.
func flinch(impulse: Vector3, low: bool) -> void:
	if kind == "boss" or not Moves.struck(vis, Vector3(impulse.x, 0, impulse.z), low):
		anim(reaction(impulse))


func hit_color() -> Color:
	var c: Variant = get("color")
	return c if c is Color else U.AMBER


## Knocked out: a beat of reeling, then the captured fall along the blow's arc. The clip does all the
## turning; the body only pitches a little with its flight, slams into walls and bowls mates over.
## Out of whatever two-man move he is in, now.
func unpair(why: String) -> void:
	var duet := Duet.of(self)
	if duet:
		duet.cancel(why)


func die(impulse: Vector3, source: String) -> void:
	unpair("dead")
	alive = false
	hp = 0.0
	collision_layer = 0
	collision_mask = 7 # a flying body also hits cars, crates and bystanders
	if G.player is PhysicsBody3D: # but not the man who threw him, rolling on behind
		add_collision_exception_with(G.player)
	dead_t = 0.0
	_on_fist = source == "bash" and not beside
	knock = _launch_for(impulse, source)
	if kind == "boss":
		lie = 2.0
		# he goes in slow motion: a second of it would show him standing on air
		_freeze = 0.015
		_fold = 0.09
	_size = vis.scale.z if not _squashed else (vis.scale.x + vis.scale.y) * 0.505
	_down_pose = "fall"
	if vis.has_method("play_action"):
		vis.set("update_rate", 1)
		vis.process_mode = Node.PROCESS_MODE_INHERIT
		vis.visible = true
		flinch(impulse, false)
	if kind != "boss" and not far:
		var fist := get_tree().get_first_node_in_group("combat")
		var where: Variant = fist.get("hitting") if fist and _on_fist else ""
		Fold.on(vis, self, Vector3(knock.x, 0, knock.z), where == "jaw" and _blow != "folded", smoothstep(0.35, 0.5, radius))
		if source == "bash" and not beside:
			_launch_body(_between(impulse, knock), true)
	_on_death(source)
	if crowd:
		crowd.call("notify_down", self, source)


## A heavy blow, or one from the air's equal, takes a man of ordinary size off his feet, folded round it (recoil.gd).
## The pose goes between the way the board came and the way he is sent: his back to the one, his flight along the other.
static func _between(blow: Vector3, sent: Vector3) -> Vector3:
	return (blow * Vector3(1, 0, 1)).normalized() + (sent * Vector3(1, 0, 1)).normalized()


func _launch_body(push: Vector3, final := false) -> void:
	var combat := get_tree().get_first_node_in_group("combat")
	if combat == null or radius >= 0.5 or combat.get("strike") != "heavy":
		return
	var r: SkeletonModifier3D = Recoil.on(vis)
	if r:
		r.call("launch", push, global_position.y, final)


## Seconds until the floor stops him, and how high that floor is under him, for fold.gd. From far up (a ledge, a roof) he
## falls loose at his own height first.
func fall_left() -> float:
	if _landed or alive and is_on_floor() and U.clock >= caught and velocity.y <= 0.0:
		return 0.0
	var drop := maxf(0.0, global_position.y - U.ground_y(self, global_position))
	var v := _rising()
	return maxf(_freeze, caught - U.clock if alive else 0.0) + maxf(0.0, (v + sqrt(maxf(0.0, v * v + 2.0 * GRAVITY * drop))) / GRAVITY)


## Seconds of the captured fall still to play before it lies on the floor: felled where he stood he is down sooner than it.
func fall_late() -> float:
	var clip: Variant = vis.get("_clip")
	return maxf(0.0, float((clip as Dictionary).ground) - float(vis.get("_clip_t"))) if clip is Dictionary and (clip as Dictionary).has("ground") else 0.0


func _rising() -> float:
	return knock.y


func fall_floor() -> float:
	var under := U.ground_y(self, global_position)
	return maxf(under, global_position.y - 0.4)


## Four ways to go down, by what hit him: swept off his feet by a flying mate, folded over a coin, driven
## into the floor from above, or thrown by a swing. Each reels, flies and lands in its own time.
func _launch_for(impulse: Vector3, source: String) -> Vector3:
	var fling := impulse
	if source == "pin" or beside:
		_blow = "swept"
		_freeze = 0.03
		fling.y = 2.2
	elif source == "coin":
		_blow = "folded"
		_freeze = 0.08
		fling = Vector3(fling.x * 0.5, 2.4, fling.z * 0.5)
	elif source == "bash" and impulse.y < 1.6:
		_blow = "driven"
		_freeze = 0.035
		fling = Vector3(fling.x * 0.85, 1.6, fling.z * 0.85)
	else:
		# three ways to go, never the same one twice running: off his feet, round and round, or down where he stands
		var ways: Array[String] = ["thrown", "spun"]
		var v := U.player_vel()
		if Vector2(v.x, v.z).length() < 5.0 and Vector2(fling.x, fling.z).length() < 11.0 and kind != "boss" and not _mate_near(fling * Vector3(1, 0, 1)): # among mates he goes into them, not down at their feet # at speed he would lie under the wheels
			ways.append("dropped")
		ways.erase(_last_blow)
		_blow = ways.pick_random() if kind != "boss" else "thrown"
		_last_blow = _blow
		_freeze = 0.07 # head and shoulders first; then the rest of him leaves
		match _blow:
			"dropped":
				_freeze = 0.09
				_fold = 0.42
				fling = Vector3(fling.x * 0.32, 1.3, fling.z * 0.32)
			"spun":
				_whirl = _side_of(impulse) * randf_range(4.0, 5.6)
				fling = Vector3(fling.x * 0.85, 3.0, fling.z * 0.85)
			_:
				_whirl = randf_range(-0.9, 0.9)
				fling.y = 3.2 if kind != "boss" else maxf(fling.y, 4.0 + fling.length() * 0.14) # low and far: high up he would hang there on his back
	_brake = 22.0 if kind == "boss" else 48.0
	if kind != "boss":
		# a man is heavy: he is put down, not sent away. Thrown at a mate, though, he keeps enough to reach him
		var v := U.player_vel() * Vector3(1, 0, 1)
		# (no man is shot out of a gun, or the camera loses him)
		var flat := Vector3(fling.x, 0, fling.z).limit_length(maxf(9.5, v.length() * 0.85))
		if _mate_near(flat) or _drop_ahead(flat):
			_brake = 24.0 # the whole throw stays: there is somebody or a drop for him to reach
			_air_drag = 0.0
		else:
			# at speed he has to get out of the skater's way, or be rolled through: to the side of it, where the lens sees
			# him go, and no further along it than he must
			flat = _off_the_line(flat) if v.length() > 5.0 else flat * 0.55
			_brake = 40.0 if v.length() > 5.0 else 48.0
			_air_drag = 1.2
			if v.length() > 11.0: # flat out the board is on him again at once: the whole throw stays
				_brake = 24.0
				_air_drag = 0.0
		fling = Vector3(flat.x, minf(fling.y, 2.8), flat.z) # not up: both feet leaving the floor is what made him float
	if radius >= 0.5 and kind != "boss": # that much man is not thrown, he is felled
		fling = Vector3(fling.x * 0.9, minf(fling.y, 2.0), fling.z * 0.9)
	_fold *= randf_range(0.85, 1.2) # nobody goes down in step with the next man
	return fling


## A throw made at speed leaves the skater's line: nearer it than this he hangs before the board and seems to slide for
## ever. He is no slower than gets him out of the way and no faster than the lens can follow.
func _off_the_line(flat: Vector3) -> Vector3:
	var v := U.player_vel() * Vector3(1, 0, 1)
	var fast := v.length()
	if fast < 5.0 or flat.length() < 0.5:
		return flat
	var turned := v.signed_angle_to(flat, Vector3.UP)
	if absf(turned) < OFF_LINE:
		turned = OFF_LINE * (1.0 if turned >= 0.0 else -1.0)
	return v.normalized().rotated(Vector3.UP, turned) * clampf(flat.length(), fast * 0.68, maxf(9.0, fast * 0.85))


## Somebody on his feet close by, or where this one is about to go? Then he keeps what it takes to reach him.
func _mate_near(push: Vector3) -> bool:
	if crowd == null or push.length_squared() < 1.0:
		return false
	for a: Variant in crowd.get("actors"):
		if a != self and is_instance_valid(a) and (a as Actor).alive and (a as Actor).hostile:
			var to: Vector3 = ((a as Actor).global_position - global_position) * Vector3(1, 0, 1)
			if to.length() < 2.6 or to.length() < 6.0 and push.angle_to(to) < 0.45:
				return true
	return false


## An edge within his fall: he goes over it, not down across it with half of him on nothing.
func _drop_ahead(push: Vector3) -> bool:
	if not is_inside_tree() or push.length_squared() < 1.0:
		return false
	var under := U.ground_y(self, global_position)
	for d: float in [1.2, 2.4, 3.6]:
		if U.ground_y(self, global_position + push.normalized() * d) < under - 0.7:
			return true
	return false


func _on_death(_source: String) -> void:
	pass


func _physics_process(delta: float) -> void:
	if alive and kind != "boss" and global_position.y < -9.0: # through the ground: The Cut, the deepest place, is 5 m down
		die(Vector3.ZERO, "fall")
		visible = false
	elif alive:
		if not Duet.busy(self): # two on one clock: the pair moves them (duet.gd)
			step(delta)
	else:
		_fly(delta)


func _fly(delta: float) -> void:
	if _freeze > 0.0:
		_freeze -= delta
		if _on_fist and U.player_state() in [0, 3]: # he hangs on it as long as it travels: standing still he would be ridden through
			velocity = U.player_vel() * Vector3(1, 0, 1)
			move_and_collide(velocity * delta)
			_keep_off(0.75 + radius - 0.35, delta)
		if _fallen.size() > 16 or not _fallen.has(self):
			_fallen = _fallen.filter(func(a: Variant) -> bool: return is_instance_valid(a) and not (a as Actor).alive)
			_fallen.append(self)
		if _freeze <= 0.0:
			_topple()
		return
	dead_t += delta
	if _fall_yaw != INF:
		_whirl = move_toward(_whirl, 0.0, (22.0 if _landed else 10.0) * delta)
		rotation.y = lerp_angle(rotation.y, _fall_yaw + _whirl, 1.0 - exp(-(16.0 if _whirl == 0.0 else 30.0) * delta))
	if _landed:
		_lain += delta
	if _lain < 0.3:
		_make_room(delta)
		if kind != "boss":
			_keep_off(0.65 + radius - 0.35, delta)
	if not _landed:
		knock.y -= GRAVITY * delta
		var held := exp(-_air_drag * delta)
		knock.x *= held
		knock.z *= held
		velocity = knock
		move_and_slide()
		_no_ramp()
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
		if kind != "boss" and not far:
			vis.set("_rate", maxf(4.0, fall_late() / 0.08) if fall_late() > 0.0 else 1.0)
		knock = knock.move_toward(Vector3.ZERO, _brake * delta) # weight: he stops where he lands, give or take a hand
		knock.y = 0.0
		if crowd and Vector2(knock.x, knock.z).length() > 5.0:
			crowd.call("bowl", self, knock)
		# slid over an edge: he falls like anything else
		velocity = knock + Vector3.UP * (-1.0 if is_on_floor() else velocity.y - GRAVITY * delta)
		move_and_slide()
		_no_ramp()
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


## Two bodies never share a place: whoever is nearer to the skater than `room` is moved out at the speed they close at,
## and from the front of a rolling board to the side of it, not along before it.
func _keep_off(room: float, delta: float) -> void:
	var off := global_position - U.player_pos()
	if absf(off.y) > 1.4:
		return
	off.y = 0.0
	var near := off.length()
	if near >= room or near < 0.01:
		return
	var out := off / near
	var pv := U.player_vel() * Vector3(1, 0, 1)
	var speed := pv.length()
	var closing := maxf(0.0, (pv - velocity * Vector3(1, 0, 1)).dot(out))
	if speed > 3.0 and U.clock >= caught:
		var ahead := out.dot(pv / speed)
		if ahead > 0.0:
			var right := (pv / speed).cross(Vector3.UP)
			out = (out + right * (1.0 if out.dot(right) >= 0.0 else -1.0) * ahead).normalized()
	var step_ := out * minf(room - near + closing * delta, (5.0 + speed + closing) * delta) # a step, never a jump
	if test_move(global_transform.translated(Vector3.UP * 0.3), step_):
		step_ = (step_ - step_.project(off / near)) * -1.0 # a wall on that side: past him on the other
		if test_move(global_transform.translated(Vector3.UP * 0.3), step_):
			return
	global_position += step_
	velocity -= out * minf(0.0, velocity.dot(out))


## The board's ramps are not for bodies: thrown at one he folds against the foot of it instead of sailing off its lip onto a roof.
func _no_ramp() -> bool:
	if kind == "boss" or not (is_on_floor() or is_on_wall()):
		return false
	var n := get_floor_normal() if is_on_floor() else get_wall_normal()
	var out := Vector3(n.x, 0, n.z)
	if n.y > 0.97 or n.y < 0.2 or knock.dot(out) >= 0.0:
		return false
	out = out.normalized()
	knock = (knock - out * knock.dot(out)) * 0.7 + out * 0.8
	return true


var _on_fist := false


func slot_seed() -> float:
	return float(_fallen.find(self)) * 2.4


var _pitch := 0.0
var _pitch_axis := Vector3.RIGHT


## Start the captured fall that matches the blow, paced so the body meets the ground when the arc does.
func _topple() -> void:
	_start_fall(Vector3(knock.x, 0, knock.z))
	_pace_fall()


func _start_fall(along: Vector3) -> void:
	if along.length_squared() > 0.25:
		_choose_fall(along.normalized())
	if "_fell" in vis and _fall != "":
		vis.set("_fell", _fall.trim_prefix("fall_").trim_suffix("_m"))
	anim(_down_pose)
	if _fall != "" and vis.has_method("_baked") and vis.get("_clip") is Dictionary and not (vis.get("_clip") as Dictionary).is_empty():
		var free := Moves.blow(_fall)
		var picked: Dictionary = vis.call("_baked", _fall) if free.is_empty() else Moves.clip(_fall, false)
		if not free.is_empty():
			vis.set("_fell", "front" if free.face_down else "back") # which way up he will have to get up from
		if not picked.is_empty():
			vis.set("_clip", picked)
			vis.set("_clip_t", picked.get("onset", 0.0))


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
	elif air > 0.13: # he is up there and has nothing to hold on to: arms and legs keep going, no pose hangs in the air
		vis.set("_rate", (0.55 if fmod(dead_t, 0.36) < 0.18 else -0.55) if at > float((clip as Dictionary).get("onset", 0.0)) + 0.12 else 0.55)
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
	if _blow == "dropped" and local.z > 0.0: # his legs go and he folds over them, or he sits down and tips
		fits.assign(["fall_front", "fall_front_m", "fall_slip", "fall_rug"])
	elif local.z > 0.5 and _blow != "swept":
		fits.assign(["fall_front", "fall_front_m"] if _blow == "driven" else ["fall_back", "fall_back_m", "fall_front", "fall_front_m"]) # never the slip: thrown high he would sit on a chair that is not there
	elif absf(local.x) > 0.35:
		# struck from the side he goes over that shoulder
		fits.assign(["fall_side_m" if local.x > 0.0 else "fall_side"])
	else:
		# from behind (or off his feet) either shoulder will do, or flat on his face
		fits.assign(["fall_side", "fall_side_m"] if local.z > 0.0 else ["fall_side", "fall_side_m", "fall_face"])
	fits = fits.filter(func(f: String) -> bool: return Moves.blow(f).size() > 0 or not f in ["fall_slip", "fall_rug", "fall_face"])
	var fresh := fits.filter(func(f: String) -> bool: return not _last_falls.has(f))
	if fresh.is_empty():
		fresh = fits.filter(func(f: String) -> bool: return _last_falls.is_empty() or f != _last_falls[-1])
	_fall = (fits if fresh.is_empty() else fresh).pick_random()
	_last_falls.append(_fall)
	if _last_falls.size() > 2:
		_last_falls.remove_at(0)
	# where that fall lays his head, as a yaw from straight back
	var head := 0.0 if not _fall.begins_with("fall_side") else (PI * 0.5 if _fall.ends_with("_m") else -PI * 0.5)
	var free := Moves.blow(_fall)
	if not free.is_empty():
		head = deg_to_rad(float(free.lies)) - PI
	_fall_yaw = atan2(along.x, along.z) - head + randf_range(-0.45, 0.45)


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


const LENS_ROOM := 2.5 ## metres round the lens nobody enters
static var _lens_at := Vector3.ZERO
static var _lens_v := Vector3.ZERO
static var _lens_tick := -1


## Where the lens is and how fast it travels, once a tick for everybody.
func _follow_lens(delta: float) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var tick := Engine.get_physics_frames()
	if tick != _lens_tick:
		var at := cam.global_position
		var v := (at - _lens_at) / (maxf(delta, 0.0001) * maxi(1, tick - _lens_tick))
		_lens_v = _lens_v.lerp(v, 0.35) if v.length() < 40.0 else Vector3.ZERO # a cut is no journey
		_lens_at = at
		_lens_tick = tick
	return true


## The lens rides along behind the skater at his speed, and whoever keeps his distance from him ends up where it comes past.
## A wish to walk aside (camera_steer) is too slow for that: he is moved out of its way as fast as it comes, to the side he
## is on already, and off the line from it to the skater as well.
func _clear_of_lens(delta: float) -> void:
	if not _follow_lens(delta) or not is_instance_valid(G.player):
		return
	var above := maxf(0.0, _lens_at.y - global_position.y - height)
	if above >= LENS_ROOM or _lens_at.y < global_position.y - 1.0:
		return
	var room := sqrt(LENS_ROOM * LENS_ROOM - above * above)
	var rel := global_position - _lens_at
	rel.y = 0.0
	var gap := rel.length()
	if gap > room + 6.0:
		return
	var sight := U.player_pos() - _lens_at
	sight.y = 0.0
	var way := sight.length()
	if way < 0.5:
		return
	sight /= way
	var right := sight.cross(Vector3.UP)
	var ahead := rel.dot(sight)
	var aside := rel.dot(right)
	var hand := 1.0 if aside >= 0.0 else -1.0
	var push := Vector3.ZERO
	if gap < room:
		# before the lens he goes to the side; behind it, straight away from it
		var out := (right * hand + rel / maxf(gap, 0.05) * 0.5).normalized() if ahead > 0.0 else rel / maxf(gap, 0.05)
		push = out * (room - gap)
	elif ahead > 0.0 and ahead < way - 1.6 and absf(aside) < 0.8:
		push = right * hand * (0.8 - absf(aside))
	if push == Vector3.ZERO:
		return
	var closing := maxf(0.0, ((_lens_v - velocity) * Vector3(1, 0, 1)).dot(push.normalized()))
	var step_ := push.limit_length((7.0 + Vector2(_lens_v.x, _lens_v.z).length() * 0.6 + closing) * delta)
	if test_move(global_transform.translated(Vector3.UP * 0.3), step_):
		step_ = step_ - right * step_.dot(right) * 2.0 # a wall on that side
		if test_move(global_transform.translated(Vector3.UP * 0.3), step_):
			return
	global_position += step_


## A shield man square between the lens and the skater hides all of him, whoever's turn it is.
func _covers(eye: Vector3) -> bool:
	if radius < 0.5 or kind == "boss" or not alive or not is_instance_valid(G.player):
		return false
	var line := U.player_pos() + Vector3.UP - eye
	var reach := Vector2(line.x, line.z).length()
	if reach < 1.0:
		return false
	var way := Vector2(line.x, line.z) / reach
	var rel := Vector2(global_position.x - eye.x, global_position.z - eye.z)
	var along := rel.dot(way)
	if along < 0.3 or along > reach - 0.4 or absf(rel.cross(way)) > radius + 0.4:
		return false
	# and only if the sight really passes through him, not over his head
	var sight := eye.y + line.y * along / reach
	return sight < global_position.y + height + 0.1


## Is this the man to look at just now?
func stays() -> bool:
	return U.clock < _seen_until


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
	# (and sooner when it comes at him: he has a sixth of a second to go in)
	var coming := clampf((_lens_v - velocity).dot(-rel.normalized()), 0.0, 14.0) * 0.17
	var fade := clampf((3.4 + coming - near) / 0.9, 0.0, 1.0)
	if kind == "boss":
		fade = clampf((1.6 - near) / 0.6, 0.0, 1.0)
	elif stays():
		# the man who is being hit, or is about to hit: he may only go when the lens is all but in him
		fade = clampf((1.5 - near) / 0.7, 0.0, 1.0)
	elif alive and kind != "boss" and is_instance_valid(G.player) and near < at.distance_to(U.player_pos()) - 1.2 and camera_steer() != Vector3.ZERO:
		fade = maxf(fade, 1.0 if near < 4.5 else 0.7)
	elif alive and tag == "boss_wave" and crowd:
		var voss: Node3D = crowd.call("boss")
		if voss and _steer_off(at, voss.global_position, 0.6, 0.0) != Vector3.ZERO:
			fade = maxf(fade, 0.65)
	if _covers(at):
		fade = 1.0
	# by the real clock: he must be out of the way before the stop on impact shows the blow
	_melt = move_toward(_melt, fade, delta / clampf(Engine.time_scale, 0.02, 1.0) * 14.0)
	_set_fade(_melt)
