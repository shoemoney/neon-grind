extends SceneTree
## Headless checks for the rigged characters and the procedural animator.

const KINDS: PackedStringArray = ["hero", "thug", "boss", "enforcer", "ped", "ped2"]
const HEIGHTS: Dictionary = {"hero": 1.80, "thug": 1.85, "boss": 1.95, "enforcer": 1.90, "ped": 1.68, "ped2": 1.76}

var fails := 0
var ran := 0 ## rider states that completed


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL: " + what)


func _initialize() -> void:
	_run.call_deferred()


## Stands in for Mocap: only the ids it is given exist.
class FakeClip:
	extends RefCounted
	var length := 1.0
	var loop := true
	var events: Dictionary = {}
	var bend := 0.0 ## radians of spine pitch, to tell clips apart

	func sample(time: float, out: Array[Quaternion]) -> Vector3:
		out.resize(17)
		for i in 17:
			out[i] = Quaternion()
		for i in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]:
			out[i] = Quaternion(Vector3.RIGHT, bend)
		var swing := sin(time / length * TAU) * 0.5
		out[11] = Quaternion(Vector3.RIGHT, swing)
		out[12] = out[11]
		out[13] = out[11]
		out[14] = Quaternion(Vector3.RIGHT, -swing)
		out[15] = out[14]
		out[16] = out[14]
		return Vector3.ZERO


class FakeMocap:
	extends RefCounted
	var clips: Dictionary = {}

	func add(id: String, length: float, loop: bool, bend: float, events: Dictionary = {}) -> void:
		var c := FakeClip.new()
		c.length = length
		c.loop = loop
		c.bend = bend
		c.events = events
		clips[id] = c

	func has(id: String) -> bool:
		return clips.has(id.trim_suffix("_m"))

	func clip(id: String) -> FakeClip:
		return clips.get(id.trim_suffix("_m"))


func _use(source: Object) -> void:
	Humanoid.mocap_source = source
	Humanoid._bank.clear()


