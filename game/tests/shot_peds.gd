extends "res://tests/play_boss.gd"
## The people by the riding line, from a lens where the chase camera would be: calm, then after a big bank, at three knots
## of the plaza, one of the mega ramp and one of Neon Row. Then the numbers: the least room between two of them and how many
## stand as the man beside them does, while he rides up to them again and again.
## Stills: OUTDIR=dir tools/shot.sh res://tests/shot_peds.gd /tmp/x.png   Headless: the numbers only.

const VIEWS := [["plaza_a", 0, 2], ["plaza_b", 0, 3], ["plaza_c", 0, 1], ["mega", 2, 1], ["neon", 4, 0]]
const LIMBS := [["upper_arm.L", "forearm.L"], ["forearm.L", "hand.L"], ["upper_arm.R", "forearm.R"], ["forearm.R", "hand.R"],
	["thigh.L", "shin.L"], ["thigh.R", "shin.R"], ["hips", "chest"]]

var AudienceT: GDScript
var _cam: Camera3D
var _least := 99.0
var _fan_least := 99.0 ## the same, where one of them watches on his feet
var _behind := 0 ## samples of two of them one right before the other as the lens sees it
var _fan_pairs := 0
var _close := 0 ## samples of a pair nearer than 0.5 m
var _pairs := 0
var _same := 0


func _run() -> void:
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 5)
	if not await boot():
		quit(1)
		return
	AudienceT = load("res://ai/audience.gd")
	var out := OS.get_environment("OUTDIR")
	var draws := DisplayServer.get_name() != "headless"
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.fov = 62.0
	root.add_child(_cam)
	var aud: Node3D = crowd.get("audience")
	crowd.set("ambient_gangs", false)
	var spots: Array = AudienceT.get_script_constant_map()["SPOTS"]
	for v: Array in VIEWS:
		var i: int = v[1]
		var knots: Array = AudienceT.call("knots", i)
		var at: Vector3 = knots[int(v[2]) % knots.size()]
		var line: Array = spots[i][1]
		var near := at + Vector3.FORWARD * 99.0
		for k in line.size() - 1:
			var p := Geometry3D.get_closest_point_to_segment(at, line[k], line[k + 1])
			if at.distance_to(p) < at.distance_to(near):
				near = p
		var front := ((near - at) * Vector3(1, 0, 1)).normalized()
		var side := front.cross(Vector3.UP)
		var others := {}
		for o in spots.size():
			if o != i:
				others[o] = 1e9
		aud.set("_shunned", others)
		put(at + front * 45.0 + Vector3.UP * 0.3)
		_look(at + front * 60.0 + Vector3.UP * 3.0, at + front * 90.0)
		var t0 := t
		while (aud.get("spot") != i or (aud.get("fans") as Array).size() < aud.get("wanted")) and t - t0 < 15.0:
			await wait(0.2)
		if aud.get("spot") != i:
			print("FILM %s: nobody (spot %d)" % [v[0], aud.get("spot")])
			continue
		put(at + front * 7.5 + side * 3.0 + Vector3.UP * 0.3, -front)
		var eye := at + front * 4.6 + side * 1.2 + Vector3.UP * 1.9
		_look(eye, at + Vector3.UP * 1.0)
		await _watch(7.0)
		if draws:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/%s_calm.jpg" % [out, v[0]], 0.93)
		g.emit_signal("combo_banked", 9000, "x")
		await _watch(1.7)
		if draws:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/%s_cheer.jpg" % [out, v[0]], 0.93)
		var doing: PackedStringArray = []
		for f: Node3D in aud.get("fans"):
			if f.global_position.distance_to(at) < 6.0:
				doing.append("%s%s%s@%.1f" % [f.get("clip"), "(sit)" if f.get("seated") else "", "+" + str(f.call("holds")) if f.call("holds") != "" else "", f.global_position.distance_to(eye)])
		print("FILM doing %s: %s" % [v[0], " ".join(doing)])
		# he comes at them and goes again, three times
		for n in 3:
			put(at + front * 6.0 - side * 4.0 + Vector3.UP * 0.3, side)
			s.set("velocity", (side * 1.0 - front * 0.55).normalized() * 7.0)
			await _watch(1.6)
			put(at + front * 9.0 + side * 3.0 + Vector3.UP * 0.3, -front)
			await _watch(4.0)
		put(at + Vector3(0, 0.3, 500))
		await wait(1.0)
	print("FILM numbers least=%.2f m  nearer_than_0.5=%d  watchers_least=%.2f m  one_before_the_other=%.1f%%  same_pose_as_neighbour=%.1f%% (%d of %d)" % [_least, _close, _fan_least, 100.0 * _behind / maxi(_fan_pairs, 1), 100.0 * _same / maxi(_pairs, 1), _same, _pairs])
	quit()


func _look(from: Vector3, to: Vector3) -> void:
	_cam.look_at_from_position(from, to)
	_cam.current = true


func _watch(seconds: float) -> void:
	for n in ceili(seconds / 0.25):
		_look(_cam.global_position, _cam.global_position - _cam.global_basis.z)
		await wait(0.25)
		_count()


func _count() -> void:
	var all: Array = (crowd.get("actors") as Array).filter(func(a: Node3D) -> bool: return a.get("alive") and str(a.get("kind")).begins_with("ped") and a.global_position.distance_to(_cam.global_position) < 30.0)
	for i in all.size():
		for j in range(i + 1, all.size()):
			var a: Node3D = all[i]
			var b: Node3D = all[j]
			var d := a.global_position - b.global_position
			if absf(d.y) > 1.0:
				continue
			var flat := Vector2(d.x, d.z).length()
			_least = minf(_least, flat)
			_close += int(flat < 0.5)
			if a.get("aud") != null and b.get("aud") != null:
				_fan_least = minf(_fan_least, flat)
				var seen := _cam.global_basis.x * Vector3(1, 0, 1)
				_fan_pairs += int(flat < 1.8)
				_behind += int(flat < 1.8 and absf(Vector3(d.x, 0, d.z).dot(seen.normalized())) < 0.45)
			if flat > 2.2 or a.get("mode") != 0 or b.get("mode") != 0 or not _in_picture(a) or not _in_picture(b):
				continue
			var pa := _pose(a)
			var pb := _pose(b)
			if pa.is_empty() or pb.is_empty():
				continue
			var off := 0.0
			var worst := 0.0
			for k in pa.size():
				var angle := rad_to_deg((pa[k] as Vector3).angle_to(pb[k]))
				off += angle / pa.size()
				worst = maxf(worst, angle)
			_pairs += 1
			_same += int(off < 12.0 and worst < 30.0)


## Nobody poses a body the lens does not see.
func _in_picture(a: Node3D) -> bool:
	return _cam.is_position_in_frustum(a.global_position + Vector3.UP) and a.global_position.distance_to(_cam.global_position) < 18.0


## Which way each limb and the trunk point, as he himself sees it.
func _pose(a: Node3D) -> Array:
	var vis := a.get("vis") as Humanoid
	if vis == null or vis.skeleton == null:
		return []
	var out: Array = []
	for limb: Array in LIMBS:
		var from := vis.skeleton.find_bone(limb[0])
		var to := vis.skeleton.find_bone(limb[1])
		out.append((vis.skeleton.get_bone_global_pose(to).origin - vis.skeleton.get_bone_global_pose(from).origin).normalized())
	return out
