extends "res://tests/play_boss.gd"
## The audience at every skate spot, calm and on their feet: a still from the front and one from the side of each.
## Stills: OUTDIR=dir tools/shot.sh res://tests/film_audience.gd /tmp/x.png   (SCENES=plaza,cut for some of them)
## Prints what each of them was doing in each picture.
##
## With MEASURE=1 (headless will do) it rides the obvious line through every spot, both ways, the game's own camera behind
## him, and prints in how many frames at least three of the audience are in the picture, unhidden and within 25 m.
##
## With MOVIE=1 it films him instead, riding in front of them (1920x1080, 60 fps, the game's own sound):
##   MOVIE=1 godot --path . --resolution 1920x1080 --fixed-fps 60 --write-movie out.avi --script res://tests/film_audience.gd
## and prints "SEG name start end" in seconds of that film: what lies between the segments is him getting into place.

var AudienceT: GDScript

var _cam: Camera3D


func _run() -> void:
	if not await boot():
		quit(1)
		return
	AudienceT = load("res://ai/audience.gd")
	if OS.has_environment("MEASURE"):
		await _measure()
		quit()
		return
	if OS.has_environment("MOVIE"):
		await _movie()
		quit()
		return
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.fov = 55.0
	root.add_child(_cam)
	var dir := OS.get_environment("OUTDIR")
	var only := OS.get_environment("SCENES")
	var aud: Node3D = crowd.get("audience")
	crowd.set("ambient_gangs", false)
	var spots: Array = AudienceT.get_script_constant_map()["SPOTS"]
	for i in spots.size():
		var name_: String = spots[i][0]
		if only != "" and not name_ in only.split(","):
			continue
		var at: Vector3 = AudienceT.call("knots", i)[int(OS.get_environment("KNOT")) % (AudienceT.call("knots", i) as Array).size()]
		var line: Array = spots[i][1]
		var front := ((Geometry3D.get_closest_point_to_segment(at, line[0], line[1]) - at) * Vector3(1, 0, 1)).normalized()
		var side := front.cross(Vector3.UP)
		var away := front
		for turn in 8: # a side from which no other spot is nearer
			away = front.rotated(Vector3.UP, turn * TAU / 8.0)
			if range(spots.size()).all(func(o: int) -> bool: return o == i or (at + away * 45.0).distance_to(AudienceT.call("centre", o)) > 46.0):
				break
		put(at + away * 45.0 + Vector3.UP * 0.3)
		_shoot_from(at + away * 60.0 + Vector3.UP * 3.0, at + away * 90.0)
		var t0 := t
		while (aud.get("spot") != i or (aud.get("fans") as Array).size() < aud.get("wanted")) and t - t0 < 12.0:
			await wait(0.2)
		if aud.get("spot") != i:
			print("NOBODY at ", name_, " spot=", aud.get("spot"))
			continue
		# he stands in front of them, a few paces off
		put(at + front * 7.0 + side * 2.5 + Vector3.UP * 0.3, -front)
		var space: PhysicsDirectSpaceState3D = crowd.get_world_3d().direct_space_state
		# from the side that is open, or half from the front where there are walls on both
		var open := func(from: Vector3) -> bool: return space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.9, from, 1)).is_empty()
		var aside := at + front * 4.5 + side * 3.5 + Vector3.UP * 1.9
		for from: Vector3 in [at + side * 6.0 + front * 1.8 + Vector3.UP * 1.9, at - side * 6.0 + front * 1.8 + Vector3.UP * 1.9, at + front * 4.5 - side * 3.5 + Vector3.UP * 1.9]:
			if open.call(from):
				aside = from
				break
		var views := {
			"front": [at + front * 6.2 - side * 1.0 + Vector3.UP * 2.0, at + Vector3.UP * 0.9],
			"side": [aside, at + Vector3.UP * 0.9],
		}
		for temper: String in ["low", "high"]:
			if temper == "high":
				g.emit_signal("combo_banked", 9000, "x")
				await wait(1.6)
			else:
				await wait(5.0)
			for view: String in views:
				_shoot_from(views[view][0], views[view][1])
				if temper == "high":
					aud.set("mood", 1.0)
				await wait(0.3)
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg("%s/%s_%s_%s.jpg" % [dir, name_, temper, view], 0.92)
			var doing: PackedStringArray = []
			for f: Node3D in aud.get("fans"):
				doing.append("%s%s%s" % [f.get("clip"), "(sit)" if f.get("seated") else "", "+" + str(f.call("holds")) if f.call("holds") != "" else ""])
			print("FILM %s %s: %s" % [name_, temper, " ".join(doing)])
		put(at + Vector3(0, 0.3, 500))
		await wait(1.0)
	if OS.has_environment("SHOT"):
		root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


