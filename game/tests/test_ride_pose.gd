extends "res://tests/test_rider.gd"
## The poses a chase camera reads: on a rail, over a flip, over a plain jump.
##   godot --headless --fixed-fps 120 --path . --script res://tests/test_ride_pose.gd


func _run() -> void:
	mock = load("res://tests/shot_rider.gd").MockSkater.new()
	mock.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(mock)
	captured = SkateClip.open(RiderVisual.skate_dir, "ollie") != null
	_stood_on_the_rail()
	_into_a_hard_curve()
	_takes_the_contact()
	_close_over_a_flip()
	_elbows_in_over_a_jump()
	print("%d checks, %d failed" % [count, failed])
	quit(1 if failed > 0 else 0)


func _roll(switched: bool) -> void:
	_fresh()
	mock.switch_stance = switched
	mock.speed = 9.0
	mock.velocity = Vector3(0, 0, -9)
	_steps(60)


## Degrees an upper arm is off hanging.
func _raised(side: String) -> float:
	return rad_to_deg((_at("forearm." + side) - _at("upper_arm." + side)).angle_to(Vector3.DOWN))


func _stood_on_the_rail() -> void:
	var shapes := {}
	for kind: String in ["50-50", "5-0", "nosegrind", "boardslide"]:
		for switched: bool in [false, true]:
			for hitting: bool in [false, true]:
				_roll(switched)
				mock.state = 2
				mock.grind_kind = kind
				if kind == "boardslide":
					mock.rotation.y = PI * 0.5
				_steps(60)
				var bent := 0.0
				var deepest := 0.0
				var tallest := 180.0
				var over := 0.0
				var back := 90.0
				var elbow := Vector2(180.0, 0.0)
				var lowest := 9.0
				var nearest := 9.0
				var folded := 0.0
				var hands := Vector3.ZERO
				var other := Vector3.ZERO
				for i in 360:
					mock.attacking_t = 0.52 - fmod(i * DT, 1.0) if hitting and fmod(i * DT, 1.0) < 0.52 else 0.0
					rider.step(DT)
					var knees := 180.0 - (_knee("L") + _knee("R")) * 0.5
					bent += knees / 360.0
					deepest = maxf(deepest, knees)
					tallest = minf(tallest, knees)
					var trunk := _at("head") - _at("hips")
					over += rad_to_deg(trunk.angle_to(Vector3.UP)) / 360.0
					back = minf(back, _pitched(trunk))
					for side: String in ["L", "R"]:
						var bend := rad_to_deg((_at("forearm." + side) - _at("upper_arm." + side)).angle_to(_at("hand." + side) - _at("forearm." + side)))
						elbow = Vector2(minf(elbow.x, bend), maxf(elbow.y, bend))
					folded = maxf(folded, rad_to_deg((_at("head") - _at("hips")).angle_to(Vector3.UP)))
					for side: String in ["L", "R"]:
						lowest = minf(lowest, _at("hand." + side).y - _at("hips").y)
						for foot: String in ["L", "R"]:
							nearest = minf(nearest, _at("hand." + side).distance_to(_at("foot." + foot)))
					hands += rider.to_local(_at("hand.L") - _at("hips")) / 360.0
					other += rider.to_local(_at("hand.R") - _at("hips")) / 360.0
				var tag := "%s, switch %s%s" % [kind, switched, ", swinging" if hitting else ""]
				print("  rail: %s: knees bent %.0f (%.0f to %.0f), back %.0f on the whole, %.0f at most, pitched forward %.0f at least, elbows %.0f to %.0f, hand %.2f m over the hips at least, %.2f m from a shoe" % [tag, bent, tallest, deepest, over, folded, back, elbow.x, elbow.y, lowest, nearest])
				check(bent > 75.0 and bent < 100.0, "%s: knees bent %.0f degrees on the whole" % [tag, bent])
				check(deepest < 122.0, "%s: sat right down, knees bent %.0f" % [tag, deepest])
				check(tallest > 58.0, "%s: stood up on the rail, knees bent only %.0f" % [tag, tallest])
				check(back > 0.0, "%s: his back goes over backwards, %.0f degrees along his travel" % [tag, back])
				if hitting:
					continue # the fist goes where the man it is meant for stands
				check(over > 20.0 and over < 42.0, "%s: back %.0f degrees off upright on the whole" % [tag, over])
				check(folded < 50.0, "%s: folded over, back %.0f degrees off upright" % [tag, folded])
				check(back > 6.0, "%s: his back is not forward, %.0f degrees along his travel" % [tag, back])
				check(elbow.x > 25.0 and elbow.y < 66.0, "%s: elbows bent %.0f to %.0f degrees" % [tag, elbow.x, elbow.y])
				check(lowest > 0.0, "%s: a hand %.2f m below his hip" % [tag, -lowest])
				check(nearest > 0.45, "%s: a hand %.2f m from his shoe" % [tag, nearest])
				if not switched:
					shapes[kind] = [hands, other]
	var names := shapes.keys()
	for a in names.size():
		for b in range(a + 1, names.size()):
			var apart: float = shapes[names[a]][0].distance_to(shapes[names[b]][0]) + shapes[names[a]][1].distance_to(shapes[names[b]][1])
			check(apart > 0.15, "%s and %s: the same arms (%.2f m apart)" % [names[a], names[b], apart])


