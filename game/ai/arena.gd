extends Node3D
## The fight's own furniture: two hard-light kickers, two grind rails, three power couplings, the
## charge pillar, the banners of Voss's throne room and a leash ring. All of it is built when Voss
## arrives and taken away when he goes.

const Plain := preload("res://look/plain.gd")
const U := preload("ai_util.gd")
const LEASH := 16.5
const UNDER := 0.9 ## this far below the floor he is not on it any more
const GONE := 45.0 ## further off than this he has been taken somewhere else (a respawn, the map): leave him
const AWAY_TOLD := 1.5
const AWAY_FETCHED := 5.0
const HOME := Vector3(0, 0.25, 14.0) ## where he is put back: by the steps, clear of ramps and masts
const KICK_AT := 10.0
const Mast := preload("lamp_mast.gd")
const Fx := preload("fx.gd")
const Vfx := preload("res://look/vfx.gd")
const SetT := preload("arena_set.gd")
const Screens := preload("arena_screens.gd")
const Scars := preload("arena_scars.gd")
const LAMPS := 24 ## mirror images the wet floor can carry
const ARC_ON := 1.2 ## a rail's warning before the current comes
const LIVE_FOR := 3.6
const DEAD_FOR := 5.0
const CURRENT := Color(0.66, 0.5, 1.0) ## the current is violet: not the red of a blow, not the blue of a ledge

var center := Vector3.ZERO
var dressing: SetT ## cables and barrier
var scars: Scars ## what the fight has done to the floor
var _ember := 0.0 ## the last phase: the cracks glow
var burning := false
var _away := 0.0 ## seconds he has been off the arena
var _finale := -1.0 ## seconds the place stays after the last blow, -1 while the fight runs
var _over := 0.0
var _fallen: Node3D
var _eye_on := Vector3.ZERO
var _look_on := Vector3.ZERO
var _held := false
var kickers: PackedVector3Array = []
var rails: Array[Rail] = []
var couplings: PackedVector3Array = [] ## where to grind to cut Voss's shield
var coupling_dir: PackedVector3Array = [] ## the way the grindable runs there
var live: Array[bool] = []
var pillar: Node3D
var masts: Array[Mast] = []
var _wall: Array[MeshInstance3D] = []
var _nodes: Array[Node3D] = []
var _tethers: Array[MeshInstance3D] = []
var _rings: Array = [] ## per coupling, the two rings that turn about its core
var _hot := 0.0
var _spin := 0.0
var _follow: OmniLight3D
var _decks: Array[MeshInstance3D] = []
var _shade: MeshInstance3D
var _shade_a := 0.0
var _spot: SpotLight3D
var _rim_him: OmniLight3D
var _rim_me: OmniLight3D
var _wall_ring: Vector4 ## the shock on the floor: x, z, radius, strength
var _crack: Vector4 ## the dent the slam left: x, z, radius, strength
var _beam: Vector4
var _beam_col: Vector4
var _debris: GPUParticles3D
var _wheel: Array[Rail] = [] ## the terrace's three low rails round the middle: they carry the current
var hot_rails: Array[Rail] = []
var current_live := false
var _current_t := 0.0
var _current_i := 0
var _bolts: MeshInstance3D
var _zap_t := 0.0
var _zap_from := Vector3.ZERO
var _zap_to := Vector3.ZERO
var _bolt_t := 0.0

const PROPS := "res://assets/models/arena_props.glb"
const SHADE := 0.74
static var plain := false ## tests/shot_phases.gd: build everything from boxes, to weigh the models against


## One of the modelled props, or null while the file is not there (then the boxes below stand in).
static func prop(prop_name: String) -> Node3D:
	var file := load(PROPS) as PackedScene if not plain and ResourceLoader.exists(PROPS) else null
	if file == null:
		return null
	var all := file.instantiate()
	var one := all.find_child(prop_name, true, false) as Node3D
	if one:
		one.get_parent().remove_child(one)
		one.owner = null
		one.transform = Transform3D(Basis.from_scale(one.scale), Vector3.ZERO)
	all.free()
	return one


func build(at: Vector3) -> void:
	center = at
	get_tree().set_group("arena_dusk", "visible", true)
	top_level = true
	global_position = Vector3.ZERO
	for deg: float in [0.0, 180.0]:
		_kicker(deg_to_rad(deg))
	for deg: float in [270.0, 90.0]:
		_rail(deg_to_rad(deg))
	for h: float in [0.5, 1.5]:
		var ring := U.ring(self, U.BLUE, LEASH + 0.35, 0.06, 0.8)
		ring.scale = Vector3.ONE
		ring.global_position = center + Vector3.UP * h
		_wall.append(ring)
	_throne_room()
	_couplings()
	for deg: float in [40.0, 140.0, 220.0, 320.0]: # between ramp and rail: four things to bring down on him
		var mast := Mast.new()
		add_child(mast)
		mast.center = center
		mast.global_position = center + Vector3(cos(deg_to_rad(deg)), 0, sin(deg_to_rad(deg))) * 12.6
		mast.rotation.y = atan2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)))
		mast.visible = false # nothing to win with them while he flies: they come up when he is on his feet
		masts.append(mast)
	dressing = SetT.new()
	add_child(dressing)
	dressing.build(center, couplings)
	_dim_floor()
	scars = Scars.new(LEASH + 5.0)
	_shade_mat.set_shader_parameter("soot_map", scars.soot_tex)
	_shade_mat.set_shader_parameter("crack_map", scars.crack_tex)
	_shade_mat.set_shader_parameter("half_side", scars.half)
	# a cool light that stays with the skater, so he keeps an edge whatever is burning behind him: an edge, his jacket stays black
	_follow = OmniLight3D.new()
	_follow.light_color = Color(0.72, 0.86, 1.0)
	_follow.light_energy = 0.5
	_follow.omni_range = 4.5
	_follow.light_specular = 0.2
	add_child(_follow)
	_stage_lights()
	_bolts = MeshInstance3D.new()
	_bolts.mesh = ImmediateMesh.new()
	_bolts.material_override = U.glow(CURRENT, 2.2, true)
	_bolts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolts.top_level = true
	add_child(_bolts)