func _run() -> void:
	# the procedural fallback first: no clip exists at all
	_use(FakeMocap.new())
	for kind in KINDS:
		_test_kind(kind)
	_test_fake_clips()
	_use(null)
	_test_mocap()
	await _test_rider()
	check(ran >= 11, "rider states did not all run (%d)" % ran)
	print("test_humanoid: %s (%d failures)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(0 if fails == 0 else 1)


func _finite(h: Humanoid, what: String) -> void:
	for bone in Humanoid.BONES:
		var i := h.skeleton.find_bone(bone)
		var q := h.skeleton.get_bone_pose_rotation(i)
		if not (q.is_finite() and h.skeleton.get_bone_pose_position(i).is_finite()):
			check(false, "%s: non-finite pose on %s during %s" % [h.kind, bone, what])
			return


func _step(h: Humanoid, seconds: float, speed: float = 0.0) -> void:
	for n in int(seconds * 60.0):
		h.locomotion(speed, 1.0 / 60.0)
		h.advance(1.0 / 60.0)


func _test_kind(kind: String) -> void:
	var h := Humanoid.create(kind)
	root.add_child(h)
	h.set_process(false)
	check(h.skeleton != null, kind + ": no skeleton")
	if h.skeleton == null:
		h.free()
		return
	for bone in Humanoid.BONES:
		check(h.skeleton.find_bone(bone) >= 0, "%s: missing bone %s" % [kind, bone])
	# the skinned body; loose straps and props are extra, unskinned meshes
	var meshes := h.find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool: return (n as MeshInstance3D).skin != null)
	check(meshes.size() == 1 and (meshes[0] as MeshInstance3D).skin != null, kind + ": mesh is not skinned")
	var box := (meshes[0] as MeshInstance3D).get_aabb()
	check(absf(box.size.y - float(HEIGHTS[kind])) < 0.03, "%s: height %.3f" % [kind, box.size.y])
	check(absf(box.position.y) < 0.02, "%s: feet not at y=0 (%.3f)" % [kind, box.position.y])
	# orientation: faces -Z, so toes are ahead of the ankles and the left hand is at -X
	var rest := func(n: String) -> Vector3: return h.skeleton.get_bone_global_rest(h.skeleton.find_bone(n)).origin
	check((rest.call("hand.L") as Vector3).x < -0.3 and (rest.call("hand.R") as Vector3).x > 0.3, kind + ": left/right swapped")
	var head_z: float = (meshes[0] as MeshInstance3D).mesh.get_faces().size()
	check(head_z > 3000, kind + ": mesh nearly empty")

	_step(h, 1.0)
	_finite(h, "idle")
	check(absf(h.bone_position("foot.L").y - h.ankle_height()) < 0.03, "%s: idle foot floats (%.3f)" % [kind, h.bone_position("foot.L").y])

	for speed: float in [1.4, 5.0]:
		var low := 9.0
		var span := 0.0
		for n in 90:
			h.locomotion(speed, 1.0 / 60.0)
			h.advance(1.0 / 60.0)
			low = minf(low, h.bone_position("foot.L").y)
			span = maxf(span, absf(h.bone_position("foot.L").z - h.bone_position("foot.R").z))
		_finite(h, "locomotion")
		check(low > h.ankle_height() - 0.04, "%s: foot sinks at %.1f m/s (%.3f)" % [kind, speed, low])
		check(span > 0.35, "%s: no stride at %.1f m/s (%.3f)" % [kind, speed, span])

	for action: String in Poses.ACTIONS:
		h.revive()
		h.play_action(action)
		_step(h, 0.4)
		_finite(h, action)
		if action == "fall":
			_step(h, 2.0)
			check(h.downed and h.bone_position("head").y < 0.45, "%s: did not stay down (head %.2f)" % [kind, h.bone_position("head").y])
		elif not Poses.ACTIONS[action].get("loop", false) and not Poses.ACTIONS[action].get("hold", false):
			_step(h, 2.0)
			var after: String = Poses.ACTIONS[action].get("then", "")
			var looping: bool = after != "" and Poses.ACTIONS[after].get("loop", false)
			check(h.current_action() == (after if looping else ""), "%s: %s never ended" % [kind, action])

	if kind == "thug":
		for archetype: String in ["brawler", "pistol", "rider", "brute"]:
			h.set_archetype(archetype)
		check(h.scale.x > 1.1, "brute is not bigger")
		h.set_archetype("brawler", Color("ff2e88"))
	# no T-poses: neither arm past 45 out from the side, never both past 35
	if kind != "hero":
		for action: String in ["", "taunt", "hit_l", "hit_r", "stagger", "shoot", "startle_hop", "startle_shield", "startle_clutch",
				"voss_idle", "voss_point", "voss_beckon", "voss_laugh", "voss_aim", "lean", "crossed", "film", "spray", "cower"]:
			h.revive()
			h.set_pose("ride", 1.0 if action == "" else 0.0)
			if action != "":
				h.play_action(action)
			var worst := 0.0
			var both := 0.0
			for n in 100:
				h.locomotion(1.3 if action == "" and n > 50 else 0.0, 1.0 / 60.0)
				h.advance(1.0 / 60.0)
				var out: Array[float] = []
				for side: String in ["L", "R"]:
					var d := (h.bone_position("forearm." + side) - h.bone_position("upper_arm." + side)).normalized()
					var chest := h.skeleton.get_bone_global_pose(h.skeleton.find_bone("chest")).basis * h.skeleton.get_bone_global_rest(h.skeleton.find_bone("chest")).basis.inverse()
					out.append(rad_to_deg(asin(clampf(d.dot(chest * Vector3(-1 if side == "L" else 1, 0, 0)), -1.0, 1.0))))
				worst = maxf(worst, maxf(out[0], out[1]))
				both = maxf(both, minf(out[0], out[1]))
			check(worst < 46.0 and both < 36.0, "%s: %s arms spread (%.0f, both %.0f)" % [kind, action, worst, both])
		h.set_pose("", 0.0)

	h.revive()
	h.play_action("not_a_real_action")
	check(h.current_action() == "", kind + ": unknown action was not ignored")
	h.play_action("fall")
	_step(h, 1.5)
	h.play_action("getup")
	_step(h, 2.0)
	check(not h.downed and h.bone_position("head").y > 1.0, "%s: getup did not stand him up (%.2f)" % [kind, h.bone_position("head").y])
	h.play_action("tumble")
	_step(h, 3.0)
	check(h.current_action() == "" and h.bone_position("head").y > 1.0, "%s: tumble did not recover" % kind)

	h.revive()
	for pose: String in Poses.LIBRARY:
		h.set_pose(pose, 1.0)
		_step(h, 0.3)
		_finite(h, "pose " + pose)
	h.set_pose("", 0.0)

	h.revive()
	h.position = Vector3.ZERO
	h.ragdoll_launch(Vector3(2, 4, 3))
	var peak := 0.0
	for n in 300:
		h.advance(1.0 / 60.0)
		peak = maxf(peak, h.global_position.y)
	_finite(h, "ragdoll")
	check(peak > 0.3 and absf(h.global_position.y) < 0.05 and h.downed, "%s: ragdoll (peak %.2f end %.2f)" % [kind, peak, h.global_position.y])
	h.free()


