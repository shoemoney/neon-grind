extends Node
## Signs seen again in the wet floor. The screen can only mirror what is on it, and the sky map only a blur; so the signs
## worth seeing from here are painted into one small picture as long soft smears (see smear below), which every floor
## reads. The eight that matter most are also kept for the colour they throw on the rider (around()).
const SLOTS := 8
const RANGE := 130.0

## And what stands on the ground, and where water gathers (look/shaders/ground.gdshaderinc).
const PEOPLE := 12 ## the rider and the eleven nearest
const KERB_FROM := Vector2(-170.0, -175.0)
const KERB_SIZE := Vector2(344.0, 350.0)
const KERB_CELL := 0.5

static var _feet_image: Image
static var _feet_tex: ImageTexture
static var _kerb_image: Image
static var _kerb_tex: ImageTexture

static func contacts() -> ImageTexture:
	if _feet_tex == null:
		_feet_image = Image.create_empty(PEOPLE, 5, false, Image.FORMAT_RGBAF)
		_feet_tex = ImageTexture.create_from_image(_feet_image)
	return _feet_tex

static func kerbs() -> ImageTexture:
	if _kerb_tex == null:
		_kerb_image = Image.create_empty(int(KERB_SIZE.x / KERB_CELL), int(KERB_SIZE.y / KERB_CELL), false, Image.FORMAT_RGF)
		_kerb_tex = ImageTexture.create_from_image(_kerb_image)
	return _kerb_tex

## Water stands along these: [from, to] on the ground, `reach` metres out from the line. Then one upload for all of them.
static func kerb(lines: Array, reach := 1.3) -> void:
	kerbs()
	var size := _kerb_image.get_size()
	for l: Array in lines:
		var a: Vector3 = l[0]
		var b: Vector3 = l[1]
		var a2 := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - a2
		var low := ((a2.min(a2 + ab) - Vector2(reach, reach) - KERB_FROM) / KERB_CELL).floor()
		var high := ((a2.max(a2 + ab) + Vector2(reach, reach) - KERB_FROM) / KERB_CELL).ceil()
		for y in range(maxi(0, int(low.y)), mini(size.y, int(high.y))):
			for x in range(maxi(0, int(low.x)), mini(size.x, int(high.x))):
				var at := KERB_FROM + Vector2(x + 0.5, y + 0.5) * KERB_CELL
				var t := clampf((at - a2).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
				var k := 1.0 - smoothstep(reach * 0.35, reach, at.distance_to(a2 + ab * t))
				if k > _kerb_image.get_pixel(x, y).r:
					_kerb_image.set_pixel(x, y, Color(k, lerpf(a.y, b.y, t), 0.0))
	_kerb_tex.update(_kerb_image)

## The wet street's picture of the city: a strip with the compass across and the steepness of the look down it, in
## which every sign worth seeing is a tall soft smear where its mirror image lies for this eye. Every floor reads it
## with one lookup (sign_smear in ground.gdshaderinc), so fifty signs cost what one does.
const SMEAR := Vector2i(768, 192)
const SMEARS := 56
const SMEARS_FAR := 20 ## of them held for the big ones on the skyline, which lose to any shop sign by size over distance
const SMEAR_RANGE := 290.0 ## the signs on the skyline lie in the plaza's wet stone too
const BEND := 0.3 ## row = t / (t + BEND), t = how steeply the eye looks down

class Painter extends Node2D:
	var blob: Texture2D
	var rects: Array = [] ## [Rect2, Color]
	func _draw() -> void:
		for r: Array in rects:
			draw_texture_rect(blob, r[0], false, r[1])

static var _view: SubViewport

static func smear() -> Texture2D:
	if not is_instance_valid(_view):
		_view = SubViewport.new()
		_view.size = SMEAR
		_view.disable_3d = true
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var black := ColorRect.new()
		black.color = Color.BLACK
		black.size = SMEAR
		_view.add_child(black)
		var paint := Painter.new()
		paint.name = "Paint"
		paint.blob = _blob()
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		paint.material = add
		_view.add_child(paint)
	return _view.get_texture()

## One smear: narrow across, bright near its head, running out long below it.
static func _blob() -> Texture2D:
	var img := Image.create_empty(32, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		var v := (y + 0.5) / 128.0
		var long := smoothstep(0.0, 0.22, v) * pow(1.0 - smoothstep(0.22, 1.0, v), 1.3)
		for x in 32:
			var u := (x + 0.5) / 16.0 - 1.0
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, long * exp(-u * u * 4.5) * (1.0 - smoothstep(0.8, 1.0, absf(u)))))
	return ImageTexture.create_from_image(img)

