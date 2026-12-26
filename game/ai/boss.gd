extends "actor.gd"
## Baron Voss, three phases in the arena circle.
## 1 The Throne: a hover chariot circles the skater; he shoots, lobs exploding coins and calls crews.
##   Grind the three power couplings to cut his shield, then ramp into him to knock the throne down.
## 2 The Duel: on foot. Punch combo, gauntlet shockwave (ollie it), charge (sidestep it, he hits a
##   pillar and is open for three hits), and he grabs the board of a skater who stands still.
## 3 Everything Burns: the throne wreck burns, limo rams, low and high lasers, gold after-images.
##   Overclock and bash finishes him.
## A death in the fight restarts the phase it happened in (static checkpoint).

const Plain := preload("res://look/plain.gd")
signal boss_defeated
signal fall_seen ## his fall has been shown: the page that says so may come
const FALL_SHOW := 3.0 ## seconds, on the clock on the wall

enum { INTRO, THRONE, IDLE, SLAM_WARN, SLAM, DASH_WARN, DASH, STUNNED, LASER, SWIPE, GRAB_WARN, GRAB, FALL }

const ArenaT := preload("arena.gd")
const SeatT := preload("seat.gd")
const GestureT := preload("gesture.gd")
const Debris := preload("debris.gd")
const LensT := preload("lens.gd")
const HEX := preload("shaders/hex.gdshader")
const Vfx := preload("res://look/vfx.gd")

const TITLE := "BARON VOSS"
const SIGN_REST := 0.9 ## one word for one beam, or one burst
const TITLE_NAME := "Baron Voss"
const PHASE_NAMES: PackedStringArray = ["", "THE THRONE", "THE DUEL", "EVERYTHING BURNS"]
const ARENA := 14.0 ## how far from the centre he goes
const SIZE := 2.15 ## Voss himself: a head and shoulders over anyone
const THRONE_SIZE := 1.25
const DECK := 1.6 ## throne deck above the floor
const OVER_HIM := 1.5 ## metres it rises when he and the chariot are about to meet: at deck height it hung over him, in the lens
const LIGHT_COIN := 30.0 ## blaster coins below this only scratch the shield
const STUN_CAP := 40.0 ## most one blow takes while he is open
const OPENINGS := 3.0 ## openings a phase of the duel is worth: one good read never ends a phase
const STING := 1.5 ## what a thousand points banked in front of him cost him
const LAST_STAND := 50.0 ## what he keeps in the last phase until his beams and the limo have been through the arena
const BREATHER := 10.0 ## health back for each phase won
const BITE := 0.98 ## all his damage at once
const RAMP_REST := 12.0 ## seconds before another ramp strike hurts him outside an opening
const PUNCH_AT: PackedFloat32Array = [0.85, 1.3, 1.8]
const LUNGE := 23.0 ## his charge, metres a second
const RAIL_REACH := 11.0 ## how far a rail under current throws its arc
const RAIL_BITE := 5.0 ## a sting at speed, a fall for one who dawdles on it
const FIRST_BLOW := 0.65 ## of what an opening is worth, at the least: the staged hit is the big one
const PARRY_SHARE := 0.4 ## a parried blow opens him for a moment: this much of what a dodged charge is worth
const RAIL_SHARE := 0.3 ## and so does the spark when somebody grinds one of the terrace's rails right beside him
const RAIL_REST := 9.0
const LAMP_SHARE := 0.6 ## and a mast across the shoulders
const TELL := 0.45 ## throne: his body says what is coming this long before the floor does
const REACH := 5.0 ## metres he runs up before the first punch leaps
const LEAP := 0.36 ## the first punch leaps: its landing circle locks this long before it hits
const RAM_WARN := 0.95
const FLANK := 1.5 ## throne: how far round from straight ahead he drifts, radians
const IN_THE_WAY := 2.2 ## metres from the lens's sight line to the skater: the throne nearer than that hides them
const CLEAR := 14.0 ## m/s, sideways out of there
const SWING := 1.2 ## radians round the skater the throne heads for at a time, so its way goes round him and not across
## What to do about him: Della says it on the radio, but only once the same attack of his has caught the skater twice:
## until then the picture does the teaching. Missions plays his own taunts.
const WARNINGS := {
	1: "Three couplings feed the shield. Grind them. Red lane: get out of it.",
	2: "Leave the circle. Jump the shockwave. Turn out of the charge, then hit him.",
	3: "Red beam: jump. Gold beam: duck. Overclock and bash to finish.",
}

const COACH := "DELLA"
## His recorded threats, word for word (story/lines.json).
const THREATS := {
	"taunt_1": "Skate faster. I'd hate to bore my own bodyguards.",
	"taunt_2": "Every board breaks, Mister Money. So do kneecaps.",
	"taunt_3": "I bought this city. I kept the receipt.",
	"taunt_4": "Enough! Nobody dents the jaw!",
}
const GLOATS: PackedStringArray = ["taunt_2", "taunt_1"]

static var checkpoint := 1
static var _caught: Dictionary = {} ## attack -> times it has landed, over every try of this fight
static var _taught: Dictionary = {} ## phase -> she has said her piece about it
const PATIENT := 14.0 ## shield down and no ramp strike for this long: then she says how
static var _sheen: ShaderMaterial
static var _before := "" ## the track he interrupted

var phase := 1
var center := Vector3.ZERO
var mode := INTRO
var mode_t := 0.0
var attack_i := -1
var dash_dir := Vector3.FORWARD
var dash_len := 0.0
var ring_r := 0.0
var sweep := 0.0
var sweep_high := false
var shield_down := false
var open_hits := 0 ## blows landed in this opening
var limo_t := 3.0
var limo: Node3D
var limo_dir := Vector3.FORWARD
var limo_from := Vector3.ZERO
var limo_p := -1.0
var arena: Node3D
var _throne: Node3D
var _gun: Node3D ## the barrel in the boar's mouth: what he shoots with
var _muzzle: Node3D
var _gun_glow: MeshInstance3D
var _gun_orb: MeshInstance3D
var _stuck_t := -1.0 ## shield down and nobody has ridden into him
var _marks: Array = [] ## where a beam meets something: [sparks, glow]
var _roots: Array[MeshInstance3D] = [] ## the two beams from his fists down to their height
var _orbs: Array[MeshInstance3D] = []
var _burn_t := 0.0
var _shield_fx: MeshInstance3D
var _shimmer := 0.0
var _vel := Vector3.ZERO
var _orbit := 0.0
var _clock := 0.0
var _attack_t := 1.4 ## throne: until the next attack
var _aim_len := 1.0
var _aim_ring: MeshInstance3D
var _orb: MeshInstance3D
var _aim_t := -1.0 ## throne: shot being lined up
var _aim_at := Vector3.ZERO
var _shots := 0
var _crew_t := 0.0
var _kick_t := 9.0
var _still_t := 0.0
var _grab_cd := 6.0
var _punch := 0
var _stun_len := 3.2
var _window := 0.0 ## what this opening can still cost him
var _ramp_ready := 0.0
var _rocked := false ## the throne has taken its first ramp strike
var _dash_hit := false
var _slam_hit := false
var _limo_hit := false
var _show_on := false ## the last phase opens with his beams and the limo, and nothing the skater does holds that up
var _limo_seen := false ## it has driven through the arena
var _laser_seen := false ## and his beams have swept it
var _shaken := false ## he has said that he shakes it off
var _high_next := false
var _beam_cool := 0.0
var _warned_finish := false
var _finish := false
var _ram := 0 ## throne: 1 lining up, 2 running
var _ram_t := 0.0
var _ram_dir := Vector3.FORWARD
var _ram_len := 0.0
var _ram_hit := false
var _leap_to := Vector3.INF
var _seat: SkeletonModifier3D
var _arms: SkeletonModifier3D ## gesture.gd: what he does with them before each attack from the throne
var _tell := -1 ## throne: the attack he is announcing
var _tell_t := 0.0
var _rail_ready := 0.0
var _swung := -1 ## the punch whose arm is already on its way
var _gold_ring: MeshInstance3D
var _lamp_told := false
var _came := true ## the last slam from far off became a run at him; the first one of the duel never does
var _sits: Moves.Throne ## how he sits when the captured moves are there; seat.gd is for when they are not
var _ramp := Vector3.ZERO
var _ramp_t := 0.0
var _curve := 0.0 ## how fast the skater is turning, radians a second
var _was_vel := Vector3.ZERO
var _slams := 0
var _far_t := 0.0
var _lob_cd := 3.0
var _gesture_t := 2.0
var _limo_strip: MeshInstance3D
var _strip: MeshInstance3D
var _lens: RefCounted = LensT.new()
var _hull_parts: Array[MeshInstance3D] = []
var _hull := 0.0 ## how far the throne has given way because the skater is right under it
var _hull_skins: Array[BaseMaterial3D] = []
var _holed := false ## it wears the dotted materials just now
var _ring: MeshInstance3D
var _charge: MeshInstance3D ## light gathering: at the muzzle, at his fists
var _charge_lamp: OmniLight3D
var _rail_hurt := 0.0
var _swipe_ring: MeshInstance3D
var _sight: MeshInstance3D
var _stun_star: MeshInstance3D
var _halo: MeshInstance3D
var _mark: MeshInstance3D
var _glow_disc: MeshInstance3D
var _gauntlet: Node3D
var _fist_lamp: OmniLight3D
var _jaw := 0.0
var _wreck: Node3D
var _wreck_at := Vector3.ZERO ## where it comes to rest
var _key: OmniLight3D
var _rim: OmniLight3D
var _lasers: Array[MeshInstance3D] = []
var _safe_word: Label3D ## why a beam that went through him did him no harm
var _safe_edges: Array[MeshInstance3D] = [] ## and the flash along its two edges
var _safe_rest := 0.0
var _chips: Array[GPUParticles3D] = [] ## sparks where the blades end
var _speed := Vector3.ZERO ## on foot: what he weighs, he has to get moving and to stop
var _ring_at := -1.0 ## off his throne: Della has said her line, and then comes the ring she speaks of
var _up_since := -1.0
var _rang := false
var _down_there := false ## he has landed
var _ring_first := false ## the first thing he does off his throne is still to come
var _told_at := -100.0
var _steps := 0.0
var _bombs: Array[Dictionary] = []
var _ghosts: Array[Node3D] = []
var _trail: Array[Transform3D] = []
var _trail_t := 0.0
var _advice := "" ## waiting for whoever is talking to finish
var _advice_s := 0.0
var _advice_t := 0.0
var _threat_end := 0.0
var _threat_next := 0.0
var _gloats := 0
var _fans: Array[Node3D] = []



func _init() -> void:
	super()
	hostile = true
	kind = "boss"
	hp = 600.0
	max_hp = 600.0
	height = 1.7
	radius = 0.55


func _ready() -> void:
	super()
	if center == Vector3.ZERO:
		center = global_position
	vis.scale = Vector3.ONE * SIZE
	_dress()
	_build_throne()
	_hull_parts.assign(_throne.find_children("*", "MeshInstance3D", true, false))
	if tag == "warm": # the loading screen draws a second throne in the dotted ones, so the fight builds nothing
		var shown: Array[MeshInstance3D] = []
		for m in _hull_parts: # the meshes alone: a copy of the whole throne would bring its jets
			var twin := MeshInstance3D.new()
			twin.mesh = m.mesh
			twin.material_override = m.material_override
			add_child(twin)
			twin.global_transform = m.global_transform
			shown.append(twin)
		_wear(shown, true)
	_build_furniture()
	arena = ArenaT.new()
	add_child(arena)
	arena.build(center)
	_lens.add(arena)
	for mast in arena.masts:
		mast.foe = self
		mast.landed.connect(_mast_down)
	G.player_down.connect(_on_player_down)
	G.combo_banked.connect(_on_banked)
	if checkpoint >= 2:
		_resume(checkpoint)
	else:
		global_position = center + Vector3(0, 9.0, -11.0)
		_vel = Vector3.ZERO
	reset_physics_interpolation()
	_emit_hp()
	_music_on()
	_screens()
	U.sfx("heat_up")


## His chest: what the camera, the coins and the tethers aim at.
func focus_point() -> Vector3:
	return global_position + Vector3.UP * (0.14 + 0.9 * SIZE if phase == 1 else 1.25 * SIZE)


func aim_point() -> Vector3:
	return focus_point()


func winding() -> bool:
	return alive and (_ram == 1 or mode == SWIPE and _punch == 0 or mode == DASH_WARN or mode == SLAM_WARN or mode == GRAB_WARN or _aim_t > 0.0)


func urgency() -> float:
	return clampf(mode_t / 0.8, 0.0, 1.0)


func think(_dt: float) -> void:
	pass


# --- building ----------------------------------------------------------------

## A warm key on his face, a gold rim behind, and a rim sheen on the body so he never melts into the city.
func _dress() -> void:
	if _sheen == null:
		var sheen := Shader.new()
		sheen.code = """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.5);
	ALBEDO = tint.rgb * rim * 0.5;
}
"""
		var mat := ShaderMaterial.new()
		mat.shader = sheen
		mat.set_shader_parameter("tint", Color(0.42, 0.5, 0.58)) # cold and thin: gold round him made him one more part of the gold behind
		_sheen = mat
	for m: Node in vis.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_overlay = _sheen
	# the lamps are dimmed by their colour, _process sets their energy; the one cold edge comes from look/characters.gd
	# neutral and from the front: warm light on a gold throne made it one more gold tower of the skyline behind it
	_key = _lamp(self, Color(0.64, 0.61, 0.6), 3.2, 9.5, Vector3(1.4, 4.4, -3.4))
	_rim = _lamp(self, Color(0.2, 0.23, 0.26), 1.0, 5.5, Vector3(-1.0, 4.2, 1.4))


