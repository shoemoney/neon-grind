class_name CameraRig
extends Node3D
## Third person chase camera: critically damped position and yaw, vert-air top view, orbit,
## title reveal and cinematic shots.

enum Mode {CHASE, ORBIT, CINEMATIC}

const DIST := 3.3
const HEIGHT := 1.3
const LOOK_HEIGHT := 1.5 ## over the shoulders, so the rider stands on the lower third
const SPEED_HEIGHT := 1.05 ## the lens gets low when it is flying
const FEET_FLOOR := 0.62 ## grounded feet never lower than this (1 = bottom edge): the combo text lives there
const HANDHELD := 0.05 ## noise gain: about 3 cm of drift at speed
const CUT_POINTS := 8000
const CUT_TIME := 0.7
const CUT_EVERY := 20.0
const HERO_HEIGHT := 1.75
const MIN_HERO := 0.36 ## smallest share of screen height a standing rider may take on the ground
const AIR_BACK := 0.4 ## metres the lens steps back per metre of air
const AIR_BACK_MAX := 1.8
const MIN_AIR_HERO := 0.31 ## in any air or gap shot (a tucked rider is about 0.8 of this)
const MIN_TRICK_HERO := 0.4 ## and once a grab or flip starts
const OVER_FLOOR := 0.95 ## the lens never sits lower than this over the ground, ramp or box under it
const VERT_PITCH := 0.75 ## radians, 43 degrees
const PROP_CLEAR := 1.3 ## and keeps this far from set pieces, or their edge cuts the frame
const SURGE := 0.03 ## metres of reach per m/s2: pulled away by boost, caught up under braking
const GRIND_SIDE := 0.5 ## radians the camera swings to the side on a rail
const FOV := 63.0 ## standing still
const FOV_CRUISE := 71.0 ## at 9 m/s
const FOV_FAST := 86.0
const FOV_PER_FLOW := 1.5
const FIGHT_RANGE := 14.0
const FIGHT_DIST := 4.1
const FIGHT_UP := 0.3
const FIGHT_YAW := 0.61 ## 35 degrees toward the pack
const BOSS_RANGE := 48.0 ## across the whole terrace
const BOSS_LEVEL := 14.0 ## but not from a storey far below
const BOSS_FOV := 75.0 ## the rider is about a quarter of the screen at BOSS_DIST
const BOSS_DIST := 5.2
const BOSS_HEIGHT := 1.7
const BOSS_HEADROOM := 0.115 ## his health bar covers the top twelfth
const FRAME_FOV_MAX := 88.0
const FEET_AT := 0.66 ## rider's feet this far below centre (1 = bottom edge)
const HERO_MIN := 3.4 ## in a fight the lens never comes closer than this
const ATTACKER_CONE := 0.66 ## the nearest attacker stays this close to the view direction
const GRIND_LOW := 1.0 ## first second of a grind: low and close
const GRIND_CLOSE := 2.8
const MOMENT_POINTS := 10000
const MOMENT_TIME := 0.8
const MOMENT_SLOW := 0.6
const MOMENT_YAW := 1.7
const ACTION_TIME := 0.9
const ACTION_YAW := 0.9
const WIDE_BACK := 2.4
const HOSTILE: PackedStringArray = ["thug", "enforcer", "boss", "drone"]
const POS_TIME := 0.07
const HEIGHT_TIME := 0.16
const HEIGHT_TIME_DOWN := 0.09 ## falling: stay with him, or the landing drops off the frame
const YAW_TIME := 0.22
const YAW_TIME_AIR := 0.75
const RECENTRE_AFTER := 1.2
const RECENTRE_TIME := 0.4 ## the swing home eases in as well as out, and waits while he stands still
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
var _orbit_vel := Vector2.ZERO ## yaw, pitch speed of the swing home
var _mouse := Vector2.ZERO
var _ready_snap := true
var _side := 0.0
var _side_sign := 1.0
var _was_grind := false
var _dip := 0.0
var _air_back := 0.0
var _tight := 0.0 ## 1 while a grab or flip is on in the air
var _lift := 0.0
var _reach := DIST ## how far back the shot wants to be right now
var _lift_low := 0.0 ## the same, measured before the wall sweep
var _surge := 0.0
var _last_spd := 0.0
var _text_tilt := 0.0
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
var _centroid := Vector3.ZERO
var _boss: Node3D
var _nearest: Node3D
var _hostile_near := false
var _keep_yaw := 0.0 ## extra turn that keeps the nearest attacker on screen
var _boss_yaw := 0.0
var _boss_dist := BOSS_DIST
var _fov := FOV
var _cut_t := 0.0 ## highlight cut running
var _cut_cool := 0.0
var _cut_side := 1.0
var _boss_w := 0.0
var _edge_up := 0.0
var _fight_back := 1.0 ## how much further off a close fight is filmed
var _bias := 0.0 ## yaw toward the fight
var _open := 0.0 ## yaw away from a wall at the rider's back
var _open_goal := 0.0
var _slide := 0.0 ## metres sideways round a prop
var _slide_goal := 0.0
var _check_t := 0.0
var _props: Array[AABB] = [] ## visual bounds of big set pieces whose colliders are smaller or absent
var _props_city: Node
var _over := 0.0 ## height gained to see him over a crest or a deck edge
var _over_goal := 0.0
var _prop_reach := 0.0 ## fallback when stepping sideways cannot clear a prop: come in front of it
var _grind_t := 9.0
var _moment := 0.0 ## real seconds left of the hero moment
var _moment_sign := 1.0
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
	_probe.collision_mask = 1
	G.combo_banked.connect(_on_banked)


