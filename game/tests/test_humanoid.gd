extends SceneTree
## Headless checks for the rigged characters and the procedural animator.

const KINDS: PackedStringArray = ["hero", "thug", "boss", "enforcer", "ped", "ped2"]
const HEIGHTS: Dictionary = {"hero": 1.80, "thug": 1.85, "boss": 1.95, "enforcer": 1.90, "ped": 1.68, "ped2": 1.76}

## How far (m) a worn item may stand off its body, and sink into it, while standing: [gap, depth].
## [gap, depth] in metres a worn thing may be off the body; anything not listed gets 4 cm.
const FIT: Dictionary = {}
## Extra while moving; anything not listed gets 2 cm because cloth shifts when the arms work. The sculpt has
## no back below the sniper's braid, and the braid goes forward with her head while the rifle stays put.
const FIT_MOVING: Dictionary = {"rifle": Vector2(0.045, 0.02)}

var fails := 0
var ran := 0 ## rider states that completed


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL: " + what)


func _initialize() -> void:
	_run.call_deferred()


## Voss and the hero have faces that move; on everybody else the same calls do nothing.
func _test_face(h: Humanoid, kind: String) -> void:
	h.set_jaw(1.0)
	h.set_lids(1.0)
	h.set_gaze(10.0, 5.0)
	h.set_brows(1.0, -1.0)
	h.set_mouth(1.0)
	h.look_at_point(Vector3(0, 1, -5))
	h.blink()
	h.feel("grin")
	if kind != "boss" and kind != "hero":
		check(h.face == null, kind + ": has a face nobody made")
		return
	check(h.face != null, kind + ": no face")
	if h.face == null:
		return
	var at := func(bone: String, p: Vector3) -> Vector3:
		var i := h.skeleton.find_bone(bone)
		return h.skeleton.get_bone_global_pose(h.skeleton.get_bone_parent(i)).affine_inverse() * h.skeleton.get_bone_global_pose(i) * h.skeleton.get_bone_global_rest(i).affine_inverse() * p
	var tall := h.skeleton.get_bone_global_rest(h.skeleton.find_bone("jaw")).origin
	var chin := Vector3(0, tall.y - 0.08, -0.12)
	var open: Vector3 = at.call("jaw", chin)
	var lip: Vector3 = at.call("mouth.L", Vector3(-0.024, tall.y - 0.03, -0.12))
	h.set_jaw(0.0)
	h.set_mouth(0.0)
	var drop := open.distance_to(at.call("jaw", chin))
	var grin := lip.distance_to(at.call("mouth.L", Vector3(-0.024, tall.y - 0.03, -0.12)))
	check(drop > 0.015 and drop < 0.05, "%s: the chin moves %.3f m when his mouth opens" % [kind, drop])
	check(grin > 0.004 and grin < 0.015, "%s: the corner of his mouth moves %.3f m in a smile" % [kind, grin])
	# driven: held while the calls come, then his own again
	for n in 60:
		h.set_lids(0.0)
		h.advance(1.0 / 60.0)
		check(h.face._lids == 0.0, kind + ": blinks while somebody else has his lids")
	var blinks := 0
	var was := 0.0
	for n in 60 * 30:
		h.advance(1.0 / 60.0)
		if h.face._lids > 0.9 and was <= 0.9:
			blinks += 1
		was = h.face._lids
	check(blinks >= 5 and blinks <= 22, "%s: %d blinks in half a minute" % [kind, blinks])
	h.feel("grimace", 0.5)
	_step(h, 0.4)
	check(h.face._brows.x < -0.4 and h.face._jaw > 0.1, kind + ": no grimace")
	_step(h, 2.0)
	check(absf(h.face._brows.x) < 0.1 and h.face._jaw < 0.05, kind + ": the grimace stays")
	if kind == "boss":
		for part: String in ["Worn_gauntlet", "Worn_mouth"]:
			check(h.find_child(part, true, false) != null, "Voss: no " + part)


## A gesture is over when it is over: everybody goes back to an idle of their own. Only Voss, who has
## a throne to stand by, goes on to his loop.
func _test_gestures_end(h: Humanoid, kind: String, how: String) -> void:
	for action: String in ["point", "laugh", "talk", "wave", "taunt", "drink"]:
		h.revive()
		h.play_action(action)
		check(h.current_action() == action, "%s, %s: %s did not start" % [kind, how, action])
		var lent := ""
		for n in 300:
			h.locomotion(0.0, 1.0 / 60.0)
			h.advance(1.0 / 60.0)
			if h.current_action().begins_with("voss_"):
				lent = h.current_action()
		if kind == "boss" and action in ["point", "laugh"]:
			check(h.current_action() == "voss_idle", "Voss, %s: \"%s\" after %s, not his own idle" % [how, h.current_action(), action])
		else:
			check(lent == "" and h.current_action() == "", "%s, %s: still in \"%s\" 5 s after %s" % [kind, how, h.current_action(), action])
	h.revive()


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
	People.off = true # our own sculpts first: they are what the public build shows
	# the procedural fallback first: no clip exists at all
	_use(FakeMocap.new())
	for kind in KINDS:
		_test_kind(kind)
	_test_fake_clips()
	_use(null)
	_test_mocap()
	_test_variety()
	_test_crew()
	_test_motion()
	_test_joints()
	_test_fit()
	_test_braid()
	_test_brolly()
	_test_street()
	_test_people()
	_test_fighters()
	_test_hero_hands()
	_test_phone()
	await _test_detail()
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
	var meshes := h.find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool: return (n as MeshInstance3D).skin != null and not n.name.begins_with("Worn_") and n.name != "Head")
	check(meshes.size() == 1 and (meshes[0] as MeshInstance3D).skin != null, kind + ": mesh is not skinned")
	var box := (meshes[0] as MeshInstance3D).get_aabb()
	check(absf(box.size.y - float(HEIGHTS.get(h.model_kind, Outfit.fit(h.model_kind).get("height", 0.0)))) < 0.03, "%s: height %.3f" % [kind, box.size.y])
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
			var own: Dictionary = Poses.ACTIONS.get("voss_" + action, {}) if kind == "boss" else {}
			var after: String = own.get("then", Poses.ACTIONS[action].get("then", ""))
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

	_test_gestures_end(h, kind, "without clips")
	_test_face(h, kind)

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
		_test_gestures_end(h, kind, "with clips")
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


