extends "actor.gd"
## Razorback or Nova enforcer. Loiters with its crew until it spots the skater, then fights its role:
## brawler (2-3 hit combos), pistol (cover, aim, move), rider (drive-by) or brute (charge and pound).

const Gear := preload("gear.gd")
const Debris := preload("debris.gd")
const Bottle := preload("bottle.gd")

enum { IDLE, ALERT, CHASE, WINDUP, RECOVER, AIM, SHOOT, STAGGER, COVER, CHARGE, POUND, DOWN }

const CHASE_SPEED := 6.5
const WINDUP_TIME := 0.45
const RIDER_WINDUP := 0.3
const ROOKIE_WINDUP := 1.1 ## a gold ring long enough to read what it is for
const ROOKIE_SPEED := 4.2
const AIM_TIME := 0.7
const POUND_TIME := 0.55
const POUND_RADIUS := 3.0
const PARRY := Color("ffd05a")
const HEAVY := U.HOSTILE
## Where the crew stands around a slow skater, degrees from the way he faces: mostly where he can see them.
## Four stand close, the rest of a big crew waits in a second row behind the gaps (Crowd.seat_ring).
const RING := [0.0, 58.0, -58.0, 116.0, -116.0, 29.0, -29.0, 87.0, -87.0, 145.0, -145.0, 180.0]
const INNER := 5
const RING_R := 4.1
const RING_BACK := 6.2
const CLEAR := 1.2 ## nobody stands closer to the skater than this, measured to his middle
const LANE := 0.95 ## width of the path he will ride or charge along
const LANE_WIDE := 1.5
const WAIT_NEAR := 3.35 ## metres: the nearest a waiting man comes of his own accord
const BEAT_SEEN := 0.45 ## of _surge_t: a mate who steps in waits until it has run down to this
const CORPSE_CLEAR := 1.5 ## metres either side of the line a corpse does not stay
const SPACE := 2.3 ## metres at least between two men who wait
const LANE_FREE := 1.3 ## and between a waiting man and the line from the skater to whoever has the turn
const ACTS: PackedStringArray = ["circle", "inout", "call", "feint"] ## what a waiting man does, each in his own time
const RING_AFTER := 0.35 ## share of the wind-up before the ring shows
const SIGHT := 1.8 ## the sight shows which way he points, the ring on the ground where it ends
const LAST := 0.35 ## a path or a sight is painted this long before the blow, no longer: until then the sign over his head says it
const SEEN_COMING := 0.55 ## seconds at least from the first sign of who is next to his opening blow
const SHOULDERS := 0.9 ## metres from middle to middle that two men on their feet keep, whatever they are about
const APART := 0.15 ## air between two bodies, on top of their radii: nearer than this they are moved apart (_apart)
const GUARD_HELD := 0.35 ## seconds the iron stays up after his turn
const LEAP_GAP := 0.22 ## seconds at least between two of them taking off
const PAL_AT := 1.35 ## metres apart two men stand who are about to have at each other
const PAL_REST := 6.0 ## seconds before the same man is up for another
const ARRESTED_FOR := 6.0 ## seconds the cuffed man lies there before he is gone
const DIM := 1.2 ## how far down the others are turned meanwhile (shaders/dim.gdshader)
const REACH := U.BLUE ## outline of the man the next bash will find
## variant -> [model, accent, scale]
const LOOKS := {
	"": ["brawler", Color("ff2e88"), 1.06],
	"pistol": ["gunner", Color("ff6a30"), 1.02],
	"rider": ["rider", Color("a04dff"), 1.03],
	"brute": ["brute", Color("ff2e4e"), 1.2],
}
## Where each crew member holds station around a moving skater: [degrees off his line, metres].
const SLOTS := [[0.0, 5.0], [40.0, 4.2], [-40.0, 4.2], [80.0, 3.6], [-80.0, 3.6], [20.0, 7.2], [-20.0, 7.2], [60.0, 6.6], [-60.0, 6.6], [105.0, 5.6], [-105.0, 5.6], [0.0, 8.5]]
const BARKS: PackedStringArray = ["There he is! Box him in!", "Baldy's in the yard! Cut him off!", "Get that board!", "Left side! Don't let him roll!"]
## strike actions and the second at which each one's clip lands the blow (Poses.CLIPS "lead")
const COMBOS := {"punch": 0.2, "swing_a": 0.4, "swing_b": 0.34, "kick": 0.35}
## and the captured blows for what each of them has in his hands (Moves.blow() knows when they land)
const BLOWS := {"pipe": ["bat_right", "bat_over", "bat_left", "bat_low"], "shield": ["cross", "hook"], "bare": ["jab", "cross", "hook", "uppercut"]}
const IRON := 0.66 ## metres from his hand to the part of the pipe that hits
const COMING := Color(0.62, 0.9, 1.0, 2.3) ## the line round the man whose turn it is, until his blow turns it gold or red

static var _last_bark := -10000
static var _last_block := -10000
static var _barked := -1
static var _lessons := 0

var mode := IDLE
var mode_t := 0.0
var rookie := false ## the first men he ever fights: see ROOKIE_*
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
var seat := -1 ## his place in the ring, dealt out by Crowd; -1 = none yet
var aimed_at := false: ## the next bash finds him (Combat)
	set(v):
		if v == aimed_at:
			return
		aimed_at = v
		_light() # at once: Combat moves the line after he has drawn himself, and the man it left wore it a frame longer
var _pace_t := 0.0
var _company: Moves.Company ## he and the mate he is talking to; the one who leads has it
var partner: Node3D ## the mate
var _lit := false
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
var _glinted := false
var _wince_t := 0.0 ## starting back from a blow that landed beside him
var _surge_t := 0.0 ## stepping in for the man who just took one
var _laser: MeshInstance3D
var _shield: Node3D
var _weapon: Node3D
var _board: Node3D
var _marker: MeshInstance3D
var _can: Node3D
var _vault_cool := 0.0
var _swing_name := "swing_a"
var _swung := false
var _lead := 0.4 ## seconds from the start of the swing to its landing
var open_t := 0.0 ## beaten: the next bash drops him whatever its speed
var pal: Node3D ## the one he is about to do a two-man move with: a mate to spar with, or the other side (Crowd._pairing)
var pal_law := false ## Nova against the gang
var pal_round := 0 ## of a law fight: the gang swings, Nova floors him, Nova cuffs him
var pal_t := 0.0 ## seconds they have been trying to get to it
var pal_wait := 0.0 ## and how long they have stood face to face with no room to start
var _pal_after := 0.0 ## after one, and after giving one up, his next turn at the skater comes first
var _risen := -9.0 ## when he was last back on his feet
var arrested := -1.0 ## seconds since the cuffs went on; -1 = not
var engage_t := -1.0 ## has a turn and is stepping out of the ring to use it
var _guard: MeshInstance3D
var _hulls: Array[MeshInstance3D] = []
var _hull_hit := 0.0
var _hulls_off := false
var _lane: MeshInstance3D ## rider: the line he will ride through; brute: the line he will charge
var _aim_ring: MeshInstance3D ## gunner: the spot he is shooting at
var _guard_hit := 0.0
var _splat := false ## already met a wall in this stagger
var _up_at := 0.0 ## knocked down: when he starts getting up
var _rise := 0 ## and how: 0 springs up, 1 rests on one knee first, 2 over the other side
static var _last_rise := 0
static var _rose_at := -9.0 ## when the last of them started up
var bit := "" ## what he does while he waits (Crowd._direct): feint | shove | throw | step | circle
var bit_t := 0.0
var bit_at := 0.0 ## and when he last did something
var _bit_done := false
var _dim := 0.0
var _sign: MeshInstance3D
var _sign_red := false
var _step_at := 0.0
var _step_to := Vector2.ZERO
var _flat_until := 0.0
var _flat_turn := 0.0
static var _whim := _dice_of_their_own() ## dice of its own: what they do while waiting never changes what a fight rolls
var pastime := "" ## what he is about while he waits, one of ACTS
var _act_until := 0.0
var _act_from := 0.0
var _circled := 0.0 ## degrees he has walked round from his seat
var _threat_light: MeshInstance3D ## on the pipe or the fist of whoever is about to strike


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
	# plain brawlers come in two bodies: whichever this crew has fewer of
	if kind == "thug":
		model = look[0]
		if variant == "" and crowd and U.has_model("thug") and crowd.call("wearing", "thug", tag) < crowd.call("wearing", model, tag):
			model = "thug"
	super()
	home = global_position
	var col := U.AMBER if kind == "enforcer" else U.MAGENTA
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
				# the shield is in his left hand, whatever the rest of him is doing
				var arm: SkeletonModifier3D = Recoil.on(vis)
				if arm:
					arm.set("hold", _shield.get_node("Grip"))
					arm.active = true
			_:
				_weapon = Gear.pipe(self, vis, color)
		if activity == "spray":
			_can = Gear.can(self, vis)
		_marker.position.y = 1.8 * size + 0.5
	else:
		color = U.AMBER
	_outline()
	match variant:
		"rider":
			_lane = U.lane(self, PARRY, Vector3.ZERO, Vector3.FORWARD * 4.0, LANE)
		"brute":
			_lane = U.lane(self, HEAVY, Vector3.ZERO, Vector3.FORWARD * 7.0, LANE_WIDE)
	if _lane:
		_lane.visible = false
	if gunner or kind == "enforcer":
		_aim_ring = U.arc(self, HEAVY, 0.7)
	# gold can be parried, red has to be dodged
	_ring = U.arc(self, PARRY if variant != "brute" else HEAVY, 1.0)
	_pound_ring = U.arc(self, HEAVY, POUND_RADIUS)
	if shield and not _shield:
		_shield = (load("res://ai/gear.gd") as GDScript).call("riot", self)
	if tag == "warm":
		_rehearse.call_deferred()


