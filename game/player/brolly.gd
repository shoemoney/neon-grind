class_name Brolly
extends BoneAttachment3D
## An open umbrella in somebody's left hand. The arm is held up for it by Humanoid (see hold()), the shaft
## stands nearly upright whatever the wrist does, and the canopy sits over the head. At thirty metres in the
## rain it is the first thing you see of a person.

const SHAFT := 0.90 ## hand to canopy
## Three sorts: a deep one with a crook, a small one that folds, a wide one in two colours. Mostly dark, as umbrellas are.
## Ribs, radius, how far the rim hangs below the top, then the colours: [panel, every other panel].
const KINDS: Array = [
	[8, 0.50, 0.25, [["1a1b20", "1a1b20"], ["1d2a44", "1d2a44"], ["20382f", "20382f"], ["4a1f28", "4a1f28"]]],
	[6, 0.43, 0.16, [["34373f", "34373f"], ["7d2c29", "7d2c29"], ["27545a", "27545a"], ["1c1d22", "1c1d22"], ["57496e", "57496e"]]],
	[8, 0.60, 0.20, [["1c2433", "a9a598"], ["24262b", "24262b"], ["511f2c", "511f2c"], ["23262b", "9a7230"]]],
]

static var _meshes: Dictionary = {}
static var _given := 0 ## each a different one from the last

var _who: Humanoid
var _body: MeshInstance3D
var _hand := -1
var away := false ## folded up: too many of them in one street (Crowd)
var _sway := Vector3.UP
var _slant := Vector3(0.15, 1.0, 0.3)


static func give(who: Humanoid, look: int) -> Brolly:
	var b := Brolly.new()
	b.name = "Brolly"
	b.bone_name = "hand.L"
	b._who = who
	b._hand = who.skeleton.find_bone("hand.L")
	who.skeleton.add_child(b)
	b._body = MeshInstance3D.new()
	b._body.mesh = _build(_given)
	_given += 1
	# everybody carries it at an angle of his own, against the shoulder
	b._slant = Vector3(0.10 + 0.08 * fposmod(look * 0.618, 1.0), 1.0, 0.17 + 0.17 * fposmod(look * 0.382 + 0.3, 1.0))
	b.add_child(b._body)
	b.aim(1.0)
	return b


## Where the hand holding it wants to be, model space: close in front of the shoulder, elbow against the ribs.
static func hold(who: Humanoid) -> Vector3:
	var k := who.height / 1.8
	return who.solved(2) + Vector3(-0.15, 0.08, -0.20) * k


func body() -> MeshInstance3D:
	return _body


func _process(delta: float) -> void:
	if is_visible_in_tree():
		aim(minf(delta * 7.0, 1.0))


func aim(ease_in: float) -> void:
	if not is_inside_tree():
		return
	var side := _who.global_basis.orthonormalized()
	# leaning back over the head and to the middle, a little late when he turns or stops. It rocks with his breath, it goes
	# back out of the way when he looks up at something, and into the rain when he walks
	var lean := _slant + Vector3(0.03 * sin(_who._clock * 0.9 + _who._seed), 0.0, 0.035 * sin(_who._clock * 0.63 + _who._seed * 2.0))
	if _who._look_on and _who._look.y > hand_height() + 0.9:
		lean.z += 0.16
	lean.z -= 0.12 * smoothstep(0.3, 1.2, _who._speed_s)
	var want := (side * lean).normalized()
	_sway = _sway.lerp(want, ease_in).normalized()
	var x := _sway.cross(side.z).normalized()
	# from the skeleton itself: the attachment node follows a frame later
	var hand := _who.skeleton.global_transform * _who.skeleton.get_bone_global_pose(_hand)
	var palm := hand.origin + hand.basis.y.normalized() * 0.075 * _who.height / 1.8
	_body.global_transform = Transform3D(Basis(x, _sway, x.cross(_sway)), palm)


func hand_height() -> float:
	return _who.global_position.y + 1.3 * _who.height / 1.8


static func _build(look: int) -> ArrayMesh:
	var sort: int = look % KINDS.size()
	var kind: Array = KINDS[sort]
	var dye: int = (look / KINDS.size()) % (kind[3] as Array).size()
	var which := sort * 16 + dye
	if _meshes.has(which):
		return _meshes[which]
	var ribs: int = kind[0]
	var radius: float = kind[1]
	var drop: float = kind[2]
	var m := Outfit.Maker.new()
	# panels sag between the ribs and are scalloped at the edge
	const FINE := 4
	for p in ribs:
		var cloth := Color(str(kind[3][dye][p % 2]))
		var rows: Array = []
		for r in 6:
			var t := r / 5.0
			var row := PackedVector3Array()
			for k in FINE + 1:
				var u := TAU * (p + k / float(FINE)) / ribs
				var slack := sin(PI * k / FINE)
				var out := radius * t * (1.0 - 0.07 * slack * t)
				row.append(Vector3(cos(u) * out, SHAFT - drop * (0.35 * t + 0.65 * t * t) - 0.014 * slack * t, sin(u) * out))
			rows.append(row)
		rows.reverse() # so that it faces up
		m.loft(Outfit.CLOTH, cloth, rows)
		# the hem is folded over: a thin line that catches the lamps
		var hem: Array = [rows[0], (rows[0] as PackedVector3Array).duplicate()]
		for k in (hem[1] as PackedVector3Array).size():
			hem[1][k] += Vector3.DOWN * 0.012
		m.loft(Outfit.CLOTH, cloth.lerp(Color("cfcabd"), 0.3), hem)
	for k in ribs:
		var u := TAU * k / ribs
		var rib := PackedVector3Array()
		for r in 4:
			var t := r / 3.0
			rib.append(Vector3(cos(u) * radius * t, SHAFT - drop * (0.35 * t + 0.65 * t * t) - 0.006, sin(u) * radius * t))
		m.tube(Outfit.METAL, Color("8c9099"), rib, 0.0032, 0.0024, 4, false)
	m.tube(Outfit.METAL, Color("55585f") if sort == 1 else Color("2a2320"), PackedVector3Array([Vector3(0, -0.07, 0), Vector3(0, SHAFT + 0.05, 0)]), 0.006, 0.005, 6)
	var grip := PackedVector3Array([Vector3(0, 0.06, 0), Vector3(0, -0.10, 0)])
	if sort == 0: # a crook
		grip.append_array(PackedVector3Array([Vector3(0, -0.135, 0.008), Vector3(0, -0.155, 0.03), Vector3(0, -0.15, 0.056), Vector3(0, -0.125, 0.066)]))
	m.tube(Outfit.CLOTH, Color("3a2416") if sort == 0 else Color("1a1a1f"), grip, 0.013, 0.012, 8)
	var mesh := m.done()
	_meshes[which] = mesh
	return mesh
