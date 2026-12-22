class_name Crowd
extends Node3D
## Owns every NPC: peds, gangsters, cops, drones and the boss. Spreads AI ticks over frames.

signal actor_downed(actor: Node3D)
signal boss_defeated

const U := preload("ai_util.gd")
const PedT := preload("ped.gd")
const GangsterT := preload("gangster.gd")
const DroneT := preload("drone.gd")
const BossT := preload("boss.gd")
const Fx := preload("fx.gd")
const THINK_SLICES := 12 ## every actor thinks 10 times a second
const MAX_ATTACKERS := 2
const BEAT_MS := 450

var actors: Array = []
var music_lock := false
var auto_populate := true
var ambient_gangs := true
var ped_count := 30
var cluster_size := 4
var _clusters: PackedVector3Array = []
var auto_variants := true ## give unnamed thugs a mix of roles
var _cursor := 0
var _spawned: Dictionary = {}
var _strike := 0
var _strike_t := 0
var _tokens: Array = []
var _token_ms := -10000
var _bumps := 0
var _bump_t := 0.0
var _pop_t := 0.0
var _gang_cool := 0.0


func _ready() -> void:
	add_to_group("crowd")
	G.combo_banked.connect(_on_combo)


func spawn(kind: String, pos: Vector3, opts: Dictionary = {}) -> Actor:
	var a: Actor
	match kind:
		"ped", "ped2":
			a = PedT.new()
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
			if opts.has("gunner"):
				a.set("gunner", opts.gunner)
			_assign(a, kind, opts)
	a.kind = kind
	if a is PedT:
		var bodies := ["ped", "ped2", "ped3", "ped4"].filter(func(k: String) -> bool: return U.has_model(k))
		if not bodies.is_empty():
			a.model = bodies[randi() % bodies.size()]
	a.tag = opts.get("tag", "")
	if kind == "enforcer":
		a.hp = 55.0
	a.hp = opts.get("hp", a.hp)
	a.max_hp = a.hp
	a.crowd = self
	a.position = pos
	add_child(a)
	a.reset_physics_interpolation()
	actors.append(a)
	return a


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


## A flying body takes down whoever it meets: bowling-pin chains.
func bowl(flyer: Actor, vel: Vector3) -> void:
	for a: Actor in actors.duplicate():
		if a.alive and a is GangsterT and a != flyer:
			var d := a.global_position - flyer.global_position
			if d.x * d.x + d.z * d.z < 1.7 and absf(d.y) < 1.8:
				var push := Vector3(vel.x, 0, vel.z) * 0.85 + Vector3.UP * 4.0
				Fx.impact(a.global_position + Vector3.UP * 1.1, push, a.hit_color(), 1.0)
				U.sfx_at("land_hard", a.global_position, 0.0, 0.8)
				a.take_hit(100.0, push, "pin")


## Count takedowns from one launch (the bashed and everyone they bowl over); three is a strike.
func _count_strike(source: String) -> void:
	if source != "bash" and source != "pin":
		return
	var now := Time.get_ticks_msec()
	# a fresh swing starts over, but one swing that catches two bodies counts both
	if now - _strike_t > (2000 if source == "pin" else 120):
		_strike = 0
	_strike_t = now
	_strike += 1
	if _strike == 3:
		U.trick("Strike x3", 1500)
		G.toast.emit("STRIKE x3", "good")
		U.sfx("combo_big")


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
	for i in range(actors.size() - 1, -1, -1):
		var a: Actor = actors[i]
		if tag == "" or a.tag == tag:
			release_token(a)
			actors.remove_at(i)
			a.queue_free()


func request_token(a: Node) -> bool:
	for i in range(_tokens.size() - 1, -1, -1):
		if not is_instance_valid(_tokens[i]):
			_tokens.remove_at(i)
	if a in _tokens:
		return true
	# attackers come on a beat, never two on the same instant
	var now := Time.get_ticks_msec()
	if _tokens.size() >= MAX_ATTACKERS or now - _token_ms < BEAT_MS:
		return false
	_token_ms = now
	_tokens.append(a)
	return true


func release_token(a: Node) -> void:
	_tokens.erase(a)


