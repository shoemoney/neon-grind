extends SceneTree
## The hero's motion, measured: planted push foot, flips, bash, silhouettes, loose jacket.
## godot --headless --fixed-fps 120 --path . --script res://tests/test_rider.gd

const DT := 1.0 / 120.0
const JOINTS: PackedStringArray = ["head", "chest", "hand.L", "hand.R", "forearm.L", "forearm.R", "shin.L", "shin.R", "foot.L", "foot.R"]

var failed := 0
var count := 0
var mock: Node3D
var rider: RiderVisual
var captured := false ## the clips are in use: a real skater's flick and catch are smaller than a drawn one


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
	# twice: on the captured clips where they are installed, and on the hand-made poses a public clone has
	var folder := RiderVisual.skate_dir
	captured = SkateClip.open(folder, "ollie") != null
	if captured:
		print("captured clips:")
		_all()
		if OS.get_environment("ONLY") == "" or OS.get_environment("ONLY").contains("clips"):
			_clips()
	else:
		print("no captured clips here")
	print("hand-made poses:")
	captured = false
	RiderVisual.skate_dir = "res://none/"
	_all()
	RiderVisual.skate_dir = folder
	_reads() # last of all, so that it moves nobody else's luck
	print("%d checks, %d failed" % [count, failed])
	quit(1 if failed > 0 else 0)


func _all() -> void:
	var only := OS.get_environment("ONLY").split(",", false) ## a few of them while working: ONLY=grabs,wall
	for part: Callable in [_push, _stride, _flips, _strobe, _heelside, _manual, _stumbles, _skitch, _skid, _slow, _title, _limbs, _grabs,
			_long_grind, _never_frozen, _rail_end, _landings, _tricks, _flip_work, _half_turns, _long, _tap, _bails, _blows, _head_pops, _in_the_way, _aloft, _shoes, _drop, _off_a_ledge, _plain_air, _stays_up, _weight, _onto_rail, _rail_first, _rail_work, _rail_rock, _from_behind, _acts, _wall, _spin_lead, _hands, _double, _varial, _bash, _air, _low_arms, _silhouettes, _hem, _rests, _knees_up, _land_order, _body_moves, _turn_about, _kerb, _stands_about, _by_the_drop, _curve]:
		if only.is_empty() or String(part.get_method()).trim_prefix("_") in only:
			part.call()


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
	rider._save_rng.seed = 5000 + count + int(OS.get_environment("SEED"))
	rider._rng.seed = 1000 + count + int(OS.get_environment("SEED")) # other choices for every case, the same ones every run
	_steps(60)


func _steps(n: int) -> void:
	for i in n:
		rider.step(DT)


func _at(bone: String) -> Vector3:
	return rider.hero.global_transform * rider.hero.bone_position(bone)


## Forward held for twelve seconds, the skater's own stride driving the leg: a handful of strokes, not a flicker, and no
## foot snaps anywhere, in the stroke, going into it, or cut off by a brake or a jump in the middle of one.
func _stride() -> void:
	_fresh()
	var sk: Object = load("res://player/skater.gd").new()
	var speed := 0.0
	var thrust := 0.0
	var begun := 0
	var last := 0.0
	var fast := {"road": 0.0, "air": 0.0}
	var prev := {}
	var cut := 0
	for i in int(20.0 / DT):
		var now := i * DT
		# 12 s of nothing but forward, then every other stroke is cut off in its middle: brake, then jump
		var braking := false
		var phase: float = sk.push_phase
		if now > 12.0 and phase > 0.3 and phase < 0.5 and cut < 2:
			cut += 1
			braking = cut == 1
			if cut == 2:
				mock.state = 1
				mock.velocity.y = 4.0
				mock.ollied.emit(1.0)
		if mock.state == 1:
			mock.velocity.y -= 18.0 * DT
			if mock.position.y + mock.velocity.y * DT < 0.0:
				mock.state = 0
				mock.velocity.y = 0.0
				mock.position.y = 0.0
		thrust = maxf(speed - (9.0 * DT if braking else 0.45 * DT), 0.0)
		speed = thrust if speed >= 9.0 or braking or mock.state == 1 else minf(speed + 8.6 * DT, 9.0)
		sk._stride(DT, not braking and mock.state == 0, speed < 9.2 and not braking, speed, 9.0)
		mock.push_phase = sk.push_phase
		mock.speed = speed
		mock.velocity = Vector3(0, mock.velocity.y, -speed)
		mock.position += mock.velocity * DT
		rider.step(DT)
		if now < 12.0 and sk.push_phase > 0.0 and (last == 0.0 or sk.push_phase < last):
			begun += 1
		last = sk.push_phase
		for bone: String in ["foot.L", "foot.R"]:
			var rel := _at(bone) - _at("hips")
			if prev.has(bone) and i > 30 and mock.state == 0 and not (cut == 2 and now > 12.0 and mock.position.y > 0.0):
				var key := "road" if rider.is_push_planted() else "air"
				fast[key] = maxf(fast[key], rel.distance_to(prev[bone]) / DT)
			prev[bone] = rel
	sk.free()
	print("  stride: %d strokes in 12 s, %d cut off; a foot moves %.1f m/s at most while it is off the road, %.1f while on it at 9 m/s" % [begun, cut, fast.air, fast.road])
	check(begun >= 4 and begun <= 9, "forward held for 12 s: %d strokes begun" % begun)
	check(cut == 2, "only %d strokes to cut off" % cut)
	check(fast.air < 8.5, "a foot snaps %.1f m/s against his hips" % fast.air)
	check(fast.road < 11.0, "a planted foot goes back at %.1f m/s under a man doing 9" % fast.road)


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
		var tallest := 0.0
		for i in 300:
			mock.push_phase = fposmod(0.001 + i * DT / 1.1, 1.0)
			mock.position += mock.velocity * DT
			rider.step(DT)
			if i > 66:
				tallest = maxf(tallest, rad_to_deg((_at("thigh.L") - _at("shin.L")).angle_to(_at("foot.L") - _at("shin.L"))))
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
		check(tallest < 163.0, "push at %.1f: stands on a straight leg (%.0f)" % [speed, tallest])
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
	for f: Array in [["kickflip", Vector3(0, 0, 1)], ["heelflip", Vector3(0, 0, -1)], ["shove", Vector3.DOWN], ["treflip", Vector3(0, -0.707, 0.707)], ["hardflip", Vector3(0.707, 0, 0.707)]]:
		_fresh()
		_flip_to(f[0], f[1], 0.32)
		var kicked := 0.0
		for side: String in ["L", "R"]:
			var bolt := rider.board.transform.origin
			kicked = maxf(kicked, (rider.hero.transform * rider.hero.bone_position("foot." + side) - bolt).length())
		var gap := minf(_at("foot.L").y, _at("foot.R").y) - rider.hero.ankle_height() - rider.board.global_position.y
		check(gap > (0.1 if captured else 0.25), "%s: daylight between shoes and deck (%.2f m)" % [f[0], gap])
		check(kicked > 0.36, "%s: a foot leaves the board (%.2f m)" % [f[0], kicked])
		var up := rider.board.transform.basis.y.y
		_flip_to(f[0], f[1], 0.45)
		check(f[0] == "shove" or minf(up, rider.board.transform.basis.y.y) < 0.5, f[0] + ": the board turns over")
		_flip_to(f[0], f[1], 0.96)
		check(rider.board.transform.basis.y.y > (0.85 if captured else 0.9), "%s: caught flat (%.2f)" % [f[0], rider.board.transform.basis.y.y])
		mock.flip_kind = ""
		mock.flip_t = 0.0
		_steps(12)
		for side: String in ["L", "R"]:
			check(rider.foot_error(side) < 0.03, "%s: %s foot back on the bolts" % [f[0], side])
	# heelflip and kickflip send the front foot to opposite sides
	var sides: Array[float] = []
	for f: Array in [["kickflip", Vector3(0, 0, 1)], ["heelflip", Vector3(0, 0, -1)]]:
		_fresh()
		_flip_to(f[0], f[1], 0.3)
		sides.append(_at("foot.L").x)
	check(sides[1] - sides[0] > (0.3 if captured else 0.4), "kickflip and heelflip kick opposite ways (%.2f, %.2f)" % [sides[0], sides[1]])


## At 8 pictures a second, whichever instant the first falls on, a kickflip must show the deck
## clearly turned over and clearly off the feet, and be back under them before it is over.
func _strobe() -> void:
	for phase in 4:
		_fresh()
		mock.state = 1
		mock.flip_kind = "kickflip"
		mock.flip_axis = Vector3(0, 0, 1)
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


## On the title screen: eyes on the lens wherever it drifts, weight on one leg, arms down, and that at
## every moment of the loop, not just some.
func _title() -> void:
	_fresh()
	rider.lens = Vector3(0.0, 1.05, -2.8)
	rider.presenting = true
	_steps(420)
	var worst_lens := 0.0
	var widest := 0.0
	var even := 9.0
	var held := 0.0
	for i in 120 * 16:
		rider.lens = Vector3(0.6 * sin(i * 0.002), 1.05, -2.8)
		rider.step(DT)
		var face := rider.hero.global_basis * (rider.hero._delta[4] * Vector3.FORWARD)
		var c := fposmod(rider._show_t, RiderVisual.SHOW_LOOP)
		if c < 11.5 or c > 15.0: # he glances away once in the loop
			var miss := rad_to_deg(face.angle_to(rider.lens - _at("head")))
			if miss > worst_lens:
				worst_lens = miss
				if miss > 9.0:
					print("  lens missed by %.0f at %.1f" % [miss, c])
		for side: String in ["L", "R"]:
			var arm := (_at("hand." + side) - _at("upper_arm." + side)).normalized()
			widest = maxf(widest, rad_to_deg(arm.angle_to(Vector3.DOWN)))
		even = minf(even, absf(_at("hips").x - _at("foot.L").x) - absf(_at("hips").x - _at("foot.R").x))
		var nose := rider.board.global_transform * Vector3(0, Board.top_y(0, -0.4), -0.4)
		held = maxf(held, nose.distance_to(_at("hand.L")))
	check(worst_lens < 9.0, "title: %.1f degrees off the lens" % worst_lens)
	check(widest < 32.0, "title: arms hang (%.0f degrees out)" % widest)
	check(even > 0.08, "title: weight is over the right leg (%.2f)" % even)
	check(held < 0.2, "title: left hand stays on the board (%.2f m)" % held)
	check(rider.foot_error("L") < 0.02 and rider.foot_error("R") < 0.02, "title: feet planted")
	rider.presenting = false
	_steps(90)
	check(rider.foot_error("L") < 0.03 and rider.foot_error("R") < 0.03, "back on the board to play")


## Bones never stretch, whatever is asked of them, and a stumble does not follow him into the air.
func _limbs() -> void:
	var pairs := [["upper_arm", "forearm"], ["forearm", "hand"], ["thigh", "shin"], ["shin", "foot"]]
	var worst := 0.0
	var where := ""
	for reason: String in ["yaw", "flip"]:
		for next: Dictionary in [{}, {"state": 1}, {"state": 1, "grab_kind": "tailgrab"}, {"state": 1, "grab_kind": "method"}, {"state": 2, "grind_kind": "50-50"}, {"state": 6, "bail_t": 0.5}]:
			_fresh()
			rider._on_stumbled(reason)
			_steps(14)
			for key: String in next:
				mock.set(key, next[key])
			for i in 60:
				rider.step(DT)
				for pair: Array in pairs:
					for side: String in [".L", ".R"]:
						var a: int = Humanoid.BONES.find(pair[0] + side)
						var b: int = Humanoid.BONES.find(pair[1] + side)
						var rest := rider.hero.rest_position(a).distance_to(rider.hero.rest_position(b))
						var skel := rider.hero.skeleton
						var now := skel.get_bone_global_pose(skel.find_bone(pair[0] + side)).origin.distance_to(skel.get_bone_global_pose(skel.find_bone(pair[1] + side)).origin)
						if absf(now / rest - 1.0) > worst:
							worst = absf(now / rest - 1.0)
							where = "%s%s in %s" % [pair[0], side, next]
				if i > 14 and next.get("state", 0) == 1:
					var bolt := maxf(rider.foot_error("L"), rider.foot_error("R"))
					check(rider._stumbling() == 0.0 and bolt < 0.06, "a stumble goes on in the air (%s, foot %.2f)" % [next, bolt])
	check(worst < 0.03, "limb length changes by %.0f%% (%s)" % [worst * 100.0, where])


## Every grab and tweak, both stances, still and at three points of a 360: a body that could do it. Both shoes on the
## bolts, knees up over the deck and apart, back bent to the board, the named hand on the named edge, the other arm out and
## bent, no limb through the deck, the trunk or another limb.
const FLESHED: Array = [["hips", "spine", 0.1], ["spine", "chest", 0.1], ["chest", "neck", 0.1]]

func _grabs() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	cam.position = Vector3(0, 2.6, 3.6)
	cam.look_at(Vector3(0, 1.75, 0))
	var seen := 0
	var total := 0
	for grab: String in ["melon", "indy", "method", "nosegrab", "tailgrab"]:
		for tweaked: bool in [false, true]:
			for switched: bool in [false, true]:
				for spun: float in [-1.0, 0.0, 120.0, 240.0]: # -1: no spin, seen from behind
					var rate := 0.0 if spun < 0.0 else 360.0
					_fresh()
					mock.switch_stance = switched
					mock.position.y = 0.9
					mock.rotation_degrees.y = spun - rate * 0.6 if spun >= 0.0 else 0.0
					_steps(60)
					mock.state = 1
					mock.velocity = Vector3(0, 0.5, -8)
					mock.grab_kind = grab + ("_tweak" if tweaked else "")
					for i in 72:
						if rate > 0.0:
							mock.spin_deg -= rate * DT
							mock.rotation_degrees.y += rate * DT
						rider.step(DT)
					var tag := "%s%s, switch %s, at %.0f" % [grab, " tweaked" if tweaked else "", switched, spun]
					_whole(tag, grab, switched)
					total += 1
					var clear := _uncovered(cam)
					seen += int(clear.x >= 0.5)
	cam.free()
	print("  grabs: at least half the deck clear in %d of %d views" % [seen, total])
	check(seen >= total * 0.6, "grabs: board reads in only %d of %d views" % [seen, total])


func _whole(tag: String, grab: String, switched: bool) -> void:
	var deck := rider.board.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, Board.DECK_Y, 0))
	var into := deck.affine_inverse()
	var s := -1.0 if switched else 1.0
	var front: bool = grab in ["melon", "method", "nosegrab"]
	var hand := "L" if front != switched else "R"
	var free := "R" if hand == "L" else "L"
	# the edge that gives the grab its name: heel for melon and method, toe for indy, and the two ends
	var held := into * (_at("hand." + hand) + (_at("hand." + hand) - _at("forearm." + hand)).normalized() * 0.03)
	var edge: Vector3 = {"melon": Vector3(-0.1025 * s, 0, clampf(held.z, -0.14, 0.14)), "method": Vector3(-0.1025 * s, 0, clampf(held.z, -0.14, 0.14)), "indy": Vector3(0.1025 * s, 0, clampf(held.z, -0.14, 0.14)),
		"nosegrab": Vector3(0, 0.05, -0.4), "tailgrab": Vector3(0, 0.05, 0.4)}[grab]
	check(held.distance_to(edge) < 0.15, "%s: hand %.2f m from its edge" % [tag, held.distance_to(edge)])
	for side: String in ["L", "R"]:
		var knee := into * _at("shin." + side)
		var bent := rad_to_deg((_at("thigh." + side) - _at("shin." + side)).angle_to(_at("foot." + side) - _at("shin." + side)))
		check(rider.foot_error(side) < 0.03, "%s: %s shoe %.2f m off the bolts" % [tag, side, rider.foot_error(side)])
		check(knee.y > (0.15 if grab == "method" else 0.24), "%s: %s knee only %.2f m over the deck" % [tag, side, knee.y])
		check(knee.x * s > -0.02, "%s: %s knee folds to the heel side (%.2f)" % [tag, side, knee.x * s])
		check(bent > 38.0 and bent < 125.0, "%s: %s knee at %.0f degrees" % [tag, side, bent])
	check(_at("shin.L").distance_to(_at("shin.R")) > 0.33, "%s: knees together (%.2f m)" % [tag, _at("shin.L").distance_to(_at("shin.R"))])
	var hips := into * _at("hips")
	check(hips.y > 0.28 and hips.y < 0.56, "%s: hips %.2f m over the deck" % [tag, hips.y])
	# not a man sat bolt upright on his board: he comes down to it (a method bends the other way, over its heels)
	var trunk := (into * _at("neck") - hips).normalized()
	check(trunk.angle_to(Vector3.UP) > deg_to_rad(18.0), "%s: back only %.0f degrees off upright" % [tag, rad_to_deg(trunk.angle_to(Vector3.UP))])
	var bow := rad_to_deg((_at("spine") - _at("hips")).angle_to(_at("neck") - _at("chest")))
	check(bow < 80.0, "%s: back folded %.0f degrees" % [tag, bow])
	var elbow := rad_to_deg((_at("upper_arm." + free) - _at("forearm." + free)).angle_to(_at("hand." + free) - _at("forearm." + free)))
	check(elbow > 70.0 and elbow < 160.0, "%s: free elbow at %.0f degrees" % [tag, elbow])
	var out := _at("hand." + free) - _at("upper_arm." + free)
	check(out.length() > 0.3 and out.normalized().y < 0.88, "%s: free arm straight up (%.2f of its %.2f m)" % [tag, out.y, out.length()])
	# nothing through anything
	for limb: Array in [["upper_arm.", "forearm.", 0.35, 0.04], ["forearm.", "hand.", 0.0, 0.035], ["shin.", "foot.", 0.0, 0.045], ["thigh.", "shin.", 0.6, 0.05]]:
		for side: String in ["L", "R"]:
			var a := _at(limb[0] + side).lerp(_at(limb[1] + side), limb[2])
			var b := _at(limb[1] + side)
			for part: Array in FLESHED:
				var near := Geometry3D.get_closest_points_between_segments(a, b, _at(part[0]), _at(part[1]))
				var gap := near[0].distance_to(near[1]) - float(limb[3]) - float(part[2])
				check(gap > -0.02, "%s: %s%s %.2f m into his %s" % [tag, limb[0], side, -gap, part[0]])
			if String(limb[0]).contains("arm"):
				for leg: String in ["L", "R"]:
					for bone: Array in [["thigh.", "shin.", 0.06], ["shin.", "foot.", 0.045]]:
						var near := Geometry3D.get_closest_points_between_segments(a, b, _at(bone[0] + leg), _at(bone[1] + leg))
						var gap := near[0].distance_to(near[1]) - float(limb[3]) - float(bone[2])
						check(gap > -0.03, "%s: %s%s %.2f m into his %s%s" % [tag, limb[0], side, -gap, bone[0], leg])
			# through the wood: the segment crosses the plane of the deck inside its outline
			var p := into * a
			var q := into * b
			if p.y * q.y < 0.0:
				var at := p.lerp(q, p.y / (p.y - q.y))
				check(absf(at.x) > 0.1 or absf(at.z) > 0.4, "%s: %s%s goes through the deck" % [tag, limb[0], side])


