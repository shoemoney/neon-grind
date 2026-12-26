extends Node3D
## The live audience at the skate spots. One spot at a time: its people (fan.gd) arrive out of sight as the skater comes near,
## take up their places off every riding line, follow him with their eyes and grow louder with what he does. Crowd owns them
## like any pedestrian, so they dodge, run from a fight and count towards the number of people on the street.

const U := preload("ai_util.gd")
const FanT := preload("fan.gd")
const PedT := preload("ped.gd")
const GangsterT := preload("gangster.gd")
const Stand := preload("stand.gd")
const SparksT := preload("sparks.gd")

const STREET_KEEPS := 4 ## walkers who stay, however many watch
const FULL := 6 ## this many nearest the lens are drawn and moved in full
const CHEAP_FROM := 22.0 ## and so is anybody else this near: the rest cheaply
const NEAR := 60.0 ## the audience of the nearest spot gathers
const UNSEEN_FROM := 30.0 ## nearer than this only behind the camera
const GONE := 75.0 ## and goes home
const EARS := 35.0 ## what he does this near the spot moves them
const ROOM := 0.95 ## middle to middle: two who watch stand no closer than this
const ASIDE := 0.65 ## and this far to one side of him, as the riding line sees them
const NOISE: PackedStringArray = ["sticks", "stick"]
const LEAST := 6
const BIG := 3000 ## a banked combo from here on sets them off
const AT_ONCE := 3 ## people who change what they do in one frame
const DOZE_FROM := 8.0 ## a fan this far from the skater, calm and in his place, is stepped only
const DOZE := 4 ## every so many physics ticks: all he does there is breathe, and each step re-places the whole of him
## Who looks right on a folding chair (long coats stretch, and the seated takes are men's: dresses sit badly in them)
const SITTERS: PackedStringArray = ["ped20", "ped21", "ped22", "ped23", "ped24", "ped25", "ped28", "ped31", "ped33", "ped34", "ped36", "ped37"]
## Seated moves that take him up off the chair and set him down again: nothing else until they are through
const RISES: PackedStringArray = ["fan_cheer_a", "fan_cheer_b", "fan_dance", "fan_five", "fan_upset"]
const SHUN := 30.0 ## seconds before anybody gathers again where there was trouble

