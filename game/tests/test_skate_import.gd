extends SceneTree
## godot --headless --path game --script res://tests/test_skate_import.gd
## Builds skate takes with known joints, board path and event times in Blender, exports them as FBX and BVH the
## ways a pack may arrive, runs tools/skate_import.py on them and holds the clips against the truth.
## Needs blender and python3 with numpy; without them it says so and passes.

const PARENTS: PackedInt32Array = [-1, 0, 1, 2, 3, 2, 5, 6, 2, 8, 9, 0, 11, 12, 0, 14, 15]
const ANKLE := 0.126 ## our ankle above our sole
const FRAME := 1.0 / 60.0
const SHOP_NAMES := "BS HalfCab Flip,BS Kick Flip 180,BS Ollie 180,Backside BigSpin,Bigflip,Boneless,Dismount,FS Pop Shove It,Fakie Flip,\
Fakie Tre Flip,Frankenstein,Front Side 50 50,Front Side Board Slide,Idle Cruise,Idle Stationary,Kickflip,Manual,Mount,Nollie Heel Flip,\
Nose Manual,Ollie,Pop Shove It,Push,Switch No Comply 180,Tic Tac 180,Tre Flip"

var _failed := 0
var _checks := 0
var _rest := PackedVector3Array()
var _canon: Array[Quaternion] = []
var _worst := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("FAIL ", what)


func _exec(program: String, args: PackedStringArray) -> Array:
	var out: Array = []
	var code := OS.execute(program, args, out, true)
	return [code, "".join(out)]


func _wipe(dir: String) -> void:
	for d in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


## The purchased pack, when it is installed: every trick must have been read as what its name says.
func _pack() -> void:
	const HOME := "res://assets/mocap_skate/"
	# clip: flip about the nose, board turn about vertical, body turn (left foot leading; fakie ones pop off the front)
	var made := {"ollie": [0, 0, 0], "kickflip": [-1, 0, 0], "fakie_flip": [-1, 0, 0], "nollie_heel": [1, 0, 0], "tre_flip": [-1, -1, 0],
		"fakie_tre": [-1, 1, 0], "shove": [0, -0.5, 0], "fs_shove": [0, 0.5, 0], "bigspin": [0, -1, -0.5], "bigflip": [-1, -1, -0.5],
		"bs_180": [0, -0.5, -0.5], "bs_flip": [-1, -0.5, -0.5], "half_cab_flip": [-1, 0.5, 0.5], "fs_5050": [0, 0, 0], "fs_boardslide": [0, 0, 0]}
	if SkateClip.open(HOME, "kickflip") == null:
		print("(the purchased pack is not installed here: only synthetic takes are checked)")
		return
	for id: String in made:
		var clip := SkateClip.open(HOME, id)
		_check(clip != null, id + " is in the pack")
		if clip == null:
			continue
		var info := clip.info
		_check([float(info.flip), float(info.shove), float(info.body)] == [float(made[id][0]), float(made[id][1]), float(made[id][2])],
				"%s turns %s %s %s" % [id, info.flip, info.shove, info.body])
		var last := -1.0
		for key: String in ["pop", "peak", "lock", "release", "catch", "land"]:
			if info.events.has(key):
				_check(clip.event(key) >= last, "%s: %s comes in order" % [id, key])
				last = clip.event(key)
		_check(clip.event("land") - clip.event("pop") > 0.3 and clip.event("land") - clip.event("pop") < 1.0, id + " has a believable air time")
	for id: String in ["push_loop", "cruise_loop", "stand_loop", "manual_loop", "nose_manual_loop"]:
		var clip := SkateClip.open(HOME, id)
		_check(clip != null and clip.body.loop, id + " is in the pack and loops")


