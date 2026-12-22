extends SceneTree
## The hero's motion, measured: planted push foot, flips, bash, silhouettes, loose jacket.
## godot --headless --fixed-fps 120 --path . --script res://tests/test_rider.gd

const DT := 1.0 / 120.0
const JOINTS: PackedStringArray = ["head", "chest", "hand.L", "hand.R", "forearm.L", "forearm.R", "shin.L", "shin.R", "foot.L", "foot.R"]

var failed := 0
var count := 0
var mock: Node3D
var rider: RiderVisual


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		failed += 1
		print("FAIL ", what)


func _run() -> void:
	mock = load("res://tests/shot_rider.gd").MockSkater.new()
	mock.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(mock)
	_push()
	_flips()
	_strobe()
	_heelside()
	_manual()
	_stumbles()
	_skitch()
	_skid()
	_slow()
	_title()
	_double()
	_varial()
	_bash()
	_air()
	_silhouettes()
	_hem()
	print("%d checks, %d failed" % [count, failed])
	quit(1 if failed > 0 else 0)


func _fresh() -> void:
	if rider:
		rider.free()
	mock.reset()
	mock.position = Vector3.ZERO
	mock.rotation = Vector3.ZERO
	rider = RiderVisual.new()
	root.add_child(rider)
	rider.setup(mock)
	rider.set_process(false)
	_steps(60)


func _steps(n: int) -> void:
	for i in n:
		rider.step(DT)


func _at(bone: String) -> Vector3:
	return rider.hero.global_transform * rider.hero.bone_position(bone)


## The pushing foot stands still on the ground while the board rolls past it, at any speed.
func _push() -> void:
	for speed: float in [1.5, 5.0, 8.5]:
		_fresh()
		mock.speed = speed
		mock.velocity = Vector3(0, 0, -speed)
		var slip := 0.0
		var low := 9.0
		var planted := 0.0
		var last := Vector3.INF
		for i in 200:
			mock.push_phase = fposmod(0.001 + i * DT / 0.55, 1.0)
			mock.position += mock.velocity * DT
			rider.step(DT)
			if rider.is_push_planted():
				planted += DT
				# the ball of the foot, not the ankle, is what must not slide
				var ankle_off := Vector3(0, rider.hero.ankle_height(), 0.055)
				var foot: Vector3 = rider.hero.global_transform * (rider.hero._pos[16] - rider.hero._delta[16] * ankle_off)
				if last.is_finite():
					slip = maxf(slip, Vector2(foot.x - last.x, foot.z - last.z).length())
				last = foot
				low = minf(low, foot.y)
				check(rider.foot_error("R") < 0.05, "push at %.1f: leg reaches the ground (%.3f)" % [speed, rider.foot_error("R")])
			else:
				last = Vector3.INF
		check(planted > 0.15, "push at %.1f m/s: foot spends time on the ground (%.2f s)" % [speed, planted])
		check(slip < 0.02, "push at %.1f m/s: planted foot slides %.3f m a tick" % [speed, slip])
		check(absf(low) < 0.03, "push at %.1f m/s: sole meets the ground (%.3f)" % [speed, low])


func _flip_to(kind: String, axis: Vector3, p: float) -> void:
	mock.state = 1
	mock.flip_kind = kind
	mock.flip_axis = axis
	for i in 200:
		if rider._flip_p >= p and rider._flip_on or mock.flip_kind == "" and not rider._flip_on:
			break
		mock.flip_t += DT / 0.5 # Skater.FLIPS: kickflip and heelflip
		if mock.flip_t >= 1.0:
			mock.flip_kind = ""
			mock.flip_t = 0.0
		rider.step(DT)


