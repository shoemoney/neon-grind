class_name Combat
extends Node
## Board-bash, coin blaster, enemy tracers, heat and the Nova police response.

const U := preload("ai_util.gd")
const DroneT := preload("drone.gd")
const CarT := preload("car.gd")
const Fx := preload("fx.gd")
const Blaster := preload("res://assets/models/blaster/blaster.gd")
const Recoil := preload("recoil.gd")
const BASH_RADIUS := 1.75 ## from the skater to the near side of a body: the length of a swung board
const COIN_SPEED := 45.0
const RANGE := 30.0
## per heat level: enforcers, drones, cruisers, gunships
const RESPONSE := [[0, 0, 0, 0], [2, 0, 0, 0], [2, 1, 0, 0], [2, 1, 2, 0], [4, 2, 2, 0], [4, 2, 2, 1]]

var aim_target: Node3D
## For the HUD's off-screen arrows: {pos: Vector3, urgency: 0..1, kind: String}, attackers first.
var threats: Array[Dictionary] = []
var ammo := 12
var max_ammo := 12
var crowd: Node3D
var traffic: Node3D
var unseen_t := 0.0
var police_enabled := true
var _player: Node3D
var _coins: Array = []
var _tracers: Array = []
var _recharge := 0.0
var _spawn_t := 0.0
var _scan_t := 0.0
var _heat_music := false
var _cop_car_cool := 0.0
var _finish_ms := -100000
var _manual_t := 0.0
var _immune := 0.0
var _was_down := false
var chain := 0 ## takedowns in the current Rampage
var _chain_ms := -10000
var _ground_t := 0.0
var _grounded := false
var _hurt: Dictionary = {}
const PARRY_REACH := 3.6
const CONTACT := 0.115 ## the arm needs this long from the button to the blow (rider_visual.gd): nobody is hit before it is there
const SWING_TIME := 0.3 ## how long a bash stays live after the button
const LUNGE := 5.5 ## a swing steers onto somebody this far ahead
const CARVE := 4.5 ## radians a second the board comes round to him: a turn he rides, never a slide across
const PULL := 1.5 ## metres a man is drawn to the fist at most; the rest of the way has to be ridden
const ARM := 0.92 ## between their chests when the fist lands: a straight arm
var _swing_left := 0.0
var _nearer := Vector3.ZERO ## how much closer than an arm's length the man has to stand for this blow
var _pull := 0.0 ## what is left of PULL for this blow
var _swing_speed := 0.0
var strike := "light" ## light | heavy | air: what the live swing is, for the rider's pose
var _chain_n := 0 ## swings in a row; every third is heavy
var _swing_ms := -10000
var _swing_hit: Dictionary = {}
var _marked: Array[Actor] = [] ## in reach when the button went down: the blow finds them although everybody is moving
var _wait := 0.0 ## until the arm is there
var _trailed := false
var _hold := 0.0 ## seconds the live combo is kept open by the fight
var _streak := 0
var _stop_ms := -10000
var _streak_ms := -100000


func _ready() -> void:
	add_to_group("combat")
	G.player_down.connect(_on_player_down)
	for i in 24:
		_coins.append(_bolt(_coin_visual(), true))
	for i in 32:
		_tracers.append(_bolt(_tracer_visual(), false))


## A small spinning $ coin on a thin blue streak.
func _coin_visual() -> Node3D:
	return Fx.coin_visual()



func _tracer_visual() -> Node3D:
	return Fx.tracer_visual(U.MAGENTA)



func _bolt(vis: Node3D, coin: bool) -> Dictionary:
	vis.visible = false
	vis.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	add_child(vis)
	return {"node": vis, "vel": Vector3.ZERO, "life": 0.0, "damage": 0.0, "coin": coin, "target": null}


func _free_bolt(pool: Array) -> Dictionary:
	for b: Dictionary in pool:
		if b.life <= 0.0:
			return b
	return {}


func _launch(b: Dictionary, from: Vector3, dir: Vector3, speed: float, damage: float, life: float) -> void:
	var n: Node3D = b.node
	b.vel = dir * speed
	b.damage = damage
	b.life = life
	n.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT), from)
	n.reset_physics_interpolation()
	n.visible = true


func fire_enemy(from: Vector3, to: Vector3, damage: float, speed: float, color: Color, by: String = "") -> void:
	var b := _free_bolt(_tracers)
	if b.is_empty() or from.distance_to(to) < 0.1:
		return
	((b.node as Node3D).get_child(0) as MeshInstance3D).material_override = U.glow(color, 1.4)
	((b.node as Node3D).get_child(1) as MeshInstance3D).material_override = U.glow(Color(color, 0.6), 1.2, true)
	_launch(b, from, (to - from).normalized(), speed, damage, 1.6)
	b["by"] = by
	Fx.muzzle(from, (to - from).normalized(), color)
	U.sfx_at("gunshot", from, -4.0)
	if crowd:
		crowd.call("panic", from, 14.0)


func _bind() -> void:
	if crowd == null or not is_instance_valid(crowd):
		crowd = get_tree().get_first_node_in_group("crowd")
	if traffic == null or not is_instance_valid(traffic):
		traffic = get_tree().get_first_node_in_group("traffic")
	if G.player != _player and is_instance_valid(G.player):
		_player = G.player
		if _player.has_signal("attacked"):
			_player.connect("attacked", do_bash)
		if _player.has_signal("blasted"):
			_player.connect("blasted", do_blast)


func _heading() -> Vector3:
	var h: Variant = _player.get("heading") if _player else null
	var v: Vector3 = h if h is Vector3 else (-_player.global_basis.z if _player else Vector3.FORWARD)
	v.y = 0.0
	return v.normalized() if v.length_squared() > 0.001 else Vector3.FORWARD


## The world holds its breath on every blow that lands, 40 to 80 ms by its weight. In a flurry the later ones are
## shorter, but none goes without: a blow nobody stops for is a blow that missed.
func _stop(seconds: float) -> void:
	var now := U.now_ms()
	Juice.hitstop(seconds if now - _stop_ms > 250 else maxf(0.04, seconds * 0.8))
	_stop_ms = now