func _spine_pitch(h: Humanoid) -> float:
	var up := h.bone_position("neck") - h.bone_position("spine")
	return atan2(-up.z, up.y)


func _test_fake_clips() -> void:
	var fake := FakeMocap.new()
	fake.add("idle_a", 2.0, true, 0.0)
	fake.add("walk_a", 1.0, true, 0.0, {"plant_l": 0.0})
	fake.add("run_a", 0.8, true, -0.1, {"plant_l": 0.0})
	fake.add("punch_a", 0.8, false, -0.3, {"hit": 0.32})
	_use(fake)
	var h := Humanoid.create("thug", 0)
	root.add_child(h)
	h.set_process(false)
	var heard: Array[String] = []
	h.anim_event.connect(func(n: String) -> void: heard.append(n))
	_step(h, 2.0, 1.4)
	_finite(h, "fake walk")
	check(heard.count("plant_l") >= 1 and heard.count("plant_r") >= 1, "no foot plant events %s" % [heard])
	_step(h, 1.0)
	heard.clear()
	var still := _spine_pitch(h)
	h.play_action("punch")
	var last := still
	var jump := 0.0
	for n in 60:
		h.locomotion(0.0, 1.0 / 60.0)
		h.advance(1.0 / 60.0)
		jump = maxf(jump, absf(_spine_pitch(h) - last))
		last = _spine_pitch(h)
	check(heard.count("hit") == 1, "punch clip did not report one hit %s" % [heard])
	check(jump < 0.12, "punch pops (%.3f rad in a frame)" % jump)
	check(h.current_action() == "" and absf(_spine_pitch(h) - still) < 0.05, "punch did not blend out")
	# moving punch: the legs keep walking
	h.play_action("punch")
	var span := 0.0
	for n in 30:
		h.locomotion(1.4, 1.0 / 60.0)
		h.advance(1.0 / 60.0)
		span = maxf(span, absf(h.bone_position("foot.L").z - h.bone_position("foot.R").z))
	check(span > 0.25, "legs stop under a moving punch (%.2f)" % span)
	# a missing id falls back to the procedural pose
	h.play_action("taunt")
	_step(h, 0.5)
	_finite(h, "fallback taunt")
	check(h.current_action() == "taunt", "missing clip did not fall back")
	h.free()