func _exit_tree() -> void:
	_end_moment()


## A huge bank earns a beat of slow motion and a swing round the rider.
func _on_banked(total: int, _line: String) -> void:
	var player: Node3D = target if target else G.player
	if total < MOMENT_POINTS or mode != Mode.CHASE or G.state != "play" or player == null:
		return
	if player.get("overclock") or (player.has_method("steering") and float(player.call("steering")) > 0.3):
		return
	_moment = MOMENT_TIME
	_moment_sign = -1.0 if player.get("switch_stance") else 1.0
	Juice.set_slow(MOMENT_SLOW)


func _end_moment() -> void:
	if _moment <= 0.0:
		return
	_moment = 0.0
	var player: Node3D = target if target else G.player
	var clocked: bool = player != null and is_instance_valid(player) and player.get("overclock") == true
	Juice.set_slow(0.45 if clocked else 1.0)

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
	if player == null:
		return
	highlight(player)
	if int(player.get("state")) != 1 or player.get("vert") or _action_t > 0.0 or _cut_t > 0.0:
		return
	var tricks: Object = player.get("tricks")
	var big := trick_name == "Diamond Drop" or (tricks != null and int(tricks.call("total")) >= 10000)
	var vel: Vector3 = player.get("velocity")
	if big or (float(player.get("air_height")) > 2.5 and vel.y > 0.0):
		action_shot(player)


## A hard cut to a low side angle for a huge combo, then straight back. At most every CUT_EVERY.
func highlight(player: Node3D) -> bool:
	var tricks: Object = player.get("tricks")
	var state := int(player.get("state"))
	if tricks == null or int(tricks.call("total")) < CUT_POINTS or (state != 1 and state != 2):
		return false
	if _cut_cool > 0.0 or mode != Mode.CHASE or _moment > 0.0 or _hostile_near or _boss != null or player.get("vert"):
		return false
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var head := player.global_position + Vector3.UP
	var a := _clearance(head, right * 3.0)
	var b := _clearance(head, -right * 3.0)
	if maxf(a, b) < 0.9:
		return false
	_cut_side = 1.0 if a >= b else -1.0
	_cut_t = CUT_TIME
	_cut_cool = CUT_EVERY
	return true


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


## Everyone who could be a threat: the "npcs" group, else the crowd's actors. Combat.threats is not
## used: it only lists off-screen attackers mid wind-up, as HUD arrow data.
func _threats() -> Array:
	var npcs := get_tree().get_nodes_in_group("npcs")
	if not npcs.is_empty():
		return npcs
	if _crowd == null or not is_instance_valid(_crowd):
		_crowd = get_tree().get_first_node_in_group("crowd")
	return _crowd.get("actors") if _crowd != null else []


## Ten times a second: who is close, where is the pack, is someone standing in front of the hero?
func _scan_fight(hero: Vector3) -> void:
	_fight_near = false
	_cover_goal = 0.0
	_boss = null
	_nearest = null
	_hostile_near = false
	var closest := INF
	var eye := camera.global_position
	var to_hero := hero + Vector3.UP - eye
	var depth := to_hero.length()
	var near: Array[Vector3] = []
	for actor: Variant in _threats():
		if not is_instance_valid(actor):
			continue
		var a := actor as Node3D
		if a != null and (a.global_position + Vector3.UP).distance_to(eye) < 1.7 and a != target:
			_cover_goal = 1.0 # a body against the lens, standing or not: rise over it
		if a == null or ("alive" in a and not a.get("alive")) or ("hp" in a and float(a.get("hp")) <= 0.0):
			continue
		var kind := String(a.get("kind")) if "kind" in a else ""
		if not (a.get("hostile") if "hostile" in a else HOSTILE.has(kind)):
			continue
		var at := a.global_position
		var far := at.distance_to(hero)
		if kind == "boss" and far < BOSS_RANGE and absf(at.y - hero.y) < BOSS_LEVEL:
			_boss = a
		if far > FIGHT_RANGE:
			continue
		_hostile_near = true
		if far < closest:
			closest = far
			_nearest = a
		near.append(at)
		var rel := at + Vector3.UP - eye
		var along := rel.dot(to_hero) / maxf(depth, 0.01)
		if along > 0.3 and along < depth - 0.4 and (rel - to_hero * (along / depth)).length() < 0.9:
			_cover_goal = 1.0
	_fight_near = near.size() >= 2 or _boss != null
	if _boss != null:
		_centroid = _boss.global_position
	elif near.size() >= 2:
		near.sort_custom(func(x: Vector3, y: Vector3) -> bool: return x.distance_squared_to(hero) < y.distance_squared_to(hero))
		var sum := Vector3.ZERO
		var count := mini(3, near.size())
		for i in count:
			sum += near[i]
		_centroid = sum / count