func _run() -> void:
	if int(_exec("blender", ["--version"])[0]) != 0 or int(_exec("python3", ["-c", "import numpy, PIL"])[0]) != 0:
		print("test_skate_import: PASS (skipped: needs blender, and python3 with numpy and PIL)")
		quit(0)
		return
	_load_rig()
	_pack()
	var tmp := OS.get_cache_dir().path_join("skate_import_test_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(tmp)
	_all(tmp)
	_wipe(tmp)
	var parts := PackedStringArray()
	for key: String in _worst:
		parts.append("%s %.3f" % [key, _worst[key]])
	print("worst: ", "  ".join(parts))
	print("test_skate_import: ", ("PASS (%d checks)" % _checks) if _failed == 0 else "%d of %d FAILED" % [_failed, _checks])
	quit(0 if _failed == 0 else 1)


func _all(tmp: String) -> void:
	var tools := ProjectSettings.globalize_path("res://tools")
	var clips := tmp.path_join("clips")
	var importer := tools.path_join("skate_import.py")
	var made := _exec("blender", ["-b", "--factory-startup", "--python-exit-code", "3", "-P", tools.path_join("skate_blender.py"), "--", "fixture", tmp])
	_check(made[0] == 0 and FileAccess.file_exists(tmp.path_join("truth.json")), "fixtures built: " + String(made[1]).right(400))
	var named := _exec("python3", ["-c", "import sys; sys.path.insert(0, sys.argv[1]); import skate_import as k; n = sys.argv[2].split(','); print(sum(k.pack_entry(x)[2] for x in n), len({k.slug('Motion_Dummy_Male_' + x) for x in n}))", tools, SHOP_NAMES])
	_check(String(named[1]).strip_edges() == "26 26", "the shop's 26 names each find their own clip: " + String(named[1]).right(300))
	var to: PackedStringArray = ["--out", clips, "--sheets", tmp.path_join("sheets")]
	var run := _exec("python3", PackedStringArray([importer, tmp.path_join("good")]) + to)
	_check(run[0] == 0, "import runs: " + String(run[1]).right(600))
	var truth: Variant = JSON.parse_string(FileAccess.get_file_as_string(tmp.path_join("truth.json")))
	if not truth is Dictionary or run[0] != 0:
		return
	var ids := {"kickflip": "kickflip", "kickflip_zup": "kickflip_zup", "kickflip_yup": "kickflip_yup", "goofy_kickflip": "goofy_kickflip",
		"tre_flip": "tre_flip", "pop_shove_it": "shove", "ollie": "ollie", "backside_ollie_180": "bs_180",
		"frontside_boardslide": "fs_boardslide", "push": "push"}
	for key: String in ids:
		var id: String = ids[key]
		var clip := SkateClip.open(clips, id)
		_check(clip != null, id + " loads")
		if clip:
			_against(id, clip, truth[key])
			_check(FileAccess.file_exists(tmp.path_join("sheets/%s.png" % id)), id + " has a preview sheet")
	_check(SkateClip.open(clips, "nothing") == null, "an unknown clip is null")
	for key: String in ["rough_kickflip", "rough_boardslide"]:
		_rough(key, SkateClip.open(clips, key), truth[key])
	_same(clips)
	_loop(clips)
	_clock(SkateClip.open(clips, "kickflip"))
	_mirror(SkateClip.open(clips, "tre_flip"))

	# --- what must be refused, and said clearly
	run = _exec("python3", PackedStringArray([importer, tmp.path_join("bad")]) + to)
	_check(run[0] == 1, "bad exports are reported as failures")
	_check(String(run[1]).contains("shin.L, forearm.R") and String(run[1]).contains("Bone_17"), "unmapped bones are listed: " + String(run[1]))
	_check(String(run[1]).contains("no skateboard found"), "a missing board is named")
	run = _exec("python3", PackedStringArray([importer, tmp.path_join("bare")]) + to)
	_check(run[0] == 1 and String(run[1]).contains("not a bind pose"), "a file without a bind pose is refused: " + String(run[1]))
	_check(SkateClip.open(clips, "kickflip") != null, "a failed import leaves earlier clips alone")
	var again := tmp.path_join("clips2")
	run = _exec("python3", [importer, tmp.path_join("lent"), "--out", again, "--sheets", tmp.path_join("sheets2")])
	var lent := SkateClip.open(again, "kickflip")
	_check(lent != null and String(run[1]).contains("used the one in Ollie.fbx"), "another file lends its bind pose: " + String(run[1]).right(300))
	if lent:
		_against("lent kickflip", lent, truth.kickflip)

	# --- the shop's own layout, zipped as it is downloaded
	var zip := ZIPPacker.new()
	zip.open(tmp.path_join("shop.zip"))
	for folder: String in ["BS Ollie 180", "Tre Flip"]:
		var from := tmp.path_join("shop/Skateboard_Blender").path_join(folder)
		for file in DirAccess.get_files_at(from):
			zip.start_file("Skateboard_Blender/%s/%s" % [folder, file])
			zip.write_file(FileAccess.get_file_as_bytes(from.path_join(file)))
			zip.close_file()
	zip.close()
	var shop := tmp.path_join("clips3")
	run = _exec("python3", [importer, tmp.path_join("shop.zip"), "--out", shop, "--sheets", tmp.path_join("sheets3")])
	_check(run[0] == 0, "the shop zip imports: " + String(run[1]).right(500))
	for pair: Array in [["bs_180", "shop_backside_180"], ["tre_flip", "shop_tre_flip"]]:
		var bought := SkateClip.open(shop, pair[0])
		_check(bought != null, "%s comes out of the shop zip under its own id" % pair[0])
		if bought:
			_against(pair[1], bought, truth[pair[1]])
	var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(shop.path_join("index.json")))
	_check(index is Dictionary and index.size() == 2, "one clip per motion, not one per file")
	run = _exec("python3", [importer, ProjectSettings.globalize_path("res://assets"), "--dry"])
	_check(run[0] != 0 and String(run[1]).contains("public repo"), "raw files inside the repo are refused")


