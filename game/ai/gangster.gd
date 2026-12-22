extends "actor.gd"
## Razorback or Nova enforcer. Loiters with its crew until it spots the skater, then fights its role:
## brawler (2-3 hit combos), pistol (cover, aim, move), rider (drive-by) or brute (charge and pound).

const Gear := preload("gear.gd")
const Debris := preload("debris.gd")

enum { IDLE, ALERT, CHASE, WINDUP, RECOVER, AIM, SHOOT, STAGGER, COVER, CHARGE, POUND }

const CHASE_SPEED := 6.5
const WINDUP_TIME := 0.45
const RIDER_WINDUP := 0.3
const AIM_TIME := 0.7
const POUND_TIME := 0.55
const POUND_RADIUS := 3.6
const PARRY := Color("ffd05a")
const HEAVY := U.HOSTILE
## Where the crew stands around a slow skater, degrees from the way he faces: mostly where he can see them.
const RING := [0.0, 52.0, -52.0, 105.0, -105.0, 165.0]
const RING_R := 3.9
## variant -> [model, accent, scale]
const LOOKS := {
	"": ["brawler", Color("ff2e88"), 1.06],
	"pistol": ["gunner", Color("ff6a30"), 1.02],
	"rider": ["rider", Color("a04dff"), 1.03],
	"brute": ["brute", Color("ff2e4e"), 1.2],
}
## Where each crew member holds station around a moving skater: [degrees off his line, metres].
const SLOTS := [[0.0, 4.6], [42.0, 3.9], [-42.0, 3.9], [82.0, 3.3], [-82.0, 3.3], [20.0, 6.5]]
const BARKS: PackedStringArray = ["There he is! Box him in!", "Baldy's in the yard! Cut him off!", "Get that board!", "Left side! Don't let him roll!"]
## strike actions and the second at which each one's clip lands the blow (Poses.CLIPS "lead")
const COMBOS := {"punch": 0.2, "swing_a": 0.4, "swing_b": 0.34, "kick": 0.35}

static var _last_bark := -10000
static var _last_block := -10000
static var _lessons := 0

var mode := IDLE
var mode_t := 0.0
var variant := "" ## "" brawler | pistol | rider | brute
var role := 0 ## 0 straight at him, -1 / 1 flanks
var activity := "lean" ## lean | taunt | spray | talk
var home := Vector3.ZERO
var guard := false
var guard_radius := 14.0
var gunner := false
var shield := false
var shots_left := 0
var cool := 0.0
var aim_at := Vector3.ZERO
var strafe := 1.0
var alert_in := -1.0
var slot := 0
var color := Color("ff2e88")
var mounted := false
var hits_left := 0 ## strikes still coming in the current combo
var strike_at := WINDUP_TIME
var cover_spot := Vector3.INF
var charging := false ## this wind-up leads into a charge
var _charge_dir := Vector3.FORWARD
var _charge_hit := false
var _ring: MeshInstance3D
var _pound_ring: MeshInstance3D
var _move := Vector3.ZERO
var _idle_t := 0.0
var _flash: MeshInstance3D
var _laser: MeshInstance3D
var _shield: Node3D
var _weapon: Node3D
var _board: Node3D
var _marker: MeshInstance3D
var _can: Node3D
var _vault_cool := 0.0
var _swing_name := "swing_a"
var _swung := false
var open_t := 0.0 ## beaten: the next bash drops him whatever its speed
var engage_t := -1.0 ## has a turn and is stepping out of the ring to use it
var _guard: MeshInstance3D
var _hulls: Array[MeshInstance3D] = []
var _hull_hit := 0.0
var _hulls_off := false
var _lane: Node3D ## rider: the line he will ride through; brute: the line he will charge
var _aim_ring: MeshInstance3D ## gunner: the spot he is shooting at
var _guard_hit := 0.0
var _splat := false ## already met a wall in this stagger


func _init() -> void:
	super()
	hostile = true
	gunner = false
	strafe = 1.0 if randf() < 0.5 else -1.0
	_idle_t = randf() * 2.0