## Degrees his back is over along the way he goes: forward is more than nothing.
func _pitched(trunk: Vector3) -> float:
	return rad_to_deg(atan2(-trunk.z, trunk.y))


## Both ways round a tight curve at speed, needle hard over: he leans from the ankles and hips and stays over his board.
func _into_a_hard_curve() -> void:
	for radius: float in [7.0, -7.0]:
		for tipped: float in [0.9, -0.9]:
			for kind: String in ["50-50", "5-0", "nosegrind", "smith"]:
				_fresh()
				mock.state = 2
				mock.grind_kind = kind
				mock.speed = 13.0
				mock.velocity = Vector3(0, 0, -13)
				mock.set("balance", tipped)
				var points := PackedVector3Array()
				for n in 60:
					points.append(Vector3(radius * (1.0 - cos(n * 0.05)), 0, -absf(radius) * sin(n * 0.05)))
				mock.rail = Rail.new(points)
				mock._rail_speed = 0.0
				mock._rail_d = 2.0
				mock.grind_dir = 1.0
				_steps(90)
				var roll := 0.0
				var back := 90.0
				var along := 0.0
				for i in 360:
					rider.step(DT)
					var up := _at("head") - (_at("foot.L") + _at("foot.R")) * 0.5
					roll = maxf(roll, absf(rad_to_deg(atan2(up.x, up.y))))
					back = minf(back, _pitched(_at("head") - _at("hips")))
					var shoulders := (_at("upper_arm.L") + _at("upper_arm.R")) * 0.5 - (_at("foot.L") + _at("foot.R")) * 0.5
					along = maxf(along, absf(shoulders.z))
				print("  curve %.0f m, needle %.1f, %s: rolled %.0f degrees at most, back forward %.0f at least, shoulders %.2f m along from the middle" % [radius, tipped, kind, roll, back, along])
				var tag := "%s, curve %.0f, needle %.1f" % [kind, radius, tipped]
				check(roll < 21.0, "%s: the whole of him rolls %.0f degrees" % [tag, roll])
				check(back > 6.0, "%s: going over backwards, back %.0f degrees along his travel" % [tag, back])
				check(along < 0.45, "%s: shoulders %.2f m off the middle of the board" % [tag, along])