## Loading screen: show every telegraph and flash once, so none of them compiles in the first fight.
func _rehearse() -> void:
	set_physics_process(false)
	U.set_arc(_ring, global_position, 0.5)
	_sign = U.sign_(self, PARRY, height + 0.55)
	_sign.visible = true
	U.charge_beam(_laser, muzzle(), muzzle() + Vector3(0, 0, -3), 0.5)
	_marker.visible = true
	if _lane:
		U.set_lane(_lane, global_position, Vector3.FORWARD, 3.0, 1.0, 0.5)
	Fx.glint(global_position + Vector3.UP * 1.5, U.GOLD)
	var r: SkeletonModifier3D = Recoil.on(vis)
	if r:
		r.call("strike", Vector3.RIGHT, 0.5, true)
	if gunner:
		aimed_at = true # one of them wears the line, the others the flash
	elif variant == "brute": # and one the shade of those who wait, with a bottle beside him
		_dim = 0.99
		var glass := Bottle.throw(self, muzzle(), muzzle(), "")
		glass.set_physics_process(false)
	else:
		_mark_hit(1.0)
	_light()
	Fx.impact(global_position + Vector3.UP * 1.5, Vector3.RIGHT, color)
	Fx.swing(self, Vector3.FORWARD, "heavy", false)
	Fx.number(global_position + Vector3.UP * 2.0, 10.0, Color.WHITE)
	Fx.ko(self, height)


static var _hull_mat: ShaderMaterial
static var _flash_mat: ShaderMaterial
static var _dim_mat: ShaderMaterial


## The line round a body, kept ready and switched on by _light() for the two men who matter.
func _outline() -> void:
	if _hull_mat == null:
		_hull_mat = ShaderMaterial.new()
		_hull_mat.shader = preload("shaders/hull.gdshader")
		_flash_mat = ShaderMaterial.new()
		_flash_mat.shader = preload("shaders/flash.gdshader")
		_dim_mat = ShaderMaterial.new()
		_dim_mat.shader = preload("shaders/dim.gdshader")
	var sk: Variant = vis.get("skeleton")
	if not sk is Node:
		return
	for n: Node in vis.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.skin == null:
			continue
		_hulls.append(mi)


## Whoever's turn it is wears a bright line from his first step on, in the colour of his blow as soon as he winds up; the man
## in reach of the board wears a thin blue one, whoever was just hit flashes, and the rest stand a step darker meanwhile.
func _light() -> void:
	var attacking := winding() or engage_t >= 0.0
	_lit = alive and (attacking or aimed_at) and _hull_hit <= 0.0
	if _lit:
		var blow := HEAVY if variant == "brute" or gunner or charging or mode == CHARGE else PARRY
		_tint(REACH if not attacking else (Color(blow, 2.3) if winding() else COMING))
	var want: Material = _flash_mat if _hull_hit > 0.0 else (_hull_mat if _lit else (_dim_mat if _dim > 0.02 else null))
	# through a body that is being faded, by us or by look/characters.gd, the line would show as a solid figure
	var first := _hulls[0] if not _hulls.is_empty() and is_instance_valid(_hulls[0]) else null
	if first == null:
		return
	if _hulls_off or first.transparency > 0.01 or first.has_meta("melting"):
		want = null
	if first.material_overlay == want:
		return
	for mi in _hulls:
		if is_instance_valid(mi):
			mi.material_overlay = want
			# look/characters.gd puts back what it took off a body it was fading: that is out of date now
			if mi.has_meta("look_outline"):
				mi.remove_meta("look_outline")


var _tinted := Color.BLACK


func _tint(c: Color) -> void:
	if c == _tinted:
		return
	_tinted = c
	for mi in _hulls:
		if is_instance_valid(mi):
			mi.set_instance_shader_parameter("hull_tint", c)


## A see-through body cannot hide the back of its own outline: drop the line while he fades.
func _set_fade(t: float) -> void:
	super(t)
	_hulls_off = t >= 0.02
	if t > 0.5:
		_marker.visible = false
	for part: Node3D in [_board, _shield]: # they hang on us and not on him; dot by dot with him until then (look/characters.gd)
		if part and is_instance_valid(part):
			part.visible = t < UNSEEN


func _mark_hit(t: float) -> void:
	_hull_hit = t
	for mi in _hulls:
		if is_instance_valid(mi):
			mi.set_instance_shader_parameter("hull_hit", t)


## A step darker while somebody else has the turn, and back when it is over. A man who is struck keeps the shade he had
## from the blow to the floor: coming off in mid-air it read as him being painted over.
func _shade(delta: float) -> void:
	if not alive or mode == STAGGER or mode == DOWN:
		return
	var on: bool = alive and mode != IDLE and not winding() and engage_t < 0.0 and not aimed_at and crowd != null and crowd.call("turn_taken")
	var was := _dim
	_dim = move_toward(_dim, DIM if on else 0.0, delta * (5.0 if on else 7.0))
	if _dim != was:
		for mi in _hulls:
			if is_instance_valid(mi):
				mi.set_instance_shader_parameter("hull_dim", _dim)


func _process(delta: float) -> void:
	super(delta)
	_shade(delta)
	_ready_arms()
	_grips()
	_light_weapon()
	if not alive:
		_clear_the_line(delta)
		if _ko_due:
			_say_ko()
	_weigh()
	if _hull_hit > 0.0:
		# by the real clock: the stop on impact would hold him up as a white dummy for a third of a second
		_mark_hit(maxf(0.0, _hull_hit - delta / clampf(Engine.time_scale, 0.02, 1.0) * 8.0))
	_light()
	if arrested >= 0.0 and alive:
		arrested += delta
		if arrested > ARRESTED_FOR - GONE:
			_set_fade(clampf((arrested - ARRESTED_FOR + GONE) / GONE, 0.0, 1.0))
		if arrested > ARRESTED_FOR and crowd:
			crowd.call("notify_gone", self)


## The first sign of a blow: light gathering on what he will hit with. It grows as the blow comes.
func _light_weapon() -> void:
	var on := winding() and mode != SHOOT and _fade < 0.3 and not far
	if on:
		var tint := HEAVY if variant == "brute" or gunner or charging or mode == CHARGE else PARRY
		if _threat_light == null:
			var ball := SphereMesh.new()
			ball.radius = 0.09
			ball.height = 0.18
			ball.radial_segments = 8
			ball.rings = 4
			_threat_light = U.mesh_node(ball, U.glow(tint, 3.0), self)
			_threat_light.top_level = true
			_threat_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var at := _weapon_at() if _shield or is_instance_valid(_weapon) else iron_at()
		_threat_light.global_position = at
		var beat := 1.0 + 0.25 * sin(U.clock * 22.0)
		_threat_light.scale = Vector3.ONE * lerpf(0.6, 1.5, urgency()) * beat
	if _threat_light:
		_threat_light.visible = on


## Waiting his turn and going nowhere in particular: weight from foot to foot (recoil.gd _shift).
func _weigh() -> void:
	var on := alive and not far and not mounted and variant != "brute" and mode == CHASE and engage_t < 0.0 and bit == "" and not _gesturing() and Vector2(velocity.x, velocity.z).length() < 2.2
	if on == _swaying:
		return
	var r: SkeletonModifier3D = Recoil.on(vis)
	if r == null:
		return
	_swaying = on
	r.set("sway", on)
	if on:
		r.active = true


var _swaying := false


## Knocked aside by a mate flying past: he stumbles the way he was pushed and has to start over.
func jostle(push: Vector3) -> void:
	if not alive or mode == STAGGER or mode == DOWN:
		return
	unpair("jostled")
	if mode == IDLE:
		alert(true)
	if push.length() > 8.0 and randf() < 0.4 and variant != "brute" and not mounted:
		knock_down(push * 0.5)
		return
	knock += Vector3(push.x, 0, push.z) * 0.45
	var local := global_basis.inverse() * push.normalized()
	_lean = Vector2(local.z, -local.x) * 0.35
	_set_mode(STAGGER)
	mode_t = -0.25
	cool = maxf(cool, 0.8)
	if variant == "brute":
		open_t = 1.2
		_guard_hit = 1.0
	anim("stagger" if push.length() > 8.0 else reaction(push))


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


## A thin arc under anyone about to hurt you; it closes as the blow winds up. A charge gets a path instead, from
## him to a step behind the skater, in its last half second and only while fewer than two others lie there.
func _threat_ring() -> void:
	var to := U.player_pos() - global_position
	to.y = 0.0
	var due := strike_at - mode_t
	var lined := false
	if _lane:
		if mode == WINDUP and (mounted or charging) and due < LAST and to.length() > 0.3 and _may_warn():
			lined = true
			var wide := LANE_WIDE if charging else LANE
			var long := clampf(to.length() + 0.9, 2.4, 4.6 if charging else 3.4)
			U.set_lane(_lane, global_position, to.normalized(), long, wide, clampf(1.0 - due / LAST, 0.0, 1.0))
		elif mode == CHARGE and _may_warn() and mode_t < 0.2:
			lined = true # where it was: he has set off along it
		else:
			_lane.visible = false
	_show_sign()
	# (the man himself says it first; the ground a moment later, except to a beginner, who needs all the time there is)
	if winding() and (rookie or urgency() >= RING_AFTER) and mode != POUND and mode != CHARGE and not lined and not gunner and not mounted and not charging and _may_warn():
		U.set_arc(_ring, global_position, urgency())
	else:
		_ring.visible = false
	if _aim_ring:
		if mode == AIM and AIM_TIME - mode_t < LAST and _may_warn():
			U.set_arc(_aim_ring, Vector3(aim_at.x, aim_at.y - 0.85, aim_at.z), urgency())
		else:
			_aim_ring.visible = false


## Gold ring: swing now and it is turned aside. Red cross: be gone. Over his own head, so eyes stay on the man.
func _show_sign() -> void:
	var on := winding() and mode != SHOOT and _fade < 0.5
	if on:
		if _sign == null:
			_sign = U.sign_(self, PARRY if not (variant == "brute" or gunner or charging) else HEAVY, height + 0.55)
		var red := variant == "brute" or gunner or kind == "enforcer" and mode == AIM or charging or mode in [CHARGE, POUND]
		if red != _sign_red:
			_sign_red = red
			_sign.set_instance_shader_parameter("tint", HEAVY if red else PARRY)
			_sign.set_instance_shader_parameter("cross_", 1.0 if red else 0.0)
		_sign.set_instance_shader_parameter("progress", urgency())
	if _sign:
		_sign.visible = on


