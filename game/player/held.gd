class_name Held
extends BoneAttachment3D
## What some people on the pavement carry in the right hand: popcorn, a sign, a glow stick. And what an audience brings
## (FAN_KINDS): a megaphone, which goes to the mouth while he cheers, two flags and thunder sticks, one in each hand.
## Bought (tools/people_props.py), so there may be nothing to give: then give() answers null and the hand stays empty.

const Characters := preload("res://look/characters.gd")
const DIR := "res://assets/people_bought/props/"
const KINDS: PackedStringArray = ["popcorn", "star", "stick", "popcorn", "heart", "stick"]
const FAN_KINDS: PackedStringArray = ["megaphone", "flag", "bigflag", "sticks"]
const PALM := 0.085 ## from the wrist to the middle of the fist
const EMBLEM := "res://assets/tex/logo.png" ## what the flags show: the same one as on his jacket
const CLOTH := Rect2(0.0954, 0.2183, 0.7275, 0.5395) ## where the flag's sheet lies on its picture
const DARK := Color(0.085, 0.095, 0.125)
const BUTT := 0.66 ## of the big flag's pole under the fist: it must not go into the floor

static var _meshes: Dictionary = {}

var what := ""
var _who: Humanoid
var _body: MeshInstance3D
var _up := Vector3.UP
var _other: MeshInstance3D ## the second thunder stick
var _arm: MouthArm ## lifts the megaphone
var _time := 0.0


static func mesh(name_: String) -> Mesh:
	if not _meshes.has(name_):
		var path := DIR + name_ + ".res"
		var m: Mesh = load(path) if People.ready() and ResourceLoader.exists(path) else null
		if m and name_ in ["flag", "bigflag"] and ResourceLoader.exists(EMBLEM):
			m = _fly(m as ArrayMesh)
		elif m:
			# finished before it is first shown: look/ dressed the first one in play, and the new shader text stopped the game for 60 ms
			Characters.wear(m.surface_get_material(0) as StandardMaterial3D, "")
		_meshes[name_] = m
	return _meshes[name_]


## The bought flags come blank and shine by themselves. This is a copy with our emblem on dark cloth, lit like everything else;
## it reads right from both sides.
static func _fly(bought: ArrayMesh) -> Mesh:
	var was := bought.surface_get_material(0) as StandardMaterial3D
	var sheet := was.albedo_texture.get_image()
	sheet.decompress()
	sheet.convert(Image.FORMAT_RGBA8)
	sheet.resize(512, 512, Image.INTERPOLATE_NEAREST)
	var cloth := Rect2i(Rect2(CLOTH.position * 512.0, CLOTH.size * 512.0)).grow(3)
	sheet.fill_rect(cloth, DARK)
	var mark := (load(EMBLEM) as Texture2D).get_image()
	mark.decompress()
	mark.convert(Image.FORMAT_RGBA8)
	var side := int(cloth.size.y * 0.9)
	mark.resize(side, side, Image.INTERPOLATE_LANCZOS)
	sheet.blend_rect(mark, Rect2i(0, 0, side, side), cloth.position + (cloth.size - Vector2i(side, side)) / 2)
	sheet.generate_mipmaps()
	# one bought sheet, seen from both sides, would read backwards from one of them: it gets a second one behind it
	var arrays := bought.surface_get_arrays(0)
	var made := SurfaceTool.new()
	made.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var facing: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for turned in [false, true]:
		for t in order.size() / 3:
			var tri := [order[t * 3], order[t * 3 + 1], order[t * 3 + 2]]
			var flat: bool = tri.all(func(i: int) -> bool: return absf(at[i].x) < 0.0005) # the sheet and its band, not the pole
			var of_cloth: bool = tri.all(func(i: int) -> bool: return CLOTH.grow(0.01).has_point(uv[i]))
			if turned:
				if not flat:
					continue
				tri.reverse()
			for i: int in tri:
				var on := uv[i]
				if turned and of_cloth:
					on.x = CLOTH.position.x + CLOTH.end.x - on.x
				made.set_uv(on)
				made.set_normal(-facing[i] if turned else facing[i])
				made.add_vertex(at[i])
	made.index()
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = ImageTexture.create_from_image(sheet)
	paint.roughness = 0.85
	var m := made.commit()
	m.surface_set_material(0, paint)
	Characters.wear(paint, "")
	paint.cull_mode = BaseMaterial3D.CULL_BACK # after wear(), which opens both faces: here each side shows its own sheet
	return m


