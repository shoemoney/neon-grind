class_name CameraRig
extends Node3D
## Third person chase camera: critically damped position and yaw, vert-air top view, orbit,
## title reveal and cinematic shots.

enum Mode {CHASE, ORBIT, CINEMATIC}

const DIST := 3.7
const HEIGHT := 1.45
const LOOK_HEIGHT := 1.8 ## above the head, so the rider sits in the lower-middle third
const HERO_HEIGHT := 1.75
const MIN_HERO := 0.29 ## smallest share of screen height the rider may take on the ground
const GRIND_SIDE := 0.5 ## radians the camera swings to the side on a rail
const FOV := 68.0 ## standing still
const FOV_CRUISE := 79.0 ## at 9 m/s
const FOV_FAST := 92.0
const FOV_PER_FLOW := 1.5
const FIGHT_RANGE := 9.0
const FIGHT_BACK := 0.8
const FIGHT_UP := 0.3
const ACTION_TIME := 0.9
const ACTION_YAW := 0.9
const WIDE_BACK := 4.0
const HOSTILE: PackedStringArray = ["thug", "enforcer", "boss", "drone"]
const POS_TIME := 0.07
const HEIGHT_TIME := 0.16
const YAW_TIME := 0.22
const YAW_TIME_AIR := 0.75
const RECENTRE_AFTER := 1.2
const MOUSE_RATE := 0.0032
const STICK_RATE := 2.8

var camera: Camera3D
var target: Node3D ## defaults to G.player
var mode: Mode = Mode.CHASE

var _pivot := Vector3.ZERO
var _pivot_vel := Vector3.ZERO
var _yaw := 0.0
var _yaw_vel := 0.0
var _yaw_goal := 0.0
var _reverse_t := 0.0
var _lead := 0.0
var _roll := 0.0
var _dist := DIST
var _vert_w := 0.0
var _vert_normal := Vector3.BACK
var _orbit_yaw := 0.0
var _orbit_pitch := 0.0
var _orbit_idle := 9.0
var _mouse := Vector2.ZERO
var _ready_snap := true
var _side := 0.0
var _side_sign := 1.0
var _was_grind := false
var _dip := 0.0
var _dip_vel := 0.0
var _vert_point := Vector3.ZERO
var _fight := 0.0
var _fight_near := false
var _cover := 0.0
var _cover_goal := 0.0
var _scan_t := 0.0
var _crowd: Node
var _action_t := 0.0 ## counts down through a big-air side angle
var _action_sign := 1.0
var _wide := 0.0
var _probe := PhysicsRayQueryParameters3D.new()
var _time := 0.0
var _noise := FastNoiseLite.new()
var _sweep := PhysicsShapeQueryParameters3D.new()

var _reveal_target: Variant
var _reveal_dist := 8.0
var _reveal_height := 3.0
var _reveal_speed := 0.25
var _reveal_angle := 0.0
var _cine_pos := Vector3.ZERO
var _cine_look := Vector3.ZERO
var _cine_left := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.08
	camera.far = 900.0
	add_child(camera)
	camera.make_current()
	G.camera = camera
	_noise.frequency = 1.0
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	_sweep.shape = ball
	_sweep.collision_mask = 1 | 2


## Follow `skater` and snap instead of flying whenever it teleports.
func setup(skater: Node3D) -> void:
	target = skater
	if skater.has_signal("teleported") and not skater.is_connected("teleported", snap):
		skater.connect("teleported", snap)
	if skater.has_signal("landed") and not skater.is_connected("landed", _on_landed):
		skater.connect("landed", _on_landed)
	if skater.has_signal("trick_started") and not skater.is_connected("trick_started", _on_trick):
		skater.connect("trick_started", _on_trick)
	snap()


## Specials, and any air trick on a fat combo, get a short side angle.
func _on_trick(trick_name: String) -> void:
	var player: Node3D = target if target else G.player
	if player == null or int(player.get("state")) != 1 or player.get("vert") or _action_t > 0.0:
		return
	var tricks: Object = player.get("tricks")
	var big := trick_name == "Diamond Drop" or (tricks != null and int(tricks.call("total")) >= 10000)
	var vel: Vector3 = player.get("velocity")
	if big or (float(player.get("air_height")) > 2.5 and vel.y > 0.0):
		action_shot(player)