func _flips() -> void:
	for f: Array in [["kickflip", Vector3(0, 0, -1)], ["heelflip", Vector3(0, 0, 1)], ["shove", Vector3.UP], ["treflip", Vector3(0, 0.707, -0.707)], ["hardflip", Vector3(0.707, 0, -0.707)]]:
		_fresh()
		_flip_to(f[0], f[1], 0.32)
		var kicked := 0.0
		for side: String in ["L", "R"]:
			var bolt := rider.board.transform.origin
			kicked = maxf(kicked, (rider.hero.transform * rider.hero.bone_position("foot." + side) - bolt).length())
		var gap := minf(_at("foot.L").y, _at("foot.R").y) - rider.hero.ankle_height() - rider.board.global_position.y
		check(gap > 0.25, "%s: daylight between shoes and deck (%.2f m)" % [f[0], gap])
		check(kicked > 0.36, "%s: a foot leaves the board (%.2f m)" % [f[0], kicked])
		var up := rider.board.transform.basis.y.y
		_flip_to(f[0], f[1], 0.45)
		check(f[0] == "shove" or minf(up, rider.board.transform.basis.y.y) < 0.5, f[0] + ": the board turns over")
		_flip_to(f[0], f[1], 0.96)
		check(rider.board.transform.basis.y.y > 0.9, "%s: caught flat (%.2f)" % [f[0], rider.board.transform.basis.y.y])
		mock.flip_kind = ""
		mock.flip_t = 0.0
		_steps(12)
		for side: String in ["L", "R"]:
			check(rider.foot_error(side) < 0.03, "%s: %s foot back on the bolts" % [f[0], side])
	# heelflip and kickflip send the front foot to opposite sides
	var sides: Array[float] = []
	for f: Array in [["kickflip", Vector3(0, 0, -1)], ["heelflip", Vector3(0, 0, 1)]]:
		_fresh()
		_flip_to(f[0], f[1], 0.3)
		sides.append(_at("foot.L").x)
	check(sides[1] - sides[0] > 0.4, "kickflip and heelflip kick opposite ways (%.2f, %.2f)" % [sides[0], sides[1]])


## At 8 pictures a second, whichever instant the first falls on, a kickflip must show the deck
## clearly turned over and clearly off the feet, and be back under them before it is over.
func _strobe() -> void:
	for phase in 4:
		_fresh()
		mock.state = 1
		mock.flip_kind = "kickflip"
		mock.flip_axis = Vector3(0, 0, -1)
		var turned := 0
		for i in 84:
			mock.flip_t += DT / 0.5 # Skater.FLIPS: kickflip and heelflip
			if mock.flip_t >= 1.0:
				mock.flip_kind = ""
				mock.flip_t = 0.0
			rider.step(DT)
			if i % 15 == phase * 4 and rider.board.transform.basis.y.y < 0.75:
				turned += 1
		check(turned >= 2, "8 fps, phase %d: %d pictures of a turned deck" % [phase, turned])
		check(rider.board.transform.basis.y.y > 0.88 and not rider._flip_on, "8 fps, phase %d: caught" % phase)


## The hard heelside carve once looked like sitting on a chair: hips stay above the knees.
func _heelside() -> void:
	for switched: bool in [false, true]:
		_fresh()
		mock.switch_stance = switched
		mock.lean = 1.0 if switched else -1.0
		mock.speed = 10.0
		mock.velocity = Vector3(0, 0, -10)
		var worst := 9.0
		for i in 240:
			rider.step(DT)
			if i > 60:
				worst = minf(worst, _at("hips").y - maxf(_at("shin.L").y, _at("shin.R").y))
		check(worst > 0.14, "heelside (switch %s): hips only %.2f m above the knees" % [switched, worst])


## A manual is stood up in, nose visibly up, with the arms working for the balance.
func _manual() -> void:
	_fresh()
	mock.state = 3
	mock.manual_kind = "manual"
	mock.lean = -0.5
	mock.speed = 9.0
	mock.velocity = Vector3(0, 0, -9)
	_steps(100)
	var low := 9.0
	var box := AABB(_at("hand.R") - _at("chest"), Vector3.ZERO)
	for i in 240:
		rider.step(DT)
		low = minf(low, _at("hips").y - _at("shin.R").y) # the standing leg; the raised nose lifts the other knee
		box = box.expand(_at("hand.R") - _at("chest"))
	check(low > 0.17, "manual: hips %.2f m above the standing knee" % low)
	check(box.size.y > 0.12, "manual: the hand moves (%.2f m)" % box.size.y)
	check(rider.board.transform.basis.z.y < -0.3, "manual: nose up (%.2f)" % rider.board.transform.basis.z.y)


