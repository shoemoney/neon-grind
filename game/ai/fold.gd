extends SkeletonModifier3D
## How a man goes down who has been hit: the part that was struck leads and the rest is late, his knees give, his hips
## meet the floor before his back does, his head comes last with a small rebound, and then he lies in one of twenty ways,
## chosen by where the blow came from and how high it was (or slumped against the wall that stopped him). It is four key
## poses (as he stood, as the blow left him, buckling, lying), each part going from one to the next on its own clock. All
## heights are measured from the real floor.

const SETTLE := 0.55 ## seconds after the hips are down in which the rest comes to lie
const SOONEST := 0.42 ## hips on the floor no sooner than this, however short the flight

# a key is 14 directions: pelvis up, pelvis belly, chest up, chest belly, head up, head belly, upper and lower arms (his
# left, his right), thighs and shins (left, right). Each as (side, up, along): "along" is the way the blow travels.
# For lying on the back or face, side counts towards his right hand; on his side, towards where his belly looks.
const PARTS := [0, 0, 1, 1, 2, 2, 3, 4, 3, 4, 5, 6, 5, 6] ## hips, chest, head, upper arms, forearms, thighs, shins
const LAND := [0.04, 0.16, 0.22, 0.22, 0.26, 0.08, 0.14] ## when each of them arrives, after the hips
const BACK := [
	[0.13, -0.9,0,0.3, -0.7,0,0.7, 0.9,0,-0.2, 0.75,0,-0.65, -0.3,0,-1, -0.2,0,-1, 0.2,0.45,-0.9, 0.1,-0.45,-0.9],
	[0.13, -0.35,0,-1, 0.8,0.3,-0.4, 0.5,0,-0.85, -0.7,0.25,0.3, -0.15,0.75,-0.65, 0,-0.75,-0.65, 0.45,0.5,-0.75, -0.2,-0.5,-0.85],
	[0.14, -0.35,0,0.95, 0.15,0,1, 0.5,0,-0.85, 0.2,0,-1, 0.5,0.35,-0.8, -0.3,-0.2,-0.9, 0.75,0.05,-0.65, 0.1,0,-1],
	[0.13, -1,0,-0.2, -0.4,0,0.9, 0.55,0,0.6, -0.3,0.05,1, -0.75,0.1,-0.65, 0.6,-0.05,-0.8, 0.1,0,-1, 0.05,0,-1],
]
const FRONT := [
	[0.13, -0.6,0,0.8, 0.3,0,0.95, 0.7,0,0.7, -0.45,0,0.9, -0.25,0,-1, -0.1,0,-1, 0.15,0,-1, 0.25,0,-1],
	[0.14, -0.9,0,0.2, -0.1,0,1, 0.35,0,-0.95, 0.1,0,-1, -0.1,0,-1, -0.05,0,-1, 0.75,0,-0.65, -0.15,0,-1],
	[0.2, -0.5,-0.2,-0.6, 0.75,0,0.65, 0.85,0,0.2, 0,0,1, -0.3,-0.65,0.45, 0,-0.05,-1, 0.3,-0.55,0.55, 0.1,-0.05,-1],
	[0.13, -0.6,0,-0.8, 0.8,0,0.35, 0.25,0,-1, -0.55,0,-0.8, -0.65,0,-0.75, 0.3,0,-1, 0.5,0,-0.85, -0.25,0,-1],
]
const SIDE := [
	[0.17, 0.85,-0.05,-0.35, 0.45,0,0.9, 0.7,-0.3,-0.55, 0.8,-0.25,0.4, 1,0,-0.2, -0.25,-0.05,-1, 0.9,0.2,-0.4, -0.1,0,-1],
	[0.17, 0.5,0,0.85, 0.65,0,0.75, 0.75,-0.55,-0.25, 0.65,-0.45,0.55, 0.05,0,-1, 0,0,-1, 0.85,-0.2,-0.5, -0.1,-0.15,-1],
]
## Against a wall: sat at its foot with his back on it, or on his knees with his face to it.
const SAT := [0.14, -0.45,-0.9,0, -0.15,-0.5,-0.85, 0.45,-0.9,0, 0.2,-0.35,-0.9, -0.3,0.05,-1, -0.1,-0.1,-1, 0.3,0.35,-0.9, 0,-0.6,-0.75]
const KNEEL := [0.5, -0.4,-0.9,0.1, -0.1,-1,0.2, 0.5,-0.85,0.1, 0.2,-1,0.1, -0.2,-1,0.25, 0,0,-1, 0.2,-1,0.3, 0,0,-1]

