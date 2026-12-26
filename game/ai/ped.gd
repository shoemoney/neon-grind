extends "actor.gd"
## Pedestrian walking a sidewalk loop. Dives from the skater, cheers combos, sometimes drops cash.

enum { WALK, DIVE, CHEER, FILM, FLEE }

const Alive := preload("alive.gd")
const Wand := preload("wand.gd")

var walk: Rail
var dist := 0.0
var walk_dir := 1.0
var pace := 1.3
var mode := WALK
var mode_t := 0.0
var dive_vel := Vector3.ZERO
var _parked := false
var _awake := false ## near enough to be seen and to keep his distance; far off they all walk through each other for nothing
var loiter := false ## stands with a crowd at a stall or a stop instead of walking a loop
var post := Vector3.ZERO
var _phone: Phone
var _held: Held ## popcorn, a sign, a glow stick: one in five carries something
var mate: Actor ## who he is out with, by the same "pair" in his meta
var _company: Moves.Company ## the one of them who leads has it
var _seen_for := 2.2 ## seconds of cheering
var _news := "" ## what he is about to react to, and when: nobody turns his head in step with everybody else
var _news_t := 0.0
var _act_t := 0.0
var look_id := -1 ## clothing hue index, so twins never bunch up
var stature := 1.0
var _phone_walker := false
var _habit := 0 ## what this one does when something happens, and to pass the time
var _show := 0 ## how many of his AMAZED he has been through about the trick he is watching
var _saw := 0.0 ## seconds until the next trick is news to him again
var _look_t := 0.0 ## and how much longer his eyes stay on the skater
var _winced := 0.0 ## until he starts back from a near miss again
var _down_for := 1.3 ## how long a blow takes him out of what he was doing
var _up_at := 0.0 ## when he gets up again, on the clock of his mode
var _back := 0.0 ## seconds of stepping back he has left
var _probe := 0.0 ## until he feels for the ground in front of his feet again
var _shift := Vector3.ZERO ## where he shuffles to while he waits about, from his post
var _shuffle := 0.0
var _turned := 0.0 ## and how far he turns away from the way he faced
var _faced := INF
var fresh := true ## nobody has seen him yet
var look: Array = [] ## what he looks like: an entry of People.everybody()
var person := -1 ## who he is (Crowd deals them so that nobody stands near his double); -1 is anybody
var _knocked := false
var _looking := false
var _nerve := 1.0 ## seconds of warning this one needs
var _aside := 0.0 ## how far right of the line he walks just now
var _want := 0.0 ## where on the pavement there is room for him
var _near: Array[Node3D] = [] ## whoever is close enough to matter, looked up five times a second
var _off := Vector3.ZERO ## pushed off his line by a shoulder, and on his way back to it
var _was_mode := WALK
var _veer := 0.0 ## round something on the way back to his post
var _blocked := false ## he has to step aside before he can go on
var _haste := 1.0 ## overtaking is done briskly or not at all: nobody walks at a stranger's shoulder
var _floor := 0.0 ## height of the ground above the line, eased
var _rise := 0.0
var _feel := 0.0
var _alive: SkeletonModifier3D ## breath, sway and the rest, while the lens is near (alive.gd)
var _quick := randf_range(0.1, 0.6) ## seconds between something happening and him turning to it
var _noticed := 0.0 ## how long he has had something to look at
var _go := 0.0 ## the speed he is walking at just now: nobody starts or stops in one frame
var _pause_in := randf_range(8.0, 30.0) ## until he stops on his way for a look about
var _pause := 0.0
var _mark := Vector3.INF ## where he was a second ago
var _mark_old := Vector3.INF ## and where he was a second before that
var _mark_t := 0.0
var _stalls := 0 ## seconds in a row without getting anywhere
static var _body: PhysicsShapeQueryParameters3D
var _check_t := 0.0 ## until he who stands still is looked at again: he may have been put inside something
var _held_t := 0.0 ## and how long something solid has been giving him his step back
var _balked := -100.0 ## when he last found no way on, by the clock

const CLEAR := 0.8 ## metres between him and the skater
const BODY := 0.62 ## two people never stand closer than this, middle to middle
const SPACE := 1.15 ## and this much two take who are excited about something
const PASS := 0.85 ## and this is how far they stay apart when they see it coming
const KERB := 2.0 ## as far to the side of the line as there is pavement
## What each habit does while waiting about, and when somebody pulls a trick in front of them.
const PASTIME := [["idle_phone", "idle_phone", "crossed"], ["crossed", "drink", ""], ["talk", "laugh", ""],
	["smoke", "", "crossed"], ["", "talk", "idle_phone"], ["drink", "wave", ""]]
const AMAZED := [["film"], ["point", "watch"], ["cheer", "wow"], ["watch", "laugh"], ["film", "wave"], ["wave", "laugh"]]
const WIDE := ["cheer", "wow", "roar", "point", "watch"] ## both arms out: only with nobody beside him
const CAPTURED := ["watch", "wow"] ## of these; without the bought moves he just stands and looks
const STEP := 0.4 ## no pavement is higher or lower than this one pace further on: that is a wall, or the edge of the Cut
const HUES := [0.0, 0.11, 0.23, 0.36, 0.49, 0.62, 0.75, 0.88]
const CLOTHES := preload("shaders/clothes.gdshader")
static var _cloth: Dictionary = {}
static var _habits := 0