func _person(kind: String, id: int = 0) -> Humanoid:
	var h := Humanoid.create(kind, id)
	root.add_child(h)
	h.set_process(false)
	return h


## Neighbours of one kind differ in clothes and build, and each enemy class carries its own shape.
func _test_variety() -> void:
	for kind: String in Outfit.WARDROBE:
		var seen := {}
		var last := {}
		var low := 9.0
		var high := 0.0
		for id in 24:
			var look := Outfit.pick(kind, id)
			if look.has("crew"):
				continue # _test_crew
			for slot: Array in [["top", 0], ["legs", 1], ["hair", 2]]:
				check(int(look[slot[0]]) < (Outfit.WARDROBE[kind][slot[1]] as Array).size(), "%s: no such %s" % [kind, slot[0]])
			if not last.is_empty():
				var tops: int = (Outfit.WARDROBE[kind][0] as Array).size()
				check((look.top != last.top or tops == 1) and absf(float(look.tall) - float(last.tall)) > 0.01, "%s: %d looks like his neighbour" % [kind, id])
			last = look
			seen["%d/%d/%d/%s" % [look.top, look.legs, look.hair, look.worn]] = true
			low = minf(low, look.tall)
			high = maxf(high, look.tall)
		if Crew.ROLES.get(kind, "") in ["fists", "guns", "wheels", "walls"] and Crew.ready():
			continue
		check(seen.size() >= (3 if kind == "enforcer" else 6), "%s: only %d outfits in 24 people" % [kind, seen.size()])
		check(high - low > 0.05 and low > 0.94 and high < 1.06, "%s: heights %.2f..%.2f" % [kind, low, high])
		var h := _person(kind)
		check(h._mesh.mesh.surface_get_material(0) is ShaderMaterial, kind + ": not on the character shader")
		check(h._mesh.get_instance_shader_parameter("top_tint") != null, kind + ": clothes not coloured")
		check(h._curls[0] >= 0 and h._curls[3] >= 0, kind + ": hands cannot close")
		h.free()
	for pair: Array in [["brawler", "chain"], ["rider", "batons"], ["rider", "lamp"], ["thug", "spikes"], ["gunner", "rifle"], ["brute", "stacks"], ["enforcer", "radio"], ["boss", "mantle"]]:
		var h := _person(pair[0])
		check(h._worn.any(func(m: MeshInstance3D) -> bool: return m.name.contains(pair[1])), "%s: no %s" % pair)
		h.free()
	var ped := _person("ped", 3)
	ped.set_outfit(4)
	check(ped.outfit.top == Outfit.own("ped", 4).top, "set_outfit did not change the coat")
	ped.free()
	# the crowd dresses everybody again by a number of its own
	for kind: String in Humanoid.STREET:
		for person in (Crew.size(kind) if Crew.has(kind) else 1):
			var h := _person(kind, person)
			var made: bool = h.outfit.has("crew")
			for id in 24:
				h.set_outfit(id)
				check(h.outfit.has("crew") == made, "%s %d: another person after set_outfit(%d)" % [kind, person, id])
				if not made:
					for slot: Array in [["top", 0], ["legs", 1], ["hair", 2]]:
						check(int(h.outfit[slot[0]]) < (Outfit.WARDROBE[h.model_kind][slot[1]] as Array).size(), "%s: set_outfit(%d) asks for a %s that is not there" % [kind, id, slot[0]])
			h.free()


## The crew is put together from parts: enough looks, no twins in a fight, every head on its neck.
func _test_crew() -> void:
	if not Crew.ready():
		check(false, "crew: heads.glb or crew.json is missing")
		return
	for kind: String in Crew.ROLES:
		var seen := {}
		var strong := 0
		var jackets := 0
		var shapes := {}
		var covered := 0
		for i in Crew.size(kind):
			var l := Crew.look(kind, i)
			if l.is_empty():
				continue
			seen["%s+%s %s" % [l.body, l.head, l.paint]] = true
			check(Outfit.has(l.body) and not Crew.facts(l.body).is_empty() and not Crew.facts(l.head).is_empty(), "%s %d: unknown part" % [kind, i])
			if not kind.begins_with("ped"): # the crew's pink is a real part of the outfit on two of three, and on the rest a scarf or a sleeve
				var pink := func(c: Color) -> bool: return c.a > 0.0 and c.s > 0.55 and c.h > 0.85 and c.h < 0.97
				var half: bool = pink.call(l.paint[0]) or (int(l.cloth) in [Crew.PANELS, Crew.HALVES, Crew.YOKE, Crew.VEST, Crew.SASH] and pink.call(l.second)) or int(l.marks) & (Crew.PRINT_FRONT | Crew.BIG) == Crew.PRINT_FRONT | Crew.BIG
				strong += int(half)
				jackets += int(pink.call(l.paint[0]))
				shapes["%s %s %s %.1f" % [l.body, l.wears.has("hood"), int(l.marks) & Crew.SHORTS != 0, snappedf(l.get("tall", 1.0), 0.1)]] = true
				check(half or l.wears.has("scarf") or int(l.marks) & Crew.SLEEVE != 0, "%s %d: no pink one could see at eight metres" % [kind, i])
				check(not int(l.cloth) in [Crew.STRIPES, Crew.PLAID, Crew.PLAIN] or l.wears.has("scarf"), "%s %d: dressed like a passer-by" % [kind, i])
				check(not l.wears.has("spikes") or l.body in ["thug", "brute"], "%s %d: arm plates over a jacket stand off it" % [kind, i])
				covered += int(l.head == "ped2" or l.wears.has("snout"))
		if not kind.begins_with("ped"):
			# wave 6: one gang, but not in one jacket. Pink is on everybody (above), as a real part of the top on half of them, and as the jacket itself on one
			check(strong * 2 >= Crew.size(kind), "%s: only %d of %d in the crew's pink" % [kind, strong, Crew.size(kind)])
			check(jackets <= 1, "%s: %d pink jackets" % [kind, jackets])
			check(shapes.size() >= (6 if kind != "brute" else 4), "%s: only %d outlines" % [kind, shapes.size()])
			check(covered * 4 <= Crew.size(kind), "%s: %d covered faces" % [kind, covered])
		check(seen.size() >= (8 if not kind.begins_with("ped") else 3), "%s: only %d looks" % [kind, seen.size()])
	# a fight of the game's own making: nobody has a twin, also not among those who come for the fallen
	Humanoid._spawned = 0
	var fight: Array[Humanoid] = []
	for wave in 4:
		for kind: String in ["brawler", "gunner", "rider", "thug", "brute", "brawler", "brawler"]:
			var h := Humanoid.create(kind)
			root.add_child(h)
			h.set_process(false)
			fight.append(h)
		var faces := {}
		for h in fight:
			var key := "%s/%d" % [Crew.ROLES[h.kind], h.outfit.top]
			check(not faces.has(key), "wave %d: two of %s" % [wave, key])
			faces[key] = true
		for n in 5:
			fight.pop_at((n * 3) % fight.size()).free()
	for h in fight:
		h.free()
	# eight at once: hardly a face twice, whatever their roles
	var heads := {}
	var eight: Array[Humanoid] = []
	for kind: String in ["brawler", "gunner", "rider", "thug", "brute", "brawler", "brawler", "gunner"]:
		var h := Humanoid.create(kind)
		root.add_child(h)
		h.set_process(false)
		eight.append(h)
	for h in eight:
		heads[h.outfit.crew.head] = true
	for one: String in Crew.ONE_ONLY:
		check(int(Crew._faces.get(one, 0)) <= 1, "crew: %d of the head %s in one fight" % [Crew._faces.get(one, 0), one])
	check(heads.size() >= 7, "crew: only %d different heads among eight" % heads.size())
	for h in eight:
		h.free()
	for role: String in Crew._out:
		for n: int in Crew._out[role]:
			check(n >= 0 and n <= 1, "crew: count of %s is off (%d)" % [role, n])
	# the head sits where the body's own was, in every pose
	for kind: String in Crew.ROLES:
		for i in Crew.size(kind):
			var h := _person(kind, i)
			if h._head != null:
				check(h._head.skin.get_bind_count() == 3 and h._head.mesh.surface_get_material(0) is ShaderMaterial, "%s %d: head not dressed" % [kind, i])
				check(h._mesh.get_instance_shader_parameter("garb").w == 1.0, "%s %d: two heads" % [kind, i])
				var at := Crew.seat(h.model_kind, h.outfit.crew.head)
				var box := at * h._head.get_aabb()
				var top := box.end.y
				var own: float = Outfit.fit(h.model_kind).height
				check(top > own - 0.16 and top < own + 0.28, "%s %d: top of the head at %.2f, body %.2f" % [kind, i, top, own])
				h.play_action("fall")
				_step(h, 2.0)
				_finite(h, "crew")
			h.free()


