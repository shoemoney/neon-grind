class_name Crowd
extends Node3D
## Owns every NPC: peds, gangsters, cops, drones and the boss. Spreads AI ticks over frames.

signal actor_downed(actor: Node3D)
signal boss_defeated

const U := preload("ai_util.gd")
const PedT := preload("ped.gd")
const FanT := preload("fan.gd")
const AudienceT := preload("audience.gd")
const GangsterT := preload("gangster.gd")
const DroneT := preload("drone.gd")
const BossT := preload("boss.gd")
const Fx := preload("fx.gd")
const HeldT := preload("res://player/held.gd")
const THINK_SLICES := 12 ## every actor thinks 10 times a second
const MAX_ATTACKERS := 2 ## fists or guns: nobody can read three at once
const BEAT_MS := 450 ## least time between two wind-ups starting
const BREATH_MS := 350 ## and the gap after one ends

var actors: Array = []
var music_lock := false
var auto_populate := true
var ambient_gangs := true
var ped_count := 20 ## and up to 12 stand about in knots: 28 of our own can walk in, 32 of the bought ones, and with more than that about somebody is there twice
var cluster_size := 4
var _clusters: PackedVector3Array = []
var auto_variants := true ## give unnamed thugs a mix of roles
var audience: AudienceT ## who watches him at the skate spots
var _cursor := 0
var _spawned: Dictionary = {}
var _strike := 0
var _strike_t := 0
var _tokens: Array = []
var _next_ms := 0
var _queue: Dictionary = {} ## instance id -> [first asked, last asked, ranged]
var _shave_ms := -10000
var _panic_ms := -10000
var _bumps := 0
var _bump_t := 0.0
var _pop_t := 0.0
var _gang_cool := 0.0
var _stock_t := 0.0
var _due: Array[Dictionary] = [] ## arrivals waiting for their frame
var _seat_ms := 0
var scenes := true ## guards taking a gang member, a march with flags: seen from down the street (Street, below)
var _arrest: Street
var _march: Street
var _arrest_in := 25.0 ## seconds until the next one may happen
var _march_from := -1.0 ## where on the pavement loop the march goes; -2: no level stretch


func _ready() -> void:
	add_to_group("crowd")
	G.combo_banked.connect(_on_combo)
	G.bailed.connect(_on_bail)
	audience = AudienceT.new()
	audience.name = "Audience"
	audience.setup(self)
	add_child(audience)


## Body names double as kinds: a "gunner" is a thug with the pistol variant, so missions, heat and
## defeat goals (which count kind "thug") always see it.
const ALIASES := {"brawler": "", "gunner": "pistol", "pistol": "pistol", "brute": "brute", "rider": "rider"}


## Everything a fight will ever need, made and drawn once behind the loading screen: motion clips, a
## shelf of finished bodies, one of every enemy with its telegraphs and flashes. Await it:
##   await Crowd.warm_up(self, ahead)      parent: any node in the tree; at: a spot the camera can see
## Costs a few seconds of loading and nothing in play.
static var _kept: Dictionary = {}


static func _keep_materials(g: GeometryInstance3D) -> void:
	var held: Array = [g.material_override, g.material_overlay]
	var mesh: Mesh = (g as MeshInstance3D).mesh if g is MeshInstance3D else null
	if g is GPUParticles3D:
		held.append((g as GPUParticles3D).process_material)
		mesh = (g as GPUParticles3D).draw_pass_1
	if mesh:
		for i in mesh.get_surface_count():
			held.append(mesh.surface_get_material(i))
	for m: Variant in held:
		if m is Material:
			_kept[(m as Material).get_instance_id()] = m


static func warm_up(parent: Node, at: Vector3 = Vector3.INF) -> void:
	var tree := parent.get_tree()
	var cam := parent.get_viewport().get_camera_3d()
	if not at.is_finite():
		at = cam.global_position - cam.global_basis.z * 8.0 + Vector3.DOWN * 1.5 if cam else Vector3.ZERO
	# a scene nobody holds is dropped again: keep every one a fight can ask for
	for path: String in ["boss", "drone", "enforcer", "thug", "brawler", "gunner", "brute", "rider", "cars/car_cop", "cars/car_lux", "cars/drone", "throne", "arena_props"] + Array(Humanoid.STREET):
		var full := "res://assets/models/%s.glb" % path
		if ResourceLoader.exists(full):
			_kept[full] = load(full)
	if People.ready():
		for who: String in People.WHO:
			People.scene(who)
		for name_ in Held.KINDS + Held.FAN_KINDS + PackedStringArray(["chair"]):
			Held.mesh(name_)
	# the tracks a fight switches to, which would otherwise be read from disk as it starts
	for track: String in ["boss", "chase"]:
		for layer: String in ["bed", "bass", "drums"]:
			var song := "res://assets/music/%s_%s.ogg" % [track, layer]
			if ResourceLoader.exists(song):
				_kept[song] = load(song)
	# baking a captured clip takes milliseconds: do all the ones bodies can pick, not on the first punch
	var baked := 0
	var source := load("res://player/humanoid.gd") as GDScript
	var clips := load("res://player/mocap.gd") as GDScript if ResourceLoader.exists("res://player/mocap.gd") else null
	if source and clips and source.can_instantiate():
		for id: String in clips.call("ids"):
			if id.begins_with("skate"):
				continue
			for name_: String in ([id] if id.ends_with("_m") else [id, id + "_m"]):
				source.call("_baked", name_)
			# a fixed number a frame, not a time budget: loading then takes the same frames on every machine
			baked += 1
			if baked % 3 == 0:
				await tree.process_frame
	U.clear_shelf()
	while U.restock():
		await tree.process_frame
	# on camera for a few frames, so meshes, textures and pipelines reach the GPU
	var stage := Node3D.new()
	parent.add_child(stage)
	stage.global_position = at
	var bodies := U.shelf_bodies()
	for i in bodies.size():
		stage.add_child(bodies[i])
		bodies[i].position = Vector3((i % 9 - 4) * 0.9, 0, -(i / 9) * 1.2)
		if at.y < -30.0:
			await tree.process_frame # behind the title: one a frame
	# Voss's after-images: seen once here, then kept hidden until his last phase
	var crowd := tree.get_first_node_in_group("crowd") as Crowd
	var ghosts: Array[Node3D] = []
	if crowd:
		ghosts = BossT.stock_ghosts(crowd)
	for i in ghosts.size():
		ghosts[i].global_position = at + Vector3(i - 1.0, 0, -1.0)
		ghosts[i].visible = true
		if at.y < -30.0:
			await tree.process_frame # behind the title: one a frame
	for i in 6:
		await tree.process_frame
	for g in ghosts:
		g.visible = false
	for b: Node3D in bodies:
		stage.remove_child(b)
		b.transform = Transform3D(Basis.from_scale(b.scale), Vector3.ZERO)
	stage.queue_free()
	if crowd:
		var i := 0
		for kind: String in ["brawler", "gunner", "rider", "brute", "enforcer", "drone", "ped", "boss"]:
			crowd.spawn(kind, at + Vector3((i - 3.5) * 1.3, 0.1, 0), {"tag": "warm", "shield": kind == "enforcer"})
			i += 1
			await tree.process_frame
		for n in 8:
			await tree.process_frame
		# a material's compiled shader goes when its last user does: hold on to every one they wore
		for a: Actor in crowd.actors:
			if a.tag == "warm":
				for n: Node in a.find_children("*", "GeometryInstance3D", true, false):
					_keep_materials(n as GeometryInstance3D)
		crowd.clear("warm")
		await tree.process_frame
	while U.restock():
		await tree.process_frame
	U.made_live = 0