## Where they stand: [name, the way he rides past them, the level, posts]. A post is [x, z, chair, height if not the level];
## the ground there gives the exact height, and he who stands there faces the nearest point of the way. Two to four knots
## strung along the ride as a player skates it (tests/film_crowd_play.gd counts who is in his picture), off the way, the rails,
## ramps, take-offs, landings, roads and pavements (test_audience.gd). One of a knot's front people sits.
const SPOTS: Array = [
	["plaza", [Vector3(-0.1, 0.1, 36.9), Vector3(-0.7, 2.1, 26.3), Vector3(7.3, 1.1, 10.2), Vector3(8.7, 1.0, 2.8), Vector3(8.6, 1.0, -2.6), Vector3(6.5, 0.9, -9.4), Vector3(-9.7, -0.5, -32.8), Vector3(-10.4, 2.1, -45.3), Vector3(-12.9, 0.7, -46.4), Vector3(-23.0, 2.5, -46.4), Vector3(-50.0, 4.7, -37.0)], 0.15, [
		[-23.05, -54.25, false, 3.400, 4.7124, true], [-23.38, -56.63, false, 3.400, 4.7124], [-23.05, -59.01, false, 3.400, 4.7124, true], [-24.49, -53.62, false, 3.850, 4.7124],
		[-24.60, -56.00, false, 3.850, 4.7124],
		[-18.56, -34.09, false, 3.550, 3.9270, true], [-16.04, -36.61, false, 3.550, 3.9270, true], [-20.03, -34.66, false, 4.000, 3.9270], [-17.66, -37.34, false, 4.000, 3.9270],
		[-4.53, 18.45, true, 0.15], [-2.93, 19.25, false, 0.15], [-2.13, 20.05, false, 0.15], [-6.13, 18.45, false, 0.15],
		[-9.33, -4.75, true, 0.15], [-10.13, -5.55, false, 0.15], [-8.53, -5.55, false, 0.15]]],
	["cut", [Vector3(-110.6, 0.1, 15.9), Vector3(-134.8, -4.9, 11.6), Vector3(-139.0, -0.7, 10.1), Vector3(-138.9, -0.9, 4.2), Vector3(-128.1, -5.0, -0.2), Vector3(-113.6, -4.4, -12.8), Vector3(-111.2, -1.4, -15.9), Vector3(-111.3, -1.7, -25.1), Vector3(-119.7, -4.9, -30.8), Vector3(-123.2, -3.7, -32.0), Vector3(-138.9, -0.8, -32.2), Vector3(-126.3, -5.0, -46.8), Vector3(-121.6, -5.0, -58.1)], 2.0, [
		[-106.7, -38.45, false, 2.8], [-105.9, -38.45, false, 2.8], [-106.7, -37.55, true, 2.8], [-105.9, -37.55, false, 2.8],
		[-143.1, 9.55, false, 0.6], [-142.3, 9.55, true, 0.6], [-143.1, 10.45, false, 0.6],
		[-145.2, -34.45, false], [-144.4, -34.45, true], [-145.2, -33.55, false]]],
	["mega", [Vector3(149.9, 16.0, -84.0), Vector3(89.9, 0.2, -84.1), Vector3(84.3, 0.9, -85.7), Vector3(81.9, 3.6, -89.3), Vector3(82.3, 5.1, -116.2), Vector3(87.8, 3.1, -119.7), Vector3(92.3, 3.3, -114.5), Vector3(98.3, 3.1, -114.4), Vector3(100.0, 3.7, -113.6), Vector3(99.8, 1.4, -105.3)], 0.15, [
		[81.44, -120.09, false, 8.600, 3.9270, true], [82.88, -122.01, false, 8.600, 3.9270], [84.80, -123.46, false, 8.600, 3.9270, true], [79.97, -120.66, false, 9.050, 3.9270],
		[81.58, -122.42, false, 9.050, 3.9270],
		[70.09, -71.64, true, 0.15], [70.89, -72.44, false, 0.15], [70.09, -70.84, false, 0.15],
		[100.49, -92.10, true, 0.15], [101.29, -91.30, false, 0.15], [98.89, -92.10, false, 0.15],
		[98.89, -124.90, true, 6.00], [98.89, -125.70, false, 6.00], [99.69, -124.90, false, 6.00]]],
	["arena", [Vector3(97.7, 0.1, -97.0), Vector3(95.2, 1.1, -102.5), Vector3(96.0, 0.8, -103.4), Vector3(95.8, 6.0, -122.7), Vector3(93.8, 6.0, -124.6), Vector3(87.4, 6.0, -127.8), Vector3(64.4, 0.0, -155.4), Vector3(63.9, 0.0, -159.3), Vector3(64.9, -0.0, -161.1), Vector3(67.5, 0.2, -162.4), Vector3(70.9, 0.1, -161.2), Vector3(75.6, 1.9, -155.7), Vector3(73.1, 2.3, -150.6), Vector3(73.2, 2.1, -138.4)], 6.0, [
		[69.25, -165.05, false, 2.750, 3.1416, true], [72.31, -165.38, false, 2.750, 3.1416], [75.37, -165.05, false, 2.750, 3.1416, true], [68.44, -166.49, false, 3.200, 3.1416],
		[71.50, -166.60, false, 3.200, 3.1416], [74.56, -166.73, false, 3.200, 3.1416],
		[83.73, -146.92, false, 9.400, 2.3562, true], [86.13, -144.99, false, 9.400, 2.3562], [88.07, -142.60, false, 9.400, 2.3562, true], [84.18, -148.51, false, 9.850, 2.3562],
		[86.42, -146.42, false, 9.850, 2.3562],
		[99.87, -124.47, true, 6.00], [101.47, -124.47, true, 6.00], [100.67, -125.27, false, 6.00]]],
	["neon", [Vector3(-5.0, 0.1, -156.4), Vector3(-5.0, 0.2, -87.9), Vector3(-7.6, 0.2, -82.2), Vector3(-9.7, 0.2, -94.4), Vector3(-6.3, 0.8, -94.1)], 0.15, [
		[-12.5, -106.45, false, 6.00], [-12.5, -100.85, true, 6.00], [-12.5, -100.05, false, 6.00], [-12.5, -96.05, false, 6.00],
		[-10.9, -120.05, false, 6.00], [-10.1, -119.25, true, 6.00], [-9.3, -120.05, false, 6.00],
		[-6.1, -76.05, false], [-6.1, -76.85, true], [-6.1, -74.45, false]]],
]
## The Cut has no ground from which the drain can be seen: three timber stands behind its rim. [x, z, wide, deep, up]
## The crowd's own stands (stand.gd), where the camera looks on the way past: [x, ground, z, yaw, deck height, width]
const CREW: Array = [[-24.00, 0.00, -56.00, 1.5708, 3.4, 7.0], [-18.00, 0.15, -36.00, 0.7854, 3.4, 7.0], [82.00, 6.00, -122.00, 0.7854, 2.6, 7.0], [71.50, 0.15, -166.00, 0.0000, 2.6, 9.0], [86.00, 6.00, -146.00, -0.7854, 3.4, 9.0]]
const STANDS: Array = [[-106.3, -38.0, 5.0, 5.2, 2.8], [-142.7, 10.0, 5.0, 5.2, 0.6], [-144.8, -34.0, 5.0, 5.2, 2.0]] ## the first one stands over the pavement, walkers pass under it

## What there is to do in each temper, in the chair and on the feet. A name that is one of the bought moves is played as one,
## any other as an action everybody has; a move that is not there is left out.
const SIT := {
	"low": ["fan_sit", "sit_elbows", "sit_lounge", "sit_leg_up", "sit_wide"],
	"mid": ["fan_sit", "sit_elbows", "sit_point", "sit_spread", "fan_tight"],
	"high": ["fan_cheer_a", "fan_cheer_b"], # not fan_dance: it jumps, and a seated man comes down with both feet in the air
	"tense": ["fan_tight", "sit_fist", "sit_elbows", "sit_spread"],
}
const STAND := {
	"low": ["idle_phone", "crossed", "talk", "drink", "chat_a", "chat_b", "laugh", "", "", "", ""],
	"mid": ["film", "point", "bop_a", "bop_b", "sway_a", "sway_b", "watch_a", "watch_b", "laugh", "wave", "", ""],
	"high": ["roar_a", "cheer", "wave", "wow_b", "dance", "roar_b", "bop_a", "bop_b", "point"],
	"tense": ["watch_a", "crossed", "watch_b", "film", "", "", ""],
}
## And what he says to the news: the first choices in the chair and standing. A small bank is clapped (_applaud), and so is
## getting up again by whoever has his hands free.
const NEWS := {
	"erupt": [["fan_cheer_a", "fan_cheer_b"], ["roar_a", "cheer", "roar_b", "wow_a", "wave", "wow_b", "dance"]],
	"up": [["sit_point", "fan_cheer_a"], ["cheer", "wave", "point", "wow_a"]], # for who has something in his hands: the rest clap
	"wince": [["sit_pity", "sit_fist"], ["ouch_a", "ouch_b", "flinch"]],
	"hands": [["fan_upset", "fan_shame", "sit_mad"], ["fan_upset", "ouch_b", "startle_clutch"]],
	"groan": [["fan_lose_a", "fan_lose_b", "fan_shame", "sit_dismiss"], ["ouch_a", "crossed", "ouch_b", "annoyed_b"]],
}