static func give(who: Humanoid, name_: String) -> Held:
	if mesh(name_) == null or who.skeleton == null:
		return null
	var h := Held.new()
	h.name = "Held"
	h.what = name_
	h.bone_name = "hand.R"
	h._who = who
	h._body = MeshInstance3D.new()
	h._body.mesh = mesh(name_)
	h._body.visibility_range_end = 40.0
	h.add_child(h._body)
	who.skeleton.add_child(h)
	if name_ == "sticks":
		h._other = h._body.duplicate()
		h.add_child(h._other)
	elif name_ == "megaphone":
		h._arm = MouthArm.new()
		h._arm.who = who
		who.skeleton.add_child(h._arm)
	h._time = who._seed * 0.61 # no two flags wave together
	return h


func _exit_tree() -> void:
	if is_queued_for_deletion() and is_instance_valid(_arm):
		_arm.queue_free()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var along := global_basis.y.normalized() # wrist to fingers
	var ahead := -_who.global_basis.z.normalized()
	if what in FAN_KINDS:
		_fan(delta, along, ahead)
		return
	var want := Vector3.UP
	if what != "popcorn":
		# held up it stands; with the arm down it hangs beside the leg, pointing at the ground in front of him
		var high := smoothstep(0.95, 1.25, (global_position.y - _who.global_position.y) / _who.scale.y * 1.8 / _who.height)
		want = (ahead * 0.45 + Vector3.DOWN).normalized().lerp(Vector3(0.0, 1.0, 0.0) + ahead * 0.12, high)
		if want.length_squared() < 0.05:
			want = ahead
	_up = _up.lerp(want.normalized(), minf(1.0, delta * 9.0)).normalized()
	var back := -ahead # its picture is on +z, and he shows it to whoever is in front of him
	var x := _up.cross(-back)
	x = x.normalized() if x.length() > 0.1 else _who.global_basis.x.normalized()
	_body.global_transform = Transform3D(Basis(x, _up, x.cross(_up)), global_position + along * (0.085 if what != "popcorn" else 0.10) + (ahead * 0.03 if what == "popcorn" else Vector3.ZERO))


## How far up a hand is: 0 at his side or in his lap, 1 from the chest on up.
func _high(at: Vector3) -> float:
	return smoothstep(0.95, 1.25, (at.y - _who.global_position.y) / _who.scale.y * 1.8 / _who.height)