func _exit_tree() -> void:
	U.clear_shelf()


func spawn(kind: String, pos: Vector3, opts: Dictionary = {}) -> Actor:
	if ALIASES.has(kind):
		opts = opts.merged({"variant": ALIASES[kind]})
		kind = "thug"
	elif kind.begins_with("ped") and kind != "ped2":
		kind = "ped"
	var a: Actor
	match kind:
		"ped", "ped2":
			a = FanT.new() if opts.has("fan") else PedT.new()
		"drone":
			a = DroneT.new()
			a.set("heavy", opts.get("heavy", false))
		"boss":
			a = BossT.new()
			a.set("center", opts.get("center", pos))
			(a as BossT).boss_defeated.connect(boss_defeated.emit)
		_:
			a = GangsterT.new()
			a.set("guard", opts.get("guard", false))
			a.set("guard_radius", opts.get("radius", 14.0))
			a.set("shield", opts.get("shield", false))
			a.set("rookie", opts.get("rookie", false)) # for a first fight: one slow blow at a time, a long gold ring
			if opts.has("gunner"):
				a.set("gunner", opts.gunner)
			_assign(a, kind, opts)
	a.kind = kind
	if a is PedT:
		var ped := a as PedT
		ped.look = _next_person(pos, opts.has("post") and not opts.has("fan"), AudienceT.SITTERS if opts.get("seat", false) else PackedStringArray())
		ped.model = ped.look[0]
		ped.person = ped.look[1]
		if opts.has("fan"):
			ped.set("aud", opts.fan)
			ped.set("seat", opts.seat)
			ped.set("spot_yaw", opts.yaw)
		if opts.has("post"):
			ped.loiter = true
			ped.post = opts.post
			ped.set_meta("cluster", opts.cluster)
			ped.rotation.y = opts.yaw
			for o: Actor in actors: # whoever is walking by just there looks for his way round
				if o is PedT and not (o as PedT).loiter and o.global_position.distance_squared_to(pos) < 1.0:
					o.set("_awake", false)
			for key: String in ["pair", "lead", "beside", "yaw"]:
				if opts.has(key):
					ped.set_meta(key, opts[key])
		elif opts.has("walk"):
			ped.walk = opts.walk
			ped.dist = opts.dist
			ped.walk_dir = 1.0 if randf() < 0.5 else -1.0
			# doubles go the same way at the same pace, so they never meet
			var face_: int = absi(str(ped.look[3]).hash()) % 97
			ped.walk_dir = 1.0 if face_ % 2 == 0 else -1.0
			ped.pace = 1.05 + 0.6 * fposmod(face_ * 0.618, 1.0)
	a.tag = opts.get("tag", "")
	if kind == "enforcer":
		a.hp = 65.0 # vest and helmet: one bash at cruising speed is not enough
	a.hp = opts.get("hp", a.hp)
	a.max_hp = a.hp
	a.crowd = self
	a.position = pos
	add_child(a)
	a.reset_physics_interpolation()
	actors.append(a)
	a.add_to_group("npcs") # the minimap, hints and camera look here
	a.tree_exiting.connect(_forget.bind(a)) # whoever frees him, nobody may be left holding a dead reference
	return a




## Everybody the bought cast can play: [kind, body]. Our own sculpts stay out: beside these they look like dolls.
const STROLL: PackedStringArray = ["ped34", "ped36", "ped37"] ## those of the staff who may be on their way home: no apron
const TWINS := 27.0 ## metres between two of one body; the looser the likeness, the closer they may come (People.likeness)
static var _dealt: Dictionary = {} ## who has been out how often, so that everybody gets his turn


## How far the nearest double of `who` is from there, twins counted in full; 60 when there is none.
static func _double(who: Array, pos: Vector3, among: Array[PedT], me: PedT = null) -> float:
	var gap := 60.0
	for a in among:
		if a != me and not a.look.is_empty():
			var d := a.global_position.distance_to(pos)
			if d < gap:
				gap = minf(gap, d * People.likeness(who, a.look))
	return gap


## Of all who could come, one whose nearest double is furthest away: an entry of People.everybody().
func _next_person(pos: Vector3, at_stall: bool, only: PackedStringArray = []) -> Array:
	var out: Array[PedT] = []
	var about := {} # how many of him are in the city now, near or far: they all wander
	for a: Actor in actors:
		if a is PedT and not (a as PedT).look.is_empty():
			about[a.look[2]] = int(about.get(a.look[2], 0)) + 1
			if a.global_position.distance_squared_to(pos) < 3600.0:
				out.append(a as PedT)
	# cooks and waiters wait at a counter, one here and one there
	var staff := at_stall and randf() < 0.45 and not out.any(func(a: PedT) -> bool: return a.model in People.STAFF and a.global_position.distance_to(pos) < 14.0)
	var best: Array = []
	var top := -INF
	var all := People.everybody()
	var first := randi() % all.size()
	for i in all.size(): # a hundred lines, a tenth of what his body costs to build
		var p: Array = all[(first + i) % all.size()]
		if p[6] and not staff and not p[2] in STROLL:
			continue
		if not only.is_empty() and not p[2] in only:
			continue
		var twin := _double(p, pos, out)
		var gap := minf(twin, 45.0) - 4.0 * int(_dealt.get(p[2], 0)) + randf() * 5.0
		gap -= 200.0 * int(about.get(p[2], 0)) # the same man twice only if everybody else is out already
		if twin < TWINS: # and nobody in his coat or with his face right beside him
			gap -= 40.0 if twin > 18.0 else 140.0
		if p[6] and not staff: # rather somebody in clothes of his own
			gap -= 25.0
		elif staff and p[6]:
			gap += 200.0
		if gap > top:
			top = gap
			best = p
	if best.is_empty(): # none of those in this build
		return _next_person(pos, at_stall)
	_dealt[best[2]] = int(_dealt.get(best[2], 0)) + 1
	return best


const MIX: PackedStringArray = ["", "pistol", "rider", "", "brute", ""] ## slot 3 wears the thug body
const IDLES: PackedStringArray = ["talk", "talk", "spray", "lean", "taunt", "lean"]


## Variant, flank and pre-fight activity, cycled per tag so every crew is mixed.
func _assign(a: Actor, kind: String, opts: Dictionary) -> void:
	var tag: String = opts.get("tag", "")
	var n: int = _spawned.get(tag, 0) if count(tag) > 0 else 0
	_spawned[tag] = n + 1
	a.set("role", [0, -1, 1][n % 3])
	a.set("slot", n % 6)
	a.set("activity", opts.get("activity", IDLES[n % IDLES.size()]))
	if kind != "thug":
		return
	var variant: String = opts.get("variant", MIX[n % MIX.size()] if auto_variants and not opts.has("gunner") else "")
	variant = ALIASES.get(variant, variant) if not opts.get("rookie", false) else ""
	if opts.get("gunner", false) and variant == "":
		variant = "pistol"
	a.set("variant", variant)
	if variant == "brute":
		a.hp = 80.0
	elif variant == "rider":
		a.hp = 30.0


## Wake the rest of a crew, each a beat apart.
func alert_crew(who: Actor) -> void:
	var delay := 0.1
	for a: Actor in actors:
		if a != who and a.alive and a is GangsterT and a.tag == who.tag and a.global_position.distance_to(who.global_position) < 24.0:
			var mate := a as GangsterT
			if mate.mode == 0 and mate.alert_in < 0.0:
				mate.alert_in = delay
				delay += 0.12