func _ready() -> void:
	if variant == "brute":
		radius = 0.5
		height = 2.2
	var look: Array = LOOKS.get(variant, LOOKS[""])
	# every second brawler wears the original thug body: a fifth face in the crew
	if kind == "thug":
		model = "thug" if variant == "" and slot % 2 == 1 else look[0]
	super()
	home = global_position
	var col := U.AMBER if kind == "enforcer" else U.MAGENTA
	_flash = U.mesh_node(U.sphere(0.07), U.glow(U.AMBER, 1.6), self, Vector3(0, height + 0.3, 0))
	_flash.visible = false
	_laser = U.beam(self, U.HOSTILE, 0.022, 1.2)
	# a small wedge instead of a "!" : spotted, without words in the world
	var wedge := CylinderMesh.new()
	wedge.top_radius = 0.16
	wedge.bottom_radius = 0.0
	wedge.height = 0.26
	wedge.radial_segments = 4
	wedge.rings = 0
	_marker = U.mesh_node(wedge, U.glow(col, 1.3), self, Vector3(0, height + 0.5, 0))
	_marker.visible = false
	if kind == "thug":
		color = look[1]
		var size: float = look[2]
		vis.scale = Vector3.ONE * size
		match variant:
			"pistol":
				gunner = true
				_weapon = Gear.pistol(self, vis, color)
			"rider":
				if not U.has_model("rider"):
					Gear.helmet(self, vis, color)
				_weapon = Gear.pipe(self, vis, color)
				_mount()
			"brute":
				_shield = Gear.brute(self, color)
				_guard = _shield.get_node("Guard")
			_:
				_weapon = Gear.pipe(self, vis, color)
		if activity == "spray":
			_can = Gear.can(self, vis)
		_flash.position.y = 1.8 * size + 0.3
		_marker.position.y = 1.8 * size + 0.5
	else:
		color = U.AMBER
	_outline()
	match variant:
		"rider":
			_lane = U.lane(self, PARRY, Vector3.ZERO, Vector3.FORWARD * 5.0, 1.0)
		"brute":
			_lane = U.lane(self, HEAVY, Vector3.ZERO, Vector3.FORWARD * 10.0, 1.7)
	if _lane:
		_lane.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_lane.visible = false
	if gunner or kind == "enforcer":
		_aim_ring = U.arc(self, HEAVY, 0.7)
	# gold can be parried, red has to be dodged
	_ring = U.arc(self, PARRY if variant != "brute" else HEAVY, 1.0)
	_pound_ring = U.arc(self, HEAVY, POUND_RADIUS)
	if shield and not _shield:
		_shield = U.mesh_node(U.box(Vector3(0.75, 1.15, 0.05)), U.glow(Color(U.AMBER, 0.2), 0.9, true), self, Vector3(0, 0.95, -0.55))
	if tag == "warm":
		_rehearse.call_deferred()


## Loading screen: show every telegraph and flash once, so none of them compiles in the first fight.
func _rehearse() -> void:
	set_physics_process(false)
	U.set_arc(_ring, global_position, 0.5)
	U.charge_beam(_laser, muzzle(), muzzle() + Vector3(0, 0, -3), 0.5)
	_flash.visible = true
	_marker.visible = true
	if _lane:
		_lane.global_position = global_position
		_lane.visible = true
	_mark_hit(1.0)
	Fx.impact(global_position + Vector3.UP * 1.5, Vector3.RIGHT, color)
	Fx.swing(self, Vector3.FORWARD, "heavy", false)
	Fx.number(global_position + Vector3.UP * 2.0, "0", Color.WHITE)


static var _hull_mat: ShaderMaterial


## A thin line in his role's colour: brawler magenta, gunner orange, rider violet, brute red, Nova amber.
func _outline() -> void:
	if _hull_mat == null:
		_hull_mat = ShaderMaterial.new()
		_hull_mat.shader = preload("shaders/hull.gdshader")
	var sk: Variant = vis.get("skeleton")
	if not sk is Node:
		return
	for n: Node in vis.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.skin == null:
			continue
		mi.material_overlay = _hull_mat
		mi.set_instance_shader_parameter("hull_tint", color)
		_hulls.append(mi)


## A see-through body cannot hide the back of its own outline: drop the line while he fades.
func _set_fade(t: float) -> void:
	super(t)
	# only when it changes: look/characters.gd also takes the line off a body it is dissolving
	var hide_ := t >= 0.02
	if hide_ == _hulls_off:
		return
	_hulls_off = hide_
	for mi in _hulls:
		if is_instance_valid(mi):
			mi.material_overlay = null if hide_ else _hull_mat


func _mark_hit(t: float) -> void:
	_hull_hit = t
	for mi in _hulls:
		mi.set_instance_shader_parameter("hull_hit", t)


func _process(delta: float) -> void:
	super(delta)
	if _hull_hit > 0.0:
		_mark_hit(maxf(0.0, _hull_hit - delta * 2.2))


## A heavy blow on the shield: it swings wide and so does he.
func break_guard() -> void:
	_guard_hit = 1.0
	_whiff()
	U.sfx_at("shield_clang", global_position, 3.0, 0.7)


## Only the rider rides.
func _mount() -> void:
	mounted = true
	_board = Gear.hoverboard(self, color)
	vis.position.y = 0.27
	if vis.has_method("set_pose"):
		vis.call("set_pose", "ride", 1.0)


