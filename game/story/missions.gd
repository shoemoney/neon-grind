class_name Missions
extends Node3D
## Story campaign, side activities, collectibles, gaps, tagging, turf and barks.
## Talks to the world through G signals, G.player, G.city and (optional) crowd.

signal mission_failed(id: String, title: String) ## offer retry()
signal credits ## after the finale

enum { GROUND, AIR, GRIND, MANUAL, WALLRIDE, SKITCH, BAIL } ## mirrors Skater.State

const BLUE := Color("#19B5FF")
const GOLD := Color("#FFC93C")
const MAGENTA := Color("#FF2E88")
const INTRO_TIME := 2.5
const LOGO_TOTAL := 30
const SPAWN_CLEAR := 8.0 ## no pickup floats closer than this to the spawn mark
const TAG_HOLD := 0.8
const SCORE_TIME := 120.0
const MEDALS: Array[int] = [10000, 25000, 50000]
const MEDAL_NAMES: Array[String] = ["none", "bronze", "silver", "gold"]
const MEDAL_CASH: Array[int] = [0, 200, 500, 1000]
const DISTRICT_MARKS: Dictionary = {"Diamond Plaza": "plaza", "The Cut": "cut", "Razorback Yard": "yard", "Chrome Heights": "heights", "Neon Row": "neon_row"}

var active: String = ""
var crowd: Node3D ## Crowd; found among siblings when not assigned
var step_index := 0
var score_district: String = "" ## non-empty during a score attack
var score := 0
var time_left := -1.0
var turf := TurfWar.new()
var pieces := SetPieces.new(self)
var flyovers := true
var legends := LegendLines.new()
var phones: Array[Node3D] = []
var _pending_first := false ## first mission waiting for the FIRST TIME card to close
var _pin := Vector3.INF ## waypoint set from the map
var _pinning := false ## true while we emit waypoint_changed ourselves

var _intro_left := 0.0
var _intro_look := Vector3.ZERO
var _skip_was := true
var _froze_input := false
var _job_mult := 1
var _phone_hold := 0.0
var _phone_near := -1
var _coll_ref: Variant = null
var _defs: Array[Dictionary] = MissionData.missions()
var _def: Dictionary = {}
var _step: Dictionary = {}
var _goals: Array[Dictionary] = []
var _step_nodes: Array[Node] = []
var _step_origin := Vector3.ZERO
var _failed_id: String = ""
var _failed_step := 0
var _failed_t := 0.0
var _retry_hold := 0.0
var _limo: MissionTargets.Limo
var _boss: Node
var _rings: Dictionary = {} ## id or "sa:District" -> Node3D
var _ring_hold := 0.0
var _ring_armed := false
var _beam: Node3D
var _waypoint := Vector3.INF
var _tags: Array[Dictionary] = [] ## {pos, normal, district, node, done, mission}
var _tag_hold := 0.0
var _logos: Array[Node3D] = []
var _logo_pos := PackedVector3Array()
var _placed := false
var _lines: Dictionary = {}
var _voice_until := 0.0
var _clock := 0.0
var _bark_ready: Dictionary = {}
var _queued: Array[String] = []
var _hud_t := 0.0
var _last_obj := ""
var _prev_pos := Vector3.ZERO
var _prev_state := GROUND
var _takeoff := Vector3.ZERO
var _idle_t := 0.0
var _reinforce_t := 0.0
var _taunt_t := 0.0
var _taunt_i := 0
var _player_hooked: Node = null
var _last_heat := 0
var _gaps: Array[Dictionary] = [
	{"name": "Mega Gap", "a": AABB(Vector3(108, 1, -90), Vector3(12, 9, 12)), "b": AABB(Vector3(84, -1, -90), Vector3(17, 9, 12)), "reward": 750},
	# "over": any direction, as long as both ends are outside and the jump crosses it
	{"name": "Mirror Pool", "over": Rect2(136, -119, 12, 14), "reward": 600},
	{"name": "Drain Clearance", "a": AABB(Vector3(-152, -1, -165), Vector3(15, 12, 330)), "b": AABB(Vector3(-113, -1, -165), Vector3(15, 12, 330)), "reward": 400},
	{"name": "North Street Hop", "a": AABB(Vector3(-48, -1, -53), Vector3(96, 14, 8)), "b": AABB(Vector3(-48, -1, -75), Vector3(96, 14, 8)), "reward": 300},
	{"name": "Alley Oop", "a": AABB(Vector3(-46, 5, -158), Vector3(36, 8, 84)), "b": AABB(Vector3(10, 5, -158), Vector3(36, 8, 84)), "reward": 500},
	{"name": "East Side Leap", "a": AABB(Vector3(45, -1, -48), Vector3(8, 14, 96)), "b": AABB(Vector3(67, -1, -48), Vector3(8, 14, 96)), "reward": 300},
	{"name": "Back to HQ", "a": AABB(Vector3(-48, -1, 45), Vector3(96, 14, 8)), "b": AABB(Vector3(-48, -1, 67), Vector3(96, 14, 8)), "reward": 300},
]

func _ready() -> void:
	add_to_group("missions")
	turf.missions = self
	add_child(turf)
	add_child(legends)
	G.waypoint_changed.connect(_on_waypoint)
	var path: String = (get_script() as Script).resource_path.get_base_dir() + "/lines.json"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Array:
		for l: Dictionary in data:
			_lines[l["id"]] = l
	_beam = Markers.beam(BLUE)
	_beam.visible = false
	add_child(_beam)
	G.combo_banked.connect(_on_banked)
	G.combo_lost.connect(_on_combo_lost)
	G.trick_landed.connect(_on_trick)
	G.bailed.connect(_on_bailed)
	G.enemy_downed.connect(_on_enemy_downed)
	G.player_down.connect(_on_player_down)
	G.hp_changed.connect(_on_hp)
	G.heat_changed.connect(_on_heat)
	G.combo_updated.connect(func(_line: String, _points: int, mult: int) -> void: _job_mult = maxi(_job_mult, mult))
	G.game_state_changed.connect(func(st: String) -> void:
		if st == "title":
			abort())

# ---------------------------------------------------------------- public API

func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var open := true
	for d in _defs:
		var done: bool = G.missions_done.has(d["id"])
		out.append({"id": d["id"], "title": d["title"], "blurb": d["blurb"], "reward": d["reward"], "done": done, "unlocked": done or open, "pos": mark(d["mark"])})
		open = done
	return out

func start(id: String) -> void:
	if id.begins_with("job_"):
		start_job(id.trim_prefix("job_"))
		return
	if id.begins_with("legend_"):
		var at: Vector3 = LegendLines.LINES[clampi(int(id.trim_prefix("legend_")), 0, LegendLines.LINES.size() - 1)]["start"]
		G.waypoint_changed.emit(true, at)
		return
	if id == _defs[0]["id"] and not G.missions_done.has(id) and _first_card_due():
		_pending_first = true
		return
	for d in _defs:
		if d["id"] == id:
			start_def(d, 0)
			if flyovers and not d.get("safe", false):
				_begin_flyover()
			return
	push_warning("Missions: unknown id " + id)

