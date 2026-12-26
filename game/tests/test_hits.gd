extends SceneTree
## godot --headless --fixed-fps 120 --path game --script res://tests/test_hits.gd
## What a blow looks like, in numbers, over 200 of them: how the trunk folds, how long both feet are off the ground, how far
## he slides, how soon he lies, what comes down first and how many ways there are of lying there. The limits are what was
## measured when the blows were made heavy; before that he flew as a plank and slid.

const N := 200
const BATCH := 10
const APART := 7.0

var U: GDScript
var g: Node
var city: Node3D
var player: Node3D
var crowd: Node3D
var combat: Node
var fails := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1


func wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second * Engine.time_scale


func setup() -> void:
	await process_frame
	seed(20891)
	if root.has_node("Sfx") and "fixed_step" in root.get_node("Sfx"):
		root.get_node("Sfx").set("fixed_step", 1.0 / 120.0)
	g = root.get_node("G")
	U = load("res://ai/ai_util.gd")
	root.get_node("Juice").process_mode = Node.PROCESS_MODE_DISABLED
	g.save_enabled = false
	g.state = "play"
	g.heat = 0.0
	var stub: GDScript = load("res://tests/ai_stub.gd")
	city = stub.StubCity.new()
	root.add_child(city)
	player = stub.StubPlayer.new()
	root.add_child(player)
	g.city = city
	g.player = player
	g.camera = null
	var traffic: Node3D = load("res://ai/traffic.gd").new()
	traffic.car_count = 0
	crowd = load("res://ai/crowd.gd").new()
	crowd.auto_populate = false
	crowd.ambient_gangs = false
	crowd.auto_variants = false
	combat = load("res://ai/combat.gd").new()
	combat.police_enabled = false
	root.add_child(traffic)
	root.add_child(crowd)
	root.add_child(combat)
	await wait(0.2)


## One blow as the board deals it (Combat._swing): {strike, lethal, side (0 front, 1 back, 2 and 3 the sides), speed, coin}.
static func blow_of(i: int) -> Dictionary:
	var strikes := ["light", "heavy", "air", "light", "heavy"]
	var strike: String = strikes[i % 5]
	return {"strike": strike, "lethal": i % 10 < 7, "side": (i / 3) % 4, "speed": [0.0, 0.0, 6.0, 11.0][(i / 7) % 4],
		"coin": i % 13 == 5}