## Yaw toward the fight. Never argues with the stick and never swings the lens into a wall.
func _fight_yaw(hero: Vector3, steer: float) -> float:
	if not _fight_near:
		return 0.0
	var dir := _centroid - hero
	var diff := angle_difference(_yaw, atan2(-dir.x, -dir.z))
	if absf(diff) > 2.3:
		return 0.0 # they are behind: turning would be a spin
	var goal := clampf(diff, -FIGHT_YAW, FIGHT_YAW)
	if absf(steer) > 0.2 and signf(goal) == signf(steer):
		return 0.0
	var head := hero + Vector3.UP * 1.1
	var turned := _yaw + goal
	return goal if _clearance(head, Vector3(sin(turned), 0.25, cos(turned)) * FIGHT_DIST) > 0.8 else 0.0


## With a wall at the rider's back, look for the open side instead of pressing into it.
func _open_side(head: Vector3, height: float) -> float:
	var best := 0.0
	# a box low enough to look over is not a wall
	var feet := head.y - 1.1
	head.y += 0.25
	var behind := head + Vector3(sin(_yaw), 0.0, cos(_yaw)) * DIST
	var over := clampf(_floor_y(behind) + OVER_FLOOR - feet, height, height + 2.0)
	var room := _clearance(head, Vector3(sin(_yaw), (over - 1.35) / DIST, cos(_yaw)) * DIST)
	if room > 0.6:
		return 0.0
	for offset: float in [0.7, -0.7, 1.4, -1.4]:
		var yaw := _yaw + offset
		var clear := _clearance(head, Vector3(sin(yaw), (height - 1.1) / DIST, cos(yaw)) * DIST)
		if clear > room + 0.2:
			room = clear
			best = offset
	return best


## A prop between lens and rider: how far to step sideways to see past it (0 = no need or no use).
func _around_prop(cam: Vector3, chest: Vector3, right: Vector3) -> float:
	var world := get_world_3d()
	_prop_reach = 0.0
	_over_goal = 0.0
	_find_props()
	if world == null or (_sees(world, cam, chest) and not _near_prop(cam)):
		return 0.0
	# Dropping over a crest: look down over the edge.
	for up: float in [0.8, 1.6, 2.4]:
		var at := cam + Vector3.UP * up
		if _sees(world, at, chest) and not _near_prop(at) and _clearance(chest, at - chest) > 0.95:
			_over_goal = up
			return 0.0
	for offset: float in [1.2, -1.2, 2.4, -2.4, 3.6, -3.6]:
		var at := cam + right * offset
		if _sees(world, at, chest) and not _near_prop(at) and _clearance(chest, at - chest) > 0.95:
			return offset
	# No way round: only then move in front of it (colliders are handled by the sweep).
	for box in _props:
		var hit: Variant = box.intersects_segment(chest, cam)
		if hit != null:
			_prop_reach = maxf(1.6, chest.distance_to(hit) - 0.3)
	return 0.0


## The statue, plus anything that joins the "occluders" group. Gathered once per city.
func _find_props() -> void:
	if _props_city == G.city and not _props.is_empty():
		return
	_props_city = G.city
	_props.clear()
	var roots: Array = get_tree().get_nodes_in_group("occluders")
	if G.city != null:
		roots.append_array(G.city.find_children("statue", "Node3D", true, false))
	for node: Node in roots:
		var meshes := node.find_children("*", "MeshInstance3D", true, false)
		if node is MeshInstance3D:
			meshes.append(node)
		var whole := AABB()
		for m: MeshInstance3D in meshes:
			var box := m.global_transform * m.get_aabb()
			whole = box if whole.size == Vector3.ZERO else whole.merge(box)
		if whole.size != Vector3.ZERO:
			_props.append(whole)


func _near_prop(at: Vector3) -> bool:
	for box in _props:
		if box.grow(PROP_CLEAR).has_point(at):
			return true
	return false


func _sees(world: World3D, from: Vector3, to: Vector3) -> bool:
	for box in _props:
		if box.intersects_segment(from, to) != null:
			return false
	_probe.from = from
	_probe.to = to
	return world.direct_space_state.intersect_ray(_probe).is_empty()