## The way to the nearest man a body thrown from here could take with it; zero if nobody stands there.
func _pin_for(who: Actor, fwd: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var bd := 6.0
	for a: Actor in _actors():
		if a == who or not a.alive or not a.hostile or a is DroneT or a.kind == "boss":
			continue
		var to := a.global_position - who.global_position
		if absf(to.y) > 1.5:
			continue
		to.y = 0.0
		var d := to.length()
		if d > 0.8 and d < bd and fwd.angle_to(to) < deg_to_rad(40.0):
			bd = d
			best = to / d
	return best


## Living NPCs plus cars, as coin / bash candidates.
func _actors() -> Array:
	return crowd.get("actors") if crowd else []


func do_bash() -> void:
	_bind()
	if _player == null:
		return
	if _wait > 0.0 and _swing_left > 0.0: # his arm is on its way already: hammering the button does not call it back
		_parries()
		return
	strike = _pick_strike()
	var before := U.player_vel()
	_swing_speed = Vector2(before.x, before.z).length() # the pull towards his man is a help, not a weapon
	U.sfx_at("whoosh", U.player_pos(), 2.0 if strike == "heavy" else 0.0, {"light": 1.15, "heavy": 0.75, "air": 0.95}[strike])
	_swing_left = SWING_TIME
	_swing_hit.clear()
	_wait = CONTACT * (0.75 if strike == "air" else 1.0)
	_trailed = false
	_parries()
	_lunge()
	_marked.assign(_actors().filter(func(a: Actor) -> bool: return _in_reach(a)))
	for a in _marked:
		a.unpair("swung at")
	if crowd:
		crowd.call("dodge_back", U.player_pos(), _heading(), _marked)
	_reach_for(_marked)


var _arm: SkeletonModifier3D ## the hero's own, see recoil.gd
var _goal: Actor ## the one his fist goes for
var hitting := "" ## what of his man the fist is going for: jaw, light (ribs), heavy, air


func _hero_arm() -> SkeletonModifier3D:
	if not is_instance_valid(_arm) or not _arm.is_inside_tree():
		_arm = Recoil.on(U.hero_body()) if U.hero_body() else null
	return _arm


## Where the fist is on him, if he is the one it went for.
func contact(man: Actor) -> Variant:
	if man != _goal or not U.hero_body() or not _hero_arm():
		return null
	var at := man.mark(hitting, U.skin(U.hero_body(), "upper_arm.L", 0.0, 0.0, Vector3.ZERO))
	return at if at.is_finite() else null


## The chrome fist goes for the nearest of them, and arrives when the blow is counted.
func _reach_for(men: Array[Actor]) -> void:
	var arm := _hero_arm()
	var best: Actor = null
	for a in men:
		if not a is DroneT and (best == null or a.global_position.distance_squared_to(U.player_pos()) < best.global_position.distance_squared_to(U.player_pos())):
			best = a
	_goal = best
	var lens := get_viewport().get_camera_3d()
	for a in men: # whoever is about to be hit is the man to look at: the lens rushing in on him must not take him away
		# (only beyond the skater: one between him and the lens has to give way as before)
		if lens == null or a.global_position.distance_to(lens.global_position) > U.player_pos().distance_to(lens.global_position):
			a._seen_until = maxf(a._seen_until, U.clock + 0.6)
	_nearer = Vector3.ZERO
	_pull = PULL
	if arm == null or best == null:
		return
	var how := strike
	var body_ := U.hero_body()
	if how == "light" and best.kind != "boss" and best.mark("jaw", U.player_pos()).y < U.skin(body_, "upper_arm.L", 0.0, 0.0, Vector3.ZERO).y + 0.28:
		how = "jaw" # not over his own head
	if best.kind != "boss" and body_: # he may stand higher or lower than the skater: what is level with his shoulder
		var level := U.skin(body_, "upper_arm.L", 0.0, 0.0, Vector3.ZERO).y
		for spot: String in ["belly", "knee"]:
			if best.mark(how, U.player_pos()).y > level + 0.42:
				how = spot
	hitting = how
	arm.set("follow", 0.45 if strike == "heavy" else 0.2) # through him, not up to him
	var who: WeakRef = weakref(best) # he may be gone before the blow is over
	arm.call("touch", "L", _wait, func() -> Vector3:
		var foe := who.get_ref() as Actor
		if foe == null:
			return Vector3.INF
		var body := U.hero_body()
		if body == null:
			return Vector3.INF
		var from := U.skin(body, "upper_arm.L", 0.0, 0.0, Vector3.ZERO)
		var at := foe.mark(hitting, from)
		if foe.kind != "boss" and _wait > 0.0 and at.distance_to(from) > 0.8: # the ground went up or down on the way: what is nearest now
			for spot: String in ["jaw", "belly", "knee"]:
				var other := foe.mark(spot, from)
				if other.distance_to(from) < at.distance_to(from) - 0.15:
					at = other
					hitting = spot
		return at)


## He looks at whoever is about to hit him, or else at whoever he is about to hit.
func _watch() -> void:
	var arm := _hero_arm()
	if arm == null:
		return
	var at := Vector3.INF
	var near := 36.0
	if U.player_state() in [0, 1] and not is_down():
		for a: Actor in _actors():
			if a.alive and a.hostile and (a == bash_target or a.has_method("winding") and a.call("winding")) and a.global_position.distance_squared_to(U.player_pos()) < near and a.kind != "boss":
				near = a.global_position.distance_squared_to(U.player_pos())
				at = a.global_position + Vector3.UP * a.height * 0.9
	arm.set("gaze", at)
	if at.is_finite():
		arm.set("active", true)


## Keep the fight inside the skater's line: hits, parries and takedowns hold the live combo open.
func hold_combo(seconds: float) -> void:
	_hold = maxf(_hold, seconds)


## Off the ground it is a chop from above. On it, the third swing in a row, or one thrown out of a
## crouch or a boost, is the heavy: slower to earn, wider, and it breaks a guard.
func _pick_strike() -> String:
	var now := U.now_ms()
	_chain_n = _chain_n + 1 if now - _swing_ms < 1100 else 1
	_swing_ms = now
	if U.player_state() == 1:
		return "air"
	var crouch: Variant = _player.get("crouch")
	if _chain_n >= 3 or _player.get("boosting") == true or crouch is float and (crouch as float) > 0.55:
		_chain_n = 0
		return "heavy"
	return "light"


## Whoever he is swinging at: the board carves toward him while the arm is on its way, so a bash at speed connects.
func _lunge() -> void:
	_carve_to = null
	if U.player_state() != 0 or not "velocity" in _player:
		return
	var p := U.player_pos()
	var fwd := _heading()
	var bd := LUNGE
	for a: Actor in _actors():
		if not a.alive or not a.hostile or a is DroneT or a.kind == "boss":
			continue
		var to := a.global_position + a.velocity * 0.12 - p
		if absf(to.y) > 1.5:
			continue
		to.y = 0.0
		var d := to.length()
		if d > 0.6 and d < bd and fwd.angle_to(to) < deg_to_rad(42.0):
			bd = d
			_carve_to = a
	_carve_t = SWING_TIME
	_carve_left = 0.6


var _carve_to: Actor
var _carve_t := 0.0
var _carve_left := 0.0 ## radians the swing may still turn him


## One tick of it. The turn goes through the skater's own carve: the board first, his line after it, and he leans into it.
func _carve(delta: float) -> void:
	_carve_t -= delta
	if _carve_t <= 0.0 or not is_instance_valid(_carve_to) or not _carve_to.alive or U.player_state() != 0:
		_carve_to = null
		return
	var way := _carve_to.global_position + _carve_to.velocity * 0.12 - U.player_pos()
	way.y = 0.0
	if way.length() < 0.5 or _swing_hit.has(_carve_to.get_instance_id()):
		_carve_to = null
		return
	var fwd := _heading()
	var turn := clampf(fwd.signed_angle_to(way, Vector3.UP), -minf(CARVE * delta, _carve_left), minf(CARVE * delta, _carve_left))
	_carve_left -= absf(turn)
	_player.set("heading", fwd.rotated(Vector3.UP, turn))
	var v: Vector3 = _player.get("velocity")
	if "_carve_pending" in _player:
		_player.set("_carve_pending", float(_player.get("_carve_pending")) + turn)
	else:
		v = v.rotated(Vector3.UP, turn)
	# hardly rolling: one push of the foot
	if Vector2(v.x, v.z).length() < 6.0 and way.length() > ARM + 0.4:
		v += fwd * 45.0 * delta
	_player.set("velocity", v)


## "A gold ring means swing now": a swing while a man's blow is on its way turns that blow aside, from any side
## and at any distance it could reach from. Asked before the board hits anybody: head on it used to knock him over
## first, so that a parry only ever worked on somebody behind.
func _parries() -> void:
	for a: Actor in _actors().duplicate():
		if a.alive and a.has_method("gold") and not _swing_hit.has(a.get_instance_id()) and a.call("gold") and a.global_position.distance_to(U.player_pos()) < PARRY_REACH:
			_swing_hit[a.get_instance_id()] = true
			_parry_pays(a)
			a.call("parried")


## The arm is on its way: whoever he picked is drawn to the length of it, so that board and body really meet.
func _wind(delta: float) -> void:
	var left := maxf(_wait, delta)
	_wait -= delta
	if not _trailed and _wait < CONTACT * 0.45 and _marked.is_empty():
		_trailed = true
		Fx.swing(_player, _heading(), strike, _chain_n % 2 == 0)
	var p := U.player_pos()
	var fwd := _heading()
	for a: Variant in _marked:
		if not is_instance_valid(a) or not (a as Actor).alive or a is DroneT or (a as Actor).kind == "boss":
			continue
		var man := a as Actor
		if man != _goal: # one fist, one man; the others stand where they stand
			continue
		var rel := man.global_position - p
		rel.y = 0.0
		# an arm's length off, on the side he is on already
		var off := clampf(fwd.signed_angle_to(rel, Vector3.UP), -0.5, 0.5) if rel.length() > 0.05 else 0.0
		var spot := p + fwd.rotated(Vector3.UP, off) * room_for(man)
		if man == _goal and _hero_arm():
			var miss: Vector3 = _hero_arm().get("miss")
			miss.y = 0.0
			var to_go := Vector2(spot.x - _nearer.x - man.global_position.x, spot.z - _nearer.z - man.global_position.z).length()
			_nearer = (_nearer + miss.limit_length(maxf(0.0, miss.length() - to_go)) * 0.95).limit_length(0.25) # kept, or he would step back as soon as it fits
			spot -= _nearer
		man.caught = U.clock + 0.2
		# he is there when the fist is, however fast the two of them pass each other
		var way := spot + (U.player_vel() * Vector3(1, 0, 1) * delta if _player.is_greater_than(self) else Vector3.ZERO) - man.global_position # has he moved in this tick already?
		way.y = 0.0
		var step_ := (way * delta / left).limit_length(minf(26.0 * delta, _pull))
		_pull -= step_.length()
		if way.length() > 0.04:
			if man.test_move(man.global_transform.translated(Vector3.UP * 0.4), step_):
				man.move_and_collide(step_) # as far as the wall lets him
			else:
				man.global_position += step_
	if strike == "air" and is_instance_valid(_goal) and "velocity" in _player:
		var over := p.y - _goal.global_position.y - 0.45 # down onto him, or there would be a metre of air under the blow
		if over > 0.0 and _goal.kind != "boss" and not _goal is DroneT:
			var v: Vector3 = _player.get("velocity")
			_player.set("velocity", Vector3(v.x, minf(v.y, -minf(over / left, 11.0)), v.z))


## How far apart the two have to stand for a straight arm between their chests: one crouches over his board, the other leans.
func room_for(man: Actor) -> float:
	var way := man.global_position - U.player_pos()
	way.y = 0.0
	way = way.normalized()
	var mine := _lean_of(U.hero_body(), way)
	return maxf(0.78, ARM + mine + _lean_of(man.vis, -way)) + (man.radius - 0.35) * 1.2


func _lean_of(body: Node3D, way: Vector3) -> float:
	var sk: Variant = body.get("skeleton") if body else null
	if not sk is Skeleton3D:
		return 0.0
	var chest := (sk as Skeleton3D).find_bone("chest")
	if chest < 0:
		return 0.0
	return clampf(((sk as Skeleton3D).global_basis * (sk as Skeleton3D).get_bone_global_pose(chest).origin).dot(way), -0.4, 0.45)


## Could the board reach him from here?
func _in_reach(a: Actor) -> bool:
	if not a.alive or a.kind == "ped" or a.kind == "ped2":
		return false
	var airborne := U.player_state() == 1 or _swing_left > 0.0 and strike == "air"
	var rel := a.global_position - U.player_pos()
	var dy := rel.y
	rel.y = 0.0
	if a is DroneT and not airborne and dy > 1.6:
		return false
	var d := rel.length() - a.radius
	# drones hang high: an air bash reaches further up
	if d > BASH_RADIUS + (0.5 if strike == "heavy" else 0.0) + (1.0 if a.kind == "boss" and airborne else 0.0) or dy > ((4.2 if a.kind == "boss" else 3.2) if airborne else 1.3) or dy < (-1.5 if a.kind != "boss" else -2.0):
		return false
	# front arc, widened by 25 degrees of magnetism
	return d <= 0.6 or _heading().angle_to(rel.normalized() if rel.length() > 0.05 else _heading()) <= deg_to_rad(75.0 + 25.0)


## What of the blow moves a man who will keep his feet, or get up again: a step or two, not a flight. The one it beats
## is weighed where he falls (Actor._launch_for).
func felt(impulse: Vector3, damage: float, man: Node) -> Vector3:
	if not man is Actor or (man as Actor).hp <= damage or (man as Actor).kind == "boss":
		return impulse
	return Vector3(impulse.x * 0.55, impulse.y, impulse.z * 0.55)


## One tick of a live swing; nobody is hit twice by it.
func _swing() -> void:
	var p := U.player_pos()
	var fwd := _heading()
	var v := U.player_vel()
	var speed := Vector2(v.x, v.z).length()
	var state := U.player_state()
	var airborne := state == 1 or strike == "air" # as he was when he swung: he may have touched down since
	var hit := 0
	var downed := false
	var men := _actors().duplicate()
	if is_instance_valid(_goal) and _goal in men: # the one the fist is on comes first
		men.erase(_goal)
		men.push_front(_goal)
	elif _marked.is_empty() and _swing_left > 0.06:
		# somebody ran into a blow that was meant for nobody: the arm still has to get to him
		var late: Array[Actor] = []
		late.assign(men.filter(func(a: Actor) -> bool: return not _swing_hit.has(a.get_instance_id()) and not a is DroneT and _in_reach(a)))
		if not late.is_empty():
			_marked = late
			_wait = 0.07
			_reach_for(late)
			return
	for a: Actor in men:
		if _swing_hit.has(a.get_instance_id()) or not _in_reach(a) and not (a in _marked and a.alive and a.global_position.distance_to(p) < (3.4 if a.kind != "boss" else 5.0)):
			continue
		var rel := a.global_position - p
		rel.y = 0.0
		var dir := rel.normalized() if rel.length() > 0.05 else fwd
		var power := maxf(7.0 + speed * 0.55, speed * 0.95 + 3.5)
		# off to the side he already stands on, or the side the board comes from: thrown straight ahead at the
		# skater's own speed, a body stays stuck to the front of him
		var right := fwd.cross(Vector3.UP)
		var lean := dir.dot(right)
		if absf(lean) < 0.15:
			lean = 1.0 if _chain_n % 2 == 0 else -1.0
		var out := (fwd + right * signf(lean) * 0.72).normalized() if speed > 5.0 else (dir + fwd).normalized()
		# a mate standing further on is what he is thrown at
		var mate := _pin_for(a, fwd)
		if mate != Vector3.ZERO:
			out = (mate + right * signf(lean) * 0.12).normalized()
		# speed is the weapon: a push hurts, a cruise drops an ordinary man, a boost nearly anybody
		var damage := minf(22.0 + 3.5 * _swing_speed, 75.0)
		var impulse := out * power + Vector3.UP * (3.0 + speed * 0.1)
		if strike == "heavy":
			damage = clampf(damage * 1.25, 50.0, 90.0)
			power *= 1.35
			impulse = out * power + Vector3.UP * (3.8 + speed * 0.1) # along, not up: weight
		elif strike == "air" and a.kind != "boss" and not a is DroneT:
			# driven down and away: he bounces off the floor instead of sailing
			damage = maxf(damage, 60.0)
			impulse = out * power * 1.15 + Vector3.UP * 1.0
		var was_drone := a is DroneT
		_swing_hit[a.get_instance_id()] = true
		var opening: Variant = a.get("open_t")
		var counter := opening is float and (opening as float) > 0.0
		if counter:
			damage = 100.0
			power = maxf(power, 11.0)
			impulse = out * power + Vector3.UP * 5.0
		if a.has_method("blocks") and a.call("blocks", impulse, "bash"):
			a.take_hit(damage, impulse, "bash")
			_swing_hit[a.get_instance_id()] = true
			_swing_left = 0.0
			if strike == "heavy" and a.has_method("break_guard"):
				a.call("break_guard")
				U.strike("Guard Break", 150)
				hold_combo(2.0)
				Juice.hitstop(0.08)
				continue
			# the board rebounds: you feel the door
			if state == 0 and "velocity" in _player:
				_player.set("velocity", Vector3(v.x, v.y, v.z) * 0.35 - dir * 3.0)
			Juice.hitstop(0.055)
			Juice.shake(0.4)
			Juice.rumble(0.7, 0.3, 0.12)
			continue
		if a == _goal and _hero_arm():
			_hero_arm().call("land")
		a.beside = a != _goal and is_instance_valid(_goal)
		a.take_hit(damage, felt(impulse, damage, a) if a == _goal else impulse, "bash") # whoever stood beside him is knocked clear
		a.beside = false
		if crowd and hit == 0:
			crowd.call("witness", a, impulse)
			crowd.call("stand_clear", a, p, _swing_hit, impulse)
		downed = downed or not a.alive
		if counter:
			U.strike("Counter", 250, strike)
		elif state == 2:
			U.strike("Drive-by", 300, "ride")
		elif state == 4:
			U.strike("Wall Slam", 350, "ride")
		elif airborne:
			U.strike("Board to Death", 260 if not was_drone else 350, "air")
		else:
			if strike == "heavy":
				U.strike("Heavy Bash" if a.alive else "Haymaker", 190 if a.alive else 270, "heavy")
			else:
				U.strike("Bash" if a.alive else "Takedown", 110 if a.alive else 180, "light")
		hit += 1
	if traffic:
		for c: CarT in traffic.get("cars"):
			if _swing_hit.has(c.get_instance_id()):
				continue
			var local := c.global_transform.affine_inverse() * (p + fwd)
			if absf(local.x) < c.size.x * 0.5 + 1.0 and absf(local.z) < c.half_length() + 1.0 and local.y < c.size.y + 0.5:
				_swing_hit[c.get_instance_id()] = true
				c.take_hit(20.0, fwd * (9.0 + speed), "bash")
				hit += 1
	for n: Node in get_tree().get_nodes_in_group("bashable"):
		var post := n as Node3D
		var off := post.global_position - p
		if absf(off.y) < 1.5 and Vector2(off.x, off.z).length() < BASH_RADIUS + 0.5 and fwd.dot(Vector3(off.x, 0, off.z).normalized()) > -0.2 and post.call("bash", p, fwd):
			hit += 1
	if hit > 0 and speed > 6.0 and state == 0 and "velocity" in _player:
		# drive through them: the bodies give, the skater does not slow
		var keep: Vector3 = _player.get("velocity")
		if keep.length() < 16.0:
			_player.set("velocity", keep + fwd * 1.2)
	if hit > 0:
		# board slap layered over the thud
		# the deck on the ground, the chrome arm everywhere else
		U.sfx_at("board_clang" if state == 0 else "punch_arm", p, 1.0)
		hold_combo(2.4 if downed else 1.5)
		if strike == "air":
			U.burst(p + fwd * 1.2 + Vector3.DOWN * 0.3, "land")
		Fx.no_trail()
		_stop(0.08 if strike in ["heavy", "air"] else (0.075 if downed else 0.05))
		Juice.shake(0.5 if downed else 0.35)
		Juice.kick_fov(3.0)
		Juice.rumble(0.4, 0.8, 0.12)


func do_blast() -> void:
	_bind()
	if _player == null:
		return
	if ammo <= 0:
		U.sfx("ui_back", -6.0)
		return
	_pick_target()
	var from := U.player_pos() + Vector3.UP * 1.25 + _heading() * 0.5
	var dir := _heading()
	if is_instance_valid(aim_target):
		var at: Vector3 = _aim_point(aim_target)
		var tv: Variant = aim_target.get("velocity")
		if tv is Vector3:
			at += (tv as Vector3) * (from.distance_to(at) / COIN_SPEED)
		dir = (at - from).normalized()
	elif G.camera:
		var f := -G.camera.global_basis.z
		f.y = clampf(f.y, -0.1, 0.4)
		dir = f.normalized()
	ammo -= 1
	var shots := 3 if G.upgrade("blaster") >= 2 else 1
	for i in shots:
		var b := _free_bolt(_coins)
		if b.is_empty():
			break
		var spread := 0.0 if shots == 1 else (i - 1) * 0.09
		_launch(b, from, dir.rotated(Vector3.UP, spread), COIN_SPEED, 14.0 * (1.0 + 0.15 * G.upgrade("blaster")), RANGE / COIN_SPEED * 1.2)
		b.target = aim_target
	U.sfx_at("coin_shot", from)
	Fx.muzzle(Blaster.muzzle(from), dir, U.GOLD, true)
	Juice.shake(0.06)


func _aim_point(n: Node3D) -> Vector3:
	if n.has_method("aim_point"):
		return n.call("aim_point")
	return n.global_position + Vector3.UP * 0.8


## Soft auto aim: inside a 25 degree cone and 30 m, the one nearest the screen centre.
func _pick_target() -> void:
	aim_target = null
	if _player == null:
		return
	var p := U.player_pos() + Vector3.UP * 1.25
	var fwd := _heading()
	if G.camera:
		fwd = -G.camera.global_basis.z
	var flat := Vector3(fwd.x, 0, fwd.z).normalized()
	var best := deg_to_rad(25.0)
	for a: Actor in _actors():
		if not a.alive or not a.hostile:
			continue
		var to := a.aim_point() - p
		if to.length() > RANGE:
			continue
		var ang := flat.angle_to(Vector3(to.x, 0, to.z))
		if ang < best:
			best = ang
			aim_target = a
	if aim_target == null and traffic:
		best = deg_to_rad(10.0)
		for c: CarT in traffic.get("cars"):
			var to := c.global_position - p
			var ang := flat.angle_to(Vector3(to.x, 0, to.z))
			if not c.wreck and to.length() < RANGE and ang < best:
				best = ang
				aim_target = c


func _physics_process(delta: float) -> void:
	_bind()
	_track_down(delta)
	_watch()
	_swing_left -= delta
	if _swing_left > 0.0 and _player and not is_down():
		_parries()
		if _carve_to:
			_carve(delta)
		if _wait > 0.0:
			_wind(delta)
		else:
			_swing()
	_hold_combo(delta)
	for b: Dictionary in _coins:
		if b.life > 0.0:
			_step_coin(b, delta)
	for b: Dictionary in _tracers:
		if b.life > 0.0:
			_step_tracer(b, delta)


func _hold_combo(delta: float) -> void:
	_hold = maxf(0.0, _hold - delta)
	if _hold <= 0.0 or not is_instance_valid(_player):
		return
	var t := _player.get_node_or_null("Tricks")
	if t and "grace" in t and t.has_method("active") and t.call("active"):
		t.set("grace", maxf(float(t.get("grace")), _hold))


func _end(b: Dictionary) -> void:
	b.life = 0.0
	b.target = null
	(b.node as Node3D).visible = false


func _wall(a: Vector3, z: Vector3) -> Dictionary:
	var n: Node3D = _coins[0].node
	var q := PhysicsRayQueryParameters3D.create(a, z, 1)
	return n.get_world_3d().direct_space_state.intersect_ray(q)


func _step_coin(b: Dictionary, delta: float) -> void:
	var n: Node3D = b.node
	var a := n.global_position
	b.life -= delta
	var vel: Vector3 = b.vel
	var t: Variant = b.target
	if is_instance_valid(t) and (t as Node3D).get("alive") != false:
		var want: Vector3 = (_aim_point(t) - a).normalized()
		vel = vel.normalized().slerp(want, minf(1.0, 6.0 * delta)) * COIN_SPEED
		b.vel = vel
	var z := a + vel * delta
	for actor: Actor in _actors():
		if actor.alive and actor.hostile:
			var c := actor.aim_point()
			var r := actor.radius + (0.45 if actor.kind != "boss" else 1.1)
			if Geometry3D.get_closest_point_to_segment(c, a, z).distance_to(c) < r:
				actor.take_hit(b.damage, vel.normalized() * 8.0, "coin")
				_end(b)
				return
	if traffic:
		for car: CarT in traffic.get("cars"):
			if car.global_position.distance_squared_to(z) < 16.0:
				var local := car.global_transform.affine_inverse() * z
				if absf(local.x) < car.size.x * 0.5 and absf(local.z) < car.half_length() and local.y > 0.0 and local.y < car.size.y:
					car.take_hit(b.damage, vel.normalized() * 8.0, "coin")
					_end(b)
					return
	var w := _wall(a, z)
	if not w.is_empty():
		Fx.ricochet(w.position, w.normal, vel)
		_end(b)
		return
	n.global_position = z
	(n.get_node("Coin") as Node3D).rotate_y(delta * 22.0)
	if b.life <= 0.0:
		_end(b)


func _step_tracer(b: Dictionary, delta: float) -> void:
	var n: Node3D = b.node
	var a := n.global_position
	b.life -= delta
	var z: Vector3 = a + (b.vel as Vector3) * delta
	if is_instance_valid(G.player):
		var c := U.player_pos() + Vector3.UP * 0.9
		if Geometry3D.get_closest_point_to_segment(c, a, z).distance_to(c) < 0.55:
			hurt(b.damage, a - (b.vel as Vector3).normalized(), "shot", b.get("by", ""))
			U.burst(c, "ricochet")
			U.sfx_at("bullet_hit", c)
			_end(b)
			return
	var hit := _wall(a, z)
	if not hit.is_empty():
		Fx.wall_hit(hit.position, hit.normal)
		U.sfx_at("bullet_hit", z, -6.0)
		_end(b)
		return
	n.global_position = z
	# a bolt passing the lens is a spark, not a ball across the picture
	if G.camera:
		n.scale = Vector3.ONE * clampf(G.camera.global_position.distance_to(z) / 7.0, 0.12, 1.0)
	if b.life <= 0.0:
		_end(b)


func on_actor_down(a: Actor, source: String) -> void:
	if source != "despawn" and a.hostile:
		U.knockout()
		_rampage()
		var now := U.now_ms()
		_streak = _streak + 1 if now - _streak_ms < 15000 else 1
		_streak_ms = now
		hold_combo(2.4)
		if source == "coin":
			U.strike("Paid Out", 120, "coin")
		elif source == "pin":
			U.strike("Bowled Over", 150)
	if a.kind == "thug":
		var witnesses := false
		for o: Actor in _actors():
			if (o.kind == "ped" or o.kind == "ped2" or o.kind == "enforcer") and o.global_position.distance_to(a.global_position) < 25.0:
				witnesses = true
				break
		if witnesses and a.tag != "boss_wave":
			G.add_heat(0.35)
	elif a.kind == "enforcer" or a.kind == "drone":
		if not _hurt.has(a.get_instance_id()):
			G.add_heat(_assault())
	_hurt.erase(a.get_instance_id())


## First blood on anything Nova wears is a full star.
func _watch_nova() -> void:
	for a: Actor in _actors():
		if (a.kind == "enforcer" or a.kind == "drone") and a.hp < a.max_hp and not _hurt.has(a.get_instance_id()):
			_hurt[a.get_instance_id()] = true
			G.add_heat(_assault())


## A star for each one he touches, up to the third. After that they are already coming with all they have, and
## shooting down the drone on his tail is part of getting away.
func _assault() -> float:
	return 1.0 if G.heat < 3.0 else 0.34


## Is somebody after him, close by? For the skater: a wall in a brawl is a stumble.
func brawling() -> bool:
	return _actors().any(func(a: Actor) -> bool: return a.alive and a.hostile and (a.kind == "boss" or a.has_method("winding") and int(a.get("mode")) != 0) and a.global_position.distance_squared_to(U.player_pos()) < 81.0)


func since_swing() -> float:
	return (U.now_ms() - _swing_ms) / 1000.0


const IMMUNE_AFTER_DOWN := 1.0 ## as long as the warning of the man who has waited for him (crowd.gd _greet)


func is_down() -> bool:
	return U.player_state() == 6


func can_hurt() -> bool:
	return _immune <= 0.0 and not is_down()


## Was this from one of the crew that just hangs about its yard (the half pipe stands in it)? Police, raids and jobs are not.
func _of_the_yard(from: Vector3) -> bool:
	return _actors().any(func(a: Node3D) -> bool: return a.get("tag") == "ambient" and a.global_position.distance_to(from) < 2.0)


## Fairness: a melee blow staggers and costs health; it only knocks him off the board when he is
## slow (under 5 m/s) or the hitter is heavy. Nothing lands while he is down or just back up.
func hurt(damage: float, from: Vector3, kind: String = "heavy", by: String = "") -> bool:
	if not can_hurt() or LegendLines.on_the_pipe and _of_the_yard(from):
		return false
	var v := U.player_vel()
	var amount := damage
	# the skater bails at 10 and above; a "light" blow only rocks him
	if kind == "melee":
		amount = maxf(damage, 10.0) if Vector2(v.x, v.z).length() < 5.0 else minf(damage, 9.5)
	elif kind == "heavy":
		amount = maxf(damage, 10.0)
	G.set("last_hit_by", by)
	G.damage_player(amount, from)
	return true


## Takedowns within 4 s of each other without setting the wheels down stack a Rampage, x2 to x4.
func _rampage() -> void:
	var now := U.now_ms()
	chain = chain + 1 if now - _chain_ms <= 4000 and not _grounded and chain > 0 else 1
	_chain_ms = now
	_grounded = false
	if chain >= 2:
		var tier := mini(chain, 4)
		U.strike("Rampage x%d" % tier, 50 * tier)
		G.add_special(0.08 * tier)
		U.sfx("rampage_%d" % tier)
		Juice.kick_fov(2.0 * tier)


## A blow met by the skater's own swing is turned aside.
func try_parry(attacker: Node3D) -> bool:
	if _player == null or attacker.global_position.distance_to(U.player_pos()) > PARRY_REACH:
		return false
	var swing: Variant = _player.get("attacking_t")
	if not (swing is float and (swing as float) > 0.0):
		return false
	_parry_pays(attacker)
	return true


func _parry_pays(attacker: Node3D) -> void:
	U.strike("Parry", 150)
	hold_combo(2.0)
	G.add_special(0.08)
	# chrome on iron: his forearm is there in the frame that holds
	var arm := _hero_arm()
	if arm and attacker.has_method("iron_at") and (attacker.call("iron_at") as Vector3).distance_to(U.player_pos() + Vector3.UP * 1.2) < 1.15:
		hitting = "iron"
		var who: WeakRef = weakref(attacker) # he may be gone before the arm is down again
		arm.call("touch", "L", 0.0, func() -> Vector3: return who.get_ref().call("iron_at") if who.get_ref() else Vector3.INF)
	Juice.hitstop(0.07)
	Juice.shake(0.3)
	U.sfx_at("board_clang", attacker.global_position)


func _track_down(delta: float) -> void:
	var state := U.player_state()
	_ground_t = _ground_t + delta if state == 0 or state == 6 else 0.0
	if _ground_t > 0.15:
		_grounded = true
	var down := is_down()
	if _was_down and not down:
		_immune = IMMUNE_AFTER_DOWN
		var voss: Variant = crowd.call("boss") if crowd else null
		if voss is Actor: # he gives him no such warning
			_immune = float((voss as Actor).call("mercy"))
	_was_down = down
	_immune = maxf(0.0, _immune - delta)


## A perfectly timed ollie or manual makes the swing go by.
func try_matador(attacker: Node3D) -> bool:
	if _player == null:
		return false
	var state := U.player_state()
	var air: Variant = _player.get("air_time")
	var ollie := state == 1 and air is float and (air as float) < 0.45
	var manual := state == 3 and _manual_t < 0.45
	if not ollie and not manual:
		return false
	if attacker.global_position.distance_to(U.player_pos()) > 4.0:
		return false
	U.strike("Matador", 300)
	hold_combo(2.0)
	G.toast.emit("MATADOR", "good")
	G.add_special(0.12)
	U.sfx("special_ready")
	slowmo(0.35, 0.4)
	return true


## Real-time slow motion under its own name in Juice, so that Overclock and this never end each other.
## Several may overlap (a Matador inside a finisher): the slowest one running holds, and full speed comes back
## only when the last has run out.
func slowmo(scale: float, seconds: float) -> void:
	_slow_n += 1
	var id := _slow_n
	_slows[id] = scale
	Juice.set_slow(_slows.values().min(), "combat")
	await get_tree().create_timer(seconds, true, false, true).timeout
	_slows.erase(id)
	Juice.set_slow(1.0 if _slows.is_empty() else float(_slows.values().min()), "combat")


## Last of a crew: he goes far and low, in slow motion, seen from the side, at most every 8 s.
func finisher(victim: Node3D) -> void:
	var now := U.now_ms()
	if now - _finish_ms < 8000 or _player == null or _streak < 2:
		return
	# Voss is watching: his crew gets no curtain call, and the camera stays on the fight
	if crowd and crowd.call("boss"):
		return
	_finish_ms = now
	U.strike("Lights Out", 550)
	G.add_special(0.2)
	var blow := victim.global_position - U.player_pos()
	blow.y = 0.0
	blow = blow.normalized() if blow.length() > 0.2 else _heading()
	# into the open: a man flattened on a wall a metre away is no picture
	var chest := victim.global_position + Vector3.UP * 1.3
	var open := false
	for deg: float in [0.0, 35.0, -35.0, 70.0, -70.0]:
		var way := blow.rotated(Vector3.UP, deg_to_rad(deg))
		if _wall(chest, chest + way * 5.0).is_empty() and _wall(chest + Vector3.DOWN * 0.9, chest + Vector3.DOWN * 0.9 + way * 5.0).is_empty(): # nor up a ramp
			blow = way
			open = true
			break
	# faster than the skater, and off at once: the two must separate while the camera is on them
	var heavy: bool = (victim as Actor).radius >= 0.5
	victim.set("knock", blow * maxf(9.0, U.player_vel().length() + 4.0) * (0.8 if heavy else 1.0) + Vector3.UP * (1.6 if heavy else 2.2)) # hard, not away: in slow motion a long flight is a man hanging in the air
	victim.set("_freeze", 0.025)
	victim.set("lie", 1.6) # the picture is of him
	Fx.impact(victim.global_position + Vector3.UP * 1.2, blow, U.GOLD, 1.5)
	U.burst(victim.global_position + Vector3.UP * 1.2, "cash")
	Juice.rumble(0.8, 1.0, 0.3)
	U.sfx_at("ko", victim.global_position)
	U.sting("ko")
	slowmo(0.22, 1.0)
	var rig := G.camera.get_parent() if G.camera else null
	if not open or rig == null or not rig.has_method("cinematic"):
		return
	# side on, low, with the hero and the flying body both in frame; only if the view is clear
	var near := victim.global_position.distance_to(U.player_pos()) < 6.0
	var look := victim.global_position + blow * (1.3 if near else 1.8) + Vector3.UP * 1.35
	var right := blow.cross(Vector3.UP).normalized()
	if right.dot(G.camera.global_position - look) < 0.0:
		right = -right
	for side: Vector3 in [right, -right]:
		var from := look + side * 3.3 + blow * 1.1 + Vector3.DOWN * 0.65
		if _wall(look, from).is_empty() and _wall(U.player_pos() + Vector3.UP, from).is_empty():
			rig.call("cinematic", from, look, 0.9)
			return


func _process(delta: float) -> void:
	_bind()
	_manual_t = _manual_t + delta if U.player_state() == 3 else 0.0
	max_ammo = 12 + 3 * G.upgrade("blaster")
	# grinding throws sparks into the blaster
	_recharge += delta * (4.0 if U.player_state() == 2 else 1.0)
	if _recharge >= 0.9:
		_recharge = 0.0
		ammo = mini(max_ammo, ammo + 1)
	ammo = mini(ammo, max_ammo)
	if aim_target != null and (not is_instance_valid(aim_target) or aim_target.get("alive") == false):
		aim_target = null
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.1
		_pick_target()
		_watch_nova()
		_list_threats()
		_mark_target()
	police_update(delta)


var _slows: Dictionary = {} ## slow motions still running: number -> pace
var _slow_n := 0
var bash_target: Node3D ## the man the next swing will find


## One man at a time wears the blue line: the nearest in front of the board, close enough to be hit.
func _mark_target() -> void:
	var best: Actor = null
	var bd := LUNGE + 0.6
	var p := U.player_pos()
	var fwd := _heading()
	if not is_down():
		for a: Actor in _actors():
			if not a.alive or not a.hostile or not "aimed_at" in a:
				continue
			var to := a.global_position - p
			if absf(to.y) > 2.2:
				continue
			to.y = 0.0
			# the one already marked is kept unless another is plainly nearer
			var d := to.length() - (0.5 if a == bash_target else 0.0)
			if d < bd and fwd.angle_to(to) < deg_to_rad(60.0):
				bd = d
				best = a
	if is_instance_valid(bash_target) and bash_target != best:
		bash_target.set("aimed_at", false)
	bash_target = best
	if best:
		best.set("aimed_at", true)


## Only what the player cannot see and is about to land: two arrows at most.
func _list_threats() -> void:
	threats.clear()
	var p := U.player_pos()
	for a: Actor in _actors():
		if not a.alive or not a.hostile or not a.has_method("winding") or not a.call("winding"):
			continue
		if a.global_position.distance_to(p) > 30.0 or (G.camera and G.camera.is_position_in_frustum(a.aim_point())):
			continue
		threats.append({"pos": a.aim_point(), "urgency": a.call("urgency"), "kind": a.kind})
	threats.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.urgency > y.urgency)
	if threats.size() > 2:
		threats.resize(2)


