extends Node3D
## Baron Voss for the camera: the same body, throne and way of sitting as in the fight, and nothing of the fight.
## On the back of the throne he has had a pair of gold longhorns put up. They do not survive the film.

const Plain := preload("res://look/plain.gd")
const SeatT := preload("res://ai/seat.gd")
const Stunt := preload("res://intro/stunt.gd")
const THRONE := "res://assets/models/throne.glb"
const SIZE := 2.15 ## as in ai/boss.gd
const THRONE_SIZE := 1.25
const SPAN := 2.75 ## metres from the middle to a tip
const RISE := 0.8
const HORNS_AT := Vector3(0, 3.72, 0.78)

var body: Humanoid
var seat: SkeletonModifier3D
var horns := Node3D.new()
var halves: Array[Node3D] = [] ## what can come off: the one on his right (local -x) whole, then the end of the one on his left
var lost := 0.0 ## seconds since the first one came off, 0 still on
var nod := 0.0 ## 1 = head down out of the way
var _fans: Array[Node3D] = []
var _throne := Node3D.new()
var _t := 0.0


## Holds things in his lap and ducks: laid over the seat pose, which runs before it.
class Hands extends SkeletonModifier3D:
	var hold := 0.0 ## both forearms along the arm rests
	var rest_r := 0.0 ## only the right one: his chin comes off his fist, and we see the jaw
	var gaze := Vector2.ZERO ## degrees the head turns (+ to his left) and lifts, once `face` is on
	var lift_l := 0.0 ## his bare left hand comes off the rest, palm up
	var duck := 0.0
	var look_down := 0.0
	var face := 0.0 ## 1: the head points straight ahead whatever the clip does with it
	var seen := Vector3.ZERO ## the same, from the throne
	var fresh := false
	var worn := Transform3D.IDENTITY ## his head bone as it is worn, in the world
	var head := Vector3.INF ## where it ended up, in the world: seated, which the skeleton does not tell anybody else

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null:
			return
		for side: Array in [["R", 1.0], ["L", -1.0]]:
			var on := maxf(hold, rest_r if side[0] == "R" else 0.0)
			_aim(sk, "upper_arm." + side[0], "forearm." + side[0], Vector3(0.5 * side[1], -0.84, -0.12), on)
			_aim(sk, "forearm." + side[0], "hand." + side[0], Vector3(0.02 * side[1], -0.16, -1.0), on)
		if lift_l > 0.0:
			_aim(sk, "upper_arm.L", "forearm.L", Vector3(-0.62, -0.74, -0.26), lift_l)
			_aim(sk, "forearm.L", "hand.L", Vector3(-0.34, 0.42, -0.84), lift_l)
			_turn(sk, "hand.L", Vector3.FORWARD, -140.0 * lift_l)
			for bone: String in ["curl_a.L", "curl_b.L"]: # and it opens
				var c := sk.find_bone(bone)
				if c >= 0:
					sk.set_bone_pose_rotation(c, sk.get_bone_pose_rotation(c).slerp(sk.get_bone_rest(c).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, 0.2), lift_l))
		_tilt(sk, "spine", -26.0 * duck)
		_tilt(sk, "chest", -24.0 * duck)
		_tilt(sk, "neck", -16.0 * duck - 20.0 * look_down)
		_tilt(sk, "head", -10.0 * duck - 26.0 * look_down)
		var h := sk.find_bone("head")
		if face > 0.0:
			var ahead := Basis(Vector3.UP, deg_to_rad(gaze.x)) * Basis(Vector3.RIGHT, deg_to_rad(-38.0 * look_down + 3.0 + gaze.y)) * sk.get_bone_global_rest(h).basis.orthonormalized()
			sk.set_bone_pose_rotation(h, sk.get_bone_pose_rotation(h).slerp((_above(sk, h).inverse() * ahead).get_rotation_quaternion(), face))
		worn = sk.global_transform * sk.get_bone_global_pose(h)
		head = worn.origin
		var mine := sk.get_parent()
		while mine and not mine.has_method("fall_in_lap"):
			mine = mine.get_parent()
		if mine:
			seen = (mine as Node3D).global_transform.affine_inverse() * head
			fresh = true

	func _tilt(sk: Skeleton3D, bone: String, degrees: float) -> void:
		var i := sk.find_bone(bone)
		if i < 0 or absf(degrees) < 0.01:
			return
		var up := _above(sk, i)
		var model := Basis(Vector3.RIGHT, deg_to_rad(degrees)) * sk.get_bone_global_pose(i).basis.orthonormalized()
		sk.set_bone_pose_rotation(i, (up.inverse() * model).get_rotation_quaternion())

	## Turn a bone about an axis of the body.
	func _turn(sk: Skeleton3D, bone: String, axis: Vector3, degrees: float) -> void:
		var i := sk.find_bone(bone)
		if i >= 0:
			var model := Basis(axis, deg_to_rad(degrees)) * sk.get_bone_global_pose(i).basis.orthonormalized()
			sk.set_bone_pose_rotation(i, (_above(sk, i).inverse() * model).get_rotation_quaternion())

	func _aim(sk: Skeleton3D, bone: String, child: String, dir: Vector3, weight: float) -> void:
		var i := sk.find_bone(bone)
		var c := sk.find_bone(child)
		if i < 0 or c < 0 or weight < 0.01:
			return
		var now := sk.get_bone_global_pose(i)
		var from := (sk.get_bone_global_pose(c).origin - now.origin).normalized()
		var model := Basis(Quaternion(from, dir.normalized())) * now.basis.orthonormalized()
		var want := (_above(sk, i).inverse() * model).get_rotation_quaternion()
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(want, weight))

	func _above(sk: Skeleton3D, i: int) -> Basis:
		var parent := sk.get_bone_parent(i)
		return Basis.IDENTITY if parent < 0 else sk.get_bone_global_pose(parent).basis.orthonormalized()