func _may_warn() -> bool:
	return crowd == null or crowd.call("may_warn", self)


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
	bit = ""
	_glinted = false
	if m != STAGGER:
		_splat = false
	_laser.visible = false
	_marker.visible = m == ALERT
	_pound_ring.visible = false
	if m != IDLE and _can:
		_can.visible = false
	if (m == CHASE or m == IDLE or m == STAGGER or m == DOWN or m == ALERT or m == COVER) and crowd:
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
	# nobody shouts over somebody else, and Voss's own crew leaves the talking to him
	if kind == "thug" and tag != "boss_wave" and now - _last_bark > 6000 and U.voice_free(0):
		# in turn: whether he may talk hangs on the sound clock, and that must not shift the dice
		for i in BARKS.size():
			var text := BARKS[(_barked + 1 + i) % BARKS.size()]
			if _heard(text):
				_last_bark = now
				_barked += 1 + i
				G.subtitle.emit("RAZORBACK", text, 1.6)
				U.sfx_at("heat_up", global_position, -6.0, 1.3)
				break
	if spread and crowd:
		crowd.call("alert_crew", self)


## Would the mixer (audio/sfx.gd) speak this shout now? Words on the screen with no mouth to them are worse than silence: it
## drops a line it has said lately, and any bark right after a blast.
func _heard(text: String) -> bool:
	var s: Node = get_tree().root.get_node_or_null("Sfx")
	if s == null or not s.has_method("say"):
		return true
	var id: String = (s.get_script() as Script).get_script_constant_map().BARKS.get(text, "")
	var again: float = (s.get_script() as Script).get_script_constant_map().SHOUT_AGAIN
	return G.state != "title" and s.call("recorded", id) and float(s.get("_clock")) - float((s.get("_said") as Dictionary).get(id, -again)) >= again and not s.call("_hushed")


## A corpse across the line between the two who are at it: still falling, he skids on out of it; once down, he clears away
## sooner. Never gone from one picture to the next.
func _clear_the_line(delta: float) -> void:
	var man := _attacker()
	# (a body still flying is the blow's to steer, not ours; and a beaten man is nobody's opponent)
	if man == null or man.get("alive") != true or far or not is_instance_valid(G.player) or Vector2(knock.x, knock.z).length() > 4.0:
		return
	var p := U.player_pos()
	var line := (man.global_position - p) * Vector3(1, 0, 1)
	var rel := (global_position - p) * Vector3(1, 0, 1)
	var long := line.length()
	if long < 0.5:
		return
	line /= long
	var along := rel.dot(line)
	var off := rel - line * along
	if along < 0.0 or along > long or off.length() > CORPSE_CLEAR:
		return
	var side := off.normalized() if off.length() > 0.1 else line.cross(Vector3.UP)
	if dead_t < 0.9:
		knock += side * 14.0 * delta
	else:
		_lain += delta * 2.0


func think(dt: float) -> void:
	lod()
	cool = maxf(0.0, cool - dt)
	if Duet.busy(self) or arrested >= 0.0:
		_move = Vector3.ZERO
		return
	var p := U.quarry() if tag == "police" else U.player_pos()
	var to := p - global_position
	var d := Vector2(to.x, to.z).length()
	if mode == DOWN:
		_move = Vector3.ZERO
		return
	if tag == "police" and U.nova_lost and mode != IDLE and mode != STAGGER and mode != ALERT:
		_search(p)
		return
	if vis is Humanoid and not far: # heads: on him in a fight; before it they talk, and look over at him now and then
		if mode != IDLE or d < 32.0 and fmod(U.clock + slot * 2.3, 7.0) < 2.6:
			vis.call("set_look", p + Vector3.UP * 1.4)
		else:
			vis.call("clear_look")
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
			if pal != null and _meet():
				return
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
				if engage_t < 0.0 and bit != "shove" and U.player_vel().length() < 3.0:
					_move += _elbows()
					_keep_out(to, d)
			if tag == "police" and U.nova_blind:
				_keep_to_street()


## Free for something with another man: nothing to do with the skater just now, and on his feet.
func idle_hands() -> bool:
	return alive and U.clock >= _pal_after and mode == CHASE and engage_t < 0.0 and bit == "" and pal == null and arrested < 0.0 and not mounted and not rookie and variant != "brute" \
		and _wince_t <= 0.0 and not far and not _tokened() and not Duet.busy(self)


## Not straight off the floor into a sparring match.
func rested() -> bool:
	return U.clock - _risen > 3.0


## To arm's length of the one he has business with; Crowd starts the move when both are there. False: it is off.
func _meet() -> bool:
	var other := pal as CharacterBody3D
	# the skater comes first: he walks in, and that is the end of it
	if not is_instance_valid(other) or other.get("alive") != true or other.get("pal") != self or U.player_pos().distance_to(global_position) < 3.0:
		part()
		return false
	var to := other.global_position - global_position
	to.y = 0.0
	var d := to.length()
	_move = to.normalized() * clampf((d - PAL_AT) * 3.0, -2.0, 3.8) if absf(d - PAL_AT) > 0.2 else Vector3.ZERO
	return true


func part() -> void:
	if pal != null:
		_pal_after = U.clock + PAL_REST
	var other := pal
	pal = null
	pal_round = 0
	pal_law = false
	if is_instance_valid(other) and other.get("pal") == self:
		other.call("part")


## A paired move left him on the floor: down he stays for `long` seconds, then up as anybody else.
func floored(face_down: bool, long: float) -> void:
	if not alive:
		return
	_set_mode(DOWN)
	_fall_yaw = INF
	_up_at = long
	_rise = [0, 2][randi() % 2]
	_lean = Vector2.ZERO
	_whirl = 0.0
	knock = Vector3.ZERO
	_flung = Vector3.ZERO
	vis.set("_fell", "front" if face_down else "back")


## Cuffed: he is out of it, and after a while off the street. The skater gets nothing for him.
func cuffed() -> void:
	floored(true, 1e9)
	arrested = 0.0
	part()


## Nova has lost him: they jog to where he was last seen and spread out from there, looking about.
func _search(p: Vector3) -> void:
	if mode != CHASE:
		_set_mode(CHASE)
	var round_ := p + Vector3.FORWARD.rotated(Vector3.UP, slot * 1.9 + floorf(U.clock * 0.3 + slot * 0.4) * 2.1) * (3.0 + slot * 1.5)
	var go := round_ - global_position
	go.y = 0.0
	_move = go.normalized() * (5.0 if go.length() > 8.0 else 2.2) if go.length() > 0.8 else Vector3.ZERO
	if crowd:
		_move += crowd.call("separation", self)
	_keep_to_street()


## Men on foot hold the street: nobody jumps into the drain after him, and nobody climbs to the roofs or walks
## down into The Cut while he is there. That is what makes those two places safe.
func _keep_to_street() -> void:
	var ahead := Vector3(_move.x, 0, _move.z).limit_length(1.0)
	if ahead.length() < 0.1:
		return
	var y := U.ground_y(self, global_position + ahead)
	if y < global_position.y - 1.6 or U.nova_blind and absf(y) > 1.5 and absf(y) > absf(global_position.y) + 0.02:
		_move = Vector3.ZERO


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
		anim("block") # shoulder behind the shield: with his arms in the air it hung there by itself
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
	elif rookie:
		top = ROOKIE_SPEED
	if engage_t < 0.0 and d < 9.0 and crowd:
		# hold the ring until it is his turn, then step out of it: one mover among standing men reads
		var face_ := _ring_front()
		var n := (seat if seat >= 0 else slot) % RING.size()
		# he prowls: some steps left, some steps right, in and out, never planted like a shop dummy
		var prowl := sin(U.clock * 0.85 + n * 1.7) * (20.0 if n < INNER else 16.0)
		var out := (RING_R if n < INNER else RING_BACK) + (0.5 if variant == "brute" else 0.0) + (0.3 if rookie else 0.6) * sin(U.clock * 1.3 + n * 2.3)
		if _surge_t > 0.0:
			out = maxf(2.0, out - 1.5)
		match bit:
			"feint":
				out = 3.0 if bit_t < 0.45 else out + 0.4
			"shove":
				out = CLEAR + 0.4
			"step":
				out += 1.6 if n < INNER else -2.2
			"circle":
				prowl += 48.0 * strafe
		# footwork: every second or so he picks another spot a step or two from the last one
		if U.clock > _step_at:
			_step_at = U.clock + randf_range(0.6, 1.3)
			_step_to = Vector2(randf_range(-14.0, 14.0), randf_range(-0.3, 0.8))
		if bit == "":
			_wait_act()
			var since := U.clock - _act_from
			if pastime != "circle": # slowly round him all the while
				_circled = clampf(_circled + 7.0 * strafe * get_physics_process_delta_time(), -40.0, 40.0)
				if absf(_circled) >= 40.0:
					strafe = -strafe
			match pastime:
				"circle":
					_circled = clampf(_circled + 24.0 * strafe * get_physics_process_delta_time(), -40.0, 40.0)
					if absf(_circled) >= 40.0:
						strafe = -strafe
				"inout":
					out += -0.5 * sin(minf(since * 2.4, PI)) + 0.6 * sin(since * 4.0)
				"feint", "call":
					if _armed(): # no waving with iron: in and out on his toes instead
						out += 0.5 * sin(since * 4.0)
		# (however he sways and feints, without a turn he does not come into the middle)
		if bit == "" and _surge_t <= 0.0:
			out = maxf(out, WAIT_NEAR - _step_to.y)
		var way := face_.rotated(Vector3.UP, deg_to_rad(_ring_angle(n) + prowl + _step_to.x + _circled))
		if bit != "shove" and tag != "boss_wave":
			out = _off_the_back_wall(p, way, out + _step_to.y) - _step_to.y
		var spot := _level(p, way, out + _step_to.y)
		if bit != "shove":
			spot = _out_of_the_lane(p, spot)
		var gap := spot - global_position
		gap.y = 0.0
		_move = (gap * (2.5 if bit == "" else 4.0)).limit_length(top)
		# a gesture is made standing; then he makes up the ground
		if _gesturing() and gap.length() < 1.6 and bit == "" and pastime == "call" and U.clock - _act_from < 1.1:
			_move = Vector3.ZERO
		# round him, not through him
		if to.length() < out and gap.length() > 2.0:
			_move = (_move - dir * _move.dot(dir) - dir * 2.0).limit_length(top)
		_menace(d)
		# (not while the man he steps in for is still falling: one blow is seen before the next one comes)
		if cool <= 0.0 and _surge_t <= BEAT_SEEN and d < 6.0 and absf(to.y) < 1.8 and _token():
			engage_t = 0.0
	if engage_t >= 0.0 or d >= 9.0 or not crowd:
		_move = go.normalized() * top if d > 1.7 else Vector3.ZERO
	if engage_t > 2.5 or engage_t >= 0.0 and d > 9.0:
		engage_t = -1.0
		cool = 0.6
		crowd.call("release_token", self)
	elif cool <= 0.0 and _surge_t <= BEAT_SEEN and d < (3.2 if mounted else 2.4) and absf(to.y) < 1.8 and _token():
		_start_combo()