## How many of this crew wear that body.
func wearing(body: String, tag: String) -> int:
	var n := 0
	for a: Actor in actors:
		if a.alive and a.tag == tag and a.model == body:
			n += 1
	return n


func nearest_mate(who: Actor) -> Node3D:
	var best: Node3D = null
	var bd := 36.0
	for a: Actor in actors:
		if a != who and a.alive and a.kind == who.kind:
			var d := a.global_position.distance_squared_to(who.global_position)
			if d < bd:
				bd = d
				best = a
	return best


## A flying body takes two men down with it, no more, and those two take nobody: everyone else it brushes is
## knocked aside and stays in the fight. Without that limit one bash ran through a crew of twelve in two seconds.
const PINS := 2


func bowl(flyer: Actor, vel: Vector3) -> void:
	for a: Actor in actors.duplicate():
		if a.alive and a is GangsterT and a != flyer:
			var d := a.global_position - flyer.global_position
			if d.x * d.x + d.z * d.z < 1.7 and absf(d.y) < 1.8 and not flyer.brushed.has(a.get_instance_id()):
				flyer.brushed[a.get_instance_id()] = true
				var man := a as GangsterT
				var push := Vector3(vel.x, 0, vel.z) * 0.85 + Vector3.UP * 2.4
				U.sfx_at("land_hard", a.global_position, 0.0, 0.8)
				# a brute is a wall: he rocks, his shield swings wide, and that is your opening
				if flyer.pins < PINS and flyer._blow != "swept" and man.variant != "brute":
					flyer.pins += 1
					a.take_hit(100.0, push, "pin")
				else:
					man.jostle(push)


## Count takedowns from one launch (the bashed and everyone they bowl over); three is a strike.
func _count_strike(source: String) -> void:
	if source != "bash" and source != "pin":
		return
	var now := U.now_ms()
	# a fresh swing starts over, but one swing that catches two bodies on its way round counts both
	if now - _strike_t > (2000 if source == "pin" else 220):
		_strike = 0
	_strike_t = now
	_strike += 1
	if _strike == 3:
		U.strike("Strike x3", 300)
		G.toast.emit("STRIKE X3", "good")
		U.sfx("combo_big")


## Spawn soon: one actor a frame, in order. For crowds and anything nobody holds on to.
func arrive(kind: String, pos: Vector3, opts: Dictionary = {}) -> void:
	_due.append({"kind": kind, "pos": pos, "opts": opts})


func spawn_wave(kind: String, count_: int, center: Vector3, radius: float, tag: String) -> Array:
	var out: Array = []
	var a0 := randf() * TAU
	for i in count_:
		var a := a0 + TAU * i / count_
		var p := center + Vector3(cos(a), 0, sin(a)) * radius * randf_range(0.7, 1.0)
		p.y = center.y + 0.1
		out.append(spawn(kind, p, {"tag": tag}))
		Fx.pop(p + Vector3.UP, U.MAGENTA, 1.5)
	return out


func _forget(a: Actor) -> void:
	actors.erase(a)
	_tokens.erase(a)


## Voss, while he is standing.
func boss() -> Actor:
	for a: Actor in actors:
		if a.kind == "boss" and a.alive:
			return a
	return null


## Living actors with this tag ("" = all).
func count(tag: String = "") -> int:
	var n := 0
	for a: Actor in actors:
		if a.alive and (tag == "" or a.tag == tag):
			n += 1
	return n


func counts() -> Dictionary:
	var out: Dictionary = {}
	for a: Actor in actors:
		out[a.tag] = int(out.get(a.tag, 0)) + 1
	return out


func clear(tag: String) -> void:
	_due = _due.filter(func(d: Dictionary) -> bool: return tag != "" and (d.opts as Dictionary).get("tag", "") != tag)
	for i in range(actors.size() - 1, -1, -1):
		var a: Actor = actors[i]
		if tag == "" or a.tag == tag:
			release_token(a)
			actors.remove_at(i)
			a.remove_from_group("npcs")
			a.queue_free()


## One of them connected: the others let him recover before anybody else has a go.
func landed() -> void:
	_next_ms = maxi(_next_ms, U.now_ms() + 1200)


## Who may attack now. Whoever has waited longest goes first, one wind-up per beat, a breath after
## each exchange, and never two shooters at once: so a crew takes turns and the skater can read it.
func request_token(a: Node, ranged: bool = false) -> bool:
	for i in range(_tokens.size() - 1, -1, -1):
		if not is_instance_valid(_tokens[i]):
			_tokens.remove_at(i)
	if a in _tokens:
		return true
	if a.get("rookie") == true and not _tokens.is_empty():
		return false # they take turns, one man at a time
	var now := U.now_ms()
	var id := a.get_instance_id()
	var ask: Array = _queue.get(id, [now, now, ranged])
	if now - int(ask[1]) > 500:
		ask[0] = now
	ask[1] = now
	ask[2] = ranged
	_queue[id] = ask
	var shooter := false
	for t: Node in _tokens:
		shooter = shooter or t.get("gunner") == true
	if _tokens.size() >= MAX_ATTACKERS or now < _next_ms:
		return false
	if ranged and shooter:
		return false
	for other: int in _queue.keys():
		var q: Array = _queue[other]
		if now - int(q[1]) > 1000:
			_queue.erase(other)
		elif other != id and now - int(q[1]) < 250 and int(q[0]) < int(ask[0]) and not (q[2] and shooter):
			return false
	_queue.erase(id)
	_next_ms = now + BEAT_MS
	_tokens.append(a)
	return true


## How many are in the fight just now.
func fighting() -> int:
	var n := 0
	for a: Actor in actors:
		if a.alive and a is GangsterT and (a as GangsterT).mode != GangsterT.IDLE and not a.far:
			n += 1
	return n


## Somebody has it in hand: the others stand a step darker meanwhile.
func has_turn(a: Node) -> bool:
	return a in _tokens


func turn_taken() -> bool:
	return not _tokens.is_empty()


## Those who wait are part of the fight: every half second or so one of them feints, shoves, throws something or changes
## his place. Beginners' first men do none of it.
const THROW_GAP := 4.5
const SHOVE_GAP := 5.0
var _bit_at := 0.0
var _calm := 0.0
var _throw_at := 0.0
var _shove_at := 0.0
var bits: Dictionary = {} ## what they did so far, for tests