## Run any mission definition in the MissionData format.
func start_def(def: Dictionary, from_step: int = 0) -> void:
	abort()
	_place_world()
	_def = def
	active = def["id"]
	_ring_armed = false
	_job_mult = 1
	legends.stop("")
	G.mission_started.emit(active, def["title"])
	play_sfx("mission_start")
	_begin_step(from_step)

func abort() -> void:
	_pending_first = false
	_end_flyover()
	_clear_step()
	_clear_mission()
	_failed_id = ""
	if score_district != "":
		score_district = ""
		time_left = -1.0
		G.mission_timer.emit(-1.0)
		G.mission_objective.emit("", -1.0)

## Restart the failed (or current) step. Nothing earlier is lost.
func retry() -> void:
	var id := _failed_id if _failed_id != "" else active
	var from := _failed_step if _failed_id != "" else step_index
	if id == "":
		return
	var origin := _step_origin
	var def := _def
	for d in _defs:
		if d["id"] == id:
			def = d
	if G.hp < G.max_hp:
		G.heal(G.max_hp)
	var p := G.player
	if p and p.has_method("teleport"):
		var facing := Vector3.FORWARD
		for g: Dictionary in _def.get("steps", [{}])[mini(from, (_def.get("steps", [{}]) as Array).size() - 1)].get("goals", []):
			if g.has("pos"):
				facing = ((g["pos"] as Vector3) - origin) * Vector3(1, 0, 1)
		p.call("teleport", origin, facing.normalized())
		_prev_pos = origin
	start_def(def, from)

func score_attack(district: String) -> void:
	if not DISTRICT_MARKS.has(district):
		return
	abort()
	score_district = district
	score = 0
	time_left = SCORE_TIME
	_ring_armed = false
	play_sfx("mission_start")
	G.toast.emit("Score Attack: %s. Bank combos inside the district." % district, "info")

static func shop_items() -> Array[Dictionary]:
	var rows := [
		["pop", "Pop Deck", "Higher ollies.", 1000], ["speed", "Hot Bearings", "Faster top speed.", 1000],
		["balance", "Gyro Trucks", "Easier grinds and manuals.", 800], ["armor", "Ballistic Techwear", "Take less damage.", 1300],
		["blaster", "Coin Blaster", "Harder hitting coins.", 1100], ["overclock", "Overclock Core", "Longer Overclock.", 1500],
	]
	var out: Array[Dictionary] = []
	for r: Array in rows:
		var base: int = r[3]
		out.append({"id": r[0], "name": r[1], "desc": r[2], "max": 5, "cost": func(level: int) -> int: return base * (level + 1)})
	return out

static func buy(id: String) -> bool:
	for item in shop_items():
		if item["id"] != id:
			continue
		var level: int = G.upgrade(id)
		var cost_fn: Callable = item["cost"]
		var cost: int = cost_fn.call(level)
		if level >= int(item["max"]) or G.money < cost:
			return false
		G.upgrades[id] = level + 1
		G.add_money(-cost)
		G.stat_changed.emit()
		G.save_game()
		return true
	return false

func say(id: String) -> void:
	if not _lines.has(id):
		return
	var l: Dictionary = _lines[id]
	var dur := 0.0
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx and sfx.has_method("say"):
		dur = sfx.call("say", id)
	if dur <= 0.0:
		dur = 1.2 + 0.28 * String(l["text"]).split(" ").size()
	_voice_until = _clock + dur
	G.subtitle.emit(l["speaker"], l["text"], dur)

## Say it once whoever is talking has finished.
func queue_line(id: String) -> void:
	_queued.append(id)

## Optional chatter: skipped while someone is talking or on cooldown.
func bark(ids: Array[String], key: String, cooldown: float) -> void:
	if _clock < _voice_until or _clock < float(_bark_ready.get(key, 0.0)):
		return
	_bark_ready[key] = _clock + cooldown
	say(ids[randi() % ids.size()])

func mark(mark_name: String) -> Vector3:
	var city := G.city
	if city:
		var marks: Dictionary = city.get("marks")
		if marks.has(mark_name):
			return marks[mark_name]
	return MissionData.MARKS.get(mark_name, Vector3.ZERO)

## Positions of the current step's unfinished targets (map pins, tests).
func targets() -> PackedVector3Array:
	var out := PackedVector3Array()
	for g in _goals:
		if g["done"]:
			continue
		match String(g["type"]):
			"tag":
				for t in _tags:
					if t["mission"] and not t["done"]:
						out.append(_tag_front(t))
			"race":
				var gates: PackedVector3Array = g["points"]
				out.append(gates[int(g["have"])])
			"collect", "destroy":
				for n: Node3D in g["nodes"]:
					if is_instance_valid(n) and n.visible:
						out.append(n.position)
			"goto", "boss":
				out.append(goal_pos(g))
			"hop", "chase", "power", "stealth", "defend", "line":
				pieces.targets(g, out)
			"bet", "heat":
				out.append(g["pos"])
			"takedown":
				for a: Variant in g["actors"]:
					if alive(a):
						out.append((a as Node3D).position)
			"skitch":
				if is_instance_valid(_limo):
					out.append(_limo.position)
			"grind":
				out.append(_long_rail_point())
	return out

# ---------------------------------------------------------------- map pages

func list_jobs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var level := StreetJobs.rep()
	for i in StreetJobs.TYPES.size():
		var type := StreetJobs.TYPES[i]
		out.append({"id": "job_" + type, "title": StreetJobs.TITLES[type], "blurb": StreetJobs.BLURBS[type], "reward": StreetJobs.pay(type, level),
			"pos": phone_pos(i), "done": false, "unlocked": true, "active": active == "job_" + type})
	return out

func legend_lines() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in LegendLines.LINES.size():
		var line: Dictionary = LegendLines.LINES[i]
		var best := LegendLines.best(i)
		var goal := PackedStringArray()
		if float(line["grind"]) > 0.0:
			goal.append("grind %d m" % int(line["grind"]))
		if float(line["air"]) > 0.0:
			goal.append("%.1f s of air" % float(line["air"]))
		if not (line["via"] as Array).is_empty():
			goal.append("hit %d points" % (line["via"] as Array).size())
		var blurb := "Start on the mark: %s in %d s." % [", ".join(goal), int(line["time"])]
		if best > 0:
			blurb += " Best %d." % best
		out.append({"id": "legend_%d" % i, "title": line["name"], "name": line["name"], "blurb": blurb, "best": best,
			"reward": 0 if best > 0 else LegendLines.CLEAR_CASH, "pos": line["start"], "done": best > 0, "unlocked": true, "active": legends.active == i})
	return out