## Whatever real clips are on disk, on every kind.
func _test_mocap() -> void:
	var made: Array[Humanoid] = []
	for kind: String in ["thug", "enforcer", "ped", "ped2", "boss", "brawler", "gunner", "brute", "rider", "ped3", "ped4"]:
		var h := Humanoid.create(kind)
		root.add_child(h)
		h.set_process(false)
		check(h.skeleton != null, kind + ": no skeleton")
		if h.skeleton == null:
			continue
		made.append(h)
		for speed: float in [0.0, 1.4, 5.0]:
			var low := 9.0
			var wide := 0.0
			for n in 120:
				h.locomotion(speed, 1.0 / 60.0)
				h.advance(1.0 / 60.0)
				low = minf(low, minf(h.bone_position("foot.L").y, h.bone_position("foot.R").y))
				wide = maxf(wide, absf(h.bone_position("hand.L").x - h.bone_position("hand.R").x))
			_finite(h, "mocap %.1f" % speed)
			check(low > h.ankle_height() - 0.02, "%s: mocap foot sinks at %.1f (%.3f)" % [kind, speed, low])
			check(wide < 1.3, "%s: arms out at %.1f (%.2f)" % [kind, speed, wide])
		for action: String in Poses.CLIPS:
			h.revive()
			h.play_action(action)
			_step(h, 0.5)
			_finite(h, "mocap " + action)
		h.revive()
		h.play_action("fall")
		_step(h, 4.0)
		check(h.downed and h.bone_position("head").y < 0.6, "%s: mocap fall ends standing (%.2f)" % [kind, h.bone_position("head").y])
		h.play_action("getup")
		_step(h, 3.0)
		check(not h.downed and h.bone_position("head").y > 1.0, "%s: mocap getup (%.2f)" % [kind, h.bone_position("head").y])
		h.revive()
		h.position = Vector3.ZERO
		h.ragdoll_launch(Vector3(0, 4, 4))
		for n in 300:
			h.advance(1.0 / 60.0)
		check(absf(h.global_position.y) < 0.05 and h.downed and not h.ragdolling, "%s: mocap launch (y %.2f)" % [kind, h.global_position.y])
		# unseen bodies still finish what they started
		h.revive()
		h.play_action("hit")
		for n in 20:
			h.advance(0.13, false)
		check(h.current_action() == "", kind + ": action stuck off screen")
		h.free()
	# neighbours never share idle, walk or phase
	var twins := 0
	var people: Array[Humanoid] = []
	for n in 6:
		var h := Humanoid.create("ped")
		root.add_child(h)
		h.set_process(false)
		h.advance(1.0 / 60.0)
		people.append(h)
	for n in 5:
		if not people[n]._base.is_empty() and Humanoid._source().call("ids").size() > 6:
			twins += 1 if people[n]._phase == people[n + 1]._phase else 0
	check(twins == 0, "neighbours move in step")
	for h in people:
		h.free()


func _test_rider() -> void:
	var mock: Node3D = load("res://tests/shot_rider.gd").MockSkater.new()
	root.add_child(mock)
	var script: GDScript = load("res://player/rider_visual.gd")
	check(script != null and script.can_instantiate(), "rider_visual.gd does not compile")
	if script == null or not script.can_instantiate():
		return
	var rider := RiderVisual.new()
	root.add_child(rider)
	rider.setup(mock)
	var states: Array = [[0, {}], [0, {"crouch": 1.0}], [1, {"flip_t": 0.5, "flip_kind": "kickflip"}], [1, {"grab_kind": "indy"}],
		[2, {"grind_kind": "boardslide"}], [3, {}], [4, {}], [5, {}], [6, {"bail_t": 0.4}], [0, {"attacking_t": 0.5}], [0, {"switch_stance": true}]]
	states.append_array([[2, {"grind_kind": "lip stall"}], [3, {"manual_kind": "nose manual"}], [1, {"flip_kind": "kickflip", "flip_t": 1.5}],
		[1, {"body_spin_deg": 90.0}], [1, {"acid_drop": true}], [0, {"balance": 0.95}]])
	states.append_array([[2, {"grind_kind": "nose_stall"}], [2, {"grind_kind": "disaster"}], [1, {"body_varial_t": 0.5}],
		[1, {"grab_kind": "indy_tweak"}], [0, {"flow": 3}]])
	# nearly parallel up vectors once spammed "axis must be normalized"
	for tilt: float in [0.0, 0.00001, 0.0004, 3.14159]:
		var a := Vector3.UP
		var b := Vector3(sin(tilt), cos(tilt), 0.0)
		check(RiderVisual._turn_toward(a, b, 0.5).is_normalized(), "turn_toward %f" % tilt)
	rider.set_glow(Color("ff2e88"))
	rider.play_gesture("brush")
	for s: Array in states:
		mock.reset()
		mock.rotation.y = PI * 0.5 if (s[1] as Dictionary).get("grind_kind", "") == "boardslide" else 0.0
		mock.set("state", s[0])
		for key: String in s[1]:
			mock.set(key, s[1][key])
		for n in 40:
			rider.step(1.0 / 60.0)
		ran += 1
		check(rider.hero.skeleton != null and rider.hero.bone_position("head").is_finite() and rider.board.global_position.is_finite(), "rider state %s" % [s])
		if s[0] == 0 and not (s[1] as Dictionary).has("attacking_t"):
			for side: String in ["L", "R"]:
				var err := rider.foot_error(side)
				check(err < 0.06, "rider: %s foot %.3f m off the deck in %s" % [side, err, s[1]])
	rider.free()
	mock.free()
	await process_frame
