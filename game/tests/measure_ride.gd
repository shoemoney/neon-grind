extends "res://tests/play.gd"
## The bot plays, and every rail and flip is measured as drawn: knees, back, hands on the grind, soles off the deck in a flip.
##   godot --headless --fixed-fps 60 --script res://tests/measure_ride.gd   SCENES=plaza SECS=12 [TICKS=1 prints every third frame]

var _was := -1
var _seen: Dictionary = {} ## "grind 50-50" / "flip tre_flip" -> {name -> [sum, n, min, max]}
var _frame := 0


func _run() -> void:
	process_frame.connect(_measure)
	await super._run()


func _note(key: String, values: Dictionary) -> void:
	if not _seen.has(key):
		_seen[key] = {}
	for name: String in values:
		var v: float = values[name]
		var e: Array = _seen[key].get(name, [0.0, 0, 1e9, -1e9])
		_seen[key][name] = [e[0] + v, e[1] + 1, minf(e[2], v), maxf(e[3], v)]


func _measure() -> void:
	var rider: Node3D = main.get("visual") if main else null
	if rider == null or s == null or not driving:
		return
	var hero: Node3D = rider.get("hero")
	var board: Node3D = rider.get("board")
	if hero == null:
		return
	_frame += 1
	var state := int(s.get("state"))
	var at := func(bone: String) -> Vector3: return hero.global_transform * (hero.call("bone_position", bone) as Vector3)
	var bent := func(side: String) -> float:
		var knee: Vector3 = at.call("shin." + side)
		return 180.0 - rad_to_deg(((at.call("thigh." + side) as Vector3) - knee).angle_to((at.call("foot." + side) as Vector3) - knee))
	var hips: Vector3 = at.call("hips")
	var trunk := rad_to_deg(((at.call("head") as Vector3) - hips).angle_to(Vector3.UP))
	var hand_l: Vector3 = at.call("hand.L")
	var hand_r: Vector3 = at.call("hand.R")
	var deck: Vector3 = board.global_transform * Vector3(0, Board.DECK_Y, 0)
	var ankle: float = hero.call("ankle_height")
	var sole_l: float = (at.call("foot.L") as Vector3).y - ankle - deck.y
	var sole_r: float = (at.call("foot.R") as Vector3).y - ankle - deck.y
	var to_shoe := minf(minf(hand_l.distance_to(at.call("foot.L")), hand_l.distance_to(at.call("foot.R"))), minf(hand_r.distance_to(at.call("foot.L")), hand_r.distance_to(at.call("foot.R"))))
	var values := {"knee_bent_deg": (float(bent.call("L")) + float(bent.call("R"))) * 0.5, "trunk_off_upright_deg": trunk,
		"low_hand_over_hips_cm": (minf(hand_l.y, hand_r.y) - hips.y) * 100.0, "hand_to_ankle_cm": to_shoe * 100.0,
		"hips_over_deck_cm": (hips.y - deck.y) * 100.0, "near_sole_cm": minf(sole_l, sole_r) * 100.0, "far_sole_cm": maxf(sole_l, sole_r) * 100.0,
		"hands_apart_cm": hand_l.distance_to(hand_r) * 100.0}
	var out := func(side: String) -> float: return rad_to_deg(((at.call("forearm." + side) as Vector3) - (at.call("upper_arm." + side) as Vector3)).angle_to(Vector3.DOWN))
	values["arms_off_hanging_deg"] = minf(out.call("L"), out.call("R")) # both: what a T or a jumping jack reads as
	var along: Vector3 = s.get("velocity")
	along.y = 0.0
	var spine: Vector3 = (at.call("head") as Vector3) - hips
	values["trunk_forward_deg"] = rad_to_deg(atan2(spine.dot(along.normalized()), spine.y))
	var key := ""
	var kind := str(s.get("grind_kind")) if state == 2 else str(s.get("flip_kind")) if state == 1 else ""
	if state == 2:
		key = "grind " + kind
	elif state == 1 and kind != "":
		key = "flip " + kind
	elif state == 1:
		key = "plain air"
	if key != "":
		_note(key, values)
	if state != _was:
		print("RIDE %5.2f state %d %s" % [clock, state, kind])
		_was = state
	if OS.has_environment("TICKS") and _frame % 3 == 0 and state in [1, 2]:
		print("RIDE %5.2f %d %-9s knee %3.0f trunk %3.0f hand %4.0f ankle %3.0f sole %4.0f/%4.0f bal %.2f arms %3.0f fwd %3.0f" % [clock, state, kind, values.knee_bent_deg,
			trunk, values.low_hand_over_hips_cm, values.hand_to_ankle_cm, values.near_sole_cm, values.far_sole_cm, float(s.get("balance")), values.arms_off_hanging_deg, values.trunk_forward_deg])


func _finalize() -> void:
	for key: String in _seen:
		var out := "RIDESUM %s:" % key
		for name: String in _seen[key]:
			var e: Array = _seen[key][name]
			out += " %s %.0f (%.0f..%.0f)" % [name, e[0] / e[1], e[2], e[3]]
		print(out)