static var _dice := RandomNumberGenerator.new()
static var _used: Array[int] = [] ## the last few lyings: nobody lies like the man before him

var man: Node3D
var way := Vector3.BACK ## where the blow sends him, in the world
var high := false ## struck on the head: it snaps back first
var heavy := 0.0 ## 0 to 1, a brute: less fold, slower
var pose := "" ## which lying he was given, for the tests
var _t := 0.0
var _air := 0.0 ## seconds he has hung over a drop
var _land := 0.0 ## when his hips meet the floor
var _facing := 0 ## 1 on his back, -1 on his face, 2 and -2 on a side
var _keys: Array = [] ## [as he stood, as struck, buckling, lying]
var _tall := [0.9, 0.9, 0.5, 0.13] ## the height of the hips in each
var _walled := false
var _soft := false
var _low := false ## he was on the floor already
var _feet: Array[Vector3] = [Vector3.INF, Vector3.INF] ## in the world, left and right
var _step_to := Vector3.ZERO
var _drag := 0 ## the foot that stays
var _out := 0.0 ## getting up: how far the clip has him back
var _real := 0.0 ## seconds of the real clock since the blow
var _thrown_back := false ## the first key is a recoil: head, then chest, then hips
var _sk: Skeleton3D


static func on(vis: Node3D, who: Node3D, push: Vector3, head_blow: bool, weight: float) -> void:
	var sk: Variant = vis.get("skeleton") if vis else null
	if not sk is Skeleton3D or push.length_squared() < 0.01:
		return
	var f: SkeletonModifier3D = (sk as Skeleton3D).get_node_or_null("Fold")
	if f == null:
		f = (load("res://ai/fold.gd") as GDScript).new()
		f.name = "Fold"
		(sk as Skeleton3D).add_child(f)
	f.call("begin", who, push.normalized(), head_blow, weight)


func begin(who: Node3D, push: Vector3, head_blow: bool, weight: float) -> void:
	man = who
	way = push * Vector3(1, 0, 1)
	way = way.normalized()
	high = head_blow
	heavy = weight
	_t = 0.0
	_real = 0.0
	_air = 0.0
	_out = 0.0
	_keys.clear()
	_walled = false
	var fist := who.get_tree().get_first_node_in_group("combat")
	_soft = who.get("alive") == true and fist != null and fist.get("strike") == "air"
	_drag = int(who.get_instance_id() >> 3) % 2 # no dice: the fight rolls the same ones as before
	active = true