func _police() -> Array:
	return _actors().filter(func(a: Actor) -> bool: return a.alive and a.tag == "police")


const FORGET := 1.2 ## seconds out of sight until they no longer know where he went
const GRACE := 3.0 ## and until the stars begin to go
const ARRIVE := 20.0 ## how long the first ones have to find him at all
const COOL := 0.25 ## stars a second after that: three are gone in about eleven seconds
const REINFORCE := 6.0 ## seconds between replacements once the first response is on the street
var _sent := 0 ## units sent since the stars last went up
var _sent_level := 0
var _met := false


## 0..1 for the HUD: 0 while somebody sees him, 1 once the stars are emptying. G.heat itself carries the fraction.
func cooling() -> float:
	return clampf(unseen_t / GRACE, 0.0, 1.0) if G.heat > 0.0 and _met else 0.0


## Up on the roofs of Neon Row and down in The Cut they lose him: cars cannot follow, men on the street cannot
## see him, and a drone has to be right on top of him. The terraces of Chrome Heights are high but in the open.
func in_cover() -> bool:
	var p := U.player_pos()
	if p.y < -2.0:
		return true
	if p.y < 4.0 or U.ground_y(_coins[0].node, p + Vector3.UP * 0.5) < 4.0:
		return false
	return not (G.city and G.city.has_method("district_at") and str(G.city.call("district_at", p)) == "Chrome Heights")