## The signs worth a smear from here: big and near first, each knot of them once.
static func brightest(list: Array, eye: Vector3, floor_y: float, count := SMEARS) -> PackedInt32Array:
	var scored: Array = []
	for i in list.size():
		var at: Vector3 = list[i][0]
		var d := Vector2(at.x - eye.x, at.z - eye.z).length()
		if d > SMEAR_RANGE or d < 2.0 or at.y < floor_y + 0.3:
			continue
		scored.append([float(list[i][2]) / (maxf(d, 7.0) + 25.0), i])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: PackedInt32Array = []
	var taken: Dictionary = {}
	var keep := maxi(0, count - SMEARS_FAR)
	var far: Array = scored.filter(func(s: Array) -> bool: return (list[s[1]][0] as Vector3).distance_to(eye) > 80.0)
	far.sort_custom(func(a: Array, b: Array) -> bool: return float(list[a[1]][2]) > float(list[b[1]][2]))
	for pass_: Array in [[scored, keep], [far, count]]:
		for s: Array in pass_[0]:
			if out.size() >= int(pass_[1]):
				break
			var at: Vector3 = list[s[1]][0]
			var key := Vector3i((at / (2.5 if at.distance_to(eye) < 80.0 else 14.0)).floor())
			if taken.has(key):
				continue
			taken[key] = true
			out.append(s[1])
	return out

## Where on the strip the smear of one sign lies: compass, and from a little above its mirror image to well below it.
static func smear_of(s: Array, eye: Vector3, floor_y: float) -> Array:
	var at: Vector3 = s[0]
	var to := Vector2(at.x - eye.x, at.z - eye.z)
	var d := maxf(to.length(), 2.0)
	var t := (maxf(eye.y - floor_y, 0.8) + maxf(at.y - floor_y, 0.0)) / d
	var head := t / (t + BEND)
	var far := t * 0.7 / (t * 0.7 + BEND)
	var near := (t * 3.0 + 0.12) / (t * 3.0 + 0.12 + BEND)
	var long := clampf(near - far, 0.3, 0.75) * SMEAR.y
	var wide := clampf(atan(float(s[2]) * (1.6 if d < 80.0 else 3.4) / d), 0.03, 0.13) / TAU * SMEAR.x * 2.0
	var x := (atan2(to.x, to.y) / TAU + 0.5) * SMEAR.x
	var hue: Color = s[1]
	hue.s = minf(1.0, hue.s * 1.35)
	hue.v = 1.0
	hue.a = clampf(float(s[2]) * 22.0 / d, 0.6, 1.0) * (1.0 - smoothstep(0.85 * SMEAR_RANGE, SMEAR_RANGE, d))
	return [Rect2(x - wide * 0.5, head * SMEAR.y - long * 0.22, wide, long), hue]

var _best: PackedInt32Array = []
var _shown: Dictionary = {} ## sign -> how far its smear is up, 0..1: none pops as the choice changes under a moving eye
var _best_wait := 0.0
var _floor_y := 0.0
var _odd := false
const BRAWL_RANGE := 10.0
const ARENA_RANGE := 30.0 ## round the throne the floor is Voss's own, marble and no dimming
var fight_dim := 0.0 ## 0 skating, 1 two hostile men within reach: the floor gives up some of its mirror
var _brawling := false
var _brawl_wait := 0.0
var _stood := -1 ## how many people's shade is up, so an empty street costs nothing
var signs: Array = [] ## [middle, colour, size in metres]
var _on: PackedInt32Array = []
var _level: PackedFloat32Array = []
var _keep: Array[bool] = []
var _wait := 0.0