func reputation() -> Dictionary:
	var level := StreetJobs.rep()
	return {"level": level, "title": StreetJobs.RANKS[mini(level / 4, StreetJobs.RANKS.size() - 1)],
		"xp": level, "next": StreetJobs.MAX_REP, "progress": float(level) / StreetJobs.MAX_REP}

func list_tints() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var level := StreetJobs.rep()
	var current := int(G.collectibles.get("tint", 0))
	for i in StreetJobs.TINTS.size():
		out.append({"index": i, "color": StreetJobs.TINTS[i], "unlocked": i <= level, "current": i == current})
	return out

func phone_pos(index: int) -> Vector3:
	var at := mark(StreetJobs.PHONE_MARKS[index]) + Vector3(-6, 0, 2)
	at.y = ground_at(at)
	return at

func _on_waypoint(on: bool, at: Vector3) -> void:
	if _pinning:
		return
	_pin = at if on else Vector3.INF
	_waypoint = _pin
	_beam.visible = on
	if on:
		_beam.position = at

## The menus hold the FIRST TIME card back for a moment after a new game.
func _first_card_due() -> bool:
	var menus := get_tree().get_first_node_in_group("menus")
	if menus != null and menus.has_method("first_card_due"):
		return menus.call("first_card_due")
	if menus == null or not "_first_wait" in menus:
		return false
	return float(menus.get("_first_wait")) >= 0.0 or menus.get("page") == "first"

# ---------------------------------------------------------------- mission flyover

func _rig() -> Node:
	var rig := get_parent().get_node_or_null(^"CameraRig") if get_parent() else null
	return rig if rig and rig.has_method("cinematic") and rig.has_method("chase") else null

## 2.5 s glide over the first objective; the mission clock waits and ollie / interact skips.
func _begin_flyover() -> void:
	if _rig() == null or G.player == null:
		return
	var found := targets()
	_intro_look = found[0] if not found.is_empty() else mark(_def.get("mark", "spawn"))
	_intro_left = INTRO_TIME
	_skip_was = true
	if G.player.has_method("set_input_enabled"):
		G.player.call("set_input_enabled", false)
		_froze_input = true

func intro_running() -> bool:
	return _intro_left > 0.0

func _tick_flyover(p: Node3D, delta: float) -> void:
	_intro_left -= minf(delta, 0.1) # a loading hitch must not swallow the shot
	var held := Input.is_action_pressed("ollie") or Input.is_action_pressed("interact")
	if _pget(p, &"use_virtual_input", false):
		var vi: Dictionary = p.get("virtual_input")
		held = float(vi.get("ollie", 0.0)) > 0.5 or float(vi.get("interact", 0.0)) > 0.5
	# a button still held from starting the mission does not skip
	if _intro_left <= 0.0 or (held and not _skip_was):
		_end_flyover()
		return
	_skip_was = held
	var t := 1.0 - _intro_left / INTRO_TIME
	var away := (p.position - _intro_look) * Vector3(1, 0, 1)
	away = away.normalized() if away.length() > 1.0 else Vector3.BACK
	var from := _intro_look + away * lerpf(24.0, 11.0, t) + Vector3.UP * lerpf(16.0, 7.0, t)
	_rig().call("cinematic", from, _intro_look + Vector3.UP, _intro_left)

func _end_flyover() -> void:
	if _intro_left <= 0.0 and not _froze_input:
		return
	_intro_left = 0.0
	var rig := _rig()
	if rig:
		rig.call("chase")
	if _froze_input and G.player:
		G.player.call("set_input_enabled", true)
	_froze_input = false

# ---------------------------------------------------------------- street jobs

## Start a generated job. An empty type picks one at random.
func start_job(type: String = "", from: Vector3 = Vector3.INF) -> void:
	var kind: String = type if StreetJobs.TYPES.has(type) else StreetJobs.TYPES.pick_random()
	if from == Vector3.INF:
		from = G.player.position if G.player else mark("hq")
	start_def(StreetJobs.make(kind, self, from), 0)

func _finish_job(def: Dictionary) -> int:
	var reward: int = def["reward"]
	if def["job"] == "run":
		reward = roundi(reward * (1.0 + 0.1 * mini(_job_mult, 20)))
	var level := StreetJobs.rep()
	if level < StreetJobs.MAX_REP:
		G.collectibles["rep"] = level + 1
		G.collectibles["tint"] = level + 1
		apply_tint()
		G.toast.emit("Reputation %d: new board glow unlocked" % (level + 1), "good")
	return reward

func _tick_phones(p: Node3D, pos: Vector3, delta: float) -> void:
	var near := -1
	for i in phones.size():
		(phones[i].get_node(^"dash") as Node3D).rotate_y(delta * 0.5)
		if near(pos, phones[i].position, 2.2):
			near = i
	if near != _phone_near:
		_phone_near = near
		if near >= 0:
			var type := StreetJobs.TYPES[near]
			G.toast.emit("%s job, pays $%d (rep %d). Hold [C] / (L3)" % [StreetJobs.TITLES[type], StreetJobs.pay(type, StreetJobs.rep()), StreetJobs.rep()], "info")
	_phone_hold = _phone_hold + delta if near >= 0 and _held(p) and _failed_id == "" else 0.0
	if _phone_hold >= 0.4:
		_phone_hold = 0.0
		start_job(StreetJobs.TYPES[near], phones[near].position)

## Cosmetic glow tint: any unlocked level may be picked.
func set_tint(index: int) -> void:
	G.collectibles["tint"] = clampi(index, 0, StreetJobs.rep())
	apply_tint()
	G.save_game()

func apply_tint() -> void:
	var visual := get_parent().get_node_or_null(^"RiderVisual") if get_parent() else null
	if visual == null:
		return
	var c := Color(StreetJobs.TINTS[clampi(int(G.collectibles.get("tint", 0)), 0, StreetJobs.rep())])
	for mi: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as StandardMaterial3D
			if m == null or not m.emission_enabled:
				continue
			if not m.has_meta("base_blue"):
				m.set_meta("base_blue", m.emission.b > m.emission.r * 2.0)
			if m.get_meta("base_blue"):
				m.emission = c
				if m.emission_texture == null:
					m.albedo_color = c
	for light: OmniLight3D in visual.find_children("*", "OmniLight3D", true, false):
		if light.get_parent().get_script() and String((light.get_parent().get_script() as Script).resource_path).ends_with("board.gd"):
			light.light_color = c