## How much of the deck, and whether the hand on it, the lens can see past his trunk and legs.
func _uncovered(cam: Camera3D) -> Vector2:
	var limbs := [["hips", "chest", 0.17], ["chest", "head", 0.13], ["thigh.L", "shin.L", 0.09], ["thigh.R", "shin.R", 0.09], ["shin.L", "foot.L", 0.07], ["shin.R", "foot.R", 0.07]]
	var open := func(p: Vector3) -> bool:
		for limb: Array in limbs:
			var a := _at(limb[0])
			var b := _at(limb[1])
			var pair := Geometry3D.get_closest_points_between_segments(cam.global_position, p, a, b)
			if pair[0].distance_to(pair[1]) < float(limb[2]) and pair[0].distance_to(p) > 0.05:
				return false
		return true
	var shown := 0
	for n in 9:
		shown += int(open.call(rider.board.global_transform * Vector3(0, Board.DECK_Y, -0.38 + 0.095 * n)))
	var front: bool = int(rider._grab_data.hand) > 0
	return Vector2(shown / 9.0, float(open.call(_at("hand.L" if front != bool(mock.switch_stance) else "hand.R"))))


## Crouch, pop, flight, landing and roll on the clips, plain, flipped, spun and after a push, either stance:
## the deck never cuts through a leg, and no joint jumps from one tick to the next.
func _clips() -> void:
	for how: String in ["ollie", "kickflip", "heelflip", "treflip", "shove", "spin", "push"]:
		for switched: bool in [false, true]:
			_fresh()
			mock.switch_stance = switched
			mock.speed = 7.0
			mock.velocity = Vector3(0, 0, -7)
			_steps(90)
			if how == "push":
				for i in 50:
					mock.push_phase = 0.001 + i * DT / 1.1
					mock.position += mock.velocity * DT
					rider.step(DT)
				mock.push_phase = 0.0
			var cut := 9.0
			var cut_at := 0.0
			var jump := 0.0
			var jumped := ""
			var last: Dictionary = {}
			for i in 220:
				var t := i * DT - 0.45
				if i == 54:
					mock.state = 1
					mock.velocity.y = 6.4
					mock.ollied.emit(1.0)
				mock.crouch = clampf(i * DT / 0.4, 0.0, 1.0) if t < 0.0 else 0.0
				if mock.state == 1:
					mock.velocity.y -= 22.0 * DT
					if how in ["kickflip", "heelflip", "treflip", "shove"]:
						mock.flip_t = clampf((t - 0.06) / 0.42, 0.0, 1.0)
						mock.flip_kind = how if mock.flip_t > 0.0 and mock.flip_t < 1.0 else ""
						mock.flip_axis = {"kickflip": Vector3(0, 0, 1), "heelflip": Vector3(0, 0, -1), "treflip": Vector3(0, -0.707, 0.707), "shove": Vector3.DOWN}[how]
					if how == "spin":
						mock.spin_deg += 320.0 * DT
						mock.rotation.y = -deg_to_rad(mock.spin_deg)
					if mock.position.y + mock.velocity.y * DT < 0.0:
						mock.state = 0
						mock.landed.emit(-mock.velocity.y)
						mock.velocity.y = 0.0
						mock.position.y = 0.0
						mock.flip_kind = ""
				mock.position += mock.velocity * DT
				rider.step(DT)
				if OS.get_environment("TICK") == how and not switched and t > -0.03 and t < 0.12:
					print("  switch tick %.3f clip %s t %.3f w %.3f age %.2f foot %.2v board %.2v up %.2f hips %.2v rise %.2f" % [t, rider._sk.info.get("title", "") if rider._sk else "-", rider._sk_t, rider._sk_w, rider._sk_age, rider.to_local(_at("foot.L")), rider.board.position, rider.board.basis.y.y, rider.to_local(_at("hips")), mock.velocity.y / rider._takeoff_vy])
				for side: String in ["L", "R"]:
					for limb: Array in [["thigh.", "shin."], ["shin.", "foot."]]:
						for n in 9:
							var on: Vector3 = rider.board.global_transform * Vector3(0, Board.DECK_Y, -0.4 + 0.1 * n)
							var near := Geometry3D.get_closest_point_to_segment(on, _at(limb[0] + side), _at(limb[1] + side))
							if near.distance_to(on) < cut:
								cut = near.distance_to(on)
								cut_at = t
				for bone: String in JOINTS:
					var p := rider.to_local(_at(bone))
					if last.has(bone) and i > 2 and p.distance_to(last[bone]) > jump:
						jump = p.distance_to(last[bone])
						jumped = "%s at %.2f s" % [bone, t]
					last[bone] = p
			print("  %s, switch %s: deck no nearer than %.3f m to a leg (%.2f s), fastest joint %.3f m a tick (%s)" % [how, switched, cut, cut_at, jump, jumped])
			check(cut > 0.08, "%s, switch %s: the deck cuts his leg (%.3f m at %.2f s)" % [how, switched, cut, cut_at])
			check(jump < 0.12, "%s, switch %s: a joint jumps %.3f m in a tick (%s)" % [how, switched, jump, jumped])


## Nine seconds on a rail: never still, busier as the meter swings, never the same picture twice.
func _long_grind() -> void:
	var busy: Array[float] = []
	for needle: float in [0.0, 0.7]:
		_fresh()
		mock.state = 2
		mock.grind_kind = "50-50"
		mock.speed = 10.0
		mock.velocity = Vector3(0, 0, -10)
		_steps(60)
		var stillest := 9.0
		var sum := 0.0
		for part in 18:
			var boxes := {}
			for bone: String in ["hips", "chest", "head", "hand.L", "hand.R"]:
				boxes[bone] = AABB(_at(bone) - rider.global_position, Vector3.ZERO)
			for i in 60:
				mock.balance = needle * sin(i * 0.05 + part)
				rider.step(DT)
				for bone: String in boxes:
					boxes[bone] = (boxes[bone] as AABB).expand(_at(bone) - rider.global_position)
			var moved := 0.0
			for bone: String in boxes:
				moved += (boxes[bone] as AABB).size.length() / boxes.size()
			stillest = minf(stillest, moved)
			sum += moved / 18.0
		busy.append(sum)
		check(stillest > 0.05, "grind, needle %.1f: half a second with only %.3f m of movement" % [needle, stillest])
	print("  grind: joints move %.2f m each half second, %.2f m near tipping" % [busy[0], busy[1]])
	check(busy[1] > busy[0] * 1.25, "busier near the edge (%.2f, %.2f)" % [busy[0], busy[1]])


## Held for nine seconds, a grind or a manual keeps becoming another picture: no second and a half may look like
## the one before it, and he goes up and down in his knees while the feet stay on the bolts.
func _never_frozen() -> void:
	for how: Array in [[2, "50-50"], [2, "boardslide"], [2, "smith"], [3, "manual"], [3, "nose manual"]]:
		_fresh()
		mock.state = how[0]
		mock.set("grind_kind" if how[0] == 2 else "manual_kind", how[1])
		if how[1] == "boardslide":
			mock.rotation.y = PI * 0.5
		mock.speed = 9.0
		mock.velocity = Vector3(0, 0, -9)
		_steps(90)
		var pictures: Array[PackedVector3Array] = []
		var low := 9.0
		var high := -9.0
		var off := 0.0
		var jump := 0.0
		var last := PackedVector3Array()
		for i in 1080:
			rider.step(DT)
			var now := PackedVector3Array()
			for bone in JOINTS:
				now.append(rider.to_local(_at(bone)))
			if not last.is_empty():
				for j in now.size():
					jump = maxf(jump, now[j].distance_to(last[j]))
			last = now
			low = minf(low, now[1].y)
			high = maxf(high, now[1].y)
			off = maxf(off, maxf(rider.foot_error("L"), rider.foot_error("R")))
			if i % 60 == 0:
				pictures.append(now)
		var dullest := 9.0
		for i in pictures.size() - 3:
			var most := 0.0 # against each of the next three, half a second apart
			for k in range(1, 4):
				var sum := 0.0
				for j in 6: # head, chest, hands and elbows
					sum += pictures[i][j].distance_to(pictures[i + k][j]) / 6.0
				most = maxf(most, sum)
			dullest = minf(dullest, most)
		print("  %s: dullest 1.5 s moves him %.2f m, chest between %.2f and %.2f m, fastest %.3f m a tick" % [how[1], dullest, low, high, jump])
		check(dullest > 0.11, "%s: one picture held for 1.5 s (%.3f m)" % [how[1], dullest])
		check(high - low > (0.15 if how[0] == 2 else 0.09), "%s: chest only moves %.2f m up and down" % [how[1], high - low])
		check(off < 0.05, "%s: a foot %.3f m off the bolts" % [how[1], off])
		check(jump < 0.06, "%s: a joint jumps %.3f m in a tick" % [how[1], jump])


## To the end of a real rail: he gathers for the way off, and no arm or trunk angle jumps on the way there.
func _rail_end() -> void:
	var worst := 0.0
	for way: float in [1.0, -1.0]:
		for length: float in [4.0, 14.0, 23.0]:
			_fresh()
			mock.state = 2
			mock.grind_kind = "50-50"
			mock.speed = 9.0
			mock.velocity = Vector3(0, 0, -9)
			mock.rail = Rail.new(PackedVector3Array([Vector3.ZERO, Vector3(0, 0, -length)]))
			mock._rail_speed = 9.0
			mock.grind_dir = way
			var last: Dictionary = {}
			for i in int(length / 9.0 / DT):
				var gone := i * DT * 9.0
				mock._rail_d = gone if way > 0.0 else length - gone
				rider.step(DT)
				var now: Dictionary = rider._hold_now
				if not last.is_empty() and rider._hold_w > 0.05:
					for key: String in ["front", "back", "torso"]:
						worst = maxf(worst, (now[key] as Vector3).distance_to(last[key]))
				last = now.duplicate()
			check(absf(float(rider._hold_now.sink) - float(RiderVisual.LEAVING.sink)) < 0.01, "%.0f m of rail: not gathered at its end (%.2f)" % [length, rider._hold_now.sink])
	print("  rail end: largest change of a held angle in one tick %.1f degrees" % worst)
	check(worst < 3.0, "rail end: a held angle jumps %.1f degrees in a tick" % worst)


func _knee(side: String) -> float:
	return rad_to_deg((_at("thigh." + side) - _at("shin." + side)).angle_to(_at("foot." + side) - _at("shin." + side)))


## One jump on flat ground, as the skater flies it, from the pop to half a second after the wheels are down.
## Returns the straightest knee from 0.15 s before contact to 0.12 s after it, the deepest knee of the next 0.4 s, and how far the hips came down from contact.
func _jump(how: String, up: float, tick: Callable = Callable()) -> Dictionary:
	var straight := 0.0
	var deep := 180.0
	var last: Array[float] = []
	var contact := -1.0
	var hips := 0.0
	var low := 9.0
	var rise := 0.0
	mock.state = 1
	mock.velocity.y = up
	mock.ollied.emit(1.0)
	mock.crouch = 0.0
	mock.push_phase = 0.0
	for i in 400:
		var t := i * DT
		if contact < 0.0:
			mock.velocity.y -= (17.0 if mock.velocity.y > 0.0 else 25.0) * DT
			if how in ["kickflip", "heelflip", "treflip", "shove", "hardflip"]:
				mock.flip_t = clampf((t - 0.05) / 0.45, 0.0, 1.0)
				mock.flip_kind = how if mock.flip_t > 0.0 and mock.flip_t < 1.0 else ""
				mock.flip_axis = {"kickflip": Vector3(0, 0, 1), "heelflip": Vector3(0, 0, -1), "treflip": Vector3(0, -0.707, 0.707), "shove": Vector3.DOWN, "hardflip": Vector3(0.707, 0, 0.707)}[how]
			elif how == "spin":
				mock.spin_deg += 320.0 * DT
				mock.rotation.y = -deg_to_rad(mock.spin_deg)
			elif how == "melon":
				mock.grab_kind = "melon" if t > 0.06 and mock.velocity.y > -2.5 else ""
			if mock.position.y + mock.velocity.y * DT < 0.0:
				contact = t
				mock.state = 0
				mock.landed.emit(-mock.velocity.y)
				mock.velocity.y = 0.0
				mock.position.y = 0.0
				mock.flip_kind = ""
				mock.grab_kind = ""
		mock.position += mock.velocity * DT
		rider.step(DT)
		if tick.is_valid():
			tick.call(t)
		var knee := maxf(_knee("L"), _knee("R"))
		if contact < 0.0:
			last.append(knee)
		else:
			if hips == 0.0:
				hips = _at("hips").y
			if t < contact + 0.12:
				straight = maxf(straight, knee)
				rise = maxf(rise, _at("hips").y - hips)
			if t < contact + 0.4:
				deep = minf(deep, knee)
				low = minf(low, _at("hips").y)
			if t > contact + 0.5:
				break
	for k in last.slice(-18):
		straight = maxf(straight, k)
	return {"straight": straight, "deep": deep, "drop": hips - low, "rise": rise}


## Every trick that ends on flat ground is come down in with bent knees (0.15 s before contact to 0.12 s after it) and then soaked up, from a small hop and
## from a big one, either stance.
func _landings() -> void:
	for how: String in ["ollie", "kickflip", "heelflip", "treflip", "shove", "hardflip", "spin", "melon"]:
		for up: float in [4.9, 7.6]:
			var worst := {"straight": 0.0, "deep": 0.0, "least": 180.0, "drop": 9.0, "rise": 0.0}
			for switched: bool in [false, true]:
				_fresh()
				mock.switch_stance = switched
				mock.speed = 7.0
				mock.velocity = Vector3(0, 0, -7)
				_steps(60)
				for i in 40:
					mock.crouch = i / 40.0
					rider.step(DT)
				var got := _jump(how, up)
				worst = {"straight": maxf(worst.straight, got.straight), "deep": maxf(worst.deep, got.deep), "least": minf(worst.least, got.deep), "drop": minf(worst.drop, got.drop), "rise": maxf(worst.rise, got.rise)}
			print("  %s, %.1f up: knees at most %.0f around contact, then down to %.0f, hips rise %.2f and sink %.2f m" % [how, up, worst.straight, worst.deep, worst.rise, worst.drop])
			check(worst.rise < 0.03, "%s, %.1f up: pops up %.2f m as the wheels touch" % [how, up, worst.rise])
			check(worst.straight < 142.0, "%s, %.1f up: lands on a leg bent only to %.0f degrees" % [how, up, worst.straight])
			check(worst.least > 36.0, "%s, %.1f up: folds right up, %.0f degrees" % [how, up, worst.least])
			check(worst.deep < 100.0, "%s, %.1f up: soaks it up only to %.0f degrees" % [how, up, worst.deep])
			# (still folded over a grab he is at the bottom already)
			check(worst.drop > 0.065 or worst.straight < 90.0 or how == "melon", "%s, %.1f up: hips sink only %.2f m" % [how, up, worst.drop])