func _init() -> void:
	super()
	collision_mask = 0
	hp = 20.0
	max_hp = 20.0
	pace = randf_range(1.0, 1.7)
	_nerve = randf_range(0.7, 1.15)


func _ready() -> void:
	super()
	stature = randf_range(0.93, 1.07)
	vis.scale = Vector3.ONE * stature
	_habits += 1 # one after the other: neighbours mostly came one after the other too
	_habit = (_habits * 5 + _habits / 6) % AMAZED.size()
	_phone_walker = _habit == 0
	if _habits % 5 == 3 and vis is Humanoid and brolly() == null and not has_meta("pair"): # those who are out in twos talk with their hands
		_held = Held.give(vis as Humanoid, Held.KINDS[(_habits / 5) % Held.KINDS.size()])
		if _held:
			_phone_walker = false
			(vis as Humanoid).shows = _held.what == "popcorn"
			Wand.dress(_held, vis as Humanoid)
	if vis is Humanoid: # nobody is made to scurry or to wade: who walks far off his legs' own pace takes another
		pace = (vis as Humanoid).own_pace(pace)
	dress(look_id if look_id >= 0 else (person if person >= 0 else randi()) % HUES.size())


func make_visual() -> Node3D:
	return Humanoid.create(model, person) if person >= 0 else super()


func brolly() -> Brolly:
	return (vis as Humanoid)._brolly if vis is Humanoid else null


func dress(id: int) -> void:
	look_id = id
	if person >= 0 and is_same(id, person % HUES.size()):
		return # he comes in his own clothes
	if vis.has_method("set_outfit"):
		vis.call("set_outfit", id)
		return
	for mi: MeshInstance3D in vis.find_children("*", "MeshInstance3D", true, false):
		var src := mi.mesh.surface_get_material(0) as StandardMaterial3D
		if src == null or src.albedo_texture == null:
			continue
		if not _cloth.has(src):
			var m := ShaderMaterial.new()
			m.shader = CLOTHES
			m.set_shader_parameter("albedo_tex", src.albedo_texture)
			_cloth[src] = m
		mi.set_surface_override_material(0, _cloth[src])
		mi.set_instance_shader_parameter("hue", HUES[id])
		mi.set_instance_shader_parameter("value", 0.8 + 0.1 * (id % 3))


## The same as for any actor, but a person in the street is watched: he goes on moving much further out and keeps his shape.
func lod() -> void:
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else U.player_pos()
	var to := global_position - eye
	var d := to.length()
	var behind := cam != null and d > 10.0 and to.dot(-cam.global_basis.z) < 0.0
	var off := d > 65.0 or behind
	if off != far:
		far = off
		vis.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT
	vis.visible = d < 80.0 and _fade < UNSEEN
	vis.set("update_rate", 1 if d < 26.0 else (2 if d < 45.0 else 3))
	var h := vis as Humanoid
	if h == null:
		return
	var body: MeshInstance3D = h.get("_mesh")
	if body and d < 55.0 and not h.cheap: # the coarsest mesh is for a dot on the horizon: nearer, sleeves open into flat flaps
		body.lod_bias = maxf(body.lod_bias, 0.55)
	if _alive == null and d < Alive.NEAR and not off:
		_alive = Alive.give(vis)
	if _alive:
		_alive.active = d < Alive.NEAR and mode != DIVE and mode != FLEE and alive


func think(dt: float) -> void:
	var p := U.player_pos()
	var d := global_position.distance_to(p)
	lod()
	_parked = d > 55.0 and far # one the lens still sees walks on: put back on the middle of the line, two of them met inside each other
	if _parked and walk:
		# out of sight: keep them on the loop without paying for movement
		U.place(self, walk.sample(dist))
	# someone pulling a trick nearby turns every head; those who wait about stop for it, of those who walk one in three
	_saw -= dt
	_winced -= dt
	_look_t -= dt
	if d < 22.0 and mode != FLEE:
		var st := U.player_state()
		var trick := st == 2 or st == 4 or (st == 1 and (p.y - global_position.y > 1.0 or d < 11.0))
		if trick or d < 6.0 or (d < 13.0 and U.player_vel().length() > 6.0):
			_look_t = 0.9 + 0.35 * _habit
		if trick and _saw <= 0.0 and mode == WALK and d > 3.0:
			_saw = randf_range(5.0, 9.0)
			if randf() < (0.85 if loiter else 0.33):
				film()
	if vis.has_method("set_look"):
		if _look_t > 0.0 and mode != FLEE:
			_noticed += dt
			if _noticed >= _quick: # eyes, then the head, a moment later for each
				vis.call("set_look", p + Vector3.UP * 1.3)
				_looking = true
		elif _looking:
			_looking = false
			vis.call("clear_look")
	if mode == WALK or mode == FILM or mode == CHEER:
		# will he pass within an arm's length in the next second or so? then move now
		var v := U.player_vel()
		v.y = 0.0
		var to := global_position - p
		to.y = 0.0
		var speed := v.length()
		if speed > 2.5 and absf(p.y - global_position.y) < 2.0:
			var along := to.dot(v) / speed
			var miss := (to - v / speed * along).length()
			if along > -0.3 and along < speed * _nerve and miss < 1.35:
				_dive(to, v)
			elif along > 0.0 and along < speed * 0.3 and miss < 2.6 and speed > 5.0 and _winced <= 0.0 and mode == WALK and not has_meta("pair"):
				_winced = 4.0 # near enough to feel the wind of it: shoulders up, no more
				anim("flinch")
	if mode == DIVE and not _knocked and d < 1.9 and U.player_vel().length() > 7.0 and crowd:
		crowd.call("shave", self)