## A new game or a loaded save swaps G.collectibles: bring logos, tags and tint in line.
func _refresh_progress() -> void:
	_coll_ref = G.collectibles
	var got: Dictionary = G.collectibles.get("logos", {})
	for i in _logos.size():
		_logos[i].visible = not got.has(str(i))
	var painted: Dictionary = G.collectibles.get("tags", {})
	for i in _tags.size():
		_tags[i]["done"] = painted.has(str(i))
		_show_tag(i, _tags[i]["done"])
	apply_tint()

# ---------------------------------------------------------------- steps

func _begin_step(i: int) -> void:
	_clear_step()
	step_index = i
	var steps: Array = _def["steps"]
	_step = steps[i]
	_step_origin = G.player.position if G.player else mark(_def.get("mark", "spawn"))
	_prev_pos = _step_origin
	time_left = _step.get("time", -1.0)
	for src: Dictionary in _step["goals"]:
		var g := src.duplicate()
		g["have"] = 0.0
		g["done"] = false
		g["need"] = float(g.get("count", g.get("metres", g.get("seconds", g.get("score", g.get("gates", 1))))))
		_goals.append(g)
		_setup_goal(g)
	if _step.has("spawn"):
		var s: Dictionary = _step["spawn"]
		spawn_group(s["kind"], s.get("pos", mark(s.get("at", ""))), int(s["count"]), "mission")
	if _step.has("blackout"):
		pieces.blackout(_step["blackout"])
	if i == 0 and _def.has("stakes"):
		say(_def["stakes"])
		if _step.has("say"):
			_queued.append(_step["say"])
	elif _step.has("say"):
		say(_step["say"])
	if _step.has("then"):
		_queued.append(_step["then"])
	_last_obj = ""
	_hud_t = 0.0

func _setup_goal(g: Dictionary) -> void:
	match String(g["type"]):
		"tag":
			_pick_mission_tags(int(g["count"]))
		"race":
			if not g.has("points"):
				var from := mark("cut_south")
				var to := mark("cut_north")
				var pts := PackedVector3Array()
				var n := int(g["gates"])
				for i in n:
					var p := from.lerp(to, float(i + 1) / (n + 1))
					p.x += sin(i * 1.7) * 6.0
					p.y = ground_at(p)
					pts.append(p)
				g["points"] = pts
			var nodes: Array[Node3D] = []
			for k in 2:
				var a := Markers.arch(BLUE if k == 0 else MAGENTA)
				add_child(a)
				nodes.append(a)
				_step_nodes.append(a)
			g["nodes"] = nodes
			_place_gates(g)
		"collect":
			var nodes: Array[Node3D] = []
			for p in _bag_points(int(g["count"])):
				var b := Markers.bag()
				b.position = p
				add_child(b)
				nodes.append(b)
				_step_nodes.append(b)
			g["nodes"] = nodes
		"destroy":
			var nodes: Array[Node3D] = []
			var centre := mark("yard")
			var n := int(g["count"])
			for i in n:
				var a := TAU * i / n
				var c := MissionTargets.Crate.new()
				c.position = centre + Vector3(cos(a), 0, sin(a)) * (9.0 + 3.0 * (i % 2))
				c.position.y = ground_at(c.position)
				c.smashed.connect(_on_crate)
				add_child(c)
				nodes.append(c)
				_step_nodes.append(c)
			g["nodes"] = nodes
		"skitch":
			_limo = MissionTargets.Limo.new(limo_lane())
			_limo.dist = _limo.lane.closest(G.player.position if G.player else mark("shop"))["dist"] + 15.0
			add_child(_limo)
		"takedown":
			var actors: Array = []
			for at: Vector3 in g.get("spots", [mark(g.get("at", "yard"))]):
				actors.append(_spawn("thug", at, {"tag": "mission", "hp": g["hp"], "guard": true, "radius": 6.0, "gunner": false}))
			g["actors"] = actors
			g["need"] = float(actors.size())
		"escape":
			G.add_heat(float(g["heat"]) - G.heat)
		"boss":
			var at := mark(g["at"])
			_boss = _spawn("boss", at, {"tag": "mission", "hp": g["hp"], "center": at}) as Node
			_taunt_t = 8.0
		_:
			pieces.setup(g)

func add_step_node(n: Node) -> void:
	_step_nodes.append(n)
	if n.get_parent() == null:
		add_child(n)

func step_nodes() -> Array[Node]:
	return _step_nodes

func _clear_step() -> void:
	pieces.restore()
	for n in _step_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_step_nodes.clear()
	_goals.clear()
	for t in _tags:
		t["mission"] = false
	_queued.assign(_queued.filter(func(id: String) -> bool: return id.begins_with("voss_")))

func _clear_mission() -> void:
	if active == "":
		return
	active = ""
	time_left = -1.0
	if is_instance_valid(_limo):
		_limo.queue_free()
	_limo = null
	_boss = null
	var c := find_crowd()
	if c and c.has_method("clear"):
		c.call("clear", "mission")
		c.call("clear", "boss_wave")
	_set_waypoint(Vector3.INF)
	G.mission_timer.emit(-1.0)
	G.mission_objective.emit("", -1.0)
	G.boss_hp.emit("", -1.0)

func _complete_step() -> void:
	if _step.has("combo_bonus") and _combo_alive():
		G.add_money(int(_step["combo_bonus"]))
		G.toast.emit("Combo delivery bonus +$%d" % int(_step["combo_bonus"]), "money")
	if step_index + 1 < (_def["steps"] as Array).size():
		play_sfx("pickup")
		_begin_step(step_index + 1)
		return
	var id := active
	var def := _def
	var reward: int = def["reward"]
	_clear_step()
	_clear_mission()
	if def.has("job"):
		reward = _finish_job(def)
	else:
		G.missions_done[id] = true
	G.add_money(reward)
	play_sfx("mission_win")
	G.mission_finished.emit(id, def["title"], true, reward)
	var outro: Array = def.get("outro", [])
	for i in outro.size():
		if i == 0:
			say(outro[i])
		else:
			_queued.append(outro[i])
	if id == "m8":
		G.toast.emit("You own the streets", "good")
		credits.emit()
	G.save_game()

func fail(reason: String) -> void:
	if active == "" or _def.get("safe", false):
		return
	var id := active
	if _def.has("stake"):
		G.add_money(-int(_def["stake"]))
		reason += " Lost the bet."
	var title: String = _def["title"]
	_failed_step = step_index
	G.add_heat(-5.0)
	_clear_step()
	_clear_mission()
	_failed_id = id
	_failed_t = 15.0
	play_sfx("mission_fail")
	say("retry")
	G.toast.emit("%s  Retry: hold [C] / (L3)" % reason, "bad")
	G.mission_finished.emit(id, title, false, 0)
	mission_failed.emit(id, title)

# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if G.state != "play":
		return
	_clock += delta
	_place_world()
	var p := G.player
	if p == null:
		return
	_hook_player(p)
	var pos := p.position
	var state: int = _pget(p, &"state", GROUND)
	var speed: float = _pget(p, &"speed", 0.0)
	if not is_same(_coll_ref, G.collectibles):
		_refresh_progress()
	var moved := pos.distance_to(_prev_pos)
	if moved > 60.0 * delta + 1.0:
		moved = 0.0
	if _pending_first and not _first_card_due():
		_pending_first = false
		start(_defs[0]["id"])
	_tick_voice()
	turf.tick(delta, active == "" and score_district == "")
	if active == "" and score_district == "":
		legends.tick(pos, state, speed, moved, delta)
	else:
		legends.stop("")
	_tick_gaps(pos, state)
	_tick_tags(p, pos, delta)
	_tick_logos(pos, delta)
	_tick_ambient(pos, speed, delta)
	if _intro_left > 0.0:
		_tick_flyover(p, delta)
	elif active != "":
		_tick_mission(p, pos, state, speed, delta)
	elif score_district != "":
		_tick_score(delta)
	else:
		_tick_free(p, pos, speed, delta)
	_prev_pos = pos
	_prev_state = state

func _tick_voice() -> void:
	if not _queued.is_empty() and _clock >= _voice_until:
		say(_queued.pop_front())

func _tick_mission(p: Node3D, pos: Vector3, state: int, speed: float, delta: float) -> void:
	if time_left >= 0.0:
		time_left -= delta
		if time_left <= 0.0:
			fail("Out of time.")
			return
	# distance actually travelled, ignoring respawn teleports
	var moved := pos.distance_to(_prev_pos)
	if moved > 60.0 * delta + 1.0:
		moved = 0.0
	for g in _goals:
		if g["done"]:
			continue
		match String(g["type"]):
			"push":
				if state == GROUND and speed >= 4.0:
					advance(g, 1.0)
			"ollie":
				if state == AIR:
					advance(g, 1.0)
			"flip":
				if state == AIR and String(_pget(p, &"flip_kind", "")) != "":
					advance(g, 1.0)
			"manual":
				if state == MANUAL:
					advance(g, delta)
			"grind":
				if state == GRIND:
					advance(g, moved)
			"skitch":
				if state == SKITCH and _pget(p, &"skitch_target", null) == _limo:
					advance(g, moved)
			"survive":
				advance(g, delta)
			"escape":
				if G.heat < 1.0:
					advance(g, 1.0)
			"goto":
				if near(pos, goal_pos(g), g["radius"]) and state != BAIL:
					advance(g, 1.0)
			"race":
				var gates: PackedVector3Array = g["points"]
				var gate := gates[int(g["have"])]
				var q := Geometry3D.get_closest_point_to_segment(gate, _prev_pos, pos) if moved > 0.0 else pos
				if Vector2(q.x - gate.x, q.z - gate.z).length() < 4.0 and absf(q.y - gate.y) < 6.0:
					play_sfx("combo_tick")
					VFX.burst(gate + Vector3.UP * 2.0, "coin")
					advance(g, 1.0)
					_place_gates(g)
			"collect":
				for n: Node3D in g["nodes"]:
					n.rotate_y(delta * 2.0)
					if n.visible and n.position.distance_to(pos + Vector3.UP * 0.8) < 2.4:
						n.visible = false
						play_sfx("money")
						VFX.burst(n.position, "cash")
						advance(g, 1.0)
			"defeat":
				_reinforce_t += delta
				if _reinforce_t > 15.0:
					_reinforce_t = 0.0
					spawn_group("thug", mark("yard"), 2, "mission")
			"boss":
				_tick_boss(delta)
			"heat":
				if int(G.heat) >= int(g["level"]):
					advance(g, 1.0)
			"takedown":
				var down := 0
				for a: Variant in g["actors"]:
					down += 0 if alive(a) else 1
				g["have"] = float(down)
				g["done"] = down >= int(g["need"])
			"hop", "chase", "power", "stealth", "defend", "line":
				pieces.tick(g, p, pos, state, moved, delta)
				if active == "":
					return
	_hud_t -= delta
	if _hud_t <= 0.0:
		_hud_t = 0.1
		_emit_hud(pos)
	for g in _goals:
		if not g["done"]:
			return
	if not _goals.is_empty():
		_complete_step()

func advance(g: Dictionary, amount: float) -> void:
	if g["done"]:
		return
	g["have"] = minf(float(g["need"]), float(g["have"]) + amount)
	g["done"] = float(g["have"]) >= float(g["need"]) - 0.001

func _emit_hud(pos: Vector3) -> void:
	var parts := PackedStringArray()
	var total := 0.0
	for g in _goals:
		var t: String = g["text"]
		var need: float = g["need"]
		if need > 1.0 and g["type"] != "manual":
			t += "  %d/%d" % [int(g["have"]), int(need)]
		parts.append(t)
		total += float(g["have"]) / need
	var obj := "\n".join(parts)
	var progress := total / maxf(1.0, _goals.size())
	var key := "%s|%.2f" % [obj, progress]
	if key != _last_obj:
		_last_obj = key
		G.mission_objective.emit(obj, progress)
	if time_left >= 0.0:
		G.mission_timer.emit(time_left)
	var best := Vector3.INF
	for t in targets():
		if best == Vector3.INF or pos.distance_squared_to(t) < pos.distance_squared_to(best):
			best = t
	_set_waypoint(best)

func _tick_boss(delta: float) -> void:
	_taunt_t -= delta
	if _taunt_t <= 0.0:
		_taunt_t = 11.0
		say("taunt_%d" % (1 + _taunt_i % 4))
		_taunt_i += 1

func _tick_free(p: Node3D, pos: Vector3, speed: float, delta: float) -> void:
	if _failed_id != "":
		_failed_t -= delta
		_retry_hold = _retry_hold + delta if _held(p) else 0.0
		if _retry_hold >= 0.6:
			_retry_hold = 0.0
			retry()
			return
		if _failed_t <= 0.0:
			_failed_id = ""
	var next := ""
	for m in list():
		var id: String = m["id"]
		if not _rings.has(id):
			continue
		var ring: Node3D = _rings[id]
		ring.visible = m["unlocked"]
		if next == "" and m["unlocked"] and not m["done"]:
			next = id
	if _pin != Vector3.INF and near(pos, _pin, 4.0):
		_pin = Vector3.INF
		_set_waypoint(Vector3.INF)
	_set_waypoint(_pin if _pin != Vector3.INF else ((_rings[next] as Node3D).position if next != "" else Vector3.INF))
	var inside := ""
	for key: String in _rings:
		var ring: Node3D = _rings[key]
		(ring.get_node(^"logo") as Node3D).rotate_y(delta * 1.5)
		(ring.get_node(^"dash") as Node3D).rotate_y(delta * 0.6)
		# never a floating logo on top of the hero
		(ring.get_node(^"logo") as Node3D).visible = not near(pos, ring.position, 4.0)
		if ring.visible and near(pos, ring.position, 2.5):
			# several missions can share a mark: the next story mission wins
			if inside == "" or key == next:
				inside = key
	_tick_phones(p, pos, delta)
	if inside == "":
		_ring_armed = true
		_ring_hold = 0.0
		return
	if not _ring_armed:
		return
	var rolling := speed < 4.0 and not inside.begins_with("sa:")
	if _held(p) or rolling:
		_ring_hold += delta
		if _ring_hold >= (0.4 if _held(p) else 1.0):
			_ring_hold = 0.0
			if inside.begins_with("sa:"):
				score_attack(inside.substr(3))
			else:
				start(inside)
	else:
		_ring_hold = 0.0