func _ready() -> void:
	add_to_group("look_mirror")
	process_priority = 55 # after the camera and look/characters.gd: the shade is under the feet of this frame
	contacts()
	smear()
	if _view.get_parent() == null:
		get_tree().root.add_child.call_deferred(_view) # it lives as long as the program: materials keep its picture
	for i in SLOTS:
		_on.append(-1)
		_level.append(0.0)
		_keep.append(false)

static func fade(shown: Dictionary, want: PackedInt32Array, step: float) -> void:
	var first := shown.is_empty()
	for i in want:
		if not shown.has(i):
			shown[i] = 1.0 if first else 0.0 # a fresh city, or a cut to elsewhere, is there at once
	for i: int in shown.keys():
		shown[i] = move_toward(float(shown[i]), 1.0 if want.has(i) else 0.0, step)
		if shown[i] <= 0.0:
			shown.erase(i)

## Paint the strip anew, every second frame: it is indexed by direction, so a frame late does not show.
func _paint(cam: Camera3D, delta: float) -> void:
	var eye := cam.global_position
	var g := get_node_or_null("/root/G")
	var player: Variant = g.get("player") if g else null
	var under := eye.y - 2.6
	if player is Node3D and is_instance_valid(player) and absf((player as Node3D).global_position.y - under) < 3.0:
		under = (player as Node3D).global_position.y
	_floor_y = lerpf(_floor_y, under, 1.0 - exp(-4.0 * delta)) if absf(under - _floor_y) < 6.0 else under
	_best_wait -= delta
	if _best_wait <= 0.0:
		_best_wait = 0.3
		_best = brightest(signs, eye, _floor_y)
	_odd = not _odd
	if not _odd:
		return
	var paint := _view.get_node("Paint") as Painter
	paint.rects.clear()
	fade(_shown, _best, delta * 2.0 * 2.5) # painted every second frame: two frames' worth at a time
	for i: int in _shown:
		if i >= signs.size():
			continue
		var r := smear_of(signs[i], eye, _floor_y)
		var tone: Color = r[1]
		tone.a *= _shown[i]
		r[1] = tone
		var core: Rect2 = r[0]
		var soft: Color = r[1]
		soft.a *= 0.17 # around the streak, the sheen of the same light on all the damp between
		for part: Array in [[core, r[1]], [core.grow_individual(core.size.x * 1.3, core.size.y * 0.15, core.size.x * 1.3, core.size.y * 0.25), soft]]:
			paint.rects.append(part)
			var box: Rect2 = part[0]
			if box.position.x < 0.0 or box.end.x > SMEAR.x: # round the back of the compass
				box.position.x += SMEAR.x if box.position.x < 0.0 else -SMEAR.x
				paint.rects.append([box, part[1]])
	paint.queue_redraw()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE

func adopt(list: Array) -> void:
	signs = list
	_best_wait = 0.0
	_best.clear()
	_shown.clear()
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