## A key from high over the middle that goes with Voss, and an edge behind each of the two fighters. No shadows:
## three lights cost next to nothing, three shadow maps would.
func _stage_lights() -> void:
	_spot = SpotLight3D.new()
	_spot.light_color = Color(1.0, 0.93, 0.85)
	_spot.light_energy = 9.0
	_spot.spot_range = 24.0
	_spot.spot_angle = 24.0
	_spot.spot_angle_attenuation = 1.4
	_spot.spot_attenuation = 0.5
	_spot.light_specular = 0.4
	add_child(_spot)
	_spot.global_position = center + Vector3(0, 13, 6)
	_spot.look_at(center + Vector3.UP * 2.0)
	for i in 2:
		var l := OmniLight3D.new()
		l.light_color = Color(0.55, 0.7, 1.0) if i == 0 else Color(1.0, 0.62, 0.4)
		l.light_energy = 6.0 if i == 0 else 0.9
		l.omni_range = 4.6 if i == 0 else 3.2
		l.light_specular = 1.0
		add_child(l)
		if i == 0:
			_rim_him = l
		else:
			_rim_me = l


## Every tick: the lights follow the two of them, and the wet floor is told what stands on it. `him` is Voss's
## feet, `wreck` his burning throne (INF while he still flies it).
func stage(delta: float, him: Vector3, flying: bool, wreck: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	var me := U.player_pos()
	var eye := cam.global_position if cam else me + Vector3(0, 3, 6)
	var tall := 2.6 if flying else 3.7
	var mid := him + Vector3.UP * tall * 0.6
	# from his front quarter, so his face and chest take it
	var side := eye - him
	side.y = 0.0
	side = side.normalized().rotated(Vector3.UP, 0.5) if side.length() > 0.5 else Vector3.BACK
	var want := him + side * 6.0 + Vector3.UP * 10.0
	_spot.global_position = _spot.global_position.lerp(want, 1.0 - exp(-4.0 * delta))
	if _spot.global_position.distance_to(mid) > 0.5:
		_spot.look_at(mid)
	var away := him - eye
	away.y = 0.0
	away = away.normalized() if away.length() > 0.5 else Vector3.FORWARD
	_rim_him.global_position = him + away * 1.7 + Vector3.UP * (tall + 0.3) + Vector3.UP.cross(away) * 0.9
	var back := me - eye
	back.y = 0.0
	back = back.normalized() if back.length() > 0.5 else Vector3.FORWARD
	_rim_me.global_position = me + back * 1.2 + Vector3.UP * 2.3 - Vector3.UP.cross(back) * 0.7
	_eye = eye
	var ahead := -cam.global_basis.z if cam else Vector3.FORWARD
	_look = Vector3(ahead.x, 0, ahead.z).normalized()
	_mirror(him, me, flying, wreck)
	_current_draw(delta)


var _eye := Vector3.ZERO
var _look := Vector3.FORWARD
var _lamp_at: PackedVector4Array = []
var _lamp_col: PackedVector4Array = []


func _image(at: Vector3, foot: float, head: float, color: Color, width: float, power: float) -> void:
	var to := at - _eye
	to.y = 0.0
	if to.length_squared() > 4.0 and to.normalized().dot(_look) < 0.45: # its image could not be on the screen
		return
	if _lamp_at.size() < LAMPS:
		_lamp_at.append(Vector4(at.x, at.z, at.y - center.y + foot, at.y - center.y + head))
		_lamp_col.append(Vector4(color.r * power, color.g * power, color.b * power, width))


func _mirror(him: Vector3, me: Vector3, flying: bool, wreck: Vector3) -> void:
	_lamp_at.clear()
	_lamp_col.clear()
	var lift := 1.4 if flying else 0.0
	_image(him, 0.1 - lift * 0.3, 2.6, Color(0.9, 0.05, 0.04), 0.5, 0.42) # the red coat
	_image(him, 2.6, 3.9, Color(1.0, 0.72, 0.35), 0.3, 0.5) # and what is gold above it
	_image(him + Vector3(0.45, 0, 0), 0.6, 3.4, Color(0.6, 0.7, 0.9), 0.09, 0.4)
	_image(me, 0.1, 1.9, Color(0.1, 0.55, 1.0), 0.22, 0.34)
	if wreck.is_finite():
		_image(wreck, 0.0, 2.4, Color(1.0, 0.36, 0.05), 0.9, 0.55)
	for i in live.size():
		if live[i]:
			_image(couplings[i], 0.5, 8.0, U.BLUE, 0.16, 0.5)
	for r in hot_rails:
		for k: float in [0.2, 0.5, 0.8]:
			var q := r.sample(r.length * k)
			_image(q, 0.0, 0.9, CURRENT, 0.35, 0.8 if current_live else 0.2)
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0
		_image(center + Vector3(cos(a), 0, sin(a)) * (LEASH + 1.8), 0.6, 1.5, Color(1.0, 0.34, 0.06), 0.28, 0.5)
	for c: Array in [[-18.4, -18.2], [18.4, -18.2]]: # the lamp masts at the back corners
		_image(center + Vector3(c[0], 0, c[1]), 6.8, 8.4, Color(0.3, 0.6, 1.0), 0.45, 0.55)
	while _lamp_at.size() < LAMPS:
		_lamp_at.append(Vector4.ZERO)
		_lamp_col.append(Vector4.ZERO)
	_shade_mat.set_shader_parameter("lamp_at", _lamp_at)
	_shade_mat.set_shader_parameter("lamp_col", _lamp_col)
	_shade_mat.set_shader_parameter("pool", Vector4(him.x, him.z, 4.6, 1.0))
	_shade_mat.set_shader_parameter("middle", Vector2(center.x, center.z))
	_shade_mat.set_shader_parameter("ring", _wall_ring)
	_crack.w = maxf(0.0, _crack.w - get_physics_process_delta_time() * 0.45)
	_shade_mat.set_shader_parameter("crack", _crack)
	_shade_mat.set_shader_parameter("beam", _beam)
	_shade_mat.set_shader_parameter("beam_col", _beam_col)
	_ember = move_toward(_ember, 1.0 if burning else 0.0, get_physics_process_delta_time() * 0.6)
	_shade_mat.set_shader_parameter("ember", _ember)
	scars.flush(get_physics_process_delta_time())


## The shockwave is out at `radius` round `at`: it lights the floor ahead, leaves it dark behind and throws rubble.
func shock(at: Vector3, radius: float) -> void:
	var fade := 1.0 - smoothstep(13.0, 18.0, radius)
	_wall_ring = Vector4(at.x, at.z, radius, fade)
	if radius < 13.0:
		if _debris == null: # made for the first ring: most fights of the warm-up and the tests never slam
			_debris = Vfx.ring_debris(self)
		Vfx.debris_at(_debris, Vector3(at.x, center.y + 0.15, at.z), radius)
	elif _debris:
		_debris.emitting = false


func shock_over() -> void:
	_wall_ring.w = 0.0
	if _debris:
		_debris.emitting = false


## His fist went into the floor here.
func dent(at: Vector3, radius: float = 4.2) -> void:
	_crack = Vector4(at.x, at.z, radius, 1.0)
	crack(at, radius * 0.8)
	scorch(at, radius * 0.45, 0.6)


## These stay for the rest of the fight: a split in the marble, and a black burn.
func crack(at: Vector3, radius: float, strength: float = 1.0) -> void:
	scars.crack(Vector2(at.x - center.x, at.z - center.z), radius * 2.0, strength)


func scorch(at: Vector3, radius: float, strength: float = 1.0) -> void:
	scars.soot(Vector2(at.x - center.x, at.z - center.z), radius * 2.0, strength)


## The two blades as the floor sees them: one line through `at` at height `y`, turned `angle`. Power 0: off.
func beams(at: Vector3, angle: float, color: Color, power: float) -> void:
	_beam = Vector4(at.x, at.z, at.y - center.y, angle)
	_beam_col = Vector4(color.r, color.g, color.b, power)


# --- rails under current ------------------------------------------------------

## The terrace's own low rails round the middle.
func wheel() -> Array[Rail]:
	if _wheel.is_empty() and G.city and "rails" in G.city:
		for r: Rail in G.city.get("rails"):
			var m := r.sample(r.length * 0.5) - center
			if not r in rails and Vector2(m.x, m.z).length() < 8.0:
				_wheel.append(r)
	return _wheel


## He is beaten: for `seconds` on the clock on the wall the place stays, the lens at `eye` follows him down from `look`,
## the skater is brought to a stand with the leash still on him, and then all of it goes.
func finale(who: Node3D, seconds: float, eye: Vector3, look: Vector3) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_finale = seconds
	_fallen = who
	_eye_on = eye
	_look_on = look
	current(0.0, 0)
	shock_over()
	beams(Vector3.ZERO, 0.0, Color.BLACK, 0.0)
	call_ramps(false)
	if not is_instance_valid(G.player):
		return
	if U.player_state() == 2 and Vector2(U.player_pos().x - center.x, U.player_pos().z - center.z).length() > LEASH:
		var out := U.player_pos() - center
		out = Vector3(out.x, 0, out.z).normalized()
		G.player.call("teleport", center + out * (LEASH - 1.0) + Vector3.UP * 0.25, -out) # off the lip's own rail
	if G.player.has_method("set_input_enabled"):
		G.player.call("set_input_enabled", false)
		_held = true


func _physics_process(delta: float) -> void:
	if _finale < 0.0:
		return
	var real := delta / clampf(Engine.time_scale, 0.05, 1.0) # slow motion does not stretch it
	_over += real
	if _over >= _finale:
		_let_go()
		queue_free()
		return
	if is_instance_valid(G.player):
		var v := U.player_vel()
		var keep := exp(-3.5 * real)
		G.player.set("velocity", Vector3(v.x * keep, v.y, v.z * keep))
		leash(delta)
	var rig: Node = G.camera.get_parent() if G.camera else null
	if rig and rig.has_method("cinematic"):
		if is_instance_valid(_fallen):
			var at := _fallen.global_position + Vector3.UP * 1.5
			at.y = maxf(at.y, center.y + 0.6)
			_look_on = _look_on.lerp(at, 1.0 - exp(-2.5 * real))
		rig.call("cinematic", _eye_on, _look_on, 0.25)


func _let_go() -> void:
	if _held and is_instance_valid(G.player):
		G.player.call("set_input_enabled", true)
	_held = false


## `count` of the low rails in the middle take current by turns: a violet flicker first, then they are live. A
## skater who rolls over a live one is bitten; one who grinds it carries the current to Voss. 0 switches it off.
func current(delta: float, count: int) -> void:
	wheel()
	if count <= 0 or _wheel.is_empty():
		current_live = false
		hot_rails.clear()
		_current_t = 0.0
		return
	_current_t += delta
	var at := fmod(_current_t, DEAD_FOR + ARC_ON + LIVE_FOR)
	var turn := int(_current_t / (DEAD_FOR + ARC_ON + LIVE_FOR))
	if at < DEAD_FOR:
		current_live = false
		hot_rails.clear()
		return
	if hot_rails.is_empty() or turn != _current_i:
		_current_i = turn
		hot_rails.clear()
		for i in mini(count, _wheel.size()):
			hot_rails.append(_wheel[(turn + i) % _wheel.size()])
		U.sfx_at("couple_short", hot_rails[0].sample(hot_rails[0].length * 0.5), -4.0, 1.4)
	var on := at >= DEAD_FOR + ARC_ON
	if on and not current_live:
		for r in hot_rails:
			var m := r.sample(r.length * 0.5)
			U.sfx_at("couple_short", m, 2.0, 0.8)
			Vfx.flare(m, CURRENT, 0.6)
	current_live = on


## Is this spot right on a live rail?
func on_live_rail(p: Vector3) -> bool:
	if not current_live:
		return false
	for r in hot_rails:
		for i in r.points.size() - 1:
			var q := Geometry3D.get_closest_point_to_segment(p, r.points[i], r.points[i + 1])
			if Vector2(p.x - q.x, p.z - q.z).length() < 0.45 and absf(p.y - q.y) < 0.7:
				return true
	return false


## An arc jumps from the rail to him.
func zap(from: Vector3, to: Vector3) -> void:
	_zap_from = from
	_zap_to = to
	_zap_t = 0.35
	Vfx.flare(to, CURRENT, 0.9)


func _current_draw(delta: float) -> void:
	_zap_t -= delta
	_bolt_t -= delta
	if _bolt_t > 0.0:
		return
	_bolt_t = 0.05
	var mesh := _bolts.mesh as ImmediateMesh
	mesh.clear_surfaces()
	if hot_rails.is_empty() and _zap_t <= 0.0:
		return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in hot_rails:
		var n := int(r.length / 0.3) + 1
		for strand in 3 if current_live else 1:
			var last := r.sample(0.0)
			for i in range(1, n + 1):
				var next := r.sample(r.length * i / n)
				if current_live:
					next += Vector3(randf_range(-0.14, 0.14), randf_range(-0.04, 0.34) * (1.0 if strand > 0 else 0.3), randf_range(-0.14, 0.14))
				if current_live or (i + int(_current_t * 14.0)) % 3 == 0:
					_quad(mesh, last, next, 0.07 if current_live and strand == 0 else 0.03)
				last = next
	if _zap_t > 0.0:
		for strand in 3:
			var last := _zap_from
			for i in range(1, 15):
				var next := _zap_from.lerp(_zap_to, i / 14.0)
				if i < 14:
					next += Vector3(randf_range(-0.35, 0.35), randf_range(-0.35, 0.35), randf_range(-0.35, 0.35))
				_quad(mesh, last, next, 0.14 if strand == 0 else 0.05)
				last = next
	mesh.surface_end()


## One stroke of lightning: a flat strip up and one across, so it has width from anywhere.
func _quad(mesh: ImmediateMesh, a: Vector3, b: Vector3, w: float) -> void:
	var side := (b - a).cross(Vector3.UP).normalized() * w
	for off: Vector3 in [Vector3.UP * w, side]:
		for v: Vector3 in [a - off, b - off, b + off, a - off, b + off, a + off]:
			mesh.surface_add_vertex(v)


## The terrace is painted in the same orange as his attacks. For the length of the fight its floor goes dark and
## wet, so that anything lit on it is a warning, and whoever stands on it stands on his own picture.
func _dim_floor() -> void:
	if _shade_mat == null:
		var sh := Shader.new()
		sh.code = FLOOR
		_shade_mat = ShaderMaterial.new()
		_shade_mat.shader = sh
		_shade_mat.render_priority = -8 # under every telegraph
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (LEASH + 5.0) * 2.0
	_shade = U.mesh_node(plane, _shade_mat, self)
	_shade.global_position = center + Vector3.UP * 0.025
	_shade.set_instance_shader_parameter("amount", 0.0)


static var _shade_mat: ShaderMaterial

## The mirror is worked out, not rendered: for each thing that shines, how near the reflected ray passes to it.
const FLOOR := """shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, shadows_disabled, fog_disabled;
instance uniform float amount = 0.0;
uniform vec4 lamp_at[24]; // x, z, foot and head above the floor
uniform vec4 lamp_col[24]; // light, half width
uniform vec4 pool; // x, z, radius, power
uniform vec2 middle;
uniform vec4 ring; // x, z, radius, power
uniform vec4 crack; // x, z, radius, power
uniform vec4 beam; // x, z, height, angle
uniform vec4 beam_col; // light, power
uniform sampler2D soot_map : filter_linear, repeat_disable;
uniform sampler2D crack_map : filter_linear, repeat_disable;
uniform float half_side = 21.5;
uniform float ember; // the last phase: what is split open glows
varying vec3 w;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float edge = 1.0 - smoothstep(0.86, 1.0, length(UV - 0.5) * 2.0);
	float puddle = smoothstep(0.5, 0.78, noise(w.xz * 0.27) * 0.75 + noise(w.xz * 0.9) * 0.35);
	vec3 rd = normalize(w - CAMERA_POSITION_WORLD);
	rd.y = max(-rd.y, 0.02);
	vec2 ripple = sin(w.zx * vec2(9.0, 7.3) + TIME * vec2(5.0, -4.2) + sin(w.xz * 3.1) * 2.0); // rain on it
	vec2 o = w.xz + ripple * 0.07 * (1.0 - 0.6 * puddle);
	float fl = max(dot(rd.xz, rd.xz), 0.001);
	vec3 light = vec3(0.0);
	for (int i = 0; i < 24; i++) {
		if (lamp_col[i].w <= 0.0) break;
		vec2 to = lamp_at[i].xy - o;
		float s = max(dot(to, rd.xz) / fl, 0.0);
		vec2 miss = to - rd.xz * s;
		float y = rd.y * s;
		float tall = smoothstep(lamp_at[i].z - 0.4, lamp_at[i].z + 0.15, y) * (1.0 - smoothstep(lamp_at[i].w - 0.3, lamp_at[i].w + 1.2, y));
		light += lamp_col[i].rgb * exp(-dot(miss, miss) / (lamp_col[i].w * lamp_col[i].w)) * tall;
	}
	light *= mix(0.4, 1.15, puddle);
	if (beam_col.a > 0.0) {
		vec2 dir = vec2(cos(beam.w), sin(beam.w));
		vec2 q = o + rd.xz * (beam.z / rd.y) - beam.xy; // the blade's image
		float d = length(q - dir * clamp(dot(q, dir), -22.0, 22.0));
		light += beam_col.rgb * beam_col.a * exp(-d * d * 14.0) * mix(0.3, 0.75, puddle);
		vec2 u = o - beam.xy; // and what it lights straight under itself
		float a = dot(u, dir);
		float du = length(u - dir * a);
		light += beam_col.rgb * beam_col.a * (exp(-du * du * 2.2) * 0.34) * smoothstep(0.9, 2.0, abs(a)) * (1.0 - smoothstep(18.0, 22.0, abs(a)));
	}
	// the key light's pool, and a fainter one on the middle of the ring
	vec2 p = (w.xz - pool.xy) / pool.z;
	float lit = exp(-dot(p, p) * 1.7) * pool.w;
	vec2 m = (w.xz - middle) / 8.0;
	float mid = exp(-dot(m, m) * 1.6);
	light += vec3(0.5, 0.52, 0.6) * (lit * 0.075 + mid * 0.022) * (0.55 + 0.8 * puddle);
	float dark = 0.0;
	if (ring.w > 0.0) {
		float x = length(w.xz - ring.xy) - ring.z;
		dark = ring.w * exp(-(x + 1.5) * (x + 1.5) * 0.7);
		light += vec3(1.0, 0.3, 0.05) * ring.w * (exp(-(x - 0.55) * (x - 0.55) * 5.0) * 0.22 + exp(-abs(x) * 1.6) * 0.025) * (0.6 + 0.7 * puddle);
		vec2 q = o + rd.xz * (0.35 / rd.y) - ring.xy;
		float x2 = length(q) - ring.z;
		light += vec3(1.0, 0.36, 0.07) * ring.w * exp(-x2 * x2 * 9.0) * 0.25 * puddle;
	}
	if (crack.w > 0.0) {
		vec2 c = w.xz - crack.xy;
		float r = length(c);
		if (r < crack.z) {
			float a = atan(c.y, c.x) / TAU * 11.0 + noise(c * 1.6) * 0.9;
			float line = 1.0 - smoothstep(0.02, 0.09, abs(fract(a) - 0.5) * r * 0.6);
			float round_ = 1.0 - smoothstep(0.02, 0.11, abs(fract(r * 0.75 + noise(c * 2.1) * 0.5) - 0.5));
			float fade = (1.0 - smoothstep(crack.z * 0.45, crack.z, r)) * min(1.0, crack.w * 2.0);
			float cut = max(line, round_ * 0.6) * fade;
			dark += cut * 0.9 + 0.35 * fade * exp(-r * r * 0.35);
			light += vec3(1.0, 0.4, 0.06) * cut * max(0.0, crack.w * 2.0 - 1.0) * 0.8;
		}
	}
	// what the fight has left: black burns with pale ash in them, and splits whose broken edges catch the light
	vec2 suv = (w.xz - middle) / (half_side * 2.0) + 0.5;
	float soot = texture(soot_map, suv).a;
	float split = texture(crack_map, suv).a;
	float fleck = step(0.72, noise(w.xz * 9.0));
	light += vec3(0.045, 0.04, 0.036) * soot * (1.0 - soot * 0.7) * fleck;
	float core = smoothstep(0.55, 0.9, split);
	light += vec3(0.05, 0.055, 0.07) * smoothstep(0.15, 0.45, split) * (1.0 - core);
	// ember, deep in the splits and in patches: dim, so a red lane or a blade is never taken for it
	light += vec3(0.24, 0.035, 0.002) * smoothstep(0.82, 1.0, split) * ember * (0.6 + 0.4 * sin(TIME * 1.7 + noise(w.xz * 0.8) * 9.0)) * smoothstep(0.45, 0.7, noise(w.xz * 0.45 + 3.0));
	dark += core * 0.9;
	float alpha = clamp(amount * mix(1.0, 0.66, lit) * (1.0 + 0.1 * puddle) + dark * 0.35, 0.0, 0.94) * edge;
	alpha = mix(alpha, 0.97, clamp(max(soot * 0.85, core) * min(1.0, amount * 2.0), 0.0, 1.0));
	ALBEDO = mix(vec3(0.022, 0.024, 0.046), vec3(0.004, 0.003, 0.004), soot) * alpha + light * edge * clamp(amount * 1.4, 0.0, 1.0);
	ALPHA = alpha;
}
"""


## A ramp that rises toward the middle, so riding in from the rim throws you at him.
func _kicker(a: float) -> void:
	var out := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-out.z, 0, out.x) * 1.6
	var low := center + out * (KICK_AT + 1.7)
	var high := center + out * (KICK_AT - 1.5)
	var up := Vector3.UP * 0.95
	var v := PackedVector3Array([low - side, low + side, high + side, high - side, high + side + up, high - side + up])
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = v
	shape.shape = hull
	body.add_child(shape)
	add_child(body)
	var ramp := Node3D.new()
	add_child(ramp)
	ramp.global_transform = Transform3D(Basis(-side.normalized(), Vector3.UP, out), center + out * KICK_AT)
	_decks.append(_ramp_body(ramp))
	kickers.append((low + high) * 0.5)