func _direct() -> void:
	var lies := U.player_down_now()
	if _lay and not lies and G.hp > 0.0 and is_instance_valid(G.player):
		_greet()
	_lay = lies
	# one real threat, always: when nobody has asked for the turn, somebody is sent (not somebody with a rock half thrown)
	if not _tokens.is_empty() or U.now_ms() < _next_ms or not is_instance_valid(G.player) or U.player_down_now():
		_calm = U.clock
	elif U.clock - _calm > 0.3:
		_calm = U.clock
		var at := U.player_pos()
		var next: GangsterT = null
		for a: Actor in actors:
			if a.alive and a is GangsterT and not a.far and (a as GangsterT).mode == GangsterT.CHASE and not (a as GangsterT).rookie and (a as GangsterT).cool < 4.0 and (a as GangsterT).bit != "throw" and a.tag != "police" and a.global_position.distance_squared_to(at) < 100.0:
				if next == null or a.global_position.distance_squared_to(at) < next.global_position.distance_squared_to(at):
					next = a as GangsterT
		if next:
			next.cool = 0.0
			next.bit = ""
	if U.clock < _bit_at or not is_instance_valid(G.player) or U.player_down_now():
		return
	_bit_at = U.clock + randf_range(0.32, 0.6)
	var p := U.player_pos()
	var best: GangsterT = null
	for a: Actor in actors:
		if not a.alive or not a is GangsterT or a.far:
			continue
		var g := a as GangsterT
		if g.spare() and g.global_position.distance_squared_to(p) < 100.0 and (best == null or g.bit_at < best.bit_at):
			best = g
	if best == null:
		return
	var d := best.global_position.distance_to(p)
	var v := U.player_vel()
	var slow := Vector2(v.x, v.z).length() < 3.0
	var what := ["feint", "feint", "step", "circle"][randi() % 4] as String
	if best.tag != "boss_wave":
		if slow and d < 4.6 and U.clock > _shove_at and randf() < 0.5 and _close(best, p) < 2:
			what = "shove"
			_shove_at = U.clock + SHOVE_GAP
		elif d > 3.0 and U.clock > _throw_at and fighting() >= 3 and U.warnings() == 0 and randf() < 0.55:
			what = "throw"
			_throw_at = U.clock + THROW_GAP
	bits[what] = int(bits.get(what, 0)) + 1
	best.do_bit(what)


## Men other than `who` within 2.5 m of `at`, or on their way in: two is all that may stand there.
func _close(who: Actor, at: Vector3) -> int:
	var n := 0
	for a: Actor in actors:
		if a != who and a.alive and a is GangsterT and (has_turn(a) or a.global_position.distance_squared_to(at) < 6.25):
			n += 1
	return n


## The board comes round: whoever waits just outside its reach hops back out of the way of it.
func dodge_back(at: Vector3, way: Vector3, meant: Array) -> void:
	var n := 0
	for a: Actor in actors:
		var g := a as GangsterT
		if g == null or n >= 2 or g in meant or not g.idle_hands():
			continue
		var to := g.global_position - at
		to.y = 0.0
		if to.length() > 2.4 and to.length() < 4.6 and way.angle_to(to) < 1.4:
			if n == 0:
				g._wince_t = 0.35
				g.anim("dodge")
			else: # the second a beat later and another way: two in one shape read as a copy
				g.hop_back(0.22, "flinch")
			n += 1


## At most two big warnings lie on the ground at once, whoever paints them. Whoever has one keeps it.
const BIG := 2
var _warns: Dictionary = {} ## instance id -> clock of the last request


func may_warn(a: Node) -> bool:
	var id := a.get_instance_id()
	for other: int in _warns.keys():
		if U.clock - float(_warns[other]) > 0.12:
			_warns.erase(other)
	if not _warns.has(id) and maxi(_warns.size(), U.warnings()) >= BIG:
		return false
	_warns[id] = U.clock
	return true


## A blow landed on `man`: the mate next to him starts back from it, the next two step in for him. Nobody watches.
func witness(man: Actor, push: Vector3) -> void:
	var near: Array[GangsterT] = []
	for a: Actor in actors:
		if a != man and a.alive and a is GangsterT and a.global_position.distance_squared_to(man.global_position) < 49.0:
			near.append(a as GangsterT)
	near.sort_custom(func(a: GangsterT, b: GangsterT) -> bool:
		return a.global_position.distance_squared_to(man.global_position) < b.global_position.distance_squared_to(man.global_position))
	for i in mini(near.size(), 3):
		if i == 0:
			near[i].wince(man.global_position, push)
		else:
			near[i].step_in(0.08 * i)


## Two men and a blow need room: whoever stands within a step and a half of it is shoved or steps back, out of the picture.
func stand_clear(man: Actor, at: Vector3, struck: Dictionary, way: Vector3) -> void:
	for a: Actor in actors:
		if a == man or not a.alive or not a is GangsterT or struck.has(a.get_instance_id()):
			continue
		var off := a.global_position - man.global_position
		var mine := a.global_position - at
		off.y = 0.0
		mine.y = 0.0
		if not man.alive and off.length() > 0.6 and off.angle_to(Vector3(way.x, 0, way.z)) < 0.7:
			continue # in the line of flight: he gets the body
		if minf(off.length(), mine.length()) < 1.7 and absf(a.global_position.y - man.global_position.y) < 1.6:
			(a as GangsterT).give_way(mine.normalized() if mine.length() > 0.1 else off.normalized())


## He is getting up: one of them has been waiting for that. He owes him a long warning.
func _greet() -> void:
	var p := U.player_pos()
	var next: GangsterT = null
	for a: Actor in actors:
		if a.alive and a is GangsterT and a.tag != "police" and (a as GangsterT).may_greet() and absf(a.global_position.y - p.y) < 1.5:
			if next == null or a.global_position.distance_squared_to(p) < next.global_position.distance_squared_to(p):
				next = a as GangsterT
	if next and next.global_position.distance_to(p) < 5.5 and _tokens.is_empty():
		_tokens.append(next)
		_next_ms = U.now_ms() + BEAT_MS
		next.greet()


var _lay := false


func release_token(a: Node) -> void:
	if a in _tokens:
		_tokens.erase(a)
		_next_ms = maxi(_next_ms, U.now_ms() + BREATH_MS)


## Deal out the places round the skater twice a second: each place in turn goes to whoever stands nearest to
## it, so nobody crosses the ring to reach his, and no two men ever hold the same one.
func seat_ring() -> void:
	var now := U.now_ms()
	if now < _seat_ms:
		return
	_seat_ms = now + 500
	var p := U.player_pos()
	var free: Array[GangsterT] = []
	for a: Actor in actors:
		if a is GangsterT and a.alive:
			var g := a as GangsterT
			if g.mode != GangsterT.IDLE and g.global_position.distance_squared_to(p) < 400.0:
				free.append(g)
			else:
				g.seat = -1
	var front := U.player_facing()
	var sits: Dictionary = {} ## angle in the ring -> the body that stands there
	for n in GangsterT.RING.size():
		if free.is_empty():
			return
		var r: float = GangsterT.RING_R if n < GangsterT.INNER else GangsterT.RING_BACK
		var spot := p + front.rotated(Vector3.UP, deg_to_rad(GangsterT.RING[n])) * r
		var best: GangsterT = null
		var low := INF
		for g in free:
			# gunners belong at the back; whoever has the place keeps it unless somebody is clearly nearer
			var cost := g.global_position.distance_to(spot) - (1.5 if g.seat == n else 0.0) + (4.0 if g.gunner and n < GangsterT.INNER else 0.0)
			# never two of one sculpt side by side
			for at: float in sits:
				if sits[at] == g.model and absf(wrapf(at - GangsterT.RING[n], -180.0, 180.0)) < 65.0:
					cost += 3.0
			if cost < low:
				low = cost
				best = g
		best.seat = n
		sits[GangsterT.RING[n]] = best.model
		free.erase(best)
	for g in free:
		g.seat = GangsterT.INNER + g.slot % (GangsterT.RING.size() - GangsterT.INNER)


const ROOM := 2.9 ## metres a crew keeps between its own men: a loose ring, not a queue


func separation(who: Actor) -> Vector3:
	var push := Vector3.ZERO
	for a: Actor in actors:
		if a != who and a.alive and a.hostile:
			var d := who.global_position - a.global_position
			d.y = 0.0
			var l2 := d.length_squared()
			if l2 < ROOM * ROOM and l2 > 0.001:
				var l := sqrt(l2)
				push += d / l * (ROOM - l) * 3.2
	return push.limit_length(5.5)


