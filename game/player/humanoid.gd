class_name Humanoid
extends Node3D
## Procedurally animated skinned character. All maths happens in model space (faces -Z, +X right):
## every bone has a delta rotation from the canonical stance, springs smooth the deltas, two-bone IK
## overrides legs/arms, and the result is written to the Skeleton3D as local bone poses.

const BONES: PackedStringArray = [
	"hips", "spine", "chest", "neck", "head",
	"upper_arm.L", "forearm.L", "hand.L", "thigh.L", "shin.L", "foot.L",
	"upper_arm.R", "forearm.R", "hand.R", "thigh.R", "shin.R", "foot.R",
]
const PARENTS: PackedInt32Array = [-1, 0, 1, 2, 3, 2, 5, 6, 0, 8, 9, 2, 11, 12, 0, 14, 15]
## Spring stiffness per bone: low values lag behind and give follow-through.
const OMEGA: PackedFloat32Array = [18, 14, 12, 12, 14, 12, 11, 10, 20, 22, 22, 12, 11, 10, 20, 22, 22]
const LEG_L := 0
const LEG_R := 1
const ARM_L := 2
const ARM_R := 3
const IK_CHAINS: Array = [[8, 9, 10], [14, 15, 16], [5, 6, 7], [11, 12, 13]]
const EMISSION: Dictionary = {"hero": 1.2, "thug": 1.3, "enforcer": 2.0}
## Until a kind has its own sculpt it borrows one: [stand-in model, height scale].
const STAND_INS: Dictionary = {"brawler": ["thug", 1.0], "gunner": ["thug", 0.97], "brute": ["thug", 1.14],
	"rider": ["thug", 0.98], "ped3": ["ped", 1.04], "ped4": ["ped2", 0.93]}
# ------------- mocap layer (crowds, gangs, cops and the boss; never the hero)
const MOCAP_SCRIPT := "res://player/mocap.gd"
## Mocap clips list bones arm.L arm.R leg.L leg.R: where each lands in BONES.
const FROM_CLIP: PackedInt32Array = [0, 1, 2, 3, 4, 5, 6, 7, 11, 12, 13, 8, 9, 10, 14, 15, 16]
const IDLES: PackedStringArray = ["idle_a", "idle_b", "idle_c", "idle_d", "wait_a"]
const WALKS: PackedStringArray = ["walk_a", "walk_b", "walk_c", "walk_d", "walk_f"]
const RUNS: PackedStringArray = ["run_a", "run_b", "run_c"]
const BLEND := 0.12

signal anim_event(name: String)

## Anything with has(id) and clip(id); tests put a fake here. Null means player/mocap.gd.
static var mocap_source: Object
## clip id -> baked local-space frames, shared by every character.
static var _bank: Dictionary = {}
static var _spawned := 0

var kind := "hero"
## The glb actually loaded (a stand-in while the kind has no sculpt of its own).
var model_kind := "hero"
var skeleton: Skeleton3D
var height := 1.8
## When true the owner calls clear_target / add_pose / set_ik / solve itself.
var manual := false
## Apply only every Nth frame (distance LOD).
var update_rate := 1
## Spring speed multiplier: raise it for snappy strikes.
var quickness := 1.0
## Damping ratio of the torso and arm springs: below 1 they overshoot and settle.
var damping := 1.0
## 0 upright jog, 1 hunched brawler charge. Picked per instance; override freely.
var run_style := 0
var _glows: Array[StandardMaterial3D] = []
var _outline: ShaderMaterial
## Loose things that keep moving when the pose holds: verlet strands pinned to a bone.
var _strands: Array[Dictionary] = []
var _strand_dt := 1.0 / 60.0
## Stepping feet: world anchors used while an action with "steps" runs.
var _foot_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _foot_from := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _foot_t := PackedFloat32Array([-1.0, -1.0])
var _foot_wait := PackedFloat32Array([-1.0, -1.0])
var _feet_live := false
var _gp_last := Vector3.INF
var _world_vel := Vector3.ZERO
static var _rim_shader: Shader
var ragdolling := false
var downed := false

var _seed := 0
var _pace := 1.0 ## personal playback rate
var _base: Array[Dictionary] = [] ## [idle, walk, run] baked clips, empty = procedural
var _base_done := false
var _m: Array[Quaternion] = []
var _sa: Array[Quaternion] = []
var _sb: Array[Quaternion] = []
var _speed_s := 0.0
var _loco_age := 0.0
var _cycles := 0
var _stride := 1.6
var _w_move := 0.0
var _w_run := 0.0
var _clip: Dictionary = {} ## baked clip of the running action, empty = procedural keys
var _data: Dictionary = {} ## procedural entry of the running action
var _spec: Dictionary = {} ## Poses.CLIPS entry of the running action
var _clip_t := 0.0
var _rate := 1.0
var _combo := 0
var _fell := "back"
var _fresh := true
var _blend_next := false
var _blend_t := 1.0
var _off: Array[Quaternion] = []
var _off_hips := Vector3.ZERO
var _xf := Transform3D()
var _last_at := Vector3.INF
var _last_yaw := 0.0
var _drift := Vector3.ZERO ## smoothed world velocity
var _turn := 0.0
var _accel := 0.0
var _heading := 0.0 ## legs turned toward the way the body really moves
var _backward := false
var _ground := 0.0
var _lock_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _lock_w := PackedFloat32Array([0.0, 0.0])
var _locked: Array[bool] = [false, false]
var _swings: Array[Dictionary] = []
var _visible_now := true

var _mesh: MeshInstance3D
var _idx := PackedInt32Array()
var _rest_p := PackedVector3Array()
var _rest_q: Array[Quaternion] = []
var _canon: Array[Quaternion] = []
var _cur: Array[Quaternion] = []
var _tgt: Array[Quaternion] = []
var _delta: Array[Quaternion] = [] ## solved model-space delta of each bone (from rest)
var _pos := PackedVector3Array() ## solved model-space joint positions
var _vel := PackedVector3Array()
var _hips_off := Vector3.ZERO
var _hips_vel := Vector3.ZERO
var _hips_tgt := Vector3.ZERO

var _ik_target := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var _ik_pole := PackedVector3Array([Vector3.FORWARD, Vector3.FORWARD, Vector3.BACK, Vector3.BACK])
var _ik_weight := PackedFloat32Array([0, 0, 0, 0])
var _ik_end: Array[Quaternion] = [Quaternion(), Quaternion(), Quaternion(), Quaternion()]
var _ik_has_end: Array[bool] = [false, false, false, false]

var _speed := 0.0
var _phase := 0.0
var _clock := 0.0
var _pose_name := ""
var _pose_blend := 0.0
var _action := ""
var _action_t := 0.0
var _look := Vector3.ZERO
var _look_weight := 0.0
var _look_on := false
var _frame := 0
var _accum := 0.0
var _rag_vel := Vector3.ZERO
var _rag_spin := 0.0
var _rag_angle := 0.0
var _rag_floor := 0.0


## `person` picks the idle, walk and run clips and the phase; consecutive spawns never match.
static func create(kind_name: String, person: int = -1) -> Humanoid:
	var h := Humanoid.new()
	h.name = "Humanoid_" + kind_name
	h.kind = kind_name
	if person < 0:
		person = _spawned
		_spawned += 1
	h._seed = person
	h._pace = 0.92 + 0.16 * fposmod(person * 0.618, 1.0)
	h._phase = fposmod(person * 0.381, 1.0)
	h._build()
	h.run_style = h.get_instance_id() % 2
	# crowds never breathe in step
	h._clock = fposmod(h.get_instance_id() * 0.618, 20.0)
	return h


func _build() -> void:
	model_kind = kind
	var grow := 1.0
	if STAND_INS.has(kind) and not ResourceLoader.exists("res://assets/models/%s.glb" % kind):
		model_kind = STAND_INS[kind][0]
		grow = STAND_INS[kind][1]
	var path := "res://assets/models/%s.glb" % model_kind
	var scene: PackedScene = load(path) if ResourceLoader.exists(path) else null
	if scene == null and grow == 1.0 and STAND_INS.has(kind):
		# the sculpt is on disk but not imported yet
		model_kind = STAND_INS[kind][0]
		grow = STAND_INS[kind][1]
		scene = load("res://assets/models/%s.glb" % model_kind)
	if scene == null:
		push_warning("Humanoid: missing model " + path)
		return
	var model: Node3D = scene.instantiate()
	add_child(model)
	# on the model, not on this node: owners set our scale for their own reasons
	model.scale *= grow
	var found := model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty():
		push_warning("Humanoid: no skeleton in " + path)
		return
	skeleton = found[0]
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	if not meshes.is_empty():
		_mesh = meshes[0]
		_setup_material()
	var count := BONES.size()
	_idx.resize(count)
	_rest_p.resize(count)
	_pos.resize(count)
	_vel.resize(count)
	for i in count:
		_idx[i] = skeleton.find_bone(BONES[i])
		assert(_idx[i] >= 0, "Humanoid: bone missing " + BONES[i])
		var rest := skeleton.get_bone_global_rest(_idx[i])
		_rest_p[i] = rest.origin
		_pos[i] = rest.origin
		_rest_q.append(rest.basis.get_rotation_quaternion())
		_cur.append(Quaternion())
		_tgt.append(Quaternion())
		_delta.append(Quaternion())
		_canon.append(Quaternion())
		_m.append(Quaternion())
		_off.append(Quaternion())
	_sa.resize(count)
	_sb.resize(count)
	_find_swings()
	height = _rest_p[4].y / 0.897
	_add_accessories()
	for sx: float in [-1.0, 1.0]:
		var base := 5 if sx < 0.0 else 11
		var upper := (_rest_p[base + 1] - _rest_p[base]).normalized()
		var fore := (_rest_p[base + 2] - _rest_p[base + 1]).normalized()
		_canon[base] = Quaternion(Vector3(sx * 0.13, -1.0, 0.0).normalized(), upper).inverse()
		_canon[base + 1] = Quaternion(Vector3(sx * 0.05, -1.0, -0.07).normalized(), fore).inverse()
		_canon[base + 2] = _canon[base + 1]