## Saved bad landings move the whole body, differently for the two causes, and he gets it back.
func _stumbles() -> void:
	var feet: Dictionary = {}
	for reason: String in ["yaw", "flip"]:
		_fresh()
		var still := _at("hips").y
		var bolts := [_at("foot.L"), _at("foot.R")]
		rider._on_stumbled(reason)
		var drop := 0.0
		var hands := AABB(_at("hand.L"), Vector3.ZERO)
		var off := [0.0, 0.0]
		for i in 150:
			rider.step(DT)
			drop = maxf(drop, still - _at("hips").y)
			hands = hands.expand(_at("hand.L"))
			off[0] = maxf(off[0], _at("foot.L").distance_to(bolts[0]))
			off[1] = maxf(off[1], _at("foot.R").distance_to(bolts[1]))
		feet[reason] = off
		check(drop > 0.1, "stumble %s: hips drop %.2f m" % [reason, drop])
		check(hands.size.length() > 0.6, "stumble %s: arms flail over %.2f m" % [reason, hands.size.length()])
		check(_at("foot.L").distance_to(bolts[0]) < 0.05 and _at("foot.R").distance_to(bolts[1]) < 0.05, "stumble %s: back on the bolts" % reason)
	check(feet.yaw[1] > 0.2 and feet.yaw[1] > feet.yaw[0] + 0.1, "crooked: the back foot slides off %s" % [feet.yaw])
	check(feet.flip[0] > 0.25 and feet.flip[0] > feet.flip[1] + 0.1, "half caught: the front foot hops %s" % [feet.flip])


## Hanging back against a powerslide for as long as it is still sliding, upright once stopped.
func _skid() -> void:
	_fresh()
	rider._skid = 0.0
	mock.slide_angle = 1.1
	mock.rotation.y = 1.1
	for speed: float in [8.0, 1.6, 0.0]:
		mock.speed = speed
		mock.velocity = Vector3(0, 0, -speed)
		_steps(150)
		var back := (_at("chest") - _at("hips")).normalized().lerp((_at("chest") - rider.board.global_position).normalized(), 1.0)
		if speed > 0.0:
			check(back.z > 0.2, "skidding at %.1f: hangs back (%.2f)" % [speed, back.z])
		else:
			check(absf(back.z) < 0.2, "stopped: upright again (%.2f)" % back.z)


## Rolling slowly he stands in it; at speed he is down in a crouch.
func _slow() -> void:
	var heights: Array[float] = []
	for speed: float in [2.0, 11.0]:
		_fresh()
		mock.speed = speed
		mock.velocity = Vector3(0, 0, -speed)
		_steps(200)
		var sum := 0.0
		for i in 120:
			rider.step(DT)
			sum += _at("hips").y / 120.0
		heights.append(sum)
	check(heights[0] > heights[1] + 0.06, "stands taller rolling slowly (%.2f, %.2f)" % [heights[0], heights[1]])


## On the title screen he looks into the lens, wherever it drifts, and stands with a foot on the tail.
func _title() -> void:
	_fresh()
	rider.lens = Vector3(0.6, 1.0, -2.8)
	rider.presenting = true
	_steps(260)
	for at: Vector3 in [Vector3(0.6, 1.0, -2.8), Vector3(-0.6, 1.1, -2.7)]:
		rider.lens = at
		rider._show_t = 5.6
		_steps(170)
		var face := rider.hero.global_basis * (rider.hero._delta[4] * Vector3.FORWARD)
		var off := rad_to_deg(face.angle_to(at - _at("head")))
		check(off < 8.0, "title: %.1f degrees off the lens" % off)
	check(_at("foot.L").distance_to(rider.board.global_position) < 0.5 and rider.foot_error("L") < 0.05, "title: left foot on the board")
	check(absf(_at("foot.R").y - rider.hero.ankle_height()) < 0.03, "title: right foot on the ground")
	rider.presenting = false
	_steps(90)
	check(rider.foot_error("L") < 0.03 and rider.foot_error("R") < 0.03, "back on the board to play")


