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

var kind := "hero"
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


static func create(kind_name: String) -> Humanoid:
	var h := Humanoid.new()
	h.name = "Humanoid_" + kind_name
	h.kind = kind_name
	h._build()
	h.run_style = h.get_instance_id() % 2
	# crowds never breathe in step
	h._clock = fposmod(h.get_instance_id() * 0.618, 20.0)
	return h


func _build() -> void:
	var path := "res://assets/models/%s.glb" % kind
	var scene: PackedScene = load(path) if ResourceLoader.exists(path) else null
	if scene == null:
		push_warning("Humanoid: missing model " + path)
		return
	var model: Node3D = scene.instantiate()
	add_child(model)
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
		var mask_path := "res://assets/models/chars/%s_skin.png" % ("hero_head" if is_head else kind)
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
		if title == "collar_glow" or (m.emission_enabled and (kind == "hero" or kind == "thug")):
			# these emission maps are grey masks, tinted here
			if m == source:
				m = source.duplicate() as StandardMaterial3D
				_mesh.set_surface_override_material(surface, m)
			m.emission_enabled = true
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY if m.emission_texture else BaseMaterial3D.EMISSION_OP_ADD
			m.emission = Color("ff2e88") if kind == "thug" else Color("19b5ff")
			_glows.append(m)
		# the crowd shares materials; only the energy differs per kind, so set it on the resource
		if m.emission_enabled:
			m.emission_energy_multiplier = EMISSION.get(kind, 1.5)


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
	if _speed > 0.05:
		_phase = fposmod(_phase + delta * _speed / _cycle_length(), 1.0)


## Unknown names are ignored, so callers may ask for actions this build does not have.
func play_action(action: String) -> void:
	if not Poses.ACTIONS.has(action):
		return
	if action == "getup":
		if ragdolling:
			return
		downed = false
	elif (downed or ragdolling) and action != "fall":
		return
	if _action == action and (Poses.ACTIONS[action].get("loop", false) or action == "block"):
		return
	_action = action
	_action_t = 0.0
	if Poses.ACTIONS[action].has("steps"):
		# every startle takes at least one step with each foot
		_speed = 0.0
		_feet_live = false
		_foot_wait[0] = 0.0
		_foot_wait[1] = 0.0 if Poses.ACTIONS[action].has("hop") else 0.16
	if action == "fall":
		downed = true


func current_action() -> String:
	return _action


## Stand back up after a fall / ragdoll (pooled NPCs).
func revive() -> void:
	downed = false
	ragdolling = false
	_action = ""
	_rag_angle = 0.0
	transform = Transform3D(Basis(Vector3.UP, rotation.y), position)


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

	for i in BONES.size():
		var p := PARENTS[i]
		if p < 0:
			_delta[i] = _cur[i]
			_pos[i] = _rest_p[i] + _hips_off
		else:
			# parent delta without its canonical correction, then this bone's offset and correction
			_delta[i] = _delta[p] * _canon[p].inverse() * _cur[i] * _canon[i]
			_pos[i] = _pos[p] + _delta[p] * (_rest_p[i] - _rest_p[p])
	if kind != "hero":
		_guard_arms()
	for limb in 4:
		if _ik_weight[limb] > 0.001:
			_solve_ik(limb)
	_write()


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
	if update_rate > 1 and (_frame + get_instance_id()) % update_rate != 0:
		return
	advance(_accum)
	_accum = 0.0