## kind -> [seconds, axis for a regular rider, turns of the board seen from him, half turn he makes (1 right), stance it is for]
const TRICKS := {
	"kickflip": [0.5, Vector3(0, 0, 1), 1.0, 0.0, false], "heelflip": [0.5, Vector3(0, 0, -1), 1.0, 0.0, false],
	"shove": [0.45, Vector3(0, -1, 0), 1.0, 0.0, false], "treflip": [0.55, Vector3(0, -0.707, 0.707), 1.0, 0.0, false],
	"hardflip": [0.5, Vector3(0.707, 0, 0.707), 1.0, 0.0, false], "diamond_drop": [0.7, Vector3(0, 1, 0), 1.0, 0.0, false],
	"fs_shove": [0.45, Vector3(0, 1, 0), 0.5, 0.0, false], "bigspin": [0.45, Vector3(0, -1, 0), 0.5, 1.0, false],
	"bigspin front": [0.45, Vector3(0, 1, 0), 0.5, -1.0, false], "bigflip": [0.55, Vector3(0, 0, 1), 1.0, 1.0, false],
	"fakie_flip": [0.5, Vector3(0, 0, 1), 1.0, 0.0, true], "fakie_tre": [0.55, Vector3(0, 0.707, 0.707), 1.0, 0.0, true],
	"halfcab_flip": [0.5, Vector3(0, 0, 1), 1.0, 1.0, true], "halfcab_flip other": [0.5, Vector3(0, 0, 1), 1.0, -1.0, true],
	"no_comply": [0.42, Vector3(0, 1, 0), 0.0, -1.0, false], "no_comply other": [0.42, Vector3(0, 1, 0), 0.0, 1.0, false],
	"boneless": [0.5, Vector3(0, 1, 0), 0.0, 0.0, false],
	"shove to bigspin": [0.45, Vector3(0, -1, 0), 1.0, 1.0, false], "treflip to bigflip": [0.55, Vector3(0, -0.707, 0.707), 1.0, 1.0, false],
	"fakie_flip to halfcab_flip": [0.5, Vector3(0, 0, 1), 1.0, -1.0, true]}
const BECOMES := {"bigspin": [Vector3(0, -1, 0), 0.5], "bigflip": [Vector3(0, 0, 1), 1.0], "halfcab_flip": [Vector3(0, 0, 1), 1.0]}


## Where a shoe stands on the deck: ankle over the grip, and how far it is from the middle of the board.
func _on_deck(side: String) -> Vector3:
	return rider.board.global_transform.affine_inverse() * _at("foot." + side) - Vector3(0, Board.DECK_Y, 0)


## Every trick the skater can ask for, flown the way he flies it: crouch, foot down if it has one, board, half turn,
## catch, wheels down, rolling away in the other stance.
func _tricks() -> void:
	for name: String in TRICKS:
		if OS.has_environment("TRICK") and not name.begins_with(OS.get_environment("TRICK")):
			continue
		for other: bool in [false, true]:
			var row: Array = TRICKS[name]
			var kind := name.get_slice(" ", 0)
			var switched: bool = row[4] != other
			var hand := -1.0 if switched else 1.0
			var plants := kind == "no_comply" or kind == "boneless"
			_fresh()
			mock.switch_stance = switched
			mock.speed = 7.0
			mock.velocity = Vector3(0, 0, -7)
			_steps(60)
			var worst := 0.0
			var who := ""
			var last: Dictionary = {}
			var cut := 9.0
			var cut_at := 0.0
			var road := 9.0
			var road_deep := 9.0
			var grip := 0.0
			var bowed := 0.0
			var head := 9.0
			var caught := Vector2(-1.0, -1.0)
			var knee := 0.0
			var spun_board := 0.0
			var board_was := Basis.IDENTITY
			var clean := 0.0
			var pop := 48 + (9 if plants else 0)
			var landed := -1
			var way: float = row[3] * (1.0 if row[4] == switched else -1.0)
			var axis: Vector3 = row[1]
			mock.flip_board = row[2]
			for i in 260:
				var t := (i - pop) * DT
				if i < 48:
					mock.crouch = i / 54.0
					if kind == "boneless": # back is held for it, and back is the brake as well
						mock.slide_angle = 0.9 * hand if i < 26 else 0.0
					if plants and i > 26:
						mock.plant_kind = kind
				elif i < pop:
					mock.plant_t = (i - 47) / 9.0
					mock.flip_kind = kind
					mock.flip_axis = axis if not switched else Vector3(axis.x, -axis.y, -axis.z)
				elif i == pop:
					mock.state = 1
					mock.crouch = 0.0
					mock.plant_t = 0.0
					mock.plant_kind = ""
					mock.velocity.y = 5.9 if float(row[0]) < 0.6 else 7.4
					mock.ollied.emit(1.0)
				if mock.state == 1:
					mock.velocity.y -= (17.0 if mock.velocity.y > 0.0 else 21.0) * DT
					var p := clampf((t - (0.0 if plants else 0.03)) / float(row[0]), 0.0, 1.0)
					if p > 0.4 and name.contains(" to "):
						kind = name.get_slice(" to ", 1)
						axis = BECOMES[kind][0]
						mock.flip_board = BECOMES[kind][1]
					mock.flip_axis = axis if not switched else Vector3(axis.x, -axis.y, -axis.z)
					mock.flip_kind = kind if p < 1.0 and (p > 0.0 or plants) else ""
					mock.flip_t = p
					var from := 0.12 if name.contains(" to ") else 0.02
					mock.spin_deg = 180.0 * way * smoothstep(from, 0.46, t)
					mock.rotation.y = -deg_to_rad(mock.spin_deg)
					if p >= 0.9 and caught.x < 0.0:
						caught = Vector2(0, 0)
					if mock.position.y + mock.velocity.y * DT < 0.0:
						landed = i
						mock.state = 0
						mock.landed.emit(-mock.velocity.y)
						mock.velocity.y = 0.0
						mock.position.y = 0.0
						mock.flip_kind = ""
						mock.rotation.y = 0.0
						mock.spin_deg = 0.0
						if way != 0.0:
							mock.switch_stance = not mock.switch_stance
				mock.position += mock.velocity * DT
				rider.step(DT)
				var foot := rider.hero.ankle_height()
				if plants and i >= pop - 3 and i < pop + 3:
					var low := minf(_at("foot.L").y, _at("foot.R").y) - foot
					if i < pop:
						road = minf(road, absf(low))
					road_deep = minf(road_deep, low)
				if kind == "boneless" and i >= pop - 3 and i < pop + 20:
					var held := _at("hand.R" if not switched else "hand.L")
					grip = maxf(grip, rider.board.global_transform.affine_inverse().basis.x.length() * held.distance_to(rider.board.global_transform * Vector3(Board.HALF_WIDTH * hand, Board.DECK_Y, 0.0)))
				if OS.has_environment("TRICK") and (plants and i % 2 == 0 or t > 0.3 and t < 0.5) and i > 40 and i < 110:
					print("    %.3f clip %.2f w %.2f feet %.2f %.2f hand %.2f hand_w %.2f plant %.2f knees %.0f %.0f shin %.2v thigh %.2v" % [t, rider._sk_t, rider._sk_w, _at("foot.L").y - foot, _at("foot.R").y - foot, _at("hand.R").distance_to(rider.board.global_transform * Vector3(Board.HALF_WIDTH * hand, Board.DECK_Y, 0.0)), rider._hand_w, rider._plant_w, _knee("L"), _knee("R"), _at("shin.L" if not switched else "shin.R") - mock.position, _at("thigh.L" if not switched else "thigh.R") - mock.position])
				if plants and i > 8 and (mock.state == 0 and i <= pop or mock.state == 1):
					bowed = maxf(bowed, rad_to_deg((_at("chest") - _at("hips")).angle_to(Vector3.UP)))
					head = minf(head, _at("head").y - mock.position.y)
				if caught == Vector2.ZERO:
					caught = Vector2(_on_deck("L").y, _on_deck("R").y)
					var lead := "R" if switched else "L"
					var ahead := (rider.global_transform.affine_inverse() * _at("foot." + ("L" if switched else "R"))).z - (rider.global_transform.affine_inverse() * _at("foot." + lead)).z
					check(ahead > 0.2, "%s, switch %s: his feet have changed ends (%.2f m)" % [name, switched, ahead])
					for side: String in ["L", "R"]:
						var on := _on_deck(side)
						clean = maxf(clean, maxf(absf(on.x) - 0.18, absf(on.z) - 0.36))
				if landed >= 0 and i <= landed + 14 or mock.state == 1 and mock.velocity.y < -4.2:
					knee = maxf(knee, maxf(_knee("L"), _knee("R")))
				for side: String in ["L", "R"]:
					for limb: Array in [["thigh.", "shin."], ["shin.", "foot."]]:
						for n in 9:
							var on: Vector3 = rider.board.global_transform * Vector3(0, Board.DECK_Y, -0.4 + 0.1 * n)
							var near := Geometry3D.get_closest_point_to_segment(on, _at(limb[0] + side), _at(limb[1] + side))
							if near.distance_to(on) < cut:
								cut = near.distance_to(on)
								cut_at = t
				var b := rider.board.global_transform.basis
				if i > 0:
					var step := absf(rad_to_deg((board_was.inverse() * b).get_rotation_quaternion().get_angle()))
					if step > 180.0:
						step = 360.0 - step
					if absf(b.z.dot(board_was.z)) > 0.9 and b.z.dot(board_was.z) < 0.0:
						step = 180.0 - step # nose for tail: the same board
					spun_board = maxf(spun_board, step)
				board_was = b
				for bone: String in JOINTS:
					var at := _at(bone) - mock.position
					if last.has(bone) and i > 2 and at.distance_to(last[bone]) > worst:
						worst = at.distance_to(last[bone])
						who = "%s at %.2f s" % [bone, t]
					last[bone] = at
			var tag := "%s, switch %s" % [name, switched]
			if OS.has_environment("WHY") or not other:
				print("  %s: fastest joint %.3f (%s), board %.0f degrees a tick, shoes at the catch %.2f %.2f, knees %.0f, deck %.2f m from a leg (%.2f s)%s" % [tag, worst, who, spun_board, caught.x, caught.y, knee, cut, cut_at,
						", foot %.2f m off the road, hand %.2f m off the edge, bowed %.0f, head at %.2f m" % [road, grip, bowed, head] if plants else ""])
			check(landed > 0 and rider.foot_error("L") < 0.03 and rider.foot_error("R") < 0.03, tag + ": rolls away with both feet on")
			check(rider.board.transform.basis.y.y > 0.97 and absf(rider.board.transform.basis.z.z) > 0.97, tag + ": rolls away on a straight board")
			check(maxf(caught.x, caught.y) < 0.17 and minf(caught.x, caught.y) > 0.06, "%s: shoes %.2f and %.2f m over the deck when the catch is heard" % [tag, caught.x, caught.y])
			check(clean < 0.03, "%s: a shoe %.2f m off the edge at the catch" % [tag, clean])
			check(worst < (0.16 if captured else 0.22), "%s: a joint jumps %.2f m in a tick (%s)" % [tag, worst, who])
			check(spun_board < 35.0, "%s: the board jumps %.0f degrees in a tick" % [tag, spun_board])
			check(knee < 142.0, "%s: comes down on a leg bent only to %.0f" % [tag, knee])
			check(cut > (0.07 if captured else 0.03), "%s: the deck cuts his leg (%.3f m at %.2f s)" % [tag, cut, cut_at])
			if plants:
				check(road < 0.05 and road_deep > -0.04, "%s: his foot is %.2f m off the road when he goes, %.2f at the lowest" % [tag, road, road_deep])
				check(bowed < 62.0 and head > 0.6, "%s: folded over the board, back %.0f degrees over and head at %.2f m" % [tag, bowed, head])
			if kind == "boneless":
				check(grip < (0.2 if captured else 0.22), "%s: the hand is %.2f m off the board" % [tag, grip])


## A flip is never one picture: in any tenth of a second of it head, chest, elbows and hands go somewhere (seen from his own
## hips), the shoulders turn against the board, the front shoe is flicked out over the edge and the knees come up.
func _flip_work() -> void:
	for kind: String in ["kickflip", "heelflip", "treflip", "hardflip", "bigflip"]:
		for switched: bool in [false, true]:
			for long: float in [0.5, 0.62]:
				var row: Array = TRICKS[kind]
				_fresh()
				mock.switch_stance = switched
				mock.speed = 7.0
				mock.velocity = Vector3(0, 0, -7)
				_steps(60)
				for i in 40:
					mock.crouch = i / 46.0
					_steps(1)
				mock.state = 1
				mock.crouch = 0.0
				mock.velocity.y = 6.6
				mock.ollied.emit(1.0)
				mock.flip_axis = row[1] if not switched else Vector3(row[1].x, -row[1].y, -row[1].z)
				mock.flip_board = row[2]
				var seen: Array[PackedVector3Array] = []
				var yaw := Vector2.ZERO
				var ahead := Vector2.ZERO
				var flick := 0.0
				var bent := 180.0
				var i := 0
				while mock.velocity.y > -6.0:
					i += 1
					var p := clampf((i * DT - 0.03) / long, 0.0, 1.0)
					mock.flip_kind = kind if p > 0.0 and p < 1.0 else ""
					mock.flip_t = p
					mock.velocity.y -= (17.0 if mock.velocity.y > 0.0 else 21.0) * DT
					mock.position += mock.velocity * DT
					rider.step(DT)
					if p < 0.04 or p > 0.96:
						continue
					var now := PackedVector3Array()
					for bone: String in ["head", "chest", "forearm.L", "forearm.R", "hand.L", "hand.R"]:
						now.append(rider.to_local(_at(bone)) - rider.to_local(_at("hips")))
					seen.append(now)
					var across := rider.to_local(_at("upper_arm.L")) - rider.to_local(_at("upper_arm.R"))
					if seen.size() == 1:
						ahead = Vector2(across.x, across.z)
					var angle := rad_to_deg(ahead.angle_to(Vector2(across.x, across.z)))
					yaw = Vector2(minf(yaw.x, angle), maxf(yaw.y, angle))
					if p < 0.55:
						flick = maxf(flick, absf(rider.to_local(_at("foot.L" if not switched else "foot.R")).x - rider.to_local(_at("foot.R" if not switched else "foot.L")).x))
					bent = minf(bent, maxf(_knee("L"), _knee("R")))
				var still := 9.0
				for n in seen.size() - 12:
					var sum := 0.0
					for j in 6:
						sum += seen[n][j].distance_to(seen[n + 12][j]) / 6.0
					still = minf(still, sum)
				var tag := "%s, %.2f s, switch %s" % [kind, long, switched]
				print("  flips: %s: least in a tenth of a second %.3f m, shoulders turn %.0f degrees, front shoe out %.2f m, knees %.0f" % [tag, still, yaw.y - yaw.x, flick, bent])
				check(still > 0.035, "%s: the upper body hangs there, %.3f m in a tenth of a second" % [tag, still])
				check(yaw.y - yaw.x > 30.0, "%s: shoulders turn only %.0f degrees" % [tag, yaw.y - yaw.x])
				check(flick > 0.12, "%s: front shoe goes out only %.2f m" % [tag, flick])
				check(bent < 100.0, "%s: knees come up only to %.0f degrees" % [tag, bent])


## Landing a 180 the skater's node jumps half round and the stance changes its name. He himself does neither.
func _half_turns() -> void:
	for up: float in [4.9, 7.0]:
		for way: float in [1.0, -1.0]:
			_fresh()
			mock.speed = 7.0
			mock.velocity = Vector3(0, 0, -7)
			_steps(60)
			mock.state = 1
			mock.velocity.y = up
			mock.ollied.emit(1.0)
			var last: Dictionary = {}
			var jump := 0.0
			var who := ""
			var since := -1
			for i in 220:
				if mock.state == 1:
					mock.velocity.y -= (17.0 if mock.velocity.y > 0.0 else 21.0) * DT
					mock.spin_deg = 172.0 * way * smoothstep(0.0, 0.42, i * DT)
					mock.rotation.y = -deg_to_rad(mock.spin_deg)
					if mock.position.y + mock.velocity.y * DT < 0.0:
						since = 0
						mock.state = 0
						mock.landed.emit(-mock.velocity.y)
						mock.velocity.y = 0.0
						mock.position.y = 0.0
						mock.rotation.y = 0.0
						mock.spin_deg = 0.0
						mock.switch_stance = true
				mock.position += mock.velocity * DT
				rider.step(DT)
				var now: Dictionary = {}
				for bone: String in JOINTS:
					now[bone] = _at(bone) - mock.position
					if since >= 0 and since < 60 and now[bone].distance_to(last[bone]) > jump:
						jump = now[bone].distance_to(last[bone])
						who = "%s, %d ticks in" % [bone, since]
				last = now
				since += 1 if since >= 0 else 0
			print("  180 %s, %.1f up: fastest joint after landing %.3f m a tick (%s)" % ["right" if way > 0.0 else "left", up, jump, who])
			check(jump < 0.17, "180 %s, %.1f up: he jumps %.2f m in a tick as he lands (%s)" % ["right" if way > 0.0 else "left", up, jump, who])
			check(rider.foot_error("L") < 0.03 and rider.foot_error("R") < 0.03, "180: feet on the bolts after it")