## Somebody of this kind who wears `item` and is as tall (or as short) as they come.
func _wearer(kind: String, item: String, tallest: bool) -> int:
	var best := -1
	var size := 0.0
	for id in 400:
		var look := Outfit.pick(kind, id)
		if not look.has("crew") and look.worn == item and (best < 0 or (float(look.tall) * float(look.wide) > size) == tallest):
			best = id
			size = float(look.tall) * float(look.wide)
	return best


## The skinned surface near the worn things, on the CPU: [points, normals] in metres.
func _surface(h: Humanoid) -> Array:
	var body := _skinned(h, h._mesh, h._head != null)
	if h._head:
		var head := _skinned(h, h._head, false)
		for i in 3:
			body[i].append_array(head[i])
	return body


func _skinned(h: Humanoid, mi: MeshInstance3D, headless: bool, from: float = 0.52) -> Array:
	var arrays := mi.mesh.surface_get_arrays(0)
	var gone: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if headless else PackedColorArray()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var place: Array[Transform3D] = []
	for i in mi.skin.get_bind_count():
		var bone := mi.skin.get_bind_bone(i)
		if bone < 0:
			bone = h.skeleton.find_bone(mi.skin.get_bind_name(i))
		place.append(h.skeleton.get_bone_global_pose(bone) * mi.skin.get_bind_pose(i))
	var per := bones.size() / verts.size()
	var points := PackedVector3Array()
	var facing := PackedVector3Array()
	var hair := PackedByteArray()
	var locks: Array[bool] = []
	for i in mi.skin.get_bind_count():
		var bone := String(mi.skin.get_bind_name(i))
		locks.append(bone == "head" or (bone.begins_with("swing_") and not bone.contains("coat")))
	for v in verts.size():
		if verts[v].y < h.height * from or (headless and gone[v].g > 0.5):
			continue
		var p := Vector3.ZERO
		var n := Vector3.ZERO
		var mane := 0.0
		for k in per:
			var w := weights[v * per + k]
			if w > 0.0:
				if locks[bones[v * per + k]]:
					mane += w
				var xf := place[bones[v * per + k]]
				p += (xf * verts[v]) * w
				n += (xf.basis * normals[v]) * w
		points.append(p * h._build_scale)
		facing.append(n)
		hair.append(int(mane > 0.15))
	return [points, facing, hair]


## Where the contact points of a worn thing are in this pose.
func _posed(h: Humanoid, worn: MeshInstance3D, touch: PackedVector3Array) -> PackedVector3Array:
	if worn.skin == null:
		var bone := h.skeleton.find_bone((worn.get_parent() as BoneAttachment3D).bone_name)
		return h.skeleton.get_bone_global_pose(bone) * worn.transform * touch
	var out := PackedVector3Array()
	var grips: Array = worn.mesh.get_meta("grips")
	for i in touch.size():
		var p := Vector3.ZERO
		var total := 0.0
		for n in worn.skin.get_bind_count():
			var w: float = grips[i][n]
			total += w
			p += (h.skeleton.get_bone_global_pose(h.skeleton.find_bone(worn.skin.get_bind_name(n))) * worn.skin.get_bind_pose(n) * touch[i]) * w
		out.append(p / total)
	return out