var enabled := true
var spot := -1 ## index into SPOTS while there is an audience, -1 otherwise
var mood := 0.0 ## 0 sits and chats .. 1 on their feet
var fans: Array[Node3D] = []
var wanted := 0 ## how many this audience is: the street has that many walkers fewer
var clock := 0.0
var _crowd: Node3D
var _moves: Dictionary = {}
var _chairs: Dictionary = {} ## fan -> the chair under him: it comes and goes with him
var _chair: Mesh ## null: no seats tonight, everybody stands
var _queue: Array[Dictionary] = [] ## {at, fan, news} or {at, fan, mate}: who has something coming, and when
var _look_t := 0.0
var _tense_until := 0.0
var _mult := 1
var _fallen := -1.0 ## clock at which the skater came off, until he is up again
var _quiet_until := 0.0 ## no voices before
var _shunned: Dictionary = {} ## spot -> clock
var _folded: Array[Node3D] = [] ## the stands that are away while Voss is fought
var _scattered := -1.0 ## clock at which they ran for it, -1 while they are here
var _sparks: MultiMeshInstance3D ## the lights they hold up, a child of the crowd so that our own children stay the chairs
var _wave := -1.0 ## clock at which a wave started
var _burst := 0.0 ## until this clock every light is up
var _glow: Shader
var _dice := RandomNumberGenerator.new()
var _tick := 0
var doze := true ## off only to measure what it saves (tests/perf_ab.gd)
var _last := Vector3.INF ## where he was a frame ago
var _cut := true ## he was put somewhere (the start, a mission, fast travel): all he sees is new, so they may simply be there


func setup(crowd: Node3D) -> void:
	_crowd = crowd
	_dice.seed = 411
	G.trick_landed.connect(_on_trick)
	G.combo_updated.connect(_on_combo_updated)
	G.combo_banked.connect(_on_banked)
	G.combo_lost.connect(_on_lost)
	G.bailed.connect(_on_bail)
	G.air_ended.connect(_on_air)
	G.grind_started.connect(_on_grind)
	_build_stands(crowd)
	for st: Array in CREW:
		Stand.build(crowd, st)
	_sparks = SparksT.new()
	crowd.add_child(_sparks)


static func _build_stands(parent: Node) -> void:
	var timber := StandardMaterial3D.new()
	timber.albedo_color = Color(0.30, 0.21, 0.13)
	timber.roughness = 0.8
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.11, 0.12, 0.14)
	steel.metallic = 0.6
	steel.roughness = 0.5
	for st: Array in STANDS:
		var body := StaticBody3D.new()
		body.name = "Stand"
		body.position = Vector3(st[0], 0.15, st[1])
		parent.add_child(body)
		var w: float = st[2]
		var d: float = st[3]
		var up: float = float(st[4]) - 0.15 # the level is the top of the boards
		var add := func(size: Vector3, at: Vector3, mat: Material, solid: bool) -> void:
			Stand._box(body, size, at, mat, solid)
		add.call(Vector3(w, 0.16, d), Vector3(0, up - 0.08, 0), timber, true)
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, -0.167, 0.167, 0.5]:
				add.call(Vector3(0.09, up, 0.09), Vector3(x * (w - 0.1), up * 0.5, z * (d - 0.1)), steel, true)
				add.call(Vector3(0.05, 1.0, 0.05), Vector3(x * (w - 0.1), up + 0.5, z * (d - 0.1)), steel, false)
			add.call(Vector3(0.06, 0.06, d), Vector3(x * (w - 0.1), up + 1.0, 0), steel, false)
			add.call(Vector3(0.05, 0.05, d), Vector3(x * (w - 0.1), up * 0.5, 0), steel, false)
		for z: float in [-0.5, 0.5]:
			add.call(Vector3(w, 0.06, 0.06), Vector3(0, up + 1.0, z * (d - 0.1)), steel, false)
		Stand._merge(body)


static func post_at(i: int, p: Array) -> Vector3:
	return Vector3(p[0], float(p[3]) if p.size() > 3 else float(SPOTS[i][2]), p[1])


## The nearest point of the way he rides past spot `i`.
static func way(i: int, from: Vector3) -> Vector3:
	var line: Array = SPOTS[i][1]
	var best := Vector3.INF
	for k in line.size() - 1:
		var at := Geometry3D.get_closest_point_to_segment(from, line[k], line[k + 1])
		if from.distance_squared_to(at) < from.distance_squared_to(best):
			best = at
	return best


## The middle of all of them.
static func centre(i: int) -> Vector3:
	var sum := Vector3.ZERO
	var posts: Array = SPOTS[i][3]
	for p: Array in posts:
		sum += post_at(i, p)
	return sum / posts.size()


## The middle of each knot of that spot.
static func knots(i: int) -> Array[Vector3]:
	var found: Array = [] ## [sum, how many]
	for p: Array in SPOTS[i][3]:
		var at := post_at(i, p)
		var k := 0
		while k < found.size() and (found[k][0] / found[k][1]).distance_to(at) > 8.0:
			k += 1
		if k == found.size():
			found.append([Vector3.ZERO, 0])
		found[k] = [found[k][0] + at, found[k][1] + 1]
	var out: Array[Vector3] = []
	for f: Array in found:
		out.append(f[0] / f[1])
	return out


## The knot of spot `i` nearest to `from`.
static func nearest(i: int, from: Vector3) -> Vector3:
	var best := Vector3.INF
	for k in knots(i):
		if from.distance_squared_to(k) < from.distance_squared_to(best):
			best = k
	return best


## How far the nearest of them is from there.
static func gap(i: int, from: Vector3) -> float:
	return from.distance_to(nearest(i, from))