var hands := Hands.new()


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func build() -> void:
	add_child(_throne)
	_throne.scale = Vector3.ONE * THRONE_SIZE
	if ResourceLoader.exists(THRONE):
		var made := (load(THRONE) as PackedScene).instantiate() as Node3D
		_throne.add_child(made)
		_dim(made)
		for side: String in ["L", "R"]:
			var fan := made.find_child("fan_" + side, true, false) as Node3D
			if fan:
				_fans.append(fan)
	body = Humanoid.create("boss", 7)
	body.scale = Vector3.ONE * SIZE
	body.position = Vector3(0, 0.14, 0.24) # clear of the back rest: a lens this close sees his hair go into it
	add_child(body)
	if body.skeleton:
		seat = SeatT.new()
		body.skeleton.add_child(seat)
		body.skeleton.add_child(hands)
	add_child(horns)
	horns.position = HORNS_AT
	for s: float in [-1.0, 1.0]:
		var half := Node3D.new()
		if s > 0.0: # sawn through where it will break: the root stays on the throne
			horns.add_child(_horn(s, 0.0, BREAK_AT))
			half.add_child(_horn(s, BREAK_AT, 1.0))
		else:
			half.add_child(_horn(s, 0.0, 1.0))
		horns.add_child(half)
		halves.append(half)
	horns.add_child(_chips)


## Sit by a captured move ("sit_lounge", "sit_elbows", "sit_what" ...). False without the bought moves: then he sits as seat.gd has it.
func sit(way: String, blend: float = 0.01, at: float = 0.0) -> bool:
	if seat == null:
		return false
	var real := Moves.play(body, way, {"at": at, "blend": blend, "stay": true})
	seat.influence = 0.0 if real else 1.0
	return real


## His head as he sits. `rest` when nobody has drawn him yet.
func head() -> Vector3:
	if hands.head.is_finite():
		return global_transform * _head_at
	return global_transform * Vector3(0, 2.75, 0.2)


## 0 shut, 1 as far as the gold goes.
func open_jaw(open: float) -> void:
	if body and body.has_method("set_jaw"):
		body.call("set_jaw", open)


func face(gaze: Vector2, lids: float = 0.0, brows: Vector2 = Vector2.ZERO, mouth: float = 0.0) -> void:
	Stunt.show_face(body, gaze, lids, brows, mouth)


func expect_head(at: Vector3) -> void:
	_head_at = at
	hands.fresh = false


var _head_at := Vector3(0, 2.75, 0.2)


## His V is made to be seen from the far side of an arena; from three metres it eats the picture.
func _dim(made: Node) -> void:
	for n: Node in made.find_children("*", "MeshInstance3D", true, false):
		var mesh := n as MeshInstance3D
		for i in mesh.mesh.get_surface_count():
			var m := mesh.get_active_material(i) as BaseMaterial3D
			if m and m.emission_enabled:
				var mine := m.duplicate() as BaseMaterial3D
				mine.emission_energy_multiplier *= 0.4
				mesh.set_surface_override_material(i, mine)


## The top of the horns at s = -1..1 along his shoulders, in `horns` space.
static func curve(s: float) -> Vector3:
	return Vector3(s * SPAN, RISE * pow(absf(s), 2.6) + _thick(absf(s)), 0.0)


