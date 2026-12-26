extends "res://tests/play_boss.gd"
## The hero's face: the one change to the released one (his skin's colour, hero_body.PLAY and STAGE), and the weight that goes
## from leg to leg while he stands for the lens.

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL: " + what)


func _step(h: Humanoid, seconds: float, stage: bool = false) -> void:
	for i in int(seconds * 60.0):
		if stage:
			h.face.present()
		h.advance(1.0 / 60.0)


func _run() -> void:
	var h := Humanoid.create("hero", 7)
	root.add_child(h)
	h.set_process(false)
	HeroBody.dress(h)
	var once := _colours(h)
	HeroBody.dress(h) # twice must not lift him twice
	check(_colours(h) == once, "dressing him again changes his colour: %s, then %s" % [once, _colours(h)])
	_lifted(once, HeroBody.PLAY, "in play")
	check(HeroBody.PLAY.y > 1.15 and HeroBody.PLAY.z > HeroBody.PLAY.y, "the gain no longer takes the tan out: %s" % HeroBody.PLAY)
	check(HeroBody.PLAY.y < HeroBody.STAGE.y * 0.9, "in play he is as pale as on the title: %s" % HeroBody.PLAY)
	for i in 6:
		h.face.present()
		h.advance(1.0 / 60.0)
	_lifted(_colours(h), HeroBody.STAGE, "on the title")
	for i in 60:
		h.advance(1.0 / 60.0)
	_lifted(_colours(h), HeroBody.PLAY, "after the title")
	await _stand(h)
	_two_men(h)
	_hairs(h)
	await _alive(h)
	h.free()
	print("RESULT: all passed" if fails == 0 else "RESULT: %d failed" % fails)
	quit(mini(fails, 1))


func _lifted(got_: Dictionary, gain: Vector3, when: String) -> void:
	for part: String in ["hero_head", "hero_hand_skin", "face_eyes"]:
		check(got_.has(part), part + ": not found")
		if got_.has(part):
			var got: Vector3 = got_[part]
			check(absf(got.y / got.x - gain.y / gain.x) < 0.03 and absf(got.z / got.x - gain.z / gain.x) < 0.03,
				"%s: %s is not lifted like the rest of him: %s" % [when, part, got])


## The one in the shop and the one on the title do not colour each other, the skin round the eyes least of all.
func _two_men(h: Humanoid) -> void:
	var other := Humanoid.create("hero", 7)
	root.add_child(other)
	other.set_process(false)
	HeroBody.dress(other)
	HeroBody.fair(other, HeroBody.SHOP)
	HeroBody.fair(h, HeroBody.STAGE)
	_lifted(_colours(other), HeroBody.SHOP, "the man in the shop, with another on the title")
	HeroBody.fair(h, HeroBody.PLAY)
	other.free()