func enemy_shot(from: Vector3, to: Vector3, damage: float, speed: float, color: Color, by: String = "") -> void:
	var combat := get_tree().get_first_node_in_group("combat")
	if combat:
		combat.call("fire_enemy", from, to, damage, speed, color, by)


func notify_down(a: Actor, source: String) -> void:
	actors.erase(a)
	a.remove_from_group("npcs")
	release_token(a)
	G.enemy_downed.emit(a.kind, a.global_position)
	actor_downed.emit(a)
	var combat := get_tree().get_first_node_in_group("combat")
	if combat:
		combat.call("on_actor_down", a, source)
	_scatter(a.global_position)
	if a is GangsterT:
		_count_strike(source)
		if combat and source != "despawn" and _crew_left(a) == 0:
			combat.call("finisher", a)


## Hostile gangsters still standing around the one that just fell.
func _crew_left(fallen: Actor) -> int:
	var n := 0
	for a: Actor in actors:
		if a.alive and a is GangsterT and a.global_position.distance_to(fallen.global_position) < 25.0:
			n += 1
	return n


## A takedown in the street: the close ones jump clear, the rest get their phones out.
func _scatter(at: Vector3) -> void:
	var near := false
	var watching := false
	for a: Actor in actors:
		if a is PedT and a.alive:
			var d := a.global_position.distance_to(at)
			if d < 8.0:
				(a as PedT).flee(at)
				near = true
			elif d < 18.0 and randf() < 0.6:
				(a as PedT).film()
				watching = true
	if near or watching:
		U.react("gasp" if near else "whoa", at)


## Gunfire or an explosion: everyone close enough to be scared runs.
func panic(at: Vector3, reach: float) -> void:
	var now := U.now_ms()
	if now - _panic_ms < 600:
		return
	_panic_ms = now
	var scared := false
	for a: Actor in actors:
		if a is PedT and a.alive and a.global_position.distance_to(at) < reach:
			(a as PedT).flee(at)
			scared = true
	if scared:
		U.react("gasp", at)


## Threading past somebody at speed is worth points, and they let you know.
func shave(ped: Actor) -> void:
	var now := U.now_ms()
	if now - _shave_ms < 1500:
		return
	_shave_ms = now
	U.trick("Close Shave", 200)
	U.react("whoa", ped.global_position)


## The sidewalk loop nearest to someone who has none of their own.
func nearest_walk(at: Vector3) -> Rail:
	var walks: Variant = G.city.get("walks") if G.city else null
	var best: Rail = null
	var gap := 12.0
	if walks is Array:
		for w: Rail in walks:
			var g: float = w.closest(at).gap
			if g < gap:
				gap = g
				best = w
	return best


## Quiet removal of a unit left far behind.
func notify_gone(a: Actor) -> void:
	actors.erase(a)
	a.remove_from_group("npcs")
	release_token(a)
	a.queue_free()


func notify_bump(_ped: Actor) -> void:
	_bumps += 1
	_bump_t = 6.0
	if _bumps >= 3:
		G.add_heat(0.25)
		_bumps = 0


## He came off: those who saw it feel it.
func _on_bail() -> void:
	for a: Actor in actors.duplicate():
		if a is PedT and a.global_position.distance_to(U.player_pos()) < 16.0:
			(a as PedT).pity()


func _on_combo(total: int, _line: String) -> void:
	if total >= 3000:
		for a: Actor in actors:
			if a is PedT and a.global_position.distance_to(U.player_pos()) < 20.0:
				U.react("cheer", a.global_position)
				break
	for a: Actor in actors.duplicate():
		if a.kind == "boss":
			a.call("on_combo", total)
		elif total >= 3000 and a is PedT and a.global_position.distance_to(U.player_pos()) < 20.0:
			if randf() < 0.5:
				(a as PedT).film()
			else:
				(a as PedT).cheer()


func _physics_process(delta: float) -> void:
	U.clock += delta
	var n := actors.size()
	if n == 0:
		return
	seat_ring()
	_direct()
	for a: Actor in actors:
		a.think_accum += delta
	for i in ceili(float(n) / THINK_SLICES):
		_cursor = (_cursor + 1) % n
		var a: Actor = actors[_cursor]
		if a.alive:
			a.think(a.think_accum)
			a.think_accum = 0.0


# ------------------------------------------------------------ two at a time

const PAIRS_SEEN := 2 ## paired moves in the picture at once, and
const PAIR_NEAR := 6.5 ## metres: of those only one this close to the skater
const PAIR_ROOM := 2.2 ## and he is never made to wait: inside this the pair is off
const LAW_REACH := 10.0
const PAL_PATIENCE := 0.3 ## seconds two men stand face to face before they give it up
var pair_log: Dictionary = {} ## pair name -> how often it ran, for tests and the report
var _pairs: Array = [] ## [duet, one, two]
var _pair_at := 0.0
var _play_at := 0.0


## Is there room for one more, those two?
func may_pair(one: Node3D, two: Node3D) -> bool:
	var seen := 0
	var near := 0
	var p := U.player_pos()
	var spots: Array = [] ## where each couple's two men are
	for e: Array in _pairs:
		if is_instance_valid(e[0]) and is_instance_valid(e[1]) and is_instance_valid(e[2]):
			spots.append([(e[1] as Node3D).global_position, (e[2] as Node3D).global_position])
	for a: Actor in actors: # those on their way to each other count already
		if a is GangsterT and is_instance_valid((a as GangsterT).pal) and a.get_instance_id() < (a as GangsterT).pal.get_instance_id() and not Duet.busy(a):
			spots.append([a.global_position, (a as GangsterT).pal.global_position])
	for street: Street in [_arrest, _march]:
		if is_instance_valid(street) and is_instance_valid(street.duet):
			spots.append([street._at, street._at])
	for s: Array in spots:
		var d := minf((s[0] as Vector3).distance_to(p), (s[1] as Vector3).distance_to(p))
		seen += int(d < 45.0)
		near += int(d < PAIR_NEAR)
	return seen < PAIRS_SEEN and (near == 0 or minf(one.global_position.distance_to(p), two.global_position.distance_to(p)) >= PAIR_NEAR)


func _room_to_start(one: Node3D, two: Node3D) -> bool:
	var p := U.player_pos()
	var here := minf(one.global_position.distance_to(p), two.global_position.distance_to(p)) < PAIR_NEAR
	var running := 0
	for e: Array in _pairs:
		if is_instance_valid(e[0]) and is_instance_valid(e[1]) and is_instance_valid(e[2]):
			running += 1
			if here and minf((e[1] as Node3D).global_position.distance_to(p), (e[2] as Node3D).global_position.distance_to(p)) < PAIR_NEAR:
				return false
	return running < PAIRS_SEEN


func paired(d: Duet, one: Node3D, two: Node3D) -> void:
	pair_log[d.name_] = int(pair_log.get(d.name_, 0)) + 1
	_pairs.append([d, one, two])
	for a: Node3D in [one, two]:
		release_token(a)
		var g := a as GangsterT
		g.engage_t = -1.0
		g.bit = ""
		g._move = Vector3.ZERO
		g._lean = Vector2.ZERO
		g.velocity = Vector3.ZERO
		g.knock = Vector3.ZERO
		g.vis.rotation.x = 0.0
		g.vis.rotation.z = 0.0
		g._ring.visible = false