static func _thick(a: float) -> float:
	return lerpf(0.13, 0.022, pow(a, 1.3))


## How far the break runs out along the horn at this place around it, in metres: the same on both faces, so whole it is whole.
static func _jag(w: float) -> float:
	return 0.034 * sin(w * 3.0 + 0.7) + 0.026 * sin(w * 7.0) * cos(w * 2.0 + 1.1)


func _horn(side: float, from: float, to: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := 24
	var at := PackedFloat32Array()
	for i in 35:
		var a := i / 34.0
		if (a > from + 0.03 or from == 0.0) and (a < to - 0.03 or to == 1.0):
			at.append(a)
	if from > 0.0:
		at.insert(0, from)
	if to < 1.0:
		at.append(to)
	for a in at:
		var mid := Vector3(side * a * SPAN, RISE * pow(a, 2.6), 0.0)
		var ahead := Vector3(side * SPAN, RISE * 2.6 * pow(maxf(a, 0.001), 1.6), 0.0).normalized()
		var up := Vector3(0, 0, 1).cross(ahead).normalized() * side
		var r := _thick(a) * (1.0 + (0.22 if roundi(a * 34.0) % 6 == 0 and a < 0.4 else 0.0)) # turned rings near the root
		var torn := a == BREAK_AT and (from > 0.0 or to < 1.0)
		for j in around + 1:
			var w := TAU * j / around
			var out := up * cos(w) + Vector3(0, 0, 1) * sin(w)
			st.set_normal(out)
			st.set_uv(Vector2(float(j) / around, a * 5.0))
			st.add_vertex(mid + out * r + (ahead * _jag(w) if torn else Vector3.ZERO))
	for i in at.size() - 1:
		for j in around:
			var a0 := i * (around + 1) + j
			var b0 := a0 + around + 1
			for k: int in ([a0, b0, a0 + 1, a0 + 1, b0, b0 + 1] if side > 0.0 else [a0, a0 + 1, b0, a0 + 1, b0 + 1, b0]):
				st.add_index(k)
	var mesh := MeshInstance3D.new()
	mesh.mesh = st.commit()
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.66, 0.24)
	gold.metallic = 1.0
	gold.roughness = 0.34
	gold.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = Plain.tidy(gold)
	if from > 0.0:
		_loose = gold
	if from > 0.0 or to < 1.0:
		mesh.add_child(_torn(side))
	return mesh


## The torn face of the break: bright raw metal, hot for a moment. Out of sight while the horn is whole.
func _torn(side: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mid := Vector3(side * BREAK_AT * SPAN, RISE * pow(BREAK_AT, 2.6), 0.0)
	var ahead := Vector3(side * SPAN, RISE * 2.6 * pow(BREAK_AT, 1.6), 0.0).normalized()
	var up := Vector3(0, 0, 1).cross(ahead).normalized() * side
	var ring := PackedVector3Array()
	for j in 25:
		var w := TAU * j / 24.0
		ring.append(mid + (up * cos(w) + Vector3(0, 0, 1) * sin(w)) * _thick(BREAK_AT) * 0.98 + ahead * _jag(w))
	for j in 24:
		for v: Vector3 in [mid - ahead * 0.03, ring[j], ring[j + 1]]:
			st.set_normal(ahead)
			st.add_vertex(v)
	var out := MeshInstance3D.new()
	out.mesh = st.commit()
	out.material_override = _raw
	return out


var _raw := _raw_gold()
var _loose: StandardMaterial3D ## the gold of the end that comes off
var _chips := _splinters()
var _fly: Array = [] ## of every splinter: [velocity, axis, turns a second, size]


static func _raw_gold() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.78, 0.42)
	m.metallic = 0.6
	m.roughness = 0.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = Color(1.0, 0.42, 0.1)
	m.emission_energy_multiplier = 0.0
	return Plain.tidy(m)


func _splinters() -> MultiMeshInstance3D:
	var shard := PrismMesh.new()
	shard.size = Vector3(0.05, 0.13, 0.02)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = shard
	many.instance_count = 18
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = _raw
	node.visible = false
	node.custom_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
	return node


func _scatter() -> void:
	if _fly.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = 2089
		for i in _chips.multimesh.instance_count:
			_fly.append([Vector3(rng.randf_range(-1.2, 2.2), rng.randf_range(0.6, 3.6), rng.randf_range(-2.4, 0.8)), Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized(), rng.randf_range(4.0, 14.0), rng.randf_range(0.4, 1.3)])
	_chips.visible = lost > 0.0 and lost < 1.4
	for i in _fly.size():
		var f: Array = _fly[i]
		var size: float = f[3] * (1.0 - smoothstep(0.9, 1.4, lost))
		_chips.multimesh.set_instance_transform(i, Transform3D(Basis(f[1], lost * float(f[2])).scaled(Vector3.ONE * maxf(size, 0.001)), curve(BREAK_AT) + (f[0] as Vector3) * lost + Vector3(0, -2.6 * lost * lost, 0)))


