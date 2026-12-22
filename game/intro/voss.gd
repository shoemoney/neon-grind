extends Node3D
## Baron Voss for the camera: the same body, throne and way of sitting as in the fight, and nothing of the fight.
## On the back of the throne he has had a pair of gold longhorns put up. They do not survive the film.

const SeatT := preload("res://ai/seat.gd")
const THRONE := "res://assets/models/throne.glb"
const SIZE := 2.15 ## as in ai/boss.gd
const THRONE_SIZE := 1.25
const SPAN := 2.75 ## metres from the middle to a tip
const RISE := 0.8
const HORNS_AT := Vector3(0, 3.72, 0.78)

var body: Humanoid
var seat: SkeletonModifier3D
var horns := Node3D.new()
var halves: Array[Node3D] = [] ## the one on his right (local -x), then his left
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
	var duck := 0.0
	var look_down := 0.0
	var face := 0.0 ## 1: the head points straight ahead whatever the clip does with it
	var seen := Vector3.ZERO ## the same, from the throne
	var fresh := false
	var head := Vector3.INF ## where it ended up, in the world: seated, which the skeleton does not tell anybody else

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null:
			return
		for side: Array in [["R", 1.0], ["L", -1.0]]:
			var on := maxf(hold, rest_r if side[0] == "R" else 0.0)
			_aim(sk, "upper_arm." + side[0], "forearm." + side[0], Vector3(0.5 * side[1], -0.84, -0.12), on)
			_aim(sk, "forearm." + side[0], "hand." + side[0], Vector3(0.02 * side[1], -0.16, -1.0), on)
		_tilt(sk, "spine", -26.0 * duck)
		_tilt(sk, "chest", -24.0 * duck)
		_tilt(sk, "neck", -16.0 * duck - 20.0 * look_down)
		_tilt(sk, "head", -10.0 * duck - 26.0 * look_down)
		var h := sk.find_bone("head")
		if face > 0.0:
			var ahead := Basis(Vector3.UP, deg_to_rad(gaze.x)) * Basis(Vector3.RIGHT, deg_to_rad(-38.0 * look_down + 3.0 + gaze.y)) * sk.get_bone_global_rest(h).basis.orthonormalized()
			sk.set_bone_pose_rotation(h, sk.get_bone_pose_rotation(h).slerp((_above(sk, h).inverse() * ahead).get_rotation_quaternion(), face))
		head = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head")).origin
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
		half.add_child(_horn(s))
		horns.add_child(half)
		halves.append(half)


## His head as he sits. `rest` when nobody has drawn him yet.
func head() -> Vector3:
	if hands.head.is_finite():
		return global_transform * _head_at
	return global_transform * Vector3(0, 2.75, 0.2)


## 0 shut, 1 as far as the gold goes.
func open_jaw(open: float) -> void:
	if body and body.has_method("set_jaw"):
		body.call("set_jaw", open)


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


func _horn(side: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 34
	var around := 16
	for i in rings + 1:
		var a := float(i) / rings
		var mid := Vector3(side * a * SPAN, RISE * pow(a, 2.6), 0.0)
		var ahead := Vector3(side * SPAN, RISE * 2.6 * pow(maxf(a, 0.001), 1.6), 0.0).normalized()
		var up := Vector3(0, 0, 1).cross(ahead).normalized() * side
		var r := _thick(a) * (1.0 + (0.22 if i % 6 == 0 and a < 0.4 else 0.0)) # turned rings near the root
		for j in around + 1:
			var w := TAU * j / around
			var out := up * cos(w) + Vector3(0, 0, 1) * sin(w)
			st.set_normal(out)
			st.set_uv(Vector2(float(j) / around, a * 5.0))
			st.add_vertex(mid + out * r)
	for i in rings:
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
	mesh.material_override = gold
	return mesh


const BREAKS := 1 ## the horn he leaves by: his left
const LAP := Transform3D(Basis(Vector3(0.995, 0.02, -0.1), Vector3(-0.02, 1.0, 0.0), Vector3(0.1, 0.0, 0.995)), Vector3(-1.2, 1.42, -0.74)) ## where it comes to rest


## The horn he pops off goes with him, end over end.
func snap() -> void:
	lost = 0.0001


## It comes down on his thighs `t` seconds after the cut, `hits` seconds in, bounces once and stays.
func fall_in_lap(t: float, hits: float) -> void:
	var half := halves[BREAKS]
	if half.get_parent() != self:
		half.reparent(self, false)
	if t < hits:
		var left := hits - t
		half.transform = Transform3D(LAP.basis * Basis(Vector3.BACK, 2.6 * left) * Basis(Vector3.RIGHT, 1.6 * left), LAP.origin + Vector3(0.5 * left, 2.0 * left + 9.0 * left * left, 0.0))
	else:
		var s := t - hits
		var hop := 0.24 * absf(sin(s * 10.5)) * exp(-s * 4.5)
		half.transform = Transform3D(LAP.basis * Basis(Vector3.BACK, 0.16 * sin(s * 12.0) * exp(-s * 4.0)), LAP.origin + Vector3(0, hop, 0))


func whole() -> void:
	lost = 0.0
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
		var k := lost
		var mid := curve(0.45)
		var turn := Basis(Vector3.BACK, -k * 5.0) * Basis(Vector3.RIGHT, k * 1.7)
		halves[BREAKS].transform = Transform3D(turn, mid - turn * mid + Vector3(0.3 * k, 8.5 * k - 1.6 * k * k, -0.5 * k))