func _shoot_from(from: Vector3, to: Vector3) -> void:
	_cam.look_at_from_position(from, to)
	_cam.current = true


# ---------------------------------------------------------------- the film

var _aud: Node3D
var _view := Callable() ## [from, to] of the lens, asked every tick
var _seg := ""
var _seg_at := 0.0
var _eye := Vector3.INF
var _at := Vector3.ZERO


func _now() -> float:
	return Engine.get_process_frames() / 60.0


func _movie() -> void:
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.far = 900.0
	root.add_child(_cam)
	_aud = crowd.get("audience")
	crowd.set("ambient_gangs", false)
	g.connect("combo_banked", func(total: int, line: String) -> void: print("BANK %.2f %d %s" % [_now(), total, line]))
	g.connect("bailed", func() -> void: print("BAIL %.2f" % _now()))
	# the film is about them: no talk over the cheers (and no score, hints or subtitles, see _clean())
	for bus: String in ["VoiceNear", "VoiceWorld"]:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), true)
	await _plaza()
	await _fall()
	await _mega()
	print("FILM done")


## The lens goes where the shot says, smoothly unless it is a cut.
func _lens() -> void:
	_clean()
	if not _view.is_valid():
		return
	var want: Array = _view.call()
	_eye = want[0] if _eye == Vector3.INF else _eye.lerp(want[0], 0.12)
	_at = want[1] if _at == Vector3.ZERO else _at.lerp(want[1], 0.2)
	_cam.fov = want[2]
	_cam.look_at_from_position(_eye, _at)
	_cam.make_current()
	_frames += 1
	_with_him += int(_cam.is_position_in_frustum(_him()))


var _frames := 0
var _with_him := 0 ## pictures of this shot that have him in them


func _shot_done() -> void:
	if _frames > 0:
		print("HIM in %d%% of the shot at %.1f s of %s" % [roundi(100.0 * _with_him / _frames), _now() - _seg_at, _seg])
	_frames = 0
	_with_him = 0


## No HUD, hints, markers or subtitles: whatever draws flat over the picture is put away, every tick, as some of it comes back.
func _clean() -> void:
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	# and nobody turns to glass before the lens: that is for the game, where he has to be seen through them
	for f: Node3D in _aud.get("fans"):
		f.set_process(false)
		f.call("_set_fade", 0.0)


## A lens that stands still (or `to` moves with the skater).
func _hold(from: Vector3, to: Vector3, fov: float) -> void:
	_cut(func() -> Array: return [from, to, fov])


## A slow move from one place to another in `secs`, looking at `to`.
func _dolly(from: Vector3, onto: Vector3, to: Vector3, secs: float, fov: float) -> void:
	var t0 := t
	_cut(func() -> Array: return [from.lerp(onto, smoothstep(0.0, 1.0, (t - t0) / secs)), to, fov])


func _cut(view: Callable) -> void:
	_shot_done()
	_view = view
	_eye = Vector3.INF
	_at = Vector3.ZERO
	_lens()


func _roll(seconds: float, drive: Callable = Callable()) -> void:
	var end := t + seconds
	while t < end:
		var v: Dictionary = drive.call() if drive.is_valid() else {}
		await step(v)
		_lens()


func _begin(name_: String) -> void:
	_seg = name_
	_seg_at = _now()


