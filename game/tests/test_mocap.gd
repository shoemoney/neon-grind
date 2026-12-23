extends SceneTree
## godot --headless --path game --script res://tests/test_mocap.gd

const IDS := "skate_ride skate_push skate_lean_l skate_lean_r skate_duck skate_jump skate_start skate_stop \
idle_a idle_b idle_c idle_d wait_a talk_a talk_b laugh point wave cheer_a cheer_b dance_a dance_b lean_a drink phone \
walk_a walk_b walk_c walk_d walk_f run_a run_b run_c run_stop \
box_idle punch_a punch_b punch_c combo_a kick_a block_a taunt_a taunt_b shoot_a \
hit_front hit_left hit_right hit_back stagger fall_back fall_front fall_side getup_back getup_front dodge_a dodge_b dive flinch"
const PARENTS: PackedInt32Array = [-1, 0, 1, 2, 3, 2, 5, 6, 2, 8, 9, 0, 11, 12, 0, 14, 15]

var _failed := 0
var _rest := PackedVector3Array()
var _canon: Array[Quaternion] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("FAIL ", what)


func _run() -> void:
	_load_rig()
	var worst_step := 0.0
	var worst_seam := 0.0
	var lowest := INF
	for id in IDS.split(" ", false):
		_check(Mocap.has(id), id + " present")
		var clip := Mocap.clip(id)
		if clip == null:
			_check(false, id + " loads")
			continue
		_check(clip.frames > 1 and clip.length > 0.0, id + " has frames")
		for key: String in clip.events:
			_check(float(clip.events[key]) >= 0.0 and float(clip.events[key]) <= clip.length, "%s event %s inside" % [id, key])
		var frames: Array = []
		var unit := true
		var low := INF
		for f in clip.frames:
			var pose: Array[Quaternion] = []
			var hips := clip.sample(f / clip.fps, pose)
			for q in pose:
				unit = unit and absf(q.length() - 1.0) < 0.001
			frames.append(pose)
			low = minf(low, _lowest_ankle(pose, hips))
		_check(unit, id + " unit quaternions")
		var step := 0.0
		var steps := clip.frames if clip.loop else clip.frames - 1
		for f in steps:
			step = maxf(step, _apart(frames[f], frames[(f + 1) % clip.frames]))
		_check(step <= 40.0, "%s jumps %.1f deg in a frame" % [id, step])
		worst_step = maxf(worst_step, step)
		if clip.loop:
			# the wrap may move as fast as its neighbours do, and no more than 4 degrees beyond
			var last := clip.frames - 1
			var seam := 0.0
			for b in 17:
				var wrap := _deg(frames[last][b], frames[0][b])
				var near := maxf(_deg(frames[last - 1][b], frames[last][b]), _deg(frames[0][b], frames[1][b]))
				seam = maxf(seam, wrap - near)
			_check(seam < 4.0, "%s loop seam %.1f deg" % [id, seam])
			worst_seam = maxf(worst_seam, seam)
		# ankle joint: 0.126 standing on the sole, less only when the foot is tipped over
		_check(low > 0.06, "%s ankle at %.3f m" % [id, low])
		lowest = minf(lowest, low)

		var mirror := Mocap.mirror(id)
		_check(mirror != null and mirror.id == id + "_m" and mirror == Mocap.clip(id + "_m"), id + " mirror")
		var a: Array[Quaternion] = []
		var b: Array[Quaternion] = []
		var ha := clip.sample(clip.length * 0.4, a)
		var hb := mirror.sample(clip.length * 0.4, b)
		_check(is_equal_approx(ha.x, -hb.x) and _deg(a[5], Quaternion(b[8].x, -b[8].y, -b[8].z, b[8].w)) < 0.5, id + " mirrored sides")

	_check(Mocap.clip("nope") == null and Mocap.clip("nope_m") == null and not Mocap.has("nope"), "missing id is null")
	_check(Mocap.ids().size() == IDS.split(" ", false).size(), "id count %d" % Mocap.ids().size())

	var clip := Mocap.clip("walk_a")
	var out: Array[Quaternion] = []
	out.resize(17)
	var start := Time.get_ticks_usec()
	for i in 20000:
		clip.sample(i * 0.0137, out)
	var each := (Time.get_ticks_usec() - start) / 20000.0
	_check(each < 15.0, "sample() %.2f us" % each)

	print("clips %d  worst frame step %.1f deg  worst seam excess %.2f deg  lowest ankle %.3f m  sample %.2f us" % [Mocap.ids().size(), worst_step, worst_seam, lowest, each])
	print("test_mocap: ", "PASS" if _failed == 0 else "%d FAILED" % _failed)
	quit(0 if _failed == 0 else 1)


func _deg(a: Quaternion, b: Quaternion) -> float:
	return rad_to_deg(2.0 * acos(clampf(absf(a.dot(b)), 0.0, 1.0)))


func _apart(a: Array, b: Array) -> float:
	var most := 0.0
	for i in 17:
		most = maxf(most, _deg(a[i], b[i]))
	return most


func _load_rig() -> void:
	var body: Node3D = (load("res://assets/models/hero.glb") as PackedScene).instantiate()
	var skeleton: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	for bone in Mocap.BONES:
		_rest.append(skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin)
	_canon.resize(17)
	_canon.fill(Quaternion())
	for sx: float in [-1.0, 1.0]:
		var base := 5 if sx < 0.0 else 8
		_canon[base] = Quaternion((_rest[base + 1] - _rest[base]).normalized(), Vector3(sx * 0.13, -1.0, 0.0).normalized())
		_canon[base + 1] = Quaternion((_rest[base + 2] - _rest[base + 1]).normalized(), Vector3(sx * 0.05, -1.0, -0.07).normalized())
		_canon[base + 2] = _canon[base + 1]
	body.free()


func _lowest_ankle(pose: Array[Quaternion], hips: Vector3) -> float:
	var pos := PackedVector3Array()
	pos.resize(17)
	for i in 17:
		var p := PARENTS[i]
		if p < 0:
			pos[i] = _rest[i] + hips
		else:
			pos[i] = pos[p] + pose[p] * _canon[p] * (_rest[i] - _rest[p])
	return minf(pos[13].y, pos[16].y)