func _note(key: String, value: float) -> void:
	_worst[key] = maxf(_worst.get(key, 0.0), value)


func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## One clip against its truth. Goofy truth is mirrored first: clips always come out regular.
func _against(id: String, clip: SkateClip, t: Dictionary) -> void:
	var flip := -1.0 if t.mirror else 1.0
	var m := Vector3(flip, 1, 1)
	_check(bool(clip.info.mirrored) == bool(t.mirror), id + " knows which foot led")
	_check(is_equal_approx(clip.info.flip, t.flip) and is_equal_approx(clip.info.shove, t.shove) and is_equal_approx(clip.info.body, t.body / 360.0),
			"%s turns: flip %s shove %s body %s" % [id, clip.info.flip, clip.info.shove, clip.info.body])
	_check(absf(clip.info.speed - t.speed) < 0.1, "%s speed %.2f" % [id, clip.info.speed])
	for key: String in t.events:
		var off := absf(clip.event(key) - float(t.events[key]))
		_note("event s", off)
		# where a turn begins and ends is a threshold on a smooth curve: half a frame more
		_check(off < (2.2 if key.begins_with("flip") else 1.6) * FRAME, "%s %s at %.3f, truth %.3f" % [id, key, clip.event(key), t.events[key]])
	for key: String in ["flip_start", "flip_end", "catch", "lock", "pop", "land"]:
		_check(t.events.has(key) or not clip.info.events.has(key), "%s has no business with %s" % [id, key])

	var frames: int = (t.board as Array).size()
	_check(clip.body.frames == frames, "%s %d frames, truth %d" % [id, clip.body.frames, frames])
	var worst := {"arm": 0.0, "leg": 0.0, "elbow": 0.0, "gap": 0.0, "place": 0.0, "turn": 0.0, "at": 0.0, "sink": 0.0, "step": 0.0}
	var pose: Array[Quaternion] = []
	var before: Array[Quaternion] = []
	for f in range(0, mini(frames, clip.body.frames)):
		var time := f * FRAME
		var up := Vector3.UP * clip.lift(time)
		var hips := clip.body.sample(time, pose) + up
		var at := _fk(pose, hips)
		var deck := clip.board(time)
		deck.origin += up
		if f > 0:
			for b in 17:
				worst.step = maxf(worst.step, rad_to_deg(before[b].angle_to(pose[b])))
		before = pose.duplicate()
		# --- limbs point where the actor's did
		var j := func(side: String, bone: String) -> Vector3:
			var s := side if not t.mirror else ("R" if side == "L" else "L")
			return _v(t.joints["CC_Base_%s_%s" % [s, bone]][f]) * m
		for side: String in ["L", "R"]:
			var arm := 5 if side == "L" else 8
			var leg := 11 if side == "L" else 14
			var upper: Vector3 = j.call(side, "Forearm") - j.call(side, "Upperarm")
			var fore: Vector3 = j.call(side, "Hand") - j.call(side, "Forearm")
			worst.arm = maxf(worst.arm, rad_to_deg((at[arm + 1] - at[arm]).angle_to(upper)))
			worst.arm = maxf(worst.arm, rad_to_deg((at[arm + 2] - at[arm + 1]).angle_to(fore)))
			worst.elbow = maxf(worst.elbow, absf(rad_to_deg((at[arm + 1] - at[arm]).angle_to(at[arm + 2] - at[arm + 1]) - upper.angle_to(fore))))
			worst.leg = maxf(worst.leg, rad_to_deg((at[leg + 1] - at[leg]).angle_to(j.call(side, "Calf") - j.call(side, "Thigh"))))
			# --- soles stand off the deck exactly as far as the actor's
			var b := _v(t.board[f]) * m
			var bq := _q(t.board_rot[f], t.mirror)
			var true_foot: Vector3 = bq.inverse() * (j.call(side, "Foot") - b)
			var foot: Vector3 = deck.affine_inverse() * at[leg + 2]
			# (a made-up foot may pass through the deck on its way back up; the importer lifts it clear)
			if absf(true_foot.x) < 0.14 and true_foot.y < 0.13 and true_foot.y > float(t.stand) - 0.004 and (bq * Vector3.UP).y > 0.3:
				worst.gap = maxf(worst.gap, absf((foot.y - ANKLE) - (true_foot.y - float(t.stand))))
				worst.place = maxf(worst.place, Vector2(foot.x - true_foot.x, foot.z - true_foot.z).length())
				worst.sink = maxf(worst.sink, ANKLE - foot.y)
			worst.at = maxf(worst.at, Vector2(deck.origin.x - b.x, deck.origin.y - b.y).length())
			worst.turn = maxf(worst.turn, rad_to_deg(deck.basis.get_rotation_quaternion().angle_to(bq)))
	for key: String in worst:
		_note(key, worst[key])
	_check(worst.arm < 1.0, "%s arms point %.2f deg off" % [id, worst.arm])
	_check(worst.elbow < 1.0, "%s elbows %.2f deg off" % [id, worst.elbow])
	_check(worst.leg < 14.0, "%s thighs point %.2f deg off" % [id, worst.leg])
	_check(worst.gap < 0.012, "%s sole to deck distance off by %.4f m" % [id, worst.gap])
	_check(worst.place < 0.02, "%s feet %.4f m from their place on the deck" % [id, worst.place])
	_check(worst.sink < 0.008, "%s sole %.4f m into the deck" % [id, worst.sink])
	_check(worst.turn < 1.0, "%s board %.2f deg off" % [id, worst.turn])
	_check(worst.at < 0.015, "%s board %.4f m off its path" % [id, worst.at])
	_check(worst.step < 40.0, "%s a bone jumps %.1f deg in a frame" % [id, worst.step])