## A thin arc under anyone about to hurt you; it closes as the blow winds up.
func _threat_ring() -> void:
	var to := U.player_pos() - global_position
	to.y = 0.0
	var lined := _lane != null and (mode == WINDUP and (mounted or charging) or mode == CHARGE)
	if winding() and mode != POUND and not lined and not gunner:
		U.set_arc(_ring, global_position, urgency())
	else:
		_ring.visible = false
	if _lane:
		_lane.visible = lined
		if lined and mode == WINDUP and to.length() > 0.3:
			_lane.global_transform = Transform3D(Basis.looking_at(to.normalized(), Vector3.UP), global_position + Vector3.UP * 0.08)
	if _aim_ring:
		if mode == AIM:
			U.set_arc(_aim_ring, Vector3(aim_at.x, aim_at.y - 0.85, aim_at.z), urgency())
		else:
			_aim_ring.visible = false


func winding() -> bool:
	return alive and (mode == WINDUP or mode == AIM or mode == SHOOT or mode == POUND or mode == CHARGE)


## 0..1: how close this one is to landing something.
func urgency() -> float:
	match mode:
		WINDUP:
			return clampf(mode_t / strike_at, 0.0, 1.0)
		AIM:
			return clampf(mode_t / AIM_TIME, 0.0, 1.0)
		POUND:
			return clampf(mode_t / POUND_TIME, 0.0, 1.0)
		SHOOT, CHARGE:
			return 1.0
		CHASE, ALERT:
			return 0.15
	return 0.0


func _set_mode(m: int) -> void:
	mode = m
	mode_t = 0.0
	engage_t = -1.0
	_flash.visible = m == WINDUP
	if m != STAGGER:
		_splat = false
	_laser.visible = false
	_marker.visible = m == ALERT
	_pound_ring.visible = false
	if m != IDLE and _can:
		_can.visible = false
	if (m == CHASE or m == IDLE or m == STAGGER or m == ALERT or m == COVER) and crowd:
		crowd.call("release_token", self)


## Spotted him: marker, bark, and tell the crew with a little stagger.
func alert(spread: bool) -> void:
	if mode != IDLE:
		return
	_set_mode(ALERT)
	vis.rotation.x = 0.0
	vis.rotation.z = 0.0
	anim("taunt")
	var now := U.now_ms()
	if kind == "thug" and now - _last_bark > 6000:
		_last_bark = now
		G.subtitle.emit("RAZORBACK", BARKS[randi() % BARKS.size()], 1.6)
		U.sfx_at("heat_up", global_position, -6.0, 1.3)
	if spread and crowd:
		crowd.call("alert_crew", self)


func think(dt: float) -> void:
	lod()
	cool = maxf(0.0, cool - dt)
	var p := U.player_pos()
	var to := p - global_position
	var d := Vector2(to.x, to.z).length()
	if mode == COVER:
		return
	# momentum carries through a swing and its recovery
	if mode != WINDUP and mode != RECOVER:
		_move = Vector3.ZERO
	match mode:
		IDLE:
			var see := guard_radius if guard else 22.0
			if d < see and absf(to.y) < 6.0:
				alert(true)
			elif global_position.distance_to(home) > 1.5:
				_move = (home - global_position).normalized() * 1.5
		CHASE:
			if d > (guard_radius * 2.5 if guard else 60.0):
				_set_mode(IDLE)
				return
			if U.player_down_now():
				_back_off(to, d)
			else:
				_plan(p, to, d)
			if crowd:
				var push: Vector3 = crowd.call("separation", self)
				_move += push