## Ten seconds of rolling, or standing, with nothing asked of him: another stance comes and goes, softly.
func _long() -> void:
	for speed: float in [6.0, 0.0]:
		_fresh()
		mock.speed = speed
		mock.velocity = Vector3(0, 0, -speed)
		var last: Dictionary = {}
		var jump := 0.0
		var worn := 0.0
		for i in 1500:
			mock.position += mock.velocity * DT
			rider.step(DT)
			worn = maxf(worn, rider._sk_w)
			for bone: String in JOINTS:
				var at := _at(bone) - mock.position
				if last.has(bone) and i > 200:
					jump = maxf(jump, at.distance_to(last[bone]))
				last[bone] = at
		print("  12 s at %.0f m/s: captured stance worn up to %.2f, fastest joint %.3f m a tick" % [speed, worn, jump])
		check(jump < 0.035, "12 s at %.0f m/s: a joint moves %.3f m in a tick" % [speed, jump])
		check((worn > 0.7) == captured, "12 s at %.0f m/s: captured stance worn %.2f" % [speed, worn])


## Straight out of a push: a fifth of a second of crouch must show on the ground, and a tap with none at all must
## still drop him under the board as it leaves the ground.
func _tap() -> void:
	for held: float in [0.03, 0.2]:
		_fresh()
		mock.speed = 7.0
		mock.velocity = Vector3(0, 0, -7)
		_steps(60)
		var stood := 0.0 # the tallest he stands in a stroke
		for i in 146:
			mock.push_phase = fposmod(0.001 + i * DT / 1.1, 1.0)
			mock.position += mock.velocity * DT
			rider.step(DT)
			if i > 66:
				stood = maxf(stood, _at("hips").y)
		mock.push_phase = 0.0
		var low := {"hips": 9.0, "knee": 180.0}
		var look := func(t: float) -> void:
			if t < 0.16:
				low.hips = minf(low.hips, _at("hips").y - mock.position.y)
				low.knee = minf(low.knee, maxf(_knee("L"), _knee("R")))
		for i in int(held / DT):
			mock.crouch = i * DT / 0.45
			mock.position += mock.velocity * DT
			rider.step(DT)
			look.call(0.0)
		_jump("ollie", 4.9, look)
		print("  tap of %.2f s out of a push: hips %.2f m down, knees to %.0f" % [held, stood - low.hips, low.knee])
		check(stood - low.hips > (0.12 if held > 0.1 else 0.1), "tap of %.2f s: hips only sink %.2f m" % [held, stood - low.hips])
		check(low.knee < 100.0, "tap of %.2f s: knees only bend to %.0f" % [held, low.knee])


## A fall keeps moving, never lies there stretched out, hits the ground with his weight, gets up off a hand, and the board
## goes its own way until then. Every kind, at the length the game has and at a longer one.
func _bails() -> void:
	for row: Array in [["knees", 2.0], ["seat", 4.0], ["hip", 6.0], ["dive", 8.0], ["roll", 9.0], ["blown", 5.0], ["hurled", 9.0]]:
		for long: float in [0.88, 1.2, 1.5]:
			for again in 2:
				_fall_once(row[0], row[1], long, again == 0)
	rider.remove_meta("force")
	# what threw him and which way he moved decide how he goes down
	for row: Array in [["yaw", Vector3(0, 0, -9.0), ["roll", "dive", "hip"]], ["wall", Vector3(0, 0, 4.0), ["seat"]], ["balance", Vector3(4.0, 0, -5.0), ["hip", "roll"]],
			["yaw", Vector3(0, 0, -2.0), ["knees"]], ["manual", Vector3(0, 0, -7.0), ["seat", "hip"]]]:
		_fresh()
		mock.bail_reason = row[0]
		rider._manual_dir = 1.0
		var seen := {}
		for n in 4:
			var kind := rider._pick_fall(row[1])
			rider._fall = kind
			seen[kind] = true
			check(kind in row[2], "thrown by %s at %s he falls like a %s" % [row[0], row[1], kind])
		check(seen.size() == mini((row[2] as Array).size(), 2), "thrown by %s: always the same fall" % row[0])


func _fall_once(kind: String, speed: float, long: float, tell: bool) -> void:
	_fresh()
	mock.speed = speed
	mock.velocity = Vector3(0, 0, -speed)
	rider.set_meta("force", kind)
	_steps(40)
	mock.state = 6
	mock.bail_t = long
	var flat := 0.0
	var still := 9.0
	var apart := 0.0
	var under := 9.0
	var jump := 0.0
	var jumped := ""
	var lowest := 9.0
	var hands_at := -1.0 ## when the first hand is on the road, and when his chest is down
	var chest_at := -1.0
	var bumped := 9.0 ## head over the road, unless he rolls over it
	var headlong := 9.0 ## head over hips while he gets up
	var calm := 0.0 ## longest he stays down and quiet before he gets up
	var rest := 0.0
	var frog := 0.0 ## widest angle between his thighs, seen from above, while he lies on his front
	var split := 0.0 ## and in whichever direction
	var wings := 0.0 ## seconds with both arms straight out to the sides on his way over
	var aloft := 0.0 ## higher hand over the road once he lies there, a fall on the hip
	var braced := 9.0 ## a hand under him while his chest is already off the road
	var before: Array[Vector3] = []
	var trail: Array = []
	for i in int(long / DT):
		mock.velocity = mock.velocity.move_toward(Vector3.ZERO, 7.0 * DT)
		mock.position += mock.velocity * DT
		mock.bail_t = long - i * DT
		rider.step(DT)
		var now: Array[Vector3] = []
		for bone in JOINTS:
			now.append(_at(bone) - mock.position)
		now.append(_at("hips") - mock.position)
		for n in before.size():
			if before[n].distance_to(now[n]) > jump:
				jump = before[n].distance_to(now[n])
				jumped = "%s at %.2f s" % [JOINTS[n] if n < JOINTS.size() else "hips", i * DT]
		before = now
		trail.append(now)
		for p in now:
			under = minf(under, p.y)
		var chest := _at("chest").y - mock.position.y
		lowest = minf(lowest, chest)
		if hands_at < 0.0 and minf(_at("hand.L").y, _at("hand.R").y) - mock.position.y < 0.1:
			hands_at = i * DT
		if chest_at < 0.0 and (chest < 0.3 or _at("hips").y - mock.position.y < 0.19):
			chest_at = i * DT
		if kind != "roll":
			bumped = minf(bumped, _at("head").y - mock.position.y)
		var back := (_at("chest") - _at("hips")).normalized()
		if rider._fall_down > 0.84 and rider._fall_up <= 0.1 and absf(back.y) < 0.5: # lying, not still on his way over
			var legs: Array[Vector3] = [_at("shin.L") - _at("thigh.L"), _at("shin.R") - _at("thigh.R")]
			split = maxf(split, rad_to_deg(legs[0].angle_to(legs[1])))
			var plan := [Vector2(legs[0].x, legs[0].z), Vector2(legs[1].x, legs[1].z)]
			if minf(plan[0].length(), plan[1].length()) > 0.24: # a thigh he kneels on points down, not to a side
				frog = maxf(frog, rad_to_deg(absf((plan[0] as Vector2).angle_to(plan[1]))))
		if kind != "hip" and rider._fall_down > 0.6 and rider._fall_up <= 0.0:
			var reach_l := (_at("hand.L") - _at("upper_arm.L")).normalized()
			var reach_r := (_at("hand.R") - _at("upper_arm.R")).normalized()
			if absf(reach_l.dot(back)) < 0.5 and absf(reach_r.dot(back)) < 0.5 and reach_l.dot(reach_r) < -0.3 and (_at("hand.L") - _at("upper_arm.L")).length() > 0.42 and (_at("hand.R") - _at("upper_arm.R")).length() > 0.42:
				wings += DT
		if kind == "hip" and rider._fall_down > 0.95 and rider._fall_up <= 0.0:
			aloft = maxf(aloft, maxf(_at("hand.L").y, _at("hand.R").y) - mock.position.y)
		if rider._fall_up > 0.12:
			headlong = minf(headlong, _at("head").y - _at("hips").y)
		elif rider._fall_up <= 0.0 and rider._fall_down > 0.6 and i >= 6:
			var gone := 0.0
			for n in now.size():
				gone += (trail[i - 6][n] as Vector3).distance_to(now[n]) / now.size()
			rest = rest + DT if gone < 0.06 else 0.0
			calm = maxf(calm, rest)
		if rider._fall_up > 0.05 and chest > 0.4:
			braced = minf(braced, minf(_at("hand.L").y, _at("hand.R").y) - mock.position.y)
		var trunk := (_at("chest") - _at("hips")).normalized()
		if absf(trunk.y) < 0.35 and _knee("L") > 145.0 and _knee("R") > 145.0:
			flat += DT
		if rider._fall_up <= 0.0:
			apart = maxf(apart, rider.board.global_position.distance_to((_at("foot.L") + _at("foot.R")) * 0.5))
		if i >= 14:
			var moved := 0.0
			for n in now.size():
				moved += (trail[i - 12][n] as Vector3).distance_to(now[n]) / now.size()
			still = minf(still, moved)
	mock.state = 0
	mock.bail_t = 0.0
	_steps(100)
	var tag := "%s at %.0f m/s, %.2f s" % [kind, speed, long]
	if tell:
		print("  %s: board gets %.2f m away, stillest tenth %.2f m, lowest joint %.2f m, chest down to %.2f, hand on the road %.2f, fastest %.2f m a tick (%s)" % [tag, apart, still, under, lowest, braced, jump, jumped])
	check(flat < 0.05, "%s: lies stretched out for %.2f s" % [tag, flat])
	if tell:
		print("    hands down at %.2f s, body at %.2f s, head no lower than %.2f m, over his hips by %.2f m getting up, fastest %.2f m a tick (%s), quiet for %.2f s" % [hands_at, chest_at, bumped, headlong, jump, jumped, calm])
	check(hands_at > 0.0 and (chest_at < 0.0 or hands_at < chest_at + 0.035), "%s: his body is down at %.2f s, his hands at %.2f" % [tag, chest_at, hands_at])
	check(bumped > 0.1, "%s: lands on his head (%.2f m)" % [tag, bumped])
	check(headlong > (-0.15 if long < 1.0 else -0.05), "%s: gets up head down (%.2f m)" % [tag, headlong])
	check(calm > (0.08 if long > 1.3 else 0.04) or long < 1.0 or kind == "roll", "%s: up again before he has come to rest (%.2f s)" % [tag, calm])
	if tell:
		print("    legs on his front: %.0f degrees apart from above, %.0f at all, arms like wings for %.2f s" % [frog, split, wings])
	check(frog < 40.0 and split < 45.0, "%s: lies there like a frog, thighs %.0f degrees apart from above, %.0f at all" % [tag, frog, split])
	check(wings < 0.05, "%s: both arms out like wings for %.2f s" % [tag, wings])
	check(aloft < 0.35, "%s: an arm hangs %.2f m up while he lies there" % [tag, aloft])
	check(still > 0.01, "%s: lies still (%.3f m in a tenth of a second)" % [tag, still])
	check(apart > 0.6, "%s: the board stays with him (%.2f m)" % [tag, apart])
	check(under > -0.06, "%s: %.2f m into the ground" % [tag, under])
	check(lowest < 0.5, "%s: his chest stays %.2f m up" % [tag, lowest])
	check(braced < 0.13, "%s: gets up without a hand on the road (%.2f m)" % [tag, braced])
	check(jump < 0.2, "%s: a joint jumps %.2f m in a tick (%s)" % [tag, jump, jumped])
	check(rider.foot_error("L") < 0.03 and rider.foot_error("R") < 0.03 and rider.board.transform.origin.length() < 0.05, "%s: back on the board" % tag)


## A blow can be read: within a quarter of a second his chest and head are on the far side of his feet from the man who
## hit him, the board goes the other way, and he is not rolled up small.
func _blows() -> void:
	for row: Array in [["ahead", Vector3(0, 0, 4)], ["behind", Vector3(0, 0, -4)], ["the left", Vector3(4, 0, 0)], ["the right", Vector3(-4, 0, 0)], ["the shoulder", Vector3(2.8, 0, 2.8)]]:
		for speed: float in [2.0, 9.0]:
			for switched: bool in [false, true]:
				_fresh()
				mock.switch_stance = switched
				mock.speed = speed
				mock.velocity = Vector3(0, 0, -speed)
				_steps(60)
				var way: Vector3 = (row[1] as Vector3).normalized()
				mock.velocity += row[1]
				mock.bail_reason = "hit"
				mock.state = 6
				var lean := 0.0
				var small := 9.0
				var board := 0.0
				for i in 60: # half a second
					mock.velocity = mock.velocity.move_toward(Vector3.ZERO, 7.0 * DT)
					mock.position += mock.velocity * DT
					mock.bail_t = 1.5 - i * DT
					rider.step(DT)
					var feet := (_at("foot.L") + _at("foot.R")) * 0.5
					if i == 30:
						lean = (_at("head") - feet).dot(way)
					if i > 12:
						var long := 0.0
						for bone: String in ["foot.L", "foot.R", "hand.L", "hand.R"]:
							long = maxf(long, _at(bone).distance_to(_at("head")))
						small = minf(small, long)
					board = (rider.board.global_position - _at("hips")).dot(way)
				var tag := "hit from %s at %.0f m/s, switch %s" % [row[0], speed, switched]
				print("  %s: falls like a %s, head %.2f m beyond his feet after 0.25 s, never shorter than %.2f m, board %.2f m" % [tag, rider._fall, lean, small, board])
				check(lean > 0.45, "%s: his head is only %.2f m further from the blow than his feet" % [tag, lean])
				check(small > 0.95, "%s: rolls up to %.2f m" % [tag, small])
				check(board < -0.5, "%s: the board goes with him (%.2f m)" % [tag, board])