## A small knee-bend on touchdown, sized by the impact.
func _on_landed(impact: float) -> void:
	_dip_vel -= clampf(impact * 0.24, 0.2, 2.8)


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
	_end_moment()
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
		_air_back = 0.0
		_tight = 0.0
		_lift = 0.0
		_lift_low = 0.0
		_surge = 0.0
		_last_spd = flat.length()
		_text_tilt = 0.0
		_action_t = 0.0
		_wide = 0.0
		_fight = 0.0
		_cover = 0.0
		_bias = 0.0
		_open = 0.0
		_open_goal = 0.0
		_slide = 0.0
		_slide_goal = 0.0
		_over = 0.0
		_over_goal = 0.0
		_boss_w = 0.0
		_grind_t = 9.0
		_keep_yaw = 0.0
		_cut_t = 0.0
		_boss_dist = BOSS_DIST
		_fov = camera.fov
		# look again at once: a snap may have left the fight behind, or landed in one
		_scan_t = 0.0

	# Lead by the spring's own lag so speed never pushes the rider away from the lens.
	var lead := pos + flat * POS_TIME
	var px := _damp(_pivot.x, lead.x, _pivot_vel.x, POS_TIME, dt)
	var py := _damp(_pivot.y, pos.y, _pivot_vel.y, HEIGHT_TIME_DOWN if vel.y < -1.0 else HEIGHT_TIME, dt)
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
		_find_props()
		var spot := pos + back_now * GRIND_CLOSE + Vector3.UP * GRIND_LOW
		if _near_prop(spot + right_now * 1.5 * _side_sign) and not _near_prop(spot - right_now * 1.5 * _side_sign):
			_side_sign = -_side_sign
	_was_grind = grind
	_grind_t = _grind_t + dt if grind else 9.0
	if grind and _grind_t > 8.99:
		_grind_t = 0.0
	var drama := smoothstep(0.0, 0.25, _grind_t) * (1.0 - smoothstep(1.0, 1.5, _grind_t))
	# no close-up with company: the fight and the boss need the wide view
	if _hostile_near or _boss != null:
		drama = 0.0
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
	# Hero moment: any steering hands the camera straight back.
	var moment := 0.0
	if _moment > 0.0:
		var steering: float = player.call("steering") if player.has_method("steering") else 0.0
		if (steering > 0.3 and _moment < MOMENT_TIME - 0.05) or _mouse.length_squared() > 4.0 or state == 6:
			_end_moment()
		elif _moment - dt <= 0.0:
			_end_moment()
		else:
			_moment -= dt
			moment = sin(PI * clampf(1.0 - _moment / MOMENT_TIME, 0.0, 1.0))

	var steer: float = player.get("lean") if "lean" in player else 0.0
	_bias = lerpf(_bias, _fight_yaw(pos, steer if absf(steer) > 0.2 and not grind else 0.0), 1.0 - exp(-2.0 * dt))
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 0.1
		_open_goal = _open_side(head, HEIGHT) if not vert else 0.0
	_open = lerpf(_open, _open_goal, 1.0 - exp(-3.0 * dt))
	_boss_w = lerpf(_boss_w, 1.0 if _boss != null else 0.0, 1.0 - exp(-2.5 * dt))
	var swing := _side + action * ACTION_YAW * _action_sign + _wide * 0.85 + _bias + _open + moment * MOMENT_YAW * _moment_sign

	var yaw := _yaw + _orbit_yaw + swing
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var lean: float = player.get("lean") if "lean" in player else 0.0
	# Look into the turn, and a little toward whatever he is about to hit.
	var turning: float = player.get("turn_input") if "turn_input" in player else lean
	var glance := 0.0
	if "look_target" in player and state != 1:
		var mark: Vector3 = player.get("look_target")
		glance = clampf((mark - pos).dot(right) * 0.09, -0.35, 0.35)
	_lead = lerpf(_lead, turning * 0.5 + glance, 1.0 - exp(-3.0 * dt))

	var fov := lerpf(FOV, FOV_CRUISE, clampf(spd / 9.0, 0.0, 1.0)) if spd < 9.0 else lerpf(FOV_CRUISE, FOV_FAST, clampf((spd - 9.0) / 7.0, 0.0, 1.0))
	var level: int = player.get("flow") if "flow" in player else 0
	fov += FOV_PER_FLOW * level
	if player.get("boosting"):
		fov += 4.0
	_fov = clampf(lerpf(_fov, fov + Juice.fov_kick, 1.0 - exp(-7.0 * dt)), 40.0, 110.0)
	camera.fov = _fov

	# Dolly in as the lens widens: speed reads in the background, the rider keeps their size.
	var zoom := clampf(float(G.settings.get("camera_distance", 1.0)), 0.6, 1.6)
	var reach := minf(DIST, HERO_HEIGHT / (2.0 * MIN_HERO * tan(deg_to_rad(camera.fov) * 0.5)))

	# Air opens the shot, acceleration stretches it, brakes squash it.
	var height_now: float = maxf(0.0, pos.y - _ground_y(pos)) if air and not vert else 0.0
	_air_back = lerpf(_air_back, clampf((height_now - 0.5) * AIR_BACK, 0.0, AIR_BACK_MAX), 1.0 - exp(-(4.0 if air else 6.0) * dt))
	var pull := clampf((flat.length() - _last_spd) / maxf(dt, 0.001), -14.0, 12.0)
	_last_spd = flat.length()
	_surge = lerpf(_surge, pull * SURGE if state == 0 else 0.0, 1.0 - exp(-7.0 * dt))
	reach += _air_back + _surge
	reach = lerpf(reach, FIGHT_DIST, _fight)
	reach = lerpf(reach, minf(reach, GRIND_CLOSE), drama)
	reach = lerpf(reach, 3.0, moment)
	var trick := state == 1 and (str(player.get("grab_kind")) != "" or str(player.get("flip_kind")) != "")
	_tight = lerpf(_tight, 1.0 if trick else 0.0, 1.0 - exp(-(7.0 if trick else 2.5) * dt))
	var share := lerpf(MIN_AIR_HERO, MIN_TRICK_HERO, _tight)
	reach = minf(reach + WIDE_BACK * _wide, maxf(HERO_HEIGHT / (2.0 * share * tan(deg_to_rad(camera.fov) * 0.5)), FIGHT_DIST * _fight)) * zoom

	_reach = reach

	_dip_vel += (-140.0 * _dip - 17.0 * _dip_vel) * dt
	_dip += _dip_vel * dt

	var base := lerpf(lerpf(HEIGHT, SPEED_HEIGHT, smoothstep(10.0, 16.0, spd)), GRIND_LOW, drama)
	var height := base + _orbit_pitch * 3.0 + FIGHT_UP * _fight + 0.8 * _cover + 0.4 * _wide + 0.25 * _air_back - 0.25 * action - 0.25 * moment
	var want_pos := _pivot + back * reach + Vector3.UP * (height + _dip)
	var look := _pivot + Vector3.UP * (LOOK_HEIGHT + _dip * 0.6 - (HEIGHT - base) - moment * 0.6) - back * 1.2 + right * _lead

	# Slide round big props rather than zooming through them.
	if _check_t > 0.099:
		_slide_goal = _around_prop(want_pos, pos + Vector3.UP, right) if not vert else 0.0
		if vert:
			_over_goal = 0.0
	_slide = lerpf(_slide, _slide_goal, 1.0 - exp(-5.0 * dt))
	want_pos += right * _slide
	_over = lerpf(_over, _over_goal, 1.0 - exp(-6.0 * dt))
	want_pos.y += _over
	if _prop_reach > 0.0 and _slide_goal == 0.0:
		var chest := pos + Vector3.UP
		want_pos = chest + (want_pos - chest).limit_length(_prop_reach)

	# Something low behind him: look over it, before pulling in front of it is considered.
	if not vert:
		_lift_low = _rise(want_pos, _lift_low, dt)
		want_pos.y += _lift_low

	# Wall avoidance: sweep a ball from the rider's chest to the camera, never past what it hits.
	head.y = pos.y + 1.35 # over his shoulder: from the chest every kerb-high box would block it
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
	var held := HANDHELD * clampf(spd / 14.0, 0.0, 1.0)
	var sway := right * _noise.get_noise_2d(_time * 1.6, 61.0) * held + Vector3.UP * _noise.get_noise_2d(_time * 2.1, 83.0) * held
	sway.y += sin(_time * 9.2) * 0.006 * k
	var surface: String = player.get("surface_kind") if "surface_kind" in player else ""
	if surface == "asphalt" or surface == "grit":
		sway.y += _noise.get_noise_2d(_time * 60.0, 5.0) * 0.022 * k
	want_pos += sway
	look += sway * 0.5

	var basis := Basis.looking_at(look - want_pos, Vector3.UP)

	if _hostile_near and _boss == null and not vert and _moment <= 0.0:
		var framed := _fight_frame(pos, want_pos, basis, dt)
		want_pos = framed.origin
		basis = framed.basis
	else:
		_keep_yaw = lerpf(_keep_yaw, 0.0, 1.0 - exp(-3.0 * dt))
		_fight_back = 1.0
	if _boss_w > 0.01 and is_instance_valid(_boss):
		var framed := _boss_frame(pos, dt)
		want_pos = want_pos.lerp(framed.origin, _boss_w)
		basis = basis.slerp(framed.basis, _boss_w)

	# Never down on the deck of whatever is under the lens.
	# (fight and boss shots clear the floor themselves: moving the lens after they aimed would spoil the aim)
	_lift = _rise(want_pos, _lift, dt) if not vert and _boss_w < 0.01 and not _hostile_near else 0.0
	if _lift > 0.01:
		want_pos.y += _lift * _clearance(want_pos, Vector3.UP * _lift)

	# Vert air: hang out over the pipe, face the deck and the skyline behind it, and hold rider and lip
	# in one picture. Never steeper than VERT_PITCH: straight down there is no horizon to land by.
	if vert:
		_vert_normal = player.get("vert_normal")
		var lip: Variant = player.get("_vert_point")
		_vert_point = lip if lip is Vector3 else pos
	# a top-down vert view would lose the boss
	_vert_w = move_toward(_vert_w, 1.0 if vert and _boss == null else 0.0, dt * (2.6 if vert else 2.0))
	if _vert_w > 0.0:
		var w := smoothstep(0.0, 1.0, _vert_w)
		var above := clampf(pos.y - _vert_point.y, 0.0, 12.0)
		var side := Vector3.UP.cross(_vert_normal)
		var lip := _vert_point + side * (pos - _vert_point).dot(side)
		var chest := pos + Vector3.UP * 0.4
		var eye := _reachable(chest, pos + _vert_normal * (3.4 + 0.26 * above) + Vector3.UP * (1.3 - 0.28 * above))
		var points: Array[Vector3] = [pos + _vert_normal * 0.9 + Vector3.UP * 0.9]
		var fit := _fit(eye, -_vert_normal, lip, points, camera.fov, 0.05)
		want_pos = want_pos.lerp(eye, w)
		basis = basis.slerp(_aim(eye, -_vert_normal, maxf(float(fit.pitch), -VERT_PITCH)).basis, w)
		camera.fov = lerpf(camera.fov, fit.fov, w)

	if _moment <= 0.0:
		# (also through the vert fade: a hard fall off a wall outruns the springs)
		basis = _keep_rider(want_pos, basis, pos + Vector3.UP * 0.9, lerpf(0.62, 0.85, _vert_w))
		var clear := state != 6 and _vert_w < 0.01 and _boss == null and not _hostile_near
		_text_tilt = lerpf(_text_tilt, _text_overlap(want_pos, basis, pos) if clear else 0.0, 1.0 - exp(-12.0 * dt))
		basis *= Basis(Vector3.RIGHT, -_text_tilt)

	_roll = lerpf(_roll, -lean * 0.055, 1.0 - exp(-6.0 * dt))
	var shake := Juice.trauma * Juice.trauma
	var t := _time * 28.0
	basis = basis * Basis.from_euler(Vector3(
		_noise.get_noise_2d(t, 0.0) * shake * 0.09,
		_noise.get_noise_2d(t, 17.0) * shake * 0.09,
		_roll + _noise.get_noise_2d(t, 41.0) * shake * 0.12))
	camera.global_transform = Transform3D(basis, want_pos)

	_cut_cool = maxf(0.0, _cut_cool - dt)
	if _cut_t > 0.0:
		_cut_t = 0.0 if state == 6 else _cut_t - dt
		_highlight_shot(pos, right)