func _plan(p: Vector3, to: Vector3, d: float) -> void:
	var dir := Vector3(to.x, 0, to.z).normalized()
	var side := Vector3(-dir.z, 0, dir.x) * strafe
	var pv := U.player_vel()
	pv.y = 0.0
	var speed := pv.length()
	if variant == "brute" and d > 4.0 and d < 11.0 and absf(to.y) < 1.5 and cool <= 0.0 and _token():
		charging = true
		strike_at = 0.6
		hits_left = 1
		_set_mode(WINDUP)
		anim("taunt")
		U.sfx_at("heat_up", global_position, -4.0, 0.6)
		return
	if speed > 3.0 and kind == "thug":
		_pursue(p, pv, speed, d, to)
		return
	if gunner:
		if d > 14.0:
			_move = dir * CHASE_SPEED
		elif d < 6.0:
			_move = -dir * 3.5 + side * 2.0
		else:
			_move = side * 1.8
		if cool <= 0.0 and d > 3.0 and d < 22.0 and _token():
			_aim(p)
		return
	# aim where the skater is going; flankers go wide of that point to close the line
	var lead := p + pv * clampf(d / 12.0, 0.0, 0.9)
	if role != 0 and d > 5.0:
		lead += side * 4.0
	elif mounted:
		# past his shoulder, not through him
		lead += side * 1.1
	var go := lead - global_position
	go.y = 0.0
	var top := CHASE_SPEED
	if mounted:
		top = clampf(speed + 3.5, 9.0, 16.0)
	elif variant == "brute":
		top = 4.2
	if engage_t < 0.0 and d < 9.0 and crowd:
		# hold the ring until it is his turn, then step out of it: one mover among standing men reads
		var face_ := U.player_facing()
		var spot := p + face_.rotated(Vector3.UP, deg_to_rad(RING[slot % RING.size()])) * (RING_R + (0.8 if variant == "brute" else 0.0))
		var gap := spot - global_position
		gap.y = 0.0
		_move = (gap * 2.5).limit_length(top) if gap.length() > 0.4 else Vector3.ZERO
		if cool <= 0.0 and d < 6.0 and absf(to.y) < 1.8 and _token():
			engage_t = 0.0
	if engage_t >= 0.0 or d >= 9.0 or not crowd:
		_move = go.normalized() * top if d > 1.6 else Vector3.ZERO
	if engage_t > 2.5 or engage_t >= 0.0 and d > 9.0:
		engage_t = -1.0
		cool = 0.6
		crowd.call("release_token", self)
	elif cool <= 0.0 and d < (3.2 if mounted else 2.4) and absf(to.y) < 1.8 and _token():
		_start_combo()


## Stay with a moving skater: the rider at matching speed, the rest sprinting to head him off.
func _pursue(p: Vector3, pv: Vector3, speed: float, d: float, to: Vector3) -> void:
	var ahead := pv / speed
	var s: Array = SLOTS[slot % SLOTS.size()]
	var r: float = s[1]
	# every few seconds this one cuts into his line to be smashed (or to hit him)
	var turn := fmod(U.clock + slot * 0.85, 2.6)
	if turn < 0.9 and not gunner and slot % SLOTS.size() < 3:
		r = 1.2
	if gunner:
		r = minf(r + 2.5, 6.5)
	var at := p + ahead.rotated(Vector3.UP, deg_to_rad(s[0])) * r
	var gap := at - global_position
	gap.y = 0.0
	# whoever has dropped back sprints until he is level again
	var late := clampf((gap.length() - 3.0) * 0.6, 0.0, 3.5)
	var top := clampf(speed + 6.0, 9.0, 19.0) if mounted else clampf(speed + 1.5 + late, 6.0, 13.0)
	if variant == "brute":
		top = 7.0
	_move = (pv + gap * 2.6).limit_length(top)
	# hopelessly behind and out of sight: swing round a side street and meet him
	if d > 14.0 and far:
		_cut_off(p, ahead)
	if gunner:
		if cool <= 0.0 and d > 3.0 and d < 20.0 and _token():
			_aim(p)
	elif cool <= 0.0 and d < (3.0 if mounted else 2.4) and absf(to.y) < 1.8 and _token():
		_start_combo()


func _aim(p: Vector3) -> void:
	_set_mode(AIM)
	aim_at = p + Vector3.UP * 0.9
	anim("shoot")


## Brawlers string 2-3 strikes, each timed to its clip's hit frame; riders and brutes swing once.
func _start_combo() -> void:
	charging = false
	# strings are for somebody who stands and fights; a rolling skater gets one good swing
	hits_left = randi_range(2, 3) if variant == "" and kind == "thug" and U.player_vel().length() < 4.0 else 1
	_next_strike(true)


func _next_strike(first: bool) -> void:
	_swing_name = COMBOS.keys()[randi() % COMBOS.size()]
	var lead := RIDER_WINDUP if mounted else WINDUP_TIME
	# the opening blow keeps the full tell; follow-ups come on the clip's own rhythm
	strike_at = maxf(lead, float(COMBOS[_swing_name])) if first else float(COMBOS[_swing_name])
	# somebody the player cannot see owes him a longer warning
	if first and G.camera and not G.camera.is_position_in_frustum(aim_point()):
		strike_at += 0.2
	_swung = false
	_set_mode(WINDUP)
	U.sfx_at("pickup", global_position, -8.0, 0.6 if first else 0.8)


func _cut_off(p: Vector3, ahead: Vector3) -> void:
	var q := p + ahead * randf_range(13.0, 18.0) + Vector3(-ahead.z, 0, ahead.x) * randf_range(-5.0, 5.0)
	q.y = U.ground_y(self, q) + 0.1
	if absf(q.y - p.y) > 2.5:
		return
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.2, q + Vector3.UP * 1.2, 1)
	if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		U.place(self, q)
		Fx.pop(q + Vector3.UP, color)


