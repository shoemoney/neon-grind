extends "res://tests/play_boss.gd"
## The rider's whole body in a flip, a grind, a grab and a wallride: one picture each 0.05 s, one strip per run, and the
## numbers that say whether he moves (knees, back, soles over the grip, hand to board).
##   godot --fixed-fps 60 --script res://tests/film_body.gd   OUTDIR=dir [ONLY=flip,shuv,grind,grab,wall] [VIEW=game] [PUBLIC=1]
## tests/film_body_sheet.py lays an old run over a new one.

const TICK_S := 1.0 / 120.0
const EVERY := 6 ## physics ticks: 0.05 s
const CELL := 320
const WALL := 4

var _cam: Camera3D
var _sheet: Array[Image] = []
var _ticks := 0
var _title := ""
var _view := Vector3.ZERO ## where the lens stands from him, fixed for the run


func _run() -> void:
	var only := OS.get_environment("ONLY").split(",", false)
	DirAccess.make_dir_recursive_absolute(OS.get_environment("OUTDIR"))
	if OS.get_environment("PUBLIC") == "1": # as a public clone has it: no captured clips
		RiderVisual.skate_dir = "res://none/"
	if not await boot():
		quit(1)
		return
	crowd.set("ambient_gangs", false)
	crowd.set("auto_populate", false)
	crowd.call("clear", "")
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	if OS.get_environment("VIEW") != "game":
		_cam = Camera3D.new()
		_cam.fov = 34.0
		_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		root.add_child(_cam)
		_cam.attributes = root.get_camera_3d().attributes
	var all := {"flip": _flip.bind(""), "shuv": _flip.bind("back"), "tre": _flip.bind("fwd"), "grind": _grind.bind("50-50"), "nose": _grind.bind("nosegrind"),
		"slide": _grind.bind("boardslide"), "grab": _grab.bind(false), "spingrab": _grab.bind(true), "wall": _wallride}
	for title: String in all:
		if not only.is_empty() and not title in only:
			continue
		_title = title
		_sheet.clear()
		_ticks = 0
		g.call("add_heat", -5.0)
		g.set("hp", g.get("max_hp"))
		await (all[title] as Callable).call()
		_save()
		await wait(0.5)
	quit()


func _save() -> void:
	print("%s: %d pictures" % [_title, _sheet.size()])
	if _sheet.is_empty():
		return
	var out := Image.create(CELL * _sheet.size(), CELL, false, Image.FORMAT_RGB8)
	for i in _sheet.size():
		out.blit_rect(_sheet[i], Rect2i(0, 0, CELL, CELL), Vector2i(i * CELL, 0))
	out.save_png(OS.get_environment("OUTDIR") + "/%s.png" % _title)


func _state() -> int:
	return s.get("state")


## One tick; with `film` every sixth one is a picture.
func _go(v: Dictionary, film := true) -> void:
	await step(v)
	if _cam:
		var at := s.get_global_transform_interpolated().origin
		_cam.look_at_from_position(at + _view + Vector3.UP * 1.25, at + Vector3.UP * 0.8)
		_cam.make_current()
	if not film:
		return
	if _ticks % EVERY == 0:
		_tell()
		await _snap()
	_ticks += 1


func _side(along: Vector3, how: float = 3.6, ahead: float = 1.2) -> void:
	_view = along.cross(Vector3.UP).normalized() * how + along.normalized() * ahead


func _snap() -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var cam := root.get_camera_3d()
	var hero: Node3D = main.get("visual").get("hero")
	var mid: Vector3 = hero.global_transform * (hero.call("bone_position", "hips") as Vector3)
	var at := cam.unproject_position(mid) * (Vector2(img.get_size()) / root.get_visible_rect().size)
	var side := int(img.get_height() * 0.72)
	img = img.get_region(Rect2i(clampi(int(at.x) - side / 2, 0, img.get_width() - side), clampi(int(at.y) - side / 2, 0, img.get_height() - side), side, side))
	img.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	_sheet.append(img)


func _tell() -> void:
	var v: Node3D = main.get("visual")
	var hero: Node3D = v.get("hero")
	var skel: Skeleton3D = hero.get("skeleton")
	var at := func(name: String) -> Vector3: return skel.global_transform * skel.get_bone_global_pose(skel.find_bone(name)).origin
	var bone := func(name: String) -> Vector3: return hero.global_transform * (hero.call("bone_position", name) as Vector3)
	var board: Node3D = v.get("board")
	var deck := board.global_transform
	var up := deck.basis.y.normalized()
	var knees := PackedFloat32Array()
	var soles := PackedFloat32Array()
	var hands := PackedFloat32Array()
	for side: String in ["L", "R"]:
		var hip: Vector3 = bone.call("thigh." + side)
		var knee: Vector3 = bone.call("shin." + side)
		var foot: Vector3 = bone.call("foot." + side)
		knees.append(rad_to_deg((knee - hip).angle_to(foot - knee)))
		# the ankle over the grip plane, less what it has when he stands on it
		soles.append((foot - deck * Vector3(0, 0.092, 0)).dot(Vector3.UP) - float(hero.call("ankle_height")))
		var hand: Vector3 = bone.call("hand." + side)
		var local := deck.affine_inverse() * hand
		hands.append(hand.distance_to(deck * Vector3(clampf(local.x, -0.11, 0.11), 0.092, clampf(local.z, -0.4, 0.4))))
	if _state() == WALL:
		var n: Vector3 = v.global_basis.y
		var d := func(at3: Vector3) -> float: return (at3 - s.global_position).dot(n)
		print("  OFF n %.2v deck %.2f hips %.2f knees %.2f %.2f head %.2f feet %.2f %.2f" % [n, d.call(deck.origin), d.call(bone.call("hips")), d.call(bone.call("shin.L")), d.call(bone.call("shin.R")), d.call(bone.call("head")), d.call(bone.call("foot.L")), d.call(bone.call("foot.R"))])
	var back: Vector3 = (bone.call("neck") as Vector3) - (bone.call("hips") as Vector3)
	print("  %s %.2f st %d back %3.0f knees %3.0f %3.0f soles %5.2f %5.2f hips %.2f hands %.2f %.2f wrists_up %.2f %.2f deck_up %.2f %s" % [_title, _sheet.size() * 0.05, _state(),
		rad_to_deg(back.angle_to(Vector3.UP)), knees[0], knees[1], soles[0], soles[1], (bone.call("hips") as Vector3).y - s.global_position.y, hands[0], hands[1],
		(bone.call("hand.L") as Vector3).y - (bone.call("neck") as Vector3).y, (bone.call("hand.R") as Vector3).y - (bone.call("neck") as Vector3).y, up.y, str(s.get("grind_kind")) if _state() == GRIND else "%s p %.2f air %.2f" % [s.get("flip_kind"), v.get("_flip_p") if v.get("_flip_on") else -1.0, s.get("air_time")]])