## The cut itself: low, to one side and a little ahead, no blend in or out.
func _highlight_shot(pos: Vector3, right: Vector3) -> void:
	var ahead := right.cross(Vector3.DOWN)
	var chest := pos + Vector3.UP * 0.9
	var at := _reachable(chest, pos + right * _cut_side * 2.7 + ahead * 1.3 + Vector3.UP * 0.45)
	if at.distance_squared_to(chest) < 1.0:
		_cut_t = 0.0
		return
	camera.global_transform = Transform3D(Basis.looking_at(pos + Vector3.UP * 1.05 - at, Vector3.UP), at)
	camera.fov = 62.0


## How far to tilt down so grounded feet stay clear of the combo read-out.
func _text_overlap(eye: Vector3, basis: Basis, feet: Vector3) -> float:
	var local := basis.inverse() * (feet - eye)
	if local.z > -0.5:
		return 0.0
	return maxf(0.0, atan(local.y / local.z) - atan(FEET_FLOOR * tan(deg_to_rad(camera.fov) * 0.5)))


## Eased height the lens needs to stay OVER_FLOOR above what is under it: up fast, down slowly.
func _rise(at: Vector3, was: float, dt: float) -> float:
	var need := clampf(_floor_y(at) + OVER_FLOOR - at.y, 0.0, 2.0)
	return lerpf(was, need, 1.0 - exp(-(14.0 if need > was else 4.0) * dt))