func _tick_score(delta: float) -> void:
	time_left -= delta
	_hud_t -= delta
	if _hud_t <= 0.0:
		_hud_t = 0.1
		G.mission_timer.emit(maxf(0.0, time_left))
		var goal := MEDALS[mini(medal_for(score), 2)]
		G.mission_objective.emit("%s score %d / %d" % [score_district, score, goal], clampf(float(score) / goal, 0.0, 1.0))
	if time_left > 0.0:
		return
	var district := score_district
	var medal := medal_for(score)
	var key := "sa_" + district
	var old: Dictionary = G.collectibles.get(key, {"best": 0, "medal": 0})
	# cash only for newly reached medals
	var cash := 0
	for i in range(int(old["medal"]) + 1, medal + 1):
		cash += MEDAL_CASH[i]
	G.collectibles[key] = {"best": maxi(score, int(old["best"])), "medal": maxi(medal, int(old["medal"]))}
	abort()
	G.add_money(cash)
	if medal > 0:
		play_sfx("mission_win")
		say("medal")
		G.toast.emit("%s medal: %d  +$%d" % [MEDAL_NAMES[medal].capitalize(), score, cash], "good")
	else:
		play_sfx("mission_fail")
		say("fail")
		G.toast.emit("No medal: %d of %d" % [score, MEDALS[0]], "bad")
	G.mission_finished.emit("score:" + district, "Score Attack: " + district, medal > 0, cash)
	G.save_game()

static func medal_for(points: int) -> int:
	var m := 0
	for need in MEDALS:
		if points >= need:
			m += 1
	return m

func _tick_tags(p: Node3D, pos: Vector3, delta: float) -> void:
	var near := -1
	if _held(p):
		for i in _tags.size():
			var t := _tags[i]
			if not t["done"] and near(pos, _tag_front(t), 2.8):
				near = i
				break
	if near < 0:
		_tag_hold = 0.0
		_loop("spray_loop", 0.0)
		return
	_tag_hold += delta
	_loop("spray_loop", 0.8)
	if _tag_hold < TAG_HOLD:
		return
	_tag_hold = 0.0
	_loop("spray_loop", 0.0)
	_paint(near)

func _paint(i: int) -> void:
	var t := _tags[i]
	t["done"] = true
	var done: Dictionary = G.collectibles.get("tags", {})
	done[str(i)] = true
	G.collectibles["tags"] = done
	_show_tag(i, true)
	VFX.burst(t["pos"], "spray")
	play_sfx("spray")
	G.collected.emit("tag", done.size(), _tags.size())
	G.add_money(50)
	turf.add(t["district"], 0.125)
	bark(["tag_1", "tag_2"], "tag", 6.0)
	for g in _goals:
		if g["type"] == "tag" and t["mission"]:
			advance(g, 1.0)
			if int(g["have"]) == 1:
				spawn_group("thug", _tag_front(t), 3, "mission")
				bark(["thug_1", "m2_thug"], "thug", 10.0)
	t["mission"] = false

func _tick_logos(pos: Vector3, delta: float) -> void:
	var chest := pos + Vector3.UP * 0.9
	for i in _logos.size():
		var n := _logos[i]
		if not n.visible:
			continue
		n.rotate_y(delta * 2.0)
		if _logo_pos[i].distance_squared_to(chest) < 4.0:
			n.visible = false
			var got: Dictionary = G.collectibles.get("logos", {})
			got[str(i)] = true
			G.collectibles["logos"] = got
			G.add_money(100)
			play_sfx("pickup")
			VFX.burst(_logo_pos[i], "coin")
			G.collected.emit("logo", got.size(), _logos.size())
			bark(["logo_found"], "logo", 10.0)
			if got.size() == _logos.size():
				G.add_money(5000)
				G.toast.emit("Every diamond logo found! +$5000", "money")
			G.save_game()

func _tick_gaps(pos: Vector3, state: int) -> void:
	if state == AIR and _prev_state != AIR:
		_takeoff = _prev_pos
	elif _prev_state == AIR and state != AIR and state != BAIL:
		for gap in _gaps:
			if _cleared(gap, _takeoff, pos):
				_award_gap(gap)

func _cleared(gap: Dictionary, from: Vector3, to: Vector3) -> bool:
	if gap.has("over"):
		var r: Rect2 = gap["over"]
		var a := Vector2(from.x, from.z)
		var b := Vector2(to.x, to.z)
		return not r.has_point(a) and not r.has_point(b) and r.grow(-1.0).has_point((a + b) * 0.5) and maxf(from.y, to.y) < 5.0
	var one: AABB = gap["a"]
	var two: AABB = gap["b"]
	return (one.has_point(from) and two.has_point(to)) or (two.has_point(from) and one.has_point(to))

func _award_gap(gap: Dictionary) -> void:
	var gap_name: String = gap["name"]
	var reward: int = gap["reward"]
	var got: Dictionary = G.collectibles.get("gaps", {})
	var first := not got.has(gap_name)
	got[gap_name] = true
	G.collectibles["gaps"] = got
	for c in G.player.get_children():
		if c.has_method("add"):
			c.call("add", gap_name, reward)
	if first:
		G.add_money(reward)
		G.collected.emit("gap", got.size(), _gaps.size())
	G.toast.emit("GAP: %s%s" % [gap_name, "  +$%d" % reward if first else ""], "good")
	bark(["gap"], "gap", 12.0)

func _tick_ambient(pos: Vector3, speed: float, delta: float) -> void:
	_idle_t = _idle_t + delta if speed < 0.5 and active == "" else 0.0
	if _idle_t > 30.0:
		_idle_t = 0.0
		bark(["idle_1", "idle_2"], "idle", 60.0)
	if speed > 7.0 and _clock >= float(_bark_ready.get("near", 0.0)):
		for v: Node3D in get_tree().get_nodes_in_group(&"vehicles"):
			var d := v.position.distance_squared_to(pos)
			if d > 6.0 and d < 12.0 and v != _limo:
				bark(["near_1", "near_2"], "near", 15.0)
				break