func _process_modification_with_delta(delta: float) -> void:
	_sk = get_skeleton()
	if _sk == null or not is_instance_valid(man) or _sk.find_bone("chest") < 0:
		return
	var vis: Variant = man.get("vis")
	if man.get("alive") == true and vis is Object and (vis as Object).has_method("current_action"):
		var act := str((vis as Object).call("current_action"))
		if act == "getup" or act.begins_with("move_up") or man.get("mode") != 11:
			_out += delta * 4.0
			if _out >= 1.0:
				active = false
				return
	# off a ledge or a roof he is loose for as long as that takes: the fall waits half way for the floor
	var left: float = man.call("fall_left")
	var held := not _keys.is_empty() and _t > _land * 0.45 and left > maxf(_land - _t, 0.0) + 0.08
	if held:
		_air += delta
	else:
		_t += delta
	_real += minf(delta / clampf(Engine.time_scale, 0.04, 1.0), 0.02) # (see recoil.gd _step)
	var here := _sk.global_transform
	var back := here.affine_inverse()
	var up := (back.basis * Vector3.UP).normalized()
	var floor_: float = man.call("fall_floor")
	var ground := (back * Vector3(man.global_position.x, floor_, man.global_position.z)).dot(up)
	var flies: Vector3 = man.get("knock") * Vector3(1, 0, 1)
	if _t < 0.12 and flies.length_squared() > 1.0 and flies.normalized().dot(way) > -0.2: # (not the bounce off a wall)
		# the last of a crew is sent another way than the fist went
		way = flies.normalized()
	var ahead := (back.basis * way).slide(up).normalized()
	var side := ahead.cross(up)
	var hips := _sk.find_bone("hips")
	var at := _sk.get_bone_global_pose(hips).origin
	if _keys.is_empty():
		_start(here, up, ground, side, ahead, at, left)
	if not _walled and _t > _land * 0.6 and _t < _land + 0.1:
		_look_for_wall()
	var w := 1.0 - _out
	# the pose, part by part
	var dirs: Array[Vector3] = []
	dirs.resize(14)
	var to_model := Basis(side, up, ahead)
	var buckle := _land * 0.45
	for i in 14:
		var part: int = PARTS[i]
		# what was struck goes first
		var late: float = [0.04, 0.0, 0.07, 0.1, 0.13, 0.02, 0.05][part] if not high else [0.07, 0.035, 0.0, 0.1, 0.13, 0.03, 0.06][part]
		var one := smoothstep(late, buckle + late, _t)
		# nothing lies back before the hips are nearly down, or he is a plank half way
		var two := smoothstep(_land * (0.72 if part != 0 else 0.6) + late * 0.3, _land + float(LAND[part]), _t)
		var met: Vector3 = _keys[1][i]
		if _soft: # chopped from above and only knocked down: the fist is on him a moment before he has given way to it
			met = (_keys[0][i] as Vector3).slerp(met, smoothstep(0.03, 0.11, _t))
		elif _thrown_back and part <= 1: # the head is there at once, the chest a frame later, the hips two
			met = (_keys[0][i] as Vector3).slerp(met, clampf((0.15 if part == 0 else 0.4) + _real * (15.0 if part == 0 else 18.0), 0.0, 1.0))
		var d: Vector3 = met.slerp(_keys[2][i], one)
		d = d.slerp(_keys[3][i], two)
		if held and part >= 3: # nothing to hold on to: arms and legs keep going
			d = d.rotated(Vector3.RIGHT, sin(_air * 13.0 + i * 1.7) * 0.45)
		dirs[i] = (to_model * d).normalized()
	# after the floor: a rebound that dies away
	var since := _t - _land
	var bounce := 0.0
	if since > 0.05 and since < SETTLE:
		bounce = absf(sin((since - 0.05) * 15.0)) * exp(-(since - 0.05) * 8.0)
	var u := clampf(_t / _land, 0.0, 1.0)
	# the knees give at once, then all of him goes, faster and faster: the hips are first down
	var tall: float = lerpf(_tall[0], _tall[3], 0.55 * smoothstep(0.0, 0.45, u) + 0.45 * u * u) + 0.04 * bounce
	var spot := at.slide(up) + up * (ground + tall)
	spot += ahead * (0.12 * smoothstep(0.0, 0.08, _t) * (1.0 - smoothstep(_land, _land + 0.2, _t)) if not _low else 0.0)
	var pelvis := _frame(dirs[0], dirs[1])
	_put(hips, _mix(_model(hips), pelvis, w), at.lerp(spot, w))
	var chest := _frame(dirs[2], dirs[3])
	var lift := Basis(chest.x.normalized(), 0.28 * bounce * signf(chest.z.dot(up) * -1.0 + 0.001))
	_lay("spine", _mix(pelvis, chest, 0.55), w)
	_lay("chest", lift * chest, w)
	var head := _frame(dirs[4], dirs[5])
	_lay("neck", _mix(chest, head, 0.5), w)
	_lay("head", lift * head, w)
	_above("chest", "neck", up, ground + 0.1, w)
	_above("neck", "head", up, ground + 0.1, w)
	for i in 2:
		var s: String = [".L", ".R"][i]
		_aim("upper_arm" + s, "forearm" + s, dirs[6 + i * 2], w)
		_above("upper_arm" + s, "forearm" + s, up, ground + 0.07, w)
		_aim("forearm" + s, "hand" + s, dirs[7 + i * 2] + up * 0.5 * bounce, w)
		_above("forearm" + s, "hand" + s, up, ground + 0.05, w)
	var struck := _sk.get_node_or_null("Recoil")
	if struck and struck.get_index() < get_index():
		struck.call("hold_pin", delta) # a fist still on him: he falls round it (before the feet are placed)
	_legs(here, back, up, ground, ahead, pelvis, dirs, bounce, w)
	var joints: Variant = man.vis.get("joints") if "vis" in man and man.vis else null
	if joints is Object and (joints as Object).has_method("apply"):
		joints.call("apply", _sk)