## The surface under the lens, found from a metre above it so a box it is sinking into counts.
func _floor_y(at: Vector3) -> float:
	var world := get_world_3d()
	if world == null:
		return -INF
	_probe.from = at + Vector3.UP * 0.9
	_probe.to = at + Vector3.DOWN * OVER_FLOOR
	var hit := world.direct_space_state.intersect_ray(_probe)
	return -INF if hit.is_empty() or (hit.normal as Vector3).y < 0.3 else (hit.position as Vector3).y


## Height of whatever he is flying over (8 m down at most).
func _ground_y(pos: Vector3) -> float:
	var world := get_world_3d()
	if world == null:
		return pos.y
	_probe.from = pos + Vector3.UP * 0.2
	_probe.to = pos + Vector3.DOWN * 8.0
	var hit := world.direct_space_state.intersect_ray(_probe)
	return pos.y - 8.0 if hit.is_empty() else (hit.position as Vector3).y


## Pitch and FOV that put the rider's feet low and every point of `tops` under the headroom line,
## with the view facing `ahead` (flat) from `eye`. Widens the lens before it ever tilts down.
## Returns {pitch, fov, ok}.
func _fit(eye: Vector3, ahead: Vector3, feet: Vector3, points: Array[Vector3], base_fov: float, headroom: float) -> Dictionary:
	var right := ahead.cross(Vector3.UP)
	var aspect := 1.777
	var view := camera.get_viewport()
	if view != null:
		var size := view.get_visible_rect().size
		aspect = size.x / maxf(size.y, 1.0)
	var low := feet - eye
	var low_angle := atan2(low.y, maxf(low.dot(ahead), 0.5))
	var out := {"pitch": 0.0, "fov": base_fov, "ok": false}
	var f := base_fov
	while f <= FRAME_FOV_MAX + 0.01:
		var t := tan(deg_to_rad(f) * 0.5)
		var pitch := low_angle + atan(FEET_AT * t)
		var ok := true
		for p in points:
			var d := p - eye
			var depth := d.dot(ahead) * cos(pitch) + d.y * sin(pitch)
			if depth < 0.3:
				ok = false
				break
			var y := (d.y * cos(pitch) - d.dot(ahead) * sin(pitch)) / (depth * t)
			var x := d.dot(right) / (depth * t * aspect)
			if y > 1.0 - 2.0 * headroom or y < -0.97 or absf(x) > 0.94:
				ok = false
				break
		out = {"pitch": pitch, "fov": f, "ok": ok}
		if ok:
			break
		f += 2.0
	if not out.ok:
		# nothing puts the feet low and keeps everyone: centre the group in the widest lens
		var lo := low_angle
		var hi := low_angle
		for p in points:
			var d := p - eye
			var angle := atan2(d.y, maxf(d.dot(ahead), 0.3))
			lo = minf(lo, angle)
			hi = maxf(hi, angle)
		# but never at the price of the rider
		var keep := low_angle + atan(0.9 * tan(deg_to_rad(FRAME_FOV_MAX) * 0.5))
		out.pitch = clampf(minf((lo + hi) * 0.5, keep), -1.35, 1.35)
	return out


