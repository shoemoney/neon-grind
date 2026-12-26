extends RefCounted
## What the fight leaves on the floor, and keeps: two small pictures of the ring seen from above (soot, and cracks)
## that the floor shader reads. A blow stamps one of a few shapes made once; nothing is worked out per blow but the copy.

const SIZE := 384

var half: float ## metres from the middle to the edge of the pictures
var soot_tex: ImageTexture
var crack_tex: ImageTexture
var _soot: Image
var _crack: Image
var _dirty := 0
var _wait := 0.0
var _n := 0

static var _stamps: Dictionary = {} ## "kind size" -> Image


func _init(reach: float) -> void:
	half = reach
	_soot = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	_crack = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	soot_tex = ImageTexture.create_from_image(_soot)
	crack_tex = ImageTexture.create_from_image(_crack)


## `at` is metres from the middle of the ring, `radius` in metres.
func soot(at: Vector2, radius: float, strength: float = 1.0) -> void:
	_stamp(_soot, "soot", at, radius, strength)
	_dirty |= 1


func crack(at: Vector2, radius: float, strength: float = 1.0) -> void:
	_stamp(_crack, "crack", at, radius, strength)
	_dirty |= 2


## Send what was painted to the card, a few times a second at most.
func flush(delta: float) -> void:
	_wait -= delta
	if _dirty == 0 or _wait > 0.0:
		return
	_wait = 0.12
	if _dirty & 1:
		soot_tex.update(_soot)
	if _dirty & 2:
		crack_tex.update(_crack)
	_dirty = 0


func _stamp(on: Image, kind: String, at: Vector2, radius: float, strength: float) -> void:
	var px := clampi(int(radius * SIZE / (half * 2.0)), 6, 128) # `radius` here is the width of the mark
	px = (px + 3) / 4 * 4
	_n += 1
	var key := "%s %d %d %d" % [kind, px, int(strength * 4.0), _n % 3]
	if not _stamps.has(key):
		_stamps[key] = _make(kind, px, strength, _n % 3 + 1)
	var p := Vector2i(((at / half) * 0.5 + Vector2(0.5, 0.5)) * SIZE) - Vector2i(px, px) / 2
	on.blend_rect(_stamps[key], Rect2i(0, 0, px, px), p)


static func _make(kind: String, px: int, strength: float, seed_: int) -> Image:
	var img := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ * 7919 + px
	var grain := FastNoiseLite.new()
	grain.seed = seed_
	grain.frequency = 9.0 / px
	var c := Vector2(px, px) * 0.5
	if kind == "soot":
		for y in px:
			for x in px:
				var d := Vector2(x, y).distance_to(c) / (px * 0.5) + grain.get_noise_2d(x, y) * 0.45
				img.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - d) * 1.7, 0.0, 1.0) * strength))
		return img
	# cracks: a broken middle and limbs that wander outward and thin away
	var arms := 7 + rng.randi() % 3
	for i in arms:
		var a := TAU * i / arms + rng.randf_range(-0.3, 0.3)
		var at := c
		var far := rng.randf_range(0.65, 1.0) * px * 0.5
		var gone := 0.0
		while gone < far:
			a += rng.randf_range(-0.55, 0.55)
			var next := at + Vector2.from_angle(a) * 4.0
			var thick := (1.0 - gone / far) * clampf(px / 40.0, 0.8, 2.6)
			_line(img, at, next, thick, strength)
			if rng.randf() < 0.14: # a branch
				_line(img, at, at + Vector2.from_angle(a + 1.1) * far * 0.18, thick * 0.5, strength * 0.8)
			at = next
			gone += 4.0
	for i in 9: # the ring round the blow
		var a0 := TAU * i / 9.0 + rng.randf_range(-0.2, 0.2)
		_line(img, c + Vector2.from_angle(a0) * px * rng.randf_range(0.14, 0.2), c + Vector2.from_angle(a0 + TAU / 9.0) * px * rng.randf_range(0.14, 0.2), clampf(px / 60.0, 0.6, 1.6), strength)
	return img


static func _line(img: Image, a: Vector2, b: Vector2, thick: float, strength: float) -> void:
	var steps := maxi(1, int(a.distance_to(b)))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		var r := ceili(thick)
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var q := Vector2i(p) + Vector2i(x, y)
				if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
					continue
				var k := clampf(thick + 0.5 - Vector2(x, y).length(), 0.0, 1.0) * strength
				if k > img.get_pixelv(q).a:
					img.set_pixelv(q, Color(1, 1, 1, k))