## The four keys, from how he stands when it lands.
func _start(here: Transform3D, up: Vector3, ground: float, side: Vector3, ahead: Vector3, at: Vector3, left: float) -> void:
	_tall[0] = maxf(_tall[3], at.dot(up) - ground)
	_low = _tall[0] < 0.55
	_land = maxf(_t + minf(left, SOONEST + 0.25), SOONEST + 0.08 * heavy + 0.04 * float(man.get_instance_id() % 3)) if not _low else 0.2
	for i in 2:
		_feet[i] = here * _sk.get_bone_global_pose(_sk.find_bone(["foot.L", "foot.R"][i])).origin
	# which way he faces against the blow decides what he lands on
	var facing := (-_sk.global_basis.z * Vector3(1, 0, 1)).normalized()
	var d := facing.dot(way)
	_facing = 1 if d < -0.5 else (-1 if d > 0.5 else (2 if facing.cross(way).y > 0.0 else -2))
	step_back()
	var from := Basis(side, up, ahead).inverse()
	var stood: Array[Vector3] = []
	for pair: Array in [["hips", ""], ["chest", ""], ["head", ""]]:
		var b := _model(_sk.find_bone(pair[0]))
		stood.append((from * b.y).normalized())
		stood.append((from * -b.z).normalized())
	for limb: Array in [["upper_arm", "forearm"], ["forearm", "hand"], ["thigh", "shin"], ["shin", "foot"]]:
		for s: String in [".L", ".R"]:
			var a := _sk.get_bone_global_pose(_sk.find_bone(limb[0] + s)).origin
			var z := _sk.get_bone_global_pose(_sk.find_bone(limb[1] + s)).origin
			stood.append((from * (z - a)).normalized())
	# in stood the arms run upper L, upper R, lower L, lower R: put each arm and leg together
	var keyed: Array[Vector3] = []
	for i: int in [0, 1, 2, 3, 4, 5, 6, 8, 7, 9, 10, 12, 11, 13]:
		keyed.append(stood[i])
	var lying := _lying()
	var vis: Variant = man.get("vis")
	if _facing in [1, -1] and vis is Object and "_fell" in vis:
		(vis as Object).set("_fell", "back" if _facing == 1 else "front") # which way up he has to get up from
	var buckle := _buckle()
	# as the blow leaves him: what it met is already most of the way there (whatever he was doing: a man winding up is
	# arched back, and folds over the fist all the same), the hips have barely heard of it, the arms are behind
	var struck := keyed.duplicate()
	for i in 14:
		var much: float = [0.3, 0.8, 0.75, 0.15, 0.15, 0.0, 0.0][PARTS[i]] * (1.0 - 0.35 * heavy)
		struck[i] = (keyed[i] as Vector3).slerp(buckle[i], much)
	# a blow from before, behind or the side throws him back along it; only one from above or into the belly folds him
	var fist := man.get_tree().get_first_node_in_group("combat")
	var low_blow: bool = fist != null and fist.get("hitting") in ["belly", "knee", "air"]
	_thrown_back = not _low and not _soft and not low_blow and not str(man.get("_blow")) in ["driven", "folded"]
	if _thrown_back:
		struck[0] = Vector3(0, 0.97, -0.24)
		struck[2] = Vector3(0, 0.62, 0.78)
		struck[4] = Vector3(0, 0.25, 0.97)
		for i: int in [6, 8]: # arms thrown out and left behind
			var out := signf((keyed[i] as Vector3).x) if absf((keyed[i] as Vector3).x) > 0.02 else (-1.0 if i == 6 else 1.0)
			struck[i] = Vector3(out * 0.75, 0.1, -0.65).normalized()
			struck[i + 1] = Vector3(out * 0.45, 0.6, -0.66).normalized()
	if _low:
		buckle = keyed.duplicate()
		struck = keyed.duplicate()
	_tall[1] = _tall[0]
	_tall[3] = float(lying[0])
	_tall[2] = lerpf(_tall[0], _tall[3], 0.45)
	_keys = [keyed, struck, buckle, _key(lying)]