## The calm ones further off take their steps here, a quarter as often. Anything at all, a knock, a fright, the skater
## coming by, and he is back on every tick before it shows.
func _physics_process(delta: float) -> void:
	_tick += 1
	var p := U.player_pos()
	for k in fans.size():
		var f := fans[k] as FanT
		if f == null:
			continue
		var calm := doze and f.alive and f.mode == FanT.WALK and f.knock.length_squared() < 0.0001 and f.turn_left <= 0.0 \
				and f.global_position.distance_squared_to(p) > DOZE_FROM * DOZE_FROM and f.global_position.distance_squared_to(f.post) < 0.64
		if f.is_physics_processing() == calm:
			f.set_physics_process(not calm)
		if calm and (_tick + k) % DOZE == 0:
			f.step(delta * DOZE)
	if _tick % 6 == 0:
		_space_out(6.0 * delta)


## Nobody stands in anybody: whoever is on his feet moves off the one beside him, seated or not, fan or passer-by.
func _space_out(delta: float) -> void:
	if fans.is_empty():
		return
	var near: Array = (_crowd.get("actors") as Array).filter(func(a: Node3D) -> bool:
		return a.get("alive") and a is PedT and a.global_position.distance_squared_to(fans[0].global_position) < 8100.0)
	for f in fans:
		if not is_instance_valid(f) or f.get("seated") or f.get("mode") != FanT.WALK:
			continue
		var push := Vector3.ZERO
		var crowded := false
		for o: Node3D in near:
			var gap := f.global_position - o.global_position
			if o == f or absf(gap.y) > 1.2:
				continue
			gap.y = 0.0
			var d := gap.length()
			crowded = crowded or d < ROOM + 0.1
			if d < ROOM:
				var out := gap / d if d > 0.02 else Vector3.RIGHT.rotated(Vector3.UP, f.get_instance_id() % 7)
				var theirs: bool = o is FanT and not o.get("seated") and o.get("mode") == FanT.WALK
				push += out * (ROOM - d) * (0.5 if theirs else 1.0)
			elif d < 1.8 and o is FanT: # and seen from the riding line they stand side by side, not one before the other
				var front := (way(spot, o.global_position) - o.global_position) * Vector3(1, 0, 1)
				front = front.normalized()
				var across := gap - front * gap.dot(front)
				if across.length() < ASIDE:
					var to := across.normalized() if across.length() > 0.05 else front.cross(Vector3.UP)
					push += to * (ASIDE - across.length())
					crowded = true
		var room: Vector3 = f.get("room")
		if push != Vector3.ZERO:
			room = (room + push.limit_length(0.8 * delta)).limit_length(0.62)
		elif not crowded:
			room = room.move_toward(Vector3.ZERO, 0.15 * delta)
		f.set("room", room)

func _process(delta: float) -> void:
	clock += delta
	if is_instance_valid(G.player):
		var at := U.player_pos()
		if _last.is_finite() and at.distance_to(_last) > 8.0:
			_cut = true
			_look_t = 0.0
		_last = at
	_show_chairs()
	_light_up()
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = 0.4
		_make_room()
		_keep()
	if spot < 0 or _scattered >= 0.0:
		return
	_feel(delta)
	_direct()


## Nobody watches him fight Voss: the stands round that ring are gone for as long as it lasts, or their decks and legs
## stand between the lens and the two of them. They come back when nobody is looking.
func _make_room() -> void:
	var voss: Node3D = _crowd.call("boss")
	if voss and voss.get("tag") != "warm":
		if _folded.is_empty():
			for st: Node3D in get_tree().get_nodes_in_group("crowd_stand"):
				if st.global_position.distance_to(voss.global_position) < 50.0:
					_folded.append(st)
					_put_up(st, false)
	elif not _folded.is_empty() and _folded.all(func(st: Node3D) -> bool: return _hidden(st.global_position + Vector3.UP * 3.0, 70.0)):
		for st in _folded:
			_put_up(st, true)
		_folded.clear()


static func _put_up(st: Node3D, up: bool) -> void:
	st.visible = up
	for shape: CollisionShape3D in st.find_children("*", "CollisionShape3D", true, false):
		shape.set_deferred("disabled", not up)


# ---------------------------------------------------------------- who is there

func _keep() -> void:
	if not enabled or not G.city is City or not is_instance_valid(G.player) or not _crowd.get("auto_populate"):
		_leave()
		return
	var p := U.player_pos()
	if spot >= 0:
		if fans.is_empty() and not (_crowd.get("_due") as Array).any(func(d: Dictionary) -> bool: return (d.opts as Dictionary).has("fan")):
			_leave() # somebody cleared the street (a mission does)
		elif gap(spot, p) > GONE:
			_leave()
		elif _scattered >= 0.0:
			if clock > _scattered + 5.0 and _all_unseen(): # seen running first, not switched off behind his back
				_leave()
		else:
			var threat: Variant = _trouble(spot)
			var other := _best(p)
			if threat != null:
				_scatter(threat)
			elif other >= 0 and other != spot and (_cut or gap(spot, p) > 26.0 and gap(other, p) + 8.0 < gap(spot, p) and _ahead(other, p) + 10.0 < _ahead(spot, p) and _all_unseen() and _unseen_posts(other)):
				_leave() # he has gone over to another lot
		if spot >= 0:
			_rank()
			_cut = false
			return
	var best := _best(p)
	if best >= 0 and (_cut or _unseen_posts(best)):
		_gather(best)
		_cut = false


func _best(p: Vector3) -> int:
	var best := -1
	var reach := 9999.0
	for i in SPOTS.size():
		var d := _ahead(i, p)
		if d < reach and gap(i, p) < NEAR and clock >= float(_shunned.get(i, 0.0)) and _trouble(i) == null:
			reach = d
			best = i
	return best