func _spots(eye: Vector3, reach: float, p: Vector3, flies: bool) -> bool:
	if eye.distance_to(p) > reach or (not flies and absf(eye.y - p.y - 1.0) > 3.5):
		return false
	return _wall(eye, p + Vector3.UP).is_empty()


## Heat decay, police spawning, sirens and music. Public so tests can step it.
func police_update(delta: float) -> void:
	_bind()
	if crowd == null or not is_instance_valid(G.player):
		return
	var p := U.player_pos()
	var level := int(G.heat)
	if G.get("heat_locked") == true and traffic and (not _police().is_empty() or not (traffic.call("cops") as Array).is_empty()):
		# a duel: nobody else is invited
		crowd.call("clear", "police")
		traffic.call("dismiss_cops")
	var units := _police()
	var cover := in_cover() if level > 0 else false
	U.nova_blind = cover
	var cruisers: Array = traffic.call("cops") if traffic else []
	var seen := false
	var nearest := 999.0
	var drone_near := 999.0
	for u: Actor in units:
		var d := u.global_position.distance_to(p)
		nearest = minf(nearest, d)
		if u.kind == "drone":
			drone_near = minf(drone_near, d)
		var flies := u.kind == "drone"
		seen = seen or _spots(u.aim_point(), (5.0 if cover else 26.0) if flies else (12.0 if cover else 30.0), p, flies)
		if d > (90.0 if not U.nova_lost else 65.0):
			crowd.call("notify_gone", u)
	for c: CarT in cruisers:
		var d := c.global_position.distance_to(p)
		nearest = minf(nearest, d)
		seen = seen or not cover and _spots(c.global_position + Vector3.UP, 25.0, p, false)
	unseen_t = 0.0 if seen else unseen_t + delta
	var was_lost := U.nova_lost
	if level > _sent_level: # reported: they know where it happened, and somebody is on the way
		_sent = 0
		_met = false
		unseen_t = 0.0
	_sent_level = level
	# until the first of them has laid eyes on him there is nothing to slip away from, unless he goes into cover
	# unseen: then all they know is where it happened
	_met = _met or seen or (cover and unseen_t > FORGET)
	var grace := GRACE if _met else ARRIVE
	U.nova_lost = unseen_t > (FORGET if _met else ARRIVE) and G.heat > 0.0
	if not U.nova_lost:
		U.nova_spot = p
	elif not was_lost and G.heat >= 1.0 and not units.is_empty() and G.state == "play":
		G.toast.emit("OUT OF SIGHT: KEEP HIDING", "good")
	if unseen_t > grace and G.heat > 0.0:
		G.add_heat(-COOL * delta)
	level = int(G.heat)
	_siren(level, nearest, drone_near)
	_spawn_t -= delta
	_cop_car_cool -= delta
	if level == 0:
		if G.heat <= 0.0 and (not units.is_empty() or not cruisers.is_empty()):
			crowd.call("clear", "police")
			if traffic:
				traffic.call("dismiss_cops")
		return
	if level < 3 and not cruisers.is_empty() and traffic:
		traffic.call("dismiss_cops")
	# nobody new is sent after a man they cannot find
	if _spawn_t > 0.0 or not police_enabled or (_met and unseen_t > 1.5):
		return
	var want: Array = RESPONSE[level]
	_spawn_t = 1.5 if _sent < int(want[0]) + int(want[1]) + int(want[2]) + int(want[3]) else REINFORCE
	var enforcers := 0
	var drones := 0
	var heavies := 0
	for u: Actor in units:
		if u.kind == "enforcer":
			enforcers += 1
		elif u is DroneT:
			if (u as DroneT).heavy:
				heavies += 1
			else:
				drones += 1
	var at := _spawn_point(p)
	if enforcers < want[0]:
		crowd.call("spawn", "enforcer", at, {"tag": "police", "shield": level >= 4})
	elif drones < want[1]:
		crowd.call("spawn", "drone", at + Vector3.UP * 7.0, {"tag": "police"})
	elif traffic and cruisers.size() < want[2] and _cop_car_cool <= 0.0:
		_cop_car_cool = 6.0
		var road := _road_point(p)
		traffic.call("spawn_cop", road, p - road)
	elif heavies < want[3]:
		crowd.call("spawn", "drone", at + Vector3.UP * 12.0, {"tag": "police", "heavy": true})
	else:
		return
	_sent += 1
	U.sfx_at("siren_blip", at)