## A side angle of at most ACTION_TIME, only when the landing is flat and far enough off.
func action_shot(player: Node3D) -> bool:
	if not _safe_landing(player.global_position, player.get("velocity")):
		return false
	_action_t = ACTION_TIME
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var head := player.global_position + Vector3.UP
	_action_sign = 1.0 if _clearance(head, right * 3.0) >= _clearance(head, -right * 3.0) else -1.0
	return true


## Follow the arc: true when it comes down on flat ground no sooner than the shot ends.
func _safe_landing(from: Vector3, vel: Vector3) -> bool:
	var world := get_world_3d()
	if world == null:
		return false
	var p := from + Vector3.UP * 0.2
	var v := vel
	_probe.collision_mask = 1
	for i in 25:
		var next := p + v * 0.1 + Vector3.DOWN * 0.1
		v.y -= 1.9
		_probe.from = p
		_probe.to = next
		var hit := world.direct_space_state.intersect_ray(_probe)
		if not hit.is_empty():
			return (hit.normal as Vector3).y > 0.9 and i >= 6
		p = next
	return false


## Ten times a second: is anyone close enough to fight, and is one standing in front of the hero?
func _scan_fight(hero: Vector3) -> void:
	_fight_near = false
	_cover_goal = 0.0
	if _crowd == null or not is_instance_valid(_crowd):
		_crowd = get_tree().get_first_node_in_group("crowd")
		if _crowd == null:
			return
	var actors: Array = _crowd.get("actors")
	var eye := camera.global_position
	var to_hero := hero + Vector3.UP - eye
	var depth := to_hero.length()
	for actor: Variant in actors:
		if not is_instance_valid(actor):
			continue
		var a := actor as Node3D
		if a == null or not HOSTILE.has(String(a.get("kind"))) or float(a.get("hp")) <= 0.0:
			continue
		var at := a.global_position
		if at.distance_squared_to(hero) > FIGHT_RANGE * FIGHT_RANGE:
			continue
		_fight_near = true
		var rel := at + Vector3.UP - eye
		var along := rel.dot(to_hero) / maxf(depth, 0.01)
		if along > 0.3 and along < depth - 0.4 and (rel - to_hero * (along / depth)).length() < 0.9:
			_cover_goal = 1.0


## A small knee-bend on touchdown, sized by the impact.
func _on_landed(impact: float) -> void:
	_dip_vel -= clampf(impact * 0.13, 0.15, 1.6)


## Title orbit around the skater.
func reveal(reveal_node: Node3D, dist: float, height: float, speed: float) -> void:
	orbit(reveal_node, dist, height, speed)


## Back to the chase camera, snapped behind the skater.
func follow() -> void:
	chase()


## Title / reveal orbit around a Node3D or a Vector3.
func orbit(orbit_target: Variant, dist: float, height: float, speed: float) -> void:
	_reveal_target = orbit_target
	_reveal_dist = dist
	_reveal_height = height
	_reveal_speed = speed
	mode = Mode.ORBIT


func cinematic(pos: Vector3, look: Vector3, seconds: float) -> void:
	_cine_pos = pos
	_cine_look = look
	_cine_left = seconds
	mode = Mode.CINEMATIC


## Return to the chase view.
func chase() -> void:
	mode = Mode.CHASE
	_orbit_yaw = 0.0
	_orbit_pitch = 0.0
	_orbit_idle = 9.0
	_mouse = Vector2.ZERO
	_ready_snap = true


func snap() -> void:
	_ready_snap = true


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse += motion.relative


