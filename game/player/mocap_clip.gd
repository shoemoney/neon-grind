class_name MocapClip
extends RefCounted
## One mocap clip at 30 fps. Quaternions are each bone's model-space rotation from the canonical stance.

const BONE_COUNT := 17
const STRIDE := 74 ## floats per frame: 17 quats, hips offset, root speed
## contract order: hips spine chest neck head arm.L(3) arm.R(3) leg.L(3) leg.R(3)
const MIRROR: PackedInt32Array = [0, 1, 2, 3, 4, 8, 9, 10, 5, 6, 7, 14, 15, 16, 11, 12, 13]

var id := ""
var length := 0.0
var loop := false
var events: Dictionary = {}
var fps := 30.0
var frames := 0
var authored := false
var _q: Array[Quaternion] = []
var _hips := PackedVector3Array()
var _root := PackedVector3Array()


func setup(clip_id: String, info: Dictionary, data: PackedFloat32Array) -> void:
	id = clip_id
	length = info.length
	loop = info.loop
	events = info.events
	authored = info.get("authored", false)
	frames = data.size() / STRIDE
	_q.resize(frames * BONE_COUNT)
	_hips.resize(frames)
	_root.resize(frames)
	for f in frames:
		var o := f * STRIDE
		for b in BONE_COUNT:
			var k := o + b * 4
			_q[f * BONE_COUNT + b] = Quaternion(data[k], data[k + 1], data[k + 2], data[k + 3]).normalized()
		_hips[f] = Vector3(data[o + 68], data[o + 69], data[o + 70])
		_root[f] = Vector3(data[o + 71], data[o + 72], data[o + 73])


func mirrored() -> MocapClip:
	var m := MocapClip.new()
	m.id = id + "_m"
	m.length = length
	m.loop = loop
	m.fps = fps
	m.frames = frames
	m.authored = authored
	for key: String in events:
		var name := key
		if key.ends_with("_l"):
			name = key.left(-2) + "_r"
		elif key.ends_with("_r"):
			name = key.left(-2) + "_l"
		m.events[name] = events[key]
	m._q.resize(_q.size())
	m._hips = _hips.duplicate()
	m._root = _root.duplicate()
	for f in frames:
		for b in BONE_COUNT:
			var q := _q[f * BONE_COUNT + MIRROR[b]]
			m._q[f * BONE_COUNT + b] = Quaternion(q.x, -q.y, -q.z, q.w)
		m._hips[f].x = -m._hips[f].x
		m._root[f].x = -m._root[f].x
	return m


## Fills `out` (17 entries, contract bone order) and returns the hips offset in metres for a 1.8 m body.
func sample(time: float, out: Array[Quaternion]) -> Vector3:
	if out.size() != BONE_COUNT:
		out.resize(BONE_COUNT)
	var t := time * fps
	if loop:
		t = fposmod(t, float(frames))
	else:
		t = clampf(t, 0.0, float(frames - 1))
	var i := mini(int(t), frames - 1)
	var j := i + 1
	if j >= frames:
		j = 0 if loop else i
	var w := t - float(i)
	var a := i * BONE_COUNT
	var c := j * BONE_COUNT
	for b in BONE_COUNT:
		out[b] = _q[a + b].slerp(_q[c + b], w)
	return _hips[i].lerp(_hips[j], w)


## Root motion removed from the clip, in model space, metres per second.
func root_speed(time: float) -> Vector3:
	var t := time * fps
	t = fposmod(t, float(frames)) if loop else clampf(t, 0.0, float(frames - 1))
	return _root[mini(int(t), frames - 1)]