## Seeded: dice that seed themselves made every run of the same fight a different one.
static func _dice_of_their_own() -> RandomNumberGenerator:
	var d := RandomNumberGenerator.new()
	d.seed = 2089
	return d


## Those who wait are never idle and never two alike: each takes up whatever the fewest others are doing, for a second or
## two of his own.
func _wait_act() -> void:
	if U.clock < _act_until or crowd == null:
		return
	var busy := {}
	for a: Actor in crowd.get("actors"):
		if a != self and a.alive and a.get_script() == get_script() and a.tag == tag:
			var other: String = a.get("pastime")
			busy[other] = int(busy.get(other, 0)) + 1
	var best := ""
	var least := INF
	for what in ACTS:
		var n := float(busy.get(what, 0)) + (0.5 if what == pastime else 0.0) + _whim.randf() * 0.4
		if n < least:
			least = n
			best = what
	pastime = best
	_act_from = U.clock
	_act_until = U.clock + _whim.randf_range(1.1, 2.2)
	match pastime:
		"circle":
			strafe = 1.0 if _whim.randf() < 0.5 else -1.0
		"feint":
			if not gunner and not mounted and variant != "brute" and not rookie and (not _armed() or _attacker() == null): # armed: only while no iron is up already
				do_bit("feint") # the real start forward, with the pipe: a threat that comes to nothing
		"call":
			# (a man on his own has nobody to call to)
			if not busy.is_empty() and not _gesturing() and not _armed() and not mounted and not far and U.clock >= _pace_t:
				_pace_t = U.clock + _whim.randf_range(3.0, 4.5)
				anim("block" if variant == "brute" else ["point", "crouch"][_whim.randi() % 2] if gunner else ["taunt", "point", "wave"][_whim.randi() % 3])


## The one whose turn it is, if it is somebody else.
func _attacker() -> Node3D:
	if crowd == null:
		return null
	for a: Variant in crowd.get("_tokens"):
		if is_instance_valid(a) and a != self and (a as Node3D).is_inside_tree():
			return a
	return null


## `at`, moved sideways off the line from the skater to whoever has the turn.
func _out_of_the_lane(p: Vector3, at: Vector3) -> Vector3:
	var man := _attacker()
	if man == null:
		return at
	var line := man.global_position - p
	line.y = 0.0
	var long := line.length()
	if long < 0.5:
		return at
	line /= long
	var rel := at - p
	rel.y = 0.0
	var along := rel.dot(line)
	if along < -0.3 or along > long + 1.5:
		return at
	var off := rel - line * along
	if off.length() >= LANE_FREE:
		return at
	var mine := global_position - p
	mine.y = 0.0
	var side := line.cross(Vector3.UP)
	side *= 1.0 if mine.dot(side) >= 0.0 else -1.0
	return at + side * (LANE_FREE + 0.3) - off


## A wall behind his place: he stands nearer, so that there is room between him and it (and for the lens to see past him).
func _off_the_back_wall(p: Vector3, way: Vector3, out: float) -> float:
	var from := p + Vector3.UP * 1.1
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * (out + 1.2), 1))
	if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.5:
		return out
	return maxf(CLEAR + 0.9, from.distance_to(hit.position) - 1.2)


## Two metres of room between men who wait.
func _elbows() -> Vector3:
	var push := Vector3.ZERO
	for a: Actor in crowd.get("actors"):
		if a == self or not a.alive or not a.hostile:
			continue
		var d := global_position - a.global_position
		d.y = 0.0
		var l := d.length()
		if l < SPACE + 0.3 and l > 0.01:
			push += d / l * (SPACE + 0.3 - l) * 4.0
	return push.limit_length(5.0)


## Whatever walked him there (a circle cut short, an elbow, the end of a feint), without a turn he does not dawdle in the
## middle: no step further in, and out again briskly.
func _keep_out(to: Vector3, d: float) -> void:
	# (a ring takes three: one or two men square up as close as they like)
	if d >= WAIT_NEAR or d < 0.1 or _surge_t > 0.0 or crowd.call("fighting") < 3:
		return
	var dir := Vector3(to.x, 0.0, to.z).normalized()
	_move -= dir * (maxf(0.0, _move.dot(dir)) + (WAIT_NEAR - d) * 5.0)


## A man on the ground does not lie between the two who are at it: he rolls and drags himself out of the line.
func _leave_the_fight(delta: float, speed: float) -> void:
	if far or crowd == null or not is_instance_valid(G.player):
		return
	var p := U.player_pos()
	if global_position.distance_squared_to(p) > 36.0:
		return
	var to := _out_of_the_lane(p, global_position) - global_position
	to.y = 0.0
	if to.length() < 0.05:
		return
	var step_ := to.limit_length(speed * delta)
	if not test_move(global_transform.translated(Vector3.UP * 0.3), step_):
		global_position += step_


## A place in the ring on ground a man can stand on: not on the face of a ramp, not a floor above or below him.
func _level(p: Vector3, way: Vector3, out: float) -> Vector3:
	var want := p + way * out
	if U.clock < _flat_until and _flat_turn == 0.0:
		return want
	if U.clock >= _flat_until:
		_flat_until = U.clock + randf_range(0.35, 0.5)
		_flat_turn = 0.0
		if not _stands(want, p.y):
			_flat_turn = 999.0
			for turn: float in [25.0, -25.0, 50.0, -50.0, 80.0, -80.0, 120.0, -120.0]:
				if _stands(p + way.rotated(Vector3.UP, deg_to_rad(turn)) * out, p.y):
					_flat_turn = turn
					break
	return p + way.rotated(Vector3.UP, deg_to_rad(_flat_turn)) * out if _flat_turn < 900.0 else want