## Step smartly out of the way: a dodge, never a fall.
func _dive(to: Vector3, v: Vector3) -> void:
	var side := Vector3(-v.z, 0, v.x).normalized()
	if side.dot(to) < 0.0:
		side = -side
	mode = DIVE
	mode_t = 0.0
	_hold_phone(false)
	dive_vel = side * 4.3
	_probe = 0.0
	# everyone startles their own way, and keeps to it
	anim(["startle_hop", "startle_shield", "startle_clutch"][_habit % 3])


func cheer() -> void:
	if mode == WALK and alive:
		_look_round()
		if _tight():
			film()
			return
		var plain := "cheer" if randf() < 0.6 else "taunt"
		if Moves.ready() and not far:
			_hear("roar" if _habit % 2 == 0 else "wow")
		else:
			_seen_for = 2.2
			mode = CHEER
			mode_t = 0.0
			anim(plain)


## The skater has come off in front of him. Without the captured move he just looks.
func pity() -> void:
	if mode == WALK and alive and not far:
		_look_t = 3.0
		if global_position.distance_to(U.player_pos()) < 4.0 or _habit % 3 == 0:
			_hear("show") # close by he makes room first; some get their phones out, they always do
		else:
			_hear("ouch")


func _hear(news: String) -> void:
	if _news == "":
		_news = news
		_news_t = 0.12 + 0.11 * _habit


## A captured move about what he has just seen, together with whoever stands beside him.
func _react(id: String, secs: float) -> bool:
	if not Moves.ready():
		return false
	_hold_phone(false)
	_look_round()
	if _tight() and id != "ouch": # arms in the air need room
		_watch_him()
		return true
	var beside: bool = is_instance_valid(mate) and get_meta("beside", false) and mate.get("mode") == WALK
	var lead: bool = not beside or get_meta("lead", false)
	var both := beside and Moves.pair(vis if lead else mate.vis, mate.vis if lead else vis, id, {"blend": 0.25})
	if not both and not Moves.play(vis, id + ("_a" if _habit % 2 == 0 else "_b"), {"blend": 0.25}):
		return false
	for p: Node in ([self, mate] if both else [self]):
		p.set("mode", CHEER)
		p.set("mode_t", 0.0)
		p.set("_seen_for", secs)
	return true


## He and his mate, while neither has anything else to do. True: his hands and feet are taken care of.
func _keep_company(delta: float) -> bool:
	if not has_meta("pair") or not Moves.ready():
		return false
	if not is_instance_valid(mate):
		mate = null
		for a: Actor in (crowd.get("actors") if crowd else []):
			if a != self and a.get_meta("pair", -1) == get_meta("pair"):
				mate = a
		if mate == null:
			return false
	rotation.y = lerp_angle(rotation.y, float(get_meta("yaw")), 1.0 - exp(-5.0 * delta))
	if mate.get("mode") != WALK or mate.global_position.distance_to(mate.get("post")) > 0.4:
		return false
	if get_meta("lead", false):
		if _company == null:
			_company = Moves.Company.new(vis as Humanoid, mate.vis as Humanoid, false, get_meta("beside"))
		_company.step(delta)
		_hold_phone(Moves.playing(vis) == "phone_a")
	return true


## There is something to see: he stops for it, a moment after the man beside him did.
func film() -> void:
	if mode == WALK and alive and _news == "":
		_news = "show"
		_news_t = randf_range(0.05, 0.75)


func _watch_him() -> void:
	mode = FILM
	mode_t = 0.0
	_show = 0
	_hold_phone(false)
	# whoever is close gives him room first
	var away := global_position - U.player_pos()
	away.y = 0.0
	if (away.length() < 4.0 or away.length() < 9.0 and _habit % 2 == 1) and _solid(global_position + away.normalized() * 0.6) and _solid(global_position + away.normalized() * 0.95):
		_back = 0.6
	else:
		_be_amazed()


## Film it, point, clap, laugh: one after the other, as he does it.
func _be_amazed() -> void:
	var mine: Array = _ways()
	if _show >= mine.size():
		return
	var what: String = mine[_show]
	_show += 1
	_look_round()
	if what in WIDE and _tight():
		what = ["film", "laugh", "wave"][(_habit + _show) % 3] if _held == null else "laugh"
	if not what in CAPTURED:
		anim(what)
	elif Moves.ready():
		Moves.play(vis, what + ("_a" if randf() < 0.5 else "_b"), {"blend": 0.35})
	_hold_phone(what == "film")


## With something in his hand he shows that instead: the sign goes up. Popcorn he just holds on to.
func _ways() -> Array:
	if _held:
		return [] if _held.what == "popcorn" else ["wave", "cheer"]
	return AMAZED[_habit]


## Somebody stands within reach of his arms.
func _tight() -> bool:
	for a: Variant in _near:
		if is_instance_valid(a) and (a as Node3D).global_position.distance_squared_to(global_position) < 2.4:
			return true
	return false