func _process(delta: float) -> void:
	var dt := minf(delta / maxf(Engine.time_scale, 0.35), 0.05)
	_time += dt
	if mode == Mode.CINEMATIC:
		_cine_left -= dt
		_place(_cine_pos, _cine_look, Vector3.UP)
		camera.fov = lerpf(camera.fov, 62.0, 1.0 - exp(-4.0 * dt))
		if _cine_left <= 0.0:
			chase()
		return
	if mode == Mode.ORBIT:
		var centre := Vector3.ZERO
		if _reveal_target is Vector3:
			centre = _reveal_target
		elif is_instance_valid(_reveal_target) and _reveal_target is Node3D:
			centre = (_reveal_target as Node3D).global_position
		_reveal_angle += _reveal_speed * dt
		var at := centre + Vector3(sin(_reveal_angle) * _reveal_dist, _reveal_height, cos(_reveal_angle) * _reveal_dist)
		_place(at, centre + Vector3.UP, Vector3.UP)
		camera.fov = lerpf(camera.fov, 60.0, 1.0 - exp(-3.0 * dt))
		return
	var player: Node3D = target if target else G.player
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	_chase(player, dt)


func _chase(player: Node3D, dt: float) -> void:
	# A snap must use the true transform: the interpolated one can lag a teleport by a tick.
	var xf := player.global_transform if _ready_snap else player.get_global_transform_interpolated()
	var pos := xf.origin
	var vel: Vector3 = player.get("velocity") if "velocity" in player else Vector3.ZERO
	var fwd: Vector3 = player.get("heading") if "heading" in player else -xf.basis.z
	var state: int = player.get("state") if "state" in player else 0
	var air := state == 1 or state == 4
	var vert: bool = player.get("vert") if "vert" in player else false
	var flat := Vector3(vel.x, 0.0, vel.z)

	if _ready_snap or _pivot.distance_to(pos) > 6.0:
		_ready_snap = false
		_pivot = pos
		_pivot_vel = Vector3.ZERO
		var f := flat if flat.length() > 1.0 else fwd
		if Vector2(f.x, f.z).length() > 0.01:
			_yaw = atan2(-f.x, -f.z)
		_yaw_goal = _yaw
		_yaw_vel = 0.0
		_vert_w = 0.0
		_side = 0.0
		_dip = 0.0
		_dip_vel = 0.0
		_action_t = 0.0
		_wide = 0.0
		_fight = 0.0
		_cover = 0.0

	# Lead by the spring's own lag so speed never pushes the rider away from the lens.
	var lead := pos + flat * POS_TIME
	var px := _damp(_pivot.x, lead.x, _pivot_vel.x, POS_TIME, dt)
	var py := _damp(_pivot.y, pos.y, _pivot_vel.y, HEIGHT_TIME, dt)
	var pz := _damp(_pivot.z, lead.z, _pivot_vel.z, POS_TIME, dt)
	_pivot = Vector3(px.x, py.x, pz.x)
	_pivot_vel = Vector3(px.y, py.y, pz.y)

	# Yaw follows travel. A sudden reversal (fakie, wall bounce, 180) is held, then eased round.
	if flat.length() > 2.0 and not vert:
		var want := atan2(-flat.x, -flat.z)
		var diff := absf(angle_difference(_yaw, want))
		if diff > 2.1:
			_reverse_t = 0.0 if air else _reverse_t + dt
			if _reverse_t > 0.9:
				_yaw_goal = want
		else:
			_reverse_t = 0.0
			_yaw_goal = want
	var goal := _yaw + angle_difference(_yaw, _yaw_goal)
	var y := _damp(_yaw, goal, _yaw_vel, YAW_TIME_AIR if air else YAW_TIME, dt)
	var turn_step := clampf(y.x - _yaw, -3.2 * dt, 3.2 * dt)
	_yaw = wrapf(_yaw + turn_step, -PI, PI)
	_yaw_vel = y.y

	_orbit_input(dt)

	var spd := vel.length()
	var head := pos + Vector3.UP * 1.1

	# On a rail swing a little to whichever side has room.
	var grind := state == 2
	if grind and not _was_grind:
		var right_now := Vector3(cos(_yaw), 0.0, -sin(_yaw))
		var back_now := Vector3(sin(_yaw), 0.0, cos(_yaw))
		# The chest (and face) is turned right for a regular stance, left when switch.
		var face := -1.0 if player.get("switch_stance") else 1.0
		var a := _clearance(head, (back_now * DIST + right_now * 2.0 * face))
		var b := _clearance(head, (back_now * DIST - right_now * 2.0 * face))
		_side_sign = face if a > 0.85 or a >= b else -face
	_was_grind = grind
	_side = lerpf(_side, GRIND_SIDE * _side_sign if grind else 0.0, 1.0 - exp(-3.5 * dt))

	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.1
		_scan_fight(pos)
	_fight = lerpf(_fight, 1.0 if _fight_near else 0.0, 1.0 - exp(-2.5 * dt))
	_cover = lerpf(_cover, _cover_goal, 1.0 - exp(-4.0 * dt))
	_wide = lerpf(_wide, 1.0 if player.get("wide_shot") else 0.0, 1.0 - exp(-3.5 * dt))
	# Big-air side angle: eases out and back, no cut, and drops at once if the rider lands.
	var action := 0.0
	if _action_t > 0.0:
		_action_t = _action_t - dt if air else 0.0
		action = sin(PI * clampf(1.0 - _action_t / ACTION_TIME, 0.0, 1.0))
	var swing := _side + action * ACTION_YAW * _action_sign + _wide * 0.85

	var yaw := _yaw + _orbit_yaw + swing
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var lean: float = player.get("lean") if "lean" in player else 0.0
	_lead = lerpf(_lead, lean * 0.45, 1.0 - exp(-3.0 * dt))

	var fov := lerpf(FOV, FOV_CRUISE, clampf(spd / 9.0, 0.0, 1.0)) if spd < 9.0 else lerpf(FOV_CRUISE, FOV_FAST, clampf((spd - 9.0) / 7.0, 0.0, 1.0))
	var level: int = player.get("flow") if "flow" in player else 0
	fov += FOV_PER_FLOW * level
	if player.get("boosting"):
		fov += 4.0
	camera.fov = clampf(lerpf(camera.fov, fov + Juice.fov_kick, 1.0 - exp(-7.0 * dt)), 40.0, 110.0)

	# Dolly in as the lens widens: speed reads in the background, the rider keeps their size.
	var reach := minf(DIST, HERO_HEIGHT / (2.0 * MIN_HERO * tan(deg_to_rad(camera.fov) * 0.5)))

	reach += FIGHT_BACK * _fight + WIDE_BACK * _wide

	_dip_vel += (-140.0 * _dip - 17.0 * _dip_vel) * dt
	_dip += _dip_vel * dt

	var height := HEIGHT + _orbit_pitch * 3.0 + FIGHT_UP * _fight + 0.8 * _cover + 0.8 * _wide - 0.25 * action
	var want_pos := _pivot + back * reach + Vector3.UP * (height + _dip)
	var look := _pivot + Vector3.UP * (LOOK_HEIGHT + _dip * 0.6) - back * 1.2 + right * _lead

	# Wall avoidance: sweep a ball from the rider's chest to the camera, never past what it hits.
	var full := want_pos - head
	var length := full.length()
	var allowed := maxf(0.3, length * _clearance(head, full))
	_dist = allowed if allowed < _dist else lerpf(_dist, allowed, 1.0 - exp(-4.0 * dt))
	var used := minf(_dist, length)
	want_pos = head + full / maxf(length, 0.001) * used
	# Squeezed against a wall: ride up over the rider instead of into their back.
	var squeeze := clampf((2.2 - used) / 1.6, 0.0, 1.0)
	if squeeze > 0.0:
		var up_room := _clearance(want_pos, Vector3.UP * 1.3)
		want_pos.y += 1.3 * up_room * squeeze
		look.y -= 0.5 * squeeze

	# Life at speed: a slow sway with the push, and a buzz from road asphalt.
	var grounded := state == 0 or state == 3
	var k := clampf((spd - 3.0) / 6.0, 0.0, 1.0) if grounded else 0.0
	var sway := right * sin(_time * 4.6) * 0.014 * k + Vector3.UP * sin(_time * 9.2) * 0.007 * k
	if pos.y < 0.4 and (absf(absf(pos.x) - 60.0) < 7.0 or absf(absf(pos.z) - 60.0) < 7.0):
		sway.y += _noise.get_noise_2d(_time * 60.0, 5.0) * 0.022 * k
	want_pos += sway
	look += sway * 0.5

	var basis := Basis.looking_at(look - want_pos, Vector3.UP)

	# Vert air: rise over the lip on the deck side and look down at rider and coping together,
	# keeping screen-up toward the deck so the view never spins.
	if vert:
		_vert_normal = player.get("vert_normal")
		var lip: Variant = player.get("_vert_point")
		_vert_point = lip if lip is Vector3 else pos
	_vert_w = move_toward(_vert_w, 1.0 if vert else 0.0, dt * (2.6 if vert else 2.0))
	if _vert_w > 0.0:
		var w := smoothstep(0.0, 1.0, _vert_w)
		var rider := pos + Vector3.UP * 0.4
		var offset := Vector3.UP * 3.0 - _vert_normal * 1.0
		var top := rider + offset * _clearance(rider, offset)
		var aim := rider.lerp(_vert_point, 0.3)
		if top.distance_squared_to(aim) > 0.04:
			var down := Basis.looking_at(aim - top, -_vert_normal)
			want_pos = want_pos.lerp(top, w)
			basis = basis.slerp(down, w)

	_roll = lerpf(_roll, -lean * 0.055, 1.0 - exp(-6.0 * dt))
	var shake := Juice.trauma * Juice.trauma
	var t := _time * 28.0
	basis = basis * Basis.from_euler(Vector3(
		_noise.get_noise_2d(t, 0.0) * shake * 0.09,
		_noise.get_noise_2d(t, 17.0) * shake * 0.09,
		_roll + _noise.get_noise_2d(t, 41.0) * shake * 0.12))
	camera.global_transform = Transform3D(basis, want_pos)