func _lamp(parent: Node, color: Color, energy: float, reach: float, at: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.position = at
	l.distance_fade_enabled = true
	l.distance_fade_begin = 60.0
	parent.add_child(l)
	return l


func _metal(color: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.85
	m.roughness = rough
	return Plain.tidy(m)


func _cyl(top: float, bottom: float, tall: float, sides: int = 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = tall
	c.radial_segments = sides
	c.rings = 0
	return c


## The chariot: deck, prow, two thruster nacelles and a high black back that frames him, his V on top.
func _build_throne() -> void:
	_throne = Node3D.new()
	_throne.scale = Vector3.ONE * THRONE_SIZE
	add_child(_throne)
	if not _wear_model():
		_box_throne()
	_build_gun()
	var sk: Variant = vis.get("skeleton")
	if sk is Skeleton3D:
		_seat = SeatT.new()
		(sk as Skeleton3D).add_child(_seat)
		_arms = GestureT.new()
		(sk as Skeleton3D).add_child(_arms)
		_arms.active = false
		_sits = Moves.Throne.new(vis as Humanoid)
	var belly := _throne.find_child("lamp_belly", true, false) as Node3D
	_lamp(belly if belly else _throne, Color(1.0, 0.45, 0.12), 0.9, 5.0, Vector3.ZERO if belly else Vector3(0, -1.0, 0))
	# his shadow on the floor: where he is, without a pool of light over the skater
	_glow_disc = U.disc(self, Color.BLACK, 2.3)
	_glow_disc.material_override = U.glow(Color(0.0, 0.0, 0.0, 0.5), 1.0)


const THRONE_MODEL := "res://assets/models/throne.glb"


const PIVOT := Vector3(0, -0.06, -1.95)


## A cannon out of the boar's mouth: black barrel, three gold coils, a hot ring at the mouth.
func _build_gun() -> void:
	_gun = Node3D.new()
	_gun.position = PIVOT
	_throne.add_child(_gun)
	var black := _metal(Color("15121c"), 0.3)
	var gold := _metal(Color("c8962a"), 0.3)
	U.mesh_node(_cyl(0.13, 0.17, 1.0, 14), black, _gun, Vector3(0, 0, -0.4)).rotation.x = -PI * 0.5
	for i in 3:
		U.mesh_node(_cyl(0.2 - i * 0.012, 0.2 - i * 0.012, 0.09, 14), gold, _gun, Vector3(0, 0, -0.18 - i * 0.24)).rotation.x = -PI * 0.5
	U.mesh_node(_cyl(0.19, 0.15, 0.2, 14), gold, _gun, Vector3(0, 0, -0.93)).rotation.x = -PI * 0.5
	_gun_glow = U.mesh_node(_cyl(0.11, 0.11, 0.03, 14), U.glow(U.HOSTILE, 1.6), _gun, Vector3(0, 0, -1.04))
	_gun_glow.rotation.x = -PI * 0.5
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0, 0, -1.08)
	_gun.add_child(_muzzle)


func _screens() -> void:
	var tv := preload("arena_screens.gd").new()
	arena.add_child(tv)
	tv.build(center, self)


## The modelled throne. False while the file is missing.
func _wear_model() -> bool:
	var file := load(THRONE_MODEL) as PackedScene if not ArenaT.plain and ResourceLoader.exists(THRONE_MODEL) else null
	if file == null:
		return false
	var made := file.instantiate() as Node3D
	_throne.add_child(made)
	for side: String in ["L", "R"]:
		var fan := made.find_child("fan_" + side, true, false) as Node3D
		if fan:
			_fans.append(fan)
		var nozzle := made.find_child("jet_" + side, true, false) as Node3D
		var jet := _fire(nozzle if nozzle else _throne, Vector3.ZERO if nozzle else Vector3(-1.55 if side == "L" else 1.55, -0.5, 0.3), 22, 0.14, -3.5, 0.35)
		jet.local_coords = false
		if nozzle:
			jet.rotation.x = -PI * 0.5 # out of the back of the engine
	return true


## Stand-in built from boxes, for when the model is not there.
func _box_throne() -> void:
	var gold := _metal(Color("c8962a"), 0.28)
	var black := _metal(Color("14101a"), 0.45)
	var red := _metal(Color("6a0a18"), 0.35)
	var trim := U.glow(U.GOLD, 0.95)
	U.mesh_node(_cyl(1.2, 0.8, 0.3, 8), black, _throne, Vector3(0, -0.02, 0))
	var lip := U.ring(_throne, U.GOLD, 1.24, 0.06, 0.7)
	lip.top_level = false
	lip.position.y = 0.12
	lip.scale = Vector3(1, 0.5, 1)
	var belly := U.ring(_throne, U.CRIMSON, 0.86, 0.07, 0.8)
	belly.top_level = false
	belly.position.y = -0.2
	belly.scale = Vector3.ONE
	var prow := PrismMesh.new()
	prow.size = Vector3(1.1, 1.0, 0.26)
	var nose := U.mesh_node(prow, red, _throne, Vector3(0, -0.02, -1.45))
	nose.rotation.x = -PI * 0.5
	for x: float in [-1.0, 1.0]:
		var pod := U.mesh_node(_cyl(0.24, 0.34, 1.9, 12), red, _throne, Vector3(x * 1.55, -0.08, 0.15))
		pod.rotation.x = -PI * 0.5
		U.mesh_node(_cyl(0.36, 0.36, 0.14, 12), gold, _throne, Vector3(x * 1.55, -0.08, -0.45)).rotation.x = PI * 0.5
		U.mesh_node(U.box(Vector3(0.5, 0.1, 0.6)), gold, _throne, Vector3(x * 1.15, -0.05, 0.2))
		U.mesh_node(U.box(Vector3(0.05, 0.05, 1.7)), trim, _throne, Vector3(x * 1.88, -0.08, 0.15))
		var jet := _fire(_throne, Vector3(x * 1.55, -0.5, 0.3), 22, 0.14, -3.5, 0.35)
		jet.local_coords = false
		# blades fanning up behind the seat
		for i in 3:
			var blade := U.mesh_node(U.box(Vector3(0.16, 2.3 - i * 0.45, 0.08)), gold, _throne, Vector3(x * (0.85 + i * 0.27), 1.5 - i * 0.28, 0.95))
			blade.rotation.z = -x * (0.2 + i * 0.22)
			U.mesh_node(U.box(Vector3(0.18, 0.09, 0.1)), trim, blade, Vector3(0, 1.15 - i * 0.22, 0))
		U.mesh_node(U.box(Vector3(0.07, 2.5, 0.1)), trim, _throne, Vector3(x * 0.74, 1.35, 0.9))
		var arm := U.mesh_node(U.box(Vector3(0.14, 1.5, 0.1)), trim, _throne, Vector3(x * 0.34, 3.5, 0.9))
		arm.rotation.z = -x * 0.46
	U.mesh_node(U.box(Vector3(1.42, 2.55, 0.14)), black, _throne, Vector3(0, 1.38, 0.96))
	# the seat he lounges in, with arms to rest an elbow on
	U.mesh_node(U.box(Vector3(1.0, 0.62, 0.9)), red, _throne, Vector3(0, 0.42, 0.48))
	for x: float in [-1.0, 1.0]:
		U.mesh_node(U.box(Vector3(0.16, 0.16, 0.95)), gold, _throne, Vector3(x * 0.62, 1.12, 0.42))
		U.mesh_node(U.box(Vector3(0.12, 0.62, 0.12)), black, _throne, Vector3(x * 0.62, 0.74, 0.05))


static var _flames: Dictionary = {} ## "size speed" -> [process material, quad]


static func _flame(size: float, speed: float) -> Array:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP * signf(speed)
	pm.spread = 14.0
	pm.initial_velocity_min = absf(speed) * 0.6
	pm.initial_velocity_max = absf(speed)
	pm.gravity = Vector3(0, 1.5, 0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size * 2.4
	var m := StandardMaterial3D.new()
	m.albedo_texture = ArenaT.soft_dot()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_fog = true
	m.albedo_color = Color(1.0, 0.45, 0.08, 0.5)
	q.material = Plain.tidy(m, true)
	return [pm, q]


## Flames and thruster streams: additive quads, a handful each.
func _fire(parent: Node, at: Vector3, amount: int, size: float, speed: float, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the finished flame is kept for good: when the last one goes its shaders go too, and every later
	# Voss would compile them again in the middle of play
	var key := "%s %s" % [size, speed]
	if not _flames.has(key):
		_flames[key] = _flame(size, speed)
	p.process_material = _flames[key][0]
	p.draw_pass_1 = _flames[key][1]
	p.position = at
	parent.add_child(p)
	return p


func _build_furniture() -> void:
	var hex := ShaderMaterial.new()
	hex.shader = HEX
	_shield_fx = U.mesh_node(U.sphere(2.3, 32), hex, self, Vector3(0, 1.8, 0))
	_shield_fx.visible = false
	_swipe_ring = U.arc(self, U.HOSTILE, 2.6, true)
	_gold_ring = U.arc(self, Color("ffd05a"), 2.6, true) # his fists can be parried, like anybody's
	_ring = Vfx.wave_wall(self)
	_charge = Vfx.orb(self)
	_charge_lamp = _lamp(self, U.HOSTILE, 0.0, 7.0, Vector3.ZERO)
	_charge_lamp.top_level = true
	_sight = U.blade(self)
	_gun_orb = Vfx.orb(self)
	_gun_orb.visible = false
	for i in 4:
		var glow := Vfx.orb(self)
		glow.visible = false
		_marks.append([_sparks(), glow])
	for i in 2:
		_roots.append(U.blade(self))
		var held := Vfx.orb(self)
		held.visible = false
		_orbs.append(held)
	_aim_ring = U.arc(self, U.HOSTILE, 1.0, true)
	_orb = U.mesh_node(U.sphere(0.2, 12), U.glow(U.HOSTILE, 1.3), self)
	_orb.top_level = true
	_orb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_orb.visible = false
	for i in 2:
		_lasers.append(U.blade(self))
		var chips := _fire(self, Vector3.ZERO, 44, 0.1, 8.0, 0.4)
		chips.top_level = true
		chips.emitting = false
		_chips.append(chips)
	_safe_word = Fx.glyph(self, "", Color(0.75, 0.96, 1.0), 0.0)
	_safe_word.top_level = true
	_safe_word.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_safe_word.no_depth_test = true
	_safe_word.outline_size = 30
	for i in 2:
		_safe_edges.append(U.beam(self, Color(0.8, 0.97, 1.0), 0.05, 4.0))
	_stun_star = U.ring(self, U.GOLD, 0.55, 0.12)
	_stun_star.top_level = false
	_stun_star.position.y = 1.95 * SIZE + 0.4
	_stun_star.visible = false
	_halo = U.ring(self, U.GOLD, 1.15, 0.06, 0.7)
	# a gold chevron over his head: the eye finds it from across the terrace
	_mark = U.mesh_node(_cyl(0.3, 0.0, 0.42, 4), U.glow(U.GOLD, 1.0), self)
	_gauntlet = Node3D.new()
	_gauntlet.top_level = true
	_gauntlet.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_gauntlet)
	_fist_lamp = _lamp(_gauntlet, U.GOLD, 0.7, 2.5, Vector3.ZERO) # the gauntlet itself is part of his model
	_gauntlet.visible = false
	var coin := _cyl(0.34, 0.34, 0.1, 14)
	var coin_mat := U.glow(U.GOLD, 1.0)
	for i in 3:
		var n := Node3D.new()
		n.top_level = true
		add_child(n)
		var made := ArenaT.prop("coin")
		if made:
			n.add_child(made)
			made.rotation.x = PI * 0.5
		else:
			U.mesh_node(coin, coin_mat, n).rotation.x = PI * 0.5
		n.visible = false
		var mark := U.arc(self, U.HOSTILE, 2.2, true)
		_bombs.append({"node": n, "arc": mark, "t": -1.0, "from": Vector3.ZERO, "to": Vector3.ZERO, "dur": 1.3})


static var _spark_parts: Array = []


## Hot grit thrown up where a beam bites.
func _sparks() -> GPUParticles3D:
	if _spark_parts.is_empty():
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.UP
		pm.spread = 75.0
		pm.initial_velocity_min = 2.0
		pm.initial_velocity_max = 7.5
		pm.gravity = Vector3(0, -14.0, 0)
		pm.scale_min = 0.5
		pm.scale_max = 1.3
		pm.particle_flag_align_y = true
		var q := QuadMesh.new()
		q.size = Vector2(0.025, 0.2)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.disable_fog = true
		m.albedo_color = Color(2.6, 1.6, 0.6)
		q.material = Plain.tidy(m)
		_spark_parts = [pm, q]
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = 0.45
	p.process_material = _spark_parts[0]
	p.draw_pass_1 = _spark_parts[1]
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.top_level = true
	p.emitting = false
	add_child(p)
	return p


## A beam ends here: sparks and a knot of light. INF: nothing to show.
func _mark_at(i: int, at: Vector3, color: Color, size: float = 0.9) -> void:
	var sparks: GPUParticles3D = _marks[i][0]
	var glow: MeshInstance3D = _marks[i][1]
	sparks.emitting = at.is_finite()
	glow.visible = at.is_finite()
	if at.is_finite():
		sparks.global_position = at
		Vfx.set_orb(glow, at, size * (1.0 + 0.2 * sin(_clock * 41.0 + i)), color, 1.2)


## How far a ray from `from` along `dir` (flat) runs before the crowd barrier.
func _to_barrier(from: Vector3, dir: Vector3) -> float:
	var o := Vector2(from.x - center.x, from.z - center.z)
	var d := Vector2(dir.x, dir.z).normalized()
	var b := o.dot(d)
	return -b + sqrt(maxf(0.0, b * b - o.length_squared() + 17.4 * 17.4))


## The first rail of this ring that a level beam from `from` crosses, INF for none.
func _rail_cross(from: Vector3, dir: Vector3) -> Vector3:
	var a := Vector2(from.x, from.z)
	var b := a + Vector2(dir.x, dir.z) * 17.0
	var best := Vector3.INF
	var near := INF
	for r: Rail in arena.rails + arena.wheel():
		for i in r.points.size() - 1:
			var p := r.points[i]
			var q := r.points[i + 1]
			var hit: Variant = Geometry2D.segment_intersects_segment(a, b, Vector2(p.x, p.z), Vector2(q.x, q.z))
			if hit == null or absf((p.y + q.y) * 0.5 - from.y) > 0.45:
				continue
			var h: Vector2 = hit
			if a.distance_to(h) < near and a.distance_to(h) > 1.6:
				near = a.distance_to(h)
				best = Vector3(h.x, (p.y + q.y) * 0.5, h.y)
	return best


## Where the line from his muzzle through what he aims at comes to a stop: the rail the skater is riding, else the
## floor, else the barrier.
func _sight_end(muzzle: Vector3) -> Vector3:
	if U.player_state() == 2 and U.player_pos().distance_to(_aim_at) < 2.5:
		return U.player_pos() + Vector3.UP * 0.02
	var way := _aim_at - muzzle
	if way.length() < 0.5:
		return _aim_at
	var flat := Vector2(way.x, way.z).length()
	var far := _to_barrier(muzzle, way) / maxf(flat, 0.1) # in lengths of `way`
	if way.y < -0.05:
		far = minf(far, (center.y + 0.04 - muzzle.y) / way.y)
	return muzzle + way * maxf(far, 1.0)


## Two notches on the HUD's boss bar, one per phase boundary.
func _emit_hp() -> void:
	G.boss_hp.emit("%s  //  %s" % [TITLE, PHASE_NAMES[phase]], hp / max_hp)


## Advice waits for a line that is being spoken instead of cutting it off, up to three seconds; a newer
## piece replaces one still waiting, because by then the old one is wrong.
func _advise(text: String, seconds: float) -> void:
	if tag == "warm":
		return
	_advice = text
	_advice_s = seconds
	_advice_t = 3.0
	_speak(0.0)


## Voss himself: a threat at every turn of the fight, and one when he lands a blow, no more than one in ten
## seconds. `must`: a phase change, which speaks over anything but the story.
func _threaten(id: String, must: bool = false) -> void:
	if tag == "warm" or not must and (U.clock < _threat_next or _advice != "" or not U.voice_free(1)):
		return
	var secs := U.voice(id, THREATS[id], global_position + Vector3.UP * 3.0, 3 if must else 1)
	if secs > 0.0:
		_threat_next = U.clock + secs + 10.0
		_threat_end = U.clock + secs


## He got through: he says so.
func _gloat() -> void:
	_threaten(GLOATS[_gloats % GLOATS.size()])
	if U.clock < _threat_end:
		_gloats += 1


## He fights the man he meets: whoever has been to the shop is faster, shoots harder and wears armour, and without this
## he would walk through him. Only his armour counts here, and never more than it takes off: a blow never costs a man with
## upgrades more than one without.
static func bite() -> float:
	var armor := float(G.upgrade("armor"))
	return BITE * (0.9 + 0.1 * armor + 0.025 * maxf(0.0, armor * (armor - 1.0)))


static func _kit() -> int:
	var kit := 0
	for id: String in G.upgrades:
		kit += int(G.upgrades[id])
	return kit


## He keeps up with a faster skater: his charge, his shockwave, his run and his patience. Never the length of a warning.
static func pace() -> float:
	return clampf(1.0 + 0.012 * (_kit() - 5), 0.95, 1.15)


## And he takes one opening more to bring down for every six upgrades, two at most: with all that speed and firepower
## three were over in a minute. One less for somebody who has bought next to nothing.
static func openings() -> float:
	return OPENINGS + clampf(floorf((_kit() - 4) / 6.0), -1.0, 2.0)


func _hurt(damage: float, from: Vector3, how: String = "heavy", what: String = "") -> void:
	if U.hurt(damage * bite(), from, how, TITLE_NAME):
		_gloat()
		_learn(what)


## One of his attacks has landed. The second time the same one does, she says what to do about this phase, once.
func _learn(what: String) -> void:
	if what == "":
		return
	_caught[what] = int(_caught.get(what, 0)) + 1
	if _caught[what] >= 2 and not _taught.has(phase):
		_taught[phase] = true
		_advise(WARNINGS[phase], 4.8)


func _slow_to_learn(what: String) -> bool:
	return int(_caught.get(what, 0)) >= 2


## How long a man who has just got up is left alone: a second and a half, less for one who has bought himself speed.
static func mercy() -> float:
	return 1.5 - 2.0 * maxf(0.0, pace() - 1.0)


func _speak(delta: float) -> void:
	if _advice == "":
		return
	_advice_t -= delta
	# his own threat is heard out; then the radio
	if U.clock < _threat_end or _advice_t > 0.0 and not U.voice_free(2):
		return
	G.subtitle.emit(COACH, _advice, _advice_s)
	_advice = ""


# --- checkpoints and phases ---------------------------------------------------

func _on_player_down() -> void:
	if alive:
		checkpoint = phase


func _resume(to: int) -> void:
	phase = 2
	_stand()
	hp = max_hp * 2.0 / 3.0
	_throne.visible = false
	_glow_disc.visible = false
	arena.drop_couplings()
	global_position = center
	_wreck_throne(center + Vector3(0, 0, -9.0))
	_set_mode(FALL)
	_ring_first = true
	_rang = false
	_down_there = true
	if to >= 3:
		hp = max_hp / 3.0
		_enter_phase3()


## While he opens the last phase no blow, rail, mast or fall of the skater stops him: the beams and the limo come
## through within four seconds, once each. Whatever would have staggered him he shakes off.
func _shrug() -> void:
	if not _shaken:
		_shaken = true
		G.toast.emit("HE SHAKES IT OFF", "bad")


func _bound(p: int) -> float:
	return max_hp * (3 - p) / 3.0


## Won a phase: he gets some of his breath back, so the next one is not decided by the last.
func _breather() -> void:
	if tag == "warm" or G.hp <= 0.0:
		return
	G.heal(BREATHER)


func _enter_phase3() -> void:
	for mast in arena.masts:
		if mast.down:
			mast.reset()
	_clear_bombs() # a new phase starts on a clean floor
	phase = 3
	_ring_first = false
	attack_i = -1
	_set_mode(IDLE)
	limo_t = 2.0
	_show_on = true
	_limo_seen = false
	_laser_seen = false
	_burn()
	_make_ghosts()
	G.add_special(1.0)
	G.toast.emit("VOSS OVERCLOCKS", "bad")
	_threaten("taunt_4", true)
	arena.burning = true
	for i in 6: # the marble gives: splits round the ring, and they glow
		var a := TAU * i / 6.0 + 0.4
		arena.crack(center + Vector3(cos(a), 0, sin(a)) * (5.0 + fmod(i * 3.7, 9.0)), 1.6 + fmod(i * 1.3, 1.0))
	U.burst(focus_point(), "explosion")
	U.sfx("overclock_on", 0.0, 0.7)
	U.sfx("heat_up")


func _set_mode(m: int) -> void:
	if mode == STUNNED and m != STUNNED and vis:
		recover()
		vis.scale = Vector3.ONE * SIZE
		if arena:
			arena.sink_pillar(0.3)
	mode = m
	mode_t = 0.0
	if m == STUNNED and arena: # the punish window: nothing of stone between the lens and him
		arena.break_pillar()
	if m != IDLE:
		_speed = Vector3.ZERO
		_lean_in(0.0)
	if _arms and phase > 1 and _arms.get("kind") != "":
		_arms.call("drop")
	_beam_sound(false)
	if vis and phase > 1:
		vis.position.y = 0.0
	_stun_star.visible = m == STUNNED
	_swipe_ring.visible = false
	_gold_ring.visible = false
	_ring.visible = false
	_charge_off()
	if arena:
		arena.shock_over()
		arena.beams(Vector3.ZERO, 0.0, Color.BLACK, 0.0)
	for c in _chips:
		c.emitting = false
	for l in _lasers:
		l.visible = false
	_sight.visible = false
	_aim_ring.visible = false
	_orb.visible = false
	_gun_off()
	for i in _marks.size():
		_mark_at(i, Vector3.INF, U.HOSTILE)
	for r in _roots:
		r.visible = false
	for o in _orbs:
		o.visible = false
	if _strip:
		_strip.queue_free()
		_strip = null
	if m == IDLE and phase > 1:
		_do("box_idle", "voss_idle")


## Windups shrink in the last phase but never below half a second.
func _wind(base: float) -> float:
	return maxf(0.52, base * (0.75 if phase == 3 else 1.0))


func _combat() -> Node:
	return get_tree().get_first_node_in_group("combat")


## Play a move by its motion-capture id; bodies or builds without it get the procedural action.
## What he does with it in his seat, where there is a captured move for it (Moves.Throne.DEEDS).
const SEATED := {"laugh": "punch", "taunt_a": "what", "stagger": "mad"}


func _do(clip: String, fallback: String) -> void:
	if phase == 1 and _seat and SEATED.has(clip) and _sits.act(SEATED[clip]):
		return
	anim(clip)
	if vis.has_method("current_action") and vis.call("current_action") != clip:
		anim(fallback)


# --- per frame ----------------------------------------------------------------

func _process(delta: float) -> void:
	super(delta)
	var cam := get_viewport().get_camera_3d()
	if alive and cam and is_instance_valid(G.player):
		var real := delta / clampf(Engine.time_scale, 0.02, 1.0)
		_lens.step(cam.global_position, U.player_pos() + Vector3.UP, real)
		_open_hull(real)


## Right under the flying throne its hull is round him on every side: it gives way in dots for as long as he is there.
## Never by transparency: that moves it to the pass without depth, where gold, iron and lit strips of one mesh stand at
## the same distance and their order changes from frame to frame.
func _open_hull(real: float) -> void:
	var off := global_position - U.player_pos()
	var want := 0.6 if phase == 1 and Vector2(off.x, off.z).length() < 1.9 else 0.0
	if want == _hull:
		return
	_hull = move_toward(_hull, want, real * 8.0)
	_give_way()


static var _dotted: Dictionary = {} ## a material of the throne -> the same one with holes to give, kept for good


## Whole, it wears its own materials and costs what it always did; the dotted ones only while it is giving way.
func _wear(parts: Array[MeshInstance3D], holed: bool) -> void:
	for m in parts:
		if m.material_override:
			if not m.has_meta("whole"):
				m.set_meta("whole", m.material_override)
			var whole: Material = m.get_meta("whole")
			m.material_override = _with_holes(whole) if holed else whole
			continue
		for i in m.mesh.get_surface_count():
			m.set_surface_override_material(i, _with_holes(m.mesh.surface_get_material(i)) if holed else null)


func _with_holes(from: Material) -> Material:
	var whole := from as BaseMaterial3D
	if whole == null or whole.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return from
	if not _dotted.has(whole):
		var made := whole.duplicate() as BaseMaterial3D
		made.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		_dotted[whole] = made
	var skin: BaseMaterial3D = _dotted[whole]
	if not skin in _hull_skins:
		_hull_skins.append(skin)
	return skin


## The engine's own dithered distance fade, with its two distances so far apart that every metre of the throne gives the
## same share: smoothstep(near, far, anything close) is the part that stays.
func _give_way() -> void:
	if (_hull > 0.0) != _holed:
		_holed = _hull > 0.0
		_wear(_hull_parts, _holed)
	const SPAN := 100000.0
	var at := 0.5 - sin(asin(1.0 - 2.0 * (1.0 - _hull)) / 3.0) # smoothstep turned round
	for skin in _hull_skins:
		skin.distance_fade_min_distance = -SPAN * at
		skin.distance_fade_max_distance = SPAN * (1.0 - at)


## A path across the arena is painted only where it concerns the skater: some steps before him and a few behind.
func _paint(lane: MeshInstance3D, from: Vector3, dir: Vector3, length: float, width: float, k: float) -> void:
	var along := clampf((U.player_pos() - from).dot(dir), 0.0, length)
	var a := maxf(0.0, along - 6.0)
	var b := minf(length, maxf(along + 3.5, a + 4.0))
	if crowd:
		crowd.call("may_warn", self)
	U.set_lane(lane, Vector3(from.x, center.y, from.z) + dir * a, dir, maxf(1.0, b - a), width, clampf(k, 0.0, 1.0))


func step(delta: float) -> void:
	mode_t += delta
	_clock += delta
	_read_line(delta)
	_speak(delta)
	if arena == null:
		return
	var p := U.player_pos()
	_shimmer = maxf(0.0, _shimmer - delta * 2.2)
	_shield_fx.visible = _shimmer > 0.0
	_shield_fx.set_instance_shader_parameter("hit", _shimmer * 0.5)
	arena.leash(delta)
	_kick_t = 0.0 if arena.near_kicker(p) else _kick_t + delta
	_grab_cd -= delta
	_step_bombs(delta, p)
	if phase == 1:
		_throne_phase(delta, p)
	else:
		if mode != LASER:
			face(dash_dir if mode == DASH or mode == DASH_WARN else p - global_position, delta, 7.0)
		_foot_phase(delta, p)
		if phase == 3:
			if _show_on and _laser_seen and _limo_seen:
				_show_on = false
			if U.player_down_now() and limo_p < 1.1 and not _show_on: # one that is on its way drives on
				_end_limo()
			else:
				_limo_step(delta, p)
	_signs(delta, p)
	_show(delta)
	arena.stage(delta, Vector3(global_position.x, center.y, global_position.z), phase == 1, _wreck_at if _wreck else Vector3.INF)


## The sight is off: the barrel rests, nothing burns where it pointed.
func _gun_off() -> void:
	if _gun_orb:
		_gun_orb.visible = false
		_mark_at(0, Vector3.INF, U.HOSTILE)


func _charge_off() -> void:
	_charge.visible = false
	_charge_lamp.light_energy = 0.0


## Light gathering before a shot or a sweep: `k` 0 to 1.
func _gather(at: Vector3, k: float, color: Color, size: float) -> void:
	Vfx.set_orb(_charge, at, size * lerpf(0.3, 1.0, k) * (1.0 + 0.12 * sin(_clock * 37.0)), color, lerpf(0.5, 1.5, k))
	_charge_lamp.light_color = color
	_charge_lamp.light_energy = 5.0 * k
	_charge_lamp.global_position = at


## His fists, or his chest on a body with no bones.
func _fists() -> Vector3:
	if vis.has_method("bone_position"):
		var l: Vector3 = vis.call("bone_position", "hand.L")
		var r: Vector3 = vis.call("bone_position", "hand.R")
		return vis.global_transform * ((l + r) * 0.5)
	return focus_point()


## His jaw follows the line he is saying, as loud as it is.
func _talk(delta: float) -> void:
	var level := 0.0
	if U.clock < _threat_end:
		var bus := AudioServer.get_bus_index(&"VoiceWorld")
		if bus >= 0:
			level = clampf(db_to_linear(AudioServer.get_bus_peak_volume_left_db(bus, 0)) * 2.2, 0.0, 0.7)
	if level <= 0.0 and _jaw <= 0.0:
		return
	_jaw = lerpf(_jaw, level, 1.0 - exp(-delta * (38.0 if level > _jaw else 20.0)))
	if _jaw < 0.01 and level <= 0.0:
		_jaw = 0.0
	if vis.has_method("set_jaw"):
		vis.call("set_jaw", _jaw)


## The things that keep him findable: halo underfoot, chevron overhead, gauntlet, after-images.
func _show(delta: float) -> void:
	var floor_at := Vector3(global_position.x, center.y + 0.05, global_position.z)
	_halo.global_position = floor_at
	var wide := 2.0 if phase == 1 else 1.0
	_halo.scale = Vector3(wide, 0.15, wide) * (1.0 + 0.06 * sin(_clock * 4.0))
	_halo.scale.y = 0.15
	_glow_disc.global_position = floor_at
	_mark.position = Vector3(0, (1.95 * SIZE + 1.5 if phase == 1 else 1.95 * SIZE + 0.7) + sin(_clock * 4.0) * 0.12, 0)
	_mark.rotate_y(delta * 2.0)
	_mark.visible = phase > 1 # nobody loses sight of the throne
	_gauntlet.visible = phase > 1
	if _gauntlet.visible and vis.has_method("bone_position"):
		var hand: Vector3 = vis.call("bone_position", "hand.R")
		_gauntlet.global_transform = Transform3D(vis.global_basis.orthonormalized(), vis.global_transform * hand)
		_fist_lamp.light_energy = 0.7 + (5.0 * clampf(mode_t / 0.7, 0.0, 1.0) if mode == SLAM_WARN else 0.0)
	_talk(delta)
	_step_ghosts(delta)


# --- phase 1: the throne -------------------------------------------------------

func _throne_phase(delta: float, p: Vector3) -> void:
	var to := p - global_position
	var tilt := Vector2.ZERO
	var want: Vector3
	var haste := 1.0
	if shield_down:
		if not _rocked and _stuck_t >= 0.0:
			_stuck_t += delta
			if _stuck_t > PATIENT:
				_stuck_t = -1.0
				_advise("Shield's gone. Ramp into the throne and bash it.", 3.2)
		# sputtering in front of the nearest ramp: ride it into him
		# he stays put long enough for a run-up; hopping to whichever ramp is nearer made it a chase
		_ramp_t -= delta
		if _ramp_t <= 0.0:
			_ramp_t = 12.0
			_ramp = arena.kickers[0]
			for q: Vector3 in arena.kickers:
				if q.distance_squared_to(p) < _ramp.distance_squared_to(p):
					_ramp = q
		var k := _ramp
		var out := Vector3(k.x - center.x, 0, k.z - center.z).normalized()
		want = center + out * 5.2 + Vector3.UP * (1.05 + 0.1 * sin(_clock * 11.0))
		tilt = Vector2(sin(_clock * 9.0) * 0.06, sin(_clock * 7.0) * 0.09)
		_shimmer = 0.0
		if fmod(_clock, 0.22) < delta:
			Fx.pop(global_position + Vector3(randf_range(-1, 1), 0.1, randf_range(-1, 1)), U.GOLD, 1.4)
	else:
		_orbit += delta * 0.42
		var reach := 5.4 + 1.1 * sin(_clock * 0.55)
		var round_ := Vector3(cos(_orbit), 0, sin(_orbit))
		var cam := get_viewport().get_camera_3d()
		if cam:
			# never on the camera's side of the skater: from there the throne hides him, and nothing it does
			# can be read. It swings from one flank to the other across the front instead
			var ahead := p - cam.global_position
			ahead.y = 0.0
			if ahead.length() > 0.5:
				var turn := clampf(ahead.signed_angle_to(round_, Vector3.UP), -FLANK, FLANK)
				# and it gets there round the front: the straight line to the other flank cuts between him and the lens
				var from := global_position - p
				from.y = 0.0
				if from.length() > 0.5:
					var now := ahead.signed_angle_to(from, Vector3.UP)
					if absf(now) > 2.2:
						haste = 2.2 # a charge has carried it between him and the lens: it gets out of there at once
					turn = now + clampf(turn - now, -SWING, SWING)
				round_ = ahead.normalized().rotated(Vector3.UP, turn)
		want = p + round_ * reach
		var off := Vector3(want.x - center.x, 0, want.z - center.z)
		if off.length() > 12.0:
			want = center + off.normalized() * 12.0
			if Vector2(want.x - p.x, want.z - p.z).length() < 5.0:
				# pinned against the rim: cross to the inside of the skater instead
				var inward := Vector3(center.x - p.x, 0, center.z - p.z).normalized()
				want = p + inward * reach
		want.y = center.y + DECK + 0.12 * sin(_clock * 2.3)
		# up and over him, begun before they meet; not while he is in the air, coming at it off a ramp
		if p.y - center.y < 1.2:
			var gap := Vector2(global_position.x - p.x, global_position.z - p.z)
			var closing := _vel - U.player_vel()
			var near := minf(gap.length(), (gap + Vector2(closing.x, closing.z) * 0.4).length())
			want.y += OVER_HIM * (1.0 - smoothstep(2.6, 4.6, near))
	if _ram > 0:
		want = global_position
		want.y = center.y + 0.5
	var accel := (want - global_position) * 4.5 * haste - _vel * 3.6 * sqrt(haste)
	if not shield_down and _ram == 0 and want.y > center.y + DECK + 0.2: # and it goes up faster than it drifts
		accel.y = (want.y - global_position.y) * 22.0 - _vel.y * 9.0
	_vel = (_vel + accel * delta).limit_length(12.0)
	if _ram == 2:
		_vel = Vector3(_ram_dir.x * 18.0, _vel.y, _ram_dir.z * 18.0)
	elif _ram == 0 and not shield_down:
		_clear_sight(delta, p)
	global_position += _vel * delta
	face(_ram_dir if _ram > 0 else to, delta, 9.0 if _ram > 0 else 6.0)
	if _ram > 0:
		_ram_step(delta, p)
		tilt.x += 0.3 if _ram == 1 else -0.22
	elif _arms and _arms.get("kind") != "" and not shield_down:
		# the whole chariot goes with him: rears for the crew and the throw, dips its nose to shoot
		tilt.x += {"crew": 0.42, "coins": 0.2, "ram": 0.34}.get(_arms.get("kind"), -0.16)
	# bank into the turn like a vehicle
	var side := global_basis.x.dot(accel)
	var ahead := -global_basis.z.dot(accel)
	tilt += Vector2(clampf(-ahead * 0.012, -0.14, 0.14), clampf(-side * 0.03, -0.34, 0.34))
	var bank := _throne.rotation.lerp(Vector3(tilt.x, 0, tilt.y), 1.0 - exp(-6.0 * delta))
	_throne.rotation = bank
	vis.rotation = Vector3(bank.x, 0, bank.z)
	vis.position = Basis.from_euler(bank) * Vector3(0, 0.14, 0.5)
	_sit(delta)
	for i in _fans.size():
		_fans[i].rotate_object_local(Vector3.BACK, delta * (6.0 + _vel.length() * 1.5) * (1.0 if i == 0 else -1.0) * (0.35 if shield_down else 1.0))
	U.loop("throne_loop", 0.7, 1.0 + _vel.length() * 0.02 - (0.3 if shield_down else 0.0))
	var telling: bool = _arms.get("kind") != ""
	_key.light_energy = move_toward(_key.light_energy, 7.0 if telling else 3.2, delta * 14.0) # and the light is on him while he does it
	_rim.light_energy = move_toward(_rim.light_energy, 3.5 if telling else 1.0, delta * 10.0)
	arena.feed(global_position + Vector3.UP * 0.2, delta)
	_couple()
	_throne_attacks(delta, p)


## Lounging while he watches; forward over his knees the moment something is coming.
func _sit(delta: float) -> void:
	if _seat == null:
		return
	var coming: bool = _aim_t > 0.0 or _ram > 0 or _attack_t < 0.35 or shield_down or _arms.get("kind") != ""
	_seat.set("lean", lerpf(float(_seat.get("lean")), 1.0 if coming else 0.0, 1.0 - exp(-(9.0 if coming else 3.0) * delta)))
	var busy: bool = vis.has_method("current_action") and not str(vis.call("current_action")) in ["", "voss_idle"]
	_seat.set("arms", move_toward(float(_seat.get("arms")), 0.0 if busy else 1.0, delta * 5.0))
	var mood := "sour" if shield_down else ("eager" if coming else ("sour" if arena.left() < 3 else "ease"))
	var held := _sits.step(delta, mood)
	_seat.influence = move_toward(_seat.influence, 0.0 if held else 1.0, delta * (2.2 if held else 3.5))
	_seat.active = _seat.influence > 0.0
	if Moves.ready():
		vis.call("set_look", Vector3(U.player_pos().x, vis.to_global(vis.call("bone_position", "head")).y - 0.8, U.player_pos().z)) # turns to him without bowing to him


func _stand() -> void:
	for mast in arena.masts:
		mast.reset()
	if _sits:
		_sits.leave()
	if _seat:
		_seat.queue_free()
		_seat = null
	if _arms:
		_arms.call("drop")
	_tell = -1


## Grinding past a live coupling cuts it.
func _couple() -> void:
	if U.player_state() != 2:
		return
	var p := U.player_pos()
	for i in arena.live.size():
		if not arena.live[i]:
			continue
		var c: Vector3 = arena.couplings[i]
		if Vector2(p.x - c.x, p.z - c.z).length() < 2.2 and absf(p.y - c.y) < 1.5:
			arena.break_coupling(i)
			var left: int = arena.left()
			U.trick("Coupling Cut", 1000)
			G.toast.emit("COUPLING CUT  %d/3" % (3 - left), "good")
			_shimmer = 1.0
			U.sfx_at("shield_clang", global_position)
			Juice.hitstop(0.08)
			Juice.shake(0.4)
			_apply(minf(max_hp / 12.0, hp - _bound(1) - max_hp / 24.0)) # never the last of it: the ramp strikes bring the throne down
			_do("stagger", "stagger")
			if left == 0:
				_drop_shield()


func _drop_shield() -> void:
	shield_down = true
	_tell = -1
	_arms.call("drop")
	_aim_t = -1.0
	_sight.visible = false
	_aim_ring.visible = false
	_orb.visible = false
	_gun_off()
	_charge_off()
	_end_ram()
	_attack_t = 3.0
	arena.drop_couplings()
	arena.call_ramps(true)
	G.toast.emit("SHIELD DOWN", "good")
	_stuck_t = 0.0
	U.sfx_at("glass", global_position, 3.0, 0.6)


## The chariot drops to knee height, paints its lane and comes through. It aims where he is heading.
func _start_ram(p: Vector3) -> void:
	var aim := _will_be(p, 0.9)
	var run := Vector3(aim.x - global_position.x, 0, aim.z - global_position.z)
	if run.length() < 2.0:
		_arms.call("drop")
		return
	_ram_dir = run.normalized()
	var end := global_position + _ram_dir * (run.length() + 5.0)
	end = center + Vector3(end.x - center.x, 0, end.z - center.z).limit_length(12.5)
	_ram_len = Vector2(end.x - global_position.x, end.z - global_position.z).length()
	_ram_dir = Vector3(end.x - global_position.x, 0, end.z - global_position.z).normalized()
	_ram = 1
	_ram_t = 0.0
	_ram_hit = false
	_strip = U.lane(self, U.HOSTILE, Vector3(global_position.x, center.y, global_position.z), end, 3.2, true)
	U.sfx_at("horn", global_position, 2.0, 0.6)


func _ram_step(delta: float, p: Vector3) -> void:
	_ram_t += delta
	if _ram == 1:
		if _strip:
			_paint(_strip, global_position, _ram_dir, _ram_len, 3.0, _ram_t / RAM_WARN)
		if U.player_down_now():
			_end_ram()
		elif _ram_t > RAM_WARN:
			_ram = 2
			_arms.call("let_go")
			U.sfx_at("boost", global_position, 3.0, 0.6)
		return
	_ram_len -= 18.0 * delta
	arena.scorch(Vector3(global_position.x, center.y, global_position.z), 0.55, 0.5)
	var near := Vector2(p.x - global_position.x, p.z - global_position.z).length()
	if not _ram_hit and near < 1.9 and p.y - center.y < 1.4:
		_ram_hit = true
		_shove(_ram_dir * 10.0 + Vector3.UP * 5.5, "ram")
		_hurt(16.0, global_position, "heavy", "ram")
	if _ram_len <= 0.0:
		_end_ram()


func _end_ram() -> void:
	if _ram == 2: # it ran past him and would hang between him and the lens: it hops out of that
		_vel.y = 7.0
	_ram = 0
	if _strip:
		_strip.queue_free()
		_strip = null


## In the way of the lens, however it got there (run through by a charge, drifting under a high lens): it flies out
## sideways, the way it is already going, or its orbit holds it there for half a second.
func _clear_sight(delta: float, p: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var sight := p - cam.global_position
	var rel := global_position - cam.global_position
	var u := sight.normalized()
	var far := rel.dot(u)
	if far <= 0.0 or far >= sight.length() or (rel - u * far).length() >= IN_THE_WAY:
		return
	var side := Vector3(-sight.z, 0, sight.x).normalized()
	var going := _vel.dot(side)
	var way := signf(going) if absf(going) > 1.0 else (1.0 if rel.dot(side) >= 0.0 else -1.0)
	_vel += side * (way * CLEAR - going) * minf(1.0, delta * 22.0)


## Watch the line he is on: a steady curve is as predictable as a straight one.
func _read_line(delta: float) -> void:
	var v := U.player_vel()
	v.y = 0.0
	var now := 0.0
	if v.length() > 2.0 and _was_vel.length() > 2.0:
		now = clampf(_was_vel.signed_angle_to(v, Vector3.UP) / maxf(delta, 0.001), -2.5, 2.5)
	_was_vel = v
	_curve = lerpf(_curve, now, 1.0 - exp(-5.0 * delta))


## Where he will be in `secs` if he holds that line. Changing it is what dodges.
func _will_be(p: Vector3, secs: float) -> Vector3:
	var v := U.player_vel()
	v.y = 0.0
	if absf(_curve) < 0.05:
		return p + v * secs
	var a := _curve * secs
	return p + (v * sin(a) + Vector3.UP.cross(v) * (1.0 - cos(a))) / _curve


## Somebody still working on the couplings after 30 s gets longer and longer gaps, up to 2.5 times.
func _mercy() -> float:
	return 1.0 + 1.5 * clampf((_clock - 30.0) / 30.0, 0.0, 1.0)


func _throne_attacks(delta: float, p: Vector3) -> void:
	# coins keep coming whatever else he is doing: the other attacks are never dodged in peace
	_lob_cd -= delta
	if _lob_cd <= TELL and _tell < 0 and _ram == 0 and _aim_t <= 0.0 and _arms.get("kind") == "" and not shield_down and not U.player_down_now():
		_arms.call("show_", "coins")
	if _lob_cd <= 0.0 and not U.player_down_now() and not shield_down:
		_lob_cd = (3.6 + 0.4 * arena.left()) * _mercy()
		_lob(p)
	if _ram > 0:
		return
	var muzzle := _muzzle.global_position
	if _aim_t > 0.0:
		_aim_t -= delta
		if _aim_t > 0.3:
			# straight at him, then a length ahead, by turns: holding one line gets you hit
			var lead := 0.0 if _shots % 2 == 0 else 0.3 + muzzle.distance_to(p) / 34.0
			_aim_at = _will_be(p, lead) + Vector3.UP * 0.9
		var charge := 1.0 - clampf(_aim_t / _aim_len, 0.0, 1.0)
		_gun.look_at(_aim_at)
		muzzle = _muzzle.global_position
		var stop := _sight_end(muzzle)
		U.aim_beam(_sight, muzzle, stop)
		U.burn(_sight, U.HOSTILE, 0.25 + smoothstep(0.55, 1.0, charge) * 0.6, muzzle.distance_to(stop))
		_mark_at(0, stop, U.HOSTILE, 0.5 + 0.7 * charge)
		Vfx.set_orb(_gun_orb, muzzle, 0.3 + 0.7 * charge, U.HOSTILE, 0.7 + charge)
		_gather(muzzle, charge, U.HOSTILE, 2.6)
		U.set_arc(_aim_ring, Vector3(_aim_at.x, center.y, _aim_at.z), charge)
		_orb.global_position = muzzle
		_orb.scale = Vector3.ONE * lerpf(0.3, 1.5, charge)
		_orb.visible = true
		if _aim_t <= 0.0:
			_sight.visible = false
			_aim_ring.visible = false
			_orb.visible = false
			_charge_off()
			Vfx.flare(muzzle, U.GOLD, 0.7)
			var bite_at := _sight_end(muzzle)
			_gun_off()
			Vfx.flare(bite_at, Color(1.0, 0.5, 0.15), 0.8)
			arena.scorch(bite_at, 0.7, 0.9)
			if crowd:
				crowd.call("enemy_shot", muzzle, _aim_at, 15.0, 34.0, U.GOLD, TITLE_NAME)
			U.sfx_at("rifle", muzzle)
			_shots -= 1
			if _shots > 0:
				_aim_t = 0.6
				_aim_len = 0.6
			else:
				_arms.call("let_go")
		return
	_attack_t -= delta
	_crew_t -= delta
	_gesture_t -= delta
	if U.player_down_now():
		_attack_t = maxf(_attack_t, 1.8)
		_tell = -1
		_arms.call("drop")
		_lob_cd = maxf(_lob_cd, 3.0)
		return
	if _tell >= 0:
		_tell_t -= delta
		if _tell_t <= 0.0:
			var now := _tell
			_tell = -1
			_attack(now, p)
		return
	if _attack_t > 0.0:
		if _gesture_t <= 0.0 and _arms.get("kind") == "":
			_gesture_t = 2.4
			var g: Array = [["wave", "voss_beckon"], ["laugh", "voss_laugh"], ["taunt_a", "voss_point"]][randi() % 3]
			_do(g[0], g[1])
		return
	attack_i += 1
	_gesture_t = 1.8
	var pick: int = [0, 3, 2][attack_i % 3] if not shield_down else 1 + attack_i % 2
	if pick == 0 and (shield_down or _crew_t > 0.0 or crowd == null or int(crowd.call("count", "boss_wave")) > 0):
		pick = 2
	# angrier with every coupling he loses
	_attack_t = minf((1.9 if shield_down else 0.5 + 0.25 * arena.left()) * _mercy() - TELL * 0.5, 2.4)
	_tell = pick
	_tell_t = TELL
	_arms.call("show_", ["crew", "coins", "aim", "ram"][pick])
	U.sfx_at("pickup", global_position, -4.0, 0.45)


## What his arms announced.
func _attack(pick: int, p: Vector3) -> void:
	match pick:
		0:
			_crew_t = 20.0
			_arms.call("let_go")
			U.sfx_at("horn", global_position, -4.0, 1.4)
			# from the wings: left, right and right again, never between the lens and the throne
			var cam := get_viewport().get_camera_3d()
			var ahead := global_position - (cam.global_position if cam else p)
			ahead.y = 0.0
			ahead = ahead.normalized() if ahead.length() > 0.5 else Vector3.FORWARD
			for i in 3:
				var at := center + ahead.rotated(Vector3.UP, deg_to_rad([70.0, -70.0, -100.0][i])) * ARENA * 0.75 + Vector3.UP * 0.1
				crowd.call("arrive", "thug", at, {"tag": "boss_wave"})
				Fx.pop(at + Vector3.UP, U.MAGENTA, 1.5)
		1:
			_lob(p)
		2:
			mode = THRONE
			_aim_t = 1.0
			_aim_len = 1.0
			_shots = 1 if shield_down else 3
			U.sfx_at("lock_on", global_position)
		3:
			_start_ram(p)


## Three gold coins: one where he will be if he holds his line, one short of it, one to the side. On foot only two,
## one after the other: his next attack comes while they fly, and three circles on the floor say nothing.
func _lob(p: Vector3) -> void:
	if _arms:
		if _arms.get("kind") == "coins": # down comes the fist, and the coins fly out of the throne
			_arms.call("let_go")
			U.sfx_at("gauntlet_slam", global_position, -3.0, 1.15)
			Juice.shake(0.18)
	else:
		_do("punch_b", "swing_a")
	U.sfx_at("coin_shot", global_position, 2.0, 0.6)
	var v := U.player_vel()
	v.y = 0.0
	for i in _bombs.size() if phase == 1 else 2:
		var b: Dictionary = _bombs[i]
		var dur := 1.15 + (0.3 if phase == 1 else 0.55) * i
		var to := _will_be(p, dur * (0.95 - 0.35 * (i % 2)))
		if i == 2:
			to += Vector3(-v.z, 0, v.x).limit_length(3.2) * (1.0 if randf() < 0.5 else -1.0)
		var off := Vector3(to.x - center.x, 0, to.z - center.z).limit_length(ARENA)
		b.to = center + off + Vector3.UP * 0.1
		b.from = focus_point() + Vector3.UP * 0.8
		b.dur = dur
		b.t = 0.0
		(b.node as Node3D).global_position = b.from
		(b.node as Node3D).visible = true
		(b.node as Node3D).reset_physics_interpolation()


func _step_bombs(delta: float, p: Vector3) -> void:
	for b: Dictionary in _bombs:
		if float(b.t) < 0.0:
			continue
		b.t = float(b.t) + delta
		var k := clampf(float(b.t) / float(b.dur), 0.0, 1.0)
		var from: Vector3 = b.from
		var to: Vector3 = b.to
		var n: Node3D = b.node
		n.global_position = from.lerp(to, k) + Vector3.UP * sin(k * PI) * 3.5
		n.rotation += Vector3(delta * 9.0, delta * 5.0, 0)
		# each circle in its last half second and a bit: never more than two at once
		var left := float(b.dur) - float(b.t)
		var show := 0.6 if phase == 1 else 0.5
		if left < show:
			U.set_arc(b.arc, to, 1.0 - left / show)
			(b.arc as MeshInstance3D).transparency = 0.45 if left > 0.3 else 0.0 # full red only when it is about to land
		if k >= 1.0:
			b.t = -1.0
			n.visible = false
			(b.arc as Node3D).visible = false
			# a crack and a scatter of coin, not another fireball between the skater and the next one
			Fx.impact(to + Vector3.UP * 0.5, Vector3.UP, U.HOSTILE, 1.7)
			U.burst(to, "land")
			Vfx.flare(to + Vector3.UP * 0.4, Color(1.0, 0.6, 0.15), 0.7)
			U.sfx_at("explosion", to, -3.0, 1.2)
			Juice.shake(0.2)
			arena.scorch(to, 1.2, 0.85)
			arena.crack(to, 0.8, 0.7)
			if Vector2(p.x - to.x, p.z - to.z).length() < 2.2 and p.y - center.y < 1.4:
				_hurt(20.0, to, "heavy", "coins")


func _clear_bombs() -> void:
	for b: Dictionary in _bombs:
		b.t = -1.0
		(b.node as Node3D).visible = false
		(b.arc as Node3D).visible = false


# --- the knockdown ------------------------------------------------------------

## Throne off the air and onto the floor; he steps off it for the duel.
func _knock_down() -> void:
	phase = 2
	_stand()
	attack_i = -1
	shield_down = false
	_aim_t = -1.0
	_ram = 0
	_sight.visible = false
	_orb.visible = false
	_gun_off()
	_clear_bombs()
	arena.drop_couplings()
	arena.call_ramps(false)
	_set_mode(FALL)
	_ring_at = -1.0
	_up_since = -1.0
	_ring_first = true
	_rang = false
	_down_there = false
	U.loop("throne_loop", 0.0)
	var wreck_at := Vector3(global_position.x, center.y, global_position.z)
	var off := Vector3(wreck_at.x - center.x, 0, wreck_at.z - center.z)
	dash_dir = -off.normalized() if off.length() > 1.0 else Vector3.FORWARD
	_throne.visible = false
	_glow_disc.visible = false
	_wreck_throne(wreck_at)
	vis.rotation = Vector3.ZERO
	vis.position = Vector3.ZERO
	U.burst(global_position, "explosion")
	U.sfx_at("explosion", global_position, 3.0, 0.7)
	U.sfx_at("glass", global_position)
	U.sfx("crowd_gasp")
	Juice.shake(0.8)
	var combat := _combat()
	if combat:
		combat.call("slowmo", 0.3, 0.6)
	if crowd:
		crowd.call("clear", "boss_wave")
	_do("fall_back", "stagger")
	G.toast.emit("THRONE DOWN", "good")
	_threaten("taunt_3", true)


## The chariot stays where it fell, tipped over: it burns in the last phase.
func _wreck_throne(at: Vector3) -> void:
	# out to the rim, so its fire is a backdrop and never a curtain across him
	var off := Vector3(at.x - center.x, 0, at.z - center.z)
	at = center + (off.normalized() if off.length() > 1.0 else Vector3.FORWARD) * 12.5
	_wreck_at = Vector3(at.x, center.y + 0.35, at.z)
	_wreck = _throne.duplicate() as Node3D
	for m: MeshInstance3D in _wreck.find_children("*", "MeshInstance3D", true, false):
		# whole again, whatever the flying one was doing when it was struck
		if m.material_override:
			m.material_override = m.get_meta("whole", m.material_override)
		else:
			for i in m.mesh.get_surface_count():
				m.set_surface_override_material(i, null)
	_wreck.visible = true
	for n: Node in _wreck.find_children("*", "GPUParticles3D", true, false) + _wreck.find_children("*", "Light3D", true, false):
		n.free()
	_wreck.top_level = true
	add_child(_wreck)
	_lens.add(_wreck)
	var pods: Array[Node3D] = []
	for side: String in ["L", "R"]:
		var pod := _wreck.find_child("pod_" + side, true, false) as Node3D
		if pod:
			pods.append(pod)
	var from := Transform3D(Basis(Vector3.UP, rotation.y), Vector3(global_position.x, maxf(global_position.y, center.y + 0.3), global_position.z))
	_wreck.global_transform = from
	_wreck.reset_physics_interpolation()
	# the engines tear off and roll away; what is left of the throne burns on its own
	for pod in pods:
		var out := (pod.global_position - _wreck.global_position)
		out.y = 0.0
		U.sfx_at("break_metal", pod.global_position, 0.0, 0.8)
		Debris.fling(pod, out.normalized() * 6.0 + Vector3.UP * 2.0)
	var t := _wreck.create_tween().set_parallel()
	t.tween_property(_wreck, "global_position", Vector3(at.x, center.y + 0.35, at.z), 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	# on its side with its face to the terrace: the seat, the V and the boar still read as his throne
	var inward := center - at
	var yaw := atan2(-inward.x, -inward.z) + 0.45
	yaw = rotation.y + wrapf(yaw - rotation.y, -PI, PI)
	t.tween_property(_wreck, "rotation", Vector3(0.16, yaw, 0.62), 0.5)
	var drag := Vector3(at.x, center.y, at.z) - from.origin
	for i in 9: # the gouge it drags into the marble, and the burn it comes to rest on
		var q := from.origin + drag * (i / 8.0)
		arena.scorch(q, 0.5 + 0.12 * i, 0.9)
		arena.crack(q, 0.6 + 0.1 * i, 0.8)
	arena.scorch(at, 3.2)
	var embers := _lamp(self, Color(1.0, 0.5, 0.2), 2.2, 6.0, Vector3.ZERO)
	embers.top_level = true
	embers.global_position = Vector3(at.x, center.y + 2.2, at.z) + inward.normalized() * 2.4


func _burn() -> void:
	if _wreck == null:
		return
	var at := _wreck_at
	at.y = center.y + 0.4
	for i in 3:
		var f := _fire(self, Vector3.ZERO, 28, 0.28, 2.4 + i * 0.4, 0.8)
		f.top_level = true
		f.global_position = at + Vector3((i - 1) * 0.9, 0, (i % 2) * 0.6 - 0.3)
	var lamp := _lamp(self, Color(1.0, 0.42, 0.08), 3.5, 9.0, Vector3.ZERO)
	lamp.top_level = true
	lamp.global_position = at + Vector3.UP * 1.5


# --- phases 2 and 3: on foot ----------------------------------------------------

func _foot_phase(delta: float, p: Vector3) -> void:
	var to := p - global_position
	var flat := Vector3(to.x, 0, to.z)
	var d := flat.length()
	var dir := flat / d if d > 0.05 else Vector3.FORWARD
	var down := U.player_down_now()
	var slow := Vector2(U.player_vel().x, U.player_vel().z).length() < 1.6
	_still_t = _still_t + delta if slow and not down else 0.0
	# keeping your distance is no hiding place
	_far_t = _far_t + delta if d > 7.0 and not down else 0.0
	_lob_cd -= delta
	if _far_t > 1.5 and _lob_cd <= 0.0 and mode == IDLE and phase == 2:
		_lob_cd = 5.5
		mode_t = minf(mode_t, 0.15) # the throw itself, then straight on
		_lob(p)
	if down and mode != IDLE and mode != FALL and not _show_on:
		_set_mode(IDLE)
	if U.player_state() == 2 and d < 4.6 and _clock > _rail_ready and not _show_on and mode != STUNNED and not _flung_off() and Vector2(p.x - center.x, p.z - center.z).length() < ArenaT.LEASH:
		_rail_ready = _clock + RAIL_REST
		Fx.impact(focus_point(), -dir, U.BLUE, 1.2)
		U.sfx_at("couple_short", global_position, 2.0)
		U.trick("Live Rail", 500)
		_stagger(1.25, RAIL_SHARE, "LIVE RAIL: HE IS SHOCKED")
	if not _lamp_told and phase > 1 and arena.masts.any(func(m: Node3D) -> bool: return not m.down and m.global_position.distance_to(p) < 5.0):
		_lamp_told = true
		G.toast.emit("BASH THE LAMP ONTO HIM", "info")
	_rails_step(delta, p, d, down)
	match mode:
		FALL:
			if not _down_there: # the leap off the falling chariot
				var k := clampf(mode_t / 0.9, 0.0, 1.0)
				_walk(dash_dir * 4.0 * (1.0 - k), delta)
				global_position.y = center.y + (1.0 - k) * DECK + sin(k * PI) * 1.6
				_down_there = mode_t > 1.1
			else:
				global_position.y = center.y
				_rise_up(delta, dir, d, down)
		INTRO:
			_set_mode(IDLE)
		IDLE when _ring_first:
			_set_mode(FALL)
		IDLE:
			var v := Vector3.ZERO
			if down:
				v = -dir * 3.0 if d < 7.0 else Vector3.ZERO
			elif d > 4.0:
				# he cuts the corner to where the skater is going, and runs when he is far off
				var cut := _will_be(p, 0.5) - global_position
				cut.y = 0.0
				v = cut.normalized() * (clampf(d * 1.5, 6.0, 12.0) if phase == 2 else clampf(d * 1.6, 7.0, 13.0)) * pace()
			else:
				v = Vector3(-dir.z, 0, dir.x) * 1.8
			_speed = _speed.move_toward(v, 60.0 * delta)
			_walk(_speed, delta)
			_tread(delta)
			pose_move(_speed.length(), delta)
			if _show_on and not _laser_seen:
				_next_attack(p)
			elif down:
				mode_t = 0.0
			elif _still_t > 2.4 and _grab_cd <= 0.0:
				_grab_cd = 9.0
				_set_mode(GRAB_WARN)
				_do("block_a", "voss_beckon")
				if _slow_to_learn("grab"):
					G.toast.emit("KEEP MOVING", "bad")
				U.sfx_at("pickup", global_position, 2.0, 0.4)
			elif mode_t > (0.22 if phase == 3 else 0.3) / pace():
				_next_attack(p)
		SWIPE:
			_combo_step(delta, dir, d, to.y)
		SLAM_WARN:
			var k := clampf(mode_t / _wind(0.95), 0.0, 1.0)
			Vfx.set_wave(_ring, Vector3(global_position.x, center.y + 0.05, global_position.z), lerpf(3.8, 1.3, k), lerpf(0.12, 0.45, k), Color(1.0, 0.42, 0.04), lerpf(0.45, 0.9, k))
			_gather(_gauntlet.global_position, k, Color(1.0, 0.5, 0.1), 2.2)
			# a third of it he spends going down into his knees, then all that weight goes up
			var up := clampf((k - 0.34) / 0.66, 0.0, 1.0)
			vis.position.y = sin(up * PI) * 1.7
			if up > 0.0 and _arms and _arms.get("kind") == "slam":
				_arms.call("show_", "slam_up")
				U.sfx_at("land_hard", global_position, -4.0, 0.7)
				U.burst(global_position, "bail_dust")
			if up > 0.0 and d > 4.0: # the leap carries him closer
				_walk(dir * 6.5 / 0.66, delta)
			pose_move(0.0, delta)
			if k >= 1.0:
				_set_mode(SLAM)
				_slams += 1
				ring_r = 1.0
				_slam_hit = false
				vis.position.y = 0.0
				Juice.shake(0.7)
				U.sfx_at("gauntlet_slam", global_position, 3.0)
				U.sfx_at("explosion", global_position, -4.0)
				U.burst(global_position, "land")
				arena.dent(global_position)
				Vfx.flare(Vector3(global_position.x, center.y + 0.5, global_position.z) - global_basis.z, Color(1.0, 0.5, 0.1), 1.3)
				if _arms:
					_arms.call("show_", "slam_down")
		SLAM:
			pose_move(0.0, delta)
			if mode_t > 0.6 and _arms and _arms.get("kind") == "slam_down":
				_arms.call("drop")
			_shockwave(delta, p, to)
		DASH_WARN:
			if _strip:
				_paint(_strip, global_position, dash_dir, dash_len, 2.2, mode_t / _wind(0.95))
			if mode_t > _wind(0.95):
				_set_mode_keep_lane(DASH)
				if _arms:
					_arms.call("show_", "charge")
				_dash_hit = false
				U.sfx_at("boost", global_position, 2.0, 0.7)
		DASH:
			var speed := (LUNGE + (5.0 if phase == 3 else 0.0)) * pace()
			var travel := minf(speed * delta, dash_len)
			dash_len -= travel
			if _strip and mode_t > 0.25: # he is on his way: he is the warning now
				_strip.visible = false
			_walk(dash_dir * travel / delta, delta)
			pose_move(speed, delta)
			if not _dash_hit and d < 1.6 and absf(to.y) < 1.8:
				_dash_hit = true
				_shove(dash_dir * 10.0 + Vector3.UP * 5.0, "charge")
				_hurt(15.0, global_position, "heavy", "charge")
			if dash_len <= 0.0:
				_crash()
		STUNNED:
			_hurting(delta)
			_stun_star.rotation.y += delta * 8.0
			if mode_t > _stun_len or open_hits >= 3 and mode_t > 0.25:
				var spent := _window <= 1.0
				_set_mode(IDLE)
				if spent: # he has had enough of that: straight into the next attack
					mode_t = 0.45
				else:
					_do("taunt_a", "voss_point")
		GRAB_WARN:
			pose_move(0.0, delta)
			U.set_arc(_swipe_ring, global_position, clampf(mode_t / 0.75, 0.0, 1.0))
			if mode_t > 0.75:
				_set_mode(GRAB)
				_do("punch_c", "swing_b")
		GRAB:
			_walk(dir * 16.0 if d > 1.4 else Vector3.ZERO, delta)
			pose_move(16.0, delta)
			if d < 2.0 and absf(to.y) < 1.5 and U.can_hurt():
				G.toast.emit("HE GRABBED YOUR BOARD", "bad")
				_shove(dir * 9.0 + Vector3.UP * 7.0, "grab")
				_hurt(16.0, global_position, "heavy", "grab")
				U.sfx_at("board_clang", global_position, 2.0)
				_set_mode(IDLE)
				_do("taunt_b", "voss_laugh")
			elif mode_t > 0.45:
				_set_mode(IDLE)
		LASER:
			_laser_sweep(delta, p)


## One rail under current in the duel, two when everything burns: a skater who rolls over it is bitten, one who
## grinds it sends the current into Voss from half the ring away.
func _rails_step(delta: float, p: Vector3, d: float, down: bool) -> void:
	var up := not _show_on and not _ring_first and not _flung_off()
	arena.current(delta, (2 if phase == 3 else 1) if up else 0)
	_rail_hurt -= delta
	if down or not arena.on_live_rail(p):
		return
	var s := U.player_state()
	if s == 2: # grinding it
		if d < RAIL_REACH and _clock > _rail_ready and mode != STUNNED:
			_rail_ready = _clock + RAIL_REST
			arena.zap(p + Vector3.UP * 0.4, focus_point())
			U.sfx_at("couple_short", global_position, 3.0)
			U.trick("Live Rail", 500)
			_stagger(1.25, RAIL_SHARE, "LIVE RAIL: HE IS SHOCKED")
	elif s == 0 and _rail_hurt <= 0.0 and U.can_hurt():
		_rail_hurt = 3.0
		arena.zap(p + Vector3(0, 0.1, 0), p + Vector3.UP * 1.1)
		G.toast.emit("LIVE RAIL: GRIND IT OR JUMP IT", "bad")
		U.sfx_at("couple_short", p, 3.0, 0.7)
		_hurt(RAIL_BITE, p, "melee", "rail")


## Into his knees with the gauntlet over his shoulder; a man who throws up both arms and hangs there weighs nothing.
func _wind_slam() -> void:
	_do("box_idle", "voss_idle")
	if _arms:
		_arms.call("show_", "slam")


## Off his throne: he gets up from his knee, says his threat, comes round the skater. Then Della's line, and only when that
## is under way the ring it begins with; the charge it ends with is the attack after it. No other voice can cost the player
## the line: the ring waits for it, and after WAIT_VOICE seconds it is shown over whoever is still talking.
## A rail or a lamp may still stagger him meanwhile: then he takes up where he was.
const WAIT_VOICE := 2.5
const AHEAD := 0.8


func _flung_off() -> bool:
	return mode == FALL and not _down_there


func _rise_up(delta: float, dir: Vector3, d: float, down: bool) -> void:
	if _up_since < 0.0:
		_up_since = U.clock
		if _arms:
			_arms.call("show_", "up")
	var up := U.clock - _up_since
	if up > 0.9 and _arms and _arms.get("kind") == "up":
		_arms.call("drop")
		_do("taunt_a", "voss_point")
	var v := Vector3.ZERO
	if up > 1.1:
		v = dir * minf(3.2, (d - 5.0) * 2.0) if d > 5.5 else Vector3(-dir.z, 0, dir.x) * 1.8
	_speed = _speed.move_toward(v, 12.0 * delta)
	_walk(_speed, delta)
	_tread(delta)
	pose_move(_speed.length(), delta)
	if down: # nobody is told or attacked while he lies there
		return
	if _ring_at < 0.0:
		var since := U.clock - maxf(_threat_end, _up_since)
		if since > 0.0 and (U.voice_free(2) or since > WAIT_VOICE):
			_ring_at = U.clock + AHEAD
			_told_at = U.clock
	elif U.clock >= _ring_at:
		_ring_first = false
		_rang = true
		_set_mode(SLAM_WARN)
		_wind_slam()
		U.sfx_at("heat_up", global_position)


func _next_attack(p: Vector3) -> void:
	attack_i += 1
	if attack_i == 2 and phase == 2 and _rang: # the ring of the first round has been: it came before everything else
		attack_i = 3
		_rang = false
	# only the charge leaves him open. Off his throne he charges at once: whoever broke it gets his chance now.
	# After that he makes him wait: three openings, one phase, take eight attacks
	var order: Array[int] = [DASH_WARN, SWIPE, SLAM_WARN, DASH_WARN, SWIPE, SLAM_WARN, SWIPE]
	if phase == 3:
		order = [LASER, SLAM_WARN, DASH_WARN, SWIPE, LASER, DASH_WARN]
		if _show_on and not _laser_seen:
			attack_i = 0
	var m: int = order[attack_i % order.size()]
	# from far off he does not stand there and pound the floor every time: every other time he comes instead
	if m == SLAM_WARN and Vector2(p.x - global_position.x, p.z - global_position.z).length() > 7.5:
		_came = not _came
		if _came:
			m = SWIPE
	elif m == SLAM_WARN:
		_came = false
	_set_mode(m)
	match m:
		SWIPE:
			_punch = 0
			_swung = -1
			_leap_to = Vector3.INF
			_do("block_a", "block")
			U.sfx_at("pickup", global_position, 0.0, 0.5)
		SLAM_WARN:
			_wind_slam()
			U.sfx_at("heat_up", global_position)
		DASH_WARN:
			# at where he will be, not where he is: the answer is to turn
			var to := _will_be(p, 0.9) - global_position
			to.y = 0.0
			var want := to.normalized() if to.length() > 0.1 else Vector3.FORWARD
			var end := global_position + want * (to.length() + 6.0)
			var off := Vector3(end.x - center.x, 0, end.z - center.z).limit_length(12.5)
			end = Vector3(center.x + off.x, center.y, center.z + off.z)
			if end.distance_to(global_position) < 6.0:
				# no runway that way: the pillar goes across the middle instead
				end = center - Vector3(global_position.x - center.x, 0, global_position.z - center.z).normalized() * 10.0
			var run := end - global_position
			run.y = 0.0
			dash_dir = run.normalized()
			dash_len = maxf(2.0, run.length() - 1.0)
			arena.raise_pillar(end)
			_lens.add(arena.pillar)
			_strip = U.lane(self, U.HOSTILE, global_position, end, 2.2, true)
			_do("block_a", "voss_point")
			if _arms:
				_arms.call("show_", "bull") # head down, like the beast on his throne
			U.sfx_at("siren_blip", global_position, 0.0, 0.6)
		LASER:
			sweep = atan2(p.z - global_position.z, p.x - global_position.x) - 1.8
			sweep_high = _high_next
			_high_next = not _high_next
			if _slow_to_learn("beam_high" if sweep_high else "beam_low"):
				G.toast.emit("DUCK: HOLD OLLIE OR MANUAL" if sweep_high else "JUMP THE BEAM", "bad")
			_do("box_idle", "voss_idle")
			if _arms:
				_arms.call("show_", "beam")
			U.sfx_at("heat_up", global_position, 0.0, 1.4)


## Open, and never still: he reels back, goes down on a knee and curses, reaches for the nearest lamp to pull himself up
## by, gets half way up and drops again. The last bit he spends getting up.
func _hurting(delta: float) -> void:
	var k := mode_t / maxf(_stun_len, 0.1)
	var what := "reel"
	if k > 0.86:
		what = "up"
	elif k > 0.62:
		what = "knee" if fmod(mode_t, 0.7) < 0.35 else "up"
	elif k > 0.38:
		what = "lamp"
	elif k > 0.16:
		what = "knee"
	var walk := 0.0
	if what == "reel":
		walk = 2.2 * (1.0 - k / 0.16)
		_walk(global_basis.z * walk, delta)
	pose_move(walk, delta)
	if _arms and _arms.get("kind") != what:
		_arms.call("show_", what)
		match what:
			"knee":
				if k < 0.4:
					U.sfx_at("land_hard", global_position, -4.0, 0.7)
					_curse()
			"lamp":
				var near: Node3D = null
				for mast: Node3D in arena.masts:
					if not mast.down and (near == null or mast.global_position.distance_squared_to(global_position) < near.global_position.distance_squared_to(global_position)):
						near = mast
				var to := to_local(near.global_position if near else U.player_pos())
				_arms.set("turn", clampf(Vector3.FORWARD.signed_angle_to(Vector3(to.x, 0, to.z), Vector3.UP), -1.5, 1.0))


var _cursed := 0
const CURSES: PackedStringArray = ["Damn you, Shoemoney!", "My knee! You filthy little curb rat!", "Hell! Get up, Voss. Get up!"]


func _curse() -> void:
	if not U.voice_free(1) or U.clock < _threat_end:
		return
	var n := _cursed % CURSES.size()
	_cursed += 1
	if U.voice("voss_curse_%d" % (n + 1), CURSES[n], global_position + Vector3.UP * 2.0, 1) <= 0.0:
		U.sfx_at("grunt", global_position, 2.0, 0.72)


## The lane stays painted while he runs it.
func _set_mode_keep_lane(m: int) -> void:
	var lane := _strip
	_strip = null
	_set_mode(m)
	_strip = lane


## Into the pillar. A clean sidestep leaves him open longer than a charge that connected.
func _crash() -> void:
	_stun_len = 1.1 if _dash_hit else 2.5
	open_hits = 0
	_window = max_hp / 3.0 / openings() * (0.46 if _dash_hit else 0.94)
	_set_mode(STUNNED)
	_do("stagger", "cower")
	Juice.shake(0.6)
	arena.crack(global_position + dash_dir * 1.2, 2.6)
	arena.scorch(global_position + dash_dir * 1.2, 1.2, 0.5)
	U.burst(global_position + dash_dir * 1.2, "land")
	U.burst(global_position + dash_dir * 1.2 + Vector3.UP * 3.0, "smash")
	U.sfx_at("land_hard", global_position, 3.0, 0.6)
	U.sfx_at("break_metal", global_position + dash_dir * 1.2, 2.0, 0.8)
	if not _dash_hit:
		G.toast.emit("HE IS OPEN", "good")


## Out of the fight for a moment, by something other than his own charge: `share` of what that would have been worth.
func _stagger(seconds: float, share: float, says: String) -> void:
	_stun_len = seconds
	open_hits = 0
	_window = max_hp / 3.0 / openings() * share
	_set_mode(STUNNED)
	_do("stagger", "cower")
	G.toast.emit(says, "good")
	Juice.shake(0.35)


## A mast has come down: was he under it?
func _mast_down(from: Vector3, to: Vector3) -> void:
	if not alive or phase == 1 or mode == STUNNED or _flung_off():
		return
	var at := Geometry3D.get_closest_point_to_segment(global_position, from, to)
	if Vector2(at.x - global_position.x, at.z - global_position.z).length() < 1.7:
		if _show_on:
			_shrug()
			return
		Fx.impact(focus_point(), Vector3.DOWN, U.GOLD, 1.3)
		U.strike("Lights Down", 400)
		Juice.hitstop(0.08)
		_stagger(1.9, LAMP_SHARE, "LAMP ON HIS HEAD: HE IS OPEN")


## His fists are gold like anybody's: a swing in the third of a second before one lands turns it aside.
func gold() -> bool:
	return alive and phase > 1 and mode == SWIPE and _punch < 3 and PUNCH_AT[_punch] - mode_t < 0.3


func parried() -> void:
	if mode != SWIPE:
		return
	vis.position.y = 0.0
	var fwd := -global_basis.z
	Fx.impact(global_position + Vector3.UP * 1.6 + fwd * 1.2, -fwd, U.GOLD, 1.2)
	var r: SkeletonModifier3D = Recoil.on(vis)
	if r:
		r.call("strike", -fwd, 0.9, false)
	Vfx.flare(global_position + Vector3.UP * 1.7 + fwd * 1.3, U.GOLD, 0.85)
	_stagger(1.3, PARRY_SHARE, "PARRIED: HE IS OPEN")


## Three punches, each a step closer.
func _combo_step(delta: float, dir: Vector3, d: float, dy: float) -> void:
	var lead: float = PUNCH_AT[0]
	var v := Vector3.ZERO
	if _punch == 0:
		# the opener leaps to a circle painted ahead of him, which stops moving LEAP seconds early
		if mode_t < lead - LEAP or not _leap_to.is_finite():
			var aim := _will_be(U.player_pos(), LEAP) - global_position
			aim.y = 0.0
			_leap_to = center + (global_position + aim.limit_length(8.5) - center).limit_length(ARENA)
			_leap_to.y = center.y
			# he does not wait for the jump, he runs up to it
			if d > 4.5:
				v = dir * minf(REACH / (lead - LEAP), (d - 4.0) * 6.0) * pace()
		else:
			var left := maxf(lead - mode_t, delta)
			var gap := _leap_to - global_position
			v = Vector3(gap.x, 0, gap.z) / left if gap.length() > 1.2 else Vector3.ZERO
			vis.position.y = sin(clampf(1.0 - left / LEAP, 0.0, 1.0) * PI) * 1.1
		if mode_t > lead - 0.6:
			U.set_arc(_gold_ring, _leap_to, clampf(1.0 - (lead - mode_t) / 0.6, 0.0, 1.0))
	elif _punch < 3 and d > 1.5:
		# then he surges into each follow-up
		v = dir * (13.0 if PUNCH_AT[_punch] - mode_t < 0.24 else 4.0)
	_walk(v, delta)
	_lean_in(v.length() if _punch == 0 and not vis.position.y > 0.05 else 0.0)
	pose_move(v.length(), delta)
	if _punch < 3 and _swung < _punch and PUNCH_AT[_punch] - mode_t < 0.3:
		# the arm sets off with the glint, and is there when the blow is
		_swung = _punch
		var arm: SkeletonModifier3D = Recoil.on(vis)
		if arm and d < 5.0: # the gauntlet goes for him, not for the air above his head
			arm.call("touch", "R", PUNCH_AT[_punch] - mode_t, func() -> Vector3:
				return U.hero_mark(focus_point()) if alive and mode == SWIPE and U.player_pos().distance_squared_to(global_position) < 12.0 else Vector3.INF)
		Fx.glint(_gauntlet.global_position, U.GOLD)
		if not Moves.fight(vis, ["cross", "hook", "cross"][_punch], PUNCH_AT[_punch] - mode_t):
			var moves: Array = [["punch_a", "punch"], ["punch_b", "swing_a"], ["punch_c", "swing_b"]]
			_do(moves[_punch][0], moves[_punch][1])
	if _punch > 0 and _punch < 3 and PUNCH_AT[_punch] - mode_t < 0.42:
		U.set_arc(_gold_ring, global_position, clampf(1.0 - (PUNCH_AT[_punch] - mode_t) / 0.42, 0.0, 1.0))
	if _punch < 3 and mode_t >= PUNCH_AT[_punch]:
		_punch += 1
		vis.position.y = 0.0
		_gold_ring.visible = false
		U.sfx_at("whoosh", global_position, 2.0, 0.8)
		var at := global_position + Vector3.UP * 1.6 + dir * 1.6
		Fx.impact(at, dir, U.CRIMSON, 1.1)
		var combat := _combat()
		var near := d < 3.3 and absf(dy) < 1.2
		if near and combat and combat.call("try_parry", self):
			parried()
			return
		if near and not (combat and combat.call("try_matador", self)):
			U.sfx_at("punch_heavy", U.player_pos())
			var fist: SkeletonModifier3D = Recoil.on(vis)
			if fist:
				fist.call("land")
			var him: SkeletonModifier3D = Recoil.on(U.hero_body()) if U.hero_body() and U.can_hurt() else null
			if him:
				him.call("strike", dir, 1.15, false)
			Juice.hitstop(0.06)
			_hurt(10.0 if _punch == 3 else 7.5, global_position, "melee", "fists")
	if mode_t > PUNCH_AT[2] + 0.55:
		_set_mode(IDLE)


func _shockwave(delta: float, p: Vector3, to: Vector3) -> void:
	ring_r += (15.0 if phase == 3 else 12.0) * pace() * delta
	var at := Vector3(global_position.x, center.y + 0.05, global_position.z)
	var fade := 1.0 - smoothstep(13.5, ARENA + 2.0, ring_r)
	Vfx.set_wave(_ring, at, ring_r, 0.6 * (0.4 + 0.6 * fade), U.HOSTILE, fade) # no higher than an ollie clears
	arena.shock(at, ring_r)
	_charge_off()
	var d := Vector2(to.x, to.z).length()
	if not _slam_hit and absf(d - ring_r) < 0.7:
		_slam_hit = true
		if p.y - center.y < 0.45:
			_shove(Vector3(to.x, 0, to.z).normalized() * 8.0 + Vector3.UP * 5.0, "slam")
			_hurt(8.0 if U.clock - _told_at < 5.0 else 13.0, global_position, "heavy", "ring") # the first one is there to be learnt
		else:
			U.strike("Matador", 300)
			G.toast.emit("MATADOR", "good")
	if ring_r > ARENA + 2.0:
		# hurt, he slams twice: the second is on the same beat as the first
		if _slams % 2 == 1 and hp < max_hp * 0.5 and U.clock - _told_at > 5.0:
			_set_mode(SLAM_WARN)
			_wind_slam()
			U.sfx_at("heat_up", global_position, 0.0, 1.2)
		else:
			_slams = 0
			_set_mode(IDLE)


func _lean_in(fast: float) -> void:
	if _arms:
		_arms.set("bow", 30.0 * smoothstep(1.5, 7.0, fast))
		_arms.active = _arms.active or fast > 1.5


## He weighs what two men weigh: every step he runs lands in the floor.
func _tread(delta: float) -> void:
	var fast := _speed.length()
	_lean_in(fast)
	if fast < 2.5:
		_steps = 0.0
		return
	_steps += fast * delta
	if _steps > 2.6:
		_steps = 0.0
		var near := clampf(1.0 - global_position.distance_to(U.player_pos()) / 14.0, 0.0, 1.0)
		U.sfx_at("land_hard", global_position, -9.0 + 5.0 * near, 0.55)
		Juice.shake(0.1 * near)
		if near > 0.2:
			U.burst(global_position, "bail_dust")


func _walk(v: Vector3, delta: float) -> void:
	var np := global_position + v * delta
	var off := Vector2(np.x - center.x, np.z - center.z)
	if off.length() > ARENA:
		off = off.normalized() * ARENA
		np.x = center.x + off.x
		np.z = center.z + off.y
	global_position = Vector3(np.x, center.y, np.z)


func _shove(vel: Vector3, reason: String) -> void:
	if not is_instance_valid(G.player) or not U.can_hurt():
		return
	if G.player.has_method("launch"):
		G.player.call("launch", vel)
	elif G.player.has_method("force_bail"):
		G.player.call("force_bail", reason)


var _humming := false


## The blades hum while they turn. Every way out of the sweep switches it off: the next move, a new phase, his
## end, a restart or a cleared fight.
func _beam_sound(on: bool) -> void:
	if on != _humming:
		_humming = on
		U.loop("beam", 0.7 if on else 0.0)


## Two blades turning about him. Low ones are jumped, high ones ducked.
func _laser_sweep(delta: float, p: Vector3) -> void:
	_beam_cool -= delta
	_laser_seen = _laser_seen or mode_t > 1.5
	var warm := 0.9
	var on := mode_t > warm
	_beam_sound(on)
	if on:
		sweep += delta * 1.5
		if _arms and _arms.get("kind") == "beam":
			_arms.call("show_", "beam_high" if sweep_high else "beam_low")
	rotation.y = lerp_angle(rotation.y, -sweep, 1.0 - exp(-16.0 * delta)) # his right fist holds the one, his left the other
	pose_move(0.0, delta)
	var y := center.y + (1.4 if sweep_high else 0.35)
	var origin := Vector3(global_position.x, y, global_position.z)
	var tone := U.GOLD if sweep_high else U.HOSTILE
	if on:
		_gather(_fists(), 0.55, tone, 2.6)
		arena.beams(origin, sweep, tone, minf(1.0, (mode_t - warm) / 0.12))
	else:
		_gather(_fists(), clampf(mode_t / warm, 0.0, 1.0), tone, 4.2)
		arena.beams(origin, sweep, tone, 0.18 * clampf(mode_t / warm, 0.0, 1.0))
	_burn_t -= delta
	var burn_now := _burn_t <= 0.0
	if burn_now:
		_burn_t = 0.05
	for i in _lasers.size():
		var ang := sweep + i * PI
		var dir := Vector3(cos(ang), 0, sin(ang))
		var reach := _to_barrier(origin, dir)
		var tip := origin + dir * reach
		var heat := minf(1.0, (mode_t - warm) / 0.12) if on else 0.35 * float(fmod(mode_t, 0.16) < 0.08) # a thread that flickers, then it burns
		U.burn(_lasers[i], tone, heat, reach - 1.5)
		U.aim_beam(_lasers[i], origin + dir * 1.5, tip)
		var fist := _fists()
		if vis.has_method("bone_position"):
			fist = vis.global_transform * (vis.call("bone_position", "hand.R" if i == 0 else "hand.L") as Vector3)
		U.burn(_roots[i], tone, heat, fist.distance_to(origin + dir * 1.6))
		U.aim_beam(_roots[i], fist, origin + dir * 1.6)
		Vfx.set_orb(_orbs[i], fist, (0.95 if on else 0.3 + 0.6 * clampf(mode_t / warm, 0.0, 1.0)) * (1.0 + 0.15 * sin(_clock * 33.0 + i)), tone, 1.3)
		_mark_at(2 + i, tip if on else Vector3.INF, tone, 1.3)
		var cross := _rail_cross(origin, dir) if on else Vector3.INF
		_mark_at(i, cross, tone, 0.8)
		_chips[i].global_position = tip - dir * 0.8
		_chips[i].emitting = on
		if on and not sweep_high and burn_now: # a low blade leaves its arc on the marble, and black on the barrier's foot
			arena.scorch(origin + dir * 5.0, 0.35, 0.8)
			arena.scorch(tip, 0.7, 0.9)
		var rel := Vector2(p.x - origin.x, p.z - origin.z)
		var fwd := Vector2(dir.x, dir.z)
		if not on or _beam_cool > 0.0 or not (rel.dot(fwd) > 0.8 and absf(rel.cross(fwd)) < 0.35):
			continue
		var over := p.y - center.y > (1.8 if sweep_high else 0.4)
		var under := sweep_high and _ducking()
		if over or under or not U.can_hurt():
			var at := origin + dir * rel.dot(fwd)
			_say_safe("JUMPED" if over else "DUCKED" if under else "SAFE", at - dir * 1.3, at + dir * 1.3, p)
		if not over and not under:
			_beam_cool = 1.0
			Vfx.flare(Vector3(p.x, y, p.z), tone, 1.2)
			_hurt(11.0, global_position, "heavy", "beam_high" if sweep_high else "beam_low")
	if mode_t > warm + 2.8:
		_set_mode(IDLE)


## The crews' tracers, and his own shots, miss by skating out of their line: seen from the lens, one can still run
## right through him. When it has gone by and lies across him in the picture, the game says that he dodged it.
func _signs(delta: float, p: Vector3) -> void:
	_safe_rest -= delta
	if _safe_word.visible:
		_safe_word.global_position = p + Vector3.UP * 2.3
	var cam := get_viewport().get_camera_3d()
	var combat := get_tree().get_first_node_in_group("combat")
	if _safe_rest > 0.0 or cam == null or combat == null or U.player_down_now():
		return
	var chest := p + Vector3.UP * 0.9
	var feet := p + Vector3.UP * 0.25
	var head := p + Vector3.UP * 1.65
	if cam.is_position_behind(feet) or cam.is_position_behind(head):
		return
	for b: Dictionary in combat.get("_tracers"):
		if b.life <= 0.0:
			continue
		var dir: Vector3 = (b.vel as Vector3).normalized()
		var tip: Vector3 = (b.node as Node3D).global_position
		var past := (tip - chest).dot(dir)
		# still on its way, or in the half metre that hits: not yet a miss
		if past <= 0.0 or past > 6.0 or (chest - tip + dir * past).length() < 0.55:
			continue
		var tail := tip - dir * 3.6
		if cam.is_position_behind(tip) or cam.is_position_behind(tail):
			continue
		var on := Geometry2D.get_closest_points_between_segments(cam.unproject_position(tail), cam.unproject_position(tip), cam.unproject_position(feet), cam.unproject_position(head))
		var wide := cam.unproject_position(chest).distance_to(cam.unproject_position(chest + cam.global_basis.x * 0.3))
		if on[0].distance_to(on[1]) < wide:
			_say_safe("DODGED", tip - dir * (past + 1.3), tip - dir * maxf(0.0, past - 1.3), p)
			return


## A word over his head and a flash along both edges of the beam from `a` to `z`, gone in under a second.
func _say_safe(word: String, a: Vector3, z: Vector3, p: Vector3) -> void:
	if _safe_rest > 0.0:
		return
	_safe_rest = SIGN_REST
	_safe_word.text = word
	var cam := get_viewport().get_camera_3d() # as big on the screen wherever the lens is: it is a word to the player
	_safe_word.pixel_size = 0.00042 * (p.distance_to(cam.global_position) if cam else 8.0)
	_safe_word.global_position = p + Vector3.UP * 2.3
	_safe_word.visible = true
	_safe_word.modulate.a = 1.0
	_safe_word.outline_modulate.a = 1.0
	var tween := _safe_word.create_tween().set_ignore_time_scale(true)
	tween.tween_property(_safe_word, "modulate:a", 0.0, 0.2).set_delay(0.55)
	tween.parallel().tween_property(_safe_word, "outline_modulate:a", 0.0, 0.2).set_delay(0.55)
	tween.tween_callback(_safe_word.hide)
	for i in _safe_edges.size():
		var edge := _safe_edges[i]
		var off := Vector3.UP * (0.17 if i == 0 else -0.17)
		U.aim_beam(edge, a + off, z + off)
		edge.transparency = 0.0
		var fade := edge.create_tween().set_ignore_time_scale(true)
		fade.tween_property(edge, "transparency", 1.0, 0.25).set_delay(0.15)
		fade.tween_callback(edge.hide)


func _ducking() -> bool:
	var s := U.player_state()
	var crouch: Variant = G.player.get("crouch")
	return s == 2 or s == 3 or s == 6 or crouch is float and (crouch as float) > 0.3


# --- the limo ----------------------------------------------------------------

func _limo_step(delta: float, p: Vector3) -> void:
	_limo_seen = _limo_seen or limo_p > 1.8
	if limo_p < 0.0:
		limo_t -= delta
		if limo_t > 0.0:
			return
		var side := randf() * TAU
		limo_from = center + Vector3(cos(side), 0, sin(side)) * (ARENA + 9.0)
		limo_dir = Vector3(p.x - limo_from.x, 0, p.z - limo_from.z).normalized()
		limo_p = 0.0
		_limo_hit = false
		_limo_strip = U.lane(self, U.HOSTILE, limo_from, limo_from + limo_dir * (ARENA * 2.0 + 18.0), 2.8, true)
		var path := "res://assets/models/cars/car_lux.glb"
		limo = (load(path) as PackedScene).instantiate() if ResourceLoader.exists(path) else Node3D.new()
		limo.top_level = true
		add_child(limo)
		_dress_limo(limo)
		limo.global_transform = Transform3D(Basis.looking_at(limo_dir), limo_from)
		limo.reset_physics_interpolation()
		limo.visible = false
		U.sfx_at("horn", limo_from)
		return
	limo_p += delta
	if limo_p < 1.1:
		_paint(_limo_strip, limo_from, limo_dir, ARENA * 2.0 + 18.0, 2.8, limo_p / 1.1)
		return
	if limo_p > 1.7 and _limo_strip:
		_limo_strip.visible = false
	limo.visible = true
	var travel := (limo_p - 1.1) * 30.0
	limo.global_position = limo_from + limo_dir * travel
	arena.dressing.smash(limo.global_position, limo_dir)
	var across := Vector3(-limo_dir.z, 0, limo_dir.x) * 0.85
	for k: float in [-1.0, 1.0]: # two black stripes where it came through
		var tyre := limo.global_position - limo_dir * 2.0 + across * k
		if Vector2(tyre.x - center.x, tyre.z - center.z).length() < ArenaT.LEASH + 3.0:
			arena.scorch(tyre, 0.3, 0.7)
	var rel := p - limo.global_position
	if not _limo_hit and absf(rel.dot(limo_dir)) < 3.3 and absf(rel.dot(Vector3(-limo_dir.z, 0, limo_dir.x))) < 1.5 and rel.y < 1.5:
		_limo_hit = true
		_shove(limo_dir * 12.0 + Vector3.UP * 6.0, "limo")
		_hurt(15.0, limo.global_position, "heavy", "limo")
	if travel > ARENA * 2.0 + 18.0:
		_end_limo()


## Headlights that cut through the rain: hot lamps, long cones and two real spots.
func _dress_limo(car: Node3D) -> void:
	for x: float in [-0.75, 0.75]:
		U.mesh_node(U.box(Vector3(0.36, 0.14, 0.08)), U.glow(Color(1.0, 0.95, 0.8), 3.0), car, Vector3(x, 0.7, -3.12))
		var beam := U.mesh_node(Car._cone(), Car._cone_mat, car, Vector3(x, 0.7, -3.1))
		beam.scale = Vector3(1.3, 1.3, 2.6)
		var spot := SpotLight3D.new()
		spot.light_color = Color(1.0, 0.92, 0.75)
		spot.light_energy = 8.0
		spot.spot_range = 22.0
		spot.spot_angle = 22.0
		spot.position = Vector3(x, 0.75, -3.2)
		car.add_child(spot)
		U.mesh_node(U.box(Vector3(0.4, 0.1, 0.08)), U.glow(U.CRIMSON, 2.5), car, Vector3(x, 0.8, 3.12))


func _end_limo() -> void:
	limo_p = -1.0
	limo_t = 5.5
	if limo:
		limo.queue_free()
		limo = null
	if _limo_strip:
		_limo_strip.queue_free()
		_limo_strip = null


# --- after-images --------------------------------------------------------------

## One set of three for the whole session, made behind the loading screen: putting three new bodies into the
## scene cost a frame of 76 ms at the start of the last phase, though building them takes one.
static var _ghost_set: Array[Node3D] = []


static func stock_ghosts(home: Node) -> Array[Node3D]:
	if _ghost_set.size() == 3 and _ghost_set.all(func(g: Variant) -> bool: return is_instance_valid(g) and not (g as Node).is_queued_for_deletion()):
		return _ghost_set
	_ghost_set.clear()
	for i in 3:
		var g := U.humanoid("boss")
		if not "skeleton" in g:
			g.free()
			_ghost_set.clear()
			break
		g.top_level = true
		g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		home.add_child(g)
		g.process_mode = Node.PROCESS_MODE_DISABLED
		var mat := U.glow(Color(U.GOLD, 0.2 - i * 0.05), 1.0, true).duplicate() as StandardMaterial3D
		mat.vertex_color_use_as_albedo = false # his mantle has colours of its own
		for m: Node in g.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).material_override = mat
		g.visible = false
		_ghost_set.append(g)
	return _ghost_set


func _make_ghosts() -> void:
	if not "skeleton" in vis:
		return
	_ghosts.assign(stock_ghosts(crowd if crowd and is_instance_valid(crowd) else get_parent()))
	_trail.clear()
	for g in _ghosts:
		g.scale = Vector3.ONE * SIZE
		_trail.append(vis.global_transform)


## Back on their shelf for the next fight.
func _drop_ghosts() -> void:
	for g: Variant in _ghosts:
		if is_instance_valid(g):
			(g as Node3D).visible = false
	_ghosts.clear()


func _step_ghosts(delta: float) -> void:
	if _ghosts.is_empty():
		return
	_trail_t -= delta
	if _trail_t > 0.0:
		return
	_trail_t = 0.09
	var src: Skeleton3D = vis.get("skeleton")
	for i in range(_ghosts.size() - 1, -1, -1):
		var g := _ghosts[i]
		var from: Node3D = _ghosts[i - 1] if i > 0 else vis
		var sk: Skeleton3D = g.get("skeleton")
		var other: Skeleton3D = from.get("skeleton")
		if sk == null or other == null or src == null:
			return
		for b in sk.get_bone_count():
			sk.set_bone_pose_rotation(b, other.get_bone_pose_rotation(b))
			sk.set_bone_pose_position(b, other.get_bone_pose_position(b))
		g.global_transform = from.global_transform
		# only trail while he is moving: standing still they would only blur him
		g.visible = g.global_position.distance_squared_to(vis.global_position) > 0.2


# --- damage --------------------------------------------------------------------

## A huge banked combo rattles him and fills your Overclock: the shield itself only falls to grinding.
func on_combo(total: int) -> void:
	if alive and total >= 5000:
		_do("stagger", "cower")
		G.add_special(0.34)
		G.toast.emit("HE FELT THAT: OVERCLOCK CHARGED", "good")


func take_hit(damage: float, impulse: Vector3, source: String) -> void:
	if not alive or _flung_off():
		return
	# riding one of the ramps into him hits harder
	var arm := _combat()
	var flying: bool = U.player_state() == 1 or arm != null and arm.get("strike") == "air"
	var boosted := source == "bash" and flying and _kick_t < 1.8
	if phase == 1:
		_throne_hit(damage, source, boosted)
		return
	var over: bool = is_instance_valid(G.player) and G.player.get("overclock") == true
	if source == "bash":
		damage = minf(damage, STUN_CAP) * (1.5 if boosted or over else 1.0)
		if boosted:
			G.toast.emit("RAMP STRIKE", "good")
			U.strike("Ramp Strike", 400, "air")
	var open := not _show_on and (mode == STUNNED or boosted and _clock >= _ramp_ready)
	if open and mode != STUNNED:
		_ramp_ready = _clock + RAMP_REST
	if phase == 3 and source == "bash" and over and open and hp <= max_hp / 6.0:
		damage = hp
		_finish = true
	elif not open:
		damage *= 0.08 # guarded: a scratch
		U.burst(focus_point(), "ricochet")
		U.sfx_at("shield_clang", global_position, -4.0, 1.3)
		if source == "bash" and (mode == IDLE or mode == FALL):
			_do("block_a", "block")
	else:
		if mode == STUNNED:
			if source == "bash" and open_hits == 0:
				damage = maxf(damage, _window * FIRST_BLOW)
			damage = minf(damage, _window * (1.2 if over else 1.0))
			_window -= damage
			if source == "bash": # a coin in passing does not use up his opening
				open_hits += 1
			if _window <= 1.0:
				open_hits = 3
		_do("hit_front", "hit")
		var big := mode == STUNNED and source == "bash" and open_hits == 1 # the first one that goes in: stage it
		var r: SkeletonModifier3D = Recoil.on(vis)
		if r:
			r.call("strike", impulse, 1.3 if big else (0.8 if source == "bash" else 0.45), source == "bash" and damage >= 30.0)
		Juice.hitstop(0.16 if big else (0.08 if source == "bash" else 0.04))
		if big:
			_big_hit(impulse)
	if phase == 3 and source == "bash" and not _finish and damage >= hp and not _show_on and not over and not _warned_finish and is_instance_valid(G.player) and "overclock" in G.player:
		# the first would-be killing blow asks for the finisher; the next one kills regardless
		_warned_finish = true
		damage = hp - 1.0
		G.add_special(1.0)
		G.toast.emit("FINISH HIM: OVERCLOCK [Q] + BASH", "good")
	if _show_on and damage > hp - LAST_STAND: # nobody beats him before he has shown what the last phase is about
		damage = maxf(0.0, hp - LAST_STAND)
		_shrug()
	_apply(damage)
	if alive and not _show_on:
		knock = impulse * 0.05


## The blow an opening is for: the world slows, a burst on his chest, rubble, and he is driven back a step.
func _big_hit(impulse: Vector3) -> void:
	var way := Vector3(impulse.x, 0, impulse.z)
	way = way.normalized() if way.length() > 0.1 else global_basis.z
	var at := focus_point() - way * 0.7
	Vfx.flare(at, U.GOLD, 1.4)
	Fx.impact(at, -way, U.BLUE, 2.2)
	U.burst(at, "smash")
	arena.dent(global_position, 2.6)
	Juice.shake(0.7)
	U.sfx_at("punch_heavy", global_position, 4.0, 0.7)
	U.sfx_at("board_clang", global_position, 2.0, 0.8)
	var from := global_position
	create_tween().tween_method(func(k: float) -> void:
		if alive and mode == STUNNED:
			var to := from + way * 1.4 * k
			_walk(Vector3(to.x - global_position.x, 0, to.z - global_position.z), 1.0), 0.0, 1.0, 0.18).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	var combat := _combat()
	if combat:
		combat.call("slowmo", 0.3, 0.35)
	var rig: Node = G.camera.get_parent() if G.camera else null
	if rig and rig.has_method("punch_in"): # camera_rig.gd: a short push toward the pair of them
		rig.call("punch_in", at, 0.45)


## A good line under his nose costs him something as well, wherever he stands: a few points, never the last ones.
func _on_banked(points: int, _label: String) -> void:
	if not alive or phase == 1 or _show_on or _flung_off() or points < 500 or U.player_pos().distance_to(global_position) > 22.0:
		return
	var sting := minf(minf(points / 1000.0 * STING, STING * 3.0), hp - _bound(phase) - 1.0)
	if sting > 0.5:
		if mode == IDLE or mode == FALL:
			_do("hit_front", "hit")
		_apply(sting)


func _throne_hit(damage: float, source: String, boosted: bool) -> void:
	if source == "coin":
		_shimmer = 0.6 if not shield_down else 0.0
		var floor_hp := maxf(_bound(1), max_hp * 5.0 / 6.0) if damage < LIGHT_COIN else _bound(1)
		_apply(clampf(hp - floor_hp, 0.0, damage))
		return
	if not shield_down:
		_shimmer = 1.0
		U.sfx_at("shield_clang", global_position)
		if boosted:
			G.toast.emit("SHIELD UP: GRIND THE COUPLINGS", "info")
		return
	if not boosted:
		U.burst(focus_point(), "ricochet")
		G.toast.emit("HIT IT OFF A RAMP", "info")
		return
	G.toast.emit("RAMP STRIKE", "good")
	U.strike("Ramp Strike", 400, "air")
	Juice.hitstop(0.08)
	if not _rocked:
		# the first one rocks the throne and he limps over to the other ramp; the second brings it down
		_rocked = true
		_apply((hp - _bound(1)) * 0.5)
		_shimmer = 0.0
		_do("stagger", "cower")
		var far_ := _ramp
		for q: Vector3 in arena.kickers:
			if q.distance_squared_to(_ramp) > far_.distance_squared_to(_ramp):
				far_ = q
		_ramp = far_
		_ramp_t = 12.0
		_attack_t = 0.8
		U.sfx_at("break_metal", global_position, 0.0, 0.8)
		G.toast.emit("ONE MORE: THE OTHER RAMP", "good")
		get_tree().call_group("missions", "say", "boss_go")
		return
	_apply(hp - _bound(1))


func _apply(damage: float) -> void:
	if damage <= 0.0:
		return
	if G.hp <= 0.0: # the skater went down first: a coin or a mast still on its way does not win it for him after that
		damage = minf(damage, hp - 1.0)
		if damage <= 0.0:
			return
	# one phase at a time: no blow carries over a boundary
	if phase < 3:
		damage = minf(damage, hp - _bound(phase))
	Fx.number(focus_point() + Vector3.UP * 1.0, minf(damage, hp), U.GOLD, 1.0, get_instance_id())
	Fx.impact(focus_point() - global_basis.z * 0.5, global_basis.z, U.GOLD, 0.8)
	hp = maxf(0.0, hp - damage)
	U.sfx_at("coin_hit", global_position)
	U.burst(focus_point(), "ricochet")
	if phase == 1 and hp <= _bound(1) + 0.01:
		_breather()
		_knock_down()
	elif phase == 2 and hp <= _bound(2) + 0.01:
		_breather()
		_enter_phase3()
	_emit_hp()
	if hp <= 0.0:
		var away := global_position - U.player_pos()
		away.y = 0.0
		away = away.normalized() if away.length() > 0.2 else global_basis.z
		# he comes down on his own terrace, where it can be watched: struck near the rim he goes back across it
		var inward := center - global_position
		inward.y = 0.0
		if inward.length() > 4.0 and (global_position + away * 9.0 - center).slide(Vector3.UP).length() > 11.0:
			away = inward.normalized()
		die(away * 6.0 + Vector3.UP * 11.0, "boss")


## The finish: slow motion, and out he goes through his own V.
func _v_sign(dir: Vector3) -> PackedVector3Array:
	var v := Node3D.new()
	get_parent().add_child(v)
	v.global_position = global_position + dir * 6.5 + Vector3.UP * 4.4
	v.rotation.y = atan2(-dir.x, -dir.z)
	var mesh := U.box(Vector3(0.45, 4.4, 0.25))
	for x: float in [-1.0, 1.0]:
		var bar := U.mesh_node(mesh, _metal(Color("c8962a"), 0.28), v, Vector3(x * 1.05, 0, 0))
		var tube := U.mesh_node(U.box(Vector3(0.16, 4.0, 0.3)), U.glow(U.GOLD, 1.6), bar)
		bar.rotation.z = -x * 0.48
		var t := bar.create_tween()
		t.tween_interval(0.42)
		t.tween_callback(func() -> void:
			U.burst(v.global_position, "explosion")
			U.burst(v.global_position, "coin")
			U.sfx_at("glass", v.global_position, 4.0, 0.7))
		t.tween_property(bar, "position", bar.position + Vector3(x * 3.0, -3.0, randf_range(-1, 1)), 0.5)
		t.parallel().tween_property(bar, "rotation", Vector3(randf_range(-3, 3), 0, -x * 3.0), 0.5)
		t.tween_property(bar, "transparency", 1.0, 0.3)
		t.parallel().tween_property(tube, "transparency", 1.0, 0.3)
	var gone := v.create_tween()
	gone.tween_interval(2.5)
	gone.tween_callback(v.queue_free)
	var combat := _combat()
	if combat:
		combat.call("slowmo", 0.22, 1.2)
	var rig: Node = G.camera.get_parent() if G.camera else null
	if rig and rig.has_method("cinematic"):
		var side := dir.cross(Vector3.UP).normalized()
		rig.call("cinematic", global_position + side * 8.0 - dir * 1.0 + Vector3.UP * 3.2, global_position + dir * 5.0 + Vector3.UP * 3.4, 1.4)
	var across := dir.cross(Vector3.UP).normalized()
	return PackedVector3Array([global_position + across * 8.0 - dir * 1.0 + Vector3.UP * 3.2, global_position + dir * 5.0 + Vector3.UP * 3.4])


func _on_death(_source: String) -> void:
	checkpoint = 1
	_shut_up()
	get_tree().create_timer(FALL_SHOW, true, false, true).timeout.connect(_show_is_over)
	var shot := _v_sign(Vector3(knock.x, 0, knock.z).normalized())
	_set_mode(IDLE)
	_end_limo()
	_clear_bombs()
	U.loop("throne_loop", 0.0)
	for n: Node3D in [_shield_fx, _stun_star, _halo, _mark, _gauntlet, _glow_disc, _charge]:
		n.visible = false
	_drop_ghosts()
	if arena:
		arena.finale(self, FALL_SHOW, shot[0], shot[1])
		arena = null
	G.boss_hp.emit(TITLE, -1.0)
	if not G.missions_done.has("m8"): # his purse is won once: a replay pays what missions.gd says and no more
		G.add_money(2000)
	U.burst(focus_point(), "coin")
	U.sfx("crowd_cheer")
	Juice.shake(0.8)
	_music_off()
	boss_defeated.emit()


func _show_is_over() -> void:
	fall_seen.emit()


## Dead men do not finish their sentences: his line fades where it is and the words go with it.
func _shut_up() -> void:
	_advice = ""
	var sfx := get_node_or_null("/root/Sfx")
	if sfx:
		var line := str(sfx.get("_line"))
		if line.begins_with("taunt_") or line.begins_with("voss_"):
			sfx.set("_cut_left", 0.12)
	if U.clock < _threat_end:
		G.subtitle.emit("VOSS", "", 0.0)
	_threat_end = 0.0


## Cleared or freed mid-fight: the boss bar and the throne's drone must go with him.
func _exit_tree() -> void:
	_beam_sound(false)
	_drop_ghosts()
	if not alive:
		return
	# a restart puts the next Voss in place before this one is gone: the bar, the drone and the music are his
	if _other_voss():
		return
	U.loop("throne_loop", 0.0)
	G.boss_hp.emit(TITLE, -1.0)
	_music_off()


func _other_voss() -> bool:
	if crowd == null or not is_instance_valid(crowd):
		return false
	for a: Actor in crowd.get("actors"):
		if a != self and a.kind == "boss" and a.alive:
			return true
	return false


## New Game and a fresh start of the mission begin at the throne: res://ai/boss.gd reset_checkpoint().
static func reset_checkpoint() -> void:
	checkpoint = 1
	_caught.clear()
	_taught.clear()


## His track for as long as he is here. Whatever played before is remembered across restarts.
func _music_on() -> void:
	if tag == "warm": # the loading screen's rehearsal
		return
	if crowd:
		crowd.set("music_lock", true)
	var now := U.track()
	if now != "boss":
		_before = now
	U.music("boss")


func _music_off() -> void:
	if crowd and is_instance_valid(crowd):
		crowd.set("music_lock", false)
	# somebody (the title screen) already chose something else: leave it
	if U.track() != "boss":
		return
	if G.heat >= 2.0:
		U.music("chase")
		return
	var back := _before if _before in ["skate", "cruise", "street"] else "skate"
	if back == "street":
		var missions := crowd.get_parent().get_node_or_null("Missions") if crowd and is_instance_valid(crowd) and crowd.get_parent() else null
		if missions and missions.get("_on_street") != true:
			back = "skate"
	U.music(back)