func _setup_material() -> void:
	_glows.clear()
	for surface in _mesh.mesh.get_surface_count():
		var source := _mesh.mesh.surface_get_material(surface) as StandardMaterial3D
		if source == null:
			continue
		var m := source
		var title := source.resource_name
		var is_head := title.begins_with("hero_head")
		var mask_path := "res://assets/models/chars/%s_skin.png" % ("hero_head" if is_head else model_kind)
		if (kind == "hero" or kind == "boss") and not title.begins_with("collar"):
			m = source.duplicate() as StandardMaterial3D
			_mesh.set_surface_override_material(surface, m)
			# the wet look lives in the roughness maps: a clear coat ignores the normal map and turns
			# cloth into vinyl and skin into plastic
			if is_head:
				m.metallic_specular = 0.35
			if ResourceLoader.exists(mask_path):
				m.subsurf_scatter_enabled = true
				m.subsurf_scatter_skin_mode = true
				m.subsurf_scatter_strength = 0.35
				m.subsurf_scatter_texture = load(mask_path)
		if title == "collar_glow" or (m.emission_enabled and (model_kind == "hero" or model_kind == "thug")):
			# these emission maps are grey masks, tinted here
			if m == source:
				m = source.duplicate() as StandardMaterial3D
				_mesh.set_surface_override_material(surface, m)
			m.emission_enabled = true
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY if m.emission_texture else BaseMaterial3D.EMISSION_OP_ADD
			m.emission = Color("ff2e88") if model_kind == "thug" else Color("19b5ff")
			_glows.append(m)
		# the crowd shares materials; only the energy differs per kind, so set it on the resource
		if m.emission_enabled:
			m.emission_energy_multiplier = EMISSION.get(model_kind, 1.5)


## Colour of the glowing piping (hero and thugs).
func set_glow(color: Color) -> void:
	for m in _glows:
		m.emission = color


## Gang roles read at a distance: trim colour, a rim outline in the same colour, and bulk for brutes.
func set_archetype(archetype: String, color: Color = Color.BLACK) -> void:
	var colors := {"brawler": Color("ff2e88"), "pistol": Color("ff5a1f"), "rider": Color("8f4dff"), "brute": Color("ffc2e2")}
	if color == Color.BLACK:
		color = colors.get(archetype, Color("ff2e88"))
	set_glow(color)
	if _mesh:
		if _outline == null:
			_outline = ShaderMaterial.new()
			_outline.shader = _outline_shader()
		var outline := _outline.duplicate() as ShaderMaterial
		outline.set_shader_parameter("tint", color)
		_mesh.material_overlay = outline
	scale = Vector3.ONE * (1.16 if archetype == "brute" else 1.0)


static func _outline_shader() -> Shader:
	if _rim_shader == null:
		_rim_shader = Shader.new()
		_rim_shader.code = """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled;
uniform vec4 tint : source_color;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = tint.rgb * rim * 1.1;
}
"""
	return _rim_shader


# ---------------------------------------------------------------- public API

func set_pose(pose_name: String, blend: float) -> void:
	_pose_name = pose_name
	_pose_blend = clampf(blend, 0.0, 1.0)


func locomotion(speed: float, delta: float) -> void:
	_speed = absf(speed)
	_loco_age = 0.0
	if _speed > 0.05 and _base.is_empty():
		_phase = fposmod(_phase + delta * _speed / _cycle_length(), 1.0)


## Unknown names are ignored, so callers may ask for actions this build does not have.
func play_action(action: String) -> void:
	if not (Poses.ACTIONS.has(action) or Poses.CLIPS.has(action)):
		return
	if action == "getup":
		if ragdolling:
			return
		downed = false
	elif (downed or ragdolling) and action != "fall":
		return
	var spec: Dictionary = Poses.CLIPS.get(action, {})
	var data: Dictionary = Poses.ACTIONS.get(spec.get("proc", action), {})
	if _action == action and (spec.get("loop", data.get("loop", false)) or action == "block"):
		return
	_begin(action, spec, data)


func _begin(action: String, spec: Dictionary, data: Dictionary) -> void:
	_combo += 1
	_action = action
	_action_t = 0.0
	_spec = spec
	_data = data
	_clip = _action_clip(action, spec)
	_blend_next = true
	_clip_t = 0.0
	if not _clip.is_empty():
		var events: Dictionary = _clip.events
		if action == "fall" or action == "tumble":
			_clip_t = _clip.onset
		if spec.has("lead") and events.has("hit"):
			# line the clip's contact frame up with the moment gameplay lands the blow
			_clip_t = maxf(0.0, float(events.hit) - float(spec.lead))
		if spec.get("loop", data.get("loop", false)):
			_rate = _pace
			_clip_t = fposmod(_seed * 0.77, float(_clip.length))
		else:
			_rate = clampf((float(_clip.length) - _clip_t) / _duration(), 1.0, 3.0)
	if data.has("steps") and _clip.is_empty():
		# every startle takes at least one step with each foot
		_speed = 0.0
		_feet_live = false
		_foot_wait[0] = 0.0
		_foot_wait[1] = 0.0 if data.has("hop") else 0.16
	if action == "fall":
		downed = true


func _duration() -> float:
	# retimed only when a clip plays; procedural keys keep their authored length
	if _clip.is_empty() and _data.has("dur"):
		return float(_data.dur)
	return float(_spec.get("dur", _data.get("dur", 1.0)))


func current_action() -> String:
	return _action


## Stand back up after a fall / ragdoll (pooled NPCs).
func revive() -> void:
	downed = false
	ragdolling = false
	_action = ""
	_clip = {}
	_rag_angle = 0.0
	_fresh = true
	_speed_s = 0.0
	_ground = 0.0
	_lock_w[0] = 0.0
	_lock_w[1] = 0.0
	transform = Transform3D(Basis(Vector3.UP, rotation.y).scaled_local(scale), position)


func ragdoll_launch(vel: Vector3) -> void:
	if not is_inside_tree():
		return
	ragdolling = true
	downed = true
	_action = ""
	_rag_vel = vel + Vector3.UP * maxf(0.0, 3.0 - vel.y)
	_rag_spin = 5.0 + minf(vel.length() * 0.5, 6.0)
	_rag_angle = 0.0
	_rag_floor = global_position.y
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3.UP
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 30.0, 1))
	if not hit.is_empty():
		_rag_floor = (hit.position as Vector3).y
	# which way he goes over, seen from where he faces
	var local := global_basis.inverse() * vel
	_fell = ("front" if local.z < 0.0 else "back") if absf(local.z) >= absf(local.x) else "side"
	_begin("fall", Poses.CLIPS.fall, Poses.ACTIONS.fall)
	if _clip.is_empty():
		_action = ""
	else:
		# stretch the fall so the body meets the floor in the clip when it does in the world
		var air := (_rag_vel.y + sqrt(_rag_vel.y * _rag_vel.y + 32.0 * maxf(0.0, from.y - 1.0 - _rag_floor))) / 16.0
		_rate = clampf((float(_clip.ground) - _clip_t) / maxf(air, 0.1), 0.6, 2.2)


func set_look(target: Vector3) -> void:
	_look = target
	_look_on = true


func clear_look() -> void:
	_look_on = false


## Model-space position of a bone's joint as of the last solve.
func bone_position(bone: String) -> Vector3:
	return _pos[BONES.find(bone)]


func rest_position(i: int) -> Vector3:
	return _rest_p[i]


## Height of the ankle joint above the sole.
func ankle_height() -> float:
	return _rest_p[10].y


func leg_length() -> float:
	return _rest_p[8].distance_to(_rest_p[9]) + _rest_p[9].distance_to(_rest_p[10])


# ---------------------------------------------------------------- pose composition

func clear_target() -> void:
	for i in _tgt.size():
		_tgt[i] = Quaternion()
	_hips_tgt = Vector3.ZERO
	for i in 4:
		_ik_weight[i] = 0.0
		_ik_has_end[i] = false


static func pose_quat(i: int, deg: Vector3) -> Quaternion:
	if i >= 5:
		var side := -1.0 if i < 11 else 1.0
		# (flex, yaw outward, lift outward) -> body-space Euler
		deg = Vector3(deg.x, -deg.y * side, deg.z * side)
	return Quaternion.from_euler(deg * (PI / 180.0))