static var _deck_mesh: ArrayMesh
static var _frame_mesh: ArrayMesh
static var _deck_mat: ShaderMaterial
static var _frame_mat: StandardMaterial3D
static var _lip_mat: StandardMaterial3D
const TOE := Vector2(1.7, 0.0) ## the foot of the slope: distance out, height
const TOP := Vector2(-1.5, 0.95)


## A steel launch ramp: tread-plate deck on a braced frame, a pipe for a lip, a light under each edge.
## Local axes: +Z is out toward the rim, where you come from. Returns the deck.
func _ramp_body(root: Node3D) -> MeshInstance3D:
	if _deck_mesh == null:
		_build_ramp()
	var deck := U.mesh_node(_deck_mesh, _deck_mat, root)
	U.mesh_node(_frame_mesh, null, root)
	return deck


func _build_ramp() -> void:
	_deck_mat = ShaderMaterial.new()
	_deck_mat.shader = preload("shaders/ramp.gdshader")
	_frame_mat = StandardMaterial3D.new()
	_frame_mat.albedo_color = Color("7b8494")
	_frame_mat.metallic = 0.25
	_frame_mat.roughness = 0.5
	Plain.tidy(_frame_mat)
	_lip_mat = StandardMaterial3D.new()
	_lip_mat.albedo_color = Color("b9c2cf")
	_lip_mat.metallic = 0.7
	_lip_mat.roughness = 0.3
	Plain.tidy(_lip_mat)
	var toe := Vector3(0, TOE.y, TOE.x)
	var top := Vector3(0, TOP.y, TOP.x)
	var along := (top - toe).normalized()
	var long := toe.distance_to(top)
	var face := Vector3.RIGHT.cross(along).normalized() * -1.0
	if face.y < 0.0:
		face = -face
	# the deck: one sheet, its UV in metres, three centimetres proud of the collision hull's face
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(face)
	st.set_tangent(Plane(Vector3.RIGHT, 1.0))
	var lift := face * 0.012
	var corner := [toe - Vector3.RIGHT * 1.6, toe + Vector3.RIGHT * 1.6, top + Vector3.RIGHT * 1.6, top - Vector3.RIGHT * 1.6]
	var uv := [Vector2(-1.6, 0), Vector2(1.6, 0), Vector2(1.6, long), Vector2(-1.6, long)]
	for i: int in [0, 2, 1, 0, 3, 2]:
		st.set_uv(uv[i])
		st.add_vertex(corner[i] + lift)
	_deck_mesh = st.commit()
	# the frame, merged by material: steel, bright steel, blue light
	var steel := SurfaceTool.new()
	var bright := SurfaceTool.new()
	var light := SurfaceTool.new()
	var bar := func(to: SurfaceTool, a: Vector3, b: Vector3, thick: float, tall: float) -> void:
		var d := b - a
		var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.BACK
		to.append_from(U.box(Vector3(thick, tall, d.length())), 0, Transform3D(Basis.looking_at(d.normalized(), up), (a + b) * 0.5))
	for x: float in [-1.56, 1.56]:
		var w := Vector3.RIGHT * x
		bar.call(steel, toe + w - face * 0.07 + along * 0.05, top + w - face * 0.07, 0.09, 0.13) # stringer
		bar.call(steel, Vector3(x, 0.05, TOE.x - 0.3), Vector3(x, 0.05, TOP.x), 0.09, 0.09) # sole
		for k: float in [0.4, 0.7, 1.0]:
			var at := toe.lerp(top, k)
			bar.call(steel, Vector3(x, 0.05, at.z), Vector3(x, at.y - 0.1, at.z), 0.07, 0.07)
		bar.call(steel, Vector3(x, 0.08, toe.lerp(top, 0.4).z), Vector3(x, toe.lerp(top, 0.7).y - 0.12, toe.lerp(top, 0.7).z), 0.045, 0.045)
		bar.call(steel, Vector3(x, 0.08, toe.lerp(top, 0.7).z), Vector3(x, top.y - 0.12, top.z), 0.045, 0.045)
		var outer := Vector3.RIGHT * signf(x) * 0.055
		bar.call(light, toe + w + outer - face * 0.03 + along * 0.15, top + w + outer - face * 0.03, 0.02, 0.025)
	for y: float in [0.06, 0.48, 0.86]:
		bar.call(steel, Vector3(-1.56, y, TOP.x), Vector3(1.56, y, TOP.x), 0.06, 0.08)
	bar.call(steel, Vector3(-1.5, 0.1, TOP.x), Vector3(0, 0.84, TOP.x), 0.045, 0.045)
	bar.call(steel, Vector3(1.5, 0.1, TOP.x), Vector3(0, 0.84, TOP.x), 0.045, 0.045)
	# a sheet behind the bracing, set in from the frame, so nobody looks through a solid ramp
	for x: float in [-1.5, 1.5]:
		var foot := Vector3(x, 0.0, TOE.x - 0.2)
		var pts := [foot, Vector3(x, 0.0, TOP.x), Vector3(x, TOP.y - 0.05, TOP.x)]
		var order := [0, 1, 2] if x < 0.0 else [0, 2, 1]
		var sheet := SurfaceTool.new()
		sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i: int in order:
			sheet.set_normal(Vector3.RIGHT * signf(x))
			sheet.set_uv(Vector2.ZERO)
			sheet.add_vertex(pts[i])
		steel.append_from(sheet.commit(), 0, Transform3D.IDENTITY)
	# from the middle of the terrace you see its back: a light under the lip says where it is
	bar.call(light, Vector3(-1.5, TOP.y - 0.1, TOP.x - 0.045), Vector3(1.5, TOP.y - 0.1, TOP.x - 0.045), 0.02, 0.03)
	steel.append_from(U.box(Vector3(3.0, 0.86, 0.02)), 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.45, TOP.x + 0.06)))
	var pipe := CylinderMesh.new()
	pipe.top_radius = 0.045
	pipe.bottom_radius = 0.045
	pipe.height = 3.26
	pipe.radial_segments = 10
	pipe.rings = 0
	bright.append_from(pipe, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), top - face * 0.02))
	bar.call(bright, toe + Vector3(-1.6, 0.012, -0.12), toe + Vector3(1.6, 0.012, -0.12), 0.24, 0.012) # toe plate
	_frame_mesh = ArrayMesh.new()
	for part: Array in [[steel, _frame_mat], [bright, _lip_mat], [light, U.glow(U.BLUE, 1.1)]]:
		(part[0] as SurfaceTool).commit(_frame_mesh)
		_frame_mesh.surface_set_material(_frame_mesh.get_surface_count() - 1, part[1])