## No change of state puts him somewhere else from one picture to the next: at 30 pictures a second his head goes up or down
## by a third of a metre at the most, over the skater's own spot. Left out on purpose: being put down elsewhere (a respawn, a
## teleport), and what the skater himself does (a drop, a kicker), which is subtracted. Allowed half a metre: the fall that goes
## head over heels and the one that rolls like a log, once he is over. There his head goes round with him, it is not a jump.
func _head_pops() -> void:
	var worst := {}
	for switched: bool in [false, true]:
		var each := {
			"blow after blow in a slide": func(i: int) -> void:
				mock.slide_angle = 1.2
				mock.attacking_t = fmod(i * DT, 0.31) / 0.3 if i > 40 and fmod(i * DT, 0.31) < 0.3 else 0.0,
			"slide thrown round": func(i: int) -> void:
				mock.slide_angle = 1.2 if i < 200 else 0.0
				if i in [90, 150]:
					mock.rotation.y += PI
				if i == 170:
					mock.velocity = mock.velocity.rotated(Vector3.UP, 2.4),
			"turned round by his own blow in a slide": func(i: int) -> void:
				mock.slide_angle = -1.1 if i < 90 else 1.0
				mock.lean = 0.55
				mock.velocity = Vector3(0, 0, -8).rotated(Vector3.UP, 1.0 if i < 90 else 0.0)
				if i == 90:
					mock.rotation.y += 2.4
				mock.attacking_t = clampf((i - 90) * DT / 0.35, 0.001, 0.99) if i >= 90 and i < 130 else 0.0,
			"slide let go for a jump": func(i: int) -> void:
				mock.slide_angle = 1.2 if i < 80 else 0.0
				mock.crouch = clampf((i - 80) / 20.0, 0.0, 1.0)
				if i == 130:
					mock.crouch = 0.0
					_hop(6.5),
			"hard landing with a blow and the brakes": func(i: int) -> void:
				if i == 10:
					mock.position.y = 5.0
					mock.state = 1
					mock.velocity.y = 0.0
				mock.slide_angle = 0.8 if mock.state == 0 and i > 60 else 0.0
				mock.attacking_t = clampf((i - 60) * DT / 0.3, 0.0, 0.99) if i > 60 and i < 96 else 0.0,
			"crouch and pop": func(i: int) -> void:
				mock.crouch = clampf(i / 20.0, 0.0, 1.0) if i < 60 else 0.0
				if i == 60:
					_hop(7.0),
			"quick pop with a blow": func(i: int) -> void:
				mock.attacking_t = clampf((i - 20) * DT / 0.3, 0.0, 0.99) if i > 20 and i < 56 else 0.0
				if i == 32:
					_hop(5.0),
			"on to a rail and off": func(i: int) -> void:
				if i == 10:
					_hop(5.0)
				if i == 60:
					mock.state = 2
					mock.grind_kind = "50-50"
					mock.velocity.y = 0.0
				if i == 200:
					mock.grind_kind = ""
					_hop(4.0),
			"manual": func(i: int) -> void:
				mock.manual_kind = "manual"
				mock.state = 3 if i > 30 and i < 150 else 0,
			"grab": func(i: int) -> void:
				if i == 10:
					_hop(8.0)
				mock.grab_kind = "melon" if i > 24 and i < 80 else "",
			"stumble": func(i: int) -> void:
				if i in [20, 150]:
					rider._on_stumbled("yaw" if i == 20 else "flip"),
			"off the board and on": func(i: int) -> void:
				mock.speed = 1.4 if i < 330 else 0.0
				mock.velocity = Vector3(0, 0, -mock.speed)
				if i == 20:
					rider._on_mission_finished("m", "", true, 1)
				if i > 380:
					mock.push_phase = fmod((i - 380) / 132.0, 1.0),
		}
		for kind: String in ["roll", "dive", "hip", "seat", "knees", "blown", "hurled"]:
			for long: float in [1.5]: # Skater.BAIL_TIME; a tapped button only shortens the end of it
				each["%s, %.2f s, up and on" % [kind, long]] = func(i: int) -> void:
					if i == 20:
						rider.set_meta("force", kind)
						mock.state = 6
						mock.bail_reason = "yaw"
					mock.bail_t = maxf(long - (i - 20) * DT, 0.0)
					if i > 20:
						mock.velocity = mock.velocity.move_toward(Vector3.ZERO if mock.state == 6 else Vector3(0, 0, -4), 7.0 * DT)
					if i > 20 and mock.bail_t <= 0.0:
						mock.state = 0
		for how: String in each:
			_fresh()
			mock.switch_stance = switched
			mock.speed = 8.0
			mock.velocity = Vector3(0, 0, -8)
			_steps(40)
			var was := PackedFloat32Array()
			var most := 0.0
			var when := 0.0
			for i in 440 if how == "off the board and on" else 330:
				(each[how] as Callable).call(i)
				if mock.state == 1:
					mock.velocity.y -= 20.0 * DT
					if mock.position.y + mock.velocity.y * DT < 0.0:
						mock.state = 0
						mock.landed.emit(-mock.velocity.y)
						mock.velocity.y = 0.0
						mock.position.y = 0.0
				mock.position += mock.velocity * DT
				rider.step(DT)
				was.append(_at("head").y - mock.position.y)
				var tumbles: bool = rider._fall in ["roll", "hip"] and mock.state == 6 and rider._fall_down > 0.2
				if was.size() > 4 and absf(was[-1] - was[-5]) * (0.35 / 0.5 if tumbles else 1.0) > most:
					most = absf(was[-1] - was[-5]) * (0.35 / 0.5 if tumbles else 1.0)
					when = i * DT
			if rider.has_meta("force"):
				rider.remove_meta("force")
			if OS.get_environment("HEADS") != "" and how.begins_with(OS.get_environment("HEADS")):
				print("  heads ", Array(was).slice(20, 200).map(func(h: float) -> String: return "%.2f" % h))
			print("  head: %s, switch %s: %.2f m between two pictures at the most (%.2f s)" % [how, switched, most, when])
			check(most < 0.35, "%s, switch %s: his head jumps %.2f m between two pictures (%.2f s)" % [how, switched, most, when])


func _hop(up: float) -> void:
	mock.state = 1
	mock.velocity.y = up
	mock.ollied.emit(1.0)


## A post on his way down is passed on one side of it, a wall is fallen along, and the board is never in his legs.
func _in_the_way() -> void:
	for kind: String in ["dive", "roll", "hip", "blown", "hurled", "seat"]:
		for aside: float in [-0.12, 0.0, 0.15]:
			for what: String in ["post", "wall"]:
				if what == "wall" and aside != 0.0:
					continue
				_fresh()
				rider.set_meta("force", kind)
				mock.speed = 6.0
				mock.velocity = Vector3(0, 0, -6)
				_steps(40)
				if what == "post":
					mock.posts = [Vector4(aside, 0.0, -1.3, 0.05)]
				else:
					mock.wall_z = -1.5
				mock.state = 6
				mock.bail_t = 1.5
				var through := 9.0
				var who := ""
				var into := 0.0
				var cut := 9.0
				var last := Vector3.INF
				var jump := 0.0
				for i in 180:
					mock.velocity = mock.velocity.move_toward(Vector3.ZERO, 7.0 * DT)
					if mock.position.z + mock.velocity.z * DT < mock.wall_z + 0.35:
						mock.velocity.z = 0.0
					mock.position += mock.velocity * DT
					mock.bail_t = 1.5 - i * DT
					rider.step(DT)
					var hips := _at("hips") - mock.position
					if last.is_finite():
						jump = maxf(jump, hips.distance_to(last))
					last = hips
					if rider._fall_up > 0.0:
						break
					for n in range(1, 17):
						var a := rider._faller.joints[n]
						var b := rider._faller.joints[Humanoid.PARENTS[n]]
						if what == "post" and i > 6:
							var near := Geometry2D.get_closest_point_to_segment(Vector2(aside, -1.3), Vector2(a.x, a.z), Vector2(b.x, b.z))
							if near.distance_to(Vector2(aside, -1.3)) < through:
								through = near.distance_to(Vector2(aside, -1.3))
								who = "%s at %.2f s" % [Humanoid.BONES[n], i * DT]
						into = maxf(into, mock.wall_z - a.z)
					if i > 24:
						for bone: Array in [[8, 9], [9, 10], [14, 15], [15, 16]]:
							var z := rider.board.global_basis.z.normalized() * 0.34
							var o := rider.board.global_position
							var two := Geometry3D.get_closest_points_between_segments(o - z, o + z, rider._faller.joints[bone[0]], rider._faller.joints[bone[1]])
							cut = minf(cut, two[0].distance_to(two[1]))
				var tag := "%s at a %s %.2f m aside" % [kind, what, aside]
				print("  in the way: %s: post %.2f m from his bones, %.2f m into the wall, board %.2f m from his legs, hips move %.2f m a tick" % [tag, through, into, cut, jump])
				check(through > 0.09, "%s: goes through it (%.2f m, %s)" % [tag, through, who])
				check(into < 0.1, "%s: %.2f m of him in it" % [tag, into])
				check(cut > 0.1, "%s: the board is in his legs (%.2f m)" % [tag, cut])
				check(jump < 0.1, "%s: his hips jump %.2f m in a tick" % [tag, jump])
	rider.remove_meta("force")


## Thrown through the air: a car, or speed and a bank. He goes over with it. Nobody stands upright on nothing for more than a
## fifth of a second after a blow, and nobody runs. Only who comes slowly off something high runs, a step and a half, and then
## he reaches for the road.
func _aloft() -> void:
	var cases := []
	for row: Array in [["ahead", Vector3(1.5, 6, 12.8)], ["the side", Vector3(12.8, 6, -1.0)], ["behind", Vector3(-1.0, 6, -14.0)], ["the shoulder", Vector3(-7.0, 6, 7.0)]]: # as ai/traffic.gd throws him
		for high: float in [0.05, 0.9]:
			for switched: bool in [false, true]:
				cases.append(["a car from %s, %.1f m up, switch %s" % [row[0], high, switched], "", "hit", high, row[1], switched])
	for speed: float in [6.0, 9.0, 13.0]:
		for high: float in [1.0, 2.0, 3.6]:
			cases.append(["off a bank at %.0f m/s, %.1f m up" % [speed, high], "", "yaw", high, Vector3(0, 3.0, -speed), false])
	for kind: String in ["roll", "dive", "hip", "seat", "blown", "hurled", "tossed"]:
		cases.append(["%s from 3.6 m" % kind, kind, "yaw", 3.6, Vector3(0, 0, -6.0), false])
	for case: Array in cases:
		var air := _through_the_air(case)
		print("  aloft: %s: a %s, upright for %.2f s, turns %.0f degrees, legs pass %d times, head at most %.2f m a picture" % [case[0], rider._fall, air.upright, air.turned, air.passes, air.jump])
		check(air.upright <= 0.2, "%s: upright in the air for %.2f s" % [case[0], air.upright])
		check(air.turned > (150.0 if case[1] == "" else 45.0), "%s: turns only %.0f degrees in the air" % [case[0], air.turned])
		check(air.passes <= 1, "%s: his legs run in the air (%d times past each other)" % [case[0], air.passes])
		check(air.jump < 0.5, "%s: his head jumps %.2f m between two pictures" % [case[0], air.jump])
	for kind: String in ["", "knees", "dive", "roll"]:
		for high: float in [2.4, 3.6]:
			var air := _through_the_air(["", kind, "balance", high, Vector3(0, 0, -2.5), false])
			print("  aloft: slowly off %.1f m: a %s, upright for %.2f s, feet swing %.2f m, legs pass %d times, hands %.2f m under his chest at the road" % [high, rider._fall, air.upright, air.feet[1] - air.feet[0], air.passes, air.reach])
			check(air.feet[1] - air.feet[0] > 0.35, "slowly off %.1f m, %s: his legs hang still (%.2f m)" % [high, rider._fall, air.feet[1] - air.feet[0]])
			check(air.passes <= 2, "slowly off %.1f m, %s: his legs pass each other %d times" % [high, rider._fall, air.passes])
			check(air.reach > 0.1, "slowly off %.1f m, %s: does not reach for the road (%.2f m)" % [high, rider._fall, air.reach])
	if rider.has_meta("force"):
		rider.remove_meta("force")


## One flight, [name, kind or "", why, height, velocity after the blow, switch], and what he looked like until the road.
func _through_the_air(case: Array) -> Dictionary:
	_fresh()
	if rider.has_meta("force"):
		rider.remove_meta("force")
	if case[1] != "":
		rider.set_meta("force", case[1])
	mock.switch_stance = case[5]
	mock.state = 1
	mock.position = Vector3(0, case[3], 0)
	mock.velocity = Vector3(0, 0, -9.0 if case[2] == "hit" else (case[4] as Vector3).z)
	_steps(40)
	mock.velocity = case[4]
	mock.bail_reason = case[2]
	mock.state = 6
	var out := {"upright": 0.0, "turned": 0.0, "passes": 0, "jump": 0.0, "reach": -9.0, "feet": PackedFloat32Array([9.0, -9.0])}
	var stood := 0.0
	var ahead := 0
	var was := (_at("chest") - _at("hips")).normalized()
	var heads := PackedFloat32Array()
	for i in 178:
		mock.velocity.y -= 21.0 * DT
		mock.position += mock.velocity * DT
		if mock.position.y <= 0.0:
			break
		mock.bail_t = 1.5 - i * DT
		rider.step(DT)
		var trunk := (_at("chest") - _at("hips")).normalized()
		out.turned += rad_to_deg(was.angle_to(trunk))
		was = trunk
		stood = stood + DT if trunk.angle_to(Vector3.UP) < deg_to_rad(40.0) else 0.0
		out.upright = maxf(out.upright, stood)
		var stride := (rider._faller.turn.inverse() * (_at("foot.L") - _at("foot.R"))).z
		if i > 24:
			out.feet = PackedFloat32Array([minf(out.feet[0], stride), maxf(out.feet[1], stride)])
		if i > 12 and absf(stride) > 0.25 and int(signf(stride)) != ahead: # a quarter of a metre is a step, less is a leg that dangles
			out.passes += int(ahead != 0)
			ahead = int(signf(stride))
		heads.append(_at("head").y - mock.position.y)
		if heads.size() > 4:
			out.jump = maxf(out.jump, absf(heads[-1] - heads[-5]))
		out.reach = _at("chest").y - minf(_at("hand.L").y, _at("hand.R").y)
	return out


## On a rail both shoes stand on the deck from the first picture to the last. Off it, while the board goes round flat under him
## in a shove-it, they wait over it and close, not out to the side.
func _shoes() -> void:
	for kind: String in ["50-50", "boardslide", "nosegrind", "5-0", "smith", "feeble"]:
		for switched: bool in [false, true]:
			for tipped: float in [0.0, 0.9, -0.9]:
				_fresh()
				mock.switch_stance = switched
				mock.speed = 8.0
				mock.velocity = Vector3(0, 0, -8)
				_steps(30)
				_hop(5.0)
				_steps(40)
				mock.state = 2
				mock.grind_kind = kind
				mock.velocity.y = 0.0
				if kind == "boardslide":
					mock.rotation.y = PI * 0.5
				mock.set("balance", tipped)
				var off := 0.0
				for i in 260:
					rider.step(DT)
					if i > 12:
						off = maxf(off, maxf(rider.foot_error("L"), rider.foot_error("R")))
				check(off < 0.07, "%s, switch %s, balance %.1f: a shoe is %.2f m off its place on the deck" % [kind, switched, tipped, off])
	for kind: String in ["shove", "fs_shove", "bigspin"]:
		for from_rail: bool in [false, true]:
			_fresh()
			mock.speed = 7.0
			mock.velocity = Vector3(0, 0, -7)
			if from_rail:
				mock.state = 2
				mock.grind_kind = "boardslide"
			_steps(90)
			mock.grind_kind = ""
			_hop(6.4)
			var row: Array = TRICKS[kind]
			var wide := 0.0
			for i in 66:
				var p := clampf((i * DT - 0.05) / float(row[0]), 0.0, 1.0)
				mock.flip_axis = row[1]
				mock.flip_board = row[2]
				mock.flip_kind = kind if p > 0.0 and p < 1.0 else ""
				mock.flip_t = p
				mock.velocity.y -= 17.0 * DT
				mock.position += mock.velocity * DT
				rider.step(DT)
				for side: String in (["L", "R"] if p > 0.15 else []): # coming off a boardslide the board is still across at first
					var to := rider.to_local(_at("foot." + side)) - rider.board.position
					wide = maxf(wide, absf(to.x))
			print("  shoes: %s, off a rail %s: %.2f m beside the middle of the board at the most" % [kind, from_rail, wide])
			check(wide < 0.3, "%s, off a rail %s: a shoe is %.2f m beside the board" % [kind, from_rail, wide])


## Knocked off high up: he winds his arms on the way down and hits the road, not the air at the height of his board.
func _drop() -> void:
	for kind: String in ["roll", "dive", "hip", "seat"]:
		_fresh()
		rider.set_meta("force", kind)
		mock.state = 1
		mock.position = Vector3(0, 1.6, 0)
		mock.velocity = Vector3(0, 0, -6.0)
		_steps(30)
		mock.state = 6
		mock.bail_t = 1.2
		var early := 0.0
		var under := 9.0
		var lowest := 9.0
		var jump := 0.0
		var last := Vector3.INF
		for i in 143:
			mock.velocity.y -= 20.0 * DT
			mock.position += mock.velocity * DT
			if mock.position.y <= 0.0:
				mock.position.y = 0.0
				mock.velocity = Vector3(0, 0, move_toward(mock.velocity.z, 0.0, 7.0 * DT))
			mock.bail_t = 1.2 - i * DT
			rider.step(DT)
			if mock.position.y > 0.25:
				early = maxf(early, rider._faller.hit)
			var chest := _at("chest")
			under = minf(under, minf(minf(_at("hand.L").y, _at("hand.R").y), minf(chest.y, minf(_at("foot.L").y, _at("foot.R").y))))
			lowest = minf(lowest, chest.y)
			if last.is_finite():
				jump = maxf(jump, last.distance_to(chest))
			last = chest
		check(early < 0.01, "%s from 1.6 m: hits something in mid air" % kind)
		check(lowest < 0.5 and under > -0.06, "%s from 1.6 m: chest down to %.2f m, lowest joint %.2f m" % [kind, lowest, under])
		check(jump < 0.2, "%s from 1.6 m: his chest jumps %.2f m in a tick" % [kind, jump])
	rider.remove_meta("force")


## Thrown on a ledge and sliding off the end of it: he lies on whatever is under him, never on air, and no fall begins sitting.
func _off_a_ledge() -> void:
	for kind: String in ["roll", "dive", "hip", "seat"]:
		_fresh()
		mock.step_high = 0.5
		mock.step_z = -2.6
		mock.position = Vector3(0, 0.5, 0)
		mock.velocity = Vector3(0, 0, -6.0)
		mock.speed = 6.0
		rider.set_meta("force", kind)
		_steps(30)
		mock.state = 6
		var hover := 0.0
		var under := 9.0
		var sat := 0.0
		var down := 0.0
		for i in 178:
			mock.bail_t = 1.5 - i * DT
			var ground: float = 0.5 if mock.position.z > -2.6 else 0.0
			mock.velocity.y -= 20.0 * DT
			mock.velocity.z = move_toward(mock.velocity.z, 0.0, 6.0 * DT)
			mock.position += mock.velocity * DT
			if mock.position.y <= ground:
				mock.position.y = ground
				mock.velocity.y = 0.0
			rider.step(DT)
			var low := 9.0
			for bone: String in ["hips", "chest", "head", "shin.L", "shin.R", "foot.L", "foot.R", "hand.L", "hand.R", "forearm.L", "forearm.R"]:
				var at := _at(bone)
				low = minf(low, at.y - (0.5 if at.z > -2.6 else 0.0))
			under = minf(under, minf(_at("hips").y, _at("chest").y))
			hover = hover + DT if low > 0.16 and mock.position.y < ground + 0.02 else 0.0
			down = maxf(down, hover)
			var trunk := rad_to_deg((_at("chest") - _at("hips")).angle_to(Vector3.UP))
			if rider._fall_up <= 0.0 and _at("hips").y - mock.position.y < 0.36 and trunk < 40.0 and i * DT < 0.5:
				sat += DT
		print("  off a ledge: %s: hangs over the road for %.2f s, sits for %.2f s, lowest %.2f m" % [kind, down, sat, under])
		check(down < 0.12, "%s off a ledge: hangs in the air for %.2f s" % [kind, down])
		check(sat < 0.1, "%s: sits down for %.2f s at the start of it" % [kind, sat])
		check(under > 0.03, "%s off a ledge: %.2f m into the road" % [kind, under])
	rider.remove_meta("force")