## There is pavement at that place, at the height he stands on.
func _solid(at: Vector3) -> bool:
	return absf(U.ground_y(self, at) - global_position.y) < STEP and not _inside(at)


## The phone is in his hand while he uses it and in his pocket otherwise.
func _hold_phone(on: bool) -> void:
	if on and _phone == null and vis is Humanoid and (vis as Humanoid).skeleton != null:
		_phone = Phone.give(vis as Humanoid)
	if _phone_walker and not on and vis is Humanoid:
		(vis as Humanoid).shows = false
	if _phone:
		if not on and _phone.visible:
			anim("") # or he would go on holding up an empty hand
		_phone.visible = on


## A body's width at his waist and chest runs into something solid. The ground rays cannot tell: they start above head
## height, which is inside a lamp post or a sign, and a ray sees nothing of what it starts in.
func _inside(at: Vector3) -> bool:
	if _body == null:
		_body = PhysicsShapeQueryParameters3D.new()
		var trunk := CapsuleShape3D.new() # a cylinder misses triangle meshes
		trunk.radius = 0.22
		trunk.height = 0.9
		_body.shape = trunk
		_body.collision_mask = 1
	# at two heights: the engine can miss a thin triangle mesh (the loop's face) with a capsule that finds it 5 cm higher
	for up: float in [1.05, 1.1]:
		_body.transform.origin = at + Vector3.UP * up
		if not get_world_3d().direct_space_state.intersect_shape(_body, 1).is_empty():
			return true
	return false


## The nearest place round there with room for him.
func _way_out(at: Vector3) -> Vector3:
	for r: float in [0.3, 0.6, 0.9, 1.3]:
		for k in 8:
			var q := at + Vector3.FORWARD.rotated(Vector3.UP, k * TAU / 8.0) * r
			if not _inside(q) and _solid(q):
				return q
	return at


## Nothing he does takes him into a post, a sign or a shelter, and whoever finds himself in one steps out.
func step(delta: float) -> void:
	var from := global_position
	_move(delta)
	_check_t -= delta
	if far or _parked or mode == DIVE or global_position.distance_squared_to(from) < 0.000001 and _check_t > 0.0:
		return
	_check_t = 0.25
	if not _inside(global_position):
		_held_t = 0.0
		return
	if _inside(from):
		global_position = from.move_toward(_way_out(from), 1.5 * delta)
	else:
		# along it, if only one half of the step runs into it; else not at all
		var to := global_position
		global_position = from
		for half: Vector3 in [Vector3(to.x, to.y, from.z), Vector3(from.x, to.y, to.z)]:
			if Vector2(half.x - from.x, half.z - from.z).length() > 0.3 * delta and not _inside(half):
				global_position = half
				return
	_held_t += delta
	if _held_t > 0.5 and walk and not loiter and mode == WALK: # pressing on into it: back the way he came
		_held_t = 0.0
		_go = 0.0
		turn_round()
		_rejoin() # his place on the line has run on without him: back is back from where he really is
		_balk()


## Turned back again so soon: no way on and none back. He stands a while rather than pace a box a metre long.
func _balk() -> void:
	if U.clock - _balked < 4.0:
		_pause = randf_range(3.0, 6.0)
		_go = 0.0
	_balked = U.clock


## Whoever makes no ground for a second turns about, and if that does no good either he stands, like a person.
func _getting_nowhere(delta: float) -> void:
	if _pause > 0.0: # he stands because he wants to: the second starts when he sets off again, or he would turn back after every look
		_mark_t = 0.0
		_mark = global_position
		_mark_old = Vector3.INF
		return
	_mark_t += delta
	if _mark_t < 1.0:
		return
	_mark_t = 0.0
	var made := Vector2(global_position.x - _mark.x, global_position.z - _mark.z).length()
	var before := _mark_old
	_mark_old = _mark
	_mark = global_position
	if made > 0.3:
		_stalls = 0
		if before.is_finite() and Vector2(global_position.x - before.x, global_position.z - before.z).length() < 0.3: # a second there, a second back: that is no way to go either
			_pause = randf_range(3.0, 6.0)
			_go = 0.0
		return
	_stalls += 1
	if _stalls % 2 == 1:
		turn_round()
	else:
		_pause = randf_range(3.0, 6.0)
		_go = 0.0


