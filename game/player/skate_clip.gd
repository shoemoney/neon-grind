class_name SkateClip
extends RefCounted
## A captured skate trick: the rider as a 60 fps MocapClip and the board beside it (tools/skate_import.py).

const STRIDE := 10 ## deck centre (3), rotation (4), flight height taken out (1), left and right foot on deck (2)
var body := MocapClip.new() ## hips are measured from the ground between the wheels, not from the grip
var info: Dictionary = {}
var _board: PackedFloat32Array
static var _index: Dictionary = {} ## folder -> its index.json, read once

static func open(folder: String, id: String) -> SkateClip:
	if not _index.has(folder):
		var text := FileAccess.get_file_as_string(folder.path_join("index.json"))
		_index[folder] = JSON.parse_string(text) if not text.is_empty() else null
	var index: Variant = _index[folder]
	var path := folder.path_join(id + ".res")
	if not index is Dictionary or not index.has(id) or not ResourceLoader.exists(path):
		return null
	var clip := SkateClip.new()
	var res: Resource = load(path)
	clip.info = index[id]
	clip.body.setup(id, clip.info, res.get_meta("data"))
	clip.body.fps = clip.info.fps
	clip._board = res.get_meta("board")
	return clip

func event(key: String, fallback: float = -1.0) -> float:
	return float((info.events as Dictionary).get(key, fallback))

## Two neighbouring frames and the mix between them.
func _at(time: float) -> Vector3:
	var n := body.frames
	var t := time * body.fps
	t = fposmod(t, float(n)) if body.loop else clampf(t, 0.0, float(n - 1))
	var i := mini(int(t), n - 1)
	return Vector3(i, (i + 1) % n if body.loop else mini(i + 1, n - 1), t - i)

## Deck centre in stance axes: origin on the ground between the wheels, -z the way he travels.
func board(time: float) -> Transform3D:
	var f := _at(time)
	var a := int(f.x) * STRIDE
	var b := int(f.y) * STRIDE
	var d := _board
	var q := Quaternion(d[a + 3], d[a + 4], d[a + 5], d[a + 6]).normalized().slerp(
			Quaternion(d[b + 3], d[b + 4], d[b + 5], d[b + 6]).normalized(), f.z)
	return Transform3D(Basis(q), Vector3(d[a], d[a + 1], d[a + 2]).lerp(Vector3(d[b], d[b + 1], d[b + 2]), f.z))

## Height of the actor's own flight at this moment. Already taken out of the rider and the board.
func lift(time: float) -> float:
	var f := _at(time)
	return lerpf(_board[int(f.x) * STRIDE + 7], _board[int(f.y) * STRIDE + 7], f.z)

## 0..1: that foot is standing on the deck. side 0 left, 1 right.
func contact(time: float, side: int) -> float:
	var f := _at(time)
	return lerpf(_board[int(f.x) * STRIDE + 8 + side], _board[int(f.y) * STRIDE + 8 + side], f.z)

## Clip time for our own air time: `rise` is velocity.y over its value at the pop (1 at the pop, 0 at the top,
## negative on the way down). While a flip runs its own clock leads: `flip` is 0..1 from start to catch.
func air_time(rise: float, flip: float = -1.0) -> float:
	var pop := event("pop", 0.0)
	var land := event("land", event("lock", info.length))
	var peak := event("peak", (pop + land) * 0.5)
	var free := lerpf(pop, peak, 1.0 - minf(rise, 1.0)) if rise > 0.0 else lerpf(peak, land, minf(-rise, 1.0))
	if flip < 0.0 or event("flip_start") < 0.0:
		return free
	var caught := event("catch", land)
	return lerpf(event("flip_start"), caught, flip) if flip < 1.0 else maxf(free, caught)

## The same trick run toward the other end of the board: a nollie heelflip becomes a popped one. The lead foot,
## the way he faces and the flip stay; a shove or a body turn goes the other way round.
func reversed() -> SkateClip:
	var m := mirrored()
	m.info = info.duplicate(true)
	m.body.events = info.events
	m.info.shove = -float(info.shove)
	m.info.body = -float(info.body)
	var half := Quaternion(Vector3.UP, PI)
	var rest := Vector3(0.0, 0.866, 0.018) ## hips joint, tools/mocap.py REST[0]
	for i in m.body._q.size():
		m.body._q[i] = half * m.body._q[i]
	for f in m.body.frames:
		m.body._hips[f] = half * (m.body._hips[f] + rest) - rest
		m.body._root[f] = half * m.body._root[f]
		var i := f * STRIDE
		for k: int in [0, 2, 3, 5]: # position turns; the board's own ends swap names, so x and z of its turn flip
			m._board[i + k] = -m._board[i + k]
	return m

func mirrored() -> SkateClip:
	var m := SkateClip.new()
	m.info = info.duplicate(true)
	for key: String in ["flip", "shove", "body"]:
		m.info[key] = -float(info[key])
	m.info.stance = "goofy" if info.stance == "regular" else "regular"
	m.body = body.mirrored()
	m.body.fps = body.fps
	m.info.events = m.body.events
	m._board = _board.duplicate()
	for i in range(0, _board.size(), STRIDE):
		for k: int in [0, 4, 5]:
			m._board[i + k] = -_board[i + k]
		m._board[i + 8] = _board[i + 9]
		m._board[i + 9] = _board[i + 8]
	return m