## Somewhere nearby where a low wall or crate sits between us and the skater, but the head clears it.
func _find_cover() -> Vector3:
	var p := U.player_pos()
	var space := get_world_3d().direct_space_state
	var a0 := randf() * TAU
	for i in 10:
		var r := 3.0 if i < 5 else 6.0
		var a := a0 + i * TAU / 5.0
		var q := global_position + Vector3(cos(a), 0, sin(a)) * r
		if q.distance_to(p) < 5.0:
			continue
		var low := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 0.55, p + Vector3.UP * 0.9, 1)
		var high := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 1.65, p + Vector3.UP * 1.3, 1)
		if not space.intersect_ray(low).is_empty() and space.intersect_ray(high).is_empty():
			return q
	return Vector3.INF


func _back_off(to: Vector3, d: float) -> void:
	_move = -Vector3(to.x, 0, to.z).normalized() * 3.5 if d < 6.0 else Vector3.ZERO


func _token() -> bool:
	return crowd == null or crowd.call("request_token", self, gunner)


func step(delta: float) -> void:
	mode_t += delta
	_vault_cool -= delta
	open_t = maxf(0.0, open_t - delta)
	if engage_t >= 0.0:
		engage_t += delta
	if _guard:
		_show_guard(delta)
	var p := U.player_pos()
	var to := p - global_position
	# he is down: drop the swing and give him room
	if (mode == WINDUP or mode == AIM or mode == SHOOT or mode == CHARGE) and U.player_down_now():
		cool = 1.0
		_set_mode(CHASE)
	if alert_in >= 0.0:
		alert_in -= delta
		if alert_in < 0.0:
			alert(false)
	match mode:
		IDLE:
			_loiter(delta)
			if _move.length() > 0.5:
				face(_move, delta)
		ALERT:
			face(to, delta)
			_marker.rotation.y += delta * 6.0
			if mode_t > 0.55:
				_set_mode(CHASE)
		CHASE:
			face(_move if _move.length() > 2.0 else to, delta)
			if is_on_wall():
				_over_or_around(to)
		WINDUP:
			# start the swing late enough that its contact frame lands on strike_at
			if not charging and not _swung and mode_t >= strike_at - float(COMBOS[_swing_name]):
				_swung = true
				anim(_swing_name)
			if not mounted:
				# brawlers step in with each blow
				var close := Vector3(to.x, 0, to.z)
				_move = close.normalized() * 4.0 if not charging and close.length() > 1.6 else Vector3.ZERO
				# a rolling skater gets a running swing: he keeps up while he winds up
				var pv := U.player_vel()
				pv.y = 0.0
				if not charging and pv.length() > 3.0 and variant != "brute":
					_move = (pv + close.normalized() * (3.0 if close.length() > 1.6 else 0.0)).limit_length(12.0)
			face(to, delta, 8.0)
			# small and steady through the wind-up, then a pop as the parry window opens
			var due := strike_at - mode_t
			_flash.scale = Vector3.ONE * (0.8 + urgency() * 0.5 if due > 0.18 else 2.6 - (0.18 - due) * 6.0)
			if mode_t >= strike_at:
				if charging:
					_charge_dir = Vector3(to.x, 0, to.z).normalized()
					_charge_hit = false
					_set_mode(CHARGE)
					U.sfx_at("boost", global_position, -2.0, 0.7)
				else:
					_strike(to)
		RECOVER:
			if not mounted:
				_move = _move.move_toward(Vector3.ZERO, 14.0 * delta)
			if mode_t > (0.9 if variant == "brute" else 0.45):
				_set_mode(CHASE)
		AIM:
			_move = _shuffle(to)
			# the sight locks for the last 0.25 s, so skating across the line dodges
			if mode_t < AIM_TIME - 0.25:
				aim_at = p + Vector3.UP * 0.9
			face(aim_at - global_position, delta, 14.0)
			U.charge_beam(_laser, muzzle(), aim_at, urgency())
			if mode_t >= AIM_TIME:
				shots_left = 3
				_set_mode(SHOOT)
		SHOOT:
			_move = _shuffle(to)
			if mode_t >= 0.13 or shots_left == 3:
				mode_t = 0.0
				shots_left -= 1
				if crowd:
					var jitter := Vector3(randf_range(-0.25, 0.25), randf_range(-0.15, 0.15), randf_range(-0.25, 0.25))
					crowd.call("enemy_shot", muzzle(), aim_at + jitter, 6.0, 26.0, U.AMBER if kind == "enforcer" else U.MAGENTA, who())
				if shots_left <= 0:
					cool = randf_range(1.8, 3.0)
					_reposition()
		COVER:
			var gap := cover_spot - global_position
			gap.y = 0.0
			if gap.length() > 0.5 and mode_t < 2.0:
				_move = gap.normalized() * CHASE_SPEED
				face(_move, delta)
			else:
				_move = Vector3.ZERO
				face(to, delta, 6.0)
				if vis.has_method("current_action") and vis.call("current_action") == "":
					anim("crouch")
				if cool <= 0.0 and to.length() < 22.0 and _token():
					_aim(p)
			if to.length() < 4.0 or to.length() > 26.0:
				_set_mode(CHASE)
		CHARGE:
			_move = _charge_dir * 11.0
			face(_charge_dir, delta, 20.0)
			if not _charge_hit and Vector2(to.x, to.z).length() < 1.5 and absf(to.y) < 1.6:
				_charge_hit = true
				var combat := get_tree().get_first_node_in_group("combat")
				if not (combat and combat.call("try_matador", self)):
					U.hurt(14.0, global_position, "heavy", who())
			if mode_t > 1.0 or _charge_hit or (mode_t > 0.15 and is_on_wall()):
				_set_mode(POUND)
				anim("kick")
		POUND:
			_move = Vector3.ZERO
			U.set_arc(_pound_ring, global_position, urgency())
			if mode_t >= POUND_TIME:
				_pound(to)
		STAGGER:
			_move = Vector3.ZERO
			if not _splat and is_on_wall() and Vector2(knock.x, knock.z).length() > 3.0 and knock.dot(get_wall_normal()) < 0.0:
				_wall_splat()
				if not alive:
					return
			if mode_t > 0.5:
				_set_mode(CHASE)

	var want := _move
	if mode != IDLE:
		want += camera_steer()
	var grip := 60.0 if mounted or mode == CHARGE else 30.0
	velocity.x = move_toward(velocity.x, want.x + knock.x, grip * delta)
	velocity.z = move_toward(velocity.z, want.z + knock.z, grip * delta)
	velocity.y = -1.0 if is_on_floor() and velocity.y <= 0.0 else velocity.y - GRAVITY * delta
	knock = knock.move_toward(Vector3.ZERO, 25.0 * delta)
	# bodies do not share space with his
	var off := -to
	off.y = 0.0
	var near := off.length()
	if near < radius + 0.45 and near > 0.01 and absf(to.y) < 1.2 and mode != CHARGE:
		global_position += off / near * (radius + 0.45 - near)
	if velocity.x * velocity.x + velocity.z * velocity.z > 0.01 or not is_on_floor():
		move_and_slide()
	# stagger: the body leans away from the blow and eases back
	var k := 1.0 - exp(-10.0 * delta)
	if mode != IDLE and not mounted:
		vis.rotation.x = lerpf(vis.rotation.x, _lean.x, k)
		vis.rotation.z = lerpf(vis.rotation.z, _lean.y, k)
	_lean = _lean.lerp(Vector2.ZERO, 1.0 - exp(-5.0 * delta))
	_threat_ring()
	if mounted:
		_ride(delta)
	elif not far:
		pose_move(Vector2(velocity.x, velocity.z).length(), delta)


