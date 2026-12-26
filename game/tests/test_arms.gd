extends SceneTree
## His arms (assets/models/blaster/arms.gd): the sleeve reaches the wrist and is not inside out, the sculpt's bare
## forearm and painted hand are gone, the chrome arm is on, and the piping takes the shop's colour.

var fails := 0


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


func _run() -> void:
	var hero := Humanoid.create("hero")
	root.add_child(hero)
	await process_frame
	var started := Time.get_ticks_usec()
	RiderVisual.dress(hero)
	print("dressed in %.0f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	var sk := hero.skeleton
	var body: MeshInstance3D = null
	for found: Node in hero.find_children("*", "MeshInstance3D", true, false):
		if (found as MeshInstance3D).mesh.has_meta("arms"):
			body = found
	check(body != null, "nobody gave him arms")
	if body == null:
		return _end()
	var mesh := body.mesh as ArrayMesh
	RiderVisual.dress(hero)
	check(body.mesh == mesh, "dressing twice built him again")

	var at := func(bone: String) -> Vector3: return sk.get_bone_global_rest(sk.find_bone(bone)).origin
	var e: Vector3 = at.call("forearm.R")
	var down: Vector3 = ((at.call("hand.R") as Vector3) - e).normalized()
	var long: float = (at.call("hand.R") as Vector3).distance_to(e)
	var reach := {} ## material -> furthest down the right forearm, metres from the elbow
	var nearest := {}
	for i in mesh.get_surface_count():
		var title: String = mesh.surface_get_material(i).resource_name
		var arrays := mesh.surface_get_arrays(i)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for n: int in index:
			var p := v[n]
			if p.x < 0.3:
				continue
			var s := (p - e).dot(down)
			if (p - e - down * s).length() < 0.11:
				reach[title] = maxf(reach.get(title, -9.0), s)
				nearest[title] = minf(nearest.get(title, 9.0), s)
		if title.begins_with("arm_") and title != "arm_piping":
			var normal: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var inside := 0
			for t in range(0, index.size(), 3):
				var face := (v[index[t + 1]] - v[index[t]]).cross(v[index[t + 2]] - v[index[t]])
				if face.dot(normal[index[t]] + normal[index[t + 1]] + normal[index[t + 2]]) > 0.0: # front is clockwise
					inside += 1
			# the deepest creases lean a normal past its face here and there
			check(title == "arm_lining" or inside < index.size() / 3 / 20, "%s is inside out (%d of %d)" % [title, inside, index.size() / 3])
	check(reach.get("arm_rib", 0.0) > long - 0.02 and reach.get("arm_rib", 9.0) < long, "the cuff ends at %.3f m, the wrist is at %.3f" % [reach.get("arm_rib", 0.0), long])
	check(reach.get("arm_piping", 0.0) > long - 0.06, "the piping stops at %.3f m" % reach.get("arm_piping", 0.0))
	check(reach.get("hero", -9.0) < 0.05, "the sculpt's own forearm still hangs out (%.3f m)" % reach.get("hero", -9.0))
	check(nearest.get("hero_hand_skin", 0.0) > 0.17, "bare skin starts %.3f m from the elbow" % nearest.get("hero_hand_skin", 0.0))
	check(reach.has("arm_nail"), "no nails")

	var finger: Vector3 = sk.get_bone_global_pose(sk.find_bone("hand_middle_b.R")) * Vector3(0, 0.037, 0)
	var hand: float = finger.distance_to(sk.get_bone_global_pose(sk.find_bone("hand.R")).origin)
	check(hand > 0.14 and hand < 0.19, "his hand is %.3f m from wrist to finger tip" % hand)

	check(hero.find_children("Blaster", "MeshInstance3D", true, false).size() == 1, "one chrome arm")
	var gun := hero.find_children("BlasterGun", "MeshInstance3D", true, false)
	check(gun.size() == 1 and not (gun[0] as MeshInstance3D).visible, "the blaster is not folded away")
	if gun.size() == 1:
		gun[0].call("fire")
		for i in 30:
			await process_frame
		check((gun[0] as MeshInstance3D).visible, "a shot, and no blaster")
		for i in 400: # fixed 120 a second in the suites: the second it holds and the folding
			await process_frame
		check(not (gun[0] as MeshInstance3D).visible, "the blaster stays out")
	var piping := body.get_surface_override_material(mesh.get_meta("piping")) as StandardMaterial3D
	hero.set_glow(Color("ff8800"))
	check(piping != null and piping.emission == Color("ff8800"), "the piping keeps its own colour")
	_end()


func _end() -> void:
	print("test_arms: ", "OK" if fails == 0 else "%d failure(s)" % fails)
	quit(1 if fails else 0)