func _end() -> void:
	_shot_done()
	_view = Callable()
	var doing: PackedStringArray = []
	for f: Node3D in _aud.get("fans"):
		doing.append("%s%s m%d %.1f" % [f.get("clip"), "(sit)" if f.get("seated") else "", f.get("mode"), f.global_position.distance_to(f.get("post"))])
	print("DOING %s him=%s heat=%.1f mood=%.2f: %s" % [_seg, pos().snappedf(0.1), g.get("heat"), _aud.get("mood"), ", ".join(doing)])
	print("SEG %s %.3f %.3f" % [_seg, _seg_at, _now()])


## Off camera: he stands where they come to him, and the film waits until they have.
func _arrive(spot: int, from: Vector3, look: Vector3) -> void:
	_view = Callable()
	_no_gang()
	put(from, look)
	var centre: Vector3 = AudienceT.call("centre", spot)
	_cam.look_at_from_position(from + Vector3.UP * 3.0, from + (from - centre).normalized() * 10.0 + Vector3.UP * 2.0)
	_cam.make_current()
	var t0 := t
	while (_aud.get("spot") != spot or (_aud.get("fans") as Array).size() < _aud.get("wanted")) and t - t0 < 15.0:
		await wait(0.2)
	print("CROWD spot=%d fans=%d" % [_aud.get("spot"), (_aud.get("fans") as Array).size()])
	await wait(2.0)


## A crew that came looking for him would send everybody home, which is right in the game and not what this film is about.
func _no_gang() -> void:
	for a: Node3D in (crowd.get("actors") as Array).duplicate():
		if a.get("hostile") or a.get("tag") == "mission":
			crowd.call("notify_gone", a)


func _go(position_: Vector3, facing: Vector3, speed: float) -> void:
	put(position_, facing)
	s.set("velocity", facing.normalized() * speed)
	(main.get("rig") as Node).call("follow")


func _him() -> Vector3:
	return pos() + Vector3.UP * 0.9

## The rail along the pit ends a few metres short of them: the combo builds as he comes, and he stops in front of them.
func _plaza() -> void:
	var c: Vector3 = AudienceT.call("nearest", 0, Vector3(36, 0.15, 43))
	var heart := c + Vector3(0, 1.0, 0)
	await _arrive(0, Vector3(-4, 0.3, 40.4), Vector3(1, 0, 0))
	_go(Vector3(27.5, 0.2, 39.4), Vector3(1, 0, 0), 3.5)
	# they chat while he rolls up, crossing in front of them
	_begin("chat")
	_dolly(Vector3(33.6, 1.55, 37.2), Vector3(36.4, 1.5, 37.0), heart + Vector3(-0.3, -0.15, -0.6), 4.2, 48.0)
	await _roll(4.2)
	_end()
	await _arrive(0, Vector3(-4, 0.3, 40.4), Vector3(1, 0, 0))
	_aud.set("mood", 0.0)
	_go(Vector3(8.0, 0.18, 40.4), Vector3(1, 0, 0), 7.5)
	var ride := {"n": 0}
	var drive := func() -> Dictionary:
		var v := {}
		var x := pos().x
		var state_: int = s.get("state")
		if x < 13.0:
			v["fwd"] = 1.0
		if state_ == GROUND and x > 12.0 and x < 15.0 and ride.n == 0:
			v["ollie"] = 1.0
		if state_ == GROUND and x >= 15.0 and ride.n == 0:
			ride.n = 1
		if state_ == AIR and ride.n <= 1 and x < 21.0:
			if float(s.get("air_time")) < 0.14:
				v["flip"] = 1.0 # a flip on the way onto the rail: one more in the line
			else:
				v["grind"] = 1.0
		if state_ == GRIND:
			ride.n = 2
			balance(v)
			if x > 20.0:
				v["ollie"] = 1.0
			if x > 21.7:
				v.erase("ollie")
		if state_ == AIR and ride.n == 2:
			if float(s.get("air_time")) > 0.05:
				ride.n = 3
				v["flip"] = 1.0
		elif state_ == AIR and ride.n == 3 and float(s.get("air_time")) > 0.3:
			v["grab"] = 1.0
		if ride.n >= 3 and state_ != AIR:
			if x < 31.0:
				v["manual"] = 1.0
				var b: float = s.get("balance")
				v["fwd"] = clampf(-b * 3.0, 0.0, 1.0)
				v["back"] = clampf(b * 3.0, 0.0, 1.0)
			else:
				v["back"] = 1.0
		return v
	_begin("combo")
	# over their shoulders: he is on the rail and they sit up
	_hold(Vector3(39.6, 3.0, 45.9), Vector3(32.5, 0.5, 41.0), 44.0)
	await _roll(1.6, drive)
	# close on the front row as they lean in, he behind them
	_hold(Vector3(38.4, 1.45, 46.8), Vector3(34.4, 0.9, 41.6), 50.0)
	await _roll(1.7, drive)
	_end()
	_begin("eruption")
	# low in front of them
	_dolly(Vector3(31.6, 0.65, 44.6), Vector3(32.3, 0.75, 44.3), heart + Vector3(0.0, 0.15, -0.4), 3.5, 60.0)
	await _roll(3.5, drive)
	_dolly(Vector3(31.8, 1.2, 39.0), Vector3(32.6, 1.3, 38.6), heart + Vector3(-0.3, 0.0, -0.3), 3.0, 54.0)
	await _roll(3.0, drive)
	_end()