## Shield down: the ramps are the way in. Their chevrons run until he is off his throne.
func call_ramps(on: bool) -> void:
	for d in _decks:
		d.set_instance_shader_parameter("live", 1.0 if on else 0.0)


static var _steel_mat: StandardMaterial3D


static func _steel() -> StandardMaterial3D:
	if _steel_mat == null:
		_steel_mat = StandardMaterial3D.new()
		_steel_mat.albedo_color = Color(0.36, 0.42, 0.5)
		_steel_mat.metallic = 0.7
		_steel_mat.roughness = 0.35
	return _steel_mat


func _rail(a: float) -> void:
	var pts := PackedVector3Array()
	for i in 9:
		var t := a + deg_to_rad(-30.0 + i * 7.5)
		pts.append(center + Vector3(cos(t), 0, sin(t)) * 11.5 + Vector3.UP * 0.65)
	for i in pts.size() - 1:
		# a steel tube with the live line under it: all of it glowing, it was a flat white ribbon in the picture
		var tube := U.mesh_node(U.box(Vector3(0.09, 0.07, 1.02)), _steel(), self)
		tube.top_level = true
		U.aim_beam(tube, pts[i], pts[i + 1])
		var line := U.beam(self, U.BLUE, 0.035, 1.2)
		U.aim_beam(line, pts[i] + Vector3.DOWN * 0.06, pts[i + 1] + Vector3.DOWN * 0.06)
		if i % 2 == 0:
			U.mesh_node(U.box(Vector3(0.08, 0.65, 0.08)), _steel(), self, pts[i] - Vector3.UP * 0.33)
	var rail := Rail.new(pts, "neon")
	rails.append(rail)
	if G.city and G.city.has_method("add_rail"):
		G.city.call("add_rail", rail)


