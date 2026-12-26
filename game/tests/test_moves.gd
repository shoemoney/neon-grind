extends SceneTree
## godot --headless --path game --script res://tests/test_moves.gd
## Bought motion for everybody who is not skating (player/moves.gd). Without the bought files only the fallback is tested.

const STEP := 1.0 / 60.0
const KINDS := ["brawler", "brute", "gunner", "ped2", "ped11", "ped13"]
## the audience (tools/moves_import.py): [id, loops, sits]
const FANS := [["fan_sit", true, true], ["fan_tight", true, true], ["fan_cheer_a", false, true], ["fan_cheer_b", false, true],
	["fan_dance", false, true], ["fan_five", false, true], ["fan_shame", false, true], ["fan_upset", false, true],
	["fan_lose_a", false, true], ["fan_lose_b", false, true], ["bop_a", true, false], ["bop_b", true, false],
	["sway_a", true, false], ["sway_b", true, false], ["dj_scratch", true, false], ["dj_perk", true, false]]
var _failed := 0
var _checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("FAIL ", what)


func _person(kind: String, id: int, at: Transform3D = Transform3D.IDENTITY) -> Humanoid:
	var h := Humanoid.create(kind, id)
	root.add_child(h)
	h.set_process(false)
	h.transform = at
	for i in 10:
		h.advance(STEP)
	return h