## Half way down: knees gone, arms left behind (or thrown out to break a fall on the face).
func _buckle() -> Array:
	var chop := str(man.get("_blow")) == "driven"
	var k: Array[Vector3] = []
	if absi(_facing) == 2:
		var belly := Vector3(1, 0, 0)
		k.assign([Vector3(0, 0.8, 0.45), belly, Vector3(0.3, 0.55, 0.8) if not high else Vector3(-0.3, 0.45, 0.85), belly, Vector3(-0.4, 0.5, 0.8) if high else Vector3(0.6, 0.6, 0.3), belly,
			Vector3(0.3, 0.1, -0.95), Vector3(0.7, 0.45, -0.55), Vector3(0.3, -0.7, -0.6), Vector3(0.8, -0.1, -0.6),
			Vector3(0.6, -0.8, 0), Vector3(0.6, -0.8, 0), Vector3(-0.2, -0.9, -0.3), Vector3(-0.2, -0.9, -0.3)])
	elif _facing == 1:
		var belly := Vector3(0, 0.45, -0.9)
		# knees gone and still going over backwards; only a blow from above brings him down doubled
		var chest := Vector3(0, 0.45, 0.9) if high else (Vector3(0, 0.66, 0.75) if not chop else Vector3(0, 0.55, -0.85))
		var head := Vector3(0, -0.15, 1) if high else (Vector3(0, 0.85, 0.52) if not chop else Vector3(0, 0.65, -0.75))
		var chest_f := Vector3(0, 0.9, -0.45) if high else (Vector3(0, 0.75, -0.66) if not chop else Vector3(0, -0.7, -0.7))
		var head_f := Vector3(0, 1, 0.15) if high else (Vector3(0, 0.52, -0.85) if not chop else Vector3(0, -0.75, -0.65))
		k.assign([Vector3(0, 0.95, -0.3) if high else Vector3(0, 0.9, 0.45), Vector3(0, 0.3, -0.95) if high else belly, chest, chest_f, head, head_f,
			Vector3(-0.6, 0.15, -0.8), Vector3(-0.25, 0.75, -0.6), Vector3(0.75, -0.2, -0.65), Vector3(0.45, 0.35, -0.85),
			Vector3(-0.2, -0.45, -0.85), Vector3(0, -1, 0), Vector3(0.3, -0.3, -0.9), Vector3(0.1, -1, -0.2)])
	else:
		var belly := Vector3(0, -0.45, 0.9)
		k.assign([Vector3(0, 0.75, 0.65), belly, Vector3(0, 0.75, 0.65) if high else Vector3(0, 0.35, 0.95), belly,
			Vector3(0, 0.95, -0.25) if high else Vector3(0, 0.3, 0.95), belly,
			Vector3(-0.55, -0.3, 0.75), Vector3(-0.2, -0.7, 0.7), Vector3(0.35, -0.85, 0.35), Vector3(0.1, -0.5, 0.85),
			Vector3(-0.15, -0.85, 0.5), Vector3(0, -0.45, -0.9), Vector3(0.2, -0.95, 0.15), Vector3(0, -0.6, -0.8)])
	return k