## Past their noses and down: the wince, and the claps when he is up.
func _fall() -> void:
	var c: Vector3 = AudienceT.call("nearest", 0, Vector3(36, 0.15, 43))
	var heart := c + Vector3(0, 0.95, 0)
	await wait(4.0)
	_aud.set("mood", 0.1)
	_no_gang()
	_go(Vector3(31.4, 0.3, 35.0), Vector3(0, 0, 1), 5.0)
	await wait(0.1)
	_begin("fall")
	_hold(Vector3(28.6, 1.4, 45.6), heart.lerp(Vector3(31.4, 0.6, 42.5), 0.45), 50.0)
	var fell := [false]
	var drive := func() -> Dictionary:
		var state_: int = s.get("state")
		if not fell[0] and pos().z > 40.8:
			fell[0] = true
			s.call("force_bail", "land")
		return {} if state_ == 6 or fell[0] else {"fwd": 1.0}
	await _roll(2.6, drive)
	_dolly(Vector3(31.4, 1.5, 40.2), Vector3(32.4, 1.45, 40.6), heart + Vector3(0.0, 0.0, -0.2), 3.6, 50.0)
	await _roll(3.6, drive)
	_end()


## Off the mega ramp with the Heights crowd under him, and one last look at them.
func _mega() -> void:
	var c: Vector3 = AudienceT.call("nearest", 2, Vector3(99, 0.15, -91))
	var heart := c + Vector3(0, 1.0, 0)
	var top: Vector3 = (city.get("marks") as Dictionary)["mega_top"]
	await _arrive(2, top + Vector3.UP * 0.15, Vector3(-1, 0, 0))
	_begin("mega")
	var drive := func() -> Dictionary:
		var v := {}
		var state_: int = s.get("state")
		if state_ == AIR:
			var air: float = s.get("air_time")
			if pos().x < 115.0 and air > 0.15 and air < 0.3:
				v["flip"] = 1.0
			elif air > 0.55 and air < 1.0:
				v["grab"] = 1.0
		elif pos().x > 112.0:
			v["fwd"] = 1.0
		return v
	# from behind them: he comes down and flies past
	_cut(func() -> Array: return [Vector3(98.8, 2.1, -69.0), Vector3(108.0, 1.8, -73.0).lerp(_him(), 0.15), 58.0])
	await _roll(3.9, drive)
	# and from the gap floor, their faces
	_dolly(Vector3(102.0, 2.1, -75.0), Vector3(103.2, 2.0, -74.6), heart + Vector3(0, -0.1, 0), 3.6, 48.0)
	await _roll(3.6, drive)
	_dolly(Vector3(99.2, 2.3, -74.2), Vector3(98.2, 3.1, -75.4), heart + Vector3(-0.4, -0.2, 0), 3.0, 52.0)
	await _roll(3.0, drive)
	_end()