## Nothing worn may float off the body or sink into it: every kind, every item, the biggest and the
## smallest wearer, standing, in the middle of a punch, running and lying down.
## A closed joint keeps its flesh: how thick the leg is through the kneecap and the arm through the elbow, bent and straight.
func _test_joints() -> void:
	var h := _person("hero", 7)
	check(h.joints != null, "hero: no bend bones, run tools/hero_joints.py")
	if h.joints == null:
		h.free()
		return
	var sk := h.skeleton
	for row: Array in [["thigh.L", "shin.L", -130.0, 0.72], ["thigh.R", "shin.R", -130.0, 0.72], ["upper_arm.R", "forearm.R", 110.0, 0.72]]:
		var thick: Array[float] = []
		var joint := sk.find_bone(row[1])
		for deg: float in [0.0, row[2]]:
			for bone in Humanoid.BONES:
				var i := sk.find_bone(bone)
				sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion())
			var whole := sk.get_bone_global_rest(joint).basis.orthonormalized()
			sk.set_bone_pose_rotation(joint, sk.get_bone_rest(joint).basis.get_rotation_quaternion() * (whole.inverse() * Basis(Vector3.RIGHT, deg_to_rad(deg)) * whole).get_rotation_quaternion())
			h.joints.apply(sk)
			var at := sk.get_bone_global_pose(joint).origin
			var up := (sk.get_bone_global_pose(sk.find_bone(row[0])).origin - at).normalized()
			var down := sk.get_bone_global_pose(joint).basis.y.normalized()
			var half := (up + down).normalized() if deg != 0.0 else Vector3(0, 0, 1.0 if deg_to_rad(row[2]) < 0.0 else -1.0)
			var across := up.cross(half).normalized()
			# from the joint outward, away from the fold: that is what used to go flat
			var most := 0.0
			for p: Vector3 in _skinned(h, h._mesh, false, 0.0)[0]:
				var d := p - at
				if absf(d.dot(across)) < 0.02 and absf(d.dot(half.cross(across))) < 0.02 and d.length() < 0.2:
					most = maxf(most, -d.dot(half))
			thick.append(most)
		check(thick[1] > thick[0] * float(row[3]), "%s: %.0f mm outside the joint when straight, %.0f when closed" % [row[1], thick[0] * 1000.0, thick[1] * 1000.0])
	# left alone he looks about, and his head goes with it, a little; whoever drives his eyes has them for himself
	var most_turn := 0.0
	var looks := {}
	for n in 1200:
		h.face.step(1.0 / 60.0)
		most_turn = maxf(most_turn, h.face.nod.get_angle())
		looks[snappedf(h.face._look.x, 1.0)] = true
	check(most_turn > deg_to_rad(4.0) and most_turn < deg_to_rad(20.0) and looks.size() >= 4, "hero: idle head %.0f degrees, %d looks in 20 s" % [rad_to_deg(most_turn), looks.size()])
	for n in 120:
		h.face.gaze(5.0, 0.0)
		h.face.step(1.0 / 60.0)
	check(h.face.nod.get_angle() < deg_to_rad(1.0), "hero: looks about while somebody else has his eyes")
	h.free()


func _test_fit() -> void:
	var report := OS.get_environment("FIT") != ""
	for kind: String in Outfit.WORN:
		var sizes := Outfit.fit(kind)
		for key: String in ["face", "eye", "brow", "top", "torso", "arm", "map", "height", "mean"]:
			check(sizes.has(key), "%s: fit.json has no %s" % [kind, key])
		check(float(sizes.get("face", 0.0)) > 0.055 and float(sizes.get("face", 0.0)) < float(sizes.eye.w), "%s: face %.3f wide, head %.3f" % [kind, sizes.get("face", 0.0), sizes.eye.w])
		var items: Array = (Outfit.WORN[kind] as Array)[0].duplicate()
		var made := 0
		for i in (Crew.size(kind) if Crew.has(kind) and kind != "thug" else 0):
			made += int(not Crew.look(kind, i).is_empty())
		if Crew.ROLES.get(kind, "") in ["fists", "guns", "wheels", "walls"]:
			items.clear()
		var looks := [] # people put together from parts, by number
		for i in (Crew.size(kind) if made > 0 else 0):
			if not Crew.look(kind, i).is_empty():
				looks.append(i)
		items.append_array(looks)
		var done := {}
		for entry: Variant in items:
			var item := str(entry)
			if done.has(item):
				continue
			done[item] = true
			for tallest: bool in ([true, false] if entry is String else [true]):
				var id := _wearer(kind, item, tallest) if Outfit.WARDROBE.has(kind) else 0
				if entry is int:
					id = entry
				var h := _person(kind, id)
				_step(h, 0.5)
				for pose: String in ["standing", "punching", "running", "lying"]:
					match pose:
						"punching":
							h.play_action("punch")
							_step(h, 0.22)
						"running":
							h.revive()
							_step(h, 1.0, 5.0)
						"lying":
							h.revive()
							h.play_action("fall")
							_step(h, 3.0)
					var surface := _surface(h)
					var points: PackedVector3Array = surface[0]
					var facing: PackedVector3Array = surface[1]
					var hair: PackedByteArray = surface[2]
					for worn in h._worn:
						var title := str(worn.name).trim_prefix("Worn_")
						if (entry is String and not worn.has_meta("class_shape") and title != item) or worn.get_parent() is Brolly:
							continue
						var touch: PackedVector3Array = worn.mesh.get_meta("touch")
						var posed := _posed(h, worn, touch)
						check(touch.size() >= 3, "%s: %s has no contact points" % [kind, title])
						var gap := 0.0
						var sunk := 0.0
						var loose := Vector3.ZERO
						var deep := Vector3.ZERO
						for spot in touch.size():
							var t := touch[spot]
							var at := posed[spot] * h._build_scale
							var near := INF
							var which := 0
							for i in points.size():
								var d := at.distance_squared_to(points[i])
								if d < near:
									near = d
									which = i
							var out := (at - points[which]).dot(facing[which].normalized())
							# straight out from the skin; a point beside the nearest vertex is not in the air
							var aside := sqrt(maxf(0.0, near - out * out))
							var off := maxf(out, aside - 0.025) # flat armour has few vertices
							if out > 0.0 and off > gap:
								gap = off
								loose = t
							# long hair may fall over a pack, and swing across it when the head turns
							if -out > sunk and (worn.skin == null or hair[which] == 0):
								sunk = -out
								deep = t
						if report:
							print("fit %-9s %-7s %-8s %s  gap %4.1f cm  sunk %4.1f cm  at %s, %s" % [kind, title, pose, "big  " if tallest else "small", gap * 100.0, sunk * 100.0, loose.snappedf(0.01), deep.snappedf(0.01)])
						var limit: Vector2 = FIT.get(title, Vector2(0.04, 0.04))
						if pose != "standing":
							limit += FIT_MOVING.get(title, Vector2(0.02, 0.02)) as Vector2
						check(gap < limit.x, "%s %s, %s: %s hangs %.1f cm off the body" % ["big" if tallest else "small", kind, pose, title, gap * 100.0])
						check(sunk < limit.y, "%s %s, %s: %s sinks %.1f cm into the body" % ["big" if tallest else "small", kind, pose, title, sunk * 100.0])
				h.free()