func _aim(eye: Vector3, ahead: Vector3, pitch: float) -> Transform3D:
	return Transform3D(Basis.looking_at(ahead * cos(pitch) + Vector3.UP * sin(pitch), Vector3.UP), eye)


## Where the lens can actually be: the wanted spot, pulled in front of whatever is in the way.
func _reachable(from: Vector3, to: Vector3) -> Vector3:
	return from.lerp(to, _clearance(from, to - from))


## Lock-on: the camera sits behind the rider on the line to the boss, so both are always ahead.
func _boss_frame(pos: Vector3, dt: float) -> Transform3D:
	var at := _boss.global_position
	var tall: float = _boss.get("height") if "height" in _boss else 2.4
	var vis: Variant = _boss.get("vis")
	if vis is Node3D:
		tall *= (vis as Node3D).scale.y
	var to := Vector3(at.x - pos.x, 0.0, at.z - pos.z)
	if to.length() > 0.8:
		var want := atan2(-to.x, -to.z)
		if _boss_w < 0.05:
			_boss_yaw = _yaw
		_boss_yaw += clampf(angle_difference(_boss_yaw, want) * (1.0 - exp(-9.0 * dt)), -5.0 * dt, 5.0 * dt)
	var yaw := _boss_yaw + _orbit_yaw
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var across := ahead.cross(Vector3.UP) * 0.9
	var points: Array[Vector3] = [at + Vector3.UP * tall, at + across + Vector3.UP * tall * 0.5,
			at - across + Vector3.UP * tall * 0.5, at, pos + Vector3.UP * 1.75]
	var chest := pos + Vector3.UP
	# step back only when the widest lens cannot hold them both from here
	var want_dist := BOSS_DIST
	for d: float in [BOSS_DIST, 6.4, 7.8, 9.4]:
		want_dist = d
		var eye := _reachable(chest, _over_floor(pos - ahead * d + Vector3.UP * BOSS_HEIGHT))
		if _fit(eye, ahead, pos, points, BOSS_FOV, BOSS_HEADROOM).ok:
			break
	_boss_dist = lerpf(_boss_dist, want_dist, 1.0 - exp(-6.0 * dt))
	var eye := _reachable(chest, _over_floor(pos - ahead * _boss_dist + Vector3.UP * BOSS_HEIGHT))
	eye = _over_edge(eye, pos, dt)
	if eye.distance_to(chest) < HERO_MIN:
		eye = _make_room(chest, eye, ahead)
		ahead = _face(eye, pos, ahead, _boss)
	var fit := _fit(eye, ahead, pos, points, BOSS_FOV, BOSS_HEADROOM)
	camera.fov = lerpf(_fov, fit.fov, _boss_w)
	return _aim(eye, ahead, fit.pitch)


## `at`, raised clear of whatever is under it.
func _over_floor(at: Vector3) -> Vector3:
	return Vector3(at.x, maxf(at.y, _floor_y(at) + OVER_FLOOR), at.z)


## A ramp or box between lens and rider hides his legs: rise until his shins show.
func _over_edge(eye: Vector3, pos: Vector3, dt: float) -> Vector3:
	var need := 0.0
	var world := get_world_3d()
	if world != null:
		for up: float in [0.0, 0.5, 1.0, 1.6]:
			need = up
			if _sees(world, eye + Vector3.UP * up, pos + Vector3.UP * 0.45):
				break
	_edge_up = lerpf(_edge_up, need, 1.0 - exp(-7.0 * dt))
	return eye + Vector3.UP * _edge_up * _clearance(eye, Vector3.UP * maxf(_edge_up, 0.01))


## A spot at least HERO_MIN from the rider when something is at their back: higher, or round
## to one side. Keeps `eye` if nowhere is better.
func _make_room(chest: Vector3, eye: Vector3, ahead: Vector3) -> Vector3:
	var best := eye
	var room := eye.distance_to(chest)
	# Never from overhead: a rider seen from above is a dot, and tilting to him cuts the other one's head off.
	for turn_up: Vector2 in [Vector2(0, 0.4), Vector2(0, 0.65), Vector2(0.6, 0.45), Vector2(-0.6, 0.45), Vector2(1.2, 0.45), Vector2(-1.2, 0.45), Vector2(0, 0.85)]:
		var behind := (-ahead).rotated(Vector3.UP, turn_up.x)
		var at := chest + (behind * cos(turn_up.y) + Vector3.UP * sin(turn_up.y)) * (HERO_MIN + 0.05)
		var got := _reachable(chest, _over_floor(at))
		if got.distance_to(chest) > room:
			room = got.distance_to(chest)
			best = got
		if room >= HERO_MIN:
			break
	return best


## From a new perch: look at the rider, leaning toward the other party by no more than 35 degrees.
func _face(eye: Vector3, pos: Vector3, ahead: Vector3, other: Node3D) -> Vector3:
	var to_hero := Vector3(pos.x - eye.x, 0.0, pos.z - eye.z)
	if to_hero.length() < 0.3:
		return ahead
	var facing := to_hero.normalized()
	if other != null:
		var to_other := Vector3(other.global_position.x - eye.x, 0.0, other.global_position.z - eye.z)
		if to_other.length() > 0.3:
			facing = facing.rotated(Vector3.UP, clampf(facing.signed_angle_to(to_other.normalized(), Vector3.UP) * 0.5, -0.6, 0.6))
	return facing