## A jump and nothing else: once it is level both shoes stand on the board until the wheels are down.
func _plain_air() -> void:
	for switched: bool in [false, true]:
		for up: float in [5.0, 6.6]:
			_fresh()
			mock.switch_stance = switched
			mock.speed = 7.0
			mock.velocity = Vector3(0, 0, -7)
			_steps(60)
			for i in 40:
				mock.crouch = i / 46.0
				_steps(1)
			mock.state = 1
			mock.crouch = 0.0
			mock.velocity.y = up
			mock.ollied.emit(1.0)
			var worst := 0.0
			var steep := 0.0
			var i := 0
			while mock.position.y >= 0.0 and i < 200:
				i += 1
				mock.velocity.y -= (17.0 if mock.velocity.y > 0.0 else 21.0) * DT
				mock.position += mock.velocity * DT
				if mock.position.y < 0.0:
					break
				rider.step(DT)
				if i * DT > 0.3:
					for side: String in ["L", "R"]:
						worst = maxf(worst, _on_deck(side).y - rider.hero.ankle_height())
					steep = maxf(steep, rad_to_deg(rider.board.global_transform.basis.y.angle_to(Vector3.UP)))
			print("  plain air: up %.1f, switch %s: a shoe %.3f m over the deck, board %.0f degrees steep" % [up, switched, worst, steep])
			check(worst < 0.045, "plain air, up %.1f, switch %s: a shoe %.2f m over the deck" % [up, switched, worst])
			check(steep < 32.0, "plain air, up %.1f, switch %s: board still %.0f degrees up" % [up, switched, steep])
		mock.position = Vector3.ZERO


## Down hard, braking and stumbling all at once: he is thrown about, but he stays up on his board. Lying down is for falls.
func _stays_up() -> void:
	for how: Array in [["hard landing", 12.0, 0.0, ""], ["landing into a slide", 11.0, 1.3, ""], ["landing, slide and stumble", 11.0, 1.3, "yaw"], ["the other way", 11.0, -1.3, "yaw"], ["stumble", 6.0, 0.0, "yaw"]]:
		_fresh()
		mock.speed = 11.0
		mock.velocity = Vector3(0, 0, -11)
		_steps(40)
		mock.state = 1
		mock.velocity.y = -how[1]
		mock.position.y = 0.5
		_steps(20)
		mock.position.y = 0.0
		mock.velocity.y = 0.0
		mock.state = 0
		mock.landed.emit(how[1])
		if how[3] != "":
			rider._on_stumbled(how[3])
		var chest := 9.0
		var head := 9.0
		for i in 110:
			mock.slide_angle = move_toward(mock.slide_angle, how[2], DT * 9.0)
			mock.velocity.z = move_toward(mock.velocity.z, 0.0, 9.0 * DT)
			mock.speed = absf(mock.velocity.z)
			rider.step(DT)
			chest = minf(chest, _at("chest").y)
			head = minf(head, _at("head").y)
		print("  stays up: %s: chest down to %.2f m, head to %.2f m" % [how[0], chest, head])
		check(chest > 0.5 and head > 0.62, "%s: he lies down on his board (chest %.2f m, head %.2f m)" % [how[0], chest, head])


## The blow is made with all of him: the front shoe leaves the deck and is stamped down, his weight goes from the back foot
## through the front one, and on the brakes he comes up out of the slide for it.
func _weight() -> void:
	for sliding: bool in [false, true]:
		_fresh()
		mock.speed = 7.0
		mock.velocity = Vector3(0, 0, -7.0)
		if sliding:
			mock.slide_angle = 1.2
			mock.rotation.y = 1.2
			_steps(60)
			var level := rad_to_deg(rider.board.global_transform.basis.y.angle_to(Vector3.UP))
			check(level > 8.0 and level < 24.0, "powerslide: the deck is tipped %.0f degrees" % level)
		var up_off := 0.0
		var back := -9.0
		var front := 9.0
		var lean_was := (_at("head") - _at("foot.L").lerp(_at("foot.R"), 0.5)).normalized().angle_to(Vector3.UP)
		var lean := 9.0
		mock.attacking_t = 0.001
		for i in 60:
			mock.attacking_t = minf(0.001 + i * DT / 0.35, 0.999) if i < 41 else 0.0
			rider.step(DT)
			var deck := rider.board.global_transform
			for side: String in ["L", "R"]:
				up_off = maxf(up_off, (deck.affine_inverse() * _at("foot." + side)).y - Board.DECK_Y - rider.hero.ankle_height())
			var hips := rider.to_local(_at("hips"))
			back = maxf(back, hips.z)
			front = minf(front, hips.z)
			if i > 8 and i < 24:
				lean = minf(lean, (_at("head") - _at("foot.L").lerp(_at("foot.R"), 0.5)).normalized().angle_to(Vector3.UP))
		var tag := "blow%s" % (" on the brakes" if sliding else "")
		check(up_off > 0.03, "%s: both shoes stay bolted to the deck (%.3f m)" % [tag, up_off])
		check(back - front > 0.12, "%s: his hips move only %.2f m" % [tag, back - front])
		if sliding:
			check(lean < lean_was - 0.1, "%s: he still hangs back (%.0f degrees, %.0f before)" % [tag, rad_to_deg(lean), rad_to_deg(lean_was)])


## On to a rail from beside it: the trucks come down on it from above, they do not slide across to it.
func _onto_rail() -> void:
	for aside: float in [0.0, 0.5, -0.5]:
		_fresh()
		mock.state = 1
		mock.velocity = Vector3(0, -2.0, -9.0)
		mock.position = Vector3(aside, 0.9, 0)
		_steps(30)
		mock.state = 2
		mock.grind_kind = "50-50"
		mock._rail_offset = Vector3(aside, 0.35, 0)
		mock._rail_blend_time = 0.07
		var on := -1.0
		var worst := 0.0
		var dip := 9.0
		for i in 60:
			mock._rail_blend = maxf(0.0, 0.07 - i * DT)
			mock.position = Vector3(0, 0.55, -9.0 * i * DT) + mock._rail_offset * smoothstep(0.0, 1.0, mock._rail_blend / 0.07)
			rider.step(DT)
			var off := rider.global_position - Vector3(0, 0.55, mock.position.z)
			if off.y < 0.02:
				worst = maxf(worst, absf(off.x))
			dip = minf(dip, off.y)
			if on < 0.0 and rider.on_rail:
				on = i * DT
		check(on > 0.02 and on < 0.2, "rail %.1f m aside: on it after %.2f s" % [aside, on])
		check(worst < 0.03, "rail %.1f m aside: slides %.2f m across at the height of the rail" % [aside, worst])
		check(dip > -0.02, "rail %.1f m aside: %.2f m below it" % [aside, dip])


## The first frames on the rail: he comes in out of the air the way the skater flies him there, and no joint may go faster than a
## man can throw it, nor may the board turn in one frame.
func _rail_first() -> void:
	for kind: String in ["50-50", "boardslide", "5-0", "nosegrind", "smith"]:
		for reach: bool in [true, false]:
			if kind == "boardslide" and not reach:
				continue
			_fresh()
			mock.speed = 9.0
			mock.velocity = Vector3(0, 0, -9.0)
			_steps(40)
			mock.state = 1
			mock.velocity.y = 5.4
			mock.ollied.emit(1.0)
			var on := -1
			var last := PackedVector3Array()
			var was := PackedVector3Array()
			var turn := Basis.IDENTITY
			var worst := 0.0
			var jerk := 0.0
			var spun := 0.0
			var who := ""
			for i in 150:
				if mock.state == 1:
					mock.velocity.y -= (17.0 if mock.velocity.y > 0.0 else 21.0) * DT
					mock.position += mock.velocity * DT
					if reach and mock.velocity.y < 1.0:
						mock.reach_t = minf(mock.reach_t + DT / 0.22, 1.0)
						mock.reach_kind = kind
						if kind == "boardslide": # the skater turns him on the way there
							mock.rotation.y = PI * 0.5 * smoothstep(0.0, 1.0, mock.reach_t)
					if mock.velocity.y < 0.0 and mock.position.y < 0.72:
						on = i
						mock.state = 2
						mock.grind_kind = kind
						mock._rail_offset = mock.position - Vector3(0, 0.55, mock.position.z)
						mock._rail_blend_time = 0.07
						mock.velocity.y = 0.0
				if on >= 0:
					mock._rail_blend = maxf(0.0, 0.07 - (i - on) * DT)
					mock.position = Vector3(0, 0.55, mock.position.z - 9.0 * DT) + mock._rail_offset * smoothstep(0.0, 1.0, mock._rail_blend / 0.07)
				rider.step(DT)
				var now := PackedVector3Array()
				for bone: String in JOINTS:
					now.append(rider.to_local(_at(bone)) - rider.to_local(_at("hips")))
				if on >= 0 and i - on < 24 and not was.is_empty():
					for j in now.size():
						if now[j].distance_to(last[j]) > worst:
							worst = now[j].distance_to(last[j])
							who = "%s, %.3f s" % [JOINTS[j], (i - on) * DT]
						jerk = maxf(jerk, (now[j] - last[j] * 2.0 + was[j]).length())
					spun = maxf(spun, rad_to_deg((turn.inverse() * rider.board.transform.basis).get_rotation_quaternion().get_angle()))
				turn = rider.board.transform.basis.orthonormalized()
				was = last
				last = now
				if on >= 0 and i - on > 24:
					break
			print("  rail first: %s, reach %s: fastest joint %.3f m a tick (%s), jolt %.3f, board %.1f degrees" % [kind, reach, worst, who, jerk, spun])
			check(worst < (0.075 if reach else 0.09), "%s, reach %s: %s goes %.3f m in one tick" % [kind, reach, who, worst])
			check(jerk < (0.035 if reach else 0.05), "%s, reach %s: a joint is thrown from rest to %.3f m a tick" % [kind, reach, jerk])
			check(spun < 8.0, "%s, reach %s: the board turns %.0f degrees in one tick" % [kind, reach, spun])


## How a grind or a manual looks at a given balance, speed and curve, over three seconds: hands' difference in height, the lean
## of the shoulders, hips over the deck, the softer and the harder knee.
func _ride(kind: String, tipped: float, speed: float, radius: float) -> Dictionary:
	_fresh()
	mock.state = 3 if kind.contains("manual") else 2
	mock.set("manual_kind" if kind.contains("manual") else "grind_kind", kind)
	mock.speed = speed
	mock.velocity = Vector3(0, 0, -speed)
	mock.set("balance", tipped)
	if radius != 0.0:
		var points := PackedVector3Array()
		for n in 60:
			points.append(Vector3(radius * (1.0 - cos(n * 0.05)), 0, -absf(radius) * sin(n * 0.05)))
		mock.rail = Rail.new(points)
		mock._rail_speed = 0.0
		mock._rail_d = 2.0
		mock.grind_dir = 1.0
	rider._save_rng.seed = 7
	rider._rng.seed = 7 # the same holds in the same order, or their luck is what gets measured
	_steps(60)
	var out := {"hands": 0.0, "lean": 0.0, "hips": 0.0, "knee": 0.0}
	for i in 360:
		rider.step(DT)
		out.hands += (rider.to_local(_at("hand.L")).y - rider.to_local(_at("hand.R")).y) / 360.0
		out.lean += (rider.to_local(_at("chest")).x - rider.to_local(_at("hips")).x) / 360.0
		out.hips += (rider.to_local(_at("hips")).y) / 360.0
		out.knee += minf(_knee("L"), _knee("R")) / 360.0
	return out


## Arms and knees answer the balance, the speed and the curve, and not just the clock.
func _rail_work() -> void:
	for kind: String in ["50-50", "boardslide", "manual", "nose manual"]:
		var calm := _ride(kind, 0.0, 6.0, 0.0)
		var left := _ride(kind, -0.7, 6.0, 0.0)
		var right := _ride(kind, 0.7, 6.0, 0.0)
		var fast := _ride(kind, 0.0, 13.0, 0.0)
		print("  rail work: %s: hands %.2f / %.2f / %.2f m, chest %.2f / %.2f / %.2f m, knees %.0f / %.0f / %.0f, fast %.0f" % [kind, left.hands, calm.hands, right.hands, left.lean, calm.lean, right.lean, left.knee, calm.knee, right.knee, fast.knee])
		check(absf(left.hands - right.hands) > 0.25, "%s: hands do not answer the balance (%.2f m)" % [kind, absf(left.hands - right.hands)])
		check(maxf(left.knee, right.knee) < calm.knee - 4.0, "%s: knees do not give when he tips (%.0f, %.0f, calm %.0f)" % [kind, left.knee, right.knee, calm.knee])
		check(fast.knee < calm.knee - 4.0, "%s: no lower at speed (%.0f, calm %.0f)" % [kind, fast.knee, calm.knee])
		if kind != "50-50":
			continue
		var bend := _ride(kind, 0.0, 9.0, 9.0)
		var other := _ride(kind, 0.0, 9.0, -9.0)
		print("  rail work: curve right / left: hands %.2f / %.2f m, chest %.2f / %.2f, knees %.0f / %.0f" % [bend.hands, other.hands, bend.lean, other.lean, bend.knee, other.knee])
		check(bend.lean - other.lean > 0.1, "curves: he does not lean into them (chest %.2f m)" % (bend.lean - other.lean))
		check(maxf(bend.knee, other.knee) < calm.knee - 4.0, "curves: knees do not give (%.0f, %.0f, calm %.0f)" % [bend.knee, other.knee, calm.knee])


## The balancing can be seen in thirty pictures a second: hips over the rail and back, the arms answer each other, the deck
## tips, and all of it gets quicker and wider as the balance runs out.
func _rail_rock() -> void:
	for kind: String in ["50-50", "nosegrind", "5-0", "smith", "feeble", "boardslide"]:
		var seen: Array[Dictionary] = []
		for tipped: float in [0.0, 0.75]:
			_fresh()
			mock.state = 2
			mock.grind_kind = kind
			if kind == "boardslide":
				mock.rotation.y = PI * 0.5
			mock.speed = 8.0
			mock.velocity = Vector3(0, 0, -8)
			mock.set("balance", tipped)
			rider._rng.seed = 7
			rider._save_rng.seed = 7
			_steps(60)
			var hips := Vector2(9, -9)
			var roll := Vector2(9, -9)
			var arms := PackedVector2Array()
			var turns := 0
			var way := 0.0
			var from := 0.0
			var still := 0.0
			var stood := 0.0
			for i in 90: # three seconds in pictures
				_steps(4)
				var x := _at("hips").x
				hips = Vector2(minf(hips.x, x), maxf(hips.y, x))
				var tip := rad_to_deg(asin(clampf(rider.board.global_basis.orthonormalized().y.x, -1.0, 1.0)))
				roll = Vector2(minf(roll.x, tip), maxf(roll.y, tip))
				arms.append(Vector2(_at("hand.L").y - _at("upper_arm.L").y, _at("hand.R").y - _at("upper_arm.R").y))
				if way == 0.0 or (x - from) * way > 0.0: # still going the same way: remember how far
					if way == 0.0:
						way = 1.0
					from = x
				elif absf(x - from) > 0.05: # turned round for good
					way = -way
					from = x
					turns += 1
			var mean := Vector2.ZERO
			for a in arms:
				mean += a / arms.size()
			var with := 0.0
			var size := Vector2.ZERO
			for a in arms:
				with += (a.x - mean.x) * (a.y - mean.y)
				size += (a - mean) * (a - mean)
			seen.append({"hips": hips.y - hips.x, "roll": roll.y - roll.x, "arms": with / sqrt(size.x * size.y), "turns": turns, "reach": sqrt(minf(size.x, size.y) / arms.size())})
		print("  rail rock: %s: hips %.2f / %.2f m from side to side, turns in 3 s %d / %d, deck tips %.0f / %.0f degrees, arms together %.2f / %.2f, each moves %.2f / %.2f m" % [kind, seen[0].hips, seen[1].hips, seen[0].turns, seen[1].turns, seen[0].roll, seen[1].roll, seen[0].arms, seen[1].arms, seen[0].reach, seen[1].reach])
		check(seen[0].hips > 0.16, "%s: hips go only %.2f m from side to side" % [kind, seen[0].hips])
		check(seen[0].hips < 0.42 and seen[1].hips < 0.6, "%s: hips are thrown %.2f / %.2f m about" % [kind, seen[0].hips, seen[1].hips])
		check(seen[0].turns >= 5, "%s: hips turn back only %d times in 3 s" % [kind, seen[0].turns])
		check(seen[1].turns > seen[0].turns, "%s: no quicker as the balance runs out" % kind)
		check(seen[0].roll > 6.0, "%s: the deck tips only %.1f degrees" % [kind, seen[0].roll])
		check(seen[0].arms < 0.0, "%s: both arms go up and down together (%.2f)" % [kind, seen[0].arms])