var bent := 0.0 ## 0..1: how far the end hangs under his weight before it goes
const BENDS := 11.0 ## degrees


func bend(k: float) -> void:
	bent = k
	halves[BREAKS].transform = _hang()


## The loose end turned about the break.
func _hang() -> Transform3D:
	var mid := curve(BREAK_AT)
	var turn := Basis(Vector3.BACK, -deg_to_rad(BENDS * bent))
	return Transform3D(turn, mid - turn * mid)


## The top of the horns in the world, s = -1..1, where they are now.
func top(s: float) -> Vector3:
	return horns.global_transform * ((_hang() * curve(s)) if s > BREAK_AT else curve(s))


## The middle of the end that came off.
func loose_at() -> Vector3:
	return halves[BREAKS].global_transform * curve(0.72)


## `own`: light of its own, or it is lost against the night. `dim`: up close in his lap it would burn out.
func _gild(own: float, dim: float) -> void:
	_loose.albedo_color = Color(0.95, 0.66, 0.24) * dim
	_loose.emission = Color(1.0, 0.5, 0.12)
	_loose.emission_energy_multiplier = own


func broken_at() -> Vector3:
	return horns.global_transform * curve(BREAK_AT)


const BREAKS := 1 ## the horn he leaves by: his left
const BREAK_AT := 0.44 ## share of its length that stays on the throne
const LAP := Transform3D(Basis(Vector3(0.975, -0.2, -0.1), Vector3(0.2, 0.98, 0.0), Vector3(0.1, 0.0, 0.995)), Vector3(-2.0, 1.62, -0.74)) ## where it comes to rest


## The horn he pops off goes with him, end over end.
func snap() -> void:
	lost = 0.0001
	bent = 1.0


## It comes down on his thighs `t` seconds after the cut, `hits` seconds in, bounces once and stays.
func fall_in_lap(t: float, hits: float) -> void:
	var half := halves[BREAKS]
	if half.get_parent() != self:
		half.reparent(self, false)
	_raw.emission_energy_multiplier = 0.5
	_gild(0.0, 0.5)
	var c := curve(0.72) # it turns about its own middle
	var rest := LAP * c
	var turn := LAP.basis
	if t < hits:
		var left := hits - t
		turn = turn * Basis(Vector3.BACK, 4.4 * left) * Basis(Vector3.RIGHT, 1.6 * left)
		rest += Vector3(0.4 * left, 2.0 * left + 6.0 * left * left, 0.0)
	else:
		var s := t - hits
		turn = turn * Basis(Vector3.BACK, 0.16 * sin(s * 12.0) * exp(-s * 4.0))
		rest.y += 0.24 * absf(sin(s * 10.5)) * exp(-s * 4.5)
	half.transform = Transform3D(turn, rest - turn * c)


func whole() -> void:
	lost = 0.0
	bent = 0.0
	_chips.visible = false
	_raw.emission_energy_multiplier = 0.0
	_gild(0.0, 1.0)
	hands.hold = 0.0
	open_jaw(0.0)
	for half in halves:
		if half.get_parent() != horns:
			half.reparent(horns, false)
		half.transform = Transform3D.IDENTITY


func advance(dt: float) -> void:
	_t += dt
	if hands.head.is_finite() and hands.fresh:
		hands.fresh = false
		_head_at = hands.seen
	for i in _fans.size():
		_fans[i].rotate_object_local(Vector3.BACK, dt * 9.0 * (1.0 if i == 0 else -1.0))
	if lost > 0.0:
		lost += dt
		# it whips up as he leaves it and hangs turning over the throne, on its way to his lap
		var k := lost
		var c := curve(0.72)
		var turn := Basis(Vector3.BACK, -deg_to_rad(BENDS) + 5.4 * k) * Basis(Vector3.RIGHT, 1.1 * k)
		halves[BREAKS].transform = Transform3D(turn, _hang() * c + Vector3(-0.25 * k, 3.9 * k - 2.1 * k * k, -0.5 * k) - turn * c)
		_raw.emission_energy_multiplier = 7.0 * exp(-k * 1.3)
		_gild(0.7 * smoothstep(0.1, 0.35, k), 1.0)
		_scatter()