func _stands(at: Vector3, floor_: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.2, at + Vector3.DOWN * 2.5, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and (hit.normal as Vector3).y > 0.94 and absf((hit.position as Vector3).y - floor_) < 1.6


## Stay with a moving skater: the rider at matching speed, the rest sprinting to head him off.
func _pursue(p: Vector3, pv: Vector3, speed: float, d: float, to: Vector3) -> void:
	var ahead := pv / speed if tag != "boss_wave" else _ring_front()
	var n := (seat if seat >= 0 else slot) % SLOTS.size()
	var s: Array = SLOTS[n]
	var r: float = s[1]
	# every few seconds this one cuts into his line to be smashed (or to hit him)
	var turn := fmod(U.clock + n * 0.85, 2.6)
	if turn < 0.9 and not gunner and n < 3:
		r = 1.5
	elif _surge_t > 0.0 and not gunner:
		r = maxf(1.8, r - 1.5)
	if gunner:
		r = minf(r + 2.5, 6.5)
	var at := p + ahead.rotated(Vector3.UP, deg_to_rad(s[0] if tag != "boss_wave" or r < 2.0 else _ring_angle(n))) * r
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
	hits_left = randi_range(2, 3) if variant == "" and kind == "thug" and not rookie and U.player_vel().length() < 4.0 else 1
	_next_strike(true)


func _next_strike(first: bool) -> void:
	var lead := RIDER_WINDUP if mounted else WINDUP_TIME
	var set_: Array = BLOWS["shield" if variant == "brute" else ("pipe" if _weapon else "bare")]
	var next: String = set_[randi() % set_.size()]
	if next == _swing_name:
		next = set_[(set_.find(next) + 1) % set_.size()]
	if mounted or Moves.blow(next).is_empty():
		_swing_name = COMBOS.keys()[randi() % COMBOS.size()]
		_lead = float(COMBOS[_swing_name])
		# the opening blow keeps the full tell; follow-ups come on the clip's own rhythm
		strike_at = maxf(lead, _lead) if first else _lead
	else:
		_swing_name = next
		_lead = float(Moves.blow(next).at) / 0.95
		strike_at = lead if first else 0.4
	# somebody the player cannot see owes him a longer warning
	if first and G.camera and not G.camera.is_position_in_frustum(aim_point()):
		strike_at += 0.2
	if rookie:
		strike_at = maxf(strike_at, ROOKIE_WINDUP)
	if first:
		strike_at = maxf(strike_at, SEEN_COMING)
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


## He is down: they close in to two steps from him and prowl round him.
func _back_off(to: Vector3, d: float) -> void:
	var n := (seat if seat >= 0 else slot) % RING.size()
	var out := (3.8 if n < INNER else 4.8) + (3.5 if gunner else 0.0) + (0.6 if variant == "brute" else 0.0) + (1.2 if rookie else 0.0)
	if tag == "police" or tag == "boss_wave":
		out = 6.0
	var spot := _level(global_position + to, _ring_front().rotated(Vector3.UP, deg_to_rad(_ring_angle(n) + 7.0 * sin(U.clock * 1.6 + n))), out) - global_position
	spot.y = 0.0
	_move = (spot * 2.2).limit_length(4.5)
	if spot.length() < 0.9 and d >= 3.4 and not far and not mounted and not _gesturing() and Moves.playing(vis) == "": # he is down: they make the most of it
		Moves.play(vis, ["roar_a", "wow_b", "roar_b", "wow_a"][slot % 4], {"blend": 0.25})


## Somebody next to him was hit, or he stands where the blow has to go: a shove, and two steps to catch himself.
func give_way(out: Vector3) -> void:
	if mounted and mode == CHARGE or mode == DOWN or mode == STAGGER or variant == "brute":
		return
	unpair("shoved aside")
	knock = out * 7.0
	_flung = Vector3(knock.x, 0.0, knock.z)
	if mode == CHASE and engage_t < 0.0:
		_wince_t = 0.4
		_pace_t = U.clock + 0.9
		if not mounted and not Moves.struck(vis, out, false):
			anim("flinch")


func may_greet() -> bool:
	return mode == CHASE and pal == null and not Duet.busy(self) and not gunner and not rookie and not mounted and variant == "" and _wince_t <= 0.0


## The man on the ground gets up: he swings, and lets him see it coming for a full second.
func greet() -> void:
	bit = ""
	cool = 0.0
	engage_t = 0.0
	_start_combo()
	hits_left = 1
	strike_at = maxf(strike_at, 1.05)


## Has he nothing better to do? Only then Crowd may give him something.
func spare() -> bool:
	return alive and mode == CHASE and engage_t < 0.0 and bit == "" and pal == null and arrested < 0.0 and not Duet.busy(self) and not rookie and not mounted and variant != "brute" and _wince_t <= -1.0 and not _tokened()


func _tokened() -> bool:
	return crowd != null and crowd.call("has_turn", self)


func do_bit(what: String) -> void:
	bit = what
	bit_t = 0.0
	bit_at = U.clock
	_bit_done = false
	_pace_t = U.clock + 1.6
	match what:
		"feint":
			if not gunner and not Moves.fight(vis, "feint_lunge" if randf() < 0.65 else "feint_switch"):
				anim("swing_a")
		"throw":
			# the rock leaves his hand 0.4 s from here (_do_bit): the clip starts that much before its own release
			if not Moves.play(vis, "throw_rock", {"at": maxf(0.0, float(Moves.about("throw_rock").get("at", 0.4)) - 0.4), "blend": 0.15, "stay": true}):
				if not Moves.fight(vis, "jab", 0.4):
					anim("punch")
		"circle":
			strafe = -strafe


## How near he comes to strike.
func _arms_length() -> float:
	return 1.3 if _weapon else 1.0


func _do_bit(delta: float, to: Vector3) -> void:
	bit_t += delta
	var d := Vector2(to.x, to.z).length()
	match bit:
		"feint":
			# no gold, no light on the pipe, and it never comes down
			if not _bit_done and bit_t > 0.24:
				_bit_done = true
				if vis.has_method("current_action") and vis.call("current_action") == "swing_a":
					vis.call("_end_action", "")
				U.sfx_at("step", global_position, -4.0, 0.9)
			if bit_t > 0.9:
				bit = ""
		"shove":
			# two have stepped up since he set off: there is no room for a third, he thinks better of it
			if not _bit_done and crowd and crowd.call("_close", self, U.player_pos()) >= 2:
				bit = ""
				return
			if not _bit_done and d < 1.75:
				_bit_done = true
				bit_t = 0.0
				if not Moves.fight(vis, "shove", 0.25):
					anim("block")
			if _bit_done and bit_t >= 0.25 and bit_t - delta < 0.25 and d < 1.9 and absf(to.y) < 0.9:
				_shove(to)
			if bit_t > (0.5 if _bit_done else 1.4):
				bit = ""
		"throw":
			if not _bit_done and bit_t > 0.4:
				_bit_done = true
				if crowd and crowd.call("may_warn", self) and crowd.is_inside_tree():
					var v := U.player_vel()
					var at := U.player_pos() + (Vector3(v.x, 0, v.z) * Bottle.FLIGHT * 0.9).limit_length(9.0)
					at.y = U.ground_y(self, at)
					Bottle.throw(crowd, global_position + global_basis * Vector3(-0.35, 1.5, -0.4), at, who())
					U.sfx_at("whoosh", global_position, -6.0, 1.4)
			if bit_t > 0.9:
				bit = ""
		_:
			if bit_t > 1.3:
				bit = ""


## A hand in the chest: no harm done, but he is standing somewhere else now.
func _shove(to: Vector3) -> void:
	var body: Node = G.player
	if U.player_state() != 0 or not "velocity" in body or not U.can_hurt():
		return
	var push := Vector3(to.x, 0, to.z).normalized() * 3.2
	body.set("velocity", (body.get("velocity") as Vector3) + push)
	U.sfx_at("punch_light", U.player_pos(), -5.0, 0.85)
	Juice.shake(0.12)


## Waiting is not idling: he squares up, points, mouths off, weighs the pipe in his hand.
func _menace(d: float) -> void:
	if U.clock < _pace_t or far or d > 8.0:
		return
	_pace_t = U.clock + randf_range(1.8, 3.8)
	if _gesturing() or _armed():
		return
	if variant == "brute":
		anim("block") # behind a shield there is no room to wave
	else:
		anim(["taunt", "point", "wave", "taunt"][randi() % 4] if not gunner else ["point", "crouch"][randi() % 2])


func _gesturing() -> bool:
	return vis.has_method("current_action") and str(vis.call("current_action")) != ""


## Up go the fists: from now on he stands like somebody in a fight, not like somebody at a bus stop.
func _square_up() -> void:
	if gunner or mounted or not (vis.has_method("_baked") and "_base" in vis):
		return
	var base: Array = vis.get("_base")
	var stance: String = "guard_bat" if _weapon else ["guard", "guard_low"][slot % 2]
	var guard_: Dictionary = Moves.clip(stance, model in Moves.BROAD)
	if guard_.is_empty():
		guard_ = vis.call("_baked", "box_idle")
	if base.size() == 3 and not guard_.is_empty() and base[0] != guard_:
		_low = base[0]
		_high = guard_
		base[0] = guard_
		vis.set("_blend_next", true)


var _low: Dictionary = {} ## how he stood before the fight: arms down
var _high: Dictionary = {} ## and how he stands when it is his turn
var _raised := true
var _raised_until := 0.0


## Only the man whose turn it is shows a raised weapon: the others let it hang and keep on their feet.
func _ready_arms() -> void:
	if far or not alive:
		return
	if winding() or engage_t >= 0.0 or mode in [AIM, SHOOT, CHARGE, POUND, RECOVER] or bit in ["feint", "shove"] or pal != null or _tokened():
		_raised_until = U.clock + GUARD_HELD
	_raised = U.clock < _raised_until
	if _low.is_empty():
		return
	var base: Array = vis.get("_base")
	var want := _high if _raised else _low
	if base.size() == 3 and base[0] != want:
		base[0] = want
		vis.set("_blend_next", true)


## A pipe or a hook in his hand (a gun or a shield is not waved about).
func _armed() -> bool:
	return _weapon != null and not gunner and variant != "brute"


## The ring is laid out from the way he faces; Voss's crew works from the line between the two of them
## instead, and only from its flanks, so that the middle of the picture stays the boss's.
func _ring_front() -> Vector3:
	var voss: Node3D = crowd.call("boss") if tag == "boss_wave" and crowd else null
	if voss == null:
		return U.player_facing()
	var v := voss.global_position - U.player_pos()
	v.y = 0.0
	return v.normalized() if v.length() > 0.3 else U.player_facing()


func _ring_angle(n: int) -> float:
	return RING[n] if tag != "boss_wave" else [78.0, -78.0, 100.0, -100.0][n % 4]


func _token() -> bool:
	return crowd == null or crowd.call("request_token", self, gunner)


func step(delta: float) -> void:
	mode_t += delta
	_vault_cool -= delta
	_wince_t -= delta
	if _hop_in >= 0.0:
		_hop_in -= delta
		if _hop_in < 0.0 and mode == CHASE and engage_t < 0.0:
			_wince_t = 0.35
			anim(_hop_how)
	_surge_t -= delta
	open_t = maxf(0.0, open_t - delta)
	if engage_t >= 0.0:
		engage_t += delta
	if _guard:
		_show_guard(delta)
	var p := U.quarry() if tag == "police" else U.player_pos()
	var to := p - global_position
	# he is down: drop the swing and give him room
	if (mode == WINDUP or mode == AIM or mode == SHOOT or mode == CHARGE) and U.player_down_now():
		cool = 1.0
		_set_mode(CHASE)
	if alert_in >= 0.0:
		alert_in -= delta
		if alert_in < 0.0:
			alert(false)
	if bit != "throw" and Moves.playing(vis) == "throw_rock": # thrown, or called away from it
		Moves.stop(vis, 0.25)
	if bit != "":
		if mode == CHASE and engage_t < 0.0:
			_do_bit(delta, to)
		else:
			bit = ""
	match mode:
		IDLE:
			_loiter(delta)
			if _move.length() > 0.5:
				face(_move, delta)
		ALERT:
			face(to, delta)
			_marker.rotation.y += delta * 6.0
			if mode_t > 0.55:
				_square_up()
				_set_mode(CHASE)
		CHASE:
			face((pal as Node3D).global_position - global_position if pal != null and is_instance_valid(pal) else (_move if _move.length() > 2.0 else to), delta)
			if is_on_wall():
				_over_or_around(to)
		WINDUP:
			# start the swing late enough that its contact frame lands on strike_at
			if not charging and not _swung and mode_t >= strike_at - _lead:
				_swung = true
				if COMBOS.has(_swing_name) or not Moves.fight(vis, _swing_name, strike_at - mode_t):
					anim(_swing_name if COMBOS.has(_swing_name) else "swing_a")
				_reach_out(strike_at - mode_t)
			if not mounted:
				# brawlers step in with each blow
				var close := Vector3(to.x, 0, to.z)
				_move = close.normalized() * 5.5 if not charging and close.length() > _arms_length() else Vector3.ZERO
				# a rolling skater gets a running swing: he keeps up while he winds up
				var pv := U.player_vel()
				pv.y = 0.0
				if not charging and pv.length() > 3.0 and variant != "brute":
					_move = (pv + close.normalized() * (4.0 if close.length() > _arms_length() else 0.0)).limit_length(13.0 if not rookie else ROOKIE_SPEED)
			face(to, delta, 8.0)
			# he drops into it: shoulders forward, before anything is painted on the ground
			if not mounted and not charging and not _swung:
				_lean.x = -0.22
			# light runs over the weapon as the parry window opens
			if not _glinted and strike_at - mode_t < 0.2:
				_glinted = true
				if _fade < 0.5:
					Fx.glint(_weapon_at(), HEAVY if charging or variant == "brute" else PARRY)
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
				# in, hit, and out again: nobody admires his work from a hand's breadth away
				var away := Vector3(-to.x, 0, -to.z)
				_move = _move.move_toward(away.normalized() * 4.5 if away.length() < 3.2 else Vector3.ZERO, 28.0 * delta)
			if mode_t > (0.9 if variant == "brute" else 0.45):
				_set_mode(CHASE)
		AIM:
			_move = _shuffle(to)
			# the sight locks for the last 0.25 s, so skating across the line dodges
			if mode_t < AIM_TIME - 0.25:
				aim_at = p + Vector3.UP * 0.9
			face(aim_at - global_position, delta, 14.0)
			var from := muzzle()
			if AIM_TIME - mode_t < LAST:
				U.charge_beam(_laser, from, from + (aim_at - from).limit_length(SIGHT), urgency(), 1.0)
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
					if U.hurt(14.0, global_position, "heavy", who()):
						_show_hit()
			if mode_t > 1.0 or _charge_hit or (mode_t > 0.15 and is_on_wall()):
				_set_mode(POUND)
				anim("kick")
		POUND:
			_move = Vector3.ZERO
			_may_warn() # his path was one of the two; the shock takes its place
			U.set_arc(_pound_ring, global_position, urgency())
			if mode_t >= POUND_TIME:
				_pound(to)
		STAGGER:
			_move = Vector3.ZERO
			if not _splat and is_on_wall() and Vector2(knock.x, knock.z).length() > 3.0 and knock.dot(get_wall_normal()) < 0.0:
				_wall_splat()
				if not alive:
					return
			if _whirl != 0.0: # wrung round by the blow, his feet stepping after him
				var turn := signf(_whirl) * minf(absf(_whirl), 5.5 * delta)
				rotation.y += turn
				_whirl -= turn
			if mode_t > 0.5:
				_set_mode(CHASE)
		DOWN:
			_get_up(delta)
			if mode_t > 0.5 and mode_t < 2.0:
				_leave_the_fight(delta, 1.6)

	var want := _move
	if _wince_t > 0.0 and mode == CHASE and to.length() < 8.0:
		want = -Vector3(to.x, 0, to.z).normalized() * 2.6 + U.player_vel() * Vector3(0.7, 0, 0.7)
	# the fist is on its way, or has just been: he takes it, and only the blow moves him
	var reeling := mode == STAGGER and mode_t < 0.3
	if U.clock < caught or reeling:
		want = Vector3.ZERO
	elif mode != IDLE and mode != DOWN:
		want += camera_steer()
		if not mounted and mode != CHARGE:
			want += _shoulder_room()
	var grip := 60.0 if mounted or mode == CHARGE else 30.0
	velocity.x = move_toward(velocity.x, want.x + knock.x, grip * delta)
	velocity.z = move_toward(velocity.z, want.z + knock.z, grip * delta)
	if _flung != Vector3.ZERO: # off at full speed when the fist lets go, or the skater rolls through him before he has moved
		velocity = _flung if U.clock >= caught else U.player_vel() * Vector3(1, 0, 1) # he hangs on the fist as long as that travels
		if U.clock >= caught:
			_flung = Vector3.ZERO
	velocity.y = -1.0 if is_on_floor() and velocity.y <= 0.0 else velocity.y - GRAVITY * delta
	knock = knock.move_toward(Vector3.ZERO, 25.0 * delta)
	# bodies do not share space with his
	var room := maxf(CLEAR + 0.06, radius + 0.8) + (0.3 if mounted else 0.0) + (0.3 if U.player_state() == 6 else 0.0) # lying he is longer
	if U.clock < caught:
		room = 0.4
		var fist := get_tree().get_first_node_in_group("combat")
		if fist:
			room = maxf(room, float(fist.call("room_for", self)) - 0.25)
	elif mode == WINDUP and _weapon == null:
		room = 0.9
	elif reeling or mode == DOWN:
		room = radius + 0.55
	if mode != CHARGE:
		_keep_off(room, delta)
	if U.clock >= caught and not far:
		_clear_of_lens(delta)
	if velocity.x * velocity.x + velocity.z * velocity.z > 0.01 or not is_on_floor():
		move_and_slide()
	_apart(delta)
	if (mode == STAGGER or mode == DOWN) and knock.length_squared() > 4.0 and _no_ramp():
		velocity = Vector3(knock.x, minf(velocity.y, 2.5), knock.z)
	# stagger: the body leans away from the blow and eases back
	var k := 1.0 - exp(-10.0 * delta)
	if mode != IDLE and not mounted:
		if mode == DOWN:
			_lean = Vector2.ZERO
		vis.rotation.x = lerpf(vis.rotation.x, _lean.x, k)
		vis.rotation.z = lerpf(vis.rotation.z, _lean.y, k)
	_lean = _lean.lerp(Vector2.ZERO, 1.0 - exp(-5.0 * delta))
	_threat_ring()
	if mounted:
		_ride(delta)
	elif not far:
		pose_move(Vector2(velocity.x, velocity.z).length(), delta)
		if variant == "brute":
			_shield_gait()


## Holding or creeping up behind the shield he has the bought walk for it; faster than that he just runs.
func _shield_gait() -> void:
	var now := Moves.playing(vis)
	var v := Vector2(velocity.x, velocity.z).length()
	if mode != CHASE or v >= 1.6:
		if now.begins_with("shield_"):
			Moves.stop(vis)
		return
	var want := "shield_walk" if v > (0.15 if now == "shield_walk" else 0.35) else "shield_face"
	if now != want and (now.begins_with("shield_") or not _gesturing()):
		Moves.play(vis, want, {"stay": true})


## With a wall behind him the step straight back from the skater goes nowhere, and a brute stood inside him: then along it.
func _keep_off(room: float, delta: float) -> void:
	super(room, delta)
	var off := global_position - U.player_pos()
	if absf(off.y) > 1.4:
		return
	off.y = 0.0
	var near := off.length()
	if near >= room * 0.85 or near < 0.01:
		return
	for turn: float in [1.0, -1.0, 1.57, -1.57, 1.85, -1.85]:
		var step_ := (off / near).rotated(Vector3.UP, turn) * minf(room - near, 5.0 * delta)
		if (off + step_).length() > near:
			var was := global_position
			move_and_collide(step_) # slides along what he is already against
			if (global_position - was).length() > step_.length() * 0.5:
				return


## Two who go for the same spot, attackers as much as anybody, give each other room to swing.
func _shoulder_room() -> Vector3:
	var push := Vector3.ZERO
	if crowd == null or far:
		return push
	for a: Actor in crowd.get("actors"):
		if a == self or not a.alive or a.get_script() != get_script() or a.get("mode") == DOWN:
			continue
		var d := global_position - a.global_position
		d.y = 0.0
		var l := d.length()
		if l < SHOULDERS and l > 0.01:
			push += d / l * (SHOULDERS - l) * 9.0
	return push.limit_length(4.0)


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
			# each takes off in his own time, never two on the same beat, and not all in the same shape
			if _leap_at < 0.0 or U.clock > _leap_at + 1.0:
				_leap_at = U.clock + fmod(slot * 0.17, 0.45)
			if U.clock < _leap_at or absf(U.clock - _leapt) < LEAP_GAP:
				return
			_leapt = U.clock
			_leap_at = -1.0
			_vault_cool = 1.5
			velocity.y = 7.5
			if slot % 2 == 0: # the others jump it on the run
				anim("dodge")
			return
	_move = (_move + Vector3(-to.z, 0, to.x).normalized() * strafe * CHASE_SPEED).limit_length(CHASE_SPEED)
	if randf() < 0.02:
		strafe = -strafe


static var _leapt := -9.0 ## U.clock when the last of them took off
var _leap_at := -1.0


## He gets out of the way a beat from now.
func hop_back(late: float, how: String) -> void:
	_hop_in = late
	_hop_how = how


var _hop_in := -1.0
var _hop_how := ""


## Two men never stand through each other, whatever they are about: a lunge, a leap, a knock or a crowded corner. Whoever
## is free to move gives the ground; a man hung on the fist, or in a move with another, stays where the move has him.
func _apart(delta: float) -> void:
	if crowd == null or mode == DOWN:
		return
	var mine := _held()
	for a: Actor in crowd.get("actors"):
		if a == self or not a.alive or a.get_script() != get_script() or a.get("mode") == DOWN:
			continue
		var d := global_position - a.global_position
		if absf(d.y) > 1.2:
			continue
		d.y = 0.0
		var room := radius + a.radius + APART
		var l := d.length()
		if l >= room:
			continue
		var out := d / l if l > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, slot * 2.4)
		var closing := maxf(0.0, (a.velocity - velocity).dot(out))
		var theirs: bool = a.call("_held") or Duet.busy(a)
		if mine and not theirs:
			continue
		var share := 1.0 if theirs and not mine else 0.5
		var step_ := out * minf((room - l) * share, (6.0 + closing) * delta)
		if test_move(global_transform.translated(Vector3.UP * 0.3), step_):
			step_ = step_.length() * out.cross(Vector3.UP) * (1.0 if slot % 2 == 0 else -1.0) # a wall behind him: along it
			if test_move(global_transform.translated(Vector3.UP * 0.3), step_):
				continue
		global_position += step_
		velocity -= out * minf(0.0, velocity.dot(out))


