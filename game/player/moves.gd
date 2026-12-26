class_name Moves
extends RefCounted
## Bought captured motion for everybody who is not skating: talking, laughing, arguing, patting shoulders, watching, cheering,
## sitting on a throne. Made by tools/moves_import.py into assets/people_bought/moves/, which is not in the public repo.
## Without that folder every call here answers false and the caller does what he did before.
##
##   Moves.play(person, "sit_wide")                    alone; false when he cannot (no clip, on the floor, or no longer here)
##   Moves.pair(one, other, "chat")                    two on one clock; Moves.spot() says where the second one stands
##   Moves.stop(person)                                back to standing about
##   Moves.Throne.new(person).step(delta, "ease")      Voss sits by himself; .act("point") for what he does in between
##
## It hands Humanoid a clip in the form of its own ones, so a move costs what a captured action costs today, and a blow, a
## fall or any play_action() ends it at once. Walking off ends it too, except the moves that own the upper body only.
##
## Beside them lies captured fighting that everybody has, public build included (assets/mocap_free/, made by
## tools/moves_fight.py; swings with a pipe, punches, kicks, a shove, blows taken from five sides, falls, getting up, feints,
## guards). It does not depend on ready():
##   Moves.fights("bat")                               the clips of a kind: bat punch kick shove hit fall getup feint guard
##   Moves.blow("bat_over")                            what there is to know: "at" the second it lands, "reach" in metres from
##                                                     the middle of the man, "high", "way" the blow travels (x to his right,
##                                                     y up, -z ahead), "two" hands; falls: "at" on the floor, "lies" degrees
##   Moves.fight(person, "bat_over", 0.4)              strikes so that it lands 0.4 s from now
##   Moves.struck(person, way)                         takes a blow that travels along `way` (world)

## Fights of two (a punch and the fall it causes, throws, dodges, arrests) are clips "<name>_a" and "<name>_b" of kind
## "duet", played together by ai/duet.gd. Also on their own: riot shields, marches, a thrower's wind-up ("walk" clips say
## their "speed", throws the second they let go, "at").

const DIR := "res://assets/people_bought/moves/"
const FREE := "res://assets/mocap_free/"
const STEP := 1.0 / 30.0
const STRIDE := 71 ## 17 quaternions and the hips
const ARMS := [5, 6, 7, 11, 12, 13] ## the bones a broad body holds further out
const BROAD: PackedStringArray = ["brute", "brawler", "ped13", "ped5"]

static var _index: Dictionary = {}
static var _clips: Dictionary = {}
static var _read := false
static var off := false ## tests and comparisons: as if the folder were not there
static var _free: Dictionary = {}
static var _free_read := false


static func ready() -> bool:
	if not _read:
		_read = true
		_index = _list(DIR)
	return not _index.is_empty() and not off