## The trucks land: down, up a little past, and there within 0.35 s.
func _takes_the_contact() -> void:
	for kind: String in ["50-50", "boardslide", "5-0"]:
		_fresh()
		mock.speed = 8.0
		mock.velocity = Vector3(0, 0, -8)
		if kind == "boardslide":
			mock.rotation.y = PI * 0.5
		mock.state = 2
		mock.grind_kind = kind
		var at := PackedFloat32Array()
		var landed := -1
		for i in 200:
			rider.step(DT)
			if landed < 0 and rider.on_rail:
				landed = i
			if landed >= 0:
				at.append(180.0 - (_knee("L") + _knee("R")) * 0.5)
		var deep := 0.0
		for n in range(0, int(0.18 / DT)):
			deep = maxf(deep, at[n])
		var past := 180.0
		for n in range(int(0.18 / DT), int(0.34 / DT)):
			past = minf(past, at[n])
		var rest := at[int(0.36 / DT)]
		var moved := absf(at[int(0.42 / DT)] - rest)
		print("  contact: %s: knees to %.0f, up to %.0f, %.0f at 0.36 s, %.0f degrees more by 0.42 s" % [kind, deep, past, rest, moved])
		check(deep > rest + 10.0, "%s: no dip as the trucks land (%.0f, then %.0f)" % [kind, deep, rest])
		check(past < rest - 1.5 and past > rest - 14.0, "%s: no one small overshoot (%.0f against %.0f)" % [kind, past, rest])
		check(moved < 6.0, "%s: still settling after 0.35 s (%.0f degrees)" % [kind, moved])


func _close_over_a_flip() -> void:
	if not captured:
		return # the hand-made flip keeps its daylight: test_rider asks for it
	for kind: String in ["kickflip", "treflip", "heelflip", "shove"]:
		for switched: bool in [false, true]:
			_roll(switched)
			mock.state = 1
			mock.velocity.y = 6.6
			mock.ollied.emit(1.0)
			var row: Array = TRICKS[kind]
			mock.flip_axis = row[1] if not switched else Vector3(row[1].x, -row[1].y, -row[1].z)
			mock.flip_board = row[2]
			var gap := 0.0
			var both := 0.0
			var i := 0
			while mock.velocity.y > -6.0:
				i += 1
				var p := clampf((i * DT - 0.03) / 0.5, 0.0, 1.0)
				mock.flip_kind = kind if p > 0.0 and p < 1.0 else ""
				mock.flip_t = p
				mock.velocity.y -= (17.0 if mock.velocity.y > 0.0 else 21.0) * DT
				mock.position += mock.velocity * DT
				rider.step(DT)
				if p < 0.36 or p > 0.7:
					continue
				var deck := (rider.board.global_transform * Vector3(0, Board.DECK_Y, 0)).y
				for side: String in ["L", "R"]:
					gap = maxf(gap, _at("foot." + side).y - rider.hero.ankle_height() - deck)
				both = maxf(both, minf(_raised("L"), _raised("R")))
			var tag := "%s, switch %s" % [kind, switched]
			print("  flip: %s: a sole %.2f m over the deck at most, both arms raised %.0f degrees at most" % [tag, gap, both])
			check(gap < 0.36, "%s: the board hangs %.2f m under his shoe" % [tag, gap])
			check(both < 75.0, "%s: both arms out at %.0f degrees" % [tag, both])


func _elbows_in_over_a_jump() -> void:
	for switched: bool in [false, true]:
		for n in 6:
			_roll(switched)
			rider._line = n
			mock.state = 1
			mock.velocity.y = 6.6
			mock.ollied.emit(1.0)
			var both := 0.0
			var i := 0
			while mock.velocity.y > -6.0:
				i += 1
				mock.velocity.y -= (17.0 if mock.velocity.y > 0.0 else 21.0) * DT
				mock.position += mock.velocity * DT
				rider.step(DT)
				if i * DT > 0.3:
					both = maxf(both, minf(_raised("L"), _raised("R")))
			print("  jump %d, switch %s: both arms raised %.0f degrees at most" % [n, switched, both])
			check(both < 75.0, "jump %d, switch %s: a jumping jack, both arms at %.0f degrees" % [n, switched, both])