## The blow has him: nothing but the blow moves him.
func _held() -> bool:
	return U.clock < caught or mode == STAGGER and mode_t < 0.3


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


## May he be talked to, by captured moves?
func _free_to_talk() -> bool:
	return alive and mode == IDLE and activity == "talk" and not mounted and alert_in < 0.0


## Two who have nothing to do stroll together and talk with captured moves: one of them leads and does the walking.
func _keep_company(delta: float) -> bool:
	if crowd == null or not Moves.ready() or not _free_to_talk():
		return false
	if not is_instance_valid(partner) or not partner.call("_free_to_talk") or partner.get("partner") != self:
		partner = null
		var near := 6.0
		for a: Actor in crowd.get("actors"):
			if a != self and a.get_script() == get_script() and a.tag == tag and a.call("_free_to_talk") and not is_instance_valid(a.get("partner")):
				var d := a.global_position.distance_to(global_position)
				if d < near and absf(a.global_position.y - global_position.y) < 0.5:
					near = d
					partner = a
		if partner == null:
			return false
		partner.set("partner", self)
	var mate := partner
	if get_instance_id() > mate.get_instance_id():
		if Duet.busy(self):
			return true
		var theirs: Moves.Company = mate.get("_company")
		face(mate.global_position - global_position, delta, 5.0)
		return theirs != null and theirs.holds(vis as Humanoid)
	var him := mate.get("vis") as Humanoid
	if _company == null or not _company.holds(him):
		_company = Moves.Company.new(vis as Humanoid, him, true)
		_company.close = false # a pipe in the hand and a pat on the back do not go together
	var spot := Moves.spot("argue", mate.global_transform.orthonormalized(), 1.25).origin
	var go := spot - global_position
	go.y = 0.0
	if go.length() > 0.3 and go.length() < 5.0 and Moves.playing(vis) == "" and not is_on_wall():
		home = spot
		_move = go.limit_length(1.0) * 1.4
		face(go, delta, 6.0)
		return true
	_move = Vector3.ZERO
	face(mate.global_position - global_position, delta, 5.0)
	if Duet.busy(self):
		return true
	if crowd and _whim.randf() < delta * 0.1 and crowd.call("may_pair", self, mate):
		var d := Duet.try_start(self, mate, ["combo", "dodge"], {"holds": ""})
		if d:
			crowd.call("paired", d, self, mate)
			return true
	_company.step(delta)
	return true