static func _list(folder: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(folder + "index.json") if FileAccess.file_exists(folder + "index.json") else ""
	var data: Variant = JSON.parse_string(text) if not text.is_empty() else null
	return data if data is Dictionary else {}


static func _fights() -> Dictionary:
	if not _free_read:
		_free_read = true
		_free = _list(FREE)
	return _free


## What the index says of one clip, wherever it lies. {} when there is none.
static func _about(id: String) -> Dictionary:
	if _fights().has(id):
		return _free[id]
	return _index.get(id, {}) if ready() else {}


## A single move, or both halves of one for two.
static func has(id: String) -> bool:
	return ready() and (_index.has(id) or _index.has(id + "_a"))


static func ids() -> PackedStringArray:
	return PackedStringArray(_index.keys()) if ready() else PackedStringArray()


## What the index says of one clip ({} for none).
static func about(id: String) -> Dictionary:
	return _about(id)


static func length(id: String) -> float:
	var info := _about(id)
	if info.is_empty():
		info = _about(id + "_a")
	return float(info.get("n", 0)) * STEP


## Read all of it while the loading screen is up, 8 ms of every frame: 45 clips take about a tenth of a second in all.
static func warm(parent: Node) -> void:
	var t := Time.get_ticks_usec()
	for id in ids() + PackedStringArray(_fights().keys()):
		clip(id, false)
		if Time.get_ticks_usec() - t > 8000:
			await parent.get_tree().process_frame
			t = Time.get_ticks_usec()


## The clip as Humanoid keeps its own (see Humanoid._baked). {} when there is none.
static func clip(id: String, broad: bool) -> Dictionary:
	var info := _about(id)
	if info.is_empty():
		return {}
	broad = broad and bool(info.wide)
	var key := id + ("+" if broad else "")
	if _clips.has(key):
		return _clips[key]
	var path := (FREE if _free.has(id) else DIR) + id + ".res"
	if not ResourceLoader.exists(path):
		return {}
	var frames := int(info.n)
	var q: Array[Quaternion] = []
	q.resize(frames * 17)
	var hips := PackedVector3Array()
	hips.resize(frames)
	var raw: PackedByteArray = load(path).get_meta("data")
	var stride := raw.size() / 2 / frames
	var span := float(info.get("span", 2.0)) / 32767.0 # metres the hips may be off: a man thrown across the floor goes further
	for f in frames:
		var o := f * stride * 2
		for b in 17:
			q[f * 17 + b] = _quat(raw, o + b * 8)
		hips[f] = Vector3(raw.decode_s16(o + 136), raw.decode_s16(o + 138), raw.decode_s16(o + 140)) * span
		if broad:
			for n in 6:
				q[f * 17 + int(ARMS[n])] = _quat(raw, o + STRIDE * 2 + n * 8)
	var loop := bool(info.loop)
	var made := {"id": id, "q": q, "hips": hips, "frames": frames, "length": frames * STEP if loop else (frames - 1) * STEP, "loop": loop,
		"events": {}, "rate": 30.0, "speed": 0.0, "cycles": 1, "period": frames * STEP, "zero": 0.0, "ground": float(info.at) if info.get("kind", "") == "fall" else 0.0, "onset": float(info.get("onset", 0.0)),
		"crooked": false, "strike": 0.0}
	_clips[key] = made
	return made


static func _quat(raw: PackedByteArray, at: int) -> Quaternion:
	return Quaternion(raw.decode_s16(at), raw.decode_s16(at + 2), raw.decode_s16(at + 4), raw.decode_s16(at + 6)).normalized()


## `opts`: "blend" seconds, "at" second to begin with (loops begin anywhere unless told), "rate", "times" of a loop (0 for ever),
## "stay" true: walking does not end it, "hero" true: the hero too, when nobody is riding him.
static func play(who: Node, id: String, opts: Dictionary = {}) -> bool:
	var h := who as Humanoid
	if h == null or h.manual or h.kind == "hero" and not opts.get("hero", false) or h.skeleton == null or h.downed or h.ragdolling:
		return false
	var made := clip(id, h.model_kind in BROAD)
	if made.is_empty():
		return false
	var info := _about(id)
	var loop: bool = made.loop
	var rate: float = opts.get("rate", 1.0)
	var long := float(made.length) / rate
	var times := int(opts.get("times", 0))
	var spec := {"move": id, "loop": loop and times == 0, "hold": info.hold, "idle": not opts.get("stay", false) and not info.upper,
		"overlay": info.upper, "plant": not info.seat, "dur": long * maxi(times, 1)}
	h._begin("move_" + id, spec, {})
	h._clip = made
	h._clip_t = float(opts.get("at", fposmod(h._seed * 0.77, float(made.length)) if loop else 0.0))
	h._rate = rate
	h.set("blend_s", float(opts.get("blend", 0.4)))
	return true


## The move he is in, "" for none. Anything else he was told to do since, or a blow, has ended it.
static func playing(who: Node) -> String:
	var h := who as Humanoid
	return str(h._spec.get("move", "")) if h and h._action != "" else ""


static func stop(who: Node, blend: float = 0.35) -> void:
	if playing(who) != "":
		var h := who as Humanoid
		h.set("blend_s", blend)
		h._end_action("")


# ---------------------------------------------------------------- fighting

static func fights(kind: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in _fights():
		if kind == "" or _free[id].kind == kind:
			out.append(id)
	return out


static func blow(id: String) -> Dictionary:
	return _fights().get(id, {})


## One of them, now. With `lands` it touches that many seconds from now: what does not fit in is left out at the front, and
## when there is time to spare he takes it, up to a third slower. His legs walk on while he moves (not in a kick or a fall).
static func fight(who: Node, id: String, lands: float = -1.0, opts: Dictionary = {}) -> bool:
	var info := blow(id)
	if info.is_empty():
		return false
	var at := float(info.at)
	var rate: float = opts.get("rate", 1.0)
	if lands >= 0.0:
		rate = clampf(at / maxf(lands, 0.05), 0.75, 1.2)
	var o := {"at": maxf(0.0, at - lands * rate) if lands >= 0.0 else 0.0, "rate": rate, "stay": true, "blend": 0.12 if info.kind != "guard" else 0.25}
	o.merge(opts, true)
	if not play(who, id, o):
		return false
	var h := who as Humanoid
	if not info.kind in ["kick", "fall", "getup"]:
		h._spec.upper = true
		h._spec.turns = true
	if info.kind in ["fall", "getup"]:
		h._spec.plant = false
		h._spec.rests = true
	return true


## Takes a blow that travels along `way` (world): the side it comes from decides, `low` is one into the belly.
static func struck(who: Node, way: Vector3, low: bool = false) -> bool:
	var h := who as Humanoid
	if h == null or way.length_squared() < 0.0001:
		return false
	var local := h.global_basis.inverse() * way.normalized()
	var id := "hit_belly" if low else "hit_front"
	if absf(local.x) > absf(local.z):
		id = "hit_left" if local.x > 0.0 else "hit_right"
	elif local.z < 0.0:
		id = "hit_back"
	return fight(who, id, -1.0, {"blend": 0.06})


# ---------------------------------------------------------------- two of them

## Where the second one stands when the first stands at `first` (looking along -Z), for bodies of `size` times 1.8 m.
## The moves for two that watch something put the second beside the first; in all others they face each other.
static func spot(id: String, first: Transform3D, size: float = 1.0) -> Transform3D:
	var mate: Variant = (_index.get(id + "_a", {}) as Dictionary).get("mate") if ready() else null
	if not mate is Array:
		return first.translated_local(Vector3(0, 0, -1.0)).rotated_local(Vector3.UP, PI)
	return first * Transform3D(Basis(Vector3.UP, float(mate[2])), Vector3(float(mate[0]), 0, float(mate[1])) * size)


## How far `two` is from where he belongs, in metres; INF when he looks another way.
static func gap(id: String, one: Node3D, two: Node3D) -> float:
	var want := spot(id, one.global_transform.orthonormalized())
	if (-want.basis.z).dot(-two.global_basis.z.normalized()) < 0.8:
		return INF
	return Vector2(want.origin.x - two.global_position.x, want.origin.z - two.global_position.z).length()


## Both or neither. Nobody is moved: see spot().
static func pair(one: Node, two: Node, id: String, opts: Dictionary = {}) -> bool:
	if not has(id) or not can(one) or not can(two):
		return false
	var both := opts.duplicate()
	if not both.has("at") and bool((_index[id + "_a"] as Dictionary).loop):
		both.at = randf() * length(id)
	return play(one, id + "_a", both) and play(two, id + "_b", both)


static func can(who: Node) -> bool:
	var h := who as Humanoid
	return h != null and is_instance_valid(h) and not h.manual and h.skeleton != null and not h.downed and not h.ragdolling


# ---------------------------------------------------------------- company

## Two who stand about together, and what they say to each other: one move after the other, with a breath in between. Whoever
## leads calls step() every frame while both have nothing better to do. Dice of its own: talk never changes a fight.
class Company:
	const CREW := ["argue", "story", "allgood", "annoyed", "story", "pat"]
	const STREET := ["chat", "chat", "story", "chat", "shake"]
	const MEET := ["greet", "hug", "shake"] ## friends begin with one of these
	const BESIDE := ["phone"]
	var one: Humanoid
	var other: Humanoid
	var beside := false
	var close := true ## near enough to touch, and with free hands. Armed men keep their distance
	var _said := -1
	var _list: Array
	var _wait := 0.0
	var _dice := RandomNumberGenerator.new()

	func _init(first: Humanoid, second: Humanoid, crew: bool, side_by_side: bool = false) -> void:
		one = first
		other = second
		beside = side_by_side
		_list = BESIDE if side_by_side else (CREW if crew else STREET)
		_dice.seed = first._seed * 31 + second._seed
		_said = _dice.randi() % _list.size() if crew or side_by_side else -2

	func holds(who: Humanoid) -> bool:
		return who == one or who == other

	## True while they are in a move together.
	func step(delta: float) -> bool:
		if not is_instance_valid(one) or not is_instance_valid(other):
			return false
		var a := Moves.playing(one)
		var b := Moves.playing(other)
		if a != "" and b != "":
			return true
		if (a != "") != (b != ""): # one of them was called away: the other does not go on talking to himself
			Moves.stop(one if a != "" else other)
		_wait -= delta
		if _wait > 0.0:
			return false
		_wait = _dice.randf_range(0.15, 0.9)
		_said += 1
		var free := not one._holds[0] and one._brolly == null and other._brolly == null
		var next: String = _list[posmod(_said, _list.size())] if _said >= 0 else MEET[_dice.randi() % (MEET.size() if free else 1)]
		if next in ["hug", "pat", "allgood", "shake", "greet"] and not close:
			next = "story"
		if next in ["hug", "pat", "allgood"] and (not free or absf(one.height * one.scale.y - other.height * other.scale.y) > 0.2):
			next = "story"
		return Moves.pair(one, other, next, {"times": 2 if next == "chat" else (3 if next == "phone" else 0), "at": 0.0})


# ---------------------------------------------------------------- the throne

## Baron Voss at home: he changes the way he sits every few seconds and with his temper, and has his own dice, so that nothing
## in the fight depends on how he sits. step() every frame; it answers whether he sits by a captured move just now.
class Throne:
	const WAYS := {
		"ease": ["sit_wide", "sit_lounge", "sit_leg_up", "sit_spread", "sit_fist"], ## he has all night
		"sour": ["sit_fist", "sit_spread", "sit_wide"], ## it is not going his way
	}
	const ASIDES := {"ease": ["what", "punch"], "sour": ["what", "mad"]} ## what he throws in unasked between two ways of sitting
	const DEEDS := { ## the move, and the second it gets going
		"point": ["sit_point", 1.0], "punch": ["sit_punch", 0.35], "mad": ["sit_mad", 0.6], "pity": ["sit_pity", 0.7],
		"dismiss": ["sit_dismiss", 0.9], "what": ["sit_what", 0.35],
	}
	var who: Humanoid
	var _mood := ""
	var _left := 0.0 ## until he sits another way
	var _way := ""
	var _turn := -1
	var _aside := false
	var _busy := 0.0 ## for how long the fight has had his hands
	var _talk := 0
	var _dice := RandomNumberGenerator.new()

	func _init(person: Humanoid) -> void:
		who = person
		_dice.seed = 2089

	func step(delta: float, mood: String) -> bool:
		if not Moves.ready() or not is_instance_valid(who):
			return false
		var now := Moves.playing(who)
		if mood == "eager" or now == "" and not who.current_action() in ["", "voss_idle"]: # he shoots and throws as seat.gd has it
			if now.begins_with("sit_"):
				Moves.stop(who, 0.3)
			_busy += delta
			if _busy > 0.4 and "sits" in who and not who.get("sits").is_empty(): # seat.gd has all of him by now (boss.gd)
				who.set("sits", {})
				who._blend_next = true
			_left = 0.0
			return false
		_busy = 0.0
		_left -= delta
		if now.begins_with("sit_") and not who._spec.loop: # let him finish his gesture
			return true
		if mood != _mood or _left <= 0.0:
			if _left <= 0.0 or not _way in WAYS[mood]:
				_aside = not _aside
				_talk += int(_aside)
				if _aside and _way != "" and act(ASIDES[mood][_talk % ASIDES[mood].size()], 0.5): # and sits another way after it
					_mood = mood
					_left = 0.0
					return true
				var ways: Array = WAYS[mood]
				_turn += 1 + _dice.randi() % 2 # round the list, sometimes past one
				_way = ways[_turn % ways.size()]
				_left = _dice.randf_range(2.0, 3.4)
			_mood = mood
		var want := _way
		who.set("sits", Moves.clip(want, false)) # under whatever his arms are told to do
		return now == want or Moves.play(who, want, {"blend": 0.8 if now != "" else 0.1, "stay": true})

	## He gets up, or is thrown off.
	func leave() -> void:
		if is_instance_valid(who):
			who.set("sits", {})
			if Moves.playing(who).begins_with("sit_"):
				Moves.stop(who, 0.2)

	## One gesture in his seat: point, punch, mad, pity, dismiss, what. False: not without the bought moves.
	func act(deed: String, blend: float = 0.4) -> bool:
		return DEEDS.has(deed) and _busy == 0.0 and Moves.play(who, DEEDS[deed][0], {"blend": blend, "stay": true, "at": DEEDS[deed][1]})