## From straight behind him, where the chase camera is: the board of a melon or an indy is beside him, not behind him.
func _from_behind() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	for grab: String in ["melon", "indy"]:
		for switched: bool in [false, true]:
			var seen := 0
			for turned: float in [-20.0, 0.0, 20.0]:
				_fresh()
				mock.switch_stance = switched
				mock.rotation.y = deg_to_rad(turned)
				mock.position.y = 1.0
				cam.position = Vector3(0, 2.4, 3.3)
				cam.look_at(Vector3(0, 1.8, 0))
				_steps(30)
				mock.state = 1
				mock.grab_kind = grab
				_steps(60)
				var clear := _uncovered(cam)
				if OS.has_environment("WHY"):
					print("  %s, switch %s, turned %.0f: deck clear %.2f, hand %.0f" % [grab, switched, turned, clear.x, clear.y])
				var trunk := rad_to_deg((_at("chest") - _at("hips")).angle_to(Vector3.UP))
				check(trunk < 75.0, "%s, switch %s, turned %.0f: trunk %.0f degrees over" % [grab, switched, turned, trunk])
				check(_at("chest").y - maxf(_at("foot.L").y, _at("foot.R").y) > 0.12, "%s, switch %s, turned %.0f: a shoe up at his chest" % [grab, switched, turned])
				check(rider.board.global_position.y - mock.position.y > -0.25, "%s, switch %s, turned %.0f: board hangs %.2f m below him" % [grab, switched, turned, mock.position.y - rider.board.global_position.y])
				check(clear.x > 0.6, "%s, switch %s, turned %.0f: only %.0f%% of the deck shows" % [grab, switched, turned, clear.x * 100.0])
				seen += int(clear.y > 0.0)
			check(seen >= 2, "%s, switch %s: the hand on the board shows in %d of 3 views" % [grab, switched, seen])
	cam.free()


## On, off, and round on the spot: only with the clips. Input always wins.
func _acts() -> void:
	if not captured:
		_fresh()
		rider._on_teleported()
		_steps(20)
		check(rider.foot_error("L") < 0.05 and rider.foot_error("R") < 0.05, "no clips: a respawn leaves him on the board")
		return
	_fresh()
	mock.speed = 0.0
	mock.velocity = Vector3.ZERO
	_steps(60)
	rider._on_teleported()
	_steps(12)
	var behind := _at("hips").z
	check(behind > 0.7 and _at("hips").y > 0.6 and _at("hips").y < 1.2, "respawn: he runs up from behind (%.2v)" % _at("hips"))
	check(rider.board.global_position.y > 0.2, "respawn: board still in his hand (%.2f)" % rider.board.global_position.y)
	_steps(110)
	check(rider._act == "" and absf(_at("hips").z) < 0.3 and rider.board.global_position.y < 0.06, "respawn: on the board after a second")
	rider._on_teleported()
	_steps(20)
	mock.crouch = 0.3
	_steps(24)
	check(rider._act == "" and rider.foot_error("L") < 0.05, "a pop asked for during it is had at once")
	mock.crouch = 0.0
	_steps(60)
	mock.speed = 1.6
	mock.velocity = Vector3(0, 0, -1.6)
	rider._on_mission_finished("m1", "", true, 1)
	for i in 330:
		mock.speed = maxf(mock.speed - 0.45 * DT, 0.0)
		mock.velocity = Vector3(0, 0, -mock.speed)
		rider.step(DT)
	check(rider._act == "held" and rider.board.global_position.y > 0.3, "job done: off the board, board in hand (%s, %.2f)" % [rider._act, rider.board.global_position.y])
	check(minf(_at("foot.L").y, _at("foot.R").y) < 0.17 and minf(_at("foot.L").y, _at("foot.R").y) > 0.05, "job done: stands on the ground (%.2f)" % minf(_at("foot.L").y, _at("foot.R").y))
	mock.push_phase = 0.1
	_steps(4)
	check(rider._act == "mount", "a push gets him back on")
	_fresh()
	mock.speed = 0.8
	mock.velocity = Vector3(0, 0, -0.8)
	var off := 0.0
	for i in 150:
		mock.rotation.y += 2.6 * DT
		rider.step(DT)
		off = maxf(off, _at("foot.R").distance_to(rider.board.global_position))
	check(rider._tic_w > 0.9 and off > 0.3, "turning on the spot: the back foot leaves the board to shove (%.2f)" % off)


## On a wall he is bent at knee, hip and elbow all the way along, either stance, wall on either side.
func _wall() -> void:
	for switched: bool in [false, true]:
		for side: float in [-1.0, 1.0]:
			_fresh()
			mock.switch_stance = switched
			mock.up_normal = Vector3(-side, 0.0, 0.0)
			mock.basis = Basis.looking_at(Vector3.FORWARD, mock.up_normal)
			mock.position.y = 1.5
			mock.speed = 8.0
			mock.velocity = Vector3(0, 0, -8)
			mock.state = 1
			_steps(20)
			mock.state = 4
			var tag := "wall on side %d, switch %s" % [side, switched]
			var knee := 0.0
			var fold := 0.0
			var elbow := 0.0
			var off := 0.0
			var heights := Vector2(9, -9)
			var head := 9.0
			var lean := 0.0
			for i in 130:
				rider.step(DT)
				if i < 36:
					continue
				for leg: String in ["L", "R"]:
					knee = maxf(knee, rad_to_deg((_at("thigh." + leg) - _at("shin." + leg)).angle_to(_at("foot." + leg) - _at("shin." + leg))))
					elbow = maxf(elbow, rad_to_deg((_at("upper_arm." + leg) - _at("forearm." + leg)).angle_to(_at("hand." + leg) - _at("forearm." + leg))))
					off = maxf(off, rider.foot_error(leg))
				fold = maxf(fold, rad_to_deg((_at("chest") - _at("hips")).angle_to((_at("shin.L") + _at("shin.R")) * 0.5 - _at("hips"))))
				var out := (_at("hips") - rider.global_position).dot(rider._up)
				lean = maxf(lean, rad_to_deg((_at("head") - _at("hips")).angle_to(Vector3.UP)))
				head = minf(head, (_at("head") - rider.global_position).dot(rider._up))
				heights = Vector2(minf(heights.x, out), maxf(heights.y, out))
			if OS.has_environment("WHY"):
				for bone: String in ["hips", "chest", "head", "thigh.L", "thigh.R", "shin.L", "shin.R", "foot.L", "foot.R", "hand.L", "hand.R"]:
					print("    %s %.2v" % [bone, rider.to_local(_at(bone))])
				print("    sky %.2v tf %.2v depth hips_tgt %.2v" % [Vector3.UP * rider.global_basis, rider.hero.transform.origin, rider.hero._hips_tgt])
			print("  %s: knee at most %.0f, hip fold %.0f, elbow %.0f, hips %.2f to %.2f m off the wall, head %.2f, trunk %.0f off upright" % [tag, knee, fold, elbow, heights.x, heights.y, head, lean])
			check(lean < 62.0, "%s: trunk lies %.0f degrees over" % [tag, lean])
			check(head > 0.4, "%s: head %.2f m from the wall" % [tag, head])
			check(knee < 140.0, "%s: a leg nearly straight (%.0f)" % [tag, knee])
			check(fold < 135.0, "%s: straight at the hips (%.0f)" % [tag, fold])
			check(elbow < 165.0, "%s: an arm straight as a pole (%.0f)" % [tag, elbow])
			check(off < 0.05, "%s: a foot %.2f m off the bolts" % [tag, off])


## Hands say what he is doing: round the board, a fist, at rest, spread.
func _hands() -> void:
	_fresh()
	_steps(60)
	check(rider._fingers.x > 0.15 and rider._fingers.x < 0.55, "riding: fingers at rest (%.2f)" % rider._fingers.x)
	mock.attacking_t = 0.001
	_steps(20)
	check(rider._fingers.x > 0.8, "bash: a fist (%.2f)" % rider._fingers.x)
	_fresh()
	rider._on_stumbled("yaw")
	_steps(40)
	check(rider._fingers.x < 0.15, "windmill: fingers spread (%.2f)" % rider._fingers.x)
	_fresh()
	mock.state = 1
	mock.grab_kind = "melon"
	_steps(60)
	check(rider._fingers.x > 0.8 and rider._fingers.y < 0.3, "melon: front hand closed, back hand open %s" % rider._fingers)


## In a spin the head is ahead of the chest, the chest ahead of the hips and the board comes last.
func _spin_lead() -> void:
	for way: float in [-1.0, 1.0]:
		_fresh()
		mock.state = 1
		mock.velocity = Vector3(0, 2, -7)
		rider._style = 0
		_steps(30)
		var square := 0.0 # how he holds his shoulders anyway, over a while: he is never still
		for i in 60:
			rider.step(DT)
			square += rad_to_deg(wrapf((rider.hero._delta[2].get_euler().y) - rider.hero._delta[0].get_euler().y, -PI, PI)) / 60.0
		for i in 60:
			mock.spin_deg += 400.0 * way * DT
			mock.rotation.y = -deg_to_rad(mock.spin_deg)
			rider.step(DT)
		var heading := func(b: Basis) -> float: return atan2(-(b * Vector3.FORWARD).x, -(b * Vector3.FORWARD).z)
		var base: float = heading.call(rider.hero.global_basis)
		var body := rider.hero.global_basis
		var ahead := func(b: Basis) -> float: return -way * rad_to_deg(wrapf(float(heading.call(b)) - base, -PI, PI))
		var chest: float = ahead.call(body * Basis(rider.hero._delta[2]))
		var hips: float = ahead.call(body * Basis(rider.hero._delta[0]))
		var deck: float = -way * rad_to_deg(wrapf(float(heading.call(rider.board.global_basis)) - float(heading.call(rider.global_basis)), -PI, PI))
		print("  spin %d: chest %.0f hips %.0f before %.0f, board %.0f" % [way, chest, hips, square, deck])
		check(chest - hips + way * square > 15.0, "spin %d: chest leads hips (%.0f, %.0f, before %.0f)" % [way, chest, hips, square])
		check(deck < -12.0, "spin %d: board trails (%.0f)" % [way, deck])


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
				check(rider._fingers[1 if switched else 0] > 0.8, "skitch %s: fingers closed" % tag)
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
		check(rider._fingers[1] < 0.5, "lets go of the " + type)
		car.free()


## A flip that becomes a double mid-air must not jump: the deck keeps turning smoothly.
func _double() -> void:
	_fresh()
	_flip_to("kickflip", Vector3(0, 0, 1), 0.5)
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


## Flips and spins, captured and hand-made, both ways round: a hand over the head for three pictures at the most, elbows not
## held above the shoulders, and the three joints of an arm at their highest one after the other. Grabs, plants and the
## diamond drop ask for a high hand and are left out.
func _low_arms() -> void:
	for kind: String in ["ollie", "spin", "back spin", "kickflip", "heelflip", "shove", "fs_shove", "treflip", "hardflip", "bigspin", "bigflip", "halfcab_flip", "fakie_flip", "fakie_tre"]:
		for switched: bool in [false, true]:
			_fresh()
			mock.switch_stance = switched
			mock.speed = 7.0
			mock.velocity = Vector3(0, 0, -7)
			_steps(60)
			for i in 40:
				mock.crouch = i / 46.0
				_steps(1)
			mock.state = 1
			mock.crouch = 0.0
			mock.velocity.y = 6.6
			mock.ollied.emit(1.0)
			var row: Array = TRICKS.get(kind, [0.0, Vector3.ZERO, 0.0])
			mock.flip_axis = row[1] if not switched else Vector3(row[1].x, -row[1].y, -row[1].z)
			mock.flip_board = row[2]
			var over := {"L": 0.0, "R": 0.0}
			var longest := 0.0
			var top := {"L": [-9.0, -9.0, 0.0, 0.0], "R": [-9.0, -9.0, 0.0, 0.0]} # elbow over shoulder, hand over elbow, when
			var i := 0
			while mock.velocity.y > -6.0:
				i += 1
				var p := clampf((i * DT - 0.03) / 0.5, 0.0, 1.0)
				if not kind.contains("spin") or kind == "bigspin":
					mock.flip_kind = kind if kind != "ollie" and p > 0.0 and p < 1.0 else ""
					mock.flip_t = p
				else:
					mock.spin_deg += (320.0 if kind == "spin" else -320.0) * DT
					mock.rotation.y = -deg_to_rad(mock.spin_deg)
				mock.velocity.y -= (17.0 if mock.velocity.y > 0.0 else 21.0) * DT
				mock.position += mock.velocity * DT
				rider.step(DT)
				for side: String in ["L", "R"]:
					var hand := _at("hand." + side).y
					over[side] = over[side] + DT if hand > _at("head").y else 0.0
					longest = maxf(longest, over[side])
					var high := [_at("forearm." + side).y - _at("upper_arm." + side).y, hand - _at("forearm." + side).y]
					for n in 2:
						if high[n] > top[side][n]:
							top[side][n] = high[n]
							top[side][n + 2] = i * DT
			var tag := "%s, switch %s" % [kind, switched]
			print("  arms: %s: hand over the head %.2f s; elbow over shoulder L %.2f R %.2f m; elbow peaks %.2f %.2f s, hand %.2f %.2f s" % [tag, longest, top.L[0], top.R[0], top.L[2], top.R[2], top.L[3], top.R[3]])
			check(longest < 0.101, "%s: a hand stays over his head for %.2f s" % [tag, longest])
			check(maxf(top.L[0], top.R[0]) < 0.08, "%s: an elbow goes %.2f m over the shoulder" % [tag, maxf(top.L[0], top.R[0])])
			if row[0] > 0.0 or kind == "kickflip":
				check(absf(top.L[2] - top.R[2]) > 0.02 or absf(top.L[3] - top.R[3]) > 0.02, "%s: both arms go up as one" % tag)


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


## Where a fall leaves him: kneeling, on all fours, sitting, on his front, his side or his back, six that cannot be taken
## for one another (how upright the trunk is, which way the chest looks, how high the hips are).
func _rests() -> void:
	var seen := {}
	for kind: String in ["roll", "knees", "seat", "dive", "hip", "blown"]:
		_fresh()
		mock.speed = 7.0
		mock.velocity = Vector3(0, 0, -7)
		rider.set_meta("force", kind)
		_steps(40)
		mock.state = 6
		for i in int(1.5 / DT):
			mock.velocity = mock.velocity.move_toward(Vector3.ZERO, 7.0 * DT)
			mock.position += mock.velocity * DT
			mock.bail_t = 1.5 - i * DT
			rider.step(DT)
			if rider._fall_up > 0.0:
				break
			var chest: Vector3 = rider.hero.global_basis * (rider.hero._delta[2] * rider.hero._canon[2].inverse() * Vector3.FORWARD)
			seen[kind] = Vector3((_at("chest") - _at("hips")).normalized().y, chest.normalized().y, (_at("hips").y - mock.position.y) * 2.0)
		rider.remove_meta("force")
		mock.state = 0
	var kinds := seen.keys()
	for a in kinds.size():
		for b in a:
			var apart: float = (seen[kinds[a]] as Vector3).distance_to(seen[kinds[b]])
			check(apart > 0.25, "%s and %s leave him lying the same way (%.2f apart, %s and %s)" % [kinds[a], kinds[b], apart, seen[kinds[a]], seen[kinds[b]]])


## The knees come up over the top of a captured ollie and no two jumps running have the same arms.
func _knees_up() -> void:
	if not captured:
		return
	_fresh()
	mock.speed = 7.0
	mock.velocity = Vector3(0, 0, -7)
	_steps(60)
	var last := -1
	for n in 8:
		var high := 0.0
		mock.state = 1
		mock.velocity.y = 6.6
		mock.ollied.emit(1.0)
		while mock.velocity.y > -6.6:
			mock.velocity.y -= 18.0 * DT
			mock.position += mock.velocity * DT
			rider.step(DT)
			if absf(mock.velocity.y) < 1.5:
				high = maxf(high, rider.board.global_position.y - mock.position.y)
		check(high > 0.11, "jump %d: the board stays %.2f m under him at the top, knees never come up" % [n, high])
		check(rider._line != last, "jump %d: the same arms as the one before" % n)
		last = rider._line
		mock.state = 0
		mock.landed.emit(6.6)
		mock.velocity.y = 0.0
		mock.position.y = 0.0
		_steps(100)


