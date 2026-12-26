extends RefCounted
## Where the ground has dried along what is skated: the run-up to every ramp and the floor under every low rail. A picture of
## the town from above, laid out as look/mirror.gd lays out its kerbs; dry_ground() in look/shaders/ground.gdshaderinc reads it.
## r: how dry, g: the height of that ground.
const Mirror := preload("res://look/mirror.gd")
const REACH := 1.5

static var _image: Image
static var _tex: ImageTexture

static func texture() -> ImageTexture:
	if _tex == null:
		_image = Image.create_empty(int(Mirror.KERB_SIZE.x / Mirror.KERB_CELL), int(Mirror.KERB_SIZE.y / Mirror.KERB_CELL), false, Image.FORMAT_RGF)
		_tex = ImageTexture.create_from_image(_image)
	return _tex

## lines: [from, to] on the ground. One upload for all of them.
static func add(lines: Array) -> void:
	texture()
	if lines.is_empty():
		return
	var size := _image.get_size()
	var cell: float = Mirror.KERB_CELL
	for l: Array in lines:
		var a: Vector3 = l[0]
		var b: Vector3 = l[1]
		var a2 := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - a2
		var low := ((a2.min(a2 + ab) - Vector2(REACH, REACH) - Mirror.KERB_FROM) / cell).floor()
		var high := ((a2.max(a2 + ab) + Vector2(REACH, REACH) - Mirror.KERB_FROM) / cell).ceil()
		for y in range(maxi(0, int(low.y)), mini(size.y, int(high.y))):
			for x in range(maxi(0, int(low.x)), mini(size.x, int(high.x))):
				var at: Vector2 = Mirror.KERB_FROM + Vector2(x + 0.5, y + 0.5) * cell
				var t := clampf((at - a2).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
				var k := 1.0 - smoothstep(REACH * 0.4, REACH, at.distance_to(a2 + ab * t))
				if k > _image.get_pixel(x, y).r:
					_image.set_pixel(x, y, Color(k, lerpf(a.y, b.y, t), 0.0))
	_tex.update(_image)