## How far spot `i` is for him who looks that way: what lies behind counts as further off than what he is coming to.
func _ahead(i: int, p: Vector3) -> float:
	var cam := get_viewport().get_camera_3d()
	var look := Vector3.ZERO if cam == null else -cam.global_basis.z
	var heading: Variant = G.player.get("heading") # just after he is put somewhere the camera has not turned yet
	if heading is Vector3:
		look = heading
	look.y = 0.0
	var total := 0.0
	var near := 9999.0
	var behind := 0
	var all := knots(i)
	for k in all:
		var to := (k - p) * Vector3(1, 0, 1)
		var d := to.length() if to.dot(look) > 0.0 else to.length() * 4.0 + 20.0
		behind += int(to.dot(look) <= 0.0)
		near = minf(near, d)
		if to.dot(look) > 0.0:
			total += maxf(0.0, 60.0 - d)
	return near - total * 0.5 + 40.0 * behind / maxf(all.size(), 1.0) # the lot with most of its knots in front of him


## The nearest to the lens in full, everybody behind them cheaply.
func _rank() -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else U.player_pos()
	var order: Array[Node3D] = fans.duplicate()
	order.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	for k in order.size():
		(order[k].get("vis") as Node3D).set("cheap", k >= FULL and order[k].global_position.distance_squared_to(eye) > CHEAP_FROM * CHEAP_FROM)


## Behind the camera, or so far off that nobody sees one more.
func _hidden(at: Vector3, far_enough: float) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return true
	return cam.global_position.distance_to(at) > far_enough or not cam.is_position_in_frustum(at + Vector3.UP)


## None of the places of spot `i` is in the picture close by: nobody would pop up before his eyes.
func _unseen_posts(i: int) -> bool:
	return (SPOTS[i][3] as Array).all(func(post: Array) -> bool: return _hidden(post_at(i, post), UNSEEN_FROM))


func _all_unseen() -> bool:
	for f in fans:
		if is_instance_valid(f) and not _hidden(f.global_position, 45.0):
			return false
	return true


## Why nobody would stand there just now: where the trouble is, or null.
func _trouble(i: int) -> Variant:
	var boss: Node3D = _crowd.call("boss")
	if boss and boss.get("tag") != "warm": # those are only being made ready behind the loading screen
		return boss.global_position
	if int(G.heat) >= 2: # Nova shoots from here on
		return U.player_pos()
	for a: Actor in _crowd.get("actors"):
		if a.alive and a is GangsterT and a.tag != "warm":
			var d := gap(i, a.global_position)
			if d < 30.0 or (d < 36.0 and (a as GangsterT).mode != GangsterT.IDLE) or a.tag == "mission" and d < 60.0:
				return a.global_position
	return null


## As many as the street can give up without anybody vanishing before his eyes.
func _gather(i: int) -> void:
	var posts: Array = SPOTS[i][3]
	var walkers: Array[PedT] = []
	var unseen: Array[PedT] = []
	for a: Actor in _crowd.get("actors"):
		if a is PedT and not (a as PedT).loiter:
			walkers.append(a as PedT)
			if _cut or _hidden(a.global_position, 45.0):
				unseen.append(a as PedT)
	var room: int = int(_crowd.call("walker_cap")) - walkers.size()
	for d: Dictionary in _crowd.get("_due"):
		if (d.opts as Dictionary).has("walk"):
			room -= 1
	var n := mini(posts.size(), room + unseen.size())
	n = mini(n, int(_crowd.call("walkers")) - STREET_KEEPS) # the pavement is never emptied for them
	if n < LEAST:
		return
	var at := centre(i)
	var from := U.player_pos() if _cut else at # put somewhere: the farthest go, the street round him stays
	unseen.sort_custom(func(a: PedT, b: PedT) -> bool: return (a.global_position.distance_squared_to(from) < b.global_position.distance_squared_to(from)) != _cut)
	for k in mini(n - room, unseen.size()):
		_crowd.call("notify_gone", unseen[k])
	spot = i
	wanted = n
	mood = 0.0
	_scattered = -1.0
	_mult = 1
	_fallen = -1.0
	_moves.clear()
	for id in Moves.ids():
		_moves[id] = true
	_chair = Held.mesh("chair") if _moves.has("fan_sit") or _moves.has("sit_elbows") else null
	for k in n:
		var post: Array = posts[k]
		var at_post := post_at(i, post) + Vector3.UP
		at_post.y = U.ground_y(self, at_post)
		var look := way(i, at_post)
		var yaw := (float(post[4]) if post.size() > 4 else atan2(at_post.x - look.x, at_post.z - look.z)) + _dice.randf_range(-0.2, 0.2)
		var sits: bool = post[2] and _chair != null
		_crowd.call("arrive", "ped" if k % 2 == 0 else "ped2", at_post, {"tag": "civ", "fan": self, "post": at_post, "yaw": yaw, "cluster": -1, "seat": sits})


## A fan has stepped into the world (fan.gd).
func join(fan: Node3D) -> void:
	fans.append(fan)
	_dress(fan)
	_deal_stance(fan)
	fan.tree_exiting.connect(fans.erase.bind(fan))
	var own: Vector3 = fan.get("post")
	for p: Array in SPOTS[spot][3]:
		if p.size() > 5 and Vector2(own.x - p[0], own.z - p[1]).length() < 0.05:
			fan.set("leans", true)
	var sits: bool = fan.get("seat")
	var standing := 0
	for f in fans:
		if not f.get("seat"):
			standing += 1
	if sits:
		_put_chair(fan)
		fan.set("seated", true)
		if fans.size() == 2:
			fan.call("carry", ["popcorn"])
	else: # a megaphone, two flags, a sign and a light, spread over the knots: most hands stay free to clap
		match standing:
			2: fan.call("carry", ["megaphone"])
			7: fan.call("carry", ["bigflag", "flag", "star"])
			11: fan.call("carry", ["sticks", "stick"])
			13: fan.call("carry", ["flag", "heart"])
	_settle(fan)
	fan.set("clip_left", _dice.randf_range(0.5, 4.0))