## Which of the ways of lying: by the side the blow came from, how high it was, and not the last one's.
func _lying() -> Array:
	var from: Array = BACK if _facing == 1 else (FRONT if _facing == -1 else SIDE)
	var blow := str(man.get("_blow"))
	var fits: Array = [0, 1, 2, 3] if _facing == 1 else ([0, 1, 2] if _facing == -1 else [0, 1])
	if _facing == 1:
		fits = [0, 2, 3] if high else ([1, 2] if blow in ["driven", "folded"] else [0, 1, 2, 3])
	elif _facing == -1:
		fits = [0, 1, 3] if high else ([1, 2] if blow in ["driven", "folded"] else [0, 1, 2, 3])
	var group := 0 if _facing == 1 else (10 if _facing == -1 else 20)
	var fresh := fits.filter(func(i: int) -> bool: return not _used.has(group + i))
	if fresh.is_empty(): # all of that height were just seen: any way of that side
		fresh = range(from.size()).filter(func(i: int) -> bool: return not _used.has(group + i))
	var choice: Array = fits if fresh.is_empty() else fresh
	var row_at: int = choice[_dice.randi() % choice.size()] # dice of its own: a fight rolls what it rolled before
	_used.append(group + row_at)
	if _used.size() > 3:
		_used.remove_at(0)
	_mirror = _dice.randi() % 2 == 1
	pose = "%s%d%s" % [["back", "front", "side"][group / 10], row_at, "m" if _mirror else ""]
	return from[row_at]


var _mirror := false


## A row of the tables as a key: the trunk from the way he lies, the limbs from the row.
func _key(row: Array) -> Array:
	var limbs: Array[Vector3] = []
	for i in 8:
		limbs.append(Vector3(row[1 + i * 3], row[2 + i * 3], row[3 + i * 3]).normalized())
	# rows are upper L, lower L, upper R, lower R, thigh L, shin L, thigh R, shin R
	var flip := Vector3(-1, 1, 1)
	if _mirror:
		var other: Array[Vector3] = []
		for i: int in [2, 3, 0, 1, 6, 7, 4, 5]:
			other.append(limbs[i] * flip)
		limbs = other
	var trunk: Array[Vector3] = []
	var turn := 1.0 # to his right, in (side, up, along)
	if pose.begins_with("side"):
		var belly := Vector3(-1 if _mirror else 1, 0, 0)
		var curled := pose.begins_with("side0")
		trunk = [Vector3(0, 0.05, 1), belly, Vector3(belly.x * (0.22 if curled else 0.1), 0.02, 1), belly, Vector3(belly.x * (0.4 if curled else 0.15), -0.1, 1), belly]
		# facing way his table was written with the belly towards +side; mirrored, his arms change places
	else:
		var on_back := _facing == 1
		turn = -1.0 if on_back else 1.0
		var belly := Vector3(0, 1 if on_back else -1, 0)
		var lean := 0.12 if _mirror else -0.12
		trunk = [Vector3(0, 0, 1), belly, Vector3(lean, 0.0, 1), Vector3(lean * 1.5, belly.y, 0),
			Vector3(lean * 2.0, 0.0, 1), Vector3((0.85 if _mirror else -0.85) if not on_back else lean * 3.0, belly.y * 0.55, 0)]
		for i in 8:
			limbs[i].x *= turn
	var out: Array = []
	for v: Vector3 in trunk:
		out.append(v.normalized())
	for i: int in [0, 1, 2, 3, 4, 5, 6, 7]:
		out.append(limbs[i])
	return out