# ---------------------------------------------------------------- events

func _hook_player(p: Node3D) -> void:
	if p == _player_hooked:
		return
	_player_hooked = p
	_prev_pos = p.position
	# signals catch moments shorter than a frame
	if p.has_signal(&"ollied"):
		p.connect(&"ollied", func(_power: Variant = null) -> void: _event_goal("ollie"))
	if p.has_signal(&"trick_started"):
		p.connect(&"trick_started", func(n: String) -> void:
			if n.to_lower().contains("flip"):
				_event_goal("flip"))

func _event_goal(type: String) -> void:
	for g in _goals:
		if g["type"] == type:
			advance(g, 1.0)

func _on_trick(trick_name: String, _points: int) -> void:
	if trick_name.to_lower().contains("flip"):
		_event_goal("flip")
	for g in _goals:
		if g["type"] == "bet" and G.player and near(G.player.position, g["pos"], g["radius"]) and trick_name.to_lower().contains(String(g["trick"]).to_lower()):
			advance(g, 1.0)
		if g["type"] == "tricks" and not g["done"]:
			var want: Array = g["list"]
			var have: Array = g.get("seen", [])
			for w: String in want:
				if not have.has(w) and trick_name.to_lower().contains(w.to_lower()):
					have.append(w)
			g["seen"] = have
			g["need"] = float(want.size())
			g["have"] = float(have.size())
			g["done"] = have.size() == want.size()

func _on_banked(total: int, _line: String) -> void:
	for g in _goals:
		if g["type"] == "bank" and total >= int(g["score"]):
			advance(g, g["need"])
	var district := _district()
	if score_district != "" and district == score_district:
		score += total
	if district != "":
		turf.add(district, total / 100000.0)
	if total >= 5000:
		bark(["combo_1", "combo_2", "combo_3"], "combo", 12.0)

func _on_combo_lost() -> void:
	if _step.get("combo_alive", false) and active != "":
		fail("Combo dropped.")

func _on_bailed() -> void:
	if active != "" and _step.get("no_bail", false):
		bark(["bail_1", "bail_2", "bail_3"], "bail", 8.0)
		fail("You bailed with the package.")
		return
	if active != "" and _step.has("bail_penalty") and time_left > 0.0:
		var penalty: float = _step["bail_penalty"]
		time_left = maxf(0.01, time_left - penalty)
		G.toast.emit("Bail! -%d seconds" % int(penalty), "bad")
	bark(["bail_1", "bail_2", "bail_3"], "bail", 8.0)

func _on_enemy_downed(kind: String, position_: Vector3) -> void:
	if kind == "thug" or kind == "enforcer":
		_reinforce_t = 0.0
		for g in _goals:
			if g["type"] == "defeat":
				advance(g, 1.0)
		var district := _district(position_)
		if district != "":
			turf.add(district, 0.03)
	elif kind == "boss":
		_event_goal("boss")

func _on_player_down() -> void:
	if active != "" and _def.get("safe", false):
		G.heal(G.max_hp)
	elif active != "":
		fail("You got dropped.")

func _on_hp(hp: float, max_hp: float) -> void:
	if hp > 0.0 and hp < max_hp * 0.3:
		bark(["hp_low_1", "hp_low_2"], "hp", 20.0)

func _on_heat(level: int) -> void:
	if level > _last_heat:
		bark(["heat_%d" % clampi(level, 1, 3)], "heat", 8.0)
	elif level == 0:
		bark(["heat_off"], "heat_off", 8.0)
	_last_heat = level

func _on_crate(_crate: MissionTargets.Crate) -> void:
	for g in _goals:
		if g["type"] == "destroy":
			advance(g, 1.0)
	play_sfx("glass")
	G.add_money(75)

# ---------------------------------------------------------------- world

## Rings, tag spots and logos; waits until the city has its rails.
func _place_world() -> void:
	if _placed or not is_inside_tree():
		return
	var city := G.city
	if city and (city.get("rails") as Array).is_empty():
		return
	_placed = true
	for d in _defs:
		_add_ring(d["id"], mark(d["mark"]), false)
	for district: String in DISTRICT_MARKS:
		_add_ring("sa:" + district, mark(DISTRICT_MARKS[district]) + Vector3(7, 0, 0), true)
	for i in StreetJobs.PHONE_MARKS.size():
		var ph := Markers.phone()
		ph.position = phone_pos(i)
		add_child(ph)
		phones.append(ph)
	var spots: Array = []
	if city:
		spots = city.get("tag_spots")
	if spots.is_empty():
		for s: Array in [[Vector3(-30, 1.5, 30), "Diamond Plaza"], [Vector3(30, 1.5, 30), "Diamond Plaza"], [Vector3(-10, 1.5, -90), "Neon Row"], [Vector3(10, 1.5, -130), "Neon Row"]]:
			spots.append({"pos": s[0], "normal": Vector3.BACK, "district": s[1]})
	var painted: Dictionary = G.collectibles.get("tags", {})
	for i in spots.size():
		var s: Dictionary = spots[i]
		var t := {"pos": s["pos"], "normal": s["normal"], "district": s["district"], "done": painted.has(str(i)), "mission": false}
		t["node"] = null
		_tags.append(t)
		_show_tag(i, t["done"])
	var got: Dictionary = G.collectibles.get("logos", {})
	_logo_pos = logo_points()
	for i in _logo_pos.size():
		var n := Markers.coin()
		n.position = _logo_pos[i]
		n.visible = not got.has(str(i))
		add_child(n)
		_logos.append(n)

## Deterministic: above the highest rails first, kept well apart.
func logo_points() -> PackedVector3Array:
	var cand: Array[Vector3] = []
	var city := G.city
	if city:
		for r: Rail in city.get("rails"):
			if r.kind == "curb":
				continue
			var d := minf(4.0, r.length * 0.5)
			while d < r.length:
				cand.append(r.sample(d) + Vector3.UP * 1.4)
				d += 9.0
	cand.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		if not is_equal_approx(a.y, b.y):
			return a.y > b.y
		if not is_equal_approx(a.x, b.x):
			return a.x < b.x
		return a.z < b.z)
	var spawn := mark("spawn")
	cand = cand.filter(func(c: Vector3) -> bool: return Vector2(c.x - spawn.x, c.z - spawn.z).length() >= SPAWN_CLEAR)
	var out := PackedVector3Array()
	for gap: float in [28.0, 16.0, 8.0, 3.0]:
		for c in cand:
			if out.size() >= LOGO_TOTAL:
				return out
			var ok := true
			for o in out:
				if o.distance_to(c) < gap:
					ok = false
					break
			if ok:
				out.append(c)
	var i := 0
	while out.size() < LOGO_TOTAL:
		var a := TAU * i / LOGO_TOTAL
		out.append(Vector3(cos(a) * 36.0, 2.5, sin(a) * 36.0))
		i += 1
	return out