## Blend the target toward a pose dictionary (bones not listed are left alone).
func add_pose(pose: Dictionary, weight: float) -> void:
	if weight <= 0.001:
		return
	for key: String in pose:
		if key == "_hips":
			_hips_tgt = _hips_tgt.lerp(pose[key] * (height / 1.8), weight)
			continue
		var i := BONES.find(key)
		_tgt[i] = _tgt[i].slerp(pose_quat(i, pose[key]), minf(weight, 1.0))


## Add a rotation on top of the current target.
func add_rotation(i: int, deg: Vector3) -> void:
	_tgt[i] = pose_quat(i, deg) * _tgt[i]


func add_hips(offset: Vector3) -> void:
	_hips_tgt += offset


## Angular impulse for follow-through (rad/s, model space).
func kick(i: int, impulse: Vector3) -> void:
	_vel[i] += impulse


func set_ik(limb: int, target: Vector3, pole: Vector3, weight: float) -> void:
	_ik_target[limb] = target
	_ik_pole[limb] = pole
	_ik_weight[limb] = weight


## Model-space delta rotation for the foot or hand at the end of an IK limb.
func set_ik_end(limb: int, rot: Quaternion) -> void:
	_ik_end[limb] = rot
	_ik_has_end[limb] = true


## Snap the springs to the current target (teleports, spawns, tests).
func snap() -> void:
	for i in _tgt.size():
		_cur[i] = _tgt[i]
		_vel[i] = Vector3.ZERO
	_hips_off = _hips_tgt
	_hips_vel = Vector3.ZERO


# ---------------------------------------------------------------- solve

func solve(delta: float) -> void:
	if skeleton == null:
		return
	var dt := minf(delta, 0.1)
	_strand_dt = dt
	for i in _cur.size():
		_spring(i, dt)
	var w := 18.0
	var decay := exp(-w * dt)
	var x := _hips_off - _hips_tgt
	var t := (_hips_vel + x * w) * dt
	_hips_vel = (_hips_vel - t * w) * decay
	_hips_off = _hips_tgt + (x + t) * decay
	_fk()
	if kind != "hero":
		_guard_arms()
	for limb in 4:
		if _ik_weight[limb] > 0.001:
			_solve_ik(limb)
	_write()


## The mocap path: the clips already move like people, so no springs. Changes of clip are
## hidden by inertialisation: keep the difference at the switch and fade it out.
func _solve_direct(delta: float, plant: bool) -> void:
	var dt := minf(delta, 0.1)
	_strand_dt = dt
	if _blend_next and not _fresh:
		for i in 17:
			var diff := _cur[i] * _tgt[i].inverse()
			_off[i] = -diff if diff.w < 0.0 else diff
		_off_hips = _hips_off - _hips_tgt
		_blend_t = 0.0
	_blend_next = false
	_fresh = false
	_blend_t += dt
	if _blend_t < BLEND:
		var k := 1.0 - smoothstep(0.0, BLEND, _blend_t)
		for i in 17:
			_cur[i] = Quaternion.IDENTITY.slerp(_off[i], k) * _tgt[i]
		_hips_off = _hips_tgt + _off_hips * k
	else:
		for i in 17:
			_cur[i] = _tgt[i]
		_hips_off = _hips_tgt
	_hips_vel = Vector3.ZERO
	_fk()
	if _action != "" and _clip.is_empty() and kind != "hero":
		_guard_arms()
	if plant:
		_plant_feet(dt)
	else:
		_lock_w[0] = 0.0
		_lock_w[1] = 0.0
		_ground = 0.0
		_locked[0] = false
		_locked[1] = false
		if not ragdolling:
			_above_floor(downed)
	for limb in 4:
		if _ik_weight[limb] > 0.001:
			_solve_ik(limb)
	_write()


func _fk() -> void:
	_m[0] = _cur[0]
	_delta[0] = _cur[0]
	_pos[0] = _rest_p[0] + _hips_off
	for i in range(1, 17):
		var p := PARENTS[i]
		_m[i] = _m[p] * _cur[i]
		_delta[i] = _m[i] * _canon[i]
		_pos[i] = _pos[p] + _delta[p] * (_rest_p[i] - _rest_p[p])


func _spring(i: int, dt: float) -> void:
	var w := OMEGA[i] * quickness
	var err := _cur[i] * _tgt[i].inverse()
	if err.w < 0.0:
		err = -err
	var v := Vector3(err.x, err.y, err.z)
	var sine := v.length()
	var x := v * (2.0 * atan2(sine, err.w) / sine) if sine > 0.00001 else Vector3.ZERO
	# legs (and the hips) stay critically damped so the feet never chatter
	var z := 1.0 if i == 0 or i == 8 or i == 9 or i == 10 or i >= 14 else damping
	var steps := 1 + int(w * dt * 3.0)
	var h := dt / steps
	for n in steps:
		_vel[i] = (_vel[i] - x * (w * w * h)) / (1.0 + 2.0 * z * w * h + w * w * h * h)
		x += _vel[i] * h
	var angle := x.length()
	_cur[i] = (Quaternion(x / angle, angle) * _tgt[i]).normalized() if angle > 0.00001 else _tgt[i]


## Nobody stands like a scarecrow: an upper arm never goes more than 45 degrees out from the side,
## and both are never out past 35 at once. Celebrations, tumbles and knockdowns are free.
func _guard_arms() -> void:
	if ragdolling or downed or _action in ["cheer", "tumble", "fall", "dive"]:
		return
	var striking := _action in ["punch", "swing_a", "swing_b", "block"]
	var out := [0.0, 0.0]
	for n in 2:
		var a := 5 if n == 0 else 11
		var side := _delta[2] * Vector3(-1.0 if n == 0 else 1.0, 0, 0)
		out[n] = asin(clampf((_pos[a + 1] - _pos[a]).normalized().dot(side), -1.0, 1.0))
	var limit := [PI if striking else deg_to_rad(44.0), PI if striking else deg_to_rad(44.0)]
	var wide := deg_to_rad(34.0)
	if out[0] > wide and out[1] > wide:
		limit[0 if out[0] < out[1] else 1] = deg_to_rad(20.0)
	for n in 2:
		if out[n] <= limit[n]:
			continue
		var a := 5 if n == 0 else 11
		var side := _delta[2] * Vector3(-1.0 if n == 0 else 1.0, 0, 0)
		var dir := (_pos[a + 1] - _pos[a]).normalized()
		var flat := dir - side * dir.dot(side)
		if flat.length_squared() < 0.0001:
			flat = _delta[2] * Vector3.DOWN
		var want := side * sin(limit[n]) + flat.normalized() * cos(limit[n])
		var turn := Quaternion(dir, want.normalized())
		for k in 3:
			_delta[a + k] = turn * _delta[a + k]
		_pos[a + 1] = _pos[a] + _delta[a] * (_rest_p[a + 1] - _rest_p[a])
		_pos[a + 2] = _pos[a + 1] + _delta[a + 1] * (_rest_p[a + 2] - _rest_p[a + 1])


## Feet stay put on the ground until the body leaves them behind, then pick up and land: no gliding.
func _step_feet(delta: float, hop: bool) -> void:
	if not is_inside_tree():
		return
	var xf := get_global_transform_interpolated() if is_physics_interpolated_and_enabled() else global_transform
	if _gp_last.is_finite() and delta > 0.0:
		_world_vel = _world_vel.lerp((xf.origin - _gp_last) / delta, minf(1.0, delta * 20.0))
	_gp_last = xf.origin
	if not _feet_live:
		_feet_live = true
		_world_vel = Vector3.ZERO
		for i in 2:
			_foot_at[i] = xf * _rest_p[10 if i == 0 else 16]
			_foot_t[i] = -1.0
	var lead := Vector3(_world_vel.x, 0.0, _world_vel.z).limit_length(5.0) * 0.11
	var inv := xf.affine_inverse()
	for i in 2:
		var ankle := 10 if i == 0 else 16
		var home := xf * _rest_p[ankle]
		if _foot_t[i] < 0.0:
			var due := false
			if _foot_wait[i] >= 0.0:
				_foot_wait[i] -= delta
				due = _foot_wait[i] < 0.0
			var left := Vector2(_foot_at[i].x - home.x, _foot_at[i].z - home.z).length()
			if due or left > 0.55 or (left > 0.26 and (hop or _foot_t[1 - i] < 0.0)):
				_foot_wait[i] = -1.0
				_foot_from[i] = _foot_at[i]
				_foot_t[i] = 0.0
		var at := _foot_at[i]
		if _foot_t[i] >= 0.0:
			_foot_t[i] += delta / (0.2 if hop else 0.14)
			var k := clampf(_foot_t[i], 0.0, 1.0)
			# a sideways shuffle also splays a touch, so two feet never land on one spot
			var goal := home + lead + xf.basis.x * (-0.05 if i == 0 else 0.05)
			at = _foot_from[i].lerp(goal, smoothstep(0.0, 1.0, k)) + Vector3.UP * sin(k * PI) * (0.2 if hop else 0.13)
			if _foot_t[i] >= 1.0:
				_foot_at[i] = goal
				_foot_t[i] = -1.0
		else:
			at = _foot_at[i]
		var limb := LEG_L if i == 0 else LEG_R
		set_ik(limb, inv * at, Vector3(_rest_p[ankle].x * 0.8, 0.0, -1.0), 1.0)
		set_ik_end(limb, Quaternion())