## Off something high the knees take it first and the back goes down over them afterwards.
func _land_order() -> void:
	_fresh()
	mock.speed = 7.0
	mock.velocity = Vector3(0, 0, -7)
	_steps(60)
	mock.state = 1
	mock.velocity.y = 9.0
	mock.ollied.emit(1.0)
	while mock.velocity.y > -12.0:
		mock.velocity.y -= 20.0 * DT
		mock.position += mock.velocity * DT
		rider.step(DT)
	mock.state = 0
	mock.landed.emit(12.0)
	mock.velocity.y = 0.0
	mock.position.y = 0.0
	var low := 9.0
	var low_at := 0.0
	var bowed := 0.0
	var bowed_at := 0.0
	for i in int(0.6 / DT):
		mock.position += mock.velocity * DT
		rider.step(DT)
		var hips := _at("hips").y
		var lean := (_at("chest") - _at("hips")).angle_to(Vector3.UP)
		if hips < low:
			low = hips
			low_at = i * DT
		if lean > bowed:
			bowed = lean
			bowed_at = i * DT
	print("  landing order: hips lowest at %.2f s, back furthest over at %.2f s" % [low_at, bowed_at])
	check(bowed_at > low_at + 0.03, "a hard landing: back and knees give at once (%.2f s and %.2f s)" % [low_at, bowed_at])


## A flip has to be read from five metres behind him: the board turns in clear air under knees pulled up, the arms are
## wide, and the four flips are told apart by the body alone. Twenty flips: four kinds, both stances, a low and a high pop.
func _flip_read() -> void:
	var total := {"gap": 0.0, "knee": 0.0, "span": 0.0}
	var worst := {"gap": 9.0, "knee": 0.0, "span": 9.0}
	var shapes := {}
	var count_of := 0
	for kind: String in ["kickflip", "heelflip", "treflip", "shove", "fs_shove"]:
		for case: Array in [[false, 6.6], [true, 6.6], [false, 8.0], [true, 8.0]]:
			var switched: bool = case[0]
			_fresh()
			mock.switch_stance = switched
			mock.speed = 7.0
			mock.velocity = Vector3(0, 0, -7)
			_steps(60)
			for i in 40:
				mock.crouch = i / 46.0
				_steps(1)
			mock.state = 1
			mock.crouch = 0.0
			mock.velocity.y = case[1]
			mock.ollied.emit(1.0)
			var row: Array = TRICKS[kind]
			mock.flip_axis = row[1] if not switched else Vector3(row[1].x, -row[1].y, -row[1].z)
			mock.flip_board = row[2]
			var gap := 9.0
			var knee := 0.0
			var span := 0.0
			var shape := PackedVector3Array()
			var i := 0
			while mock.velocity.y > -6.0:
				i += 1
				var p := clampf((i * DT - 0.03) / 0.5, 0.0, 1.0)
				mock.flip_kind = kind if p > 0.0 and p < 1.0 else ""
				mock.flip_t = p
				mock.velocity.y -= (17.0 if mock.velocity.y > 0.0 else 21.0) * DT
				mock.position += mock.velocity * DT
				rider.step(DT)
				span = maxf(span, _at("hand.L").distance_to(_at("hand.R")))
				if p >= 0.38 and p <= 0.52:
					var deck := rider.board.global_transform
					var top := (deck * Vector3(0, Board.DECK_Y, 0)).y + Board.HALF_WIDTH * absf(deck.basis.x.y) + Board.HALF_LENGTH * absf(deck.basis.z.y)
					gap = minf(gap, minf(_at("foot.L").y, _at("foot.R").y) - rider.hero.ankle_height() - top)
					knee = maxf(knee, maxf(_knee("L"), _knee("R")))
				if (p >= 0.2 and shape.is_empty()) or (p >= 0.45 and shape.size() == 4):
					# the body as the camera behind him has it: feet from the hips, hands from the chest; a switch rider mirrored
					var mirror := Vector3(-1.0 if switched else 1.0, 1.0, 1.0)
					var lead := "R" if switched else "L"
					var trail := "L" if switched else "R"
					for pair: Array in [["foot." + lead, "hips"], ["foot." + trail, "hips"], ["hand." + lead, "chest"], ["hand." + trail, "chest"]]:
						shape.append((_at(pair[0]) - _at(pair[1])) * mirror)
			if OS.get_environment("EACH") != "":
				print("  each %s %s %.1f: gap %.2f knee %.0f span %.2f" % [kind, switched, case[1], gap, knee, span])
			count_of += 1
			total.gap += gap
			total.knee += knee
			total.span += span
			worst.gap = minf(worst.gap, gap)
			worst.knee = maxf(worst.knee, knee)
			worst.span = minf(worst.span, span)
			if not switched and case[1] < 7.0 and kind != "fs_shove":
				shapes[kind] = shape
	print("  flips read (%d): gap mean %.2f least %.2f m, knee mean %.0f widest %.0f, arm span mean %.2f least %.2f m" % [count_of, total.gap / count_of, worst.gap, total.knee / count_of, worst.knee, total.span / count_of, worst.span])
	check(worst.gap > 0.245, "flip: only %.2f m of air between his shoes and the turning deck" % worst.gap)
	check(worst.knee < 106.0 and total.knee / count_of < 90.0, "flip: knees only pulled to %.0f degrees, %.0f on the whole" % [worst.knee, total.knee / count_of])
	check(worst.span > 1.1, "flip: arms only %.2f m apart" % worst.span)
	var kinds := shapes.keys()
	for a in kinds.size():
		for b in a:
			var apart := 0.0
			for n in mini(shapes[kinds[a]].size(), shapes[kinds[b]].size()):
				apart += (shapes[kinds[a]][n] as Vector3).distance_to(shapes[kinds[b]][n]) / 8.0
			print("  %s from %s by the body: %.2f m a limb" % [kinds[a], kinds[b], apart])
			check(apart > 0.16, "%s and %s look the same from the body (%.2f m a limb)" % [kinds[a], kinds[b], apart])


## Back on the board after a fall he rides bent and loose within 0.4 s, not bolt upright.
func _ride_off() -> void:
	for speed: float in [0.0, 6.0]:
		_fresh()
		mock.speed = 7.0
		mock.velocity = Vector3(0, 0, -7)
		_steps(40)
		mock.state = 6
		for i in int(1.2 / DT):
			mock.velocity = mock.velocity.move_toward(Vector3.ZERO, 7.0 * DT)
			mock.position += mock.velocity * DT
			mock.bail_t = 1.2 - i * DT
			rider.step(DT)
		mock.state = 0
		mock.bail_t = 0.0
		mock.speed = speed
		mock.velocity = Vector3(0, 0, -speed)
		var straight := 0.0
		for i in int(1.6 / DT):
			mock.position += mock.velocity * DT
			rider.step(DT)
			if i * DT > 0.4:
				straight = maxf(straight, minf(_knee("L"), _knee("R")))
		print("  rides off at %.0f m/s after a fall: straighter leg bent to %.0f degrees at most" % [speed, straight])
		check(straight < 138.0, "off a fall at %.0f m/s he rides upright (%.0f)" % [speed, straight])


## A grab held on goes further than a grab just taken: the free arm ends high.
func _grab_held() -> void:
	for grab: String in ["melon", "indy", "method", "nosegrab", "tailgrab"]:
		_fresh()
		mock.position.y = 0.9
		mock.state = 1
		mock.velocity = Vector3(0, 0.5, -8)
		mock.grab_kind = grab
		var free := "R" if grab in ["melon", "method", "nosegrab"] else "L"
		var first := 0.0
		for i in 110:
			rider.step(DT)
			if i == 24:
				first = _at("hand." + free).y - _at("upper_arm." + free).y
		var later := _at("hand." + free).y - _at("upper_arm." + free).y
		print("  grab %s: free hand %.2f m over its shoulder at 0.2 s, %.2f held" % [grab, first, later])
		check(later > -0.02 or grab == "method" and later > -0.15, "%s held: free arm low (%.2f m under the shoulder)" % [grab, -later])


## He does not hold one crouch: through a flip the legs snap out, fold and open again for the road, and on a rail the
## knees never stop.
## Where every joint is from the spot he is drawn at.
func _shape_now() -> PackedVector3Array:
	var out := PackedVector3Array()
	for bone: String in JOINTS:
		out.append(_at(bone) - rider.global_position)
	return out


func _furthest(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var out := 0.0
	for i in a.size():
		out = maxf(out, a[i].distance_to(b[i]))
	return out


## Rolling backwards turns the skater about in one tick, in the middle of a push and a carve: the man does not.
func _turn_about() -> void:
	_fresh()
	mock.rotation.y = 0.01
	mock.lean = 0.7
	mock.speed = 9.0
	mock.velocity = Vector3(0, 0, -9)
	_steps(40)
	for i in 40:
		mock.push_phase = 0.2 + 0.3 * i / 40.0
		rider.step(DT)
	var was := _shape_now()
	mock.rotation.y += PI
	mock.switch_stance = true
	mock.lean = -0.7
	var most := 0.0
	for i in 60:
		mock.push_phase = 0.5 + 0.4 * i / 60.0
		rider.step(DT)
		var now := _shape_now()
		if _furthest(was, now) > 0.09 and OS.has_environment("WHY"):
			for n in JOINTS.size():
				if was[n].distance_to(now[n]) > 0.09:
					print("  tick %d %s %.2v -> %.2v side %.2f swap_t %.2f push_w %.2f" % [i, JOINTS[n], was[n], now[n], rider._side, rider._swap_t, rider._push_w])
		most = maxf(most, _furthest(was, now))
		was = now
	check(most < 0.09, "turned about: a joint moves %.2f m in one tick" % most)
	mock.rotation.y = 0.0


## Up a kerb the skater is on top of it at once and the drawing follows: the legs do not shoot out in between.
func _kerb() -> void:
	_fresh()
	mock.crouch = 0.8
	_steps(120)
	var high := _at("hips").y - rider.global_position.y
	mock.position.y += 0.45
	mock.step_lag = 0.45
	rider.step(DT)
	var rose := _at("hips").y - rider.global_position.y - high
	check(rose < 0.1, "up a kerb: the hips jump %.2f m in one tick" % rose)
	mock.position.y = 0.0


## Left standing, a foot comes off the board and onto the road beside it, and goes back.
func _stands_about() -> void:
	_fresh()
	mock.speed = 0.0
	mock.velocity = Vector3.ZERO
	_steps(60)
	var beside := func() -> float:
		var out := 0.0
		for bone: String in ["foot.L", "foot.R"]:
			out = maxf(out, absf((rider.board.global_transform.affine_inverse() * _at(bone)).x))
		return out
	var most := 0.0
	for i in int(9.0 / DT):
		rider.step(DT)
		most = maxf(most, beside.call())
	check(most > 0.22, "standing: no foot ever comes off the board (%.2f m off its middle)" % most)
	mock.speed = 6.0
	mock.velocity = Vector3(0, 0, -6)
	_steps(120)
	check(beside.call() < 0.16, "rolling again: both shoes back on the board (%.2f)" % beside.call())


## A hop is a flick of the knees, a big drop puts him right down.
func _by_the_drop() -> void:
	var down_to: Array[float] = []
	for impact: float in [4.0, 13.0]:
		_fresh()
		mock.speed = 7.0
		mock.velocity = Vector3(0, 0, -7)
		_steps(60)
		mock.state = 1
		mock.velocity.y = -impact
		_steps(60)
		mock.state = 0
		mock.velocity.y = 0.0
		mock.landed.emit(impact)
		var low := 9.0
		for i in 60:
			rider.step(DT)
			low = minf(low, _at("hips").y)
		down_to.append(low)
	check(down_to[1] < down_to[0] - 0.04, "landing: hips down to %.2f m off a hop, %.2f off a drop" % [down_to[0], down_to[1]])


## Through the foot of a ramp the ground turns under him and his legs take it.
func _curve() -> void:
	_fresh()
	mock.speed = 9.0
	mock.velocity = Vector3(0, 0, -9)
	_steps(90)
	var high := _at("hips").y - _at("foot.L").y
	var least := 9.0
	for i in 60:
		mock.up_normal = Vector3.UP.rotated(Vector3.RIGHT, i * DT * 1.8)
		rider.step(DT)
		least = minf(least, (_at("hips") - _at("foot.L")).dot(mock.up_normal))
	check(least < high - 0.05, "curve: hips %.2f m over the shoe on the flat, %.2f in the curve" % [high, least])
	mock.up_normal = Vector3.UP


func _body_moves() -> void:
	_fresh()
	mock.speed = 7.0
	mock.velocity = Vector3(0, 0, -7)
	_steps(60)
	for n in 40: # loaded, or the pop is a tap and dips under the board instead
		mock.crouch = n / 40.0
		rider.step(DT)
	mock.crouch = 0.0
	mock.state = 1
	mock.velocity.y = 8.0
	mock.ollied.emit(1.0)
	var pushed := 0.0
	var open := 0.0 ## the straighter he gets after the catch, on the way down
	var i := 0
	while mock.velocity.y > -8.0:
		i += 1
		var p := clampf((i * DT - 0.04) / 0.5, 0.0, 1.0)
		mock.flip_kind = "kickflip" if p > 0.0 and p < 1.0 else ""
		mock.flip_t = p
		mock.velocity.y -= (17.0 if mock.velocity.y > 0.0 else 21.0) * DT
		mock.position += mock.velocity * DT
		rider.step(DT)
		if i * DT < 0.16:
			pushed = maxf(pushed, maxf(_knee("L"), _knee("R")))
		if p >= 1.0 and mock.velocity.y < 0.0:
			open = maxf(open, minf(_knee("L"), _knee("R")))
	check(pushed > 118.0, "pop: a leg only gets to %.0f degrees" % pushed)
	check(open > 85.0, "after the catch: he stays folded, knees %.0f degrees" % open)
	_fresh()
	mock.state = 2
	mock.set("grind_kind", "50-50")
	mock.speed = 8.0
	mock.velocity = Vector3(0, 0, -8)
	_steps(90)
	var seen := PackedFloat32Array()
	for n in int(3.6 / DT):
		rider.step(DT)
		seen.append((_knee("L") + _knee("R")) * 0.5)
	var low := 180.0
	var high := 0.0
	var dull := 180.0 ## the least his knees move in any 0.6 s
	var span := int(0.6 / DT)
	for n in seen.size():
		low = minf(low, seen[n])
		high = maxf(high, seen[n])
		if n + span < seen.size():
			var part := seen.slice(n, n + span)
			part.sort()
			dull = minf(dull, part[-1] - part[0])
	print("  body: pop %.0f, open after the catch %.0f, knees on a rail %.0f to %.0f, %.0f in the dullest 0.6 s" % [pushed, open, low, high, dull])
	check(dull > 8.0, "50-50: the knees hold one crouch (%.0f degrees in 0.6 s)" % dull)


## Told apart from the chase camera by the outline: nose manual folded well under a manual, the heavy landing's hand
## far under the hop's, and on a rail or a road the elbows bent, never two poles.
func _reads() -> void:
	var tall: Array[float] = []
	for kind: String in ["manual", "nose"]:
		_fresh()
		mock.state = 3
		mock.manual_kind = kind
		mock.speed = 7.0
		mock.velocity = Vector3(0, 0, -7)
		_steps(150)
		tall.append(_at("head").y)
	check(tall[1] < tall[0] - 0.12, "reads: nose manual head %.2f m, manual %.2f" % [tall[1], tall[0]])
	var hands: Array[float] = []
	for impact: float in [4.0, 13.0]:
		_fresh()
		mock.speed = 7.0
		mock.velocity = Vector3(0, 0, -7)
		_steps(60)
		mock.state = 1
		mock.velocity.y = -impact
		_steps(60)
		mock.state = 0
		mock.velocity.y = 0.0
		mock.landed.emit(impact)
		var low := 9.0
		for i in 48:
			rider.step(DT)
			low = minf(low, minf(_at("hand.L").y, _at("hand.R").y))
		hands.append(low)
	check(hands[1] < hands[0] - 0.12, "reads: lowest hand %.2f m off a hop, %.2f off a drop" % [hands[0], hands[1]])
	for state: int in [0, 2]:
		_fresh()
		mock.state = state
		mock.grind_kind = "50-50" if state == 2 else ""
		mock.speed = 7.0
		mock.velocity = Vector3(0, 0, -7)
		_steps(150)
		var straight := 0.0
		for i in 240:
			rider.step(DT)
			for side: String in ["L", "R"]:
				straight = maxf(straight, rad_to_deg((_at("upper_arm." + side) - _at("forearm." + side)).angle_to(_at("hand." + side) - _at("forearm." + side))))
		check(straight < 158.0, "reads: state %d, an arm at %.0f degrees of 180" % [state, straight])