func _add_ring(key: String, pos: Vector3, side: bool) -> void:
	var r := Markers.side_ring() if side else Markers.ring(BLUE)
	r.position = pos
	add_child(r)
	_rings[key] = r

## The city draws the wall art; without set_tag() (tests, grey-box) we draw our own.
func _show_tag(i: int, painted: bool) -> void:
	var t := _tags[i]
	if G.city and G.city.has_method("set_tag"):
		G.city.call("set_tag", i, "shoe" if painted else "rival")
		return
	if t["node"] != null:
		(t["node"] as Node).queue_free()
	var n := Markers.tag(painted)
	var normal: Vector3 = t["normal"]
	n.position = t["pos"]
	if absf(normal.y) < 0.99:
		n.basis = Basis.looking_at(-normal)
	add_child(n)
	t["node"] = n

func _tag_front(t: Dictionary) -> Vector3:
	var pos: Vector3 = t["pos"]
	var p: Vector3 = pos + (t["normal"] as Vector3) * 1.2
	p.y = ground_at(p)
	return p

## Half from the Plaza, half from Neon Row, then anything left.
func _pick_mission_tags(count: int) -> void:
	var picked := 0
	for district: String in ["Diamond Plaza", "Neon Row", ""]:
		var quota := count if district == "" else picked + ceili(count / 2.0)
		for t in _tags:
			if picked >= mini(quota, count):
				break
			if t["mission"] or (district != "" and t["district"] != district):
				continue
			if t["done"]:
				# replay: the Razorbacks painted over it
				t["done"] = false
				_show_tag(_tags.find(t), false)
			t["mission"] = true
			picked += 1

func _bag_points(count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var loop: Rail = null
	if G.city:
		for r: Rail in G.city.get("rails"):
			if r.closed and r.points[0].y > 6.0 and (loop == null or r.length > loop.length):
				loop = r
	for i in count:
		if loop:
			out.append(loop.sample(loop.length * (i + 0.5) / count) + Vector3.UP * 0.9)
		else:
			out.append(mark(["loop_a", "loop_b", "loop_c", "loop_d", "roof_west"][i % 5]) + Vector3.UP * 0.9)
	return out

func _long_rail_point() -> Vector3:
	var best: Rail = null
	if G.city:
		for r: Rail in G.city.get("rails"):
			var a := r.points[0]
			var in_plaza := absf(a.x) < 48.0 and absf(a.z) < 48.0 and a.y < 4.0
			# "The Loop" grind in m4 wants any rail; the tutorial wants a straight plaza one
			if in_plaza and r.kind == "rail" and not r.closed and (best == null or r.length > best.length):
				best = r
	if active == "m1":
		return best.sample(best.length * 0.5) if best else mark("plaza")
	return mark("loop_a")

func limo_lane() -> Rail:
	if G.city:
		var lanes: Variant = G.city.get("lanes")
		if lanes != null and not (lanes as Array).is_empty():
			return lanes[0]
	return Rail.new(PackedVector3Array([Vector3(-56.5, 0, -56.5), Vector3(56.5, 0, -56.5), Vector3(56.5, 0, 56.5), Vector3(-56.5, 0, 56.5)]), "curb", true)

func _place_gates(g: Dictionary) -> void:
	var pts: PackedVector3Array = g["points"]
	var nodes: Array[Node3D] = g["nodes"]
	for k in 2:
		var i := int(g["have"]) + k
		nodes[k].visible = i < pts.size()
		if i < pts.size():
			var prev := mark("cut_south") if i == 0 else pts[i - 1]
			var dir := pts[i] - prev
			dir.y = 0.0
			nodes[k].position = pts[i]
			nodes[k].basis = Basis.looking_at(dir.normalized())

func _set_waypoint(pos: Vector3) -> void:
	if pos.is_equal_approx(_waypoint):
		return
	_waypoint = pos
	var on := pos != Vector3.INF
	_beam.visible = on
	if on:
		_beam.position = pos
	_pinning = true
	G.waypoint_changed.emit(on, pos if on else Vector3.ZERO)
	_pinning = false

# ---------------------------------------------------------------- helpers

func find_crowd() -> Node3D:
	if is_instance_valid(crowd):
		return crowd
	if get_parent():
		for c in get_parent().get_children():
			if c != self and c.has_method("spawn") and c.has_method("clear"):
				crowd = c
				return crowd
	return null

func _spawn(kind: String, pos: Vector3, opts: Dictionary) -> Variant:
	var c := find_crowd()
	return c.call("spawn", kind, pos, opts) if c else null

func spawn_group(kind: String, centre: Vector3, count: int, tag: String, opts: Dictionary = {}) -> Array:
	var out: Array = []
	for i in count:
		var a := TAU * i / count + 0.4
		var p := centre + Vector3(cos(a), 0, sin(a)) * 8.0
		p.y = ground_at(p)
		var o := opts.duplicate()
		o["tag"] = tag
		out.append(_spawn(kind, p, o))
	return out

static func alive(a: Variant) -> bool:
	if not is_instance_valid(a):
		return false
	var n := a as Node
	return not n.is_queued_for_deletion() and n.get("alive") != false

func goal_pos(g: Dictionary) -> Vector3:
	return g["pos"] if g.has("pos") else mark(g["at"])

func ground_at(p: Vector3) -> float:
	if G.city and G.city.has_method("ground_height"):
		return G.city.call("ground_height", p.x, p.z)
	return p.y

func district_name(at: Vector3) -> String:
	var d := _district(at)
	return d if d != "" else "the drop"

func _district(at: Vector3 = Vector3.INF) -> String:
	if at == Vector3.INF:
		if G.player == null:
			return ""
		at = G.player.position
	if G.city and G.city.has_method("district_at"):
		return G.city.call("district_at", at)
	return ""

func near(a: Vector3, b: Vector3, radius: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length_squared() < radius * radius and absf(a.y - b.y) < 4.0

func _pget(p: Node, prop: StringName, fallback: Variant) -> Variant:
	var v: Variant = p.get(prop)
	return fallback if v == null else v

func _held(p: Node) -> bool:
	if _pget(p, &"use_virtual_input", false):
		var vi: Dictionary = p.get("virtual_input")
		return float(vi.get("interact", 0.0)) > 0.5
	return Input.is_action_pressed("interact")

func _combo_alive() -> bool:
	if G.player:
		for c in G.player.get_children():
			var pts: Variant = c.get("points")
			if pts != null and float(pts) > 0.0:
				return true
	return false

func play_sfx(id: String) -> void:
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx and sfx.has_method("play"):
		sfx.call("play", id)

func _loop(id: String, volume: float) -> void:
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx and sfx.has_method("set_loop"):
		sfx.call("set_loop", id, volume, 1.0)