func _run() -> void:
	_absent()
	_fights()
	_hands()
	if Moves.ready():
		_clips()
		_ends()
		_pairs()
		_bodies()
		_throne()
		_company()
		_audience()
		_cost()
	else:
		print("no bought moves here: fallback only")
	print("%d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)


## The public build: every call says no and nobody notices.
func _absent() -> void:
	Moves.off = true
	var h := _person("ped", 1)
	var o := _person("ped2", 2)
	_check(not Moves.has("chat") and not Moves.play(h, "chat_a") and not Moves.pair(h, o, "chat"), "without the files nothing is played")
	_check(Moves.playing(h) == "" and h.current_action() == "", "and he goes on as he was")
	_check(not Moves.Throne.new(h).step(STEP, "ease") and not Moves.Throne.new(h).act("point"), "the throne says no as well")
	_check(not Moves.Company.new(h, o, false).step(5.0), "company says no as well")
	_check(Moves.spot("chat", Transform3D.IDENTITY).origin.distance_to(Vector3(0, 0, -1)) < 0.01, "a spot is a metre ahead, facing")
	Moves.stop(h)
	h.free()
	o.free()
	Moves.off = false


## Free fighting clips: in every build.
func _fights() -> void:
	Moves.off = true # they do not hang on the bought ones
	var least := {"bat": 4, "punch": 3, "kick": 1, "hit": 5, "fall": 3, "getup": 3, "feint": 2, "guard": 2, "shove": 1}
	for kind: String in least:
		_check(Moves.fights(kind).size() >= int(least[kind]), "%d of %s" % [Moves.fights(kind).size(), kind])
	for body: String in ["gunner", "brute"]:
		for id in Moves.fights():
			var info := Moves.blow(id)
			var c := Moves.clip(id, false)
			var h := _person(body, 4)
			_check(not c.is_empty() and Moves.fight(h, id) and Moves.playing(h) == id, id + " plays")
			if c.is_empty():
				continue
			var q: Array[Quaternion] = c.q
			var worst := 0.0
			for f in int(c.frames) - 1:
				for b in 17:
					worst = maxf(worst, q[f * 17 + b].angle_to(q[f * 17 + 17 + b]))
			# the fastest bone there is, a wrist with a pipe at 20 m/s, makes 60 degrees in a thirtieth of a second
			_check(rad_to_deg(worst) < 65.0, "%s turns a bone %.0f degrees in one frame" % [id, rad_to_deg(worst)])
			_check(float(info.at) <= Moves.length(id), id + " lands before it is over")
			var low := INF
			var slide := 0.0
			var was: Array[Vector3] = [Vector3.INF, Vector3.INF]
			var stood := [0, 0] # frames: a foot that has just come down, or is about to go, may still roll
			var last := [0.0, 0.0]
			for i in int(Moves.length(id) * 60.0) - 2:
				h.advance(STEP)
				for s in 2:
					var foot := h.bone_position("foot.L" if s == 0 else "foot.R")
					low = minf(low, foot.y - h.ankle_height())
					var down := foot.y - h.ankle_height() < 0.01
					stood[s] = int(stood[s]) + 1 if down else 0
					if int(stood[s]) > 4 and i > 12:
						slide = maxf(slide, last[s])
						last[s] = Vector2(foot.x - was[s].x, foot.z - was[s].z).length() * 60.0
					else:
						last[s] = 0.0
					was[s] = foot
			if not info.kind in ["fall", "getup"]:
				_check(low > -0.03, "%s, %s: a sole %.3f m under the floor" % [body, id, -low])
				_check(slide < 0.8, "%s, %s: a planted foot slides at %.2f m/s" % [body, id, slide])
			h.free()
	for id in Moves.fights():
		var info := Moves.blow(id)
		if not info.has("reach"):
			continue
		var h := _person("gunner", 6)
		var due := maxf(0.3, float(info.at) * 0.9)
		Moves.fight(h, id, due)
		for i in int(round(due * 60.0)):
			h.advance(STEP)
		_check(absf(h._clip_t - float(info.at)) < 0.03, "%s lands when it is told to: %.2f for %.2f" % [id, h._clip_t, info.at])
		_check(float(info.reach) > 0.55 and float(info.reach) < 1.7, "%s reaches %.2f m" % [id, info.reach])
		h.free()
	var man := _person("gunner", 7, Transform3D(Basis(Vector3.UP, 0.7), Vector3.ZERO))
	for way: Array in [[Vector3.BACK, "hit_front"], [Vector3.FORWARD, "hit_back"], [Vector3.RIGHT, "hit_left"], [Vector3.LEFT, "hit_right"]]:
		_check(Moves.struck(man, man.basis * (way[0] as Vector3)) and Moves.playing(man) == way[1], "struck: " + str(way[1]))
	_check(Moves.struck(man, man.basis.z, true) and Moves.playing(man) == "hit_belly", "struck low")
	man.free()
	Moves.off = false


func _clips() -> void:
	_check(Moves.ids().size() >= 30, "%d clips" % Moves.ids().size())
	for id in Moves.ids():
		var c := Moves.clip(id, false)
		_check(not c.is_empty(), id + " loads")
		if c.is_empty():
			continue
		var q: Array[Quaternion] = c.q
		var hips: PackedVector3Array = c.hips
		var n: int = c.frames
		var worst := 0.0
		var hop := 0.0
		for f in (n if c.loop else n - 1):
			var g := (f + 1) % n
			for b in 17:
				worst = maxf(worst, q[f * 17 + b].angle_to(q[g * 17 + b]))
			hop = maxf(hop, hips[f].distance_to(hips[g]))
		# a wrist that turns over in a fist pump makes 40 degrees in a thirtieth of a second, in the take itself
		# fights of two (ai/duet.gd) are held to what the free fights are held to, and their travel is the point of them
		var duet := str(Moves.about(id).get("kind", "")) == "duet"
		_check(rad_to_deg(worst) < (65.0 if duet else 45.0), "%s turns a bone %.0f degrees in one frame" % [id, rad_to_deg(worst)])
		_check(hop < (0.2 if duet else 0.12), "%s: the hips jump %.2f m in one frame" % [id, hop])
		if not c.loop and not bool(Moves._index[id].hold) and not duet:
			_check(Vector2(hips[0].x - hips[n - 1].x, hips[0].z - hips[n - 1].z).length() < 0.2, id + " ends where it began")
		var broad := Moves.clip(id, true)
		_check(broad.frames == n, id + " has as many frames for a broad body")


## Everything that has to end a move does.
func _ends() -> void:
	var h := _person("brawler", 3)
	_check(Moves.play(h, "argue_a") and Moves.playing(h) == "argue_a", "plays")
	h.play_action("hit")
	_check(Moves.playing(h) == "" and h.current_action() == "hit", "a blow ends it in the same frame")
	for i in 90:
		h.advance(STEP)
	Moves.play(h, "watch_a")
	for i in 30:
		h.locomotion(1.4, STEP)
		h.advance(STEP)
	_check(Moves.playing(h) == "", "walking off ends it")
	Moves.play(h, "laugh_walk_a")
	for i in 60:
		h.locomotion(1.4, STEP)
		h.advance(STEP)
	_check(Moves.playing(h) == "laugh_walk_a", "talk over a walk goes on")
	Moves.stop(h)
	_check(Moves.playing(h) == "", "stop")
	Moves.play(h, "story_a")
	for i in int(Moves.length("story_a") * 60.0) + 5:
		h.advance(STEP)
	_check(Moves.playing(h) == "" and h.current_action() == "", "a single move ends by itself")
	Moves.play(h, "chat_a", {"times": 1, "at": 0.0})
	for i in int(Moves.length("chat_a") * 60.0) + 5:
		h.advance(STEP)
	_check(Moves.playing(h) == "", "a loop asked for once ends after once")
	Moves.play(h, "argue_a")
	h.ragdoll_launch(Vector3(0, 5, 4))
	_check(Moves.playing(h) == "", "being thrown ends it")
	_check(not Moves.play(h, "argue_a"), "nobody talks in flight")
	h.free()
	var hero := Humanoid.create("hero")
	root.add_child(hero)
	_check(not Moves.play(hero, "argue_a"), "never the hero")
	hero.free()


func _bone(h: Humanoid, bone: String) -> Vector3:
	return h.global_transform * h.bone_position(bone)


func _pairs() -> void:
	for id: String in ["shake", "greet", "hug", "chat", "phone", "argue", "allgood", "pat", "watch", "story", "annoyed", "wow", "roar", "ouch", "beaten"]:
		var a := _person("ped2", 2)
		var b := _person("ped12", 4, Moves.spot(id, Transform3D.IDENTITY))
		_check(Moves.pair(a, b, id, {"at": 0.0}) and Moves.playing(b) == id + "_b", id + " takes both")
		_check(Moves.gap(id, a, b) < 0.01, id + ": he stands where he should")
		var hands := INF
		var trunks := INF
		var heads := INF
		for i in int(Moves.length(id) * 60.0):
			a.advance(STEP)
			b.advance(STEP)
			if i < 20:
				continue
			hands = minf(hands, _bone(a, "hand.R").distance_to(_bone(b, "hand.R")))
			trunks = minf(trunks, _bone(a, "chest").distance_to(_bone(b, "chest")))
			heads = minf(heads, _bone(a, "head").distance_to(_bone(b, "head")))
		_check(is_equal_approx(a._clip_t, b._clip_t) or a._action == "", id + ": one clock for both")
		if id in ["shake", "greet"]:
			_check(hands < 0.2, "%s: the hands come within %.2f m" % [id, hands])
		_check(trunks > 0.3, "%s: chests %.2f m apart at the nearest" % [id, trunks])
		_check(heads > 0.2, "%s: heads %.2f m apart at the nearest" % [id, heads])
		a.free()
		b.free()


## On the smallest and the biggest: soles on the floor, planted feet stay put, hands outside the trunk.
func _bodies() -> void:
	for kind: String in KINDS:
		var h := _person(kind, 5)
		var fit: Dictionary = Outfit.fit(h.model_kind).get("torso", {})
		for id: String in ["argue_a", "story_b", "allgood_a", "chat_a", "watch_b", "roar_b", "ouch_a"]:
			Moves.play(h, id, {"at": 0.0})
			var low := INF
			var slide := 0.0
			var inside := 0
			var frames := int(Moves.length(id) * 60.0) - 2
			var was: Array[Vector3] = [Vector3.INF, Vector3.INF]
			for i in frames:
				h.advance(STEP)
				if i < 12:
					continue
				for s in 2:
					var foot := h.bone_position("foot.L" if s == 0 else "foot.R")
					low = minf(low, foot.y - h.ankle_height())
					if foot.y - h.ankle_height() < 0.01 and was[s].is_finite():
						slide = maxf(slide, Vector2(foot.x - was[s].x, foot.z - was[s].z).length() * 60.0)
					was[s] = foot if foot.y - h.ankle_height() < 0.01 else Vector3.INF
					if not fit.is_empty():
						var hand := h._pos[7 if s == 0 else 13]
						var at := h._delta[2].inverse() * (hand - h._pos[1].lerp(h._pos[2], 0.5))
						var mid: Dictionary = fit.mid
						if absf(at.y) < 0.2 and pow(at.x / (float(mid.w) * 0.85), 2.0) + pow(at.z / (0.85 * float(mid.front if at.z < 0.0 else mid.back)), 2.0) < 1.0:
							inside += 1
			_check(low > -0.03, "%s, %s: a sole %.3f m under the floor" % [kind, id, -low])
			_check(slide < 0.6, "%s, %s: a planted foot slides at %.2f m/s" % [kind, id, slide])
			_check(inside < frames * 0.04, "%s, %s: a hand is inside the trunk in %d of %d frames" % [kind, id, inside, frames])
		h.free()


## What the audience holds: in every build, with or without the files.
func _hands() -> void:
	for name_ in Held.FAN_KINDS:
		_check(not name_ in Held.KINDS, name_ + " is not for the street")
		var h := _person("ped2", 3)
		var held := Held.give(h, name_)
		_check((held != null) == (Held.mesh(name_) != null), name_ + " is given exactly when it is there")
		if held != null:
			h.play_action("cheer")
			for i in 45:
				h.advance(STEP)
				held._process(STEP)
			_check(held._body.global_position.is_finite(), name_ + " is somewhere")
			if held._arm != null:
				_check(held._arm.weight > 0.9, "the megaphone goes up for a cheer")
				h.play_action("")
				h._end_action("")
				for i in 45:
					h.advance(STEP)
					held._process(STEP)
				_check(held._arm.weight < 0.1, "and down again")
		h.free()


func _audience() -> void:
	for fan: Array in FANS:
		var id: String = fan[0]
		var c := Moves.clip(id, false)
		_check(not c.is_empty(), id + " is there")
		if c.is_empty():
			continue
		var long := Moves.length(id)
		_check(bool(c.loop) == fan[1], id + ": loops as it should")
		if fan[1]:
			_check(long >= 2.0 and long <= 8.0, "%s: a loop of %.1f s" % [id, long])
			var q: Array[Quaternion] = c.q
			var seam := 0.0
			for b in 17:
				seam = maxf(seam, q[(int(c.frames) - 1) * 17 + b].angle_to(q[b]))
			_check(rad_to_deg(seam) < 20.0, "%s: the seam turns a bone %.0f degrees" % [id, rad_to_deg(seam)])
		else:
			_check(long >= 2.45 and long <= 5.05, "%s: a reaction of %.1f s" % [id, long])
		_check(bool(Moves._index[id].seat) == fan[2], id + ": sits as it should")
		if fan[2]: # on the clip's own body of 1.8 m, whose hips stand 0.866 m up: he begins on the chair
			var hips := 0.866 + (c.hips as PackedVector3Array)[0].y
			_check(hips > 0.42 and hips < 0.55, "%s begins with the hips %.2f m up" % [id, hips])
		for kind: String in ["ped2", "ped11", "ped13"]:
			var h := _person(kind, 5)
			Moves.play(h, id, {"at": 0.0, "blend": 0.01, "stay": true})
			var low := INF
			for i in int(long * 60.0) - 2:
				h.advance(STEP)
				for foot: String in ["foot.L", "foot.R"]:
					if i > 6:
						low = minf(low, h.bone_position(foot).y - h.ankle_height())
			_check(low > -0.06, "%s, %s: a sole %.3f m under the floor" % [kind, id, -low])
			h.free()


## Until he is through with a gesture.
func _settle(h: Humanoid, t: Moves.Throne) -> void:
	for i in 60 * 8:
		if Moves.playing(h) in Moves.Throne.WAYS.ease:
			return
		t.step(STEP, "ease")
		h.advance(STEP)


func _throne() -> void:
	var h := _person("boss", 7)
	var t := Moves.Throne.new(h)
	var ways: Dictionary = {}
	for i in 60 * 50:
		_check_once(t.step(STEP, "ease"), "he always sits")
		h.advance(STEP)
		ways[Moves.playing(h)] = true
	_check(ways.size() >= 6, "%d ways of sitting and gestures in 50 s" % ways.size())
	var hips := h.bone_position("hips").y
	_check(hips > 0.42 and hips < 0.6, "his hips are on the seat: %.2f" % hips)
	_settle(h, t)
	_check(not t.step(STEP, "eager") and Moves.playing(h) == "", "he takes aim the way seat.gd has it")
	_check(not t.act("mad"), "and no gesture gets in the way of it")
	_settle(h, t)
	_check(t.act("dismiss") and Moves.playing(h) == "sit_dismiss", "and waves him off")
	for i in 30:
		t.step(STEP, "ease")
		h.advance(STEP)
	_check(Moves.playing(h) == "sit_dismiss", "he finishes his gesture")
	for i in 60 * 6:
		t.step(STEP, "ease")
		h.advance(STEP)
	_settle(h, t)
	_check(Moves.playing(h) in Moves.Throne.WAYS.ease, "and sits back")
	h.play_action("voss_aim")
	_check(not t.step(STEP, "ease"), "the fight comes first")
	for action: String in ["voss_aim", "voss_point", "voss_laugh", "voss_beckon", "stagger", "swing_b"]: # and whatever these go over into
		h.play_action(action)
		for i in 240:
			t.step(STEP, "eager" if i < 60 else "ease")
			h.advance(STEP)
		_check(Moves.playing(h).begins_with("sit_"), "after %s he sits as he did" % action)
	t.leave()
	_check(Moves.playing(h) == "", "and he can leave it")
	h.free()


var _once: Dictionary = {}

func _check_once(ok: bool, what: String) -> void:
	if not _once.has(what) or not ok:
		_once[what] = true
		_check(ok, what)


func _company() -> void:
	for crew: bool in [true, false]:
		for beside: bool in [false, true]:
			var a := _person("ped5" if not crew else "brawler", 1)
			var b := _person("ped7" if not crew else "gunner", 2, Moves.spot("chat", Transform3D.IDENTITY))
			var c := Moves.Company.new(a, b, crew, beside)
			var busy := 0
			var said: Dictionary = {}
			for i in 60 * 40:
				if c.step(STEP):
					busy += 1
				said[Moves.playing(a)] = true
				a.advance(STEP)
				b.advance(STEP)
			_check(busy > 60 * 30, "they talk %d of 40 s" % (busy / 60))
			_check(said.size() >= (3 if not beside else 2), "and say %d things" % said.size())
			b.play_action("startle_hop")
			c.step(STEP)
			_check(Moves.playing(a) == "", "he does not go on talking to somebody who has jumped away")
			a.free()
			b.free()


## A move may not cost more than standing about does today.
func _cost() -> void:
	var crowd: Array[Humanoid] = []
	for i in 26:
		crowd.append(_person(Humanoid.STREET[i % Humanoid.STREET.size()], i))
	var spent := func() -> float:
		var best := INF
		for n in 6:
			var t := Time.get_ticks_usec()
			for f in 20:
				for h in crowd:
					h.advance(STEP)
			best = minf(best, (Time.get_ticks_usec() - t) / 20000.0)
		return best
	for i in 60:
		for h in crowd:
			h.advance(STEP)
	var before: float = spent.call()
	for i in 26:
		Moves.play(crowd[i], ["chat_a", "chat_b", "phone_a", "phone_b", "watch_a", "watch_b"][i % 6])
	var after: float = spent.call()
	print("COST 26 people: standing about %.2f ms a frame, in a move %.2f ms" % [before, after])
	_check(after < before + 0.2 or after < before * 1.25, "a move costs %.2f ms instead of %.2f" % [after, before])
	var t := Time.get_ticks_usec()
	Moves._clips.clear()
	Moves.clip("chat_a", false)
	print("COST reading one clip %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	for h in crowd:
		h.free()