## One animation step. _process calls this; tests and tools may too.
func advance(delta: float) -> void:
	if skeleton == null:
		return
	_clock += delta
	quickness = float(Poses.ACTIONS[_action].get("quick", 1.0)) if _action != "" else 1.0
	clear_target()
	add_pose(Poses.IDLE, 1.0)
	var breath := sin(_clock * 1.9)
	add_rotation(2, Vector3(breath * 1.4, 0, 0))
	add_rotation(4, Vector3(-breath * 0.8, sin(_clock * 0.37) * 6.0 + sin(_clock * 0.91) * 3.0, 0))
	add_rotation(5, Vector3(sin(_clock * 1.3) * 2.5, 0, sin(_clock * 1.9) * 1.5))
	add_rotation(11, Vector3(sin(_clock * 1.1 + 2.0) * 2.5, 0, sin(_clock * 1.9) * 1.5))
	if ragdolling:
		_ragdoll(delta)
	else:
		_stand_and_walk()
		var shown := "ride_npc" if _pose_name == "ride" and kind != "hero" else _pose_name
		if shown != "" and Poses.LIBRARY.has(shown):
			add_pose(Poses.LIBRARY[shown], _pose_blend)
		if _action != "":
			_apply_action(delta)
		elif downed:
			add_pose(Poses.ACTIONS.fall.keys.back()[1], 1.0)
			_ik_weight[LEG_L] = 0.0
			_ik_weight[LEG_R] = 0.0
		_apply_look(delta)
		if _action != "" and Poses.ACTIONS[_action].has("steps"):
			_step_feet(delta, Poses.ACTIONS[_action].has("hop"))
		else:
			_feet_live = false
	solve(delta)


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


func _apply_action(delta: float) -> void:
	var data: Dictionary = Poses.ACTIONS[_action]
	var keys: Array = data.keys
	var dur: float = data.dur
	_action_t += delta
	# standing idles end the moment the character walks off
	if data.get("idle", false) and _speed > 0.3:
		_action = ""
		return
	if _action_t >= dur:
		if data.get("loop", false):
			_action_t = fmod(_action_t, dur)
		elif data.get("hold", false):
			_action_t = dur
		else:
			var follow: String = data.get("then", "")
			_action = follow
			_action_t = 0.0
			if follow == "":
				return
			data = Poses.ACTIONS[follow]
			keys = data.keys
			dur = data.dur
	if not data.plant:
		var w := smoothstep(0.0, 0.2, _action_t)
		_ik_weight[LEG_L] *= 1.0 - w
		_ik_weight[LEG_R] *= 1.0 - w
	apply_track(keys, _action_t)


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


func _ragdoll(delta: float) -> void:
	var airborne := global_position.y > _rag_floor + 0.001 or _rag_vel.y > 0.0
	if airborne:
		_rag_vel.y -= 16.0 * delta
		global_position += _rag_vel * delta
		_rag_angle += _rag_spin * delta
		if global_position.y <= _rag_floor:
			global_position.y = _rag_floor
			if _rag_vel.y < -6.0:
				_rag_vel = Vector3(_rag_vel.x * 0.4, -_rag_vel.y * 0.25, _rag_vel.z * 0.4)
				global_position.y += 0.002
			else:
				_rag_vel = Vector3.ZERO
				_rag_angle = fposmod(_rag_angle, TAU)
		add_pose(Poses.LIBRARY.bail, 1.0)
		var t := _clock * 11.0
		add_rotation(5, Vector3(sin(t) * 40.0, 0, cos(t * 0.8) * 25.0))
		add_rotation(11, Vector3(cos(t * 1.1) * 40.0, 0, sin(t * 0.9) * 25.0))
		add_rotation(8, Vector3(sin(t * 0.7) * 30.0, 0, 0))
		add_rotation(14, Vector3(cos(t * 0.6) * 30.0, 0, 0))
		# tumble about the hips; knocked backwards relative to the way the body faces
		add_rotation(0, Vector3(rad_to_deg(_rag_angle), 0, 0))
	else:
		_rag_angle = lerp_angle(_rag_angle, PI * 0.5, 1.0 - exp(-12.0 * delta))
		add_pose(Poses.LIBRARY.sprawl, 1.0)
		add_rotation(0, Vector3(rad_to_deg(_rag_angle), 0, 0))
		add_hips(Vector3(0, -(_rest_p[0].y - 0.15), 0))
		if absf(angle_difference(_rag_angle, PI * 0.5)) < 0.03:
			ragdolling = false