func separation(who: Actor) -> Vector3:
	var push := Vector3.ZERO
	for a: Actor in actors:
		if a != who and a.alive and a.hostile:
			var d := who.global_position - a.global_position
			d.y = 0.0
			var l2 := d.length_squared()
			if l2 < 1.4 and l2 > 0.001:
				push += d / l2
	return push.limit_length(3.0)


func enemy_shot(from: Vector3, to: Vector3, damage: float, speed: float, color: Color) -> void:
	var combat := get_tree().get_first_node_in_group("combat")
	if combat:
		combat.call("fire_enemy", from, to, damage, speed, color)


func notify_down(a: Actor, source: String) -> void:
	actors.erase(a)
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
			if d < 6.0:
				(a as PedT).flee(at)
				near = true
			elif d < 16.0 and randf() < 0.6:
				(a as PedT).film()
				watching = true
	if near or watching:
		U.react("gasp" if near else "whoa", at)


## Quiet removal of a unit left far behind.
func notify_gone(a: Actor) -> void:
	actors.erase(a)
	release_token(a)
	a.queue_free()


func notify_bump(_ped: Actor) -> void:
	_bumps += 1
	_bump_t = 6.0
	if _bumps >= 3:
		G.add_heat(0.25)
		_bumps = 0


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
	var n := actors.size()
	if n == 0:
		return
	for a: Actor in actors:
		a.think_accum += delta
	for i in ceili(float(n) / THINK_SLICES):
		_cursor = (_cursor + 1) % n
		var a: Actor = actors[_cursor]
		if a.alive:
			a.think(a.think_accum)
			a.think_accum = 0.0


func _process(delta: float) -> void:
	_bump_t -= delta
	if _bump_t < 0.0:
		_bumps = 0
	_gang_cool -= delta
	_pop_t -= delta
	if _pop_t > 0.0 or G.city == null:
		return
	_pop_t = 0.5
	if auto_populate:
		_keep_peds()
	if ambient_gangs:
		_keep_gang()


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
	for a: Actor in actors.duplicate():
		if a is PedT and (a as PedT).loiter:
			if a.global_position.distance_to(p) > 75.0:
				notify_gone(a)
			else:
				taken[(a as PedT).get_meta("cluster")] = true
	for i in _clusters.size():
		var at := _clusters[i]
		var d := at.distance_to(p)
		if taken.has(i) or d < 14.0 or d > 60.0 or taken.size() >= 3:
			continue
		for n in cluster_size:
			var ang := TAU * n / cluster_size + i
			var q := at + Vector3(cos(ang), 0, sin(ang)) * 1.1
			q.y = U.ground_y(self, q)
			var ped := spawn("ped" if n % 2 == 0 else "ped2", q, {"tag": "civ"}) as PedT
			ped.loiter = true
			ped.post = q
			ped.set_meta("cluster", i)
			ped.rotation.y = atan2(-(at.x - q.x), -(at.z - q.z))
		return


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


func _keep_peds() -> void:
	var walks_v: Variant = G.city.get("walks")
	if not walks_v is Array or (walks_v as Array).is_empty():
		return
	var walks: Array = walks_v
	_keep_clusters(walks)
	_break_up_twins()
	var have := 0
	var p := U.player_pos()
	for a: Actor in actors:
		if a is PedT and not (a as PedT).loiter:
			have += 1
			if is_instance_valid(G.player) and a.global_position.distance_to(p) > 70.0 and not (a as PedT).loiter:
				var s := _walk_point(walks, 28.0, 55.0)
				if not s.is_empty():
					var ped := a as PedT
					ped.walk = s.walk
					ped.dist = s.dist
					U.place(ped, s.pos)
	for i in mini(ped_count - have, 4):
		var s := _walk_point(walks, 6.0, 55.0 if have > 10 else 90.0)
		if s.is_empty():
			return
		var ped := spawn("ped" if randf() < 0.5 else "ped2", s.pos, {"tag": "civ"}) as PedT
		ped.walk = s.walk
		ped.dist = s.dist
		ped.walk_dir = 1.0 if randf() < 0.5 else -1.0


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
			spawn("thug", yard + off, {"tag": "ambient", "guard": true, "radius": 16.0})