## The umbrella stands over the head of whoever holds it, in the hand, walking or watching; it is gone when
## he is knocked down.
func _test_brolly() -> void:
	for kind: String in ["ped", "ped9", "ped11", "ped12"]:
		var h := _person(kind, _wearer(kind, "umbrella", true))
		check(h._brolly != null, kind + ": no umbrella")
		if h._brolly == null:
			h.free()
			continue
		for act: Array in [["", 0.0], ["", 1.4], ["film", 0.0], ["crossed", 0.0]]:
			h.play_action(act[0])
			_step(h, 0.8, act[1])
			h._brolly.aim(1.0)
			var head := h.global_transform * (h.bone_position("head") + Vector3(0, 0.12, 0))
			var pole := h._brolly.body().global_transform
			var top := pole * Vector3(0, Brolly.SHAFT, 0)
			var aside := Vector2(top.x - head.x, top.z - head.z).length()
			check(aside < 0.3, "%s %s: umbrella %.2f m to the side" % [kind, act[0], aside])
			check(top.y - 0.21 > head.y, "%s %s: umbrella %.2f m over the head" % [kind, act[0], top.y - head.y])
			var hand := h.global_transform * (h.bone_position("hand.L"))
			check(hand.distance_to(pole.origin) < 0.13, "%s %s: handle %.2f m from the wrist" % [kind, act[0], hand.distance_to(pole.origin)])
		h.play_action("fall")
		_step(h, 1.0)
		check(not h._brolly.visible, kind + ": keeps his umbrella on the ground")
		h.free()


## Everyone in the street cast has a sculpt of their own, and no two share it.
func _test_street() -> void:
	# his forearm carries the exposure in its picture (tools/hero_skin.py TONE), head and hand get it from look
	check(is_equal_approx((load("res://look/characters.gd") as GDScript).get_script_constant_map().get("SKIN_TONE", 0.0), 0.76), "the hero's arm no longer matches his face: run tools/hero_detail.py with the new SKIN_TONE")
	check(Humanoid.STREET.size() >= 12, "only %d people on the street" % Humanoid.STREET.size())
	var bodies := {}
	for kind in Humanoid.STREET:
		check(ResourceLoader.exists("res://assets/models/%s.glb" % kind), kind + ": no model")
		var h := _person(kind)
		check(h.model_kind == kind, kind + " borrows a body")
		bodies[h._mesh.mesh] = true
		h.free()
	check(bodies.size() == Humanoid.STREET.size(), "two people share one sculpt")


## The bought people: who plays whom, and that a body from another workshop does all that our own do. Without their files only the fallback.
func _test_people() -> void:
	for kind in Humanoid.STREET:
		check(People.cast(kind, 3) == "", kind + ": played by somebody bought although they are switched off")
	People.off = false
	if not People.ready():
		print("  the bought people are not installed: own sculpts only")
		check(not DirAccess.dir_exists_absolute(People.DIR) or not FileAccess.file_exists(People.SIZES), "the bought people are there in part only: run tools/people_pack.gd")
		People.off = true
		return
	var plays := {}
	for kind in Humanoid.STREET:
		for person in (24 if People.CAST.has(kind) else 0):
			var who := People.cast(kind, person)
			if who == "": # our own sculpt has its turn
				check((People.CAST[kind] as Array).has(""), "%s %d: nobody plays him" % [kind, person])
				continue
			check(plays.get(who, kind) == kind, "%s plays %s and %s" % [who, plays.get(who, kind), kind])
			plays[who] = kind
	check(plays.size() == People.WHO.size() + People.COATS.size() and not plays.has(""), "%d of %d bought people get onto the street" % [plays.size(), People.WHO.size() + People.COATS.size()])
	var bytes := 0
	for who: String in plays:
		var kind: String = plays[who]
		var person := range(24).filter(func(n: int) -> bool: return People.cast(kind, n) == who)[0] as int
		if People.COATS.has(who): # their head on a coat of ours: the neck has to end in the collar
			var coat: Array = People.COATS[who]
			check(plays.get(coat[1]) == kind, "%s lends his face to another kind" % coat[1])
			var c := _person(kind, person)
			check(c.model_kind == coat[0] and c._head != null and c._head.mesh == People.head_mesh(coat[1]) and c._bought_face, who + ": not in his coat")
			var box := c._head.mesh.get_aabb()
			var f := People.facts(coat[1])
			check(float(f.chin) - box.position.y > 0.04 and float(f.chin) - box.position.y < 0.2 and box.size.x < 0.45, "%s: the cut is wrong, chin %.2f, from %.2f, %.2f wide" % [coat[1], f.chin, box.position.y, box.size.x])
			_step(c, 0.5, 1.4)
			_finite(c, who)
			c.free()
			continue
		var h := _person(kind, person)
		check(h.model_kind == who and h.skeleton != null and h._curls[0] >= 0 and h._curls[3] >= 0, "%s: not on our skeleton" % who)
		check(h.height > 1.5 and h.height < 2.0, "%s is %.2f m tall" % [who, h.height])
		var mesh := h._mesh.mesh as ArrayMesh
		var made := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
		check((made.get("lods", []) as Array).size() >= 2, who + ": fewer than three levels of detail")
		check(int(made.index_count) / 3 < 19000, "%s: %d triangles" % [who, int(made.index_count) / 3])
		var faces := mesh.surface_get_arrays(0)
		for f in 4:
			check((faces[Mesh.ARRAY_CUSTOM0 + f] as PackedByteArray).size() > 0, "%s: face %d is missing" % [who, f])
		var m := mesh.surface_get_material(0) as ShaderMaterial
		for map: String in ["albedo_tex", "normal_tex", "orm_tex", "zone_tex"]:
			var im := (m.get_shader_parameter(map) as Texture2D).get_image()
			check(im.is_compressed() and im.has_mipmaps(), "%s: %s is not packed for the card" % [who, map])
			bytes += im.get_data_size()
		var looks := {}
		for id in 24:
			h.set_outfit(id)
			looks["%d/%d/%d" % [h.outfit.top, h.outfit.legs, h.outfit.hair]] = true
			check(h.model_kind == who and h.outfit.top < (People.WHO[who][0] as Array).size(), "%s: set_outfit(%d)" % [who, id])
		check(looks.size() >= 4, "%s: only %d looks" % [who, looks.size()])
		for speed: float in [0.0, 1.4, 5.0]:
			var low := 9.0
			for n in 60:
				h.locomotion(speed, 1.0 / 60.0)
				h.advance(1.0 / 60.0)
				low = minf(low, minf(h.bone_position("foot.L").y, h.bone_position("foot.R").y))
			_finite(h, "%s at %.1f" % [who, speed])
			check(low > h.ankle_height() - 0.02, "%s: foot sinks at %.1f (%.3f)" % [who, speed, low - h.ankle_height()])
		h.play_action("laugh")
		_step(h, 0.4)
		check((h._mesh.get_meta("mood", Vector4.ZERO) as Vector4).x > 0.6, who + ": laughs with a straight face")
		h.play_action("fall")
		_step(h, 4.0)
		check(h.downed and h.bone_position("head").y < 0.6, "%s: falls and stands (%.2f)" % [who, h.bone_position("head").y])
		h.play_action("getup")
		_step(h, 3.0)
		check(not h.downed and h.bone_position("head").y > 1.0, "%s: does not get up (%.2f)" % [who, h.bone_position("head").y])
		h.free()
	# some of them ride with the crew: in its pink, and nobody else's clothes
	var hired := 0
	for kind: String in ["brawler", "gunner", "rider"]:
		for i in Crew.size(kind):
			var l := Crew.look(kind, i)
			if not People.has(l.body):
				continue
			hired += 1
			var h := _person(kind, i)
			check(h.model_kind == l.body and h.outfit.has("crew"), "%s %d: %s was hired and did not come" % [kind, i, l.body])
			var pink := func(c: Color) -> bool: return c.a > 0.0 and c.s > 0.55 and c.h > 0.85 and c.h < 0.97
			check(pink.call(l.paint[0]) or pink.call(l.second), "%s %d: no pink on him" % [kind, i])
			check(h._worn.size() == (l.wears as Array).size(), "%s %d: his kit is missing" % [kind, i])
			h.play_action("punch")
			_step(h, 0.4)
			_finite(h, "%s %d punches" % [kind, i])
			h.free()
	check(hired >= 8, "only %d of the bought people are in the crew" % hired)
	print("  bought people: %d, %.0f MB of textures" % [People.WHO.size(), bytes / 1048576.0])
	check(bytes < 300 * 1048576, "their textures take %.0f MB" % (bytes / 1048576.0))
	People.off = true