## A way to stand that nobody near him has, and of those the one the fewest have.
func _deal_stance(fan: Node3D) -> void:
	var vis := fan.get("vis") as Humanoid
	if vis == null:
		return
	var used: Array[float] = []
	used.resize(Humanoid.RESTS.size())
	used.fill(0.0)
	for f in fans:
		var other := f.get("vis") as Humanoid
		if f == fan or other == null or other.stand_as < 0:
			continue
		used[other.stand_as] += 100.0 if (f.get("post") as Vector3).distance_to(fan.get("post")) < 3.0 else 1.0
	var from := _dice.randi() % used.size()
	var best := from
	for k in used.size():
		var at := (from + k) % used.size()
		if used[at] < used[best]:
			best = at
	vis.stand_as = best


## Under him: his own place is the seat point, so the chair is a little behind it, turned about and as large as he is.
func _put_chair(fan: Node3D) -> void:
	var vis: Humanoid = fan.get("vis")
	var k := vis.height * vis.scale.y / 1.8
	var yaw: float = fan.get("spot_yaw")
	var c := MeshInstance3D.new()
	c.mesh = _chair
	c.visibility_range_end = 70.0
	c.transform = Transform3D(Basis(Vector3.UP, yaw + PI).scaled(Vector3.ONE * k), (fan.get("post") as Vector3) + Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.1) * k)
	add_child(c)
	_chairs[fan] = c
	fan.tree_exiting.connect(_take_chair.bind(fan))


## And gone with him: nobody leaves an empty one behind.
func _take_chair(fan: Variant) -> void:
	if _chairs.has(fan):
		var c: Node3D = _chairs[fan]
		_chairs.erase(fan)
		remove_child(c)
		c.queue_free()


## Seen only while he is, and at it: the lens too close to him, him too far off or shoved well away, and an empty chair would be
## left standing.
func _show_chairs() -> void:
	for f: Variant in _chairs:
		var vis: Node3D = f.get("vis")
		var c: Node3D = _chairs[f]
		c.visible = vis.visible and float(f.get("_fade")) < 0.5 and c.global_position.distance_squared_to(f.global_position) < 16.0


func _leave() -> void:
	if spot < 0:
		return
	var due: Array = _crowd.get("_due")
	for k in range(due.size() - 1, -1, -1):
		if (due[k].opts as Dictionary).has("fan"):
			due.remove_at(k)
	for f in fans.duplicate():
		if is_instance_valid(f):
			_crowd.call("notify_gone", f)
	fans.clear()
	for f: Variant in _chairs.keys():
		_take_chair(f)
	_queue.clear()
	_burst = 0.0
	_wave = -1.0
	spot = -1
	wanted = 0
	mood = 0.0


## A fight, shooting or the police: up and away, and the place stays empty for a while.
func _scatter(from: Vector3) -> void:
	_scattered = clock
	_queue.clear()
	_shunned[spot] = clock + SHUN
	for f in fans:
		f.call("flee", from)
		f.set("seat", false) # up and away: his chair goes with him, and he does not look for it again
		_take_chair(f)


# ---------------------------------------------------------------- what shows from afar

## Hands up and the lights in them: a few while it is calm, everybody on a big bank, one after the other along the row.
func _light_up() -> void:
	if spot < 0 or fans.is_empty():
		_sparks.multimesh.visible_instance_count = 0
		return
	var share := 1.0 if clock < _burst else (0.0 if _scattered >= 0.0 else 0.3 + 0.55 * mood)
	var n := 0
	for k in mini(fans.size(), SparksT.MOST):
		var f := fans[k]
		var vis := f.get("vis") as Humanoid
		if vis == null or not f.call("at_ease"):
			if vis:
				vis.hands_up = 0
				vis.drum = 0
			continue
		var noise: String = f.call("holds")
		vis.drum = 0 if not noise in NOISE or (clock >= _burst and _band() == "low") else (1 if noise == "sticks" else 2)
		var seed_ := fposmod(k * 0.618, 1.0)
		var lit := seed_ < share and (clock < _burst or _band() != "low") # while nothing happens the lights are down
		var both := clock < _burst and fposmod(seed_ * 7.0, 1.0) < 0.6
		if _wave >= 0.0: # it runs along them by where they stand
			var turn := clock - _wave - fposmod(f.global_position.x + f.global_position.z, 12.0) / 9.0
			both = turn > 0.0 and fposmod(turn, 1.4) < 0.7 and turn < 4.2
		var free: bool = f.call("holds") == ""
		vis.hands_up = 2 if both and free else (1 if lit and free else 0)
		if vis.hands_up == 0: # no light in a hand that already holds a flag, a megaphone or a noise maker
			continue
		var at := f.global_position + Vector3.UP * (2.05 if not f.get("seated") else 1.55)
		if vis.skeleton and vis.visible and not f.get("far"):
			var hand := vis.skeleton.find_bone("hand.R")
			at = (vis.skeleton.global_transform * vis.skeleton.get_bone_global_pose(hand)).origin + Vector3.UP * 0.12
		var kind := SparksT.TORCH if k % 3 == 0 else (SparksT.SPARKLER if k % 5 == 1 and mood > 0.45 else SparksT.STICK)
		var color := Color(0.95, 0.97, 1.0) if kind == SparksT.TORCH else (SparksT.GOLD if kind == SparksT.SPARKLER or k % 2 == 0 else SparksT.BLUE)
		_sparks.put(n, at, kind, color, sin(clock * 5.5 + k) * 0.7)
		n += 1
	_sparks.multimesh.visible_instance_count = n


const SHIRTS: PackedColorArray = [Color("19b5ff"), Color("ffc93c"), Color("ff3d8f"), Color("2ee6c2"), Color("ff6a2a"), Color("e8eef8")]