## Where the rider and the people near him touch the ground, for the floors to darken.
func _stand() -> void:
	var g := get_node_or_null("/root/G")
	var rows: Array = []
	var player: Variant = g.get("player") if g else null
	if player is Node3D and is_instance_valid(player) and (player as Node3D).is_inside_tree():
		var t := (player as Node3D).get_global_transform_interpolated()
		var along := -t.basis.z * 0.24
		rows.append([Color(t.origin.x, t.origin.y, t.origin.z, 1.4), _spot(t.origin + along), _spot(t.origin - along), _spot(t.origin + t.basis.y * 0.12)])
		var people: Variant = get_parent().get("_people")
		if people is Node and is_instance_valid(people):
			for who: Variant in (people as Node).get("near_people"):
				if rows.size() >= PEOPLE:
					break
				if not is_instance_valid(who) or who == player or not (who as Node3D).is_inside_tree() or not (who as Node3D).has_method("bone_position"):
					continue
				rows.append(shade_of(who as Node3D))
	if rows.is_empty() and _stood == 0 and fight_dim <= 0.0:
		return
	_stood = rows.size()
	contacts()
	_feet_image.fill(Color(0.0, 0.0, 0.0, 0.0))
	for i in rows.size():
		for k in 4:
			_feet_image.set_pixel(i, k, rows[i][k])
	_feet_image.set_pixel(0, 4, Color(fight_dim * 0.55, 0.0, 0.0, 0.0)) # down to 45 %
	_feet_tex.update(_feet_image)

## Two hostile men close to him make a brawl; a passer-by or a man down does not count.
static func brawl(at: Vector3, actors: Array) -> bool:
	var close := 0
	for n: Variant in actors:
		if is_instance_valid(n) and n is Node3D and not str(n.get("kind")).begins_with("ped") and float(n.get("hp")) > 0.0 and (n as Node3D).global_position.distance_to(at) < BRAWL_RANGE:
			close += 1
	return close >= 2

## Eased, half a second either way.
func _sense(delta: float) -> void:
	_brawl_wait -= delta
	if _brawl_wait <= 0.0:
		_brawl_wait = 0.1
		var g := get_node_or_null("/root/G")
		var player: Variant = g.get("player") if g else null
		var scene := get_tree().current_scene
		var crowd: Variant = scene.get("crowd") if scene else null
		var city: Variant = g.get("city") if g else null
		_brawling = false
		if player is Node3D and is_instance_valid(player) and crowd is Node and is_instance_valid(crowd):
			var at := (player as Node3D).global_position
			var arena: Vector3 = (city.get("marks") as Dictionary).get("boss_arena", Vector3.INF) if city is Node and is_instance_valid(city) else Vector3.INF
			_brawling = at.distance_to(arena) > ARENA_RANGE and brawl(at, crowd.get("actors"))
	fight_dim = move_toward(fight_dim, 1.0 if _brawling else 0.0, delta * 2.0)

static func _spot(at: Vector3, much := 1.0) -> Color:
	return Color(at.x, at.y, at.z, much)

## The four texels of one person on foot: bound, two soles, the body over them.
static func shade_of(who: Node3D) -> Array:
	var t := who.get_global_transform_interpolated()
	var up := t.basis.y.normalized()
	var sole: float = who.call("ankle_height") if who.has_method("ankle_height") else 0.09
	var gone: Variant = who.get_parent().get("_fade")
	var left: float = 1.0 - (gone if gone is float else 0.0) # his dark on the ground goes with him
	var left_foot: Vector3 = t * (who.call("bone_position", "foot.L") as Vector3) - up * sole
	var right_foot: Vector3 = t * (who.call("bone_position", "foot.R") as Vector3) - up * sole
	var hips: Vector3 = t * (who.call("bone_position", "hips") as Vector3)
	# the soft patch lies under the hips, on the ground his lower foot is on: in the air it fades with the feet
	var low := minf((left_foot - t.origin).dot(up), (right_foot - t.origin).dot(up))
	var body := hips - up * ((hips - t.origin).dot(up) - maxf(low, 0.0) * 0.5)
	return [_spot(body, 1.7), _spot(left_foot, left), _spot(right_foot, left), _spot(body, left)]

func _process(delta: float) -> void:
	_sense(delta)
	_stand()
	var cam := get_viewport().get_camera_3d()
	if cam == null or signs.is_empty():
		return
	_paint(cam, delta)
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
	for i in SLOTS:
		_level[i] = move_toward(_level[i], 1.0 if _keep[i] else 0.0, delta * 3.0)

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