## Towed, the hand is on the car: every model, crawling and flat out, either stance, through bumps.
func _skitch() -> void:
	for type: String in ["car_muscle", "car_van", "car_lux", "car_cop"]:
		var car: Node3D = load("res://ai/car.gd").new()
		car.call("setup", type)
		car.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		root.add_child(car)
		var tail := 0.0
		for node in car.find_children("*", "CollisionShape3D", true, false):
			var cs := node as CollisionShape3D
			tail = maxf(tail, cs.position.z + (cs.shape as BoxShape3D).size.z * 0.5)
		for switched: bool in [false, true]:
			for speed: float in [1.4, 18.0]:
				_fresh()
				mock.switch_stance = switched
				_steps(60)
				mock.set("_skitch_tail", tail)
				mock.skitch_target = car
				mock.state = 5
				mock.speed = speed
				mock.velocity = Vector3(0, 0, -speed)
				var worst := 0.0
				var clear := 9.0
				var hand := "hand.R" if switched else "hand.L"
				var bone := 13 if switched else 7
				var sat := 9.0
				for i in 420:
					mock.position += mock.velocity * DT
					# he is drawn in from well behind, as in play: the slump that needs must not stay
					var gap := 0.4 + 1.1 * (1.0 - smoothstep(0.0, 1.0, i / 100.0))
					car.position = mock.position + Vector3(0, 0.02 * sin(i * 0.3), -tail - gap)
					rider.step(DT)
					if i > 280:
						sat = minf(sat, _at("hips").y)
						# the knuckles: where the fingers fold over the ledge
						var rest := rider.hero.skeleton.get_bone_global_rest(rider.hero.skeleton.find_bone(hand)).basis
						var knuckle := rider.hero.global_transform * (rider.hero.bone_position(hand) + rider.hero._delta[bone] * (rest * Vector3(0, 0.105, 0)))
						worst = maxf(worst, knuckle.distance_to(rider._grip))
						# the skull reaches about 13 cm ahead of the head joint
						clear = minf(clear, car.to_local(_at("head")).z - 0.13 - tail)
				var tag := "%s at %.1f, switch %s" % [type, speed, switched]
				check(worst < 0.06, "skitch %s: hand %.2f m off the ledge" % [tag, worst])
				check(car.to_local(rider._grip).y > 0.45 and car.to_local(rider._grip).y < 1.35 and absf(car.to_local(rider._grip).z - tail) < 0.3, "skitch %s: sensible ledge %s" % [tag, car.to_local(rider._grip)])
				check(absf(rider.hero.skeleton.get_bone_pose_rotation(rider._curls[1 if switched else 0][0]).get_angle()) > 0.6, "skitch %s: fingers closed" % tag)
				check(clear > 0.0, "skitch %s: head %.2f m inside the car" % [tag, -clear])
				check(sat > 0.26, "skitch %s: hips only %.2f m up" % [tag, sat])
				if not switched:
					print("  %s at %.1f: head clears the tail by %.2f m, hips %.2f m up" % [type, speed, clear, sat])
				check(rider.foot_error("L") < 0.03 and rider.foot_error("R") < 0.03, "skitch %s: feet on the bolts" % tag)
				if not switched and speed > 2.0:
					print("  %s holds %s, hand within %.3f m, hips moved %s" % [type, car.to_local(rider._grip).snappedf(0.01), worst, rider._tow_shift.snappedf(0.01)])
		mock.skitch_target = null
		mock.state = 0
		_steps(90)
		check(absf(rider.hero.skeleton.get_bone_pose_rotation(rider._curls[1][0]).get_angle()) < 0.05, "lets go of the " + type)
		car.free()


## A flip that becomes a double mid-air must not jump: the deck keeps turning smoothly.
func _double() -> void:
	_fresh()
	_flip_to("kickflip", Vector3(0, 0, -1), 0.5)
	var before := rider._flip_angle
	rider.step(DT)
	var rate := rider._flip_angle - before
	check(rate >= 0.0 and rate < 0.1, "one tick turns the deck %.3f" % rate)


func _varial() -> void:
	_fresh()
	var start := rider.hero.transform.basis
	mock.state = 1
	mock.body_varial_t = 0.5
	_steps(2)
	var turned := rad_to_deg(start.get_rotation_quaternion().angle_to(rider.hero.transform.basis.get_rotation_quaternion()))
	check(turned > 150.0, "body varial turns the body (%.0f degrees half way)" % turned)
	check(rider.board.transform.basis.z.z > 0.9, "and leaves the board where it was")


