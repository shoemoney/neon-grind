extends Node
## Signs seen again in standing water. The screen can only mirror what is on it, and the sky map only a blur; so the
## eight signs that matter most from here are handed to every wet floor, which works out where each one's mirror image
## lies for this eye (sign_streaks in wet.gdshaderinc). It slides over the puddles as he rides.

const SLOTS := 8
const RANGE := 130.0

static var _image: Image
static var _tex: ImageTexture

var signs: Array = [] ## [middle, colour, size in metres]
var _on: PackedInt32Array = []
var _level: PackedFloat32Array = []
var _keep: Array[bool] = []
var _wait := 0.0

## Row 0: middle and size (0 = empty slot). Row 1: light. One picture shared by all wet materials.
static func texture() -> ImageTexture:
	if _tex == null:
		_image = Image.create_empty(SLOTS, 2, false, Image.FORMAT_RGBAF)
		_tex = ImageTexture.create_from_image(_image)
	return _tex

func _ready() -> void:
	add_to_group("look_mirror")
	texture()
	for i in SLOTS:
		_on.append(-1)
		_level.append(0.0)
		_keep.append(false)

func adopt(list: Array) -> void:
	signs = list
	for i in SLOTS:
		_on[i] = -1
		_level[i] = 0.0

## The best signs for this eye: big, near, not behind it, their mirror image in the street close by (a low sign far off
## shows only in the puddles at its own foot), and each only once.
static func pick(list: Array, eye: Vector3, ahead: Vector3, count: int) -> PackedInt32Array:
	var scored: Array = []
	for i in list.size():
		var to: Vector3 = (list[i][0] as Vector3) - eye
		var d := to.length()
		if d > RANGE or d < 1.0 or to.dot(ahead) / d < -0.1:
			continue
		var up := maxf(eye.y, 0.5)
		var lies := d * up / (up + maxf((list[i][0] as Vector3).y, 0.0)) # how far off its image lies in level ground
		scored.append([float(list[i][2]) / maxf(d, 5.0) * (1.0 - 0.75 * smoothstep(8.0, 25.0, lies)), i])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: PackedInt32Array = []
	for s: Array in scored:
		var at: Vector3 = list[s[1]][0]
		var apart := maxf(4.0, at.distance_to(eye) * 0.12)
		if Array(out).any(func(i: int) -> bool: return (list[i][0] as Vector3).distance_to(at) < apart):
			continue
		out.append(s[1])
		if out.size() >= count:
			break
	return out

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or signs.is_empty():
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.2
		var stay := pick(signs, cam.global_position, -cam.global_basis.z, SLOTS + 3)
		var want := stay.slice(0, SLOTS)
		for i in SLOTS:
			_keep[i] = _on[i] >= 0 and stay.has(_on[i])
			var at := want.find(_on[i])
			if at >= 0:
				want.remove_at(at)
		for i in SLOTS:
			if not _keep[i] and _level[i] <= 0.0 and not want.is_empty(): # a slot changes hands in the dark
				_on[i] = want[0]
				want.remove_at(0)
				_keep[i] = true
	var changed := false
	for i in SLOTS:
		var level := move_toward(_level[i], 1.0 if _keep[i] else 0.0, delta * 3.0)
		if level != _level[i]:
			changed = true
			_level[i] = level
			var s: Array = signs[_on[i]] if _on[i] >= 0 and _on[i] < signs.size() else [Vector3.ZERO, Color.BLACK, 0.0]
			var p: Vector3 = s[0]
			var c: Color = s[1]
			_image.set_pixel(i, 0, Color(p.x, p.y, p.z, float(s[2]) if level > 0.0 else 0.0))
			_image.set_pixel(i, 1, Color(c.r * level, c.g * level, c.b * level))
	if changed:
		_tex.update(_image)

## Colour and direction of the neon around a point: [colour, direction to it, strength 0..1].
func around(at: Vector3) -> Array:
	var sum := Vector3.ZERO
	var way := Vector3.ZERO
	var total := 0.0
	for i in SLOTS:
		if _on[i] < 0 or _on[i] >= signs.size() or _level[i] <= 0.0:
			continue
		var s: Array = signs[_on[i]]
		var to: Vector3 = (s[0] as Vector3) - at
		var c: Color = s[1]
		var w := _level[i] * float(s[2]) / maxf(to.length_squared(), 9.0)
		sum += Vector3(c.r, c.g, c.b) * w
		way += to.normalized() * w
		total += w
	if total <= 0.0:
		return [Color.WHITE, Vector3.UP, 0.0]
	sum /= total
	return [Color(sum.x, sum.y, sum.z), way.normalized() if way.length() > 0.001 else Vector3.UP, clampf(total * 25.0, 0.0, 1.0)]