## The gangs and Nova: who they replace, that the gang wears its own dark colours and marks over its own cloth, that half of each
## role stays as it was, that everybody is as tall as before, that the second set of clothes is there, that the heavy one keeps the
## old armour; and without their files (or with People.no_fighters) the enforcer and the crew are who they were.
func _test_fighters() -> void:
	People.off = false
	People.no_fighters = true
	check(People.cast("enforcer", 0) == "", "an enforcer is played by somebody who is switched off")
	for i in Crew.size("brawler"):
		check(not Crew.look("brawler", i).body in People.GANG, "brawler %d: a gang body although they are switched off" % i)
	var old := _person("enforcer")
	check(old.model_kind == "enforcer", "without the fighters Nova is %s" % old.model_kind)
	old.free()
	People.no_fighters = false
	if not People.fighters():
		print("  the gangs and Nova are not installed: everybody as before")
		People.off = true
		return
	check((load("res://player/people.gdshader") as Shader).get_shader_uniform_list().size() > 0, "people.gdshader does not compile: everybody bought is a white figure")
	var bytes := 0
	var seen := {}
	var line: Array = [] # [kind, person]
	for i in People.NOVA.size():
		line.append(["enforcer", i])
	for kind: String in ["brawler", "gunner", "rider"]:
		var hired := 0
		for i in Crew.size(kind):
			if Crew.look(kind, i).body in People.GANG:
				line.append([kind, i])
				hired += 1
		check(hired >= Crew.size(kind) * 0.4 and hired <= Crew.size(kind) * 0.6, "%s: %d of %d are bought bodies, not about half" % [kind, hired, Crew.size(kind)])
	for who: Array in line:
		var h := _person(who[0], who[1])
		var body := h.model_kind
		var title := "%s %d (%s)" % [who[0], who[1], body]
		check(body in (People.NOVA if who[0] == "enforcer" else People.GANG), title + ": not one of the fighters")
		var marks: Variant = h._mesh.get_instance_shader_parameter("gang")
		check(marks != null and marks.x < -0.5, title + ": carries no sign of his gang")
		for part: String in ["top_tint", "legs_tint"]:
			var dyed: Variant = h._mesh.get_instance_shader_parameter(part)
			if who[0] == "enforcer":
				check(dyed == null or (dyed as Color).a == 0.0, title + ": Nova's kit is dyed")
			else: # near-black, oxblood, rust, worn leather
				check(dyed != null and (dyed as Color).a > 0.9 and (dyed as Color).v < 0.45, "%s: %s is not of the gang's colours (%s)" % [title, part, dyed])
		var made := h.height * h._build_scale.y / float(h.outfit.tall)
		var before := float(Outfit.fit(who[0]).height) * 0.98
		check(made > before * 0.95 and made < before * 1.07, "%s stands %.2f, the part was %.2f" % [title, made, before])
		var m := h._mesh.mesh.surface_get_material(0) as ShaderMaterial
		if marks != null and marks.z > 0.5:
			check(m.get_shader_parameter("alt_tex") != null, title + ": his second clothes are missing, he would be white")
		if not seen.has(body):
			seen[body] = true
			check(h.skeleton != null and h.height > 1.5 and h.height < 2.0, "%s is %.2f m tall before scaling" % [title, h.height])
			check(int(RenderingServer.mesh_get_surface(h._mesh.mesh.get_rid(), 0).index_count) / 3 < 19000, title + ": too many triangles")
			for f in 4:
				check((h._mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0 + f] as PackedByteArray).size() > 0, "%s: face %d is missing" % [title, f])
			for map: String in ["albedo_tex", "alt_tex", "normal_tex", "orm_tex", "zone_tex"]:
				var t := m.get_shader_parameter(map) as Texture2D
				if t != null:
					bytes += t.get_image().get_data_size()
			for n in 30:
				h.locomotion(0.0, 1.0 / 60.0)
				h.advance(1.0 / 60.0)
			var lowest := minf(h.bone_position("foot.L").y, h.bone_position("foot.R").y) - h.ankle_height()
			check(absf(lowest) < 0.04, "%s: stands %.2f m off the ground" % [title, lowest])
			h.play_action("punch")
			_step(h, 0.4)
			_finite(h, title)
			check((h._mesh.get_meta("mood", Vector4.ZERO) as Vector4).z > 0.6, title + ": strikes with a calm face")
			check(who[0] == "enforcer" or int(-marks.x + 0.5) & People.SIGN.ARMS, title + ": no band on both arms, he shows nothing from one side")
		h.free()
	check(seen.size() == People.GANG.size() + People.NOVA.size(), "%d of %d fighters ever turn up" % [seen.size(), People.GANG.size() + People.NOVA.size()])
	var actor := Node3D.new() # the one with the shield
	root.add_child(actor)
	People.heavy = true
	var heavy := _person("enforcer", 0)
	People.heavy = false
	check(heavy.model_kind == "enforcer", "the heavy one is %s, not in the old armour" % heavy.model_kind)
	heavy.free()
	actor.free()
	print("  gangs and Nova: %d bodies, %.0f MB of textures" % [seen.size(), bytes / 1048576.0])
	check(bytes < 150 * 1048576, "their textures take %.0f MB" % (bytes / 1048576.0))
	People.off = true