## Seen from behind, the fist starts out one side and ends up out the other.
func _bash() -> void:
	for switched: bool in [false, true]:
		_fresh()
		mock.switch_stance = switched
		_steps(60)
		var rest := _at("hand.L") - _at("chest")
		var left := 9.0
		var right := -9.0
		var ahead := 9.0
		mock.attacking_t = 0.001
		for i in 36:
			mock.attacking_t = minf(0.001 + i * DT / 0.35, 0.999)
			rider.step(DT)
			var d := _at("hand.L") - _at("chest")
			left = minf(left, d.x)
			right = maxf(right, d.x)
			ahead = minf(ahead, d.z)
		check(right - left > 0.7, "bash (switch %s) sweeps %.2f m across the view" % [switched, right - left])
		check(ahead < -0.35, "bash (switch %s) reaches ahead (%.2f)" % [switched, ahead])
		mock.attacking_t = 0.0
		_steps(110)
		var back := _at("hand.L") - _at("chest")
		check(back.distance_to(rest) < 0.45, "bash (switch %s) recovers (%.2f m off)" % [switched, back.distance_to(rest)])


## No plain jump ends with both hands in the air.
func _air() -> void:
	var worst := 0.0
	for jump in 8:
		_fresh()
		rider._style = jump
		mock.state = 1
		mock.velocity = Vector3(0, 7, -7)
		mock.ollied.emit(1.0)
		var both := 0.0
		for i in 90:
			mock.velocity.y -= 17.0 * DT
			mock.position += mock.velocity * DT
			rider.step(DT)
			if minf(_at("hand.L").y, _at("hand.R").y) > _at("head").y:
				both += DT
		worst = maxf(worst, both)
	check(worst < 0.1, "both hands over the head for %.2f s of a jump" % worst)


## Joint positions as the chase camera sees them; every trick must differ from every other.
func _silhouettes() -> void:
	var shapes: Dictionary = {}
	for pose: Array in load("res://tests/shot_rider.gd").POSES:
		if pose[0] in ["ride switch", "indy_tweak", "crouch"]:
			continue
		_fresh()
		if pose.size() > 2:
			mock.rotation_degrees.y = pose[2]
		for key: String in pose[1]:
			mock.set(key, pose[1][key])
		_steps(150)
		var points := PackedVector2Array()
		for bone in JOINTS:
			var p := _at(bone)
			points.append(Vector2(p.x, p.y))
		shapes[pose[0]] = points
	var names := shapes.keys()
	var closest := 9.0
	var pair := ""
	for a in names.size():
		for b in range(a + 1, names.size()):
			var sum := 0.0
			for j in JOINTS.size():
				sum += shapes[names[a]][j].distance_to(shapes[names[b]][j])
			sum /= JOINTS.size()
			if sum < closest:
				closest = sum
				pair = "%s / %s" % [names[a], names[b]]
	print("  most alike: %s, joints %.3f m apart" % [pair, closest])
	check(closest > 0.08, "silhouettes too alike: %s (%.3f m)" % [pair, closest])


func _hem() -> void:
	_fresh()
	var skeleton := rider.hero.skeleton
	var bone := skeleton.find_bone("swing_hem_0")
	check(bone >= 0, "the jacket has hem bones")
	if bone < 0:
		return
	var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	var most := 0.0
	for i in 60:
		mock.velocity = Vector3(8.0 if i > 5 else 0.0, 0, -6)
		mock.position += mock.velocity * DT
		rider.step(DT)
		most = maxf(most, rad_to_deg(rest.angle_to(skeleton.get_bone_pose_rotation(bone))))
	check(most > 4.0 and most < 30.0, "hem swings on a hard turn (%.0f degrees)" % most)
	# nothing of the hands or sleeves may hang on the hem
	var body := skeleton.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var arrays := body.mesh.surface_get_arrays(0)
	var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var hung := 0
	var stray := 0
	for v in points.size():
		var hem := 0.0
		var arm := 0.0
		var sum := 0.0
		for j in 4:
			var w := weights[v * 4 + j]
			sum += w
			if w < 0.001:
				continue
			var at := body.skin.get_bind_bone(binds[v * 4 + j])
			var title := skeleton.get_bone_name(at) if at >= 0 else String(body.skin.get_bind_name(binds[v * 4 + j]))
			if title.begins_with("swing_hem"):
				hem += w
			elif title.contains("arm") or title.contains("hand"):
				arm += w
		if hem > 0.01:
			hung += 1
			if arm > 0.12 or absf(sum - 1.0) > 0.01:
				stray += 1
	check(hung > 500, "hem vertices found (%d)" % hung)
	check(stray == 0, "%d sleeve or badly weighted vertices on the hem" % stray)