func _pairing(delta: float) -> void:
	if not Moves.ready() or not is_instance_valid(G.player):
		return
	var p := U.player_pos()
	for i in range(_pairs.size() - 1, -1, -1):
		var e: Array = _pairs[i]
		if not is_instance_valid(e[0]):
			_pairs.remove_at(i)
			continue
		for a: Variant in [e[1], e[2]]:
			if is_instance_valid(a) and (a as Node3D).global_position.distance_to(p) < PAIR_ROOM and is_instance_valid(e[0]):
				(e[0] as Duet).cancel("the skater")
	# a roll or a throw carries them: one couple close to him, also while it runs; the later one breaks off
	var close_ := false
	for e: Array in _pairs:
		if is_instance_valid(e[0]) and is_instance_valid(e[1]) and is_instance_valid(e[2]) \
				and minf((e[1] as Node3D).global_position.distance_to(p), (e[2] as Node3D).global_position.distance_to(p)) < PAIR_NEAR:
			if close_:
				(e[0] as Duet).cancel("one is enough here")
			close_ = true
	# those who have reached each other
	for a: Actor in actors:
		var g := a as GangsterT
		if g == null or g.pal == null or Duet.busy(g):
			continue
		if not is_instance_valid(g.pal):
			g.part()
			continue
		var other := g.pal as GangsterT
		# (one of the two keeps the clock: of a law fight the guard)
		if g.pal_law and g.tag != "police" or not g.pal_law and g.get_instance_id() > other.get_instance_id():
			continue
		g.pal_t += delta
		if g.pal_t > 6.0:
			g.part()
		elif g.mode == GangsterT.CHASE and other.mode == GangsterT.CHASE and absf(g.global_position.distance_to(other.global_position) - GangsterT.PAL_AT) < 0.45:
			g.pal_wait += delta
			_have_at(g, other)
	_pair_at -= delta
	_play_at -= delta
	if _pair_at > 0.0:
		return
	_pair_at = 0.4
	var free: Array[GangsterT] = []
	var gang := 0 ## of the gang on their feet round him, free or not
	for a: Actor in actors:
		var g := a as GangsterT
		if g == null or not g.alive or g.tag == "boss_wave" or g.tag == "police" and g.kind != "enforcer":
			continue
		gang += int(g.tag != "police" and g.mode != GangsterT.IDLE)
		if g.idle_hands() and g.rested() and g.global_position.distance_to(p) > 3.5 and g.global_position.distance_to(p) < 30.0:
			free.append(g)
	# Nova and the gang, both on the street: they go for each other before anything else
	for guard_ in free:
		if guard_.tag != "police":
			continue
		for man in free:
			if man.tag == "ambient" and not man.gunner and man.global_position.distance_to(guard_.global_position) < LAW_REACH and may_pair(guard_, man):
				_engage(guard_, man, true)
				return
	# the gang among themselves, while they wait their turn: enough of them left over to be a threat
	var v := U.player_vel()
	if _play_at > 0.0 or gang < 4 or Vector2(v.x, v.z).length() > 4.0:
		return
	for one in free:
		for two in free:
			if one != two and one.model != two.model and one.tag == two.tag and one.tag != "police" and one.global_position.distance_to(two.global_position) < 6.0 and may_pair(one, two):
				_play_at = 2.5
				_engage(one, two, false)
				return


func _engage(one: GangsterT, two: GangsterT, law: bool) -> void:
	for g: GangsterT in [one, two]:
		g.pal_law = law
		g.pal_round = 0
		g.pal_t = 0.0
		g.pal_wait = 0.0
		g.bit = ""
	one.pal = two
	two.pal = one


## Both are there. Among mates: a few blows and a way out of them, or a shove. The law: he swings at the guard, the guard
## puts him on the floor, and when he is up again the cuffs go on.
func _have_at(g: GangsterT, other: GangsterT) -> void:
	var d: Duet = null
	var round_ := g.pal_round
	# they picked each other a while ago and have walked since: is there still room, where they are now?
	if not _room_to_start(g, other):
		if g.pal_wait > PAL_PATIENCE:
			g.part() # back to the ring: two who stand face to face doing nothing look switched off
		return
	if not g.pal_law:
		d = Duet.try_start(g, other, ["combo", "dodge"], {"holds": ""})
	elif round_ == 0:
		d = Duet.try_start(other, g, ["combo"], {"holds": ""})
	elif round_ == 1:
		d = Duet.try_start(g, other, ["baton"], {"holds": "bat"}) if randf() < 0.5 else null
		if d == null:
			d = Duet.try_start(g, other, ["punch", "throw", "kick"], {"holds": ""})
	else:
		d = Duet.try_start(g, other, ["arrest"], {"only": "cuff", "holds": ""})
	if d == null:
		# no pair fits where they stand: a little longer, then the rough version
		if (g.pal_t > 1.2 or g.pal_wait > PAL_PATIENCE) and not g.pal_law:
			Moves.fight(g.vis, "shove", 0.25)
			other.give_way((other.global_position - g.global_position).normalized() * 0.4)
			g.part()
		return
	g.pal_t = 0.0
	g.pal_wait = 0.0
	paired(d, g, other)
	d.done.connect(func(r: Dictionary) -> void:
		if not is_instance_valid(g) or not is_instance_valid(other) or g.pal != other:
			return
		if not r.ok:
			g.part()
			return
		if not g.pal_law:
			g.part()
			return
		if round_ == 2:
			other.cuffed()
			g.cool = 1.5
			return
		if r.down and other.alive:
			other.floored(r.face_down, 1.4)
		g.pal_round = round_ + 1)


func _process(delta: float) -> void:
	_pairing(delta)
	_bump_t -= delta
	if _bump_t < 0.0:
		_bumps = 0
	_gang_cool -= delta
	_arrest_in -= delta
	for one: Street in [_arrest, _march]:
		if is_instance_valid(one):
			one.step(delta)
	# one arrival, or else one body for the shelf, per frame and never both
	if not _due.is_empty():
		var d: Dictionary = _due.pop_front()
		spawn(d.kind, d.pos, d.opts)
	else:
		_stock_t -= delta
		if _stock_t <= 0.0 and U.stocked():
			_stock_t = 0.25
			U.restock()
	_pop_t -= delta
	if _pop_t > 0.0 or G.city == null:
		return
	_pop_t = 0.5
	if auto_populate:
		_keep_peds()
	if ambient_gangs:
		_keep_gang()
	if scenes and Moves.has("cuff") and Moves.has("march_sign") and U.player_pos().is_finite() and is_instance_valid(G.player):
		_keep_scenes()


func _walk_point(walks: Array, min_d: float, max_d: float) -> Dictionary:
	var p := U.player_pos()
	for i in 8:
		var w: Rail = walks.pick_random()
		var d := randf() * w.length
		var at := w.sample(d)
		var dp := at.distance_to(p) if is_instance_valid(G.player) else min_d
		if dp >= min_d and dp <= max_d:
			return {"walk": w, "dist": d, "pos": at}
	return {}