## Board tilts with the climb, banks into the turn, and throws a wake.
func _ride(delta: float) -> void:
	var v := Vector2(velocity.x, velocity.z).length()
	var yaw_rate := wrapf(rotation.y - _last_yaw, -PI, PI) / maxf(delta, 0.001)
	_last_yaw = rotation.y
	var bob := sin(U.now_ms() * 0.006 + home.x)
	var k := 1.0 - exp(-7.0 * delta)
	_bank = lerpf(_bank, clampf(yaw_rate * v * 0.02, -0.45, 0.45) + _lean.y, k)
	_board.rotation = Vector3(clampf(v * 0.008, 0.0, 0.12) + _lean.x + bob * 0.02, 0, _bank)
	_board.position.y = 0.2 + bob * 0.025
	vis.rotation.z = _bank
	(_board.get_node("Wake") as GPUParticles3D).emitting = v > 3.0 and not far


var _last_yaw := 0.0
var _bank := 0.0


## His name on the SLAMMED page.
func who() -> String:
	if kind == "enforcer":
		return "Nova Security"
	return "a Razorback " + str({"pistol": "gunner", "rider": "rider", "brute": "brute"}.get(variant, "brawler"))


## Hit a wall while chasing: hop it if it is low, else slide round it.
func _over_or_around(to: Vector3) -> void:
	if not mounted and _vault_cool <= 0.0 and is_on_floor():
		var dir := -global_transform.basis.z
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.3, global_position + Vector3.UP * 1.3 + dir * 1.4, 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			_vault_cool = 1.5
			velocity.y = 7.5
			anim("dodge")
			return
	_move = (_move + Vector3(-to.z, 0, to.x).normalized() * strafe * CHASE_SPEED).limit_length(CHASE_SPEED)
	if randf() < 0.02:
		strafe = -strafe


