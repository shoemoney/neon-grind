class_name Brolly
extends BoneAttachment3D
## An open umbrella in somebody's left hand. The arm is held up for it by Humanoid (see hold()), the shaft
## stands nearly upright whatever the wrist does, and the canopy sits over the head. At thirty metres in the
## rain it is the first thing you see of a person.

const RIBS := 8
const RADIUS := 0.56
const SHAFT := 0.88 ## hand to canopy
const COLOURS: PackedColorArray = [Color("c4382f"), Color("e2dccd"), Color("e0a32e"), Color("2f8f94"), Color("23262e"), Color("8b5fb0")]

static var _meshes: Dictionary = {}

var _who: Humanoid
var _body: MeshInstance3D
var _hand := -1
var _sway := Vector3.UP


static func give(who: Humanoid, look: int) -> Brolly:
	var b := Brolly.new()
	b.name = "Brolly"
	b.bone_name = "hand.L"
	b._who = who
	b._hand = who.skeleton.find_bone("hand.L")
	who.skeleton.add_child(b)
	b._body = MeshInstance3D.new()
	b._body.mesh = _build(absi(look) % COLOURS.size())
	b.add_child(b._body)
	b.aim(1.0)
	return b


## Where the hand holding it wants to be, model space: in front of the shoulder, elbow down.
static func hold(who: Humanoid) -> Vector3:
	var k := who.height / 1.8
	return who.solved(2) + Vector3(-0.17, 0.06, -0.24) * k


func body() -> MeshInstance3D:
	return _body


func _process(delta: float) -> void:
	if is_visible_in_tree():
		aim(minf(delta * 7.0, 1.0))


func aim(ease_in: float) -> void:
	if not is_inside_tree():
		return
	var side := _who.global_basis.orthonormalized()
	# leaning back over the head and to the middle, a little late when he turns or stops
	var want := (side * Vector3(0.22, 1.0, 0.2)).normalized()
	_sway = _sway.lerp(want, ease_in).normalized()
	var x := _sway.cross(side.z).normalized()
	# from the skeleton itself: the attachment node follows a frame later
	var hand := _who.skeleton.global_transform * _who.skeleton.get_bone_global_pose(_hand)
	var palm := hand.origin + hand.basis.y.normalized() * 0.075 * _who.height / 1.8
	_body.global_transform = Transform3D(Basis(x, _sway, x.cross(_sway)), palm)


static func _build(which: int) -> ArrayMesh:
	if _meshes.has(which):
		return _meshes[which]
	var cloth: Color = COLOURS[which]
	var m := Outfit.Maker.new()
	# eight panels, sagging between the ribs and scalloped at the edge
	var rows: Array = []
	for r in 6:
		var t := r / 5.0
		var row := PackedVector3Array()
		for k in RIBS * 4:
			var u := TAU * k / (RIBS * 4.0)
			var slack := absf(sin(u * RIBS * 0.5))
			var out := RADIUS * t * (1.0 - 0.06 * slack * t)
			row.append(Vector3(cos(u) * out, SHAFT - 0.21 * t * t - 0.012 * slack * t, sin(u) * out))
		rows.append(row)
	rows.reverse() # so that it faces up
	m.loft(Outfit.CLOTH, cloth, rows, true)
	# a pale hem catches the lamps, and draws the edge against a dark street
	var hem: Array = [rows[0], (rows[0] as PackedVector3Array).duplicate()]
	for k in (hem[1] as PackedVector3Array).size():
		hem[1][k] += Vector3(hem[1][k].x, 0, hem[1][k].z).normalized() * -0.002 + Vector3.DOWN * 0.022
	m.loft(Outfit.CLOTH, cloth.lerp(Color("f4f0e6"), 0.75) if which != 1 else Color("b8323a"), hem, true)
	for k in RIBS:
		var u := TAU * k / RIBS
		var rib := PackedVector3Array()
		for r in 4:
			var t := r / 3.0
			rib.append(Vector3(cos(u) * RADIUS * t, SHAFT - 0.21 * t * t - 0.006, sin(u) * RADIUS * t))
		m.tube(Outfit.METAL, Color("8c9099"), rib, 0.0032, 0.0024, 4, false)
	m.tube(Outfit.METAL, Color("9a9ea8"), PackedVector3Array([Vector3(0, -0.07, 0), Vector3(0, SHAFT + 0.05, 0)]), 0.006, 0.005, 6)
	m.tube(Outfit.CLOTH, Color("1a1a1f"), PackedVector3Array([Vector3(0, -0.12, 0), Vector3(0, 0.05, 0)]), 0.015, 0.013, 8)
	var mesh := m.done()
	_meshes[which] = mesh
	return mesh