## One on each of the fight's rails, the third on the terrace's curved ledge when the city has it.
func _couplings() -> void:
	for r in rails:
		couplings.append(r.sample(r.length * 0.5))
		coupling_dir.append(r.tangent(r.length * 0.5))
	var found: Dictionary = {}
	if G.city and G.city.has_method("find_rail"):
		for side: float in [1.0, -1.0]:
			found = G.city.call("find_rail", center + Vector3(14.6 * side, 0.45, 0), Vector3.ZERO, 1.6)
			if not found.is_empty():
				break
	if found.is_empty():
		couplings.append(rails[0].sample(1.0))
		coupling_dir.append(rails[0].tangent(1.0))
	else:
		var r: Rail = found.rail
		var d: float = found.dist
		couplings.append(found.point)
		coupling_dir.append(r.tangent(d))
	var core := U.sphere(0.34, 4)
	for i in couplings.size():
		var n := Node3D.new()
		add_child(n)
		n.global_position = couplings[i]
		var post := prop("coupling")
		if post:
			n.add_child(post)
			_rings.append([post.find_child("coupling_ring0", true, false), post.find_child("coupling_ring1", true, false)])
		else:
			U.mesh_node(core, U.glow(U.BLUE, 1.0), n, Vector3(0, 1.15, 0)).scale.y = 1.7
			U.mesh_node(U.box(Vector3(0.14, 1.0, 0.14)), U.glow(U.BLUE, 0.7), n, Vector3(0, 0.45, 0))
			var pair: Array = []
			for k in 2:
				var ring := U.ring(n, U.BLUE, 0.62 + k * 0.22, 0.04, 0.8)
				ring.top_level = false
				ring.scale = Vector3.ONE
				ring.position.y = 1.15
				pair.append(ring)
			_rings.append(pair)
		# a column into the rain: findable from anywhere on the terrace
		U.mesh_node(U.box(Vector3(0.22, 9.0, 0.22)), U.glow(Color(U.BLUE, 0.1), 0.8, true), n, Vector3(0, 5.6, 0))
		var lamp := OmniLight3D.new()
		lamp.light_color = U.BLUE
		lamp.light_energy = 0.8
		lamp.omni_range = 3.0
		lamp.position.y = 1.3
		n.add_child(lamp)
		# up against the lens it would be a white-out: fade it as the camera arrives
		for g: Node in n.find_children("*", "GeometryInstance3D", true, false):
			var mesh := g as GeometryInstance3D
			mesh.visibility_range_begin = 5.0
			mesh.visibility_range_begin_margin = 1.5
			mesh.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		_nodes.append(n)
		_tethers.append(U.beam(self, U.BLUE, 0.03, 0.5))
		live.append(true)