static func _frame_of(dir: Vector3, pole: Vector3) -> Basis:
	var z := pole - dir * pole.dot(dir)
	if z.length_squared() < 0.000001:
		z = dir.cross(Vector3.RIGHT)
	z = z.normalized()
	return Basis(dir.cross(z), dir, z)


func _solve_ik(limb: int) -> void:
	var chain: Array = IK_CHAINS[limb]
	var a: int = chain[0]
	var b: int = chain[1]
	var c: int = chain[2]
	var w := minf(_ik_weight[limb], 1.0)
	var rest_upper := _rest_p[b] - _rest_p[a]
	var rest_lower := _rest_p[c] - _rest_p[b]
	var l1 := rest_upper.length()
	var l2 := rest_lower.length()
	var root := _pos[a]
	var to := _ik_target[limb] - root
	var dist := clampf(to.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.998)
	var n := to.normalized()
	var pole := _ik_pole[limb]
	var side := pole - n * pole.dot(n)
	side = side.normalized() if side.length_squared() > 0.000001 else n.cross(Vector3.RIGHT).normalized()
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var upper := n * cos_a + side * sqrt(1.0 - cos_a * cos_a)
	var mid := root + upper * l1
	var lower := (root + n * dist - mid).normalized()
	# knees bend toward the front, elbows toward the back
	var rest_pole := Vector3.FORWARD if limb < 2 else Vector3.BACK
	var d_upper := (_frame_of(upper, side) * _frame_of(rest_upper / l1, rest_pole).inverse()).get_rotation_quaternion()
	var d_lower := (_frame_of(lower, side) * _frame_of(rest_lower / l2, rest_pole).inverse()).get_rotation_quaternion()
	var parent := PARENTS[a]
	var end_local := _delta[b].inverse() * _delta[c]
	_delta[a] = _delta[a].slerp(d_upper, w)
	_delta[b] = _delta[b].slerp(d_lower, w)
	_pos[b] = _pos[parent] + _delta[parent] * (_rest_p[a] - _rest_p[parent]) + _delta[a] * rest_upper
	_pos[c] = _pos[b] + _delta[b] * rest_lower
	var end := _delta[b] * end_local
	if _ik_has_end[limb]:
		end = end.slerp(_ik_end[limb], w)
	_delta[c] = end


func _write() -> void:
	for i in BONES.size():
		var p := PARENTS[i]
		var local: Quaternion
		if p < 0:
			local = _delta[i] * _rest_q[i]
			skeleton.set_bone_pose_position(_idx[i], _pos[i])
		else:
			local = _rest_q[p].inverse() * _delta[p].inverse() * _delta[i] * _rest_q[i]
		skeleton.set_bone_pose_rotation(_idx[i], local.normalized())
	if not _strands.is_empty():
		_swing_strands(_strand_dt)
	if not _swings.is_empty() and update_rate <= 1:
		_swing_bones(_strand_dt)


# ---------------------------------------------------------------- loose parts

func _add_accessories() -> void:
	var k := height / 1.8
	if kind == "hero":
		var strap := _flat(Color(0.015, 0.016, 0.02), 0.5, 0.0)
		var tip := _flat(Color("19b5ff"), 0.4, 0.0, Color("19b5ff"))
		var steel := _flat(Color(0.7, 0.74, 0.8), 0.25, 1.0)
		tip.emission_energy_multiplier = 0.8
		# two webbing tails off the back hem and a wallet chain on the hip
		_strand(0, Vector3(-0.085, 1.0, 0.13) * k, 4, 0.085 * k, 0.034, 0.007, strap, tip)
		_strand(0, Vector3(0.095, 1.0, 0.13) * k, 3, 0.085 * k, 0.034, 0.007, strap, tip)
		_strand(0, Vector3(0.17, 0.99, 0.02) * k, 6, 0.05 * k, 0.016, 0.016, steel, steel)
	elif kind == "boss":
		var coat := _flat(Color(0.17, 0.006, 0.028), 0.55, 0.0)
		coat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var trim := _flat(Color(0.95, 0.66, 0.2), 0.26, 1.0, Color(0.3, 0.17, 0.02))
		# split tails below the hem of the coat
		for side: float in [-1.0, 1.0]:
			_strand(0, Vector3(0.075 * side, 0.92, 0.17) * k, 4, 0.11 * k, 0.11, 0.008, coat, trim)
		_gauntlet(trim)
		_revolver(trim)