func _move(delta: float) -> void:
	if far or _parked:
		_awake = false
	elif not _awake:
		_wake_up()
	if _parked:
		dist += pace * walk_dir * delta
		return
	mode_t += delta
	if _look_t <= 0.0:
		_noticed = 0.0
	_comes_round(U.player_pos())
	var came := _was_mode
	_was_mode = mode
	if _news != "":
		_news_t -= delta
		if _news_t <= 0.0:
			if mode == WALK and alive:
				if _news == "show":
					_watch_him()
				else:
					_react(_news, 3.2 if _news == "ouch" else 3.6)
			_news = ""
	var p := U.player_pos()
	if _looking and not far:
		vis.call("set_look", p + Vector3.UP * 1.3) # every frame: he goes by at ten metres a second
	_keep_clear(p)
	if not far and not (loiter and mode == WALK):
		if mode != WALK and mode != FLEE: # on the pavement _path() does the looking
			_feel -= delta
			if _feel <= 0.0:
				_feel = 0.2
				_look_round()
		_elbow_room(delta)
	if mode == FILM:
		var to := p - global_position
		face(to, delta, 2.5 + 0.6 * _habit)
		if _back > 0.0:
			_back -= delta
			to.y = 0.0
			global_position -= to.normalized() * 0.95 * delta
			if not far:
				pose_move(0.95, delta)
		elif mode_t > 1.3 and _show < _ways().size() and (_show == 0 or vis.get("_action") == "" or mode_t > 2.4):
			_be_amazed()
		if mode_t > 3.4 + 0.4 * _habit or global_position.distance_to(p) < 3.0:
			mode = WALK
			_act_t = 0.0
			_back = 0.0
			_hold_phone(false)
			anim("")
	elif mode == WALK:
		if came != WALK and not loiter:
			_go = 0.0
			_rejoin()
		if loiter:
			var back := post - global_position
			if back.length() > 0.4:
				global_position = _round_things(post, pace * delta) if not far else global_position.move_toward(post, pace * delta)
				face(back.rotated(Vector3.UP, _veer), delta)
				if not far:
					pose_move(pace, delta)
			elif not _keep_company(delta):
				_act_t -= delta
				if _look_t > 0.0 and absf(angle_difference(rotation.y, atan2(global_position.x - p.x, global_position.z - p.z))) > 1.1:
					face(p - global_position, delta, 3.0) # over the shoulder only goes so far
				else:
					_shuffle_about(delta)
				if _act_t <= 0.0:
					_act_t = randf_range(2.0, 5.0)
					var next: String = PASTIME[_habit][randi() % (PASTIME[_habit] as Array).size()] if _held == null else ""
					_hold_phone(next == "idle_phone")
					anim(next)
					if next == "" and _solid(post + _shift):
						_shuffle = 0.5
		elif walk:
			if not far:
				_getting_nowhere(delta)
			var going := 0.0 if (_blocked or _stops(delta)) and not far else pace * _haste
			var was := _go
			_go = going if far else move_toward(_go, going, (3.5 if going < _go or _haste > 1.0 else 1.6) * delta)
			if _alive:
				_alive.set("tip", lerpf(_alive.get("tip"), clampf((_go - was) / maxf(delta, 0.001) * 4.0, -7.0, 7.0), 0.08))
			dist = walk.wrap_dist(dist + _go * walk_dir * delta)
			var target := _path(delta)
			var d := target - global_position
			if _pause > 0.0 and not far:
				d = Vector3.ZERO # who stands, stands: a place that drifted sideways into something was refused for ever
				_rejoin()
			else:
				global_position = global_position.move_toward(target, (pace + 2.0) * delta)
			face(d if d.length() > 0.3 else walk.tangent(dist) * walk_dir, delta)
			if not far:
				pose_move(0.0 if _stalls > 0 or _pause > 0.0 else maxf(_go, 0.7 if absf(_want - _aside) > 0.05 else 0.0), delta)
				if _phone_walker and vis.has_method("current_action") and vis.call("current_action") == "":
					_hold_phone(true)
					(vis as Humanoid).shows = true # "idle_phone" is for those who stand: walking ends it
	elif mode == DIVE:
		dive_vel = dive_vel.move_toward(Vector3.ZERO, 9.0 * delta)
		_probe -= delta
		if _probe <= 0.0: # he does not jump off the edge of anything, nor through a wall
			_probe = 0.08
			_rise = U.ground_y(self, global_position + dive_vel * 0.12)
			var fore := global_position + dive_vel * 0.12 + dive_vel.limit_length(0.3) # his feet reach further than his middle
			var wide := dive_vel.normalized().cross(Vector3.UP) * 0.26
			if not _solid(fore) or not _solid(fore + wide) or not _solid(fore - wide):
				dive_vel = Vector3.ZERO
			if absf(_rise - global_position.y) > STEP:
				dive_vel = Vector3.ZERO
				_rise = global_position.y
		global_position += dive_vel * delta
		global_position.y = move_toward(global_position.y, _rise, 4.0 * delta)
		if not _knocked: # whoever is off his feet falls the way he was pushed
			face(-dive_vel, delta)
		if _up_at > 0.0 and mode_t > _up_at: # he has lain there long enough
			_up_at = 0.0
			anim("getup")
		if mode_t > (_down_for if _knocked else 1.1):
			mode = WALK
			_rise = 0.0
			var was := _knocked
			_knocked = false
			_saw = 4.0
			if randf() < (0.4 if was else 0.2): # shaken: some do not hang about
				flee(p)
			elif was or randf() < 0.5: # and some tell him what they think of it
				mode = CHEER
				mode_t = 0.0
				_seen_for = 2.4
				_look_t = 3.0
				anim("taunt")
	elif mode == FLEE:
		_run(delta)
	elif mode == CHEER:
		face(p - global_position, delta, 3.2 if Moves.playing(vis) != "" else 10.0)
		if mode_t > _seen_for:
			mode = WALK


## His chest follows his head, and only as far as a trunk goes; a man who has not noticed stays as he is.
func _comes_round(p: Vector3) -> void:
	if _alive == null or not _alive.active:
		return
	var turn := 0.0
	if _looking and _noticed > _quick + 0.3:
		var to := p - global_position
		var off := angle_difference(rotation.y, atan2(-to.x, -to.z))
		if absf(off) < 2.2:
			turn = clampf(off * 0.45, -0.6, 0.6)
	_alive.set("turn", turn)