## Shooting on the move: planted for a standing target, jogging along with a rolling one.
func _shuffle(to: Vector3) -> Vector3:
	var pv := U.player_vel()
	pv.y = 0.0
	if kind != "thug" or pv.length() < 4.0 or to.length() < 6.0:
		return Vector3.ZERO
	return (pv * 0.9).limit_length(9.0)


## After a burst: break for cover, or at least shift sideways.
func _reposition() -> void:
	# no point hiding from someone who is already leaving
	if kind == "thug" and U.player_vel().length() > 4.0:
		_set_mode(CHASE)
		return
	cover_spot = _find_cover() if kind == "thug" else Vector3.INF
	if cover_spot == Vector3.INF:
		var to := U.player_pos() - global_position
		cover_spot = global_position + Vector3(-to.z, 0, to.x).normalized() * strafe * 4.0
		strafe = -strafe
	_set_mode(COVER)


## Alive before the fight: leaning, mouthing off, tagging, talking to a mate.
func _loiter(delta: float) -> void:
	if far:
		return
	_idle_t -= delta
	if activity == "talk" and crowd:
		var mate: Node3D = crowd.call("nearest_mate", self)
		if mate:
			face(mate.global_position - global_position, delta, 5.0)
	if _idle_t > 0.0:
		return
	match activity:
		"spray":
			_idle_t = 0.35
			anim("spray")
			var nozzle := global_position + Vector3.UP * 1.35 - global_transform.basis.z * 0.75
			Fx.pop(nozzle, U.MAGENTA, 0.7)
			if randf() < 0.3:
				U.sfx_at("spray", global_position, -12.0)
		"talk":
			_idle_t = randf_range(2.0, 3.5)
			anim(["talk", "talk", "laugh", "point"][randi() % 4])
		"taunt":
			_idle_t = randf_range(2.0, 3.5)
			anim(["taunt", "taunt", "wave", "dance"][randi() % 4])
		_:
			_idle_t = randf_range(3.0, 5.0)
			anim(["lean", "smoke", "idle_phone", "crossed"][randi() % 4])


## One strike of a combo lands, misses, is dodged or is parried - and each reads differently.
func _strike(to: Vector3) -> void:
	U.sfx_at("whoosh", global_position, -3.0)
	hits_left -= 1
	var fwd := -global_transform.basis.z
	var reach := 3.4 if mounted else 2.8
	var combat := get_tree().get_first_node_in_group("combat")
	var near := Vector2(to.x, to.z).length() <= reach and fwd.dot(Vector3(to.x, 0, to.z).normalized()) >= 0.2 and absf(to.y) < reach
	if near and combat:
		if combat.call("try_matador", self):
			_whiff()
			return
		if combat.call("try_parry", self):
			Fx.impact(global_position + Vector3.UP * 1.2 + fwd * 0.8, -fwd, U.GOLD, 0.8)
			knock = -fwd * 7.0
			_whiff()
			return
	if near:
		U.sfx_at("punch_heavy" if variant == "brute" else "punch_light", U.player_pos())
		if U.hurt(14.0 if variant == "brute" else 8.0, global_position, "heavy" if variant == "brute" else "melee", who()) and crowd:
			crowd.call("landed")
	if hits_left > 0 and Vector2(to.x, to.z).length() < reach + 1.5:
		_next_strike(false)
	else:
		cool = randf_range(1.0, 2.0)
		_set_mode(RECOVER)


## Knocked back into something solid: that hurts too.
func _wall_splat() -> void:
	_splat = true
	var n := get_wall_normal()
	Fx.impact(global_position + Vector3.UP * 1.2 - n * 0.3, n, hit_color(), 0.8)
	U.sfx_at("body_wall", global_position, 2.0)
	Juice.shake(0.2)
	U.strike("Wall Splat", 100)
	knock = Vector3.ZERO
	open_t = 0.9
	mode_t = -0.5
	hp -= 12.0
	if hp <= 0.0:
		die(n * 3.0, "wall")
	else:
		anim("stagger")


func _wall_slam(_force: float) -> void:
	_mark_hit(1.0)


## Beaten: stumble past, wide open.
func _whiff() -> void:
	open_t = 1.5
	hits_left = 0
	cool = randf_range(1.5, 2.5)
	_set_mode(STAGGER)
	mode_t = -0.5
	anim("stagger")