## Last word on every ground shot: if the rider would fall outside the frame, tilt just enough.
func _keep_rider(eye: Vector3, basis: Basis, chest: Vector3, safe: float) -> Basis:
	var to := (chest - eye).normalized()
	var look := -basis.z
	# the safe area is as wide as the picture, not a circle: a rider off to one side of a fight is fine
	var local := basis.inverse() * to
	var t := tan(deg_to_rad(camera.fov) * 0.5) * maxf(-local.z, 0.05)
	var off := Vector2(local.x / (t * 1.6), local.y / t).length() / safe
	var over := look.angle_to(to) * (1.0 - 1.0 / maxf(off, 1.0)) if local.z < 0.0 else look.angle_to(to) - atan(safe * tan(deg_to_rad(camera.fov) * 0.5))
	var axis := look.cross(to)
	if over <= 0.0 or axis.length_squared() < 1e-8:
		return basis
	return Basis(axis.normalized(), over) * basis


## With attackers about: never closer than HERO_MIN, and the nearest one stays on screen.
func _fight_frame(pos: Vector3, eye: Vector3, basis: Basis, dt: float) -> Transform3D:
	var chest := pos + Vector3.UP
	var ahead := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
	var foe: Node3D = _nearest if is_instance_valid(_nearest) else null
	var turn := 0.0
	if foe != null:
		var to := Vector3(foe.global_position.x - pos.x, 0.0, foe.global_position.z - pos.z)
		if to.length() > 1.0:
			var diff := ahead.signed_angle_to(to.normalized(), Vector3.UP)
			turn = signf(diff) * maxf(0.0, absf(diff) - ATTACKER_CONE)
	_keep_yaw += clampf(angle_difference(_keep_yaw, turn) * (1.0 - exp(-6.0 * dt)), -3.5 * dt, 3.5 * dt)
	if absf(_keep_yaw) > 0.001:
		# swing the lens round the rider, then face the new way
		eye = chest + (eye - chest).rotated(Vector3.UP, _keep_yaw)
		ahead = ahead.rotated(Vector3.UP, _keep_yaw).normalized()
		eye = _reachable(chest, eye)
	# Too close (a wall behind): climb around the rider until there is room.
	if eye.distance_to(chest) < minf(HERO_MIN, _reach) - 0.2:
		eye = _make_room(chest, eye, ahead)
		ahead = _face(eye, pos, ahead, foe)
	var points: Array[Vector3] = [pos + Vector3.UP * 1.75]
	if foe != null:
		var tall: float = foe.get("height") if "height" in foe else 1.8
		points.append(foe.global_position + Vector3.UP * tall)
		points.append(foe.global_position + Vector3.UP * 0.4)
	# Keep the chase tilt while everything fits; refit only when someone would be cut off.
	var flat_len := Vector2(basis.z.x, basis.z.z).length()
	var pitch := atan2(-basis.z.y, flat_len)
	points.append(pos)
	eye = _over_floor(eye)
	# Someone tall at arm's length: back off and up a little rather than cut his head off.
	var out := eye - chest
	var want_back := 1.0
	for k: float in [1.0, 1.25, 1.5, 1.8]:
		want_back = k
		var from := _reachable(chest, chest + out * k)
		if _inside(from, ahead, pitch, camera.fov, points) or _fit(from, ahead, pos, points, camera.fov, 0.06).ok:
			break
	_fight_back = lerpf(_fight_back, want_back, 1.0 - exp(-6.0 * dt))
	eye = _over_edge(_reachable(chest, chest + out * _fight_back), pos, dt)
	if not _inside(eye, ahead, pitch, camera.fov, points):
		var fit := _fit(eye, ahead, pos, points, camera.fov, 0.06)
		# whoever is below or behind, the rider stays out of the top of the frame
		var chest_at := chest - eye
		pitch = maxf(fit.pitch, atan2(chest_at.y, maxf(chest_at.dot(ahead), 0.5)) - atan(0.12 * tan(deg_to_rad(fit.fov) * 0.5)))
		camera.fov = fit.fov
	return _aim(eye, ahead, pitch)


func _inside(eye: Vector3, ahead: Vector3, pitch: float, fov: float, points: Array[Vector3]) -> bool:
	var frame := _aim(eye, ahead, pitch).affine_inverse()
	var t := tan(deg_to_rad(fov) * 0.5)
	for p in points:
		var local := frame * p
		if local.z > -0.3 or absf(local.y / -local.z) > t * 0.95 or absf(local.x / -local.z) > t * 1.6:
			return false
	return true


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
		_orbit_vel = Vector2.ZERO
		_orbit_yaw = wrapf(_orbit_yaw - moved.x * sens, -PI, PI)
		_orbit_pitch = clampf(_orbit_pitch + moved.y * sens * inv * 0.6, -0.45, 0.8)
	else:
		_orbit_idle += dt
		if _orbit_idle > RECENTRE_AFTER and _last_spd > 1.5:
			var turn := _damp(_orbit_yaw, 0.0, _orbit_vel.x, RECENTRE_TIME, dt)
			var tilt := _damp(_orbit_pitch, 0.0, _orbit_vel.y, RECENTRE_TIME, dt)
			_orbit_yaw = turn.x
			_orbit_pitch = tilt.x
			_orbit_vel = Vector2(turn.y, tilt.y)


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