## Fraction of `motion` a camera-sized ball can travel from `from` before touching geometry.
func _clearance(from: Vector3, motion: Vector3) -> float:
	var world := get_world_3d()
	if world == null:
		return 1.0
	_sweep.transform = Transform3D(Basis.IDENTITY, from)
	_sweep.motion = motion
	return world.direct_space_state.cast_motion(_sweep)[0]


func _orbit_input(dt: float) -> void:
	var sens := float(G.settings.get("sensitivity", 1.0))
	var inv := -1.0 if G.settings.get("invert_y", false) else 1.0
	var stick := Vector2(Input.get_axis("cam_left", "cam_right"), Input.get_axis("cam_up", "cam_down"))
	var moved := _mouse * MOUSE_RATE + stick * STICK_RATE * dt
	_mouse = Vector2.ZERO
	if moved.length_squared() > 1e-7:
		_orbit_idle = 0.0
		_orbit_yaw = wrapf(_orbit_yaw - moved.x * sens, -PI, PI)
		_orbit_pitch = clampf(_orbit_pitch + moved.y * sens * inv * 0.6, -0.45, 0.8)
	else:
		_orbit_idle += dt
		if _orbit_idle > RECENTRE_AFTER:
			var k := 1.0 - exp(-4.0 * dt)
			_orbit_yaw = lerp_angle(_orbit_yaw, 0.0, k)
			_orbit_pitch = lerpf(_orbit_pitch, 0.0, k)


## Critically damped spring step: returns (value, velocity).
func _damp(value: float, goal: float, vel: float, time: float, dt: float) -> Vector2:
	var w := 2.0 / time
	var x := w * dt
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := value - goal
	var tmp := (vel + w * change) * dt
	return Vector2(goal + (change + tmp) * e, (vel - w * tmp) * e)


func _place(at: Vector3, look: Vector3, up: Vector3) -> void:
	if at.distance_squared_to(look) < 0.01:
		return
	camera.global_transform = Transform3D(Basis.looking_at(look - at, up), at)