## 35 to 60 m away, preferably behind the camera.
func _spawn_point(p: Vector3) -> Vector3:
	var cam_f := -G.camera.global_basis.z if G.camera else _heading()
	var best := p - cam_f * 40.0
	for i in 16:
		var a := randf() * TAU
		var q := p + Vector3(cos(a), 0, sin(a)) * randf_range(35.0, 60.0)
		q.x = clampf(q.x, -160.0, 160.0)
		q.z = clampf(q.z, -160.0, 160.0)
		if (q - p).normalized().dot(cam_f) < 0.3 and q.distance_to(p) > 30.0:
			# they come by the street: nobody turns up on a roof or down in The Cut with him
			var floor_ := U.ground_y(_coins[0].node, Vector3(q.x, 30.0, q.z))
			best = q
			if floor_ > -1.0 and floor_ < 3.5:
				break
	best.y = U.ground_y(_coins[0].node, best + Vector3.UP * 3.0) + 0.1
	return best


func _road_point(p: Vector3) -> Vector3:
	var v: Variant = G.city.get("lanes") if G.city else null
	if v is Array and not (v as Array).is_empty():
		for i in 24:
			var r: Rail = (v as Array).pick_random()
			var q := r.sample(randf() * r.length)
			var d := q.distance_to(p)
			if d > 35.0 and d < 70.0:
				return q
	return _spawn_point(p)


func _siren(level: int, nearest: float, drone_near: float) -> void:
	U.loop("siren", clampf(1.0 - nearest / 60.0, 0.0, 1.0) * 0.7 if level > 0 else 0.0)
	U.loop("drone_hum", clampf(1.0 - drone_near / 30.0, 0.0, 1.0) * 0.5)
	if crowd and crowd.get("music_lock"):
		_heat_music = false
		return
	if level >= 2 and not _heat_music:
		_heat_music = true
		U.music("chase")
	elif level == 0 and _heat_music:
		_heat_music = false
		U.music("cruise")


func _on_player_down() -> void:
	if G.hp <= 0.0 and G.heat >= 1.0:
		U.sfx("arrest")
	G.add_heat(-G.heat)
	if crowd:
		crowd.call("clear", "police")
	if traffic:
		traffic.call("dismiss_cops")
	for b: Dictionary in _tracers:
		_end(b)