func deal(man: Node3D, b: Dictionary) -> void:
	var from_of: Array[Vector3] = [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	# he faces -z; the blow travels this way
	var out: Vector3 = from_of[int(b.side)]
	var speed: float = b.speed
	var power := maxf(7.0 + speed * 0.55, speed * 0.95 + 3.5)
	var damage := minf(22.0 + 3.5 * speed, 75.0)
	var impulse := out * power + Vector3.UP * (3.0 + speed * 0.1)
	if b.strike == "heavy":
		damage = clampf(damage * 1.25, 50.0, 90.0)
		power *= 1.35
		impulse = out * power + Vector3.UP * (3.8 + speed * 0.1)
	elif b.strike == "air":
		damage = maxf(damage, 60.0)
		impulse = out * power * 1.15 + Vector3.UP * 1.0
	man.hp = 10.0 if b.lethal else 500.0
	man.max_hp = man.hp
	combat.set("strike", b.strike)
	combat.set("hitting", {"light": "jaw", "heavy": "heavy", "air": "air"}[b.strike])
	# as the board does it at speed: he goes off to the side of the line it rolls on (Combat._swing)
	player.velocity = out.rotated(Vector3.UP, 0.62 if int(b.side) % 2 == 0 else -0.62) * speed
	if b.coin:
		man.take_hit(damage, out * 8.0, "coin")
	else:
		if combat.has_method("felt"):
			impulse = combat.call("felt", impulse, damage, man)
		man.take_hit(damage, impulse, "bash")
	player.velocity = Vector3.ZERO


## Everything drawn of one man, frame by frame.
class Watch:
	var man: Node3D
	var sk: Skeleton3D
	var t := 0.0
	var at: Array = []  ## {t, hips, chest, head, footl, footr, handl, handr, bend, floor}

	func _init(who: Node3D) -> void:
		man = who
		sk = who.vis.skeleton

	func take() -> void:
		if not is_instance_valid(man) or not is_instance_valid(sk) or sk.find_bone("chest") < 0:
			return
		var here := sk.global_transform
		var row := {"t": t, "y": man.global_position.y}
		for n: String in ["hips", "chest", "head", "foot.L", "foot.R", "hand.L", "hand.R", "shin.L", "shin.R"]:
			row[n] = here * sk.get_bone_global_pose(sk.find_bone(n)).origin
		var model := func(n: String) -> Basis:
			var i := sk.find_bone(n)
			return sk.get_bone_global_pose(i).basis.orthonormalized() * sk.get_bone_global_rest(i).basis.orthonormalized().inverse()
		row.bend = rad_to_deg((model.call("hips") as Basis).y.angle_to((model.call("chest") as Basis).y))
		at.append(row)


## The end pose as points about the hips, turned so that the line from hips to head points one way: the same figure whatever
## way round he lies.
static func shape(row: Dictionary) -> PackedVector3Array:
	var hips: Vector3 = row.hips
	var along: Vector3 = ((row.head as Vector3) - hips) * Vector3(1, 0, 1)
	var turn := Basis.looking_at(along.normalized() if along.length() > 0.1 else Vector3.FORWARD, Vector3.UP).inverse()
	var out := PackedVector3Array()
	for n: String in ["chest", "head", "foot.L", "foot.R", "hand.L", "hand.R", "shin.L", "shin.R"]:
		out.append(turn * ((row[n] as Vector3) - hips))
	return out


static func unlike(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var sum := 0.0
	for i in a.size():
		sum += a[i].distance_to(b[i])
	return sum / a.size()


static func median(v: Array) -> float:
	if v.is_empty():
		return 0.0
	var s := v.duplicate()
	s.sort()
	return s[s.size() / 2]


static func high(v: Array, part: float = 0.9) -> float:
	if v.is_empty():
		return 0.0
	var s := v.duplicate()
	s.sort()
	return s[int((s.size() - 1) * part)]


func _run() -> void:
	await setup()
	var m := {"bend": [], "air": [], "fast": [], "slid": [], "travel": [], "prone": [], "lead": [], "shove": [], "skate": [], "carried": []}
	var shapes: Array = []
	var fell_light := 0
	var light_alive := 0
	var done := 0
	while done < N:
		var men: Array = []
		for k in mini(BATCH, N - done):
			var home := Vector3((k - BATCH * 0.5) * APART, 0.02, -8.0)
			var man: Node3D = crowd.spawn("thug", home, {"tag": "h", "hp": 500.0})
			man.cool = 60.0
			man.gunner = false
			man.rotation.y = 0.0
			men.append(man)
		await wait(0.25)
		var watch: Array = []
		for k in men.size():
			var man: Node3D = men[k]
			U.place(man, Vector3((k - BATCH * 0.5) * APART, 0.02, -8.0))
			man.rotation.y = 0.0
			var w := Watch.new(man)
			w.sk.skeleton_updated.connect(w.take)
			watch.append(w)
		await wait(0.05)
		for k in men.size():
			(watch[k] as Watch).at.clear()
			(watch[k] as Watch).take()
			deal(men[k], blow_of(done + k))
		var t := 0.0
		while t < 1.5:
			await physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
			for w: Watch in watch:
				w.t = t
		for k in men.size():
			var w: Watch = watch[k]
			var b := blow_of(done + k)
			var man: Variant = men[k]
			if w.at.size() < 20:
				continue
			var first: Dictionary = w.at[0]
			var floor_y := 0.0
			var t_hips := -1.0
			var t_chest := -1.0
			var down_at := Vector3.ZERO
			var air := 0.0
			var run := 0.0
			var bend := 0.0
			var skate := 0.0
			var prev: Dictionary = first
			for row: Dictionary in w.at:
				var dt: float = row.t - prev.t
				var off_l: bool = row["foot.L"].y - floor_y > 0.22
				var off_r: bool = row["foot.R"].y - floor_y > 0.22
				run = run + dt if off_l and off_r and row.hips.y > 0.35 else 0.0
				air = maxf(air, run)
				if row.t <= 0.5:
					bend = maxf(bend, row.bend)
				for f: String in ["foot.L", "foot.R"]:
					if row.t <= 0.5 and row[f].y - floor_y < 0.13 and prev[f].y - floor_y < 0.13 and row.hips.y > 0.6:
						skate += ((row[f] - prev[f]) * Vector3(1, 0, 1)).length()
				if t_hips < 0.0 and row.hips.y < 0.36:
					t_hips = row.t
					down_at = row.hips
				if t_chest < 0.0 and row.chest.y < 0.36:
					t_chest = row.t
				prev = row
			var last: Dictionary = w.at[-1]
			var travel: float = ((last.hips - first.hips) * Vector3(1, 0, 1)).length()
			if t_hips >= 0.0 and t_chest >= 0.0:
				m.bend.append(bend)
				if b.speed < 5.0 or b.coin:
					m.carried.append(((down_at - first.hips) * Vector3(1, 0, 1)).length())
				m.air.append(air)
				if b.speed > 5.0 and not b.coin: # thrown out of the skater's way (test_ai holds that)
					m.fast.append(travel)
				else:
					m.slid.append(((last.hips - down_at) * Vector3(1, 0, 1)).length())
					m.travel.append(travel)
				m.prone.append(maxf(t_hips, t_chest))
				m.lead.append(t_chest - t_hips)
				if last.chest.y < 0.45 and last.hips.y < 0.45:
					shapes.append(shape(last))
			elif not b.lethal:
				for row: Dictionary in w.at:
					if row.t <= 0.6:
						travel = ((row.hips - first.hips) * Vector3(1, 0, 1)).length()
				m.shove.append(travel)
				m.skate.append(skate)
			if not b.lethal and not b.coin and b.strike == "light" and b.speed < 1.0:
				light_alive += 1
				fell_light += int(t_hips >= 0.0)
		done += men.size()
		for w: Watch in watch:
			if is_instance_valid(w.sk):
				w.sk.skeleton_updated.disconnect(w.take)
		crowd.clear("")
		for man: Variant in men:
			if is_instance_valid(man):
				man.queue_free()
		await wait(0.05)

	# how many figures on the floor differ by more than 12 cm a joint, and how much of the floor the commonest one has
	var kinds: Array = []
	var held: Array = []
	for s: PackedVector3Array in shapes:
		var found := false
		for i in kinds.size():
			if unlike(kinds[i], s) < 0.12:
				held[i] += 1
				found = true
				break
		if not found:
			kinds.append(s)
			held.append(1)
	var same := 0
	var pairs := 0
	for i in shapes.size():
		for j in range(i + 1, shapes.size()):
			pairs += 1
			same += int(unlike(shapes[i], shapes[j]) < 0.12)
	var identical := same / maxf(1.0, pairs)
	var common: int = held.max() if held.size() > 0 else 0

	print("MEASURED over %d blows, %d falls, %d end poses" % [N, m.prone.size(), shapes.size()])
	print("  trunk folded (most in the first half second), degrees: median %.0f, low tenth %.0f" % [median(m.bend), high(m.bend, 0.1)])
	print("  both feet off the ground, seconds: median %.3f, 9 in 10 under %.3f" % [median(m.air), high(m.air)])
	print("  slid after the hips came down, m: median %.2f, 9 in 10 under %.2f" % [median(m.slid), high(m.slid)])
	print("  thrown at speed, blow to rest, m: median %.2f, 9 in 10 under %.2f" % [median(m.fast), high(m.fast)])
	print("  blow to rest, m: median %.2f, 9 in 10 under %.2f" % [median(m.travel), high(m.travel)])
	print("  carried before his hips are on the floor, m: median %.2f, 9 in 10 under %.2f" % [median(m.carried), high(m.carried)])
	print("  blow to lying, seconds: median %.3f, soonest tenth %.3f, latest tenth %.3f" % [median(m.prone), high(m.prone, 0.1), high(m.prone)])
	print("  hips on the floor before the back, seconds: median %.3f" % median(m.lead))
	print("  left standing: %d, shoved m: median %.2f, feet skating m: median %.2f" % [m.shove.size(), median(m.shove), median(m.skate)])
	print("  felled by a light blow from standing: %d of %d" % [fell_light, light_alive])
	print("  end poses: %d unlike, commonest %d of %d, identical pairs %.1f%%" % [kinds.size(), common, shapes.size(), identical * 100.0])

	check(median(m.bend) >= LIMIT.bend, "he folds: %.0f degrees between hips and chest" % median(m.bend))
	check(high(m.air) <= LIMIT.air, "his feet are not long off the ground: %.2f s" % high(m.air))
	check(high(m.slid) <= LIMIT.slid, "he does not slide: %.2f m" % high(m.slid))
	check(high(m.travel) <= LIMIT.travel, "nor fly off: %.2f m" % high(m.travel))
	check(high(m.prone, 0.1) >= LIMIT.soonest and high(m.prone) <= LIMIT.latest, "he takes his time to fall, not for ever: %.2f to %.2f s" % [high(m.prone, 0.1), high(m.prone)])
	check(median(m.lead) >= LIMIT.lead, "hips before back: %.2f s" % median(m.lead))
	check(kinds.size() >= 8 and common <= shapes.size() * LIMIT.common, "eight ways of lying or more, none the rule: %d, %d of %d alike" % [kinds.size(), common, shapes.size()])
	check(identical <= LIMIT.identical, "hardly two the same: %.1f%% of pairs" % (identical * 100.0))
	check(high(m.carried) <= LIMIT.carried, "not carried off before he is down: %.2f m" % high(m.carried))
	check(high(m.fast) <= LIMIT.fast, "nor at speed further than it takes: %.2f m" % high(m.fast))
	check(median(m.skate) <= LIMIT.skate, "who stays up steps, he does not skate: %.2f m" % median(m.skate))
	await _test_wall()
	await _test_hold()
	await _test_weight()
	await _test_reaction()
	await _test_pairs()
	await _test_bought()
	await _test_spots()
	print("test_hits: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)


const LIMIT := {"bend": 35.0, "air": 0.2, "slid": 0.6, "travel": 2.6, "fast": 12.0, "soonest": 0.28, "latest": 1.0, "lead": 0.02,
	"common": 0.3, "carried": 2.4, "identical": 0.12, "skate": 0.5}


## A wall stops him: he ends against it, and no part of him is through it.
func _test_wall() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 3, 0.4)
	shape.shape = box
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = Vector3(20, 1.5, -9.3) # its face at -9.1
	var poses: PackedStringArray = []
	var through := 0.0
	for turn: float in [PI, 0.0]: # facing away from the wall, and facing it
		crowd.clear("")
		var man: Node3D = crowd.spawn("thug", Vector3(20, 0.02, -8.2), {"tag": "w", "hp": 500.0})
		man.cool = 60.0
		man.gunner = false
		await wait(0.2)
		U.place(man, Vector3(20, 0.02, -8.4))
		man.rotation.y = turn
		man.hp = 10.0
		combat.set("_finish_ms", U.now_ms()) # no Lights Out: it picks its own way
		combat.set("strike", "heavy")
		man.take_hit(60.0, Vector3(0, 4, -9), "bash")
		var w := Watch.new(man)
		w.sk.skeleton_updated.connect(w.take)
		await wait(0.9)
		var fold: Node = w.sk.get_node_or_null("Fold")
		poses.append(str(fold.get("pose")) if fold else "")
		var row: Dictionary = w.at[-1]
		for n: String in ["hips", "chest", "head", "foot.L", "foot.R"]:
			through = maxf(through, -9.1 - (row[n] as Vector3).z)
		w.sk.skeleton_updated.disconnect(w.take)
		man.queue_free() # or he lies there and the next one is moved off him
		await wait(0.05)
	check(poses.has("sat") and poses.has("kneel"), "a wall behind him or before him: %s" % ", ".join(poses))
	check(through < 0.05, "and nothing of him is through it (%.2f m)" % through)
	crowd.clear("")
	wall.queue_free()


## The stop on contact, and that the button is no slower for it.
func _test_hold() -> void:
	var juice: Node = root.get_node("Juice")
	for how: String in ["light", "heavy"]:
		crowd.clear("")
		player.global_position = Vector3.ZERO
		player.heading = Vector3.FORWARD
		var man: Node3D = crowd.spawn("thug", Vector3(0.1, 0.05, -1.4), {"tag": "c", "hp": 500.0})
		man.cool = 30.0
		await wait(0.4)
		combat.set("_swing_ms", -10000)
		combat.set("_chain_n", 0)
		if how == "heavy":
			combat.set("_chain_n", 2)
			combat.set("_swing_ms", U.now_ms())
		juice.set("_stop_left", 0.0)
		combat.set("_stop_ms", -10000)
		var hp: float = man.hp
		player.attacked.emit()
		var t := 0.0
		while man.hp == hp and t < 0.4:
			await physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
		check(absf(t - 0.115) < 0.02, "%s: the button to the damage takes what it did, %.3f s" % [how, t])
		var held: float = juice.get("_stop_left")
		if how == "heavy":
			check(held >= 0.075 and held <= 0.085, "a heavy blow is held %.0f ms: five pictures of sixty" % (held * 1000.0))
		else:
			check(held >= 0.04 and held < 0.07, "a light one %.0f ms" % (held * 1000.0))
	crowd.clear("")


## Heavy and light are two different things, and the man whose turn it is shows before his arm goes back.
func _test_weight() -> void:
	crowd.clear("")
	player.global_position = Vector3(0, 0, 20)
	var man: Node3D = crowd.spawn("thug", Vector3(0, 0.02, -8), {"tag": "x", "hp": 500.0})
	man.cool = 60.0
	man.gunner = false
	await wait(0.3)
	man.rotation.y = PI # facing the blow
	var w := Watch.new(man)
	w.sk.skeleton_updated.connect(w.take)
	await wait(0.05)
	man.hp = 10.0
	combat.set("_finish_ms", U.now_ms())
	combat.set("strike", "heavy")
	combat.set("hitting", "heavy")
	man.take_hit(60.0, Vector3(0, 4, -12), "bash")
	w.at.clear()
	var t := 0.0
	while t < 0.6:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		w.t = t
	var thrown := 0.0
	var kicked := 0.0
	for row: Dictionary in w.at:
		if row.t <= 0.08: # head first, the way the blow travels: along is -z
			thrown = maxf(thrown, (row.hips as Vector3).z - (row.head as Vector3).z)
		kicked = maxf(kicked, maxf(row["foot.L"].y, row["foot.R"].y))
	check(thrown > 0.25, "a heavy blow throws him back along it: head %.2f m ahead of the hips" % thrown)
	check(kicked > 0.5, "and takes his legs from under him: a foot %.2f m up" % kicked)
	w.sk.skeleton_updated.disconnect(w.take)
	crowd.clear("")

	var up: Node3D = crowd.spawn("thug", Vector3(0, 0.02, -8), {"tag": "x", "hp": 500.0})
	up.cool = 60.0
	up.gunner = false
	await wait(0.3)
	combat.set("strike", "light")
	combat.set("hitting", "jaw")
	up.take_hit(48.0, Vector3(0, 3, -8), "bash") # a push at cruising speed
	await wait(0.1)
	check(up.mode == 7, "a light blow does not floor a man who lives (mode %d)" % up.mode)
	crowd.clear("")

	player.global_position = Vector3.ZERO
	var next: Node3D = crowd.spawn("thug", Vector3(0, 0.02, -1.9), {"tag": "x", "hp": 500.0})
	next.gunner = false
	await wait(0.1)
	for moving: float in [0.0, 5.0]: # standing, and rolling: he has two ways of going at it
		player.velocity = Vector3(0, 0, -moving)
		next.call("_set_mode", 2) # chasing
		next.cool = 0.0
		next.call("_start_combo")
		check(next.mode == 3 and next.strike_at >= 0.5, "who is next shows half a second before his blow (%.2f s at %.0f m/s)" % [next.strike_at, moving])
	player.velocity = Vector3.ZERO
	crowd.clear("")


## What the fight camera has to see: the plain lethal blow throws him back too, the man who waited keeps the shade he had,
## and a shield man between the lens and the skater is out of the way at once.
func _test_reaction() -> void:
	crowd.clear("")
	player.global_position = Vector3(0, 0, 20)
	var man: Node3D = crowd.spawn("thug", Vector3(0, 0.02, -8), {"tag": "x", "hp": 500.0})
	man.cool = 60.0
	man.gunner = false
	await wait(0.3)
	man.rotation.y = PI
	man.set_process(false) # or it takes the shade off him again before he is struck: nobody has the turn here
	man.call("_shade", 0.0)
	man.set("_dim", 1.2)
	man.hp = 10.0
	combat.set("strike", "light")
	combat.set("hitting", "heavy") # in the chest: a blow to the jaw snapped him back before as well
	var w := Watch.new(man)
	w.sk.skeleton_updated.connect(w.take)
	man.take_hit(40.0, Vector3(0, 3, -8), "bash")
	man.set_process(true)
	w.at.clear()
	var t := 0.0
	while t < 0.4:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		w.t = t
	var thrown := 0.0
	for row: Dictionary in w.at:
		if row.t <= 0.08:
			thrown = maxf(thrown, (row.hips as Vector3).z - (row.head as Vector3).z)
	check(thrown > 0.25, "a plain blow that ends it snaps him back first: head %.2f m ahead of the hips" % thrown)
	check(float(man.get("_dim")) > 1.1, "and he falls in the shade he stood in (%.2f)" % float(man.get("_dim")))
	w.sk.skeleton_updated.disconnect(w.take)
	crowd.clear("")

	var lens := Camera3D.new()
	root.add_child(lens)
	lens.make_current()
	player.global_position = Vector3.ZERO
	lens.global_position = Vector3(0, 2.0, 6.0)
	lens.look_at(Vector3(0, 1.0, 0))
	var brute: Node3D = crowd.spawn("brute", Vector3(0.2, 0.02, 2.6), {"tag": "x"})
	await wait(0.05)
	brute.set_physics_process(false)
	brute.set("_seen_until", U.clock + 9.0) # whoever's turn it is
	await wait(0.12)
	check(float(brute.get("_fade")) > 0.9, "a shield man over the skater is gone in a tenth of a second, turn or no turn (%.2f)" % float(brute.get("_fade")))
	brute.global_position = Vector3(3.0, 0.02, 2.6)
	await wait(0.2)
	check(float(brute.get("_fade")) < 0.1, "and back as soon as he stands clear (%.2f)" % float(brute.get("_fade")))
	lens.queue_free()
	crowd.clear("")


## Two-man moves in a live crowd (Crowd._pairing): the law against the gang, the gang among themselves, and the skater's right
## to break it all up.
func _test_pairs() -> void:
	var Duet: GDScript = load("res://ai/duet.gd")
	if not (load("res://player/moves.gd").call("has", "cuff")):
		print("  (no paired moves here: the public build)")
		return
	crowd.clear("")
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0, 0, 0)
	var guard_: Node3D = crowd.spawn("enforcer", Vector3(8, 0.02, -8), {"tag": "police"})
	var man: Node3D = crowd.spawn("thug", Vector3(10.5, 0.02, -8), {"tag": "ambient", "variant": ""})
	combat.police_enabled = false
	for a: Node3D in [guard_, man]:
		a.gunner = false
		a.call("_set_mode", 2)
	var t := 0.0
	while t < 30.0 and is_instance_valid(man) and man.arrested < 0.0:
		g.heat = 2.0
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	check(is_instance_valid(man) and man.alive and man.arrested >= 0.0, "Nova and a ganger go for each other and it ends in the cuffs (%.1f s, %s)" % [t, crowd.pair_log])
	t = 0.0
	while t < 8.0 and is_instance_valid(man):
		g.heat = 2.0
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	check(not is_instance_valid(man), "and the cuffed man is off the street after %.1f s" % t)
	g.heat = 0.0
	crowd.clear("")

	# a man in a pair, and the skater's blow
	await wait(0.2)
	crowd.pair_log.clear()
	var one: Node3D = crowd.spawn("brawler", Vector3(12, 0.02, 0), {"tag": "d", "hp": 500.0, "variant": ""})
	var two: Node3D = crowd.spawn("brawler", Vector3(13.4, 0.02, 0), {"tag": "d2", "hp": 500.0, "variant": ""})
	await wait(0.1)
	one.call("_set_mode", 2)
	two.call("_set_mode", 2)
	one.rotation.y = -PI * 0.5
	two.rotation.y = PI * 0.5
	U.place(one, Vector3(12, 0.02, 0))
	U.place(two, Vector3(13.4, 0.02, 0))
	one.rotation.y = -PI * 0.5
	two.rotation.y = PI * 0.5
	var d: Node = Duet.call("try_start", one, two, ["combo"], {"holds": ""})
	check(d != null, "two of them spar")
	if d:
		crowd.paired(d, one, two)
		await wait(0.4)
		var hp: float = one.hp
		one.take_hit(10.0, Vector3(0, 3, -6), "bash")
		check(one.hp < hp and not Duet.call("busy", one) and not Duet.call("busy", two), "a blow of the skater's ends it in the same tick and counts")
	crowd.clear("")
	await wait(0.2)
	one = crowd.spawn("brawler", Vector3(12, 0.02, 0), {"tag": "d", "variant": ""})
	two = crowd.spawn("brawler", Vector3(13.4, 0.02, 0), {"tag": "d2", "variant": ""})
	await wait(0.1)
	one.call("_set_mode", 2)
	two.call("_set_mode", 2)
	one.rotation.y = -PI * 0.5
	two.rotation.y = PI * 0.5
	U.place(one, Vector3(12, 0.02, 0))
	U.place(two, Vector3(13.4, 0.02, 0))
	one.rotation.y = -PI * 0.5
	two.rotation.y = PI * 0.5
	d = Duet.call("try_start", one, two, ["combo"], {"holds": ""})
	check(d != null, "and again")
	if d:
		crowd.paired(d, one, two)
		player.global_position = Vector3(10.6, 0, 0)
		await wait(0.1)
		check(not Duet.call("busy", one), "the skater rolls up and they have no more time for each other")
	player.global_position = Vector3.ZERO
	crowd.clear("")

	# the cap itself: one couple close, two in all
	crowd.clear("")
	await wait(0.2)
	var six: Array = []
	for at: Vector3 in [Vector3(3, 0, -3), Vector3(4.4, 0, -3), Vector3(-3, 0, -3), Vector3(-4.4, 0, -3), Vector3(12, 0, 0), Vector3(13.4, 0, 0)]:
		six.append(crowd.spawn("thug", at + Vector3(0, 0.02, 0), {"tag": "cap", "variant": ""}))
	check(crowd.may_pair(six[0], six[1]), "with nobody at it there is room for a pair close by")
	for k in 2:
		U.place(six[k], Vector3([3.0, 4.4][k], 0.02, -3.0))
		six[k].call("_set_mode", 2)
	six[0].rotation.y = -PI * 0.5
	six[1].rotation.y = PI * 0.5
	crowd.call("_engage", six[0], six[1], false)
	check(not crowd.may_pair(six[2], six[3]), "one pair close to him: no second one there")
	check(crowd.may_pair(six[4], six[5]), "but one further off")
	crowd.call("_engage", six[4], six[5], false)
	check(not crowd.may_pair(six[2], six[3]), "two in the picture is all")
	# picked from far apart and walked together: the room is asked for again where they end up
	var d2: Node = Duet.call("try_start", six[0], six[1], ["combo"], {"holds": "", "others": []})
	if d2:
		crowd.paired(d2, six[0], six[1])
		check(not crowd.call("_room_to_start", six[2], six[3]), "a second pair may not start beside a running one")
	crowd.clear("")

	# a ring of eight round a standing skater, half a minute of it
	await wait(0.2)
	crowd.pair_log.clear()
	var ring: Array = []
	for i in 8:
		var at := Vector3(sin(i * TAU / 8.0), 0, cos(i * TAU / 8.0)) * 5.0
		ring.append(crowd.spawn("thug", at + Vector3(0, 0.02, 0), {"tag": "r", "variant": ""}))
		ring[i].call("_set_mode", 2)
	var most := 0
	var near := 0
	t = 0.0
	while t < 30.0:
		g.hp = g.max_hp
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		var seen := 0
		var close := 0
		for a: Node3D in ring:
			if is_instance_valid(a) and Duet.call("busy", a):
				seen += 1
				close += int(a.global_position.distance_to(player.global_position) < 5.5)
		most = maxi(most, seen)
		near = maxi(near, close)
	var ran := 0
	for n: String in crowd.pair_log:
		ran += crowd.pair_log[n]
	check(ran >= 2, "the ones who wait have a go at each other (%d times in 30 s: %s)" % [ran, crowd.pair_log])
	check(most <= 4 and near <= 2, "never more than two pairs, one of them close (%d men, %d close)" % [most, near])
	crowd.clear("")


## The single clips in the fight: the rock, the shield walk, the kip-up, and the hop out of a swing's way.
func _test_bought() -> void:
	var moves: GDScript = load("res://player/moves.gd")
	if not moves.call("has", "kip_up"):
		return
	crowd.clear("")
	player.global_position = Vector3.ZERO
	player.heading = Vector3.FORWARD
	await wait(0.2)
	var man: Node3D = crowd.spawn("brawler", Vector3(0, 0.02, -8), {"tag": "s1", "variant": ""})
	var brute: Node3D = crowd.spawn("thug", Vector3(5, 0.02, -5), {"tag": "s2", "variant": "brute"})
	await wait(0.2)
	man.call("_set_mode", 2)
	man.call("do_bit", "throw")
	await wait(0.1)
	check(moves.call("playing", man.vis) == "throw_rock", "the thrower throws like one (%s)" % moves.call("playing", man.vis))
	brute.call("_set_mode", 2)
	brute.cool = 60.0
	var walked := ""
	var t := 0.0
	while t < 8.0 and not walked.begins_with("shield_"):
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		walked = moves.call("playing", brute.vis)
	check(walked.begins_with("shield_"), "the brute holds behind his shield with the walk for it (%s after %.1f s)" % [walked, t])
	man.call("floored", false, 0.4)
	man._rise = 0
	man.vis.downed = true
	var up := ""
	t = 0.0
	while t < 2.0 and up != "kip_up":
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		up = moves.call("playing", man.vis)
	check(up == "kip_up", "a light man on his back kips up")
	await wait(3.0)
	check(man.mode != 11 and not man.vis.downed, "and is on his feet again (mode %d)" % man.mode)
	U.place(man, Vector3(0.6, 0.02, -3.2))
	man._wince_t = 0.0
	man.cool = 60.0
	man.call("_set_mode", 2)
	combat.set("_swing_ms", -10000)
	combat.set("_wait", 0.0)
	player.attacked.emit()
	check(man._wince_t > 0.0, "a swing that is not for him still moves him out of its way")
	crowd.clear("")


## Two faults a tester filmed: the lens in a tree's head, and a brute standing inside the skater with a wall behind him.
func _test_spots() -> void:
	crowd.clear("")
	var park := Node3D.new()
	root.add_child(park)
	load("res://world/parks/furniture.gd") # its trunk is what the camera knows a tree by
	var trunk := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.22, 2.4, 0.22)
	shape.shape = box
	trunk.add_child(shape)
	park.add_child(trunk)
	trunk.global_position = Vector3(40, 1.2, 0)
	var rig: Object = load("res://player/camera_rig.gd").new()
	var city_was: Node3D = g.city
	g.city = park
	var head := Vector3(40, 2.75, 0)
	check(rig._leaves(head + Vector3(0.3, 0, 0), Vector3(40, 1, -6)), "the lens in a tree's head is in the leaves")
	check(rig._leaves(Vector3(40, 3.6, 4), Vector3(40, 1.6, -3)), "and so is he, looked at through it")
	check(not rig._leaves(Vector3(44, 3, 4), Vector3(44, 1, -4)), "beside the tree nothing is in the way")
	g.city = city_was
	rig.free()
	park.free()

	var wall := StaticBody3D.new()
	var side := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(8, 3, 0.4)
	side.shape = slab
	wall.add_child(side)
	root.add_child(wall)
	wall.global_position = Vector3(60, 1.5, -1.0) # its face at -0.8
	player.global_position = Vector3(60, 0, 0.3)
	player.velocity = Vector3.ZERO
	var brute: Node3D = crowd.spawn("thug", Vector3(60.05, 0.02, -0.25), {"tag": "w", "variant": "brute"})
	brute.cool = 60.0
	await wait(0.1)
	brute.call("_set_mode", 2)
	await wait(1.0)
	var off: float = Vector2(brute.global_position.x - 60.0, brute.global_position.z - 0.3).length()
	check(off > 0.9, "with a wall behind him a brute still gets out of the skater (%.2f m)" % off)
	player.global_position = Vector3.ZERO
	crowd.clear("")
	wall.queue_free()