## A warm light from the masts on his edges, and a brighter, gayer top than anybody on the pavement wears.
func _dress(fan: Node3D) -> void:
	if _glow == null:
		_glow = Shader.new()
		_glow.code = """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
uniform vec3 shirt : source_color;
uniform float tall = 1.75;
varying float up;
void vertex() {
	up = VERTEX.y / tall;
}
void fragment() {
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.6);
	float key = clamp(dot(NORMAL, vec3(-0.66, 0.55, 0.51)), 0.0, 1.0);
	float top = smoothstep(0.52, 0.56, up) * (1.0 - smoothstep(0.80, 0.83, up));
	vec3 edge = mix(vec3(0.12, 0.45, 1.0) * 0.6, vec3(1.0, 0.68, 0.36), smoothstep(-0.25, 0.25, -NORMAL.x));
	ALBEDO = edge * rim * 0.17 + shirt * top * key * key * 0.09;
}
"""
	var vis := fan.get("vis") as Humanoid
	var mat := ShaderMaterial.new()
	mat.shader = _glow
	mat.set_shader_parameter("shirt", SHIRTS[fans.size() % SHIRTS.size()])
	mat.set_shader_parameter("tall", vis.height)
	for g: Variant in [vis.get("_mesh"), vis.get("_head")]: # body and head: every piece he wears would be a draw more
		if g is MeshInstance3D and (g as MeshInstance3D).material_overlay == null:
			(g as MeshInstance3D).material_overlay = mat


# ---------------------------------------------------------------- how they feel

func _hears() -> bool:
	return spot >= 0 and _scattered < 0.0 and gap(spot, U.player_pos()) < EARS


func _stir(by: float) -> void:
	if _hears():
		mood = clampf(mood + by, 0.0, 1.0)


func _on_trick(_trick: String, points: int) -> void:
	_stir(clampf(points / 4000.0, 0.03, 0.15))


func _on_air(air_time: float, _height: float) -> void:
	if air_time > 0.6:
		_stir(0.1 * air_time)


func _on_grind(_kind: String) -> void:
	_stir(0.07)


func _on_combo_updated(_line: String, _points: int, mult: int) -> void:
	if mult > _mult:
		_stir(0.035 * mini(mult - _mult, 3))
	_mult = mult
	if mult >= 2 and _hears():
		if clock >= _tense_until: # they catch their breath, one after the other
			for f in fans:
				f.set("clip_left", minf(f.get("clip_left"), _dice.randf_range(0.1, 0.9)))
		_tense_until = clock + 2.5


func _feel(delta: float) -> void:
	mood = maxf(0.0, mood - delta / 12.0)
	var v := U.player_vel()
	var speed := Vector2(v.x, v.z).length()
	if speed > 6.0 and _hears():
		mood = minf(1.0, mood + delta * 0.012 * (speed - 6.0))


func _band() -> String:
	if clock < _tense_until:
		return "tense"
	return "low" if mood < 0.3 else ("mid" if mood < 0.65 else "high")


func _on_banked(total: int, _line: String) -> void:
	_tense_until = 0.0
	_mult = 1
	if not _hears():
		return
	var order := _by_distance()
	_queue.clear()
	if total >= BIG:
		mood = 1.0
		_voice("cheer")
		_burst = clock + 4.5
		_wave = clock
		for k in order.size(): # from the nearest outward
			_tell(order[k], "erupt", 0.05 + 0.75 * k / maxf(order.size() - 1, 1.0) + _dice.randf_range(0.0, 0.08))
		var taken: Array = []
		for a in order:
			for b in order:
				if a != b and not a in taken and not b in taken and a.get("seat") == b.get("seat") and a.global_position.distance_to(b.global_position) < 2.2 and taken.size() < 4:
					taken.append_array([a, b])
					_queue.append({"at": clock + 2.0 + 0.4 * taken.size(), "fan": a, "mate": b})
	else:
		_stir(0.15)
		var free := order.filter(_hands_free)
		for k in mini(9, free.size()):
			_tell(free[k], "clap", 0.1 + _dice.randf_range(0.0, 0.7))


func _on_bail() -> void:
	_tense_until = 0.0
	_mult = 1
	if not _hears():
		return
	_fallen = clock
	mood *= 0.5
	_queue.clear()
	_voice("gasp")
	var order := _by_distance()
	var hands := 1 + _dice.randi() % 2
	for k in order.size():
		_tell(order[k], "hands" if k % 4 == 1 and k / 4 < hands else "wince", _dice.randf_range(0.08, 0.75))


func _on_lost() -> void:
	_tense_until = 0.0
	_mult = 1
	if not _hears() or _fallen >= 0.0: # he fell: that is said already
		return
	_queue.clear()
	mood *= 0.7
	_voice("whoa")
	var order := _by_distance().filter(func(_f: Node3D) -> bool: return _dice.randf() < 0.7)
	for k in order.size(): # one after the other: left to the dice alone they sometimes all groan at once
		_tell(order[k], "groan", 0.1 + 0.65 * k / maxf(order.size() - 1, 1.0) + _dice.randf_range(0.0, 0.15))


func _voice(kind: String) -> void:
	if clock >= _quiet_until:
		_quiet_until = clock + 4.0
		U.react(kind, nearest(spot, U.player_pos()) + Vector3.UP * 1.5, mood)


func _by_distance() -> Array[Node3D]:
	var p := U.player_pos()
	var order: Array[Node3D] = fans.duplicate()
	order.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(p) < b.global_position.distance_squared_to(p))
	return order


func _tell(fan: Node3D, news: String, delay: float) -> void:
	_queue.append({"at": clock + delay, "fan": fan, "news": news})


# ---------------------------------------------------------------- what they do