## Something solid at his back, or where his face is going: he ends against it, not through it.
func _look_for_wall() -> void:
	var from := Vector3(man.global_position.x, float(man.call("fall_floor")) + 0.55, man.global_position.z)
	var q := PhysicsRayQueryParameters3D.create(from, from + way * 0.85, 3)
	if man.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		return
	_walled = true
	var face := _facing == -1
	var row: Array = KNEEL if face else SAT
	var limbs: Array[Vector3] = []
	for i in 8:
		limbs.append(Vector3(row[1 + i * 3], row[2 + i * 3], row[3 + i * 3]).normalized())
		limbs[i].x *= 1.0 if face else -1.0
	var belly := Vector3(0, -0.2, 1) if face else Vector3(0.15, 0.4, -0.9)
	var key: Array = [Vector3(0, 1, 0.15) if face else Vector3(0, 0.85, 0.5), belly, Vector3(0.15, 0.9, 0.4) if face else Vector3(0.12, 0.92, 0.35), belly,
		Vector3(0.45, 0.6, 0.6) if face else Vector3(0.45, 0.8, -0.35), belly]
	for i in 6:
		key[i] = (key[i] as Vector3).normalized()
	for v in limbs:
		key.append(v)
	_keys[3] = key
	_tall[3] = float(row[0])
	pose = "kneel" if face else "sat"


## One foot goes back to catch him.
func step_back() -> void:
	var foot := _feet[1 - _drag]
	_step_to = foot + way * 0.28


## The feet hold the floor while he falls, one of them after a catching step; once he is down the legs lie as the pose says.
func _legs(here: Transform3D, back: Transform3D, up: Vector3, ground: float, ahead: Vector3, pelvis: Basis, dirs: Array[Vector3], bounce: float, w: float) -> void:
	var lying := 1.0 if _low else smoothstep(_land - 0.03, _land + 0.18, _t) # not before: straight legs under a half-fallen back are a plank
	var front := -pelvis.z
	for i in 2:
		var side: String = [".L", ".R"][i]
		var a := _sk.find_bone("thigh" + side)
		var b := _sk.find_bone("shin" + side)
		var c := _sk.find_bone("foot" + side)
		if a < 0 or b < 0 or c < 0:
			return
		if lying < 1.0:
			var l1 := _sk.get_bone_global_rest(a).origin.distance_to(_sk.get_bone_global_rest(b).origin)
			var l2 := _sk.get_bone_global_rest(b).origin.distance_to(_sk.get_bone_global_rest(c).origin)
			var root := _sk.get_bone_global_pose(a).origin
			var level := ground + _sk.get_bone_global_rest(c).origin.y
			var goal := _feet[i]
			var lift := 0.0
			if i != _drag:
				var s := clampf((_t - 0.02) / 0.17, 0.0, 1.0)
				goal = goal.lerp(_step_to, smoothstep(0.0, 1.0, s))
				lift = 0.09 * sin(s * PI)
			var foot := (back * goal).slide(up)
			var off := foot - root.slide(up)
			var height := maxf(0.0, root.dot(up) - level - lift)
			var far := sqrt(maxf(0.04, pow((l1 + l2) * 0.78, 2.0) - height * height))
			# nor is a foot left far behind hips that travel on: legs and back in one line is a plank
			var behind := -0.08 - off.dot(ahead)
			if off.length() > far or behind > 0.0: # it drags after him
				off = (off + ahead * maxf(0.0, behind)).limit_length(far)
				_feet[i] = here * (root.slide(up) + off + up * level)
				if i != _drag:
					_step_to = _feet[i]
			var to := root.slide(up) + off + up * (level + lift) - root
			var d := clampf(to.length(), absf(l1 - l2) + 0.05, (l1 + l2) * 0.9) # never a straight leg
			var line := to.normalized()
			var pole := front + up * 0.4
			pole = (pole - line * pole.dot(line)).normalized()
			var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
			var knee := line * along + pole * sqrt(maxf(0.0, l1 * l1 - along * along))
			_swing(a, _sk.get_bone_global_pose(b).origin - root, knee, w * (1.0 - lying))
			var from := _sk.get_bone_global_pose(b).origin
			_swing(b, _sk.get_bone_global_pose(c).origin - from, root + line * d - from, w * (1.0 - lying))
		_aim("thigh" + side, "shin" + side, dirs[10 + i * 2] + up * 0.45 * bounce, w * lying)
		_above("thigh" + side, "shin" + side, up, ground + 0.09, w)
		_aim("shin" + side, "foot" + side, dirs[11 + i * 2], w * lying)
		_above("shin" + side, "foot" + side, up, ground + 0.07, w)
		_lay("foot" + side, _frame(up.lerp(-ahead, lying * 0.6).normalized(), front.slide(up).normalized() + up * lying), w * lerpf(0.8, 0.45, lying))