func left() -> int:
	return live.count(true)


func break_coupling(i: int) -> void:
	if not live[i]:
		return
	live[i] = false
	_nodes[i].visible = false
	_tethers[i].visible = false
	dressing.dead(i)
	scorch(couplings[i], 1.3, 0.9)
	crack(couplings[i], 1.0, 0.8)
	# sparks and a blue burst: a fireball washed the floor orange, and the red lane with it
	U.burst(couplings[i] + Vector3.UP * 1.1, "smash")
	Fx.impact(couplings[i] + Vector3.UP * 1.1, Vector3.UP, U.BLUE, 1.6)
	U.sfx_at("couple_short", couplings[i], 3.0)
	U.sfx_at("break_glass", couplings[i])
	U.sfx_at("explosion", couplings[i], -4.0, 1.4)


func drop_couplings() -> void:
	for i in live.size():
		live[i] = false
		_nodes[i].visible = false
		_tethers[i].visible = false
		dressing.dead(i, false)


## Spin the live couplings and run their power lines to Voss.
func feed(to: Vector3, delta: float) -> void:
	_spin += delta
	for i in live.size():
		if not live[i]:
			continue
		for k in 2:
			var ring := _rings[i][k] as Node3D
			if ring:
				ring.rotation = Vector3(_spin * 2.1, 0, _spin) if k == 0 else Vector3(0, _spin, _spin * 1.6)
		U.aim_beam(_tethers[i], couplings[i] + Vector3.UP * 1.15, to)