## Marker noise may blur the moments a little. It may not add, lose or miscount anything.
func _rough(id: String, clip: SkateClip, t: Dictionary) -> void:
	_check(clip != null, id + " loads")
	if clip == null:
		return
	_check(is_equal_approx(clip.info.flip, t.flip) and is_equal_approx(clip.info.shove, t.shove), "%s turns: flip %s shove %s" % [id, clip.info.flip, clip.info.shove])
	for key: String in t.events:
		var off := absf(clip.event(key) - float(t.events[key]))
		_note("rough event s", off)
		_check(off < 2.5 * FRAME, "%s %s at %.3f, truth %.3f" % [id, key, clip.event(key), t.events[key]])
	for key: String in clip.info.events:
		_check(t.events.has(key.rstrip("23")), "%s invents %s" % [id, key])


## Axes, units, file type and bone names must not change the result.
func _same(clips: String) -> void:
	var one := SkateClip.open(clips, "kickflip")
	for id: String in ["kickflip_zup", "kickflip_yup", "goofy_kickflip"]:
		var two := SkateClip.open(clips, id)
		var turned := 0.0
		var moved := 0.0
		var a: Array[Quaternion] = []
		var b: Array[Quaternion] = []
		for f in range(0, one.body.frames, 3):
			moved = maxf(moved, one.body.sample(f * FRAME, a).distance_to(two.body.sample(f * FRAME, b)))
			for i in 17:
				turned = maxf(turned, rad_to_deg(a[i].angle_to(b[i])))
			moved = maxf(moved, one.board(f * FRAME).origin.distance_to(two.board(f * FRAME).origin))
			turned = maxf(turned, rad_to_deg(one.board(f * FRAME).basis.get_rotation_quaternion().angle_to(two.board(f * FRAME).basis.get_rotation_quaternion())))
		_note("variants deg", turned)
		_note("variants m", moved)
		_check(turned < 1.0 and moved < 0.01, "%s differs from the plain FBX by %.2f deg, %.4f m" % [id, turned, moved])


func _loop(clips: String) -> void:
	var clip := SkateClip.open(clips, "push_loop")
	_check(clip != null and clip.body.loop, "the push has a looped twin")
	if clip == null:
		return
	_check(clip.info.events.has("plant_r") and clip.info.events.has("lift_r"), "the loop holds a whole stroke")
	var n := clip.body.frames
	var poses: Array = []
	for f: int in [n - 2, n - 1, 0, 1]:
		var p: Array[Quaternion] = []
		clip.body.sample(f * FRAME, p)
		poses.append(p)
	var seam := 0.0
	for b in 17:
		var near := maxf(rad_to_deg(poses[0][b].angle_to(poses[1][b])), rad_to_deg(poses[2][b].angle_to(poses[3][b])))
		seam = maxf(seam, rad_to_deg(poses[1][b].angle_to(poses[2][b])) - near)
	_note("seam deg", seam)
	_check(seam < 2.0, "loop seam %.2f deg" % seam)