## Now and then somebody on his way stops: for his phone, or just to look. Never two who walk together.
func _stops(delta: float) -> bool:
	if _pause > 0.0:
		_pause -= delta
		if _pause <= 0.0:
			anim("")
		return true
	_pause_in -= delta
	if _pause_in > 0.0 or has_meta("pair") or _held or far or _haste != 1.0:
		return false
	_pause_in = randf_range(14.0, 40.0)
	_pause = randf_range(1.8, 3.5)
	return true


## Where he walks: on the right-hand side of the line, each at his own distance from it, further over where somebody
## walks or stands in front of him, and on the ground that is really there (a ramp's foot may lie on the line).
func _path(delta: float) -> Vector3:
	var at := walk.sample(dist)
	var ahead := walk.tangent(dist) * walk_dir
	var right := Vector3(-ahead.z, 0, ahead.x).normalized()
	if far:
		_off = Vector3.ZERO
		return at + right * _home()
	_feel -= delta
	if _feel <= 0.0:
		_feel = 0.2 if mode == WALK else 0.07
		_look_round()
		_mind_others(at, ahead, right)
		var up := _height(at + right * _aside + _off, at.y)
		if up < -STEP: # past the edge: back to the line
			_want = 0.0
			_off *= 0.5
		if up > -STEP and up < 1.0 and up - _floor < STEP: # else it is a box or a bench, and he does not climb it
			_rise = up
		elif up < -STEP:
			_rise = 0.0
		# something stands in his way: round it, on the side where the pavement goes on
		var next := at + ahead * 0.9
		var there := _height(next + right * _want, next.y)
		if absf(there - up) > 0.07: # a step: he feels for it with every foot
			_feel = 0.05
		_blocked = false
		var speed := 5.4 if mode == FLEE else pace * _haste
		if not _free(at + _off, ahead, right, _want, speed):
			_feel = minf(_feel, 0.1)
			var sides: Array[float] = [_aside, _home(), 0.0, -_home(), _home() + PASS, -_home() - PASS, KERB, -KERB]
			var found := false
			for still: bool in [false, true]: # on the move if he can, else he stops and steps sideways first
				for side in sides:
					if not found and _free(at + _off, ahead, right, side, 0.0 if still else speed):
						_want = side
						_blocked = still
						found = true
			if not found and _slope(at + right * _aside + _off, ahead): # the foot of a ramp across the whole pavement: over it
				_want = _aside
			elif not found: # no way past at all: back where he came from
				turn_round()
				_blocked = true
				_feel = 0.5
				_balk()
				right = -right
	_aside = move_toward(_aside, _want, (3.0 if mode == FLEE else 1.5) * delta)
	_floor = move_toward(_floor, _rise, (1.5 if absf(_floor - _rise) < 0.15 else 4.0) * delta)
	_off = _off.move_toward(Vector3.ZERO, 0.5 * delta)
	return at + right * _aside + Vector3.UP * _floor + _off


## The other way along the line, from where he is: his right is on the other side now.
func turn_round() -> void:
	walk_dir = -walk_dir
	_aside = -_aside
	_want = _aside
	_feel = 0.0


## Back on his way from wherever a dodge, a step back or a push has left him: he goes on from there and feels his way to the line,
## instead of making for his old place straight through what stands between.
func _rejoin() -> void:
	if walk == null or far:
		return
	var right := (walk.tangent(dist) * walk_dir).cross(Vector3.UP).normalized()
	var gone := global_position - walk.sample(dist) - right * _aside - _off
	if Vector2(gone.x, gone.z).length() < 0.15:
		return
	dist = walk.closest(global_position).dist
	right = (walk.tangent(dist) * walk_dir).cross(Vector3.UP).normalized()
	_aside = clampf((global_position - walk.sample(dist)).dot(right), -4.0, 4.0)
	_want = _aside
	_off = Vector3.ZERO
	_feel = 0.0


## Straight to that place, and round whatever stands on the way.
func _round_things(to: Vector3, stride: float) -> Vector3:
	var way := to - global_position
	way.y = 0.0
	_feel -= get_physics_process_delta_time()
	if _feel <= 0.0:
		_feel = 0.12
		_veer = 0.0
		var ahead := way.limit_length(0.7)
		for turn: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8]:
			if _solid(global_position + ahead.rotated(Vector3.UP, turn)) and _solid(global_position + ahead.rotated(Vector3.UP, turn + 0.35)) and _solid(global_position + ahead.rotated(Vector3.UP, turn - 0.35)):
				_veer = turn
				break
	if _veer == 0.0:
		return global_position.move_toward(to, stride)
	return global_position + way.normalized().rotated(Vector3.UP, _veer) * stride