## One arrest at a time, well away, now and then; and the march on its stretch of pavement whenever he is in that part.
func _keep_scenes() -> void:
	var p := U.player_pos()
	var walks: Variant = G.city.get("walks")
	if not walks is Array or walks.is_empty():
		return
	if is_instance_valid(_arrest):
		if _arrest.over(p):
			_arrest.queue_free()
			_arrest = null
			_arrest_in = randf_range(45.0, 90.0)
	elif _arrest_in <= 0.0:
		var spot := _walk_point(walks as Array, 28.0, 55.0)
		var cam := get_viewport().get_camera_3d()
		# it may begin in front of him, but not close enough to see people appear
		if not spot.is_empty() and (cam == null or not cam.is_position_in_frustum(spot.pos + Vector3.UP) or (spot.pos as Vector3).distance_to(p) > 40.0):
			_arrest = Street.arrest(self, spot.pos)
			_arrest_in = 6.0
	var walk: Rail = (walks as Array)[0]
	if _march_from == -1.0:
		_march_from = -2.0
		for i in 8: # the first level stretch a third of the way round, the same every night
			var d := walk.length * fposmod(0.3 + i * 0.09, 1.0)
			if _level(walk, d, 22.0):
				_march_from = d
				break
	if _march_from < 0.0:
		return
	var far := walk.sample(_march_from).distance_to(p)
	if is_instance_valid(_march):
		if far > 75.0:
			_march.queue_free()
			_march = null
	elif far > 26.0 and far < 60.0:
		_march = Street.march(self, walk, _march_from)


func _level(walk: Rail, from: float, long: float) -> bool:
	var first := walk.sample(from)
	for i in range(1, int(long / 2.0) + 1):
		var at := walk.sample(fposmod(from + i * 2.0, walk.length))
		if absf(at.y - first.y) > 0.3 or absf(U.ground_y(self, at) - at.y) > 0.5:
			return false
	return true


## Pictures of the street that nobody takes part in: drawn bodies only, no actors, no collision, nothing that a fight or a
## mission counts. Needs the bought moves. One body is built a frame.
class Street extends Node3D:
	const GUARDS := ["enforcer", "enforcer", "thug"]
	const MARCHERS := 4
	const LAP := 18.0 ## metres the march goes before it turns round
	var people: Array[Humanoid] = []
	var duet: Duet
	var _make: Array = [] ## bodies still to build: [kind, seed]
	var _crowd: Node3D
	var _walk: Rail
	var _from := 0.0
	var _gone := 0.0 ## metres marched
	var _age := 0.0
	var _at := Vector3.ZERO
	var _failed := false

	static func arrest(crowd: Node3D, at: Vector3) -> Street:
		var s := Street.new()
		s._at = at
		var n := randi() % 40
		s._make = [["enforcer", n], ["thug", n + 3], ["enforcer", n + 1]]
		crowd.add_child(s)
		s._crowd = crowd
		return s

	static func march(crowd: Node3D, walk: Rail, from: float) -> Street:
		var s := Street.new()
		s._walk = walk
		s._from = from
		for i in MARCHERS:
			s._make.append([Humanoid.STREET[(i * 3 + 1) % Humanoid.STREET.size()], 11 + i * 7])
		crowd.add_child(s)
		s._crowd = crowd
		return s

	## Done with: seen long enough, or he is far away, or it never came to be.
	func over(player: Vector3) -> bool:
		return _failed or _age > 40.0 or player.distance_to(_at) > 75.0

	func step(delta: float) -> void:
		_age += delta
		if not _make.is_empty():
			var next: Array = _make.pop_front()
			var h := Humanoid.create(next[0], next[1])
			add_child(h)
			h.cheap = true
			people.append(h)
			if _make.is_empty():
				if _walk:
					_fall_in()
				else:
					_take()
			return
		if not _walk:
			return
		var speed := float(Moves.about("march_sign").get("speed", 1.0))
		_gone += speed * delta
		var lap := fposmod(_gone, LAP * 2.0)
		var back := lap > LAP
		var head := LAP * 2.0 - lap if back else lap
		for i in people.size():
			var d := _from + head + (i % 2) * 0.5 - (i / 2) * 1.4
			var at := _walk.sample(fposmod(d, _walk.length))
			var way := _walk.sample(fposmod(d + 0.5, _walk.length)) - at
			way.y = 0.0
			way = way.normalized() * (-1.0 if back else 1.0)
			var side := way.cross(Vector3.UP) * (0.45 if i % 2 == 0 else -0.45)
			var h := people[i]
			h.position = at + side
			h.rotation.y = lerp_angle(h.rotation.y, atan2(-way.x, -way.z), minf(1.0, delta * 3.0))

	func _fall_in() -> void:
		for i in people.size():
			var h := people[i]
			h.position = _walk.sample(_from)
			if i < 2 and People.ready():
				HeldT.give(h, ["bigflag", "flag"][i])
			Moves.play(h, "march_sign" if i < 2 else ["march_fist", "march"][i % 2], {"stay": true, "at": i * 0.7})
		_at = _walk.sample(_from)

	## Two guards and the man: one has him down and cuffed or walks him off, the other stands over it with his shield up.
	func _take() -> void:
		var guard := people[0]
		var man := people[1]
		var other := people[2]
		# a pair too unlike in height cannot lay hands on each other: the shorter one grows the few centimetres
		var short := guard if Duet.tall(guard) < Duet.tall(man) else man
		short.scale *= maxf(1.0, (maxf(Duet.tall(guard), Duet.tall(man)) - Duet.TALLER * 0.9) / Duet.tall(short))
		var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		var only := "cuff" if randf() < 0.65 else "march_off"
		var apart := Duet._apart(Moves.about(only + "_a"), guard, man) if Moves.has(only) else 1.0
		for i in 4:
			guard.position = _at - way * apart * 0.5
			man.position = _at + way * apart * 0.5
			guard.position.y = U.ground_y(_crowd, guard.position)
			man.position.y = U.ground_y(_crowd, man.position)
			guard.rotation.y = atan2(-way.x, -way.z)
			man.rotation.y = atan2(way.x, way.z)
			other.position = guard.position + way.cross(Vector3.UP) * 1.7
			other.position.y = U.ground_y(_crowd, other.position)
			var look := man.position - other.position
			other.rotation.y = atan2(-look.x, -look.z)
			duet = Duet.try_start(guard, man, ["arrest"], {"only": only, "others": []})
			if duet:
				break
			way = way.rotated(Vector3.UP, TAU / 4.0)
		if duet == null:
			_failed = true
			visible = false
			return
		duet.done.connect(func(_r: Dictionary) -> void:
			for g: Humanoid in [guard, man]:
				if is_instance_valid(g) and not g.downed:
					Moves.play(g, "shield_face", {"stay": true}))
		Moves.play(other, "shield_face", {"stay": true, "at": 0.0})


## Knots of people by the night market, the hideout, the plaza and the bus stops on the corners.
func _keep_clusters(walks: Array) -> void:
	if _clusters.is_empty():
		var marks: Variant = G.city.get("marks")
		if marks is Dictionary:
			for id: String in ["neon_row", "hq", "plaza", "shop"]:
				if (marks as Dictionary).has(id):
					_clusters.append((marks as Dictionary)[id] + Vector3(5.5, 0, -3.0))
		var w: Rail = walks[0]
		for i in 6:
			_clusters.append(w.sample(w.length * (i + 0.5) / 6.0))
	var p := U.player_pos()
	var taken: Dictionary = {}
	if not _due.is_empty():
		return
	for a: Actor in actors.duplicate():
		if a is PedT and (a as PedT).loiter and not a is FanT:
			if a.global_position.distance_to(p) > 75.0:
				notify_gone(a)
			else:
				taken[(a as PedT).get_meta("cluster")] = true
	for i in _clusters.size():
		var at := _clusters[i]
		var d := at.distance_to(p)
		if taken.has(i) or not at.is_finite() or d < 14.0 or d > 60.0 or taken.size() >= 3:
			continue
		if audience.spot >= 0 and AudienceT.gap(audience.spot, at) < 14.0: # that is where the audience stands
			continue
		var folk := _knot(i, at)
		if folk.is_empty(): # no level ground for all of them there
			_clusters[i] = Vector3.INF
			continue
		if folk.any(func(one: Dictionary) -> bool: return actors.any(func(a: Actor) -> bool: return a.global_position.distance_squared_to(one.post) < 2.0)):
			continue # somebody is just walking by there
		for one: Dictionary in folk:
			arrive(one.kind, one.post, one.merged({"tag": "civ", "cluster": i}))
		return