## Our air time laid over the actor's.
func _clock(clip: SkateClip) -> void:
	_check(is_equal_approx(clip.air_time(1.0), clip.event("pop")), "air clock starts at the pop")
	_check(is_equal_approx(clip.air_time(0.0), clip.event("peak")), "air clock is at the peak when he stops rising")
	_check(is_equal_approx(clip.air_time(-1.0), clip.event("land")), "air clock ends at the landing")
	_check(is_equal_approx(clip.air_time(-0.4, 0.0), clip.event("flip_start")), "a late flip starts its turn from the start")
	_check(is_equal_approx(clip.air_time(0.5, 0.9999), lerpf(clip.event("flip_start"), clip.event("catch"), 0.9999)), "and is caught when ours is")
	var last := 0.0
	for i in 41:
		var now := clip.air_time(1.0 - i / 20.0)
		_check(now >= last, "air clock never runs back")
		last = now
	# at the top of our jump the clip itself adds little height: the flight was taken out
	var high := clip.board(clip.event("peak")).origin.y
	_check(high > 0.05 and high < 0.3, "deck %.2f m above our own flight at the peak" % high)


func _mirror(clip: SkateClip) -> void:
	var m := clip.mirrored()
	var t := clip.event("catch")
	var a := clip.board(t)
	var b := m.board(t)
	_check(is_equal_approx(a.origin.x, -b.origin.x) and is_equal_approx(a.origin.z, b.origin.z), "mirrored board path")
	_check((a.basis * Vector3.FORWARD * Vector3(-1, 1, 1)).distance_to(b.basis * Vector3.FORWARD) < 0.001, "mirrored board nose")
	_check(is_equal_approx(m.info.flip, -float(clip.info.flip)) and m.info.stance == "goofy", "mirrored turns")


	# reversed: still regular, still heel or toe edge down, but popped off the other end
	var r := clip.reversed()
	var pose: Array[Quaternion] = []
	var time := clip.event("pop")
	var at := _fk(pose_of(clip, 0.3, pose), clip.body.sample(0.3, pose))
	var other := _fk(pose_of(r, 0.3, pose), r.body.sample(0.3, pose))
	_check(other[13].distance_to(at[16] * Vector3(1, 1, -1)) < 0.001 and other[13].z < other[16].z, "reversed: left foot still leads")
	_check(absf((clip.board(time).basis * Vector3.FORWARD).y + (r.board(time).basis * Vector3.FORWARD).y) < 0.001, "reversed: the other end goes down at the pop")
	_check((r.board(time).basis * Vector3.UP).y > 0.5 and is_equal_approx(r.info.flip, clip.info.flip), "reversed: the flip keeps its direction")


func pose_of(clip: SkateClip, time: float, pose: Array[Quaternion]) -> Array[Quaternion]:
	clip.body.sample(time, pose)
	return pose


func _q(a: Array, mirror: bool) -> Quaternion:
	return Quaternion(a[0], -a[1], -a[2], a[3]) if mirror else Quaternion(a[0], a[1], a[2], a[3])


func _load_rig() -> void:
	var scene: Node3D = (load("res://assets/models/hero.glb") as PackedScene).instantiate()
	var skeleton: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	for bone in Mocap.BONES:
		_rest.append(skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin)
	_canon.resize(17)
	_canon.fill(Quaternion())
	for sx: float in [-1.0, 1.0]:
		var base := 5 if sx < 0.0 else 8
		_canon[base] = Quaternion((_rest[base + 1] - _rest[base]).normalized(), Vector3(sx * 0.13, -1.0, 0.0).normalized())
		_canon[base + 1] = Quaternion((_rest[base + 2] - _rest[base + 1]).normalized(), Vector3(sx * 0.05, -1.0, -0.07).normalized())
		_canon[base + 2] = _canon[base + 1]
	scene.free()


func _fk(pose: Array[Quaternion], hips: Vector3) -> PackedVector3Array:
	var at := PackedVector3Array()
	at.resize(17)
	for i in 17:
		var p := PARENTS[i]
		at[i] = _rest[i] + hips if p < 0 else at[p] + pose[p] * _canon[p] * (_rest[i] - _rest[p])
	return at