func _flip(key: String) -> void:
	var fwd := Vector3.FORWARD
	put(center + Vector3(0, 0.2, 12), fwd)
	_side(fwd)
	s.set("velocity", fwd * 7.0)
	for n in 60:
		await _go({}, false)
	for n in 30:
		await _go({"ollie": 1.0})
	var asked := false
	var down := 0
	while down < 72 and _ticks < 260:
		var v := {}
		if _state() == AIR and not asked:
			s.call("_start_flip_key", key)
			asked = true
		if asked and _state() != AIR:
			down += 1
		await _go(v)
	print("  ", _title, " asked ", asked)


func _rail() -> RefCounted:
	var best: RefCounted = null
	var score := 0.0
	for r: RefCounted in city.get("rails"):
		var a: Vector3 = r.call("sample", 0.0)
		var b: Vector3 = r.call("sample", r.get("length"))
		if r.get("closed") or a.y > 2.5 or absf(a.y - b.y) > 0.3 or a.y < 0.3 or String(r.get("kind")) != "rail":
			continue
		if a.distance_to(b) < float(r.get("length")) * 0.98 or absf(a.x) > 46.0 or absf(a.z) > 46.0:
			continue
		if a.distance_to(b) > score:
			score = a.distance_to(b)
			best = r
	return best


func _grind(kind: String) -> void:
	var r := _rail()
	var a: Vector3 = r.call("sample", 0.0)
	var along: Vector3 = r.call("tangent", 0.5)
	var side := along.cross(Vector3.UP)
	var slide := kind == "boardslide"
	put(a + along * 0.3 + Vector3.UP * 0.6 - (side * 0.5 if slide else Vector3.ZERO), along)
	_side(along, -3.4, 2.0)
	g.call("add_special", 1.0)
	s.set("velocity", along * 5.0 + (side * 1.0 if slide else Vector3.ZERO))
	s.call("launch", (along + side * 1.6).normalized() * 5.0 + Vector3.UP if slide else along * 5.0 + Vector3.UP * 1.0)
	var key: String = {"nosegrind": "fwd", "5-0": "back", "smith": "left", "feeble": "right"}.get(kind, "")
	var held := 0.0
	var off := 0
	for n in 400:
		var v := {}
		if _state() == GRIND:
			held += TICK_S
			balance(v)
			if held > 1.1:
				v["ollie"] = 1.0 if held < 1.25 else 0.0
		elif held == 0.0:
			v = {"grind": 1.0}
			if key != "":
				v[key] = 1.0
		else:
			off += 1
		await _go(v)
		if off > 70:
			break
	print("  ", kind, " held ", held)


func _grab(spin: bool) -> void:
	var fwd := Vector3.FORWARD
	put(center + Vector3(0, 0.2, 12), fwd)
	_side(fwd, 3.4, 1.8)
	s.set("velocity", fwd * 7.0)
	for n in 60:
		await _go({}, false)
	s.call("launch", Vector3(0, 8.0, -7))
	var down := 0
	for n in 240:
		var v := {}
		if n > 6 and n < 84:
			v = {"grab": 1.0}
			if spin:
				v["right"] = 1.0
		if _state() != AIR and n > 20:
			down += 1
		await _go(v)
		if down > 48:
			break


func _wallride() -> void:
	var dir := Vector3(1, 0, -0.42).normalized()
	put(Vector3(95.5, 0.2, 88.4), dir)
	s.set("velocity", dir * 9.0)
	_view = Vector3(-2.6, 0, 3.4)
	var start := t
	var on := 0
	var off := 0
	for n in 480:
		var v := {"fwd": 1.0}
		if t - start < 0.12:
			v["ollie"] = 1.0
		if _state() == AIR or _state() == WALL:
			v["grind"] = 1.0
		if _state() == WALL:
			# behind him and off the wall, as the game's own camera has it
			var n3: Vector3 = s.global_basis.y
			var ahead: Vector3 = -s.global_basis.z
			_view = n3 * 2.2 - ahead * 3.0
			on += 1
		elif on > 0:
			off += 1
		await _go(v, t - start > 0.15)
		if off > 30:
			break