## Alive before the fight: leaning, mouthing off, tagging, talking to a mate.
func _loiter(delta: float) -> void:
	if far:
		return
	_idle_t -= delta
	if _keep_company(delta):
		return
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


## The gold ring is on him: his blow is on its way, and a swing now turns it aside. Red and orange are to be dodged.
func gold() -> bool:
	return alive and mode == WINDUP and not charging and variant != "brute"


## Turned aside: he reels back and stands open.
func parried() -> void:
	var fwd := -global_transform.basis.z
	Fx.impact(global_position + Vector3.UP * 1.2 + fwd * 0.8, -fwd, U.GOLD, 0.8)
	knock = -fwd * 7.0
	give(-fwd, "bash", 20.0)
	_whiff()
	if rookie: # time to take the hint and swing again
		open_t = 2.5


## One strike of a combo lands, misses, is dodged or is parried - and each reads differently.
func _strike(to: Vector3) -> void:
	U.sfx_at("whoosh", global_position, -3.0)
	hits_left -= 1
	var fwd := -global_transform.basis.z
	var reach := 2.3 if mounted else (1.8 if _weapon else 1.5) # no blow lands from where it cannot touch
	var combat := get_tree().get_first_node_in_group("combat")
	var near := Vector2(to.x, to.z).length() <= reach and fwd.dot(Vector3(to.x, 0, to.z).normalized()) >= 0.2 and absf(to.y) < reach
	if near and combat:
		if combat.call("try_matador", self):
			_whiff()
			return
		if combat.call("try_parry", self):
			parried()
			return
	var arm: SkeletonModifier3D = Recoil.on(vis)
	if arm:
		arm.call("land" if near else "let_go")
	if near:
		_jolt(to)
		U.sfx_at("iron_body" if is_instance_valid(_weapon) else ("punch_heavy" if variant == "brute" else "punch_light"), U.player_pos())
		if U.hurt(14.0 if variant == "brute" else (4.0 if rookie else 8.0), global_position, "heavy" if variant == "brute" else ("light" if rookie else "melee"), who()):
			_show_hit()
			if crowd:
				crowd.call("landed")
	if hits_left > 0 and Vector2(to.x, to.z).length() < reach + 1.5:
		_next_strike(false)
	else:
		cool = randf_range(1.0, 2.0) * (1.6 if rookie else 1.0)
		_set_mode(RECOVER)


## Pipe or fist is led to his ribs, to be there when the blow counts.
func _reach_out(due: float) -> void:
	var arm: SkeletonModifier3D = Recoil.on(vis) if not far else null
	if arm == null:
		return
	arm.set("rod", _weapon)
	var iron := IRON if _weapon and not gunner else 0.0
	arm.set("follow", 0.35) # his shoulders are drawn back first and go on through afterwards
	arm.call("touch", "L" if _swing_name == "jab" else "R", due, func() -> Vector3:
		return U.hero_mark(global_position + Vector3.UP * 1.3) if alive and mode in [WINDUP, RECOVER] and U.player_pos().distance_squared_to(global_position) < 7.0 else Vector3.INF, iron)


## What a parry meets: the middle of the pipe, or his wrist.
func iron_at() -> Vector3:
	if _weapon and is_instance_valid(_weapon) and _weapon.is_inside_tree():
		return _weapon.get_global_transform_interpolated() * Vector3(0, -0.1, 0)
	var at := U.skin(vis, "hand.R", 0.0, 0.0, Vector3.ZERO)
	return at if at.is_finite() else muzzle()


## The hero's own body takes it, in the direction of the blow, before he does anything about it.
func _jolt(way: Vector3) -> void:
	var r: SkeletonModifier3D = Recoil.on(U.hero_body()) if U.hero_body() and U.can_hurt() else null
	if r:
		r.call("strike", Vector3(way.x, 0, way.z), 1.0 if variant == "brute" else 0.75, false, "hook" if _swing_name in ["bat_right", "bat_left", "hook"] else "", 1.0 if _swing_name == "bat_left" else -1.0)


## Both hands on the pipe for as long as he stands or swings with both.
func _grips() -> void:
	if far or gunner or _weapon == null or variant == "brute" or not alive:
		return
	var arm: SkeletonModifier3D = Recoil.on(vis)
	if arm == null:
		return
	var doing := Moves.playing(vis)
	var two: bool = _raised and not mounted and mode != IDLE and mode != DOWN and mode != STAGGER and (doing == "" and not _gesturing() or doing.begins_with("guard") or bool(Moves.blow(doing).get("two", false)))
	arm.set("rod", _weapon)
	arm.set("both", two)
	arm.set("carry", two and doing == "")
	if two:
		arm.active = true


## The blow is seen where it lands: a red burst on the skater's side of the pipe.
func _show_hit() -> void:
	var at := U.player_pos() + Vector3.UP * 1.1
	var way := at - (global_position + Vector3.UP * 1.1)
	Fx.impact(at - way.normalized() * 0.35, way, U.HOSTILE, 0.8)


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
	_mark_hit(0.35) # like any blow: at full strength he was a white dummy for an eighth of a second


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
	U.burst(global_position, "land")
	for i in 3:
		var a := TAU * i / 3.0
		Fx.debris(global_position + Vector3(cos(a), 0.15, sin(a)) * 1.6, Vector3(cos(a), 0.6, sin(a)), color)
	if Vector2(to.x, to.z).length() < POUND_RADIUS and to.y < 0.6 and to.y > -1.5:
		var combat := get_tree().get_first_node_in_group("combat")
		if not (combat and combat.call("try_matador", self)):
			U.hurt(14.0, global_position, "heavy", who())


## Shield up in front of his chest, or hanging at his side while he can be hit: the silhouette tells you which.
## It follows the chest, and the left hand holds its grip (recoil.gd).
func _show_guard(delta: float) -> void:
	_guard_hit = maxf(0.0, _guard_hit - delta * 2.6)
	var up := open_t <= 0.0 and mode != RECOVER
	var chest := Vector3(0, 1.45, 0)
	if not far and vis.has_method("bone_position"):
		chest = vis.transform * (vis.call("bone_position", "chest") as Vector3)
	var at := Vector3(chest.x * 0.6 - 0.06, clampf(chest.y - 0.3, 0.84, 1.2), chest.z - 0.5 + _guard_hit * 0.12)
	var turn := Vector3(-0.1 + _guard_hit * 0.3, 0.12, 0.03)
	if not up:
		at = Vector3(chest.x - 0.62, clampf(chest.y - 0.55, 0.78, 1.0), chest.z - 0.12)
		turn = Vector3(0.15, 1.25, 0.12)
	elif mode == CHARGE or charging and mode == WINDUP:
		turn.x = -0.3 # leaning into it
		at.y = maxf(0.84, at.y - 0.06)
	var k := 1.0 - exp(-14.0 * delta)
	_shield.position = _shield.position.lerp(at, k)
	var arm: SkeletonModifier3D = Recoil.on(vis)
	if arm and not far:
		_shield.position -= (global_basis.inverse() * (arm.get("slack") as Vector3)).limit_length(0.2)
	_shield.rotation = _shield.rotation.lerp(turn, k)
	_guard.visible = _guard_hit > 0.02
	_guard.set_instance_shader_parameter("hit", _guard_hit)


func _weapon_at() -> Vector3:
	if _shield:
		return _shield.global_transform * Vector3(0.3, 0.5, -0.2)
	if _weapon and _weapon.is_inside_tree():
		return _weapon.global_transform * Vector3(0, -0.4, 0)
	return muzzle()


## The man beside him just took one: he starts, gives a step, and the rest of what he was doing is forgotten.
func wince(from: Vector3, push: Vector3) -> void:
	if not alive or mode == STAGGER or mode == DOWN or Duet.busy(self):
		return
	if mode == IDLE:
		alert(true)
	var away := global_position - from
	away.y = 0.0
	var r: SkeletonModifier3D = Recoil.on(vis) if not far else null
	if r:
		r.call("strike", away if away.length() > 0.3 else push, 0.5, false)
	if mode == CHASE and engage_t < 0.0:
		_wince_t = 0.35
		_pace_t = U.clock + 0.9
		if not mounted:
			anim("flinch")