## Nothing stands in his way when he changes to that side of the line while he walks on: not ahead, and not beside him either, or he
## would turn into the very thing he has just gone round.
func _free(at: Vector3, ahead: Vector3, right: Vector3, side: float, speed: float) -> bool:
	var reach := maxf(0.9, speed * 0.4)
	var end := at + ahead * reach
	if not _clear(end, right, side) or absf(_height(end + right * side, end.y)) > 0.22: # a rail can be so thin that it fits between his shoulders
		return false
	var across := absf(side - _aside)
	if across < 0.05 and reach < 1.0:
		return true
	var rate := 3.0 if mode == FLEE else 1.5
	var steps := ceili(maxf(across, reach) / 0.3)
	for i in steps:
		var lat := across * (i + 1) / steps
		var on := at + ahead * minf(reach, speed * lat / rate if across >= 0.05 else reach * (i + 1) / steps)
		if not _clear(on, right, move_toward(_aside, side, lat)):
			return false
	return true


## The ground ahead rises or falls, but nowhere in a step he could not take.
func _slope(from: Vector3, ahead: Vector3) -> bool:
	var last := _height(from, 0.0)
	for i in 3:
		var h := _height(from + ahead * 0.3 * (i + 1), 0.0)
		if absf(h - last) > 0.25:
			return false
		last = h
	return true


## Room for both his shoulders, that far to the side of the line.
func _clear(at: Vector3, right: Vector3, side: float) -> bool:
	if absf(_height(at + right * (side - 0.24), at.y)) > 0.22 or absf(_height(at + right * (side + 0.24), at.y)) > 0.22:
		return false
	return not _inside(at + right * side + Vector3.UP * _floor)


func _height(at: Vector3, line: float) -> float:
	return U.ground_y(self, at + Vector3.UP * 1.2) - line


## His own distance from the line when there is room.
func _home() -> float:
	return 0.35 + 0.11 * _habit


## He comes into sight, or into the street: nobody has looked where he stood until now, and there may be somebody in that very
## place. He starts from the nearest free one, on this side of the line or the other, a little ahead or behind.
func _wake_up() -> void:
	_awake = true
	if loiter and mode == WALK and _inside(post): # his place was given to him in the middle of something
		post = _way_out(post)
		global_position = post
	if walk == null or loiter or mode != WALK or crowd == null:
		return
	var others: Array[Vector3] = []
	for a: Node3D in crowd.get("actors"):
		if a != self and a.has_method("brolly") and (a.get("_awake") or a.get("loiter")) and a.global_position.distance_squared_to(global_position) < 100.0:
			others.append(a.global_position)
	for n in 9: # 0, 1, -1, 2, -2 ... steps along the line
		var there := walk.wrap_dist(dist + PASS * ((n + 1) / 2) * (1 if n % 2 == 1 else -1))
		var at := walk.sample(there)
		var ahead := walk.tangent(there) * walk_dir
		var right := Vector3(-ahead.z, 0, ahead.x).normalized()
		for side: float in [_home(), _home() + PASS, _home() - PASS, _home() - PASS * 2.0]:
			var q := at + right * side
			if others.any(func(o: Vector3) -> bool: return Vector2(o.x - q.x, o.z - q.z).length() < PASS):
				continue
			dist = there
			_aside = side
			_want = side
			_off = Vector3.ZERO
			var up := U.ground_y(self, q + Vector3.UP * 1.2) - at.y
			if up < -STEP or _inside(q + Vector3.UP * maxf(up, 0.0)):
				continue
			_rise = up if up < 1.0 else 0.0
			_floor = _rise
			U.place(self, q + Vector3.UP * _floor)
			return


func _look_round() -> void:
	_near.clear()
	if crowd == null:
		return
	for a: Node3D in crowd.get("actors"):
		if a != self and a.has_method("brolly") and a.global_position.distance_squared_to(global_position) < 20.0: # watchers too, seated or not
			_near.append(a)


## He waits about, and nobody waits on one spot: half a step to the side, half a turn, and back again some time.
func _shuffle_about(delta: float) -> void:
	if _shuffle > 0.0:
		_shuffle -= delta
		var way := post + _shift - global_position
		way.y = 0.0
		if way.length() > 0.03:
			global_position += way.limit_length(0.7 * delta)
			pose_move(0.7, delta)
		if _shuffle <= 0.0:
			_shift = Vector3(randf_range(-0.22, 0.22), 0.0, randf_range(-0.22, 0.22))
			_turned = randf_range(-0.55, 0.55)
		return
	if _faced == INF:
		_faced = float(get_meta("yaw", rotation.y))
	rotation.y = lerp_angle(rotation.y, _faced + _turned, 1.0 - exp(-2.0 * delta))


## Find the gap: right of everybody in front of him if there is pavement left there, else left of them, else he waits.
func _mind_others(at: Vector3, ahead: Vector3, right: Vector3) -> void:
	var home := _home()
	_want = home
	_haste = 1.0
	var taken: Array[float] = []
	for a in _near:
		var to := a.global_position - global_position
		var front := to.dot(ahead)
		if front < -0.7 or front > 3.8 or absf(to.y) > 1.5:
			continue
		var along: bool = a.get("walk") == walk and not a.get("loiter") and float(a.get("walk_dir")) == walk_dir and a.get("mode") == WALK
		if along and absf(to.dot(right)) < 1.2 and front < 2.5:
			# overtaking is brisk, and whoever is overtaken lets him
			# who is faster is who moves faster: past somebody who has stopped for a look he walks on briskly, instead of
			# crawling by as if it were he who is being overtaken
			var mine := 0.0 if _pause > 0.0 else pace
			var faster: bool = mine > (0.0 if float(a.get("_pause")) > 0.0 else float(a.get("pace")))
			_haste = 1.4 if faster else 0.8
			if not faster:
				continue
		taken.append((a.global_position - at).dot(right))
	taken.sort()
	for lat in taken:
		if absf(lat - _want) < PASS:
			_want = lat + PASS
	if _want > KERB:
		_want = home
		taken.reverse()
		for lat in taken:
			if absf(lat - _want) < PASS:
				_want = lat - PASS
		if _want < -KERB:
			_want = clampf(_aside, -KERB, KERB)
			_haste = 0.25