## The people of one knot, each with his post on the pavement; none when one of them would hang in the air or stand in a wall.
func _knot(i: int, at: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if Moves.ready(): # they are out in twos: most face each other and talk, some look at the same phone
		for n in cluster_size / 2:
			var beside := (i + n) % 3 == 2
			var turn := Transform3D(Basis(Vector3.UP, i * 1.3 + n * 2.4), at + Vector3(1.5 * (n * 2 - 1), 0, 0.5 * (n * 2 - 1)))
			for who: Transform3D in [turn, Moves.spot("phone" if beside else "chat", turn)]:
				out.append({"kind": "ped" if who == turn else "ped2", "post": who.origin, "yaw": who.basis.get_euler().y, "pair": i * 10 + n, "lead": who == turn, "beside": beside})
	else:
		for n in cluster_size:
			var ang := TAU * n / cluster_size + i
			var q := at + Vector3(cos(ang), 0, sin(ang)) * 1.1
			out.append({"kind": "ped" if n % 2 == 0 else "ped2", "post": q, "yaw": atan2(-(at.x - q.x), -(at.z - q.z))})
	for one in out:
		var y := U.ground_y(self, one.post)
		if absf(y - at.y) > 0.6:
			return []
		one.post.y = y
	return out


## Never more than two of the same look within 10 m: re-dress the extras.
func _break_up_twins() -> void:
	var peds: Array = actors.filter(func(a: Actor) -> bool: return a is PedT)
	for a: PedT in peds:
		if _twins(a, a.look_id, peds) <= 1:
			continue
		var best: int = a.look_id
		var low := _twins(a, best, peds)
		for id in PedT.HUES.size():
			var n := _twins(a, id, peds)
			if n < low:
				best = id
				low = n
		if best != a.look_id:
			a.dress(best)


## Others of this model and hue within 10 m.
func _twins(who: PedT, id: int, peds: Array) -> int:
	var n := 0
	for o: PedT in peds:
		if o != who and o.model == who.model and o.look_id == id and o.global_position.distance_squared_to(who.global_position) < 100.0:
			n += 1
	return n


## Out of sight things are put right: whoever has walked up to his double goes round another corner, and of the umbrellas
## no more than one in three stays open.
func _tidy_street(walks: Array) -> void:
	var p := U.player_pos()
	var peds: Array[PedT] = []
	for a: Actor in actors:
		if a is PedT and a.global_position.distance_squared_to(p) < 3600.0:
			peds.append(a as PedT)
	var eye := get_viewport().get_camera_3d().global_position if get_viewport().get_camera_3d() else p
	for a in peds:
		var b: Brolly = a.brolly()
		if b and not a is FanT and (a.far or a.fresh or a.global_position.distance_squared_to(eye) > 324.0):
			var round_him := 0
			var wet := 1
			var touching := false
			for o in peds:
				var gap := o.global_position.distance_squared_to(a.global_position)
				if gap < 625.0:
					round_him += 1
					if o != a and o.brolly() and not o.brolly().away:
						wet += 1
						touching = touching or gap < 2.6
			if touching or wet > maxi(1, round_him / 3):
				b.away = true
			elif b.away and wet < round_him / 4 and (a.far or a.fresh):
				b.away = false
		a.fresh = false
	var cam := get_viewport().get_camera_3d()
	var sent := 0
	for a in peds:
		if a.loiter or a.mode != PedT.WALK:
			continue
		var gap := _double(a.look, a.global_position, peds, a)
		if gap < TWINS * 1.35 and a.global_position.distance_squared_to(p) > 100.0 and (a.far or cam and not cam.is_position_in_frustum(a.global_position + Vector3.UP)):
			_send_off(a, walks)
			sent += 1
			if sent == 3:
				return
			continue
		if gap < TWINS and gap > 5.0 and a.walk: # before everybody's eyes he can only turn round in time
			for b in peds:
				if b != a and a.global_position.distance_to(b.global_position) * People.likeness(a.look, b.look) < TWINS \
						and (b.global_position - a.global_position).dot(a.walk.tangent(a.dist) * a.walk_dir) > 0.0:
					a.turn_round()
					return


## He turns up somewhere else along the pavements: of a few places the one nobody sees and where he meets no double.
func _send_off(ped: PedT, walks: Array) -> void:
	var cam := get_viewport().get_camera_3d()
	var peds: Array[PedT] = []
	for a: Actor in actors:
		if a is PedT:
			peds.append(a as PedT)
	var best: Dictionary = {}
	var top := -1.0
	for n in 8 if People.ready() else 16: # not only far off, or the pavement round the skater runs empty
		var s := _walk_point(walks, 14.0, 46.0 if People.ready() else 55.0)
		if s.is_empty():
			continue
		var good := _double(ped.look, s.pos, peds, ped)
		if cam and cam.is_position_in_frustum((s.pos as Vector3) + Vector3.UP):
			good *= 0.4 if (s.pos as Vector3).distance_to(cam.global_position) > 28.0 else 0.05
		if good > top:
			top = good
			best = s
	if not best.is_empty():
		ped.walk = best.walk
		ped.dist = best.dist
		U.place(ped, best.pos)
		ped.set("_awake", false) # he looks for a free place there first


## How many walk the pavements when nobody watches.
func walkers() -> int:
	return ped_count - (0 if People.ready() else 4)


## And just now: whoever stands watching him is one of them.
func walker_cap() -> int:
	return walkers() - audience.wanted


func _keep_peds() -> void:
	var walks_v: Variant = G.city.get("walks")
	if not walks_v is Array or (walks_v as Array).is_empty():
		return
	var walks: Array = walks_v
	_keep_clusters(walks)
	_break_up_twins()
	_tidy_street(walks)
	var have := 0
	var p := U.player_pos()
	for a: Actor in actors:
		if a is PedT and not (a as PedT).loiter:
			have += 1
			if is_instance_valid(G.player) and a.global_position.distance_to(p) > 58.0 and not (a as PedT).loiter:
				_send_off(a as PedT, walks)
	if not _due.is_empty():
		return
	for i in mini(walker_cap() - have, 4):
		var s := _walk_point(walks, 6.0, 46.0 if have > 10 else 90.0)
		if s.is_empty():
			return
		arrive("ped" if randf() < 0.5 else "ped2", s.pos, {"tag": "civ", "walk": s.walk, "dist": s.dist})


## A crew of Razorbacks holds their yard when the player is not there to see them appear.
func _keep_gang() -> void:
	var marks_v: Variant = G.city.get("marks")
	if not marks_v is Dictionary or not (marks_v as Dictionary).has("yard") or _gang_cool > 0.0:
		return
	var yard: Vector3 = marks_v.yard
	var d := yard.distance_to(U.player_pos())
	if d < 110.0 and d > 30.0 and count("ambient") == 0 and G.state == "play":
		_gang_cool = 45.0
		for i in 5:
			var off := Vector3(randf_range(-7, 7), 0.2, randf_range(-7, 7))
			arrive("thug", yard + off, {"tag": "ambient", "guard": true, "radius": 16.0})