## The sniper's braid lies down her back when she ducks into a punch; it must not lever up like a hump.
func _test_braid() -> void:
	var h := _person("gunner", 0) # the look that has the braid
	_step(h, 0.5)
	var chest := h.skeleton.find_bone("chest")
	var worst := 0.0
	for punch in 3:
		h.play_action("punch")
		for n in 30:
			_step(h, 1.0 / 60.0)
			var carried := h.skeleton.get_bone_global_pose(chest).basis * h.skeleton.get_bone_global_rest(chest).basis.inverse()
			for name: String in ["swing_braid", "swing_braid_low"]:
				var bone := h.skeleton.find_bone(name)
				var lies := carried * h.skeleton.get_bone_global_rest(bone).basis.y
				worst = maxf(worst, rad_to_deg(lies.angle_to(h.skeleton.get_bone_global_pose(bone).basis.y)))
	check(worst > 0.5 and worst < 12.0, "braid swings %.0f degrees off her back" % worst)
	h.free()


## Ten fingers: at rest they hang open, a full grip brings every tip in to the palm, one hand at a time.
func _test_hero_hands() -> void:
	var h := _person("hero")
	_step(h, 0.3)
	HeroBody.dress(h)
	check(HeroBody.prepare_hands(h.skeleton), "hero.glb has no fingers")
	var reach := func(side: String, finger: String) -> float:
		var bone := h.skeleton.find_bone("hand_%s_b.%s" % [finger, side])
		var tip := h.skeleton.get_bone_global_pose(bone) * Vector3(0, 0.045, 0)
		return tip.distance_to(h.skeleton.get_bone_global_pose(h.skeleton.find_bone("hand." + side)).origin)
	var open := {}
	HeroBody.pose_hands(h.skeleton, 0.0, 0.0)
	for side: String in ["L", "R"]:
		for finger in HeroBody.FINGERS:
			open[side + finger] = reach.call(side, finger)
	HeroBody.pose_hands(h.skeleton, 0.0, 1.0)
	for finger in HeroBody.FINGERS:
		if finger != "thumb":
			check(reach.call("R", finger) < open["R" + finger] * 0.62, "right %s stays out of the fist (%.2f of open)" % [finger, reach.call("R", finger) / open["R" + finger]])
		check(absf(reach.call("L", finger) - open["L" + finger]) < 0.002, "left %s moved with the right hand" % finger)
	var last := 9.0
	for n in 21:
		HeroBody.pose_hands(h.skeleton, n / 20.0, 0.0)
		var now: float = reach.call("L", "middle")
		check(now <= last + 0.001 and (n == 0 or last - now < 0.03), "the grip jumps at %.2f" % (n / 20.0))
		last = now
	h.free()
	check(not HeroBody.prepare_hands(null), "no skeleton, no hands")


## A phone is dark, in the hand, clear of the face, and turns its screen to the one who holds it.
func _test_phone() -> void:
	check(Humanoid._outline_shader().code.contains("fog_disabled"), "the role outline takes fog: a pale shape far away")
	for act: String in ["film", "idle_phone"]:
		for kind: String in ["ped", "ped2", "ped3", "ped4"]:
			var h := _person(kind, 2)
			_step(h, 0.3)
			var p := Phone.give(h)
			h.play_action(act)
			_step(h, 1.2)
			p.force_update_transform()
			p.global_transform = h.skeleton.global_transform * h.skeleton.get_bone_global_pose(h.skeleton.find_bone("hand.R"))
			p.aim()
			var at := p._slab.global_position
			var face := h.global_transform * h.bone_position("head") + Vector3.UP * 0.06 - h.global_basis.z.normalized() * 0.09
			check(at.distance_to(face) > 0.2, "%s %s: phone %.2f m from the face" % [kind, act, at.distance_to(face)])
			check(p._slab.global_basis.z.normalized().dot((face - at).normalized()) > 0.8, "%s %s: he cannot see the screen" % [kind, act])
			if act == "film":
				var aside := absf((h.global_transform.affine_inverse() * at).x)
				check(aside > 0.12, "%s films from in front of his face (%.2f m aside)" % [kind, aside])
			h.play_action("")
			check(h.current_action() == "", "%s will not put the phone away" % kind)
			h.free()


func _elbow(h: Humanoid, side: String) -> float:
	var a := h.bone_position("upper_arm." + side)
	var b := h.bone_position("forearm." + side)
	var c := h.bone_position("hand." + side)
	return rad_to_deg((b - a).angle_to(c - b))


func _knee(h: Humanoid, side: String) -> float:
	var a := h.bone_position("thigh." + side)
	var b := h.bone_position("shin." + side)
	return rad_to_deg((b - a).angle_to(h.bone_position("foot." + side) - b))