## Shoulders are solid. Somebody waiting there keeps his place; two who walk give way by half each.
func _elbow_room(delta: float) -> void:
	for a: Variant in _near:
		if not is_instance_valid(a):
			continue
		var other := a as Node3D
		var gap := global_position - other.global_position
		if absf(gap.y) > 1.5:
			continue
		gap.y = 0.0
		var d := gap.length()
		if d >= BODY:
			if d < SPACE and (mode == FILM or mode == CHEER) and _solid(global_position + gap / d * 0.35): # whoever cheers wants room for it, and takes it bit by bit
				global_position += gap / d * 0.5 * delta
			continue
		var out := gap / d if d > 0.02 else global_basis.x
		var push := out * (BODY - d) * (1.0 if other.get("loiter") and other.get("mode") == WALK else 0.5)
		global_position += push
		_off = (_off + push).limit_length(1.4)


## Nobody is ever skated through: brushed aside when he is slow, bowled over to one side when he is not.
func _keep_clear(p: Vector3) -> void:
	var off := global_position - p
	if absf(off.y) > 1.6:
		return
	off.y = 0.0
	var d := off.length()
	if d >= CLEAR:
		return
	var v := U.player_vel()
	v.y = 0.0
	if v.length() > 3.0 and not _knocked:
		_bumped()
	var out := off / d if d > 0.05 else Vector3(-v.z, 0, v.x).normalized()
	# out of his path rather than along it
	if v.length() > 1.0:
		var across := out - v.normalized() * out.dot(v.normalized())
		out = across.normalized() if across.length() > 0.1 else Vector3(-v.z, 0, v.x).normalized()
	if out.length() < 0.5:
		out = Vector3.RIGHT
	global_position += out * (CLEAR - d)


## Something violent nearby: get out of there.
func flee(from: Vector3) -> void:
	if mode == DIVE or mode == FLEE or not alive:
		return
	_hold_phone(false)
	if walk == null and crowd:
		walk = crowd.call("nearest_walk", global_position)
		if walk:
			dist = walk.closest(global_position).dist
	mode = FLEE
	mode_t = randf_range(-1.0, 0.0)
	if walk:
		var away := global_position - from
		walk_dir = 1.0 if walk.tangent(dist).dot(away) >= 0.0 else -1.0
		_rejoin()
	anim("startle_hop")


## Along the sidewalk, away from the trouble: they stay on ground they can actually run on.
func _run(delta: float) -> void:
	if walk == null or mode_t > 4.0:
		mode = WALK
		_act_t = 0.0
		return
	# a beat to take it in before they bolt
	var speed := 5.4 * clampf((mode_t + 1.2) * 2.0, 0.0, 1.0)
	if speed > 2.0 and vis.get("_action") == "startle_hop": # now his legs run
		anim("")
	if _blocked and not far:
		speed = 0.0
	dist = walk.wrap_dist(dist + speed * walk_dir * delta)
	var target := _path(delta)
	var way := target - global_position
	global_position = global_position.move_toward(target, (speed + 3.0) * delta)
	face(way if way.length() > 0.3 else walk.tangent(dist) * walk_dir, delta)
	if not far:
		pose_move(maxf(speed, 1.5), delta)


## Actually hit: goes over, rolls and gets back up.
func _bumped() -> void:
	if _knocked:
		return
	mode = DIVE
	mode_t = 0.0
	_knocked = true
	_hold_phone(false)
	var v := U.player_vel()
	v.y = 0.0
	var side := Vector3(-v.z, 0, v.x).normalized()
	if side.dot(global_position - U.player_pos()) < 0.0:
		side = -side
	dive_vel = v * 0.45 + side * 2.2
	_probe = 0.0
	# the way the blow comes from decides how he goes over; a slow one only makes him stagger
	var blow := global_basis.inverse() * dive_vel
	if v.length() > 5.5 and vis is Humanoid:
		(vis as Humanoid)._fell = "side" if absf(blow.x) > absf(blow.z) * 1.6 else ("back" if blow.z > 0.0 else "front")
		anim("fall")
		_up_at = 1.5 + 0.12 * _habit
		_down_for = _up_at + 1.4
	else:
		_up_at = 0.0
		_down_for = 1.3
		anim("stagger")
	U.sfx_at("punch_light", global_position, -8.0)
	U.react("boo", global_position)
	if randf() < 0.2:
		G.add_money(randi_range(2, 12))
		U.burst(aim_point(), "cash")
		U.sfx_at("money", global_position)
	if crowd:
		crowd.call("notify_bump", self)


## Peds never die: a hit just sends them diving.
func take_hit(_damage: float, impulse: Vector3, _source: String) -> void:
	_bumped()
	dive_vel = Vector3(impulse.x, 0, impulse.z).limit_length(6.0)