static func _flat(color: Color, roughness: float, metallic: float, glow: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if glow != Color.BLACK:
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = 1.4
	return m


## `at` is a model-space point in the rest pose; the last segment gets the trim material.
func _strand(bone: int, at: Vector3, segments: int, length: float, width: float, thick: float, mat: Material, trim: Material) -> void:
	var rest := skeleton.get_bone_global_rest(_idx[bone])
	var parts: Array[MeshInstance3D] = []
	for i in segments:
		var box := BoxMesh.new()
		# strands taper a little and end in a narrow band of trim
		box.size = Vector3(width * (1.0 - 0.09 * i), length * 1.1, thick)
		box.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.top_level = true
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(mi)
		parts.append(mi)
		if i == segments - 1:
			var band := BoxMesh.new()
			band.size = Vector3(width * (1.02 - 0.09 * i), 0.022, thick * 1.5)
			band.material = trim
			var edge := MeshInstance3D.new()
			edge.mesh = band
			edge.position.y = length * 0.55
			mi.add_child(edge)
	_strands.append({"bone": _idx[bone], "offset": rest.affine_inverse() * at, "back": rest.basis.inverse() * Vector3.BACK,
		"side": rest.basis.inverse() * Vector3.RIGHT, "length": length, "parts": parts,
		"now": PackedVector3Array(), "was": PackedVector3Array()})


func _gauntlet(gold: Material) -> void:
	var hold := BoneAttachment3D.new()
	hold.bone_name = "forearm.R"
	skeleton.add_child(hold)
	var length := _rest_p[13].distance_to(_rest_p[12])
	# bone space runs along +Y from elbow to wrist
	for part: Array in [[0.052, 0.066, length * 0.62, length * 0.66], [0.072, 0.072, 0.035, length * 0.34], [0.064, 0.05, 0.13, length * 1.12]]:
		var tube := CylinderMesh.new()
		tube.bottom_radius = part[0]
		tube.top_radius = part[1]
		tube.height = part[2]
		tube.radial_segments = 16
		tube.material = gold
		var mi := MeshInstance3D.new()
		mi.mesh = tube
		mi.position.y = part[3]
		hold.add_child(mi)


## The gold revolver, laid along the forearm so it points wherever the arm does.
func _revolver(gold: Material) -> void:
	var hold := BoneAttachment3D.new()
	hold.bone_name = "hand.R"
	skeleton.add_child(hold)
	var rest := skeleton.get_bone_global_rest(_idx[13])
	var along := (_rest_p[13] - _rest_p[12]).normalized()
	var up := (Vector3.FORWARD - along * along.dot(Vector3.FORWARD)).normalized()
	var gun := Node3D.new()
	# +Y runs down the barrel, +Z is the top of the gun
	gun.transform = Transform3D(rest.basis.inverse() * Basis(along.cross(up), along, up), Vector3.ZERO)
	hold.add_child(gun)
	var dark := _flat(Color(0.05, 0.045, 0.06), 0.4, 0.3)
	for part: Array in [[0.022, 0.24, Vector3(0, 0.22, 0.045), gold], [0.042, 0.075, Vector3(0, 0.085, 0.035), gold]]:
		var tube := CylinderMesh.new()
		tube.top_radius = part[0]
		tube.bottom_radius = part[0]
		tube.height = part[1]
		tube.radial_segments = 10
		tube.material = part[3]
		var mi := MeshInstance3D.new()
		mi.mesh = tube
		mi.position = part[2]
		gun.add_child(mi)
	var grip := BoxMesh.new()
	grip.size = Vector3(0.035, 0.055, 0.12)
	grip.material = dark
	var handle := MeshInstance3D.new()
	handle.mesh = grip
	handle.position = Vector3(0, 0.05, -0.035)
	gun.add_child(handle)


func _swing_strands(dt: float) -> void:
	if not is_inside_tree() or not skeleton.is_inside_tree():
		return
	var world := skeleton.global_transform
	var step := clampf(dt, 0.001, 0.033)
	for strand in _strands:
		var pose := world * skeleton.get_bone_global_pose(strand.bone)
		var pin: Vector3 = pose * (strand.offset as Vector3)
		var back := (pose.basis * (strand.back as Vector3)).normalized()
		var side := (pose.basis * (strand.side as Vector3)).normalized()
		var parts: Array = strand.parts
		var now: PackedVector3Array = strand.now
		var was: PackedVector3Array = strand.was
		var length: float = strand.length * scale.x
		if now.size() != parts.size() + 1 or now[0].distance_squared_to(pin) > 4.0:
			now.clear()
			for i in parts.size() + 1:
				now.append(pin + Vector3.DOWN * length * i)
			was = now.duplicate()
		now[0] = pin
		var flutter := sin(Time.get_ticks_msec() * 0.011 + parts.size())
		for i in range(1, now.size()):
			var drift := (now[i] - was[i]) * 0.93
			was[i] = now[i]
			now[i] += drift + (Vector3.DOWN * 9.8 + back * (1.6 + flutter)) * step * step
		for n in 2:
			for i in range(1, now.size()):
				var link := now[i] - now[i - 1]
				now[i] = now[i - 1] + link.normalized() * length
				# never swing forward through the body
				var depth := (now[i] - pin).dot(back)
				if depth < -0.01:
					now[i] -= back * (depth + 0.01)
		for i in parts.size():
			var down := now[i] - now[i + 1]
			if down.length_squared() < 0.000001:
				continue
			down = down.normalized()
			var across := side - down * side.dot(down)
			across = across.normalized() if across.length_squared() > 0.000001 else down.cross(back).normalized()
			var mi: MeshInstance3D = parts[i]
			mi.global_transform = Transform3D(Basis(across, down, across.cross(down)), (now[i] + now[i + 1]) * 0.5)
		strand.now = now
		strand.was = was


# ---------------------------------------------------------------- autonomous animation

func _process(delta: float) -> void:
	if manual or skeleton == null:
		return
	_frame += 1
	_accum += delta
	var rate := update_rate
	_visible_now = true
	var cam := get_viewport().get_camera_3d() if kind != "hero" else null
	if cam:
		var seen := cam.global_transform.affine_inverse() * (global_position + Vector3.UP)
		var depth := -seen.z
		# outside a generous view cone: keep time, skip the body
		_visible_now = ragdolling or (depth > -2.0 and absf(seen.x) < maxf(depth, 0.0) * 1.7 + 2.5 and absf(seen.y) < maxf(depth, 0.0) * 1.2 + 3.0)
		var far := seen.length_squared()
		if far > 45.0 * 45.0:
			rate = maxi(rate, 4)
		elif far > 25.0 * 25.0:
			rate = maxi(rate, 2)
		if not _visible_now:
			rate = 8
	if rate > 1 and (_frame + _seed) % rate != 0:
		return
	advance(_accum, _visible_now)
	_accum = 0.0


## One animation step. _process calls this; tests and tools may too. `posed` false only keeps
## time (actions still end and report their events) for bodies nobody can see.
func advance(delta: float, posed: bool = true) -> void:
	if skeleton == null:
		return
	_clock += delta
	_loco_age += delta
	if _loco_age > 0.25:
		# the owner stopped walking us: do not march on the spot
		_speed = 0.0
	var captured := not manual and kind != "hero"
	if captured and not _base_done:
		_load_base()
	_speed_s = move_toward(_speed_s, _speed, delta * 9.0)
	if ragdolling:
		_fly(delta)
	if _action != "":
		_tick_action(delta)
	var based := captured and not _base.is_empty()
	if not posed:
		_blend_next = false
		_fresh = true
		return
	if captured:
		_measure(delta)
	clear_target()
	if based:
		_base_pose(delta)
	else:
		add_pose(Poses.IDLE, 1.0)
		var sway := sin(_clock * 0.37) * 6.0 + sin(_clock * 0.91) * 3.0
		add_rotation(4, Vector3(0, sway, 0))
		add_rotation(5, Vector3(sin(_clock * 1.3) * 2.5, 0, sin(_clock * 1.9) * 1.5))
		add_rotation(11, Vector3(sin(_clock * 1.1 + 2.0) * 2.5, 0, sin(_clock * 1.9) * 1.5))
	# breathing rides on top of everything
	var breath := sin(_clock * 1.9 * _pace)
	add_rotation(2, Vector3(breath * 1.4, 0, 0))
	add_rotation(4, Vector3(-breath * 0.8, 0, 0))
	var plant := based
	if ragdolling and _clip.is_empty():
		_ragdoll_pose()
		plant = false
	else:
		if not based and not ragdolling:
			_stand_and_walk()
		var shown := "ride_npc" if _pose_name == "ride" and kind != "hero" else _pose_name
		if shown != "" and Poses.LIBRARY.has(shown):
			add_pose(Poses.LIBRARY[shown], _pose_blend)
		if _action != "":
			if _clip.is_empty():
				_apply_keys()
				plant = plant and _data.plant and not _data.has("steps")
			else:
				_apply_clip()
				plant = plant and not downed and bool(_spec.get("plant", true))
		elif downed:
			add_pose(Poses.ACTIONS.fall.keys.back()[1], 1.0)
			_ik_weight[LEG_L] = 0.0
			_ik_weight[LEG_R] = 0.0
		plant = plant and not downed
		_apply_look(delta)
		if _action != "" and _clip.is_empty() and _data.has("steps"):
			_step_feet(delta, _data.has("hop"))
		else:
			_feet_live = false
	if based or not _clip.is_empty():
		_solve_direct(delta, plant)
	else:
		quickness = float(_data.get("quick", 1.0)) if _action != "" else 1.0
		_fresh = false
		solve(delta)


## Action clocks: looping, holding, chaining and ending, plus the clip's events.
func _tick_action(delta: float) -> void:
	var before := _action_t
	_action_t += delta
	# standing idles end the moment the character walks off; overlays carry on
	if _speed > 0.3 and _spec.get("idle", _data.get("idle", false)) and not (_spec.get("overlay", false) and not _clip.is_empty()):
		_end_action("")
		return
	if not _clip.is_empty():
		var rate := _rate
		if ragdolling and global_position.y > _rag_floor + 0.05 and _clip_t >= float(_clip.ground) - 0.1:
			rate = 0.0 ## hang just short of the floor until the body gets there
		var from := _clip_t
		_clip_t += delta * rate
		var events: Dictionary = _clip.events
		for key: String in events:
			var at := float(events[key])
			if at > from and at <= _clip_t:
				anim_event.emit(key)
	elif _spec.has("hit"):
		if before < float(_spec.hit) and _action_t >= float(_spec.hit):
			anim_event.emit("hit")
	var dur := _duration()
	if _action_t >= dur:
		if _spec.get("loop", _data.get("loop", false)):
			_action_t = fmod(_action_t, dur)
		elif _spec.get("hold", _data.get("hold", false)):
			_action_t = dur
		else:
			_end_action(_data.get("then", ""))


func _end_action(follow: String) -> void:
	_blend_next = true
	if follow == "":
		_action = ""
		_clip = {}
		return
	_begin(follow, Poses.CLIPS.get(follow, {}), Poses.ACTIONS[follow])


func _apply_keys() -> void:
	if not _data.plant:
		var w := smoothstep(0.0, 0.2, _action_t)
		_ik_weight[LEG_L] *= 1.0 - w
		_ik_weight[LEG_R] *= 1.0 - w
	apply_track(_data.keys, minf(_action_t, float(_data.dur)))


func _cycle_length() -> float:
	return clampf(1.0 + 0.34 * _speed, 1.1, 3.2) * height / 1.8


func _stand_and_walk() -> void:
	var move := smoothstep(0.05, 0.7, _speed)
	var run := smoothstep(2.2, 4.2, _speed)
	var stance := lerpf(0.62, 0.36, run)
	var half := _cycle_length() * stance * 0.5 * move
	var lift := lerpf(0.11, 0.3, run) * move
	var reach := leg_length()
	var drop := 0.015 + move * minf((reach - sqrt(maxf(reach * reach - half * half, 0.01))) * 0.55, 0.12)
	# walking bobs up over the planted foot, running sinks onto it
	var bob := cos((_phase - stance * 0.5) * TAU * 2.0) * lerpf(0.024, -0.05, run) * move
	add_hips(Vector3(sin((_phase - stance * 0.5) * TAU) * 0.022 * move * (1.0 - run), -drop + bob, 0.0))
	var swing := cos(_phase * TAU)
	if move > 0.0 and run_style == 1:
		# the charger: hunched, elbows out, head low
		add_rotation(1, Vector3(-16.0 * run, 0, 0))
		add_rotation(4, Vector3(14.0 * run, 0, 0))
		add_rotation(5, Vector3(-14.0 * run, 0, 30.0 * run))
		add_rotation(11, Vector3(-14.0 * run, 0, 30.0 * run))
	if move > 0.0:
		add_rotation(0, Vector3(-4.0 * run, -swing * 6.0 * move, 0))
		add_rotation(1, Vector3(-4.0 * move - 10.0 * run, swing * 5.0 * move, 0))
		add_rotation(2, Vector3(-2.0 * run, swing * 8.0 * move, 0))
		add_rotation(4, Vector3(8.0 * run, -swing * 6.0 * move, 0))
		var amp := lerpf(22.0, 48.0, run) * move
		add_rotation(5, Vector3(-swing * amp, 0, 4.0 * run))
		add_rotation(11, Vector3(swing * amp, 0, 4.0 * run))
		add_rotation(6, Vector3(8.0 * move + 70.0 * run - swing * 12.0 * move, 0, 0))
		add_rotation(12, Vector3(8.0 * move + 70.0 * run + swing * 12.0 * move, 0, 0))
	for limb in 2:
		var ankle := 10 if limb == LEG_L else 16
		var p := fposmod(_phase + (0.0 if limb == LEG_L else 0.5), 1.0)
		var target := _rest_p[ankle]
		target.x *= lerpf(1.0, 0.65, move)
		var pitch := 0.0
		if p < stance:
			var k := p / stance
			target.z += lerpf(-half, half, k)
			pitch = (maxf(0.0, 0.25 - k) * 70.0 - maxf(0.0, k - 0.7) * 90.0) * move
		else:
			var k := (p - stance) / (1.0 - stance)
			target.z += lerpf(half, -half, smoothstep(0.0, 1.0, k))
			target.y += sin(k * PI) * lift + sin(k * PI) * run * 0.08
			pitch = lerpf(-27.0 - 30.0 * run, 17.0, k) * move
		# keep the toe out of the floor when the foot is pitched down
		target.y += maxf(0.0, -sin(deg_to_rad(pitch))) * 0.14
		set_ik(limb, target, Vector3(_rest_p[ankle].x * 0.8, 0.0, -1.0), 1.0)
		set_ik_end(limb, Quaternion(Vector3.RIGHT, deg_to_rad(pitch)))


## Apply a [[time, pose], ...] track. An empty pose means "whatever is underneath".
func apply_track(keys: Array, time: float) -> void:
	var i := 0
	while i < keys.size() - 2 and time > float(keys[i + 1][0]):
		i += 1
	var from: Dictionary = keys[i][1]
	var to: Dictionary = keys[i + 1][1]
	var k := smoothstep(float(keys[i][0]), float(keys[i + 1][0]), time)
	for key: String in from:
		if not to.has(key):
			add_pose_bone(key, from[key], 1.0 - k)
	for key: String in to:
		var b := BONES.find(key)
		if key == "_hips":
			var start: Vector3 = from[key] * (height / 1.8) if from.has(key) else _hips_tgt
			_hips_tgt = start.lerp(to[key] * (height / 1.8), k)
		else:
			var start_q: Quaternion = pose_quat(b, from[key]) if from.has(key) else _tgt[b]
			_tgt[b] = start_q.slerp(pose_quat(b, to[key]), k)


func add_pose_bone(key: String, value: Vector3, weight: float) -> void:
	if key == "_hips":
		_hips_tgt = _hips_tgt.lerp(value * (height / 1.8), weight)
		return
	var i := BONES.find(key)
	_tgt[i] = _tgt[i].slerp(pose_quat(i, value), weight)


func _apply_look(delta: float) -> void:
	var want := 1.0 if _look_on and not downed else 0.0
	_look_weight = move_toward(_look_weight, want, delta * 3.0)
	if _look_weight <= 0.0 or not is_inside_tree():
		return
	var local := to_local(_look) - _pos[4]
	var yaw := atan2(-local.x, -local.z)
	var pitch := atan2(local.y, Vector2(local.x, local.z).length())
	if absf(yaw) > 2.4:
		yaw = 0.0
		pitch = 0.0
	yaw = rad_to_deg(clampf(yaw, -1.3, 1.3)) * _look_weight
	pitch = rad_to_deg(clampf(pitch, -0.6, 0.6)) * _look_weight
	add_rotation(2, Vector3(0, yaw * 0.15, 0))
	add_rotation(3, Vector3(pitch * 0.4, yaw * 0.35, 0))
	add_rotation(4, Vector3(pitch * 0.6, yaw * 0.45, 0))


## Ballistics of a launched body; the pose comes from the fall clip or the procedural tumble.
func _fly(delta: float) -> void:
	var airborne := global_position.y > _rag_floor + 0.001 or _rag_vel.y > 0.0
	if airborne:
		_rag_vel.y -= 16.0 * delta
		global_position += _rag_vel * delta
		_rag_angle += _rag_spin * delta
		if global_position.y <= _rag_floor:
			global_position.y = _rag_floor
			if _rag_vel.y < -6.0 and _clip.is_empty():
				_rag_vel = Vector3(_rag_vel.x * 0.4, -_rag_vel.y * 0.25, _rag_vel.z * 0.4)
				global_position.y += 0.002
			else:
				_rag_vel = Vector3.ZERO
				_rag_angle = fposmod(_rag_angle, TAU)
				_rate = 1.3
	elif _clip.is_empty():
		_rag_angle = lerp_angle(_rag_angle, PI * 0.5, 1.0 - exp(-12.0 * delta))
		if absf(angle_difference(_rag_angle, PI * 0.5)) < 0.03:
			ragdolling = false
	elif _clip_t >= float(_clip.length) * 0.9:
		ragdolling = false


func _ragdoll_pose() -> void:
	if global_position.y > _rag_floor + 0.001 or _rag_vel.y > 0.0:
		add_pose(Poses.LIBRARY.bail, 1.0)
		var t := _clock * 11.0
		add_rotation(5, Vector3(sin(t) * 40.0, 0, cos(t * 0.8) * 25.0))
		add_rotation(11, Vector3(cos(t * 1.1) * 40.0, 0, sin(t * 0.9) * 25.0))
		add_rotation(8, Vector3(sin(t * 0.7) * 30.0, 0, 0))
		add_rotation(14, Vector3(cos(t * 0.6) * 30.0, 0, 0))
		# tumble about the hips; knocked backwards relative to the way the body faces
		add_rotation(0, Vector3(rad_to_deg(_rag_angle), 0, 0))
	else:
		add_pose(Poses.LIBRARY.sprawl, 1.0)
		add_rotation(0, Vector3(rad_to_deg(_rag_angle), 0, 0))
		add_hips(Vector3(0, -(_rest_p[0].y - 0.15), 0))


# ---------------------------------------------------------------- mocap layer

static func _source() -> Object:
	if mocap_source == null and ResourceLoader.exists(MOCAP_SCRIPT):
		var script: GDScript = load(MOCAP_SCRIPT)
		if script and script.can_instantiate():
			mocap_source = script
	return mocap_source


## A clip resampled once into bone-local frames in our bone order, plus its gait. {} if missing.
static func _baked(id: String) -> Dictionary:
	if _bank.has(id):
		return _bank[id]
	var source := _source()
	if source == null or not source.call("has", id):
		return {}
	var clip: Object = source.call("clip", id)
	if clip == null:
		return {}
	var length: float = clip.get("length")
	var loop: bool = clip.get("loop")
	var events: Dictionary = clip.get("events")
	var frames := maxi(2, roundi(length * 30.0) + (0 if loop else 1))
	var step := length / (frames if loop else frames - 1)
	var q: Array[Quaternion] = []
	q.resize(frames * 17)
	var hips := PackedVector3Array()
	hips.resize(frames)
	var raw: Array[Quaternion] = []
	raw.resize(17)
	var model: Array[Quaternion] = []
	model.resize(17)
	var travel := 0.0
	var moves := clip.has_method("root_speed")
	for f in frames:
		hips[f] = clip.call("sample", f * step, raw)
		for c in 17:
			model[FROM_CLIP[c]] = raw[c]
		q[f * 17] = model[0]
		for i in range(1, 17):
			q[f * 17 + i] = model[PARENTS[i]].inverse() * model[i]
		if moves:
			var v: Vector3 = clip.call("root_speed", f * step)
			travel += Vector2(v.x, v.z).length()
	var standing := id.begins_with("idle") or id.begins_with("wait")
	var crooked := false
	if standing or id.begins_with("walk") or id.begins_with("run_"):
		crooked = _square_up(q, hips, frames)
	if standing:
		_stand_up(q, hips, frames)
	# gait: a stride starts when the left foot lands; count the left leg's swings to find its length
	var lo := 9.0
	var hi := -9.0
	for f in frames:
		var d := q[f * 17 + 8].x - q[f * 17 + 14].x
		lo = minf(lo, d)
		hi = maxf(hi, d)
	var mid := (lo + hi) * 0.5
	var band := (hi - lo) * 0.2
	var cycles := 0
	var first := -1.0
	var low := q[(frames - 1) * 17 + 8].x - q[(frames - 1) * 17 + 14].x < mid
	for f in frames:
		var d := q[f * 17 + 8].x - q[f * 17 + 14].x
		if low and d > mid + band:
			low = false
			cycles += 1
			if first < 0.0:
				first = f * step
		elif d < mid - band:
			low = true
	cycles = maxi(1, cycles)
	var period := length / cycles
	var zero: float = events.get("plant_l", events.get("plant_r", -1.0) - period * 0.5 if events.has("plant_r") else maxf(first, 0.0) + period * 0.25)
	# when a falling body reaches the floor
	var deepest := 0.0
	for f in frames:
		deepest = minf(deepest, hips[f].y)
	var ground := length
	for f in frames:
		if hips[f].y <= deepest * 0.85:
			ground = f * step
			break
	# where a fall really starts: the first lean or drop, not the standing lead-in
	var onset := 0.0
	for f in frames:
		if (q[f * 17] * q[f * 17 + 1] * Vector3.UP).y < 0.92 or hips[f].y < -0.12:
			onset = maxf(0.0, f * step - 0.1)
			break
	for key: String in ["ground", "land", "impact"]:
		if events.has(key):
			ground = events[key]
	var baked := {"id": id, "q": q, "hips": hips, "frames": frames, "length": length, "loop": loop, "events": events,
		"rate": 1.0 / step, "speed": travel / frames, "cycles": cycles, "period": period, "zero": zero, "ground": ground,
		"onset": onset, "crooked": crooked}
	_bank[id] = baked
	return baked


## Takes wander: turn each so that on average it faces where the actor faces. True when it swings
## so far either side of that (a turning walk) that it cannot be used to walk in a straight line.
static func _square_up(q: Array[Quaternion], hips: PackedVector3Array, frames: int) -> bool:
	var sum := Vector3.ZERO
	for f in frames:
		sum += q[f * 17] * Vector3.RIGHT
	var yaw := atan2(-sum.z, sum.x)
	var undo := Quaternion(Vector3.UP, -yaw)
	var worst := 0.0
	for f in frames:
		q[f * 17] = undo * q[f * 17]
		hips[f] = undo * hips[f]
		var right := q[f * 17] * Vector3.RIGHT
		worst = maxf(worst, absf(atan2(-right.z, right.x)))
	return worst > 0.6


## Many "standing" takes are crouched, ready-for-anything stances: a whole street of them reads
## as a fight about to start. Ease the bend out and keep every bit of the movement.
static func _stand_up(q: Array[Quaternion], hips: PackedVector3Array, frames: int) -> void:
	var knees := 0.0
	var back := 0.0
	for f in frames:
		knees += q[f * 17 + 9].get_angle() + q[f * 17 + 15].get_angle()
		back += (q[f * 17] * q[f * 17 + 1] * q[f * 17 + 2]).get_euler().x
	knees /= frames * 2.0
	back /= float(frames)
	var keep_leg := clampf(0.16 / maxf(knees, 0.01), 0.25, 1.0)
	var lean := minf(0.0, back + 0.09) ## forward pitch beyond a relaxed 5 degrees
	if keep_leg >= 1.0 and lean >= 0.0:
		return
	var undo := Quaternion(Vector3.RIGHT, -lean / 3.0)
	for f in frames:
		for i: int in [8, 9, 10, 14, 15, 16]:
			q[f * 17 + i] = Quaternion.IDENTITY.slerp(q[f * 17 + i], keep_leg)
		for i in 3:
			q[f * 17 + i] = undo * q[f * 17 + i]
		# the head was counter-tilted to see ahead
		q[f * 17 + 4] = undo.inverse() * q[f * 17 + 4]
		hips[f].y *= keep_leg * keep_leg


func _graft(upper: Dictionary, legs: Dictionary) -> Dictionary:
	var key := "%s+legs" % upper.id
	if _bank.has(key):
		return _bank[key]
	var mixed := legs.duplicate()
	var q: Array[Quaternion] = (legs.q as Array[Quaternion]).duplicate()
	var own: Array[Quaternion] = []
	own.resize(17)
	for f in int(legs.frames):
		var phase := fposmod((f / float(legs.rate) - float(legs.zero)) / float(legs.period), 1.0)
		_sample(upper, float(upper.zero) + phase * float(upper.period), own)
		for i: int in [1, 2, 3, 4, 5, 6, 7, 11, 12, 13]:
			q[f * 17 + i] = own[i]
	mixed.q = q
	_bank[key] = mixed
	return mixed


func _sample(baked: Dictionary, time: float, out: Array[Quaternion]) -> Vector3:
	var frames: int = baked.frames
	var t: float = time * float(baked.rate)
	var i: int
	var j: int
	if baked.loop:
		t = fposmod(t, float(frames))
		i = int(t) % frames
		j = (i + 1) % frames
	else:
		t = clampf(t, 0.0, frames - 1.0)
		i = int(t)
		j = mini(i + 1, frames - 1)
	var w := t - floorf(t)
	var q: Array[Quaternion] = baked.q
	var a := i * 17
	var b := j * 17
	for n in 17:
		out[n] = q[a + n].slerp(q[b + n], w)
	var hips: PackedVector3Array = baked.hips
	return hips[i].lerp(hips[j], w)


## This person's pick from a family of clips; mirrored variants double the choice.
func _pick(ids: PackedStringArray, offset: int) -> Dictionary:
	var source := _source()
	if source == null:
		return {}
	var have := PackedStringArray()
	for id in ids:
		if not source.call("has", id) or (id.begins_with("walk") and _baked(id).get("crooked", true)):
			continue
		if not ((id.begins_with("idle") or id.begins_with("wait")) and _slant(_baked(id)) > 0.25):
			have.append(id)
	if have.is_empty():
		return {}
	var n := posmod(_seed + offset, have.size() * 2)
	var baked: Dictionary = _baked(have[n % have.size()] + ("_m" if n >= have.size() else ""))
	return baked if not baked.is_empty() else _baked(have[n % have.size()])


## How far (metres) the chest ever hangs to one side of the feet: takes that prop themselves on
## something that is not there cannot be used to stand with. Measured once per clip, on first load.
func _slant(baked: Dictionary) -> float:
	if baked.is_empty():
		return INF
	if not baked.has("slant"):
		var q: Array[Quaternion] = baked.q
		var hips: PackedVector3Array = baked.hips
		var worst := 0.0
		for f in range(0, int(baked.frames), 3):
			for i in 17:
				_cur[i] = q[f * 17 + i]
			_hips_off = hips[f]
			_fk()
			var over := _pos[2] - (_pos[10] + _pos[16]) * 0.5
			worst = maxf(worst, Vector2(over.x, over.z).length())
		for i in 17:
			_cur[i] = Quaternion()
		_hips_off = Vector3.ZERO
		baked.slant = worst
	return baked.slant


func _load_base() -> void:
	_base_done = true
	_base.clear()
	for set_: Array in [[IDLES, 0], [WALKS, 1], [RUNS, 2]]:
		var baked := _pick(set_[0], set_[1])
		if baked.is_empty():
			_base.clear()
			return
		_base.append(baked)
	# strolls captured at half a metre a second would scurry at street pace: keep this person's
	# torso and arms and give them the legs of a take that really covers ground
	var stride := _baked("walk_a")
	if not stride.is_empty() and float(_base[1].speed) < 0.85 and float(stride.speed) >= 0.85:
		_base[1] = _graft(_base[1], stride)


func _action_clip(action: String, spec: Dictionary) -> Dictionary:
	if manual or kind == "hero" or not spec.has("clips"):
		return {}
	var source := _source()
	if source == null:
		return {}
	var have := PackedStringArray()
	for id: String in spec.clips:
		# falls and get-ups follow the direction he went over
		if (action == "fall" or action == "tumble") and _fell != "side" and id != "fall_" + _fell and source.call("has", "fall_" + _fell):
			continue
		if action == "getup" and id != "getup_" + ("front" if _fell == "front" else "back") and source.call("has", "getup_" + ("front" if _fell == "front" else "back")):
			continue
		if source.call("has", id):
			have.append(id)
	if have.is_empty():
		return {}
	var id := have[posmod(_seed + _combo, have.size())]
	if action == "fall" or action == "tumble":
		_fell = id.trim_prefix("fall_")
	return _baked(id)


## World motion of this body: turn rate, acceleration and which way the legs should point.
func _measure(delta: float) -> void:
	if delta <= 0.0 or not is_inside_tree():
		return
	_xf = get_global_transform_interpolated() if is_physics_interpolated_and_enabled() else global_transform
	var yaw := atan2(_xf.basis.z.x, _xf.basis.z.z)
	var moved := _xf.origin - _last_at if _last_at.is_finite() else Vector3.ZERO
	var jumped := moved.length_squared() > 4.0
	if jumped or not _last_at.is_finite():
		moved = Vector3.ZERO
		_last_yaw = yaw
		_drift = Vector3.ZERO
		_lock_w[0] = 0.0
		_lock_w[1] = 0.0
		_locked[0] = false
		_locked[1] = false
	var k := minf(1.0, delta * 8.0)
	_turn = lerpf(_turn, angle_difference(_last_yaw, yaw) / delta, k)
	var was := Vector2(_drift.x, _drift.z).length()
	_drift = _drift.lerp(moved / delta, k)
	_accel = lerpf(_accel, (Vector2(_drift.x, _drift.z).length() - was) / delta, k)
	_last_yaw = yaw
	_last_at = _xf.origin
	var local := _xf.basis.inverse() * Vector3(_drift.x, 0.0, _drift.z)
	var angle := 0.0
	_backward = false
	if local.length_squared() > 0.25 and _speed > 0.3:
		angle = atan2(-local.x, -local.z)
		if absf(angle) > 1.75:
			_backward = true
			angle -= PI * signf(angle)
	_heading = lerp_angle(_heading, clampf(angle, -1.0, 1.0), minf(1.0, delta * 8.0))


## Locomotion blend space: idle, walk and run, strides locked together and matched to the ground speed.
func _base_pose(delta: float) -> void:
	var idle: Dictionary = _base[0]
	var walk: Dictionary = _base[1]
	var run: Dictionary = _base[2]
	_w_move = smoothstep(0.05, 0.6, _speed_s)
	_w_run = smoothstep(2.2, 3.8, _speed_s)
	var size := height / 1.8 * scale.y
	var walk_len := (float(walk.speed) if float(walk.speed) > 0.3 else 1.4) * float(walk.period)
	var run_len := (float(run.speed) if float(run.speed) > 1.0 else 4.2) * float(run.period)
	_stride = lerpf(walk_len, run_len, _w_run) * size
	if _speed_s > 0.05:
		var before := _phase
		var next := _phase + delta * _speed_s / maxf(_stride, 0.3) * (-1.0 if _backward else 1.0)
		if next >= 1.0 or next < 0.0:
			_cycles += 1 if next >= 1.0 else -1
		_phase = fposmod(next, 1.0)
		if _w_move > 0.5:
			if _phase < before and not _backward:
				anim_event.emit("plant_l")
			elif before < 0.5 and _phase >= 0.5:
				anim_event.emit("plant_r")
	var hips := Vector3.ZERO
	if _w_move < 0.999:
		hips = _sample(idle, _clock * _pace + _seed * 1.37, _sa)
		for i in 17:
			_tgt[i] = _sa[i]
	if _w_move > 0.001:
		var move_hips := Vector3.ZERO
		if _w_run < 0.999:
			move_hips = _sample(walk, _gait_time(walk), _sa)
		if _w_run > 0.001:
			var fast := _sample(run, _gait_time(run), _sb)
			if _w_run < 0.999:
				move_hips = move_hips.lerp(fast, _w_run)
				for i in 17:
					_sa[i] = _sa[i].slerp(_sb[i], _w_run)
			else:
				move_hips = fast
				for i in 17:
					_sa[i] = _sb[i]
		if _w_move < 0.999:
			hips = hips.lerp(move_hips, _w_move)
			for i in 17:
				_tgt[i] = _tgt[i].slerp(_sa[i], _w_move)
		else:
			hips = move_hips
			for i in 17:
				_tgt[i] = _sa[i]
	_hips_tgt = hips * (height / 1.8)
	# lean into turns and into the start and stop of a run, and point the legs where he is going
	var roll := clampf(_turn * _speed_s * 0.02, -0.2, 0.2) * _w_move
	var pitch := clampf(-_accel * 0.018, -0.14, 0.12)
	_tgt[1] = Quaternion.from_euler(Vector3(pitch, 0.0, roll)) * _tgt[1]
	if absf(_heading) > 0.02:
		var turn := Quaternion(Vector3.UP, _heading * _w_move)
		_tgt[0] = turn * _tgt[0]
		_tgt[1] = turn.inverse() * _tgt[1]


func _gait_time(baked: Dictionary) -> float:
	return float(baked.zero) + (_phase + posmod(_cycles, int(baked.cycles))) * float(baked.period)


## The action clip over whatever is underneath. Overlays own the upper body only; "upper" clips
## give the legs back to locomotion as soon as he moves.
func _apply_clip() -> void:
	var hips := _sample(_clip, _clip_t, _sa) * (height / 1.8)
	if _spec.get("fist", false):
		# a closed, straight wrist: captured hands flop
		_sa[7] = Quaternion.IDENTITY.slerp(_sa[7], 0.25)
		_sa[13] = Quaternion.IDENTITY.slerp(_sa[13], 0.25)
	var legs := 1.0
	if _spec.get("overlay", false):
		legs = 0.0
	elif _spec.get("upper", false):
		legs = 1.0 - smoothstep(0.1, 0.8, _speed_s)
	if ragdolling and global_position.y > _rag_floor + 0.05:
		# still in the air: arms and legs thrash
		var t := _clock * 13.0 + _seed
		_sa[5] = Quaternion(Vector3.BACK, -0.8) * Quaternion(Vector3.RIGHT, sin(t) * 1.1) * _sa[5]
		_sa[11] = Quaternion(Vector3.BACK, 0.8) * Quaternion(Vector3.RIGHT, cos(t * 1.1) * 1.1) * _sa[11]
		_sa[8] = Quaternion(Vector3.RIGHT, sin(t * 0.7) * 0.35) * _sa[8]
		_sa[14] = Quaternion(Vector3.RIGHT, cos(t * 0.6) * 0.35) * _sa[14]
	if legs >= 0.999:
		for i in 17:
			_tgt[i] = _sa[i]
		_hips_tgt = hips
		for i in 4:
			_ik_weight[i] = 0.0
		return
	_tgt[0] = _tgt[0].slerp(_sa[0], legs)
	_hips_tgt = _hips_tgt.lerp(hips, legs)
	_tgt[1] = _tgt[1].slerp(_sa[1], lerpf(0.6, 1.0, legs))
	for i: int in [2, 3, 4, 5, 6, 7, 11, 12, 13]:
		_tgt[i] = _sa[i]
	if legs > 0.001:
		for i: int in [8, 9, 10, 14, 15, 16]:
			_tgt[i] = _tgt[i].slerp(_sa[i], legs)


## Soles on the floor, and a foot that is down stays where it landed until it lifts.
func _plant_feet(dt: float) -> void:
	var floor_y := _rest_p[10].y
	if _pose_blend > 0.01 and _pose_name == "ride":
		for i in 2:
			var ankle := 10 if i == 0 else 16
			_ground_leg(8 if i == 0 else 14, _pos[ankle].lerp(_rest_p[ankle], _pose_blend))
		return
	var low := minf(_pos[10].y, _pos[16].y)
	var want := floor_y - low
	# never sink; only pull a floating body down when it has no flight phase
	want = want if want > 0.0 else want * (1.0 - _w_run)
	_ground = want if want > _ground else move_toward(_ground, want, dt * 1.2)
	if absf(_ground) > 0.001:
		for i in 17:
			_pos[i].y += _ground
	var inv := _xf.affine_inverse()
	for i in 2:
		var hip := 8 if i == 0 else 14
		var ankle := hip + 2
		var at := _pos[ankle]
		var down := at.y < floor_y + 0.045
		var goal := at
		if _locked[i]:
			var held := inv * _lock_at[i]
			if not down or Vector2(held.x - at.x, held.z - at.z).length() > 0.32:
				_locked[i] = false
		elif down and _lock_w[i] <= 0.0:
			_locked[i] = true
			_lock_at[i] = _xf * at
		_lock_w[i] = move_toward(_lock_w[i], 1.0 if _locked[i] else 0.0, dt * 10.0)
		if _lock_w[i] > 0.0:
			var held := inv * _lock_at[i]
			held.y = at.y
			goal = at.lerp(held, _lock_w[i])
		goal.y = maxf(goal.y, floor_y)
		if goal.distance_squared_to(at) > 0.00001:
			_ground_leg(hip, goal)


## Rolls, kneels and get-ups must not pass through the ground, and a body that is down rests on it.
func _above_floor(settle: bool) -> void:
	var low := 9.0
	for i in 17:
		low = minf(low, _pos[i].y)
	# knees, hips and skull have flesh around the joint
	var lift := 0.09 - low
	if lift > 0.0 or settle:
		for i in 17:
			_pos[i].y += lift


## Small two-bone correction that bends the leg the clip already has, so twist never flips.
func _ground_leg(a: int, target: Vector3) -> void:
	var b := a + 1
	var c := a + 2
	var root := _pos[a]
	var upper := _pos[b] - root
	var lower := _pos[c] - _pos[b]
	var l1 := upper.length()
	var l2 := lower.length()
	var to := target - root
	var dist := clampf(to.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.999)
	var n := to.normalized()
	# keep the knee on the side it is already bent to, or ahead when straight
	var pole := upper - n * upper.dot(n) + _delta[a] * Vector3(0.0, 0.0, -0.02)
	var side := pole - n * pole.dot(n)
	side = side.normalized() if side.length_squared() > 0.0000001 else Vector3.FORWARD
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var new_upper := (n * cos_a + side * sqrt(1.0 - cos_a * cos_a)) * l1
	var new_lower := n * dist - new_upper
	_delta[a] = Quaternion(upper / l1, new_upper / l1) * _delta[a]
	_delta[b] = Quaternion(lower / l2, new_lower.normalized()) * _delta[b]
	_pos[b] = root + new_upper
	_pos[c] = root + n * dist


# ---------------------------------------------------------------- loose bones

## Skeleton bones called swing_* (hair, chains, coat tails) trail on damped springs.
func _find_swings() -> void:
	_swings.clear()
	for b in skeleton.get_bone_count():
		if not skeleton.get_bone_name(b).begins_with("swing_") or skeleton.get_bone_parent(b) < 0:
			continue
		var length := 0.14
		var axis := Vector3.UP
		var kids := skeleton.get_bone_children(b)
		if not kids.is_empty():
			var at := skeleton.get_bone_rest(kids[0]).origin
			if at.length() > 0.02:
				length = at.length()
				axis = at / length
		_swings.append({"bone": b, "parent": skeleton.get_bone_parent(b), "axis": axis, "length": length,
			"tip": Vector3.INF, "vel": Vector3.ZERO})


func _swing_bones(dt: float) -> void:
	if not is_inside_tree() or not skeleton.is_inside_tree():
		return
	var world := skeleton.global_transform
	var step := clampf(dt, 0.001, 0.033)
	for swing in _swings:
		var rest := skeleton.get_bone_rest(swing.bone)
		var base := world * skeleton.get_bone_global_pose(swing.parent) * rest
		var axis: Vector3 = swing.axis
		var length: float = swing.length * base.basis.get_scale().y
		var home := base.origin + (base.basis * axis).normalized() * length
		var tip: Vector3 = swing.tip
		if not tip.is_finite() or tip.distance_squared_to(home) > 1.0:
			tip = home
			swing.vel = Vector3.ZERO
		var vel: Vector3 = swing.vel
		vel += ((home - tip) * 140.0 + Vector3.DOWN * 4.0) * step
		vel *= exp(-9.0 * step)
		var next := base.origin + (tip + vel * step - base.origin).normalized() * length
		swing.vel = (next - tip) / step
		swing.tip = next
		var local := (base.basis.inverse() * (next - base.origin)).normalized()
		skeleton.set_bone_pose_rotation(swing.bone, rest.basis.get_rotation_quaternion() * Quaternion(axis, local))