func _test_motion() -> void:
	for id in 3:
		# runners: hands swing between hip and chest with the elbows open
		var h := _person("thug", id)
		_step(h, 1.5, 5.0)
		var top := -9.0
		var low := 9.0
		var bend := 0.0
		for n in 60:
			_step(h, 1.0 / 59.0, 5.0)
			var y := h.bone_position("hand.R").y / h.bone_position("neck").y
			top = maxf(top, y)
			low = minf(low, y)
			bend += _elbow(h, "R") / 60.0
		check(top < 0.98 and low < 0.76, "runner %d: hands from %.2f to %.2f of neck height" % [id, low, top])
		check(bend > 60.0 and bend < 110.0, "runner %d: elbow %.0f" % [id, bend])
		h.revive()
		_step(h, 1.5)

		# a jab starts in the feet
		var hips := h._pos[0]
		var feet := [h.bone_position("foot.L").z, h.bone_position("foot.R").z]
		h.play_action("punch")
		var ahead := 0.0
		var stride := 0.0
		var drop := 0.0
		for n in 36:
			_step(h, 1.0 / 59.0)
			ahead = maxf(ahead, hips.z - h._pos[0].z)
			drop = maxf(drop, hips.y - h._pos[0].y)
			stride = maxf(stride, maxf(feet[0] - h.bone_position("foot.L").z, feet[1] - h.bone_position("foot.R").z))
		check(ahead > 0.09 and drop > 0.05, "jab %d: hips move %.2f ahead, %.2f down" % [id, ahead, drop])
		check(stride > 0.15, "jab %d: no step in (%.2f)" % [id, stride])
		h.free()

	for id in 4:
		# knocked out: folds in the air, then lies with nothing raised
		var h := _person("brawler", id)
		_step(h, 1.0)
		h.ragdoll_launch(Vector3(0, 4, 4) if id % 2 == 0 else Vector3(0, 4, -4))
		var fold := 0.0
		for n in 240:
			h.advance(1.0 / 60.0)
			if h.global_position.y > 0.2:
				fold = maxf(fold, maxf(_knee(h, "L"), _knee(h, "R")))
		check(fold > 55.0, "fall %d: flies like a plank (knee %.0f)" % [id, fold])
		for bone: String in ["hand.L", "hand.R", "forearm.L", "forearm.R", "shin.L", "shin.R"]:
			check(h.bone_position(bone).y < 0.24, "fall %d: %s held up at %.2f" % [id, bone, h.bone_position(bone).y])
		check(h.bone_position("hips").y < 0.2 and h.bone_position("chest").y < 0.3, "fall %d: lies in a bridge (hips %.2f, chest %.2f)" % [id, h.bone_position("hips").y, h.bone_position("chest").y])
		for bone: String in Humanoid.BONES:
			check(h.bone_position(bone).y > 0.02, "fall %d: %s through the floor (%.2f)" % [id, bone, h.bone_position(bone).y])
		h.play_action("getup")
		for n in 180:
			h.advance(1.0 / 60.0)
		check(h.bone_position("head").y > 1.3, "fall %d: did not get up" % id)
		h.free()

	for way: float in [1.0, -1.0]:
		# turning on the spot: the feet step round and end up under him
		var h := _person("ped2", 1)
		_step(h, 1.0)
		var steps: Array[String] = []
		h.anim_event.connect(func(n: String) -> void:
			if n.begins_with("pivot"):
				steps.append(n))
		var lift := 0.0
		for n in 60:
			h.rotation.y += way * deg_to_rad(150.0) / 60.0
			_step(h, 1.0 / 59.0)
			lift = maxf(lift, maxf(h.bone_position("foot.L").y, h.bone_position("foot.R").y) - h.ankle_height())
		_step(h, 1.0)
		check(steps.size() >= 3 and steps.has("pivot_l") and steps.has("pivot_r"), "turn: feet did not step %s" % [steps])
		check(steps.size() > 0 and steps[0] == ("pivot_l" if way > 0.0 else "pivot_r"), "turn: wrong foot first %s" % [steps])
		check(lift > 0.03, "turn: feet slide round (%.3f)" % lift)
		for i in 2:
			var off := absf(angle_difference(h.rotation.y, h._foot_yaw[i]))
			check(off < 0.55, "turn: foot %d left %.2f rad behind" % [i, off])
		steps.clear()
		_step(h, 2.0)
		check(steps.is_empty(), "standing still, but the feet shuffle")
		h.free()


## Distance buys detail: less mesh, no loose kit, no shadow, fewer updates; the class shape stays.
func _test_detail() -> void:
	check(Humanoid.detail_for(5.0) == 0 and Humanoid.detail_for(25.0) == 1 and Humanoid.detail_for(60.0) == 2, "detail steps")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.current = true
	var h := Humanoid.create("enforcer", 0)
	var ped := Humanoid.create("ped2", 0) # wears a backpack
	for body: Humanoid in [h, ped]:
		root.add_child(body)
		body.position.z = -6.0
	for i in 4:
		await process_frame
	check(h.detail == 0 and h._mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "close: not at full detail")
	check(ped._worn.size() > 0 and ped._worn[0].visible, "close: backpack hidden")
	for body: Humanoid in [h, ped]:
		body.position.z = -50.0
	for i in 12:
		await process_frame
	check(h.detail == 2 and h._mesh.lod_bias < 0.5 and h._mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "far: still at detail %d" % h.detail)
	check(not ped._worn[0].visible and h._worn[0].visible, "far: wrong kit shown")
	# one update in four
	var ticks := 0
	var clock := h._clock
	for i in 24:
		await process_frame
		if h._clock != clock:
			ticks += 1
			clock = h._clock
	check(ticks >= 4 and ticks <= 8, "far: %d updates in 24 frames" % ticks)
	h.position.z = -6.0
	for i in 12:
		await process_frame
	check(h.detail == 0 and h._mesh.lod_bias == 1.0, "back near: detail did not return")
	var lods := 0
	for kind: String in Outfit.WARDROBE:
		var scene: Node = (load("res://assets/models/%s.glb" % kind) as PackedScene).instantiate()
		var mesh := (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		lods += int(RenderingServer.mesh_get_surface(mesh.get_rid(), 0).get("lods", []).size() >= 2)
		scene.free()
	check(lods == Outfit.WARDROBE.size(), "coarser meshes missing (%d kinds have them)" % lods)
	h.free()
	ped.free()
	camera.free()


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