## Single hairs over the painted beard, in the skin's own gain.
func _hairs(h: Humanoid) -> void:
	var found := h.find_children("Stubble", "MeshInstance3D", true, false)
	check(found.size() == 1, "%d lots of stubble on him" % found.size())
	if found.size() != 1:
		return
	var hair := found[0] as MeshInstance3D
	var count: int = (hair.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	check(count > 800 and count < 9000, "%d hairs" % count)
	check(hair.visibility_range_end > 2.35 and hair.visibility_range_end < 3.0, "hairs drawn to %.1f m: the shop looks from 2.35, play from 3" % hair.visibility_range_end)
	HeroBody.fair(h, HeroBody.STAGE)
	var at_title := (hair.get_active_material(0) as StandardMaterial3D).albedo_color.srgb_to_linear()
	check(absf(at_title.b / at_title.r - HeroBody.STAGE.z / HeroBody.STAGE.x) < 0.03, "his beard is not lifted with his skin: %s" % at_title)
	HeroBody.fair(h, HeroBody.PLAY)


## Standing for a lens he is no portrait: the eyes leave it and come back, the lids shut at uneven times, brow, mouth and
## head shift, he breathes. In the shop (title = false) his skin and hips are left alone.
func _alive(h: Humanoid) -> void:
	var f := h.face
	var sk := h.skeleton
	var seen := {}
	var on_update := func() -> void:
		seen["shoulder"] = sk.get_bone_global_pose(sk.find_bone("upper_arm.L")).origin.y - sk.get_bone_global_pose(sk.find_bone("hips")).origin.y
		seen["hips"] = sk.get_bone_global_pose(sk.find_bone("hips")).origin.x
	sk.skeleton_updated.connect(on_update)
	var lens := h.global_transform * Vector3(0.0, 1.55, -1.6)
	var yaw := Vector2(INF, -INF)
	var brow := Vector2(INF, -INF)
	var mouth := Vector2(INF, -INF)
	var shoulder := Vector2(INF, -INF)
	var hips := Vector2(INF, -INF)
	var head := 0.0
	var on_lens := 0
	var shut: Array[float] = []
	var was := 0.0
	const FRAMES := 2400
	for i in FRAMES:
		f.present(lens, false)
		h.advance(1.0 / 60.0)
		await process_frame
		if f._lids > 0.7 and was <= 0.7:
			shut.append(i / 60.0)
		was = f._lids
		yaw = Vector2(minf(yaw.x, f._gaze.x), maxf(yaw.y, f._gaze.x))
		brow = Vector2(minf(brow.x, f._brows.y), maxf(brow.y, f._brows.y))
		mouth = Vector2(minf(mouth.x, f._mouth), maxf(mouth.y, f._mouth))
		head = maxf(head, rad_to_deg(f.nod.get_angle()))
		on_lens += 1 if f._away_left <= 0.0 else 0
		if i > 60:
			shoulder = Vector2(minf(shoulder.x, seen.shoulder), maxf(shoulder.y, seen.shoulder))
			hips = Vector2(minf(hips.x, seen.hips), maxf(hips.y, seen.hips))
	sk.skeleton_updated.disconnect(on_update)
	var gaps: Array[float] = []
	for i in range(1, shut.size()):
		gaps.append(shut[i] - shut[i - 1])
	check(shut.size() >= 9 and gaps.size() > 0 and gaps.max() - gaps.min() > 1.2, "40 s at the lens: %d blinks, gaps %s" % [shut.size(), gaps])
	check(yaw.y - yaw.x > 20.0, "his eyes stay within %.0f degrees: a stare" % (yaw.y - yaw.x))
	check(on_lens > FRAMES * 0.6 and on_lens < FRAMES * 0.9, "on the lens %d%% of the time" % (on_lens * 100 / FRAMES))
	check(head > 3.0 and head < 14.0, "his head goes %.1f degrees after his eyes" % head)
	check(brow.y - brow.x > 0.45 and mouth.y - mouth.x > 0.3, "brow moves %.2f, mouth %.2f: one face" % [brow.y - brow.x, mouth.y - mouth.x])
	check(shoulder.y - shoulder.x > 0.0025 and shoulder.y - shoulder.x < 0.012, "shoulders rise %.4f m as he breathes" % (shoulder.y - shoulder.x))
	check(hips.y - hips.x < 0.006, "the shop shifts his weight: %.3f m" % (hips.y - hips.x))
	_lifted(_colours(h), HeroBody.PLAY, "in the shop")
	f._rested = 0.0
	f._away_left = 0.0
	f.glance("menu")
	check(f._away.x < -10.0 and f._away_left > 0.5, "a new row does not catch his eye")
	f.glance("board")
	check(f._away.x < -10.0, "two things at once catch his eye: running down a menu would rattle it")


## The gain each skin surface carries, linear.
func _colours(h: Humanoid) -> Dictionary:
	var out := {}
	for found: Node in h.find_children("*", "MeshInstance3D", true, false):
		var body := found as MeshInstance3D
		for i in body.mesh.get_surface_count():
			var m := body.get_active_material(i)
			if m is ShaderMaterial and m.resource_name == "face_eyes":
				var v: Variant = (m as ShaderMaterial).get_shader_parameter("fair_gain")
				if v != null:
					out[m.resource_name] = v
			elif m is StandardMaterial3D and m.resource_name in ["hero_head", "hero_hand_skin"]:
				var c := (m as StandardMaterial3D).albedo_color.srgb_to_linear()
				out[m.resource_name] = Vector3(c.r, c.g, c.b)
	return out


## Standing for the lens his weight goes from leg to leg with the soles where they were; in play nothing is laid on him.
func _stand(h: Humanoid) -> void:
	var sk := h.skeleton
	var seen := {}
	var on_update := func() -> void:
		for bone: String in ["hips", "foot.L", "foot.R", "hand.L"]:
			seen[bone] = sk.get_bone_global_pose(sk.find_bone(bone)).origin
	sk.skeleton_updated.connect(on_update)
	_step(h, 0.5)
	await process_frame
	await process_frame
	var rest: Dictionary = seen.duplicate()
	var hips := Vector2(INF, -INF)
	var slid := 0.0
	var lifted := 0.0
	for i in 600:
		h.face.present()
		h.advance(1.0 / 60.0)
		var posed := sk.get_bone_global_pose(sk.find_bone("hand.L")).origin # as he was given, before anything is laid on
		await process_frame
		hips = Vector2(minf(hips.x, seen.hips.x), maxf(hips.y, seen.hips.x))
		lifted = maxf(lifted, (seen["hand.L"] as Vector3).distance_to(posed))
		for foot: String in ["foot.L", "foot.R"]:
			slid = maxf(slid, (seen[foot] as Vector3).distance_to(rest[foot]))
	check(lifted < 0.012, "the hand on the board wanders %.3f m" % lifted)
	check(hips.y - hips.x > 0.03 and hips.y - hips.x < 0.1, "his hips go %.3f m from side to side" % (hips.y - hips.x))
	check(slid < 0.012, "a sole slides %.3f m while he shifts his weight" % slid)
	for i in 90:
		h.advance(1.0 / 60.0)
		await process_frame
	check((seen.hips as Vector3).distance_to(rest.hips) < 0.004, "off the stage he is still swaying: %.3f m" % (seen.hips as Vector3).distance_to(rest.hips))