## A mate went down: he closes up, fists first.
func step_in(late: float) -> void:
	if alive and mode == CHASE and not gunner:
		_surge_t = 0.9 + late
		_pace_t = U.clock + 1.2
		cool = minf(cool, 0.8)
		if _gesturing() and not mounted and variant != "brute":
			anim("")


func muzzle() -> Vector3:
	return global_position + Vector3.UP * 1.35 - global_transform.basis.z * 0.55


## A blow that leaves him alive. A light one rocks him back a step or wrings him round, one from above drives him to
## his knees, a heavy one (or the second light one) puts him on the floor for a moment.
func _reel(damage: float, impulse: Vector3) -> void:
	var combat := get_tree().get_first_node_in_group("combat")
	var how: String = combat.get("strike") if combat else "light"
	var solid := mounted or variant == "brute"
	if not solid and (how == "heavy" or how == "air"):
		knock_down(impulse)
		return
	# (the same roll of the dice as before: a fight rolls what it rolled)
	var hurt_ := not solid and hp < max_hp * 0.6 and randf() < 0.45
	if (U.player_vel() * Vector3(1, 0, 1)).length() > 5.0:
		knock = _off_the_line(knock).limit_length(4.5) # out of the board's way, or he is pushed along before it
	elif how == "light" and knock.length() < 6.0: # a step back and his weight gone, not a ride across the yard
		knock *= 0.6
	_flung = Vector3(knock.x, 0.0, knock.z)
	_set_mode(STAGGER)
	mode_t = randf_range(-0.55, -0.15)
	if how == "light" and not solid and randf() < 0.6:
		_whirl = _side_of(impulse) * randf_range(0.9, 1.7)
		mode_t -= 0.2
	if how != "light" and not far:
		anim("stagger")
		mode_t = minf(mode_t, -0.45)
	elif hurt_: # a light blow floors nobody; a man already hurt reels twice as long over it
		mode_t = -1.0
		if not far:
			anim("stagger")


static var _ups := 0.0
func _rising() -> float:
	return knock.y if not alive else (_flung.y if _flung != Vector3.ZERO else velocity.y)


var _flung := Vector3.ZERO ## the speed a blow has given him, still to come
var _ko_due := false


func _hush_ko() -> void:
	var label: Label3D = Fx._ko
	if label == null or not is_instance_valid(label):
		return
	var rise: Variant = label.get_meta("tween") if label.has_meta("tween") else null
	if rise is Tween:
		(rise as Tween).kill()
	label.visible = false
	_ko_due = true


## "KO" over a man who is on the floor, not over one still standing there.
func _say_ko() -> void:
	if dead_t < 0.25 or not _landed and dead_t < 0.8:
		return
	_ko_due = false
	var label: Label3D = Fx._ko
	if label == null or not is_instance_valid(label) or label.visible:
		return # one word says it for all who fell together
	var at := global_position + Vector3.UP * 1.3
	var cam := get_viewport().get_camera_3d()
	label.modulate = Color.WHITE
	label.scale = Vector3.ONE * 0.7
	if cam:
		label.scale *= clampf(cam.global_position.distance_to(global_position) / 5.0, 0.25, 1.0)
		if is_instance_valid(G.player) and Fx._seen_gap(at, G.player.global_position + Vector3.UP * 1.2) < 1.1:
			at.y = maxf(at.y, G.player.global_position.y + 2.5)
	Fx._float(label, at, 0.25, 0.7)


## Off his feet, but not out: he falls like a beaten man, lies there a moment and gets up in his own way.
func knock_down(push: Vector3) -> void:
	if mounted or variant == "brute":
		return
	var flat := Vector3(push.x, 0, push.z)
	unpair("knocked down")
	_set_mode(DOWN)
	_whirl = 0.0
	_blow = "thrown"
	flat = _off_the_line(flat)
	knock = flat.limit_length(8.0)
	_flung = Vector3(knock.x, 2.5, knock.z)
	_start_fall(flat)
	if not far:
		var fist := get_tree().get_first_node_in_group("combat")
		Fold.on(vis, self, flat, fist != null and fist.get("hitting") == "jaw", 0.0)
		_launch_body(_between(push, flat))
	var due: Variant = vis.get("_clip")
	if due is Dictionary and (due as Dictionary).has("ground"):
		vis.set("_rate", clampf((float(due.ground) - float(vis.get("_clip_t"))) / 0.42, 0.8, 3.0))
	_rise = (_last_rise + randi_range(1, 2)) % 3
	_last_rise = _rise
	_ups = fmod(_ups + 0.47, 0.76) # men felled together never get up together
	_up_at = 0.7 + _ups * 1.3 + (0.3 if _rise == 1 else 0.0)


func _get_up(delta: float) -> void:
	_move = Vector3.ZERO
	if _fall_yaw != INF and mode_t < 0.5:
		rotation.y = lerp_angle(rotation.y, _fall_yaw, 1.0 - exp(-14.0 * delta))
	var up := str(vis.call("current_action")) if vis.has_method("current_action") else ""
	var rising := up == "getup" or up.begins_with("move_up") or up == "move_kip_up"
	if mode_t >= _up_at and _up_at > 0.0:
		# one after another: never two heaving themselves up in the same breath
		if U.clock - _rose_at < 0.3 and U.clock >= _rose_at:
			return
		_rose_at = U.clock
		_up_at = -mode_t
		# springs up; pushes himself up over one side; or takes his time
		if _rise == 0 and radius < 0.45 and vis.get("_fell") == "back" and not far and Moves.has("kip_up"):
			vis.set("downed", false)
			if Moves.play(vis, "kip_up", {"blend": 0.25, "rate": randf_range(1.15, 1.4)}):
				var fold: SkeletonModifier3D = (vis.get("skeleton") as Skeleton3D).get_node_or_null("Fold") as SkeletonModifier3D
				if fold: # it only lets go for the get-ups it knows
					fold.active = false
				return
		var how: String = ["", "up_side", "up_front" if vis.get("_fell") == "front" else "up_back"][_rise]
		if Moves.blow(how).size() > 0 and not far:
			vis.set("downed", false)
			if Moves.fight(vis, how, -1.0, {"rate": randf_range(1.35, 1.8), "blend": 0.3}):
				return
		anim("getup")
		var clip: Variant = vis.get("_clip")
		if _rise == 2 and clip is Dictionary and not (clip as Dictionary).is_empty():
			var other: Dictionary = vis.call("_baked", "getup_%s_m" % ("front" if vis.get("_fell") == "front" else "back"))
			if not other.is_empty():
				vis.set("_clip", other)
		vis.set("_rate", float(vis.get("_rate")) * [1.35, 1.0, 1.05][_rise] * randf_range(0.88, 1.12))
		return
	if _up_at > 0.0:
		return
	var t := mode_t + _up_at # since he started
	if _rise == 1 and up == "getup" and vis.get("_clip") is Dictionary and (vis.get("_clip") as Dictionary).has("length"):
		# half way, on one knee, he needs a breath
		var part := float(vis.get("_clip_t")) / maxf(0.1, float(vis.get("_clip").length))
		if part > 0.5 and part < 0.56:
			vis.set("_rate", 0.12)
		elif part >= 0.56:
			vis.set("_rate", 1.3)
	if t > 0.3 and not rising or t > 3.0:
		if vis.get("downed") == true:
			recover()
		cool = maxf(cool, randf_range(0.3, 0.9))
		_risen = U.clock
		_square_up()
		_set_mode(CHASE)


## Lying on the floor he hides nobody. And whoever is coming for the skater is the man to look at: he goes only when the
## lens is all but in him. (Not Voss's crew: between the lens and the Baron they stay out of the picture.)
func stays() -> bool:
	return super() or mode == DOWN or tag != "boss_wave" and (winding() or engage_t >= 0.0)


## The brute's shield eats anything from the front unless it comes from the air or he is recovering.
func blocks(impulse: Vector3, source: String) -> bool:
	if variant != "brute" or mode == RECOVER or open_t > 0.0 or (source != "bash" and source != "coin"):
		return false
	var arm := get_tree().get_first_node_in_group("combat")
	if source == "bash" and (U.player_state() == 1 or arm and arm.get("strike") == "air"):
		return false
	return (-global_transform.basis.z).dot(Vector3(impulse.x, 0, impulse.z).normalized()) < -0.3


func take_hit(damage: float, impulse: Vector3, source: String) -> void:
	if not alive:
		return
	unpair("hit")
	part()
	if blocks(impulse, source):
		var front := global_position + Vector3.UP * 1.2 - global_transform.basis.z * 0.8
		Fx.impact(front, -impulse, Color("9db4ff"), 0.9)
		_guard_hit = 1.0
		var arm: SkeletonModifier3D = Recoil.on(vis)
		if arm:
			arm.call("strike", impulse, 0.45, false)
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
	if source != "pin": # the white flash is for the man he hit, not for everyone that man fell on
		_mark_hit(0.0 if beside else 0.35)
	super(damage, impulse, source)
	if alive:
		if mode == IDLE and crowd:
			crowd.call("alert_crew", self)
		if mode == DOWN and _up_at > 0.0:
			_up_at = maxf(_up_at, mode_t + 0.5) # kicked while he is down: he stays there a little longer
		elif source == "bash":
			_reel(damage, impulse)
		else:
			_set_mode(STAGGER)


func _on_death(source: String) -> void:
	# thrown off the board he may cross it: a beaten man does not bounce off the skater like off a wall
	if G.player is PhysicsBody3D:
		add_collision_exception_with(G.player)
	_laser.visible = false
	_marker.visible = false
	_ring.visible = false
	_pound_ring.visible = false
	if _sign:
		_sign.visible = false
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
		var arm: SkeletonModifier3D = Recoil.on(vis)
		if arm:
			arm.set("hold", null)
		Debris.fling(_shield, throw * 0.7)
		U.sfx_at("break_metal", global_position, -6.0)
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
	Fx.ko(self, height) # the burst now; the word when he is down (_say_ko)
	_hush_ko()
	U.sfx_at("money", global_position)
	G.add_money(randi_range(15, 35))
	G.add_special(0.08)