func _direct() -> void:
	if _fallen >= 0.0 and clock > _fallen + 1.0 and U.player_state() != 6: # he is up again (Skater.State.BAIL)
		_fallen = -1.0
		var k := 0
		for f in fans:
			k += 1
			if _hands_free(f) or k % 2 == 0:
				_tell(f, "up", _dice.randf_range(0.2, 1.4))
	var left := AT_ONCE
	var i := 0
	while i < _queue.size() and left > 0:
		var q: Dictionary = _queue[i]
		if float(q.at) > clock:
			i += 1
			continue
		_queue.remove_at(i)
		var f: Variant = q.fan
		if not is_instance_valid(f) or not (f as Node3D).call("at_ease"):
			continue
		left -= 1
		if q.has("mate"):
			_high_five(f, q.mate)
		elif q.news in ["clap", "up"] and _hands_free(f):
			_applaud(f)
		else:
			var pool: Array = NEWS[q.news][0 if f.get("seat") else 1]
			if not pool.any(_known):
				pool = NEWS[q.news][1]
			_do(f, pool)
			f.set("reacted_at", clock)
			f.set("clip_left", _dice.randf_range(2.0, 3.2))
	if left == 0:
		return
	for f in fans:
		if not f.call("at_ease"):
			continue
		if f.get("seated") and f.call("busy") and f.get("clip") in RISES:
			continue
		if f.get("seated") and not f.call("busy"): # a gesture has run out: back into the chair, not standing in it
			_settle(f)
			left -= 1
		elif f.get("clip_left") <= 0.0 or _echo(f): # one has come back from a dodge to stand by somebody doing the very same
			_settle(f)
			f.set("clip_left", _dice.randf_range(2.5, 6.0))
			left -= 1
		if left <= 0:
			return


## Whoever holds a megaphone, a flag or his popcorn has no hands to clap with.
func _hands_free(f: Node3D) -> bool:
	return f.call("holds") == ""


## Clapping, in the chair or on his feet, over nothing that moves him about. Each at his own pace and swing (humanoid.gd).
func _applaud(f: Node3D) -> void:
	var calm: Array = ["fan_sit", "sit_wide", "sit_spread"].filter(_known)
	_start(f, calm[0] if f.get("seat") and not calm.is_empty() else "")
	(f.get("vis") as Humanoid).play_action("clap_wild" if _dice.randf() < 0.4 else "clap")
	f.set("clip", "clap")
	f.set("reacted_at", clock)
	f.set("clip_left", _dice.randf_range(2.4, 3.2))


func _echo(f: Node3D) -> bool:
	var id: String = f.get("clip")
	if id in ["", "clap", "fan_five"]:
		return false
	return fans.any(func(o: Node3D) -> bool: return o != f and o.get("clip") == id and o.global_position.distance_squared_to(f.global_position) < 4.0 and o.call("at_ease"))


## Something for the temper the crowd is in.
func _settle(f: Node3D) -> void:
	var band := _band()
	var seat: bool = f.get("seat")
	var pool: Array = SIT[band] if seat else STAND[band]
	if f.get("leans") and band != "high" and _hands_free(f): # a rail in front of him: that is where his arms go
		_start(f, "")
		return
	if seat and not pool.any(_known): # no seated move for this: on their feet
		pool = STAND[band]
	_do(f, pool)


static func _seat_move(id: String) -> bool:
	return id.begins_with("sit_") or id.begins_with("fan_")


## A bought move that is there, or an action everybody has.
func _known(id: String) -> bool:
	if _moves.has(id):
		return true
	return not (_seat_move(id) or id.ends_with("_a") or id.ends_with("_b") or id.begins_with("dj_"))


## One of these that nobody beside him is doing.
func _do(f: Node3D, pool: Array) -> void:
	if f.call("holds") in NOISE: # no move that puts his arms up and leaves them there: he beats it, or lets it hang
		_start(f, "")
		return
	var taken: Dictionary = {}
	for other in fans:
		if other != f and other.get("clip") != "" and other.global_position.distance_squared_to(f.global_position) < 4.4: # doing nothing, each stands his own way
			taken[other.get("clip")] = true
	var free := pool.filter(func(id: String) -> bool: return _known(id) and not taken.has(id) and id != f.get("clip"))
	if free.is_empty() and _band() == "tense" and not f.get("seat"):
		free = [""] # nothing quiet left that his neighbour is not doing: he just stands and stares
	elif free.is_empty():
		var fallback: Array = SIT.low if f.get("seat") else ["wave", "crossed", "point", "laugh", "talk", "cheer", "drink", "taunt", ""]
		free = fallback.filter(func(id: String) -> bool: return _known(id) and not taken.has(id))
	if free.is_empty():
		return
	# who holds something up shows it off when there is something to shout about
	var id: String = free[_dice.randi() % free.size()]
	if not f.call("holds") in ["", "popcorn"] and not f.get("seat") and _band() == "high":
		for up: String in (["cheer", "roar_a", "roar_b", "wow_b"] if f.call("holds") == "megaphone" else ["wave", "cheer", "point"]):
			if not taken.has(up) and _known(up):
				id = up
				break
	_start(f, id)


func _start(f: Node3D, id: String) -> void:
	var vis: Humanoid = f.get("vis")
	f.set("clip", id)
	f.set("seated", _seat_move(id) and f.get("seat"))
	f.call("phone", id == "idle_phone")
	vis.stop_clap()
	vis.floor_feet = f.get("seated")
	if _moves.has(id):
		Moves.play(vis, id, {"blend": 0.35, "stay": true, "rate": _dice.randf_range(0.9, 1.1)})
	else:
		Moves.stop(vis, 0.3)
		vis.play_action(id)


## Two neighbours turn to each other and slap hands.
func _high_five(a: Node3D, b: Variant) -> void:
	if not is_instance_valid(b) or not (b as Node3D).call("at_ease"):
		return
	var two: Array = [a, b]
	for k in 2:
		var f: Node3D = two[k]
		f.set("turn_to", (two[1 - k] as Node3D).global_position)
		f.set("turn_left", 1.6)
		if f.get("seat") and _moves.has("fan_five"): # one take for both: they jump up together with a hand raised
			_start(f, "fan_five")
		else:
			_do(f, ["wave", "point", "cheer"])
		f.set("clip_left", 2.0)
		f.set("reacted_at", clock)