## The brute's ground-pound: a shockwave you jump.
func _pound(to: Vector3) -> void:
	_pound_ring.visible = false
	cool = randf_range(2.5, 3.5)
	_set_mode(RECOVER)
	open_t = 0.9
	Juice.shake(0.45)
	U.sfx_at("land_hard", global_position, 4.0, 0.5)
	for i in 8:
		var a := TAU * i / 8.0
		Fx.debris(global_position + Vector3(cos(a), 0.15, sin(a)) * 1.6, Vector3(cos(a), 0.6, sin(a)), color)
	if Vector2(to.x, to.z).length() < POUND_RADIUS and to.y < 0.6 and to.y > -1.5:
		var combat := get_tree().get_first_node_in_group("combat")
		if not (combat and combat.call("try_matador", self)):
			U.hurt(14.0, global_position, "heavy", who())


## Shield up and lit, or dropped to his side while he can be hit: the silhouette tells you which.
func _show_guard(delta: float) -> void:
	_guard_hit = maxf(0.0, _guard_hit - delta * 2.6)
	var up := 0.0 if open_t > 0.0 or mode == RECOVER else 1.0
	var k := 1.0 - exp(-14.0 * delta)
	_shield.position = _shield.position.lerp(Vector3(0, 1.0, -0.7 + _guard_hit * 0.25) if up > 0.0 else Vector3(-0.75, 0.62, -0.1), k)
	_shield.rotation = _shield.rotation.lerp(Vector3(_guard_hit * 0.25, 0, 0) if up > 0.0 else Vector3(0.2, 1.3, 0.35), k)
	_guard.set_instance_shader_parameter("hit", _guard_hit)
	_guard.set_instance_shader_parameter("up", up)


func muzzle() -> Vector3:
	return global_position + Vector3.UP * 1.35 - global_transform.basis.z * 0.55


## The brute's shield eats anything from the front unless it comes from the air or he is recovering.
func blocks(impulse: Vector3, source: String) -> bool:
	if variant != "brute" or mode == RECOVER or open_t > 0.0 or (source != "bash" and source != "coin"):
		return false
	if source == "bash" and U.player_state() == 1:
		return false
	return (-global_transform.basis.z).dot(Vector3(impulse.x, 0, impulse.z).normalized()) < -0.3


func take_hit(damage: float, impulse: Vector3, source: String) -> void:
	if not alive:
		return
	if blocks(impulse, source):
		var front := global_position + Vector3.UP * 1.2 - global_transform.basis.z * 0.8
		Fx.impact(front, -impulse, Color("9db4ff"), 0.9)
		_guard_hit = 1.0
		U.sfx_at("shield_clang", global_position)
		anim("block")
		knock += Vector3(impulse.x, 0, impulse.z) * 0.12
		# the shield itself says it; the words come twice, ever
		if source == "bash" and _lessons < 2 and U.now_ms() - _last_block > 8000:
			_last_block = U.now_ms()
			_lessons += 1
			G.toast.emit("BLOCKED: GO OVER OR BEHIND", "info")
		if mode == IDLE:
			alert(true)
		return
	if shield and source == "coin" and (-global_transform.basis.z).dot(impulse.normalized()) < -0.4:
		U.burst(muzzle(), "ricochet")
		U.sfx_at("coin_hit", global_position, -4.0, 1.6)
		damage *= 0.15
	_mark_hit(1.0)
	super(damage, impulse, source)
	if alive:
		if mode == IDLE and crowd:
			crowd.call("alert_crew", self)
		_set_mode(STAGGER)
		# a hard swing sometimes sends them stumbling or rolling instead of just flinching
		if source == "bash":
			var roll := randf()
			if roll < 0.3:
				anim("stagger")
				mode_t = -0.6
			elif roll < 0.5:
				anim("tumble")
				mode_t = -0.6


func _on_death(source: String) -> void:
	_flash.visible = false
	_laser.visible = false
	_marker.visible = false
	_ring.visible = false
	_pound_ring.visible = false
	if _lane:
		_lane.visible = false
	if _aim_ring:
		_aim_ring.visible = false
	if _guard:
		_guard.visible = false
		_guard = null
	var throw := Vector3(knock.x, 0, knock.z) * 0.6
	# whatever they were holding comes loose
	if _weapon:
		Debris.fling(_weapon, throw)
		_weapon = null
	if _shield:
		Debris.fling(_shield, throw * 0.7)
		_shield = null
	if _board:
		(_board.get_node("Wake") as GPUParticles3D).emitting = false
		Debris.fling(_board, throw * 1.4 + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)))
		_board = null
		mounted = false
		vis.position.y = 0.0
		U.sfx_at("board_clang", global_position, 2.0, 0.8)
	_meshes.clear()
	if _can:
		_can.visible = false
	if crowd:
		crowd.call("release_token", self)
		crowd.call("alert_crew", self)
	Fx.number(aim_point() + Vector3.UP * 0.5, "KO", Color.WHITE, 1.25)
	U.sfx_at("money", global_position)
	G.add_money(randi_range(15, 35))
	G.add_special(0.08)