# ---------------------------------------------------------------- what the player sees

const LINES := { ## the way he most likely comes through, from and to
	"plaza": [Vector3(0, 0.15, 40.4), Vector3(33, 0.15, 40.4)], # the rail along the pit
	"cut": [Vector3(-86, 0.15, 97), Vector3(-126, -5.0, 97)], # in off the street and down the roll-in
	"mega": [Vector3(148, 16.0, -84), Vector3(92, 0.15, -84)], # off the mega ramp
	"arena": [Vector3(98, 6.0, -124), Vector3(98, 6.0, -150)], # across the terrace
	"neon": [Vector3(0, 0.15, -78), Vector3(0, 0.15, -122)], # down the Row
}


func _measure() -> void:
	_aud = crowd.get("audience")
	crowd.set("ambient_gangs", false)
	var spots: Array = AudienceT.get_script_constant_map()["SPOTS"]
	for i in spots.size():
		var name_: String = spots[i][0]
		var line: Array = LINES[name_]
		var said: PackedStringArray = []
		for way: Array in [[line[0], line[1]], [line[1], line[0]]]:
			var from: Vector3 = way[0]
			var to: Vector3 = way[1]
			var dir := ((to - from) * Vector3(1, 0, 1)).normalized()
			_no_gang()
			s.set_physics_process(true)
			put((AudienceT.call("centre", i) as Vector3) + Vector3(0, 0, 500))
			await wait(1.0)
			# first somewhere he is not looking, well off, where they gather as they would for a man on his way; then to the line
			var mid: Vector3 = AudienceT.call("knots", i)[0]
			var off := Vector3.ZERO
			for turn in 16:
				off = mid + Vector3.FORWARD.rotated(Vector3.UP, turn * TAU / 16.0) * 40.0
				if float(AudienceT.call("gap", i, off)) > 32.0 and range(spots.size()).all(func(o: int) -> bool: return o == i or float(AudienceT.call("gap", o, off)) > float(AudienceT.call("gap", i, off)) + 1.0):
					break
			put(off + Vector3.UP * 0.3, off - mid)
			s.set_physics_process(false)
			(main.get("rig") as Node).call("follow")
			var t0 := t
			while (_aud.get("spot") != i or (_aud.get("fans") as Array).size() < _aud.get("wanted")) and t - t0 < 12.0:
				_no_gang()
				await wait(0.2)
			if _aud.get("spot") != i:
				said.append("nobody")
				continue
			put(from + Vector3.UP * 0.1, dir)
			s.set_physics_process(false)
			(main.get("rig") as Node).call("follow")
			var long := from.distance_to(to) / 8.0
			var seen := 0
			var all := 0
			var start := t
			while t - start < long:
				var at := from.lerp(to, (t - start) / long)
				var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 4.0, at + Vector3.DOWN * 8.0, 1)
				var hit := s.get_world_3d().direct_space_state.intersect_ray(down)
				if not hit.is_empty():
					at.y = (hit.position as Vector3).y
				s.global_position = at
				s.set("heading", dir)
				s.set("velocity", dir * 8.0)
				await step()
				all += 1
				seen += int(_in_view() >= 3)
			said.append("%d%%" % roundi(100.0 * seen / maxi(all, 1)))
			s.set_physics_process(true)
		print("SEEN %s: %s one way, %s the other" % [name_, said[0], said[1]])


func _in_view() -> int:
	var cam := root.get_camera_3d()
	var space := s.get_world_3d().direct_space_state
	var n := 0
	for f: Node3D in _aud.get("fans"):
		var chest := f.global_position + Vector3.UP
		if cam.global_position.distance_to(chest) < 25.0 and cam.is_position_in_frustum(chest) and space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, chest, 1)).is_empty():
			n += 1
	return n