## Inlaid rings and a circle of low braziers: a throne room, without anything tall enough to hide him.
func _throne_room() -> void:
	for r: Array in [[6.0, Color("34384c")], [13.4, Color("34384c")]]: # steel, not gold: on this floor gold is a fist on its way
		var ring := U.ring(self, r[1], r[0], 0.07, 0.6)
		ring.scale = Vector3(1, 0.1, 1)
		ring.global_position = center + Vector3.UP * 0.04
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("1a1014")
	iron.metallic = 0.8
	iron.roughness = 0.4
	Plain.tidy(iron)
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.3
	bowl.bottom_radius = 0.14
	bowl.height = 0.55
	bowl.radial_segments = 8
	bowl.rings = 0
	var flame := QuadMesh.new()
	flame.size = Vector2(0.45, 0.85)
	var fire := StandardMaterial3D.new()
	fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	fire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fire.disable_fog = true
	fire.albedo_texture = soft_dot()
	fire.albedo_color = Color(1.0, 0.32, 0.06)
	Plain.tidy(fire, true)
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0
		var at := center + Vector3(cos(a), 0, sin(a)) * (LEASH + 1.8)
		var stand := prop("brazier")
		if stand:
			add_child(stand)
			stand.global_position = at
		else:
			U.mesh_node(bowl, iron, self, at + Vector3.UP * 0.28)
		var tongue := U.mesh_node(flame, fire, self, at + Vector3.UP * 0.85)
		# against the lens a flame is only a red blot
		tongue.visibility_range_begin = 5.0
		tongue.visibility_range_begin_margin = 1.5
		tongue.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


static var _dot: GradientTexture2D


## A round soft falloff, so flames are not squares.
static func soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		_dot.width = 64
		_dot.height = 64
	return _dot


## The thing he charges into: rises out of the floor at the end of the lane.
func raise_pillar(at: Vector3) -> void:
	sink_pillar()
	pillar = Node3D.new()
	add_child(pillar)
	pillar.global_position = at + Vector3.DOWN * 3.6
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("2c2c38")
	stone.metallic = 0.5
	stone.roughness = 0.35
	Plain.tidy(stone)
	var made := prop("pillar")
	if made:
		pillar.add_child(made)
	else:
		U.mesh_node(U.box(Vector3(1.1, 3.4, 1.1)), stone, pillar, Vector3(0, 1.7, 0))
		for y: float in [0.3, 3.45]:
			U.mesh_node(U.box(Vector3(1.3, 0.14, 1.3)), U.glow(U.GOLD, 0.9), pillar, Vector3(0, y, 0))
	pillar.create_tween().tween_property(pillar, "global_position", at, 0.35).set_trans(Tween.TRANS_BACK)
	U.sfx_at("heat_up", at, 0.0, 0.7)


