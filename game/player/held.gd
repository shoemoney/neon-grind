class_name Held
extends BoneAttachment3D
## What some people on the pavement carry in the right hand: popcorn, a sign, a glow stick. Bought (tools/people_props.py), so
## there may be nothing to give: then give() answers null and the hand stays empty.

const Characters := preload("res://look/characters.gd")
const DIR := "res://assets/people_bought/props/"
const KINDS: PackedStringArray = ["popcorn", "star", "stick", "popcorn", "heart", "stick"]

static var _meshes: Dictionary = {}

var what := ""
var _who: Humanoid
var _body: MeshInstance3D
var _up := Vector3.UP


static func mesh(name_: String) -> Mesh:
	if not _meshes.has(name_):
		var path := DIR + name_ + ".res"
		var m: Mesh = load(path) if People.ready() and ResourceLoader.exists(path) else null
		if m:
			# finished before it is first shown: look/ dressed the first one in play, and the new shader text stopped the game for 60 ms
			Characters.wear(m.surface_get_material(0) as StandardMaterial3D, "")
		_meshes[name_] = m
	return _meshes[name_]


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
	return h


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var along := global_basis.y.normalized() # wrist to fingers
	var ahead := -_who.global_basis.z.normalized()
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