static func _frame(y: Vector3, belly: Vector3) -> Basis:
	var f := belly - y * belly.dot(y)
	if f.length() < 0.05:
		f = y.cross(Vector3.RIGHT)
	var z := -f.normalized()
	return Basis(y.cross(z).normalized(), y.normalized(), z)


## Rolling over, an elbow, a hand or his head must not go through the floor.
func _above(bone_name: String, next: String, up: Vector3, floor_: float, w: float) -> void:
	var a := _sk.find_bone(bone_name)
	var b := _sk.find_bone(next)
	if a < 0 or b < 0:
		return
	var from := _sk.get_bone_global_pose(a).origin
	var to := _sk.get_bone_global_pose(b).origin - from
	var low := floor_ - (from + to).dot(up)
	if low <= 0.0:
		return
	var length := to.length()
	var rise := clampf(to.dot(up) + low, -length * 0.98, length * 0.98)
	var flat := to.slide(up)
	flat = flat.normalized() if flat.length() > 0.02 else Vector3.RIGHT.slide(up).normalized()
	_swing(a, to, flat * sqrt(length * length - rise * rise) + up * rise, w)


## How far a bone is turned from the way it stands at rest, in the skeleton's space.
func _model(bone: int) -> Basis:
	return _sk.get_bone_global_pose(bone).basis.orthonormalized() * _sk.get_bone_global_rest(bone).basis.orthonormalized().inverse()


static func _mix(a: Basis, b: Basis, w: float) -> Basis:
	return Basis(a.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), w))


func _put(bone: int, model: Basis, at: Vector3) -> void:
	_turn_to(bone, model * _sk.get_bone_global_rest(bone).basis.orthonormalized())
	var parent := _sk.get_bone_parent(bone)
	_sk.set_bone_pose_position(bone, at if parent < 0 else _sk.get_bone_global_pose(parent).affine_inverse() * at)


func _lay(bone_name: String, model: Basis, w: float) -> void:
	var bone := _sk.find_bone(bone_name)
	if bone >= 0:
		_turn_to(bone, _mix(_model(bone), model, w) * _sk.get_bone_global_rest(bone).basis.orthonormalized())


func _aim(bone_name: String, next: String, dir: Vector3, w: float) -> void:
	var bone := _sk.find_bone(bone_name)
	var end := _sk.find_bone(next)
	if bone >= 0 and end >= 0:
		_swing(bone, _sk.get_bone_global_pose(end).origin - _sk.get_bone_global_pose(bone).origin, dir, w)


func _swing(bone: int, now: Vector3, want: Vector3, w: float) -> void:
	if now.length_squared() < 0.000001 or want.length_squared() < 0.000001 or w <= 0.0:
		return
	_turn_to(bone, Basis(Quaternion.IDENTITY.slerp(Quaternion(now.normalized(), want.normalized()), w)) * _sk.get_bone_global_pose(bone).basis.orthonormalized())


func _turn_to(bone: int, model: Basis) -> void:
	var parent := _sk.get_bone_parent(bone)
	var over := Basis.IDENTITY if parent < 0 else _sk.get_bone_global_pose(parent).basis.orthonormalized()
	_sk.set_bone_pose_rotation(bone, (over.inverse() * model.orthonormalized()).get_rotation_quaternion())