func sink_pillar(wait: float = 0.0) -> void:
	if pillar == null or not is_instance_valid(pillar):
		return
	var t := pillar.create_tween()
	t.tween_interval(wait)
	t.tween_property(pillar, "global_position", pillar.global_position + Vector3.DOWN * 3.8, 0.45)
	t.tween_callback(pillar.queue_free)
	pillar = null


## He is open: the pillar he ran into, or one left standing, comes apart, and in half a second nothing is left
## between the lens and him. The pieces fly to the two sides of the view, never across it. No dice: the fight's own stay as they are.
func break_pillar() -> void:
	if pillar == null or not is_instance_valid(pillar):
		return
	var at := pillar.global_position
	pillar.visible = false
	pillar.queue_free()
	pillar = null
	var cam := get_viewport().get_camera_3d()
	var ahead := at - (cam.global_position if cam else center)
	ahead.y = 0.0
	var side := ahead.normalized().cross(Vector3.UP) if ahead.length() > 0.5 else Vector3.RIGHT
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("2c2c38") # the pillar's own
	stone.metallic = 0.4
	stone.roughness = 0.4
	Plain.tidy(stone)
	for i in 16:
		var way := 1.0 if i % 2 == 0 else -1.0
		var size := 0.18 + 0.07 * (i % 4)
		var gold := i % 5 == 0
		var from := at + Vector3.UP * (0.25 + 0.2 * i) + side * way * 0.2
		var vel := side * way * (3.5 + 0.55 * (i % 7)) + Vector3.UP * (1.0 + 0.5 * (i % 5)) + side.cross(Vector3.UP) * (0.6 * (i % 3 - 1))
		var chunk := U.mesh_node(U.box(Vector3(size * 0.4, size * 2.0, size * 0.4) if gold else Vector3(size, size * 1.4, size)), U.glow(U.GOLD, 0.6) if gold else stone, self, from)
		chunk.add_to_group("pillar_rubble")
		var fly := func(t: float) -> void:
			var to := from + vel * t + Vector3.DOWN * 9.0 * t * t
			to.y = maxf(to.y, center.y + 0.1)
			chunk.position = to
			chunk.rotation = Vector3(t * 9.0 * way, t * 5.0, i)
		var tween := chunk.create_tween().set_ignore_time_scale(true) # slow motion must not hold it in the picture
		tween.tween_method(fly, 0.0, 0.55, 0.55)
		tween.parallel().tween_property(chunk, "scale", Vector3.ONE * 0.05, 0.25).set_delay(0.3)
		tween.tween_callback(chunk.queue_free)
	U.burst(at + Vector3.UP * 0.4, "bail_dust")


## Bounce the skater back off the ring instead of letting the fight wander away.
func leash(delta: float) -> void:
	_hot = maxf(0.0, _hot - delta * 3.0)
	for w in _wall:
		w.transparency = 0.93 - 0.45 * _hot
	if _shade_a < SHADE:
		_shade_a = minf(SHADE, _shade_a + delta * 0.8)
		_shade.set_instance_shader_parameter("amount", _shade_a)
	if not is_instance_valid(G.player):
		return
	var p := U.player_pos()
	var cam := get_viewport().get_camera_3d()
	if cam:
		_follow.global_position = p + Vector3.UP * 2.4 + (cam.global_position - p).normalized() * 1.2
	var off := Vector3(p.x - center.x, 0, p.z - center.z)
	var r := off.length()
	var up := p.y - center.y
	# under the world, or below this floor and inside its own footprint: he is back within the second
	if (p.y < -1.0 and r < GONE) or (up < -UNDER and r < LEASH - 0.5):
		bring_back()
		return
	# the leash is for somebody up here. Whoever is below the floor has left it: he is told, and then he is fetched
	if up > -UNDER and r > LEASH and r <= LEASH + 5.0 and up < 6.0:
		if _away == 0.0 and _bounce(p, off / r):
			return
	_wander(delta, p, r > LEASH + 0.5 and r < GONE and (up < -UNDER or r > LEASH + 5.0))


## Off the edge of the ring and back again. False when something solid is in the way: nobody is moved through it.
func _bounce(p: Vector3, out: Vector3) -> bool:
	var back := center + out * LEASH
	back.y = maxf(p.y, center.y + 0.05) # never below the floor
	var space := get_world_3d().direct_space_state
	for h: float in [0.35, 1.3]:
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * h, back + Vector3.UP * h, 1)
		if not space.intersect_ray(ray).is_empty():
			return false
	var v := U.player_vel()
	var along := v.dot(out)
	if along > 0.0:
		v -= out * along * 2.0
		G.player.set("velocity", v)
		var h: Variant = G.player.get("heading")
		if h is Vector3:
			var hv: Vector3 = h
			G.player.set("heading", (hv - out * hv.dot(out) * 2.0).normalized())
		if _hot <= 0.0:
			U.sfx_at("wallride", p)
		_hot = 1.0
	G.player.global_position = back
	return true


## Gone from the fight: a word after a moment, and if he has not come up by himself he is put at the top of the steps.
func _wander(delta: float, _p: Vector3, gone: bool) -> void:
	if not gone or U.player_down_now():
		_away = 0.0
		return
	var was := _away
	_away += delta
	if was < AWAY_TOLD and _away >= AWAY_TOLD:
		G.toast.emit("BACK UP THE STEPS: VOSS IS WAITING", "bad")
	elif _away >= AWAY_FETCHED:
		bring_back()


func bring_back() -> void:
	_away = 0.0
	if not is_instance_valid(G.player) or not G.player.has_method("teleport"):
		return
	G.player.call("teleport", center + HOME, Vector3.FORWARD)
	G.toast.emit("BACK IN THE ARENA", "info")


func near_kicker(p: Vector3) -> bool:
	for k in kickers:
		if Vector2(p.x - k.x, p.z - k.z).length() < 2.6 and p.y - center.y < 2.5:
			return true
	return false


func _exit_tree() -> void:
	_let_go()
	get_tree().set_group("arena_dusk", "visible", false)
	var city: Node = G.city
	if city == null or not is_instance_valid(city) or not "rails" in city or rails.is_empty():
		return
	var list: Array = city.get("rails")
	for r in rails:
		list.erase(r)
	rails.clear()
	# the city indexes rails by position in its list: make it start over
	if "_grid" in city:
		(city.get("_grid") as Dictionary).clear()
		city.set("_indexed", 0)