func _fan(delta: float, along: Vector3, ahead: Vector3) -> void:
	_time += delta
	var right := _who.global_basis.x.normalized()
	var at := global_position + along * PALM
	var high := _high(global_position)
	var ease_in := minf(1.0, delta * 9.0)
	match what:
		"megaphone":
			var action := _who.current_action()
			var shout := action == "cheer" or action.begins_with("move_fan_cheer") or action.begins_with("move_roar") or action.begins_with("move_wow")
			_arm.weight = move_toward(_arm.weight, 1.0 if shout else 0.0, delta * 4.0)
			var bell := (ahead + Vector3.DOWN * 0.9).normalized().slerp((ahead + Vector3.UP * 0.12).normalized(), smoothstep(0.0, 1.0, _arm.weight))
			_body.global_transform = Transform3D(Basis.looking_at(-bell, Vector3.UP), at) # the bell is on +z
		"sticks":
			var low := (ahead + Vector3.DOWN * 0.35).normalized()
			_stick(_body, at, low.slerp((Vector3.UP - right * 0.12).normalized(), high), ahead)
			var bone := _who.skeleton.find_bone("hand.L")
			var hand := _who.skeleton.global_transform * _who.skeleton.get_bone_global_pose(bone)
			_stick(_other, hand.origin + hand.basis.y.normalized() * PALM,
				low.slerp((Vector3.UP + right * 0.12).normalized(), _high(hand.origin)), ahead)
		_:
			var want: Vector3
			if what == "bigflag": # it stands, on his shoulder while the arm is down; up there it swings
				want = (Vector3.UP - ahead * 0.12 + right * 0.16).lerp(Vector3.UP + ahead * 0.12 + right * sin(_time * 3.4) * 0.45, high)
			else:
				want = (ahead * 0.8 + Vector3.DOWN * 0.6).lerp(Vector3.UP + ahead * 0.12 + right * sin(_time * 6.0) * 0.3, high)
			if want.length_squared() < 0.05:
				want = ahead
			_up = _up.lerp(want.normalized(), ease_in).normalized()
			# the cloth is on +z: out to his side, where it can be seen from the front, and never quite still
			var out := right.rotated(_up, sin(_time * 5.3) * 0.22 + sin(_time * 8.9) * 0.1)
			out = (out - _up * out.dot(_up)).normalized()
			if what == "bigflag":
				at += _up * maxf(0.0, BUTT - (at.y - _who.global_position.y))
			_body.global_transform = Transform3D(Basis(_up.cross(out), _up, out), at)


func _stick(body: MeshInstance3D, at: Vector3, up: Vector3, ahead: Vector3) -> void:
	var x := up.cross(ahead)
	x = x.normalized() if x.length() > 0.1 else _who.global_basis.x.normalized()
	body.global_transform = Transform3D(Basis(x, up, x.cross(up)), at)


## Brings the right fist under his chin, after whatever the clip does with the arm (as ai/seat.gd lays Voss into his throne).
class MouthArm extends SkeletonModifier3D:
	var who: Humanoid
	var weight := 0.0

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null or weight <= 0.001 or not is_instance_valid(who):
			return
		var upper := sk.find_bone("upper_arm.R")
		var fore := sk.find_bone("forearm.R")
		var hand := sk.find_bone("hand.R")
		var out := sk.global_transform
		var size := who.height / 1.8 * who.scale.y
		var ahead := -who.global_basis.z.normalized()
		var right := who.global_basis.x.normalized()
		var mouth := out * sk.get_bone_global_pose(sk.find_bone("head")).origin + Vector3.DOWN * 0.01 * size + ahead * 0.11 * size
		var fist := mouth + ahead * 0.12 - Vector3.UP * 0.11 + right * 0.02
		var from := out * sk.get_bone_global_pose(upper).origin
		var elbow := out * sk.get_bone_global_pose(fore).origin
		var l1 := from.distance_to(elbow)
		var l2 := elbow.distance_to(out * sk.get_bone_global_pose(hand).origin)
		var wrist := fist - (fist - from).normalized() * PALM * 0.7
		var dir := (wrist - from).normalized()
		var d := clampf(from.distance_to(wrist), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
		var pole := Vector3.DOWN + right * 0.7
		pole = (pole - dir * pole.dot(dir)).normalized()
		var bend := acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
		var knee := from + (dir * cos(bend) + pole * sin(bend)) * l1
		_aim(sk, upper, fore, knee - from)
		_aim(sk, fore, hand, from + dir * d - out * sk.get_bone_global_pose(fore).origin)

	## Swings `bone` so that it points along `dir` (world), by `weight`.
	func _aim(sk: Skeleton3D, bone: int, child: int, dir: Vector3) -> void:
		var pose := sk.get_bone_global_pose(bone)
		var now := (sk.get_bone_global_pose(child).origin - pose.origin).normalized()
		var want := (sk.global_basis.inverse() * dir).normalized()
		var basis_ := Basis(Quaternion(now, want)) * pose.basis.orthonormalized()
		var parent := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.orthonormalized()
		var local := (parent.inverse() * basis_).get_rotation_quaternion()
		sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone).slerp(local, weight))
