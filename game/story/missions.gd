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
const TAG_HOLD := 0.8
const TAG_REACH := 3.8
const QUIET := 5.0 ## seconds without anything before something is put in his way
const PULL := 5.5 ## metres from which those coins fly to him
const Weld := preload("res://core/weld.gd")
const Secrets := preload("res://world/parks/secrets.gd")
const Cut := preload("res://world/parks/cut.gd")
const DRAIN_AFTER := 10.0 ## seconds down in The Cut before the marker shows the way out
const Ending := preload("res://story/ending.gd")
const Flyby := preload("res://story/flyby.gd")
const CoinTrail := preload("res://story/coin_trail.gd")
const RESTART_TIME := 1.0 ## from a failure to rolling again at the checkpoint
const TRY_TIME := 8.0 ## this long without a combo worth the name counts as a try
const GOAL_STEPS: Array[float] = [0.8, 0.6, 0.4, 0.24] ## what is left of a combo goal after each miss; the last is one long grind
const FAILS_BEFORE_MENU := 3 ## this many in a row at one checkpoint bring up the results page and its way out
const HINT_AFTER := 16.0
const HINT_TIMES := 2 ## then the same hint is left alone ...
const HINT_REST := 200.0 ## ... for this many seconds of play
const HIT_NEAR := 25.0 ## metres
const BOSS_SEEN := 3.2 ## seconds between Voss going down and MISSION COMPLETE: the fall is watched first
const REPLAY_SHARE := 0.15
const MEDAL_PAY := 250 ## for each medal beyond the first
const RING_REST := 4.0 ## seconds of play before a marker takes him again after a mission: the results page comes first
const RUN_FALLS := 3 ## the package survives two of them
const CRATE_SPEED := 7.0
const TRAVEL_FROM := 30.0
const TOUCH := 3.5 ## the next story mission starts when he comes this close
const PROMPT_FROM := 8.0
const STEP_HEAL := 35.0 ## hp for reaching the next step
const LESSON_TIME := 2.0 ## a tutorial step stands at least this long
const SECRET_CASH := 250
const SECRET_BONUS := 5000
const LOOP_HEIGHT := 5.0
const SCORE_TIME := 120.0
const MEDALS: Array[int] = [15000, 60000, 150000]
## Bronze, silver, gold of a score attack: what each place gives a good rider in two minutes.
const DISTRICT_MEDALS: Dictionary = {"Diamond Plaza": [12000, 35000, 90000], "The Cut": [12000, 30000, 80000], "Razorback Yard": [12000, 28000, 70000],
	"Chrome Heights": [10000, 25000, 65000], "Neon Row": [20000, 60000, 140000]}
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
var ending_due := false ## Voss is down: the city gets its curtain call as soon as the results page is closed
var _ending_wait := 0.0
var ending: Ending ## while it plays
var legends := LegendLines.new()
var phones: Array[Node3D] = []
var dailies := Dailies.new()
var hot := HotMoney.new()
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
var _beaten := false ## Voss is down and his fall is on show: nothing can lose this mission any more
var _launches := 0
var _step: Dictionary = {}
var _goals: Array[Dictionary] = []
var _step_nodes: Array[Node] = []
var _step_origin := Vector3.ZERO
var _failed_id: String = ""
var _failed_step := 0
var _failed_t := 0.0
var _restart_in := -1.0 ## counting down to an automatic restart
var _fails := 0 ## in a row at this checkpoint
var _carry: Array = [] ## goal progress a retry keeps
var _retrying := false
var _stuck_t := 0.0
var _told: Dictionary = {} ## hint text -> [times said, not before this]
var _stuck_at := -1.0
var _slammed := false
var lost_down := false ## the last knock-out ended the mission for good: its results page is the only one he gets
var _best_combo := 0
var _run_t := 0.0 ## seconds on this mission, failures included, flyover not
var _ring_from := Vector3.INF ## where the last mission ended: no marker starts the next one there
var _ring_rest := 0.0
var _flyby: Node3D
static var _cheapest_for: Dictionary = {} ## the upgrades _cheapest_is was worked out for
static var _cheapest_is: Dictionary = {}
var _guide := ""
var _guide_t := 0.0
var _guide_seen := "" ## read once: not repeated to somebody who knows the city
var _nudged := -1
var _today_told := -1
var _on_street := false
var waypoint_label := "" ## what the marker is, for the HUD
var waypoint_foe: Node3D ## for the HUD: the nearest man the goal is about, null when it is about a place
var combo_goal := 0 ## for the HUD: points a combo needs while a goal asks for one, else 0
var combo_row := 0 ## which line of the objective text that is
var _crew_won := false ## the first fight of the mission is behind him
var _combo_peak := 0 ## what the running combo is worth
var _tries: Array[int] = [] ## combos since the goal was set that fell short of it
var _try_at := 0.0
var _small := 0 ## best of the little ones since the last real try
var _lowered := 0 ## the goal after that, kept for a retry
var _again_t := 0.0 ## how long he is still offered another go from the rail
var _again_hold := 0.0
var _trail: Node3D ## coins on the way to a mission
var _ending_age := 0.0
const FUSE_RUN := 30.0 ## metres
const HOSPITAL := 0.05 ## of his money, for a knock-out
var fail_reason := "" ## why the last mission failed, for the results page
var _pin_label := ""
var _pin_touched := false ## he has been at the pin
var _popped_at := -9.0 ## when he last left the ground on purpose
var _step_age := 0.0
var _voice_dice := RandomNumberGenerator.new() ## its own, so that a line more or less never changes a fight in a seeded run
var _rail_pick: Rail ## the long rail he was put in front of
var _line_up := false ## put him in front of the step's rail as soon as he rolls
var _shown: Dictionary = {} ## what he has already done in the tutorial, asked or not
var _manual_run := 0.0
var _grind_run := 0.0
var _leg_time := 0.0 ## what was on the clock when this leg of a longer run began
var _step_line := "" ## a step's line waiting for the last one to end
var _prompt := ""
var _secret_t := 0.0
var _retry_hold := 0.0
var _limo: MissionTargets.Limo
var _boss: Node
var _rings: Dictionary = {} ## id or "sa:District" -> Node3D
var _ring_hold := 0.0
var _ring_armed := false
var _beam: Node3D
var _reach: Node3D ## how close to the pink wall he has to be
var _waypoint := Vector3.INF
var _asked := Vector3.INF ## where the goal is; the marker may stand on the way there
var _tags: Array[Dictionary] = [] ## {pos, normal, district, node, done, mission}
var _tag_hold := 0.0
var _wall_coins: Array[Node3D] = []
var _quiet := 0.0 ## seconds in which he has heard, got and landed nothing
var _springs := 0 ## how often something was put in his way because of that
var _loose: Array[Node3D] = [] ## coins out of nowhere, gone after a while
var _boss_lost := 0 ## in a row, to Voss
var _advice := ""
var _advice_t := 0.0
var _tag_by := false ## he is riding past a marked wall
var _tag_missed := 0 ## how often he has left one again without a drop of paint
var _tag_due := 0.0 ## and until when the hint waits for a quiet moment
var _straight_t := 0.0 ## rolling without ever having steered
var _drain_t := 0.0 ## down in The Cut while the goal is up in the streets
var _logos: Array[Node3D] = []
var _logo_pos := PackedVector3Array()
var _placed := false
var _lines: Dictionary = {}
var _voice_until := 0.0
var _clock := 0.0
var _bark_ready: Dictionary = {}
var _queued: Array[String] = []
var _arrivals: Array = [] ## [kind, position] still to be put in the world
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
	{"name": "Through the Halo", "hoop": Vector3(106.5, 6.7, -84), "radius": 6.4, "reward": 500},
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
	add_child(dailies)
	add_child(hot)
	legends.medal_won.connect(func(i: int, medal: int) -> void:
		dailies.add("medal", 1.0)
		if medal > 0:
			turf.add(_district(LegendLines.LINES[i]["start"]), 0.125 * medal)
			_check_looks())
	hot.escaped.connect(func(amount: int) -> void:
		dailies.add("hot", amount)
		if amount >= 1500:
			Looks.grant("getaway"))
	dailies.streak_grew.connect(func(days: int) -> void:
		if days >= Dailies.STREAK_LOOK:
			Looks.grant("regular"))
	G.air_ended.connect(func(air: float, _height: float) -> void: dailies.add("air", air))
	G.waypoint_changed.connect(_on_waypoint)
	var path: String = (get_script() as Script).resource_path.get_base_dir() + "/lines.json"
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Array:
		for l: Dictionary in data:
			_lines[l["id"]] = l
	_beam = Markers.beam(BLUE)
	_beam.visible = false
	add_child(_beam)
	_reach = Markers.reach(MAGENTA, TAG_REACH)
	_reach.visible = false
	add_child(_reach)
	for s: Signal in [G.trick_landed, G.combo_banked, G.toast]:
		s.connect(func(_a: Variant, _b: Variant) -> void: _quiet = 0.0)
	G.subtitle.connect(func(_who: String, _text: String, _s: float) -> void: _quiet = 0.0)
	G.enemy_downed.connect(func(_kind: String, _at: Vector3) -> void: _quiet = 0.0)
	G.money_changed.connect(func(_all: int, more: int) -> void: _quiet = 0.0 if more > 0 else _quiet)
	G.combo_banked.connect(_on_banked)
	G.combo_lost.connect(_on_combo_lost)
	G.trick_landed.connect(_on_trick)
	G.bailed.connect(_on_bailed)
	G.enemy_downed.connect(_on_enemy_downed)
	G.player_down.connect(_on_player_down)
	G.hp_changed.connect(_on_hp)
	G.heat_changed.connect(_on_heat)
	G.combo_updated.connect(func(_line: String, points: int, mult: int) -> void:
		_job_mult = maxi(_job_mult, mult)
		_combo_peak = maxi(_combo_peak, points * mult))
	G.game_state_changed.connect(func(st: String) -> void:
		if st == "title":
			abort()
		elif st == "play" and _failed_id != "" and not restarting():
			_turned_down.call_deferred())

# ---------------------------------------------------------------- public API

func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var open := true
	for d in _defs:
		var done: bool = G.missions_done.has(d["id"])
		out.append({"id": d["id"], "title": d["title"], "blurb": str(d["blurb"]) + (_medal_note(d["id"]) if done else ""), "medals": medals_of(d["id"]).count(true), "reward": replay_pay(d) if done else int(d["reward"]), "done": done, "unlocked": done or open, "pos": mark(d["mark"])})
		open = done
	return out

## The story pays in full once. After that the medals are the reason to come back.
static func replay_pay(def: Dictionary) -> int:
	return roundi(int(def["reward"]) * float(def.get("replay", REPLAY_SHARE)))

## The third medal is a big combo, or the clock where a mission leaves no room for one.
func third_medal(id: String) -> String:
	var fast := _fast(id)
	return "finish in under %d seconds" % int(fast) if fast > 0.0 else "bank a %s combo" % commas(_combo_medal(id))

## For the results page, in the order of medals_of().
func medal_labels(id: String) -> PackedStringArray:
	var fast := _fast(id)
	var third := "UNDER %d SECONDS" % int(fast)
	if fast <= 0.0:
		third = commas(_combo_medal(id)) + " COMBO"
		var best := best_combo_in(id)
		if best > 0 and not medals_of(id)[2]: # how close he has come
			third = "COMBO %s / %s" % [commas(best), commas(_combo_medal(id))]
	return PackedStringArray(["CLEARED", "NEVER SLAMMED", third])

## What the third medal asks for where it is not the clock. Set at what a good run of that mission reaches.
func _combo_medal(id: String) -> int:
	for d in _defs:
		if d["id"] == id:
			return int(d.get("combo", 10000))
	return 10000

func best_combo_in(id: String) -> int:
	return int((G.collectibles.get("combo_in", {}) as Dictionary).get(id, 0))

func _fast(id: String) -> float:
	for d in _defs:
		if d["id"] == id:
			return float(d.get("fast", 0.0))
	return 0.0

## [cleared, never slammed, the third one], the three on the results page, kept across replays.
func medals_of(id: String) -> Array[bool]:
	var bits := int((G.collectibles.get("medals", {}) as Dictionary).get(id, 1 if G.missions_done.has(id) else 0))
	return [bits & 1 != 0, bits & 2 != 0, bits & 4 != 0]

func _medal_note(id: String) -> String:
	var won := medals_of(id)
	var left := PackedStringArray()
	if not won[1]:
		left.append("never get slammed")
	if not won[2]:
		left.append(third_medal(id))
	return "  Medals %d/3%s" % [won.count(true), "." if left.is_empty() else ": " + ", ".join(left) + "."]

func _save_medals(id: String) -> void:
	var all: Dictionary = G.collectibles.get("medals", {})
	var before := medals_of(id).count(true)
	var third := _run_t < _fast(id) if _fast(id) > 0.0 else _best_combo >= _combo_medal(id)
	var bests: Dictionary = G.collectibles.get("combo_in", {})
	bests[id] = maxi(int(bests.get(id, 0)), _best_combo)
	G.collectibles["combo_in"] = bests
	all[id] = int(all.get(id, 0)) | 1 | (0 if _slammed else 2) | (4 if third else 0)
	G.collectibles["medals"] = all
	var won := medals_of(id).count(true)
	if won > maxi(before, 1):
		var cash := MEDAL_PAY * (won - maxi(before, 1))
		G.add_money(cash)
		G.toast.emit("%s: %s  +$%d" % ["All three medals" if won == 3 else "New medal", _def.get("title", ""), cash], "money")
	_check_looks()

func _check_looks() -> void:
	if G.missions_done.has("m8"):
		Looks.grant("hostile")
	if range(LegendLines.LINES.size()).all(func(i: int) -> bool: return LegendLines.best(i) > 0):
		Looks.grant("gold_lines")
	if _defs.filter(func(d: Dictionary) -> bool: return medals_of(d["id"]).count(true) == 3).size() >= 6:
		Looks.grant("spotless")

func start(id: String) -> void:
	if id.begins_with("job_"):
		start_job(id.trim_prefix("job_"))
		return
	if id.begins_with("legend_"):
		var at: Vector3 = LegendLines.LINES[clampi(int(id.trim_prefix("legend_")), 0, LegendLines.LINES.size() - 1)]["start"]
		G.waypoint_changed.emit(true, at)
		return
	for row in list_jobs() + legend_lines():
		if row["id"] == id and row.has("pos"):
			G.waypoint_changed.emit(true, row["pos"])
			return
	for d in _defs:
		if d["id"] == id:
			# picked on the map from across town: go there, so its opening works as built
			var at := mark(d["mark"])
			if G.player and G.player.position.distance_to(at) > TRAVEL_FROM and G.player.has_method("teleport"):
				G.player.call("teleport", at + Vector3.UP * 0.1, Vector3.FORWARD)
			start_def(d, 0)
			_face_goal(_step_origin)
			if flyovers and d.get("opening", false) and _rig() != null and G.player != null and not targets().is_empty():
				pieces.opening(G.player.position, targets()[0])
			elif flyovers and not d.get("safe", false):
				_begin_flyover()
			return
	push_warning("Missions: unknown id " + id)

## Run any mission definition in the MissionData format.
func start_def(def: Dictionary, from_step: int = 0) -> void:
	abort()
	(load("res://ai/boss.gd") as GDScript).call("reset_checkpoint") # a fresh start meets all of Voss
	_fails = 0
	_boss_lost = 0
	_slammed = false
	_best_combo = 0
	_run_t = 0.0
	_crew_won = false
	_lowered = 0
	G.mission_started.emit(def["id"], def["title"])
	_launch(def, from_step)
	_street_music(def.has("job"))

func _launch(def: Dictionary, from_step: int) -> void:
	_drop_ending()
	_drop_trail()
	pieces.drop_waiting()
	_show_prompt("")
	_pin = Vector3.INF
	_place_world()
	_ring_from = Vector3.INF
	if turf.has_method("end_raid"):
		turf.call("end_raid") # a raid does not follow him into a mission
	_def = def
	_beaten = false
	_launches += 1
	active = def["id"]
	_ring_armed = false
	_job_mult = 1
	_shown.clear()
	for key: String in _rings: # never on top of the hero
		if not key.begins_with("sa:"):
			(_rings[key].get_node(^"logo") as Node3D).visible = false
	_guide = ""
	legends.stop("")
	play_sfx("mission_start")
	_begin_step(from_step)

func abort() -> void:
	pieces.stop_roll()
	_end_flyover()
	_clear_step()
	_clear_mission()
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx and sfx.has_method("drop_orders"): # nobody is told what to do in a mission that is over
		sfx.call("drop_orders")
	_failed_id = ""
	_restart_in = -1.0
	_carry = []
	if score_district != "":
		_street_music(false)
		score_district = ""
		time_left = -1.0
		G.mission_timer.emit(-1.0)
		G.mission_objective.emit("", -1.0)

## The results page is closed. RETRY has restarted the mission by now; anything else means he is moving on.
func _turned_down() -> void:
	# getting up from a slam is "play" for a moment before the results page opens: that is no answer yet
	if active == "" and G.state == "play":
		_failed_id = ""

## A failed story mission is about to put the player back at its checkpoint.
func restarting() -> bool:
	return _restart_in >= 0.0

## Restart the failed (or current) step. Nothing earlier is lost, and neither is what was already done in it.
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
	var quick := restarting()
	var carry := _carry.duplicate()
	abort()
	G.last_hit_by = ""
	if G.hp < G.max_hp:
		G.heal(G.max_hp)
	var p := G.player
	if p and p.has_method("teleport"):
		p.call("teleport", origin, Vector3.FORWARD)
		_prev_pos = origin
	_carry = carry
	_retrying = true
	if not quick:
		G.mission_started.emit(id, def["title"])
	_launch(def, from)
	_retrying = false
	_carry = []
	_face_goal(origin)
	_advise()

## Beaten twice at the same place: she says what to do about it, and against Voss what to buy.
func _advise() -> void:
	_advice = ""
	if _goals.is_empty() or _fails < 2 and _boss_lost < 2:
		return
	var kind: String = _goals[0]["type"]
	if kind == "boss":
		_advice = MissionData.VOSS_ADVICE[clampi(int((load("res://ai/boss.gd") as GDScript).get("checkpoint")), 1, 3)]
	elif _fails >= 2:
		_advice = MissionData.HINTS.get(kind, "")
	_advice_t = 1.5

func _tick_advice(delta: float) -> void:
	if _advice == "":
		return
	_advice_t -= delta
	if _advice_t <= 0.0 and _clock >= _voice_until or _advice_t < -6.0:
		tip(_advice)
		_advice = ""

## What to buy before the next go: the first of the useful ones that has room, with what it takes.
func _gear_advice() -> String:
	for id in MissionData.VOSS_GEAR:
		for item in shop_items():
			var level := G.upgrade(id)
			if item["id"] != id or level >= int(item["max"]):
				continue
			var cost: int = (item["cost"] as Callable).call(level)
			if G.money >= cost:
				return " %s %d would help: $%s at Della's shop, and you have it." % [item["name"], level + 1, commas(cost)]
			return " %s %d would help. $%s to go: a street job or two." % [item["name"], level + 1, commas(cost - G.money)]
	return ""

## Jobs and score attacks run on the street track, unless a chase or Voss owns the music.
func _street_music(on: bool) -> void:
	if on == _on_street:
		return
	_on_street = on
	var c := find_crowd()
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx and G.heat < 2.0 and not (c and c.get("music_lock") == true):
		sfx.call("music", "street" if on else "skate")

## The clock stands still while it plays, so nothing else may start under it.
func _drop_ending() -> void:
	ending_due = false
	if ending != null:
		ending.queue_free()
		_end_ending(Vector3.INF)

## Quitting to the title or starting over: nothing of the chase comes along.
func leave() -> void:
	abort()
	pieces.drop_waiting()
	if _flyby:
		_flyby.call("rest") # or Voss hangs over the Yard in the next game
	_queued.clear() # Voss does not comment on the last game in the next one
	_drop_ending()
	_drop_trail()
	_show_prompt("")
	hot.pot = 0
	_last_heat = 0
	_pin = Vector3.INF
	_ring_armed = false

## Put down on a marker: it stays quiet until he has rolled off it.
func disarm_ring() -> void:
	_ring_armed = false

## Point him at the first target; steps that are a chase begin already rolling.
func _face_goal(at: Vector3) -> void:
	var p := G.player
	var ahead := targets()
	if p == null or not p.has_method("teleport") or ahead.is_empty():
		return
	var facing: Vector3 = _step.get("look", (ahead[0] - at) * Vector3(1, 0, 1))
	if facing.length() < 1.0 or p.position.distance_to(at) > 1.0:
		return
	facing = facing.rotated(Vector3.UP, -float(_step.get("aside", 0.0))) # beside him, or his own back hides it
	p.call("teleport", at, facing.normalized())
	if _step.get("roll", false):
		p.set("velocity", facing.normalized() * 7.0)

func score_attack(district: String) -> void:
	if not DISTRICT_MARKS.has(district):
		return
	abort()
	_drop_ending()
	if turf.has_method("end_raid"):
		turf.call("end_raid")
	score_district = district
	score = 0
	time_left = SCORE_TIME
	_ring_armed = false
	_guide = ""
	_show_prompt("")
	_pin = Vector3.INF
	waypoint_label = ""
	_set_waypoint(Vector3.INF) # nothing pulls him out of the district
	play_sfx("mission_start")
	_street_music(true)
	G.mission_started.emit("score:" + district, "Score Attack: " + district)
	G.toast.emit("Two minutes. Only combos banked in %s count" % district, "info")

static func shop_items() -> Array[Dictionary]:
	var rows := [
		["pop", "Pop Deck", "Higher ollies.", 1000], ["speed", "Hot Bearings", "Faster top speed.", 1000],
		["balance", "Gyro Trucks", "Easier grinds and manuals.", 800], ["armor", "Ballistic Techwear", "Take less damage.", 1300],
		["blaster", "Coin Blaster", "+15 % damage per level, 3 more shots.", 1100], ["overclock", "Overclock Core", "Longer Overclock.", 1500],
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

## The subtitle goes up when the mixer starts the line, not before; a line it drops is not written either.
func say(id: String) -> void:
	if not _lines.has(id):
		return
	var l: Dictionary = _lines[id]
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx and sfx.has_method("say") and sfx.call("recorded", id):
		var dur: float = sfx.call("say", id, _speaker_at(l["speaker"]), 1, _show_line.bind(String(l["speaker"]), String(l["text"])))
		if dur > 0.0:
			_voice_until = maxf(_voice_until, _clock + dur)
		return
	_show_line(1.2 + 0.28 * String(l["text"]).split(" ").size(), l["speaker"], l["text"])

func _show_line(dur: float, speaker: String, text: String) -> void:
	_voice_until = _clock + dur
	G.subtitle.emit(speaker, text, dur)

## Razorbacks and Voss are in the street: their lines come from where they stand. Everyone else is on the radio.
func _speaker_at(speaker: String) -> Vector3:
	var kind: String = {"RAZORBACK": "thug", "VOSS": "boss"}.get(speaker, "")
	var c := find_crowd()
	if kind == "" or c == null or G.player == null:
		return Vector3.INF
	var best := Vector3.INF
	for a: Variant in c.get("actors"):
		if alive(a) and (a as Node).get("kind") == kind:
			var at := (a as Node3D).position
			if best == Vector3.INF or at.distance_to(G.player.position) < best.distance_to(G.player.position):
				best = at
	return best if best.distance_to(G.player.position) < 40.0 else Vector3.INF

## Say it once whoever is talking has finished.
func queue_line(id: String) -> void:
	_queued.append(id)

## Optional chatter: skipped while someone is talking or on cooldown.
func bark(ids: Array[String], key: String, cooldown: float) -> bool:
	var sfx := get_node_or_null(^"/root/Sfx")
	if _clock < _voice_until or _clock < float(_bark_ready.get(key, 0.0)) or (sfx and sfx.has_method("voice_free") and not sfx.call("voice_free", 1)):
		return false
	# the mixer knows which of them has been silent the longest
	var id: String = sfx.call("pick_line", ids) if sfx and sfx.has_method("pick_line") else ids[_voice_dice.randi() % ids.size()]
	if id == "":
		return false # everything there is to say about this was said in the last ten minutes
	_bark_ready[key] = _clock + cooldown
	say(id)
	return true

func mark(mark_name: String) -> Vector3:
	var city := G.city
	if city:
		var marks: Dictionary = city.get("marks")
		if marks.has(mark_name):
			return marks[mark_name]
	return MissionData.MARKS.get(mark_name, Vector3.ZERO)

## Still on the ground and not on the ramp: pointing at the top from here leads under the tower and no further.
func _below(g: Dictionary) -> bool:
	if not g.has("via") or G.player == null or G.player.position.y > 2.0:
		return false
	var foot := mark(g["via"])
	var p := G.player.position
	return absf(p.x - foot.x) > 3.5 or p.z < foot.z - 1.0 or p.z > foot.z + 48.0

## How far from the Yard counts as out. Lighting the fuse near its edge must still leave a run, not two steps.
func _way_out(g: Dictionary) -> float:
	var from := (_step_origin - goal_pos(g)) * Vector3(1, 0, 1)
	return clampf(from.length() + FUSE_RUN, float(g["metres_out"]), float(g["metres_out"]) + 16.0)

## Positions of the current step's unfinished targets (map pins, tests).
func targets() -> PackedVector3Array:
	var out := PackedVector3Array()
	for g in _goals:
		if g["done"]:
			continue
		match String(g["type"]):
			"tag":
				var walls := PackedVector3Array()
				for t in _tags:
					if t["mission"] and not t["done"]:
						walls.append(_tag_front(t))
				var near_first := Array(walls)
				if G.player: # the opening looks at the first one, and he is turned towards it
					var here := G.player.position
					near_first.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(here) < b.distance_squared_to(here))
				out.append_array(PackedVector3Array(near_first))
			"race":
				var gates: PackedVector3Array = g["points"]
				out.append(gates[int(g["have"])])
			"collect", "destroy":
				if _needs_ramp(g):
					out.append(_nearest_ramp())
					continue
				for n: Node3D in g["nodes"]:
					if is_instance_valid(n) and n.visible:
						out.append(n.position)
			"goto", "boss":
				out.append(mark(g["via"]) if _below(g) else goal_pos(g))
			"survive":
				if g.has("at") and G.player and not near_flat(G.player.position, goal_pos(g), g["radius"]):
					out.append(goal_pos(g))
			"leave": # any way out counts; the marker shows the one towards home
				var from := goal_pos(g)
				var home := ((mark("hq") - from) * Vector3(1, 0, 1)).normalized()
				out.append(from + home * (_way_out(g) + 4.0))
			"hop", "chase", "power", "stealth", "defend", "line":
				pieces.targets(g, out)
			"bank":
				if g.get("rail", false):
					out.append(_rail_end())
				elif g.has("pos"):
					out.append(g["pos"])
			"bet", "heat":
				out.append(g["pos"])
			"flight": # up there it is the landing, down here the way back up
				out.append(g["land"] if G.player and G.player.position.y > 3.0 else mark(g["at"]))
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

## The bags hang over the road on The Loop, and he is still down here.
func _needs_ramp(g: Dictionary) -> bool:
	if g["type"] != "collect" or G.player == null or G.player.position.y > LOOP_HEIGHT:
		return false
	return (g["nodes"] as Array).any(func(n: Node3D) -> bool: return n.visible and n.position.y > LOOP_HEIGHT + 1.0)

func _nearest_ramp() -> Vector3:
	var best := Vector3.INF
	for id: String in ["loop_a", "loop_b", "loop_c", "loop_d"]:
		var at := mark(id)
		if best == Vector3.INF or at.distance_to(G.player.position) < best.distance_to(G.player.position):
			best = at
	return best

# ---------------------------------------------------------------- waypoint label

## From the mark of the same row in StreetJobs.PHONE_MARKS: forecourt corner, planter, clear of the yard and Heights fights,
## shop wall, street above the drain, beside the foot of the mega ramp's way up.
const PHONE_SPOTS: Array[Vector3] = [Vector3(-16.6, 0, -0.6), Vector3(-8.5, 0, 8.5), Vector3(1, 0, -33), Vector3(-21, 0, 26), Vector3(-8.3, 0, 1.5), Vector3(18.2, 0, 8), Vector3(13, -16, -28)]
const BOSS_FALL := 3.0 ## seconds on the wall clock, as long as ai/boss.gd shows his fall
const PLACES: Dictionary = {"plaza": "Diamond Plaza", "yard": "The Yard", "heights": "Chrome Heights", "neon_row": "Neon Row", "hq": "Shoe HQ", "cut": "The Cut",
	"shop": "Shop", "boss_arena": "Voss Terrace", "mega_top": "Mega Ramp"}
const LABELS: Dictionary = {"tag": "Pink wall", "collect": "Money bag", "race": "Gate", "destroy": "Crate", "defeat": "Razorback", "takedown": "Target", "hop": "Convoy", "chase": "Courier", "leave": "Way out",
	"power": "Power rail", "stealth": "Shoe HQ", "defend": "HQ shutter", "boss": "Baron Voss", "skitch": "Limo", "grind": "Rail", "line": "Checkpoint", "bet": "The bet", "heat": "Nova", "bank": "Long rail", "flight": "Mega Gap"}

func _goal_label() -> String:
	for g in _goals:
		if g["done"] or not (LABELS.has(g["type"]) or g["type"] == "goto"):
			continue
		if g["type"] == "goto":
			if _def.get("job", "") == "run":
				return "Delivery"
			return str(g.get("label", g.get("place", PLACES.get(g.get("at", ""), "Delivery"))))
		return "Ramp to The Loop" if _needs_ramp(g) else str(g.get("label", LABELS[g["type"]]))
	return ""

func _row_label(at: Vector3) -> String:
	for row in list_jobs() + legend_lines() + list():
		if row.has("pos") and row.get("unlocked", true) and (row["pos"] as Vector3).distance_to(at) < 1.0:
			return row["title"]
	return ""

# ---------------------------------------------------------------- map pages

func list_jobs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not G.missions_done.is_empty():
		out.append_array(dailies.rows())
		out.append(StreetJobs.run_row())
	for i in StreetJobs.TYPES.size():
		var type := StreetJobs.TYPES[i]
		out.append({"id": "job_" + type, "title": StreetJobs.TITLES[type], "blurb": StreetJobs.BLURBS[type] + StreetJobs.note(type), "reward": StreetJobs.offer(type),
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
			var n := (line["via"] as Array).size()
			goal.append("pass %d marker%s" % [n, "" if n == 1 else "s"])
		var blurb := "Start on the mark: %s in %d s." % [", ".join(goal), int(line["time"])]
		var next := LegendLines.next_target(i)
		if best > 0:
			blurb += " Best %d (%s)." % [best, LegendLines.MEDAL_NAMES[LegendLines.medal_for(i, best)]]
		if next != "":
			blurb += " %s." % (next.left(1).to_upper() + next.substr(1))
		out.append({"id": "legend_%d" % i, "title": line["name"], "name": line["name"], "blurb": blurb, "best": best,
			"reward": 0 if best > 0 else LegendLines.CLEAR_CASH, "pos": line["start"], "done": best > 0, "unlocked": true, "active": legends.active == i})
	for district: String in DISTRICT_MARKS:
		var rec: Dictionary = G.collectibles.get("sa_" + district, {})
		var got := int(rec.get("medal", 0))
		var blurb := "Two minutes. Bank combos inside the district: bronze %d, silver %d, gold %d." % medals_in(district)
		if rec.has("best"):
			blurb += " Best %d (%s)." % [int(rec["best"]), MEDAL_NAMES[got]]
		out.append({"id": "sa:" + district, "title": "Score Attack: " + district, "name": "Score Attack: " + district, "blurb": blurb, "best": int(rec.get("best", 0)),
			"reward": MEDAL_CASH[mini(got + 1, 3)] if got < 3 else 0, "pos": mark(DISTRICT_MARKS[district]) + Vector3(7, 0, 0), "done": got >= 3, "unlocked": true, "active": score_district == district})
	out.append_array(secret_rows())
	return out

func reputation() -> Dictionary:
	var level := StreetJobs.rep()
	return {"level": level, "title": StreetJobs.RANKS[mini(level / 4, StreetJobs.RANKS.size() - 1)],
		"xp": level, "next": StreetJobs.MAX_REP, "progress": float(level) / StreetJobs.MAX_REP}

func list_tints() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var current := tint()
	for i in Looks.total():
		var row := {"index": i, "color": Looks.board(i), "suit": Looks.suit(i), "unlocked": Looks.unlocked(i), "current": i == current, "how": "reach reputation %d" % i, "name": "Glow %d" % (i + 1)}
		if i >= StreetJobs.TINTS.size():
			var e: Dictionary = Looks.EARNED[i - StreetJobs.TINTS.size()]
			row["how"] = e["how"]
			row["name"] = e["name"]
		out.append(row)
	return out

func tint() -> int:
	var i := int(G.collectibles.get("tint", 0))
	return i if Looks.unlocked(i) else 0

## At the edge of the place, 3 m or more from every rail and line, and off the ground people ride.
func phone_pos(index: int) -> Vector3:
	var at := mark(StreetJobs.PHONE_MARKS[index]) + PHONE_SPOTS[index]
	at.y = ground_at(at)
	return at

func _on_waypoint(on: bool, at: Vector3) -> void:
	if _pinning:
		return
	_pin = at if on else Vector3.INF
	_pin_touched = false
	_pin_label = _row_label(at) if on else ""
	waypoint_label = _pin_label
	_waypoint = _pin
	_beam.visible = on
	if on:
		_beam.position = at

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
	if not found.is_empty():
		_set_waypoint(found[0]) # not the ring he has just ridden through: that lies behind him now
	_intro_left = INTRO_TIME
	_skip_was = true
	if G.player.has_method("set_input_enabled"):
		G.player.call("set_input_enabled", false)
		_froze_input = true

func intro_running() -> bool:
	return _intro_left > 0.0 or pieces.rolling_in()

func _tick_flyover(p: Node3D, delta: float) -> void:
	# nobody gets to hit him while he cannot move
	var combat := get_tree().get_first_node_in_group("combat")
	if combat:
		combat.set("_immune", 0.5)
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
		var ahead := targets()
		if _step.get("roll", false) and not ahead.is_empty(): # he has coasted to a stop while we looked round
			G.player.set("velocity", ((ahead[0] - G.player.position) * Vector3(1, 0, 1)).normalized() * 7.0)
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
	if def["job"] in ["run", "haul"]:
		reward = roundi(reward * (RUN_FALLS - int(def.get("fallen", 0))) / float(RUN_FALLS))
		reward = roundi(reward * (1.0 + 0.1 * mini(_job_mult, 20)))
	dailies.add("job", 1.0)
	turf.add(_district(), 0.125)
	var level := StreetJobs.rep()
	if level < StreetJobs.MAX_REP:
		G.collectibles["rep"] = level + 1
		# wear the new one unless he has picked something else on purpose
		if int(G.collectibles.get("tint", 0)) == level:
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
	_phone_near = near # the prompt at the foot of the screen says what it pays
	_phone_hold = _phone_hold + delta if near >= 0 and _held(p) and _failed_id == "" else 0.0
	if _phone_hold >= 0.4 and (hunted() or boss_here()):
		_phone_hold = -2.0
		G.toast.emit("Not while they are on you. Lose them first", "bad")
	elif _phone_hold >= 0.4:
		_phone_hold = 0.0
		start_job(StreetJobs.TYPES[near], phones[near].position)

## Colours only: any unlocked look may be worn.
func set_tint(index: int) -> void:
	if index < StreetJobs.TINTS.size():
		index = clampi(index, 0, StreetJobs.rep())
	elif not Looks.unlocked(index):
		return
	G.collectibles["tint"] = index
	apply_tint()
	G.save_game()

func apply_tint() -> void:
	var visual := get_parent().get_node_or_null(^"RiderVisual") if get_parent() else null
	if visual == null or not visual.has_method("set_glow"):
		return
	var i := tint()
	visual.call("set_glow", Looks.suit(i))
	var board: Variant = visual.get("board")
	if board is Node and (board as Node).has_method("set_glow"):
		(board as Node).call("set_glow", Looks.board(i))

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
	turf.refresh()
	_check_looks()
	apply_tint()
	_nudged = -1

# ---------------------------------------------------------------- steps

func _begin_step(i: int) -> void:
	_clear_step()
	step_index = i
	var steps: Array = _def["steps"]
	_step = steps[i]
	_prev_pos = G.player.position if G.player else mark(_def.get("mark", "spawn"))
	if not _retrying:
		# the last solid ground, not a rail or a gap he happened to be over
		_step_origin = _prev_pos
		if G.player and int(_pget(G.player, &"state", GROUND)) != GROUND:
			_step_origin = _pget(G.player, &"_safe_pos", _prev_pos)
		if _step.has("start"): # a retry begins there: on the tower's corner, straight on is over the side
			_step_origin = mark(_step["start"])
	var clock := time_left
	time_left = _step.get("time", -1.0)
	if _step.has("least"): # one clock over several steps: go on with what is left, or a fair minimum
		if _retrying: # a little more each time, or a tight start stays a tight start for ever
			time_left = _leg_time + minf(4.0 * _fails, 12.0)
		elif clock > 0.0:
			time_left = maxf(clock, float(_step["least"]))
		_leg_time = time_left
	_stuck_t = 0.0
	_step_age = 0.0
	_stuck_at = -1.0
	for k in (_step["goals"] as Array).size():
		var g: Dictionary = (_step["goals"][k] as Dictionary).duplicate()
		var kept: Dictionary = _carry[k] if k < _carry.size() else {}
		g["have"] = float(kept.get("have", 0.0))
		g["done"] = false
		g["need"] = float(g.get("count", g.get("metres", g.get("seconds", g.get("score", g.get("gates", 1))))))
		if _def.get("safe", false) and _shown.has(g["type"]):
			g["have"] = g["need"] # he has done it already: say so and move on, do not ask again
		if g["type"] == "bank" and _retrying and _lowered > 0:
			g["score"] = _lowered
			g["need"] = float(_lowered)
		_goals.append(g)
		_setup_goal(g) # waves and rails are only counted in here
		g["done"] = float(g["have"]) >= float(g["need"]) - 0.001
		if kept.has("left"):
			_hide_finished(g, kept["left"])
	if _step.has("spawn"):
		var s: Dictionary = _step["spawn"]
		var count := int(s["count"])
		for g in _goals:
			if g["type"] == "defeat":
				count = int(g["need"]) - int(g["have"])
		# one body per frame: a whole crew at once is a visible stutter
		for at in spawn_ring(s.get("pos", mark(s.get("at", ""))), count):
			_arrivals.append([s["kind"], at])
		if s.has("last") and not _arrivals.is_empty():
			_arrivals.back()[0] = s["last"]
	pieces.enter(_step, _retrying)
	if _retrying:
		pass # he has heard it
	elif i == 0 and _def.get("greet", false): # she says hello before she talks business
		if _clock < _voice_until:
			_queued.push_front(_def["stakes"])
			_queued.push_front(_step["say"])
		else:
			say(_step["say"])
			_queued.push_front(_def["stakes"])
	elif i == 0 and _def.has("stakes"):
		_step_line = _step.get("say", "")
		if _clock < _voice_until:
			_queued.push_front(_def["stakes"])
		else:
			say(_def["stakes"])
	elif _step.get("fuse", false):
		say(_step["say"]) # an order: the mixer fades out idle talk for it
	elif _step.has("say"):
		_step_line = _step["say"] # an older one still waiting is out of date by now
	_line_up = _step.get("line_up", false) and not _goals.all(func(g: Dictionary) -> bool: return g["done"])
	if _step.has("then") and not _retrying:
		_queued.append(_step["then"])
	_last_obj = ""
	_hud_t = 0.0

## What a failed step had already achieved, goal by goal.
func _progress_kept() -> Array:
	var out: Array = []
	for g in _goals:
		var kept := {}
		if String(g["type"]) in ["tag", "collect", "destroy", "defeat", "hop", "power", "defend", "grind"]:
			kept["have"] = g["have"]
		var nodes: Array = g.get("nodes", []) if g["type"] in ["collect", "destroy"] else g.get("marks", [])
		if not nodes.is_empty():
			kept["left"] = range(nodes.size()).filter(func(i: int) -> bool: return is_instance_valid(nodes[i]) and nodes[i].visible)
		out.append(kept)
	return out

func _hide_finished(g: Dictionary, left: Array) -> void:
	var nodes: Array = g.get("nodes", g.get("marks", []))
	for i in nodes.size():
		if left.has(i):
			continue
		nodes[i].visible = false
		if nodes[i] is MissionTargets.Crate:
			nodes[i].hp = 0.0
			nodes[i].collision_layer = 0

func _setup_goal(g: Dictionary) -> void:
	match String(g["type"]):
		"tag":
			_pick_mission_tags(int(g["count"]) - int(g["have"]), g.get("walls", []))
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
			var perches := _crate_perches(n / 2)
			for i in n:
				var a := TAU * i / n
				var c := MissionTargets.Crate.new()
				if i < perches.size():
					c.position = perches[i]
				else:
					c.position = centre + Vector3(cos(a), 0, sin(a)) * (9.0 + 3.0 * (i % 2))
					c.position.y = ground_at(c.position)
				c.smashed.connect(_on_crate)
				add_child(c)
				nodes.append(c)
				_step_nodes.append(c)
			g["nodes"] = nodes
		"bank":
			if g.get("rail", false):
				_light_rail()
		"skitch":
			_limo = MissionTargets.Limo.new(limo_lane())
			_limo.dist = _limo.lane.closest(G.player.position if G.player else mark("shop"))["dist"] + 15.0
			add_child(_limo)
		"takedown":
			var actors: Array = []
			for at: Vector3 in g.get("spots", [mark(g.get("at", "yard"))]):
				actors.append(_spawn(g.get("kind", "thug"), at, {"tag": "mission", "hp": g["hp"], "guard": true, "radius": 6.0, "gunner": false}))
			g["actors"] = actors
			g["need"] = float(actors.size())
		"escape":
			G.add_heat(float(g["heat"]) - G.heat)
		"boss":
			var at := mark(g["at"])
			_boss = _spawn("boss", at, {"tag": "mission", "hp": g["hp"], "center": at}) as Node
			_taunt_t = 8.0
		_:
			g["from_wave"] = int(g["have"])
			var kept: float = g["have"]
			pieces.setup(g)
			g["have"] = kept

## Crates standing on rails in the Yard: grind through them.
func _crate_perches(count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	if G.city == null:
		return out
	var rails: Array = (G.city.get("rails") as Array).filter(func(r: Rail) -> bool:
		var mid := r.sample(r.length * 0.5)
		return r.kind in ["rail", "ledge"] and r.length >= 6.0 and mid.y < 2.0 and mid.distance_to(mark("yard")) < 45.0 and _district(mid) == "Razorback Yard")
	rails.sort_custom(func(a: Rail, b: Rail) -> bool: return a.length > b.length)
	for r: Rail in rails:
		var mid := r.sample(r.length * 0.5)
		var clear := true
		for o in out:
			clear = clear and o.distance_to(mid) > 6.0
		if clear and out.size() < count:
			out.append(mid)
	return out

func add_step_node(n: Node) -> void:
	_step_nodes.append(n)
	if n.get_parent() == null:
		add_child(n)

func step_nodes() -> Array[Node]:
	return _step_nodes

func _clear_step() -> void:
	_step_line = ""
	waypoint_foe = null
	combo_goal = 0
	_tries.clear()
	_try_at = 0.0
	_small = 0
	_combo_peak = 0
	if _again_t > 0.0:
		_again_t = 0.0
		_show_prompt("")
	_arrivals.clear()
	pieces.restore()
	for n in _step_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_step_nodes.clear()
	_wall_coins.clear()
	_goals.clear()
	for i in _tags.size():
		var t := _tags[i]
		t["mission"] = false
		if t.get("lent", false): # rival only for the replay
			t["lent"] = false
			if not t["done"]:
				t["done"] = true
				_show_tag(i, true)
	_queued.assign(_queued.filter(func(id: String) -> bool: return id.begins_with("voss_")))

func _clear_mission(keep_panel: bool = false) -> void:
	if active == "":
		return
	active = ""
	if not keep_panel:
		_street_music(false)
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
	if not keep_panel:
		G.mission_objective.emit("", -1.0)
	G.boss_hp.emit("", -1.0)

func _complete_step() -> void:
	if _step.has("combo_bonus") and _combo_alive():
		var bonus := roundi(int(_step["combo_bonus"]) * (REPLAY_SHARE if G.missions_done.has(active) else 1.0))
		G.add_money(bonus)
		G.toast.emit("Combo delivery bonus +$%d" % bonus, "money")
	_fails = 0
	if G.hp > 0.0:
		G.heal(STEP_HEAL)
	if _step.has("finale"):
		var at: Vector3 = G.player.position if G.player else mark("spawn")
		for g in _goals:
			if is_instance_valid(g.get("car")):
				at = (g["car"] as Node3D).position
		pieces.finale(_step["finale"], at)
	if step_index + 1 < (_def["steps"] as Array).size():
		play_sfx("pickup")
		_begin_step(step_index + 1)
		return
	var id := active
	var def := _def
	var reward: int = replay_pay(def) if G.missions_done.has(id) else int(def["reward"])
	_clear_step()
	_clear_mission()
	if def.has("job"):
		reward = _finish_job(def)
	else:
		G.missions_done[id] = true
		var tricks: Variant = G.player.get("tricks") if G.player else null
		if tricks != null: # the combo he comes in on counts, banked or not
			_best_combo = maxi(_best_combo, int(tricks.call("total")))
		_save_medals(id)
	_ring_armed = false
	_ring_from = G.player.position if G.player else Vector3.INF
	_ring_rest = RING_REST
	G.add_money(reward)
	play_sfx("mission_win")
	G.mission_finished.emit(id, def["title"], true, reward)
	var menus := get_parent().get_node_or_null(^"Menus") if get_parent() else null
	if menus and id == "m8":
		menus.set("_pending_t", BOSS_SEEN)
	var outro: Array = def.get("outro", [])
	for i in outro.size():
		_queued.append(outro[i])
	if id == "m8":
		G.toast.emit("You own the streets", "good")
		ending_due = true
		_ending_wait = 3.0 + BOSS_SEEN
		_ending_age = 0.0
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
	_def.erase("fallen") # another go starts with a whole package
	_failed_step = step_index
	_fails += 1
	var quick := not _def.has("job") and _fails < FAILS_BEFORE_MENU
	var carry := _progress_kept()
	if _goals.any(func(g: Dictionary) -> bool: return g["type"] == "boss"):
		_boss_lost += 1
	fail_reason = reason
	if _boss_lost >= 2 and not quick:
		fail_reason += _gear_advice()
	hot.lose()
	_last_heat = 0 # failing is not shaking them off
	G.add_heat(-5.0)
	_clear_step()
	_clear_mission(quick)
	_carry = carry
	_failed_id = id
	_failed_t = 15.0
	play_sfx("mission_fail")
	_drop_lines()
	if _clock >= float(_bark_ready.get("retry", 0.0)):
		_bark_ready["retry"] = _clock + 25.0
		say("retry")
	if quick:
		_restart_in = RESTART_TIME
		G.toast.emit("%s  Back to the checkpoint" % reason, "bad")
	else:
		_fails = 0
		if _slammed and G.hp <= 0.0: # there is no SLAMMED page in front of this one, so the bill is on it
			var bill := int(G.money * HOSPITAL)
			if bill > 0:
				G.add_money(-bill)
				fail_reason += "  Hospital bill -$%s." % commas(bill)
		G.toast.emit(reason, "bad")
		G.mission_finished.emit(id, title, false, 0)
	mission_failed.emit(id, title)

## Whatever is being said or waits to be said was about a go that is over: words off the screen, voice faded out.
func _drop_lines() -> void:
	_queued.assign(_queued.filter(func(id: String) -> bool: return id.begins_with("voss_")))
	_advice = ""
	_voice_until = _clock
	G.subtitle.emit("", "", 0.0)
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx and sfx.has_method("cut_lines"):
		sfx.call("cut_lines")
	elif sfx and sfx.get("_lines_waiting") != null: # the mixer has no call for this yet
		(sfx.get("_lines_waiting") as Array).clear()
		if float(sfx.get("_cut_left")) < 0.0:
			sfx.set("_cut_left", 0.12)

# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	_tick_side_markers()
	# a slow machine drops physics steps; the clock must not run ahead of the skater
	tick(minf(delta, Engine.max_physics_steps_per_frame * Engine.time_scale / Engine.physics_ticks_per_second))

## The quiet markers belong to free play: gone on every page, in every cutscene and while Voss is there. The token
## goes when he comes close, or it stands in his chest. The words show while he only rolls (Hud.calm), and never over people.
func _tick_side_markers() -> void:
	var on := G.state == "play" and ending == null and _intro_left <= 0.0 and not pieces.filming() and not boss_here()
	var here := G.player.position if G.player else Vector3.INF
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := cam.global_position if cam else here
	var free := on and active == "" and score_district == "" and here.is_finite() # in a mission the rings stay, the words do not
	var hud := get_parent().get_node_or_null(^"Hud") if get_parent() else null
	var calm: float = hud.get("calm") if hud and hud.get("calm") != null else 1.0
	free = free and calm > 0.0
	var dt := get_process_delta_time()
	var taken: Array[Rect2] = []
	if free and cam and hud and hud.has_method("people_in_view"):
		taken = hud.call("people_in_view")
	var sides: Array = legends.get_children()
	for key: String in _rings:
		if key.begins_with("sa:"):
			(_rings[key] as Node3D).visible = on
			sides.append(_rings[key])
	for n: Node in sides:
		if not n is Node3D or not n.has_node(^"logo"):
			continue
		var plate := n.get_node(^"logo") as Node3D
		Markers.turn_sign(n, eye, here)
		if plate.has_node(^"word"):
			var a := calm if free and plate.visible and legends.active < 0 else 0.0
			if a > 0.0 and cam:
				a *= Markers.room_for(cam, plate.global_position, Markers.SIGN_REACH, taken)
			Markers.fade_sign(plate, a, dt)
		elif not free or legends.active >= 0:
			plate.visible = false
	for phone in phones:
		var word := phone.get_node(^"word") as Label3D
		var a := calm if free and not near(here, phone.position, 2.0) and eye.distance_to(word.global_position) < 34.0 else 0.0
		if a > 0.0 and cam:
			a *= Markers.room_for(cam, word.global_position, Markers.WORD_REACH, taken)
		Markers.fade_sign(word, a, dt)
		(phone.get_node(^"post") as Node3D).visible = eye.distance_to(phone.global_position + Vector3.UP * 1.4) > 1.7 # never a green slab across the lens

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
	_tick_voice()
	pieces.tick_pops(delta)
	if ending != null:
		_prev_pos = pos
		_prev_state = state
		return
	if not _arrivals.is_empty():
		var next: Array = _arrivals.pop_front()
		_spawn(next[0], next[1], {"tag": "mission"})
	if state == GRIND:
		dailies.add("grind", moved)
	elif state == MANUAL:
		dailies.add("manual", delta)
	turf.tick(delta, active == "" and score_district == "")
	if active == "" and score_district == "" and not boss_here():
		legends.tick(pos, state, speed, moved, delta, not hunted())
	else:
		legends.stop("")
	_tick_gaps(pos, state)
	_tick_tags(p, pos, delta)
	_tick_pass(pos)
	_tick_wall_coins(pos)
	_tick_quiet(p, pos, state, speed, delta)
	_tick_drain(pos, delta)
	_tick_logos(pos, delta)
	_tick_secrets(pos, state, delta)
	_tick_ambient(pos, speed, delta)
	if pieces.roll_in(p, delta):
		pass
	elif _intro_left > 0.0:
		_tick_flyover(p, delta)
	elif _restart_in >= 0.0:
		_restart_in -= delta
		if _restart_in < 0.0:
			_restart_in = 0.0 # still an automatic one
			retry()
	elif active != "":
		_tick_mission(p, pos, state, speed, delta)
	elif score_district != "":
		_tick_score(delta)
	else:
		_tick_free(p, pos, speed, delta)
	_prev_pos = pos
	_prev_state = state

## Voss is in the arena, whoever put him there.
func boss_here() -> bool:
	var c := find_crowd()
	if c == null:
		return false
	for a: Variant in c.get("actors"):
		if alive(a) and (a as Node).get("kind") == "boss":
			return true
	return false

## Nova is on him: no side business until they are gone.
func hunted() -> bool:
	return G.heat >= 1.0

func _tick_voice() -> void:
	if _clock < _voice_until:
		return
	if not _queued.is_empty():
		say(_queued.pop_front())
	elif _step_line != "":
		var line := _step_line
		_step_line = ""
		say(line)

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
	_step_age += delta
	_run_t += delta
	if _line_up and state == GROUND and (_step_age > 2.5 or not _combo_alive()): # what he has running is banked first
		_line_up = false
		_face_rail()
		return
	if _def.get("safe", false):
		_watch_skills(p, state, speed, moved, delta)
		_tick_steer(p, state, speed, delta)
	pieces.tick_step(pos, delta)
	_tick_advice(delta)
	if active == "":
		return
	_tick_hint(delta)
	_tick_again(p, state, delta)
	for g in _goals:
		if g["done"]:
			continue
		match String(g["type"]):
			"crew":
				_tick_crew(g, pos, delta)
			"push":
				if state == GROUND and speed >= 4.0:
					advance(g, 1.0)
			"flip":
				if state == AIR and _clock - _popped_at < 2.5 and String(_pget(p, &"flip_kind", "")) != "":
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
				if not g.has("at") or near_flat(pos, goal_pos(g), g["radius"]):
					advance(g, delta)
			"escape":
				if G.heat < 1.0:
					advance(g, 1.0)
			"goto":
				if near(pos, goal_pos(g), g["radius"]) and state != BAIL:
					advance(g, 1.0)
			"leave":
				if not near_flat(pos, goal_pos(g), _way_out(g)):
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
				elif pieces.passed_by(gate, pos): # nobody turns round towards the water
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
			"destroy":
				if speed >= CRATE_SPEED:
					for n: Node3D in g["nodes"]:
						if is_instance_valid(n) and n.visible and n.position.distance_to(pos) < 1.7:
							trick("Crate Crusher", 300)
							n.call("take_hit", 10.0, Vector3.ZERO, "ride")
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
	if not _goals.is_empty() and (_step_age >= LESSON_TIME or not _def.get("safe", false)):
		_complete_step()

## Lessons he gives himself before they are asked for: half a second of manual, a few metres of rail, any flip.
func _watch_skills(p: Node3D, state: int, speed: float, moved: float, delta: float) -> void:
	_manual_run = _manual_run + delta if state == MANUAL else 0.0
	_grind_run = _grind_run + moved if state == GRIND else 0.0
	if state == GROUND and speed >= 4.0:
		_shown["push"] = true
	if state == AIR and _clock - _popped_at < 2.5 and String(_pget(p, &"flip_kind", "")) != "":
		_shown["flip"] = true
	if _manual_run >= 0.5:
		_shown["manual"] = true
	if _grind_run >= 8.0:
		_shown["grind"] = true

## Nothing else says how to steer: once, when he has rolled for a while and never has.
func _tick_steer(p: Node3D, state: int, speed: float, delta: float) -> void:
	if _shown.has("steer") or state != GROUND or speed < 3.0:
		return
	var held: Dictionary = _pget(p, &"_now", {})
	if float(held.get("left", 0.0)) + float(held.get("right", 0.0)) > 0.3:
		_shown["steer"] = true
		return
	_straight_t += delta
	if _straight_t > 3.0 and _clock >= _voice_until:
		_shown["steer"] = true
		tip("Steer: [A]  /  (Left Stick) left, [D]  /  (Left Stick) right.")

func advance(g: Dictionary, amount: float) -> void:
	if g["done"]:
		return
	g["have"] = minf(float(g["need"]), float(g["have"]) + amount)
	g["done"] = float(g["have"]) >= float(g["need"]) - 0.001

static func commas(n: int) -> String:
	var s := str(n)
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ",")
		i -= 3
	return s

## Somebody who makes no headway for a while gets told what to press.
func _tick_hint(delta: float) -> void:
	var total := 0.0
	var open := ""
	for g in _goals:
		total += float(g["have"])
		if not g["done"] and (open == "" or g["type"] == "crew"):
			open = g["type"]
	if total > _stuck_at + 0.01:
		_stuck_at = total
		_stuck_t = 0.0
	if open == "hop" and pieces.riding(): # he is doing what the hint would tell him to
		_stuck_t = 0.0
	_stuck_t += delta
	if open == "takedown" and not _near_target(HIT_NEAR): # "hit him fast" is for somebody who can see him
		_stuck_t = minf(_stuck_t, HINT_AFTER * 0.5)
	if _stuck_t >= HINT_AFTER and MissionData.HINTS.has(open) and _clock >= _voice_until:
		_stuck_t = -HINT_AFTER
		var text: String = MissionData.HINTS[open]
		var told: Array = _told.get(text, [0, 0.0])
		if _clock >= float(told[1]):
			told[0] = int(told[0]) + 1
			if int(told[0]) >= HINT_TIMES: # twice is help, three times is nagging
				told = [0, _clock + HINT_REST]
			_told[text] = told
			tip(text)

func _near_target(radius: float) -> bool:
	if G.player == null:
		return false
	return Array(targets()).any(func(at: Vector3) -> bool: return G.player.position.distance_to(at) < radius)

## Text only: there is no recording of these.
func tip(text: String) -> void:
	_voice_until = _clock + 5.0
	G.subtitle.emit("DELLA", text, 5.0)

func _emit_hud(pos: Vector3) -> void:
	var parts := PackedStringArray()
	var total := 0.0
	for g in _goals:
		var need: float = g["need"]
		# "text 3/5": the HUD turns a trailing count into a row with a tick
		var row: String = g["text"]
		if need > 1.0 and g["type"] != "manual" and g["type"] != "bank":
			row += " %d/%d" % [int(g["have"]), int(need)]
		parts.append(row)
		total += float(g["have"]) / need
	var obj := "\n".join(parts)
	var progress := total / maxf(1.0, _goals.size())
	var key := "%s|%.2f" % [obj, progress]
	if key != _last_obj:
		_last_obj = key
		G.mission_objective.emit(obj, progress)
	if time_left >= 0.0:
		G.mission_timer.emit(time_left)
	combo_goal = 0
	for i in _goals.size():
		if _goals[i]["type"] == "bank" and not _goals[i]["done"]:
			combo_goal = int(_goals[i]["score"])
			combo_row = i
	var best := Vector3.INF
	waypoint_label = _goal_label()
	var left := _find_foe(pos)
	if waypoint_foe:
		waypoint_label = "%d LEFT" % left
		# the HUD keeps to him by itself: news only when he is somewhere else
		best = waypoint_foe.position if _waypoint == Vector3.INF or waypoint_foe.position.distance_to(_waypoint) > 3.0 else _waypoint
	else:
		for t in targets():
			if best == Vector3.INF or pos.distance_squared_to(t) < pos.distance_squared_to(best):
				best = t
	_set_waypoint(best)
	_beam.visible = best != Vector3.INF and waypoint_foe == null

## The men a goal is about: how many are left, and the nearest of them for the HUD.
func _find_foe(pos: Vector3) -> int:
	waypoint_foe = null
	var men: Array = []
	var count := 0
	for g in _goals:
		if g["done"]:
			continue
		match String(g["type"]):
			"crew", "takedown":
				men = (g["actors"] as Array).filter(alive)
				count = men.size()
			"defeat":
				var c := find_crowd()
				if c and _goals.all(func(o: Dictionary) -> bool: return o["done"] or o["type"] == "defeat"): # crates first
					men = (c.get("actors") as Array).filter(func(a: Variant) -> bool: return alive(a) and (a as Node).get("tag") == "mission")
					count = int(g["need"]) - int(g["have"])
	for a: Node3D in men:
		if waypoint_foe == null or a.position.distance_squared_to(pos) < waypoint_foe.position.distance_squared_to(pos):
			waypoint_foe = a
	return count

## The first men he ever fights: two of them, slow, and the walls can wait until they are down.
func _call_crew(at: Vector3) -> void:
	var men := spawn_group("thug", at, 2, "mission", {"rookie": true})
	_goals.append({"type": "crew", "text": "Razorbacks: swing your board [E]  /  (B)", "need": float(men.size()), "have": 0.0, "done": false, "actors": men, "far": 0.0})
	_stuck_t = 0.0
	say("m2_fight")

func _tick_crew(g: Dictionary, pos: Vector3, delta: float) -> void:
	var up: Array = (g["actors"] as Array).filter(alive)
	g["have"] = float(g["need"]) - up.size()
	# he may also ride away from them: they do not follow him round the block
	g["far"] = float(g["far"]) + delta if not up.is_empty() and up.all(func(a: Node3D) -> bool: return a.position.distance_to(pos) > 45.0 or pos.y < -2.0 and a.position.y > -1.0) else 0.0 # or down into The Cut: they stay on the rim
	g["age"] = float(g.get("age", 0.0)) + delta
	# nor does he have to fight: with every wall painted behind their backs they have lost anyway
	var painted: bool = _goals.all(func(o: Dictionary) -> bool: return o["done"] or o["type"] == "crew")
	if g["far"] > 3.0 or painted and g["age"] > 12.0:
		find_crowd().call("clear", "mission")
	elif not up.is_empty():
		return
	g["have"] = g["need"]
	g["done"] = true
	_crew_won = true
	play_sfx("sting_ko")
	if _goals.any(func(o: Dictionary) -> bool: return not o["done"]):
		_queued.push_front("m2_clear")

## A combo that was not enough. Della names a chain at once, and every try brings the goal a step down to him.
func _fell_short(g: Dictionary, total: int) -> void:
	# a flip on the way to the rail is no try, unless that is all there is for a while (see _tick_again)
	_small = maxi(_small, total)
	if total < 600 and _step_age - _try_at < TRY_TIME:
		return
	_try_at = _step_age
	_tries.append(_small)
	_small = 0
	_again_t = 9.0 if g.get("rail", false) else 0.0
	_again_hold = 0.0
	if _tries.size() == 1:
		queue_line("m2_chain")
	var share: float = GOAL_STEPS[mini(_tries.size(), GOAL_STEPS.size()) - 1]
	var goal := roundi(int(_step["goals"][0].get("score", 2500)) * share * 0.01) * 100
	if goal >= int(g["score"]):
		return
	if goal <= int(_tries.max()) and int(g["score"]) > int(_tries.max()): # what he has done once is enough from here on
		queue_line("m2_near")
	g["score"] = goal
	g["need"] = float(goal)
	_lowered = goal
	G.toast.emit("%s will do" % commas(goal), "good")

## "Again": one button puts him back in front of the long rail, rolling.
func _tick_again(p: Node3D, state: int, delta: float) -> void:
	if _combo_peak < 300 and _step_age - _try_at >= TRY_TIME and not _def.has("job"): # he cannot get one going: that counts
		for g in _goals:
			if g["type"] == "bank" and not g["done"]:
				_fell_short(g, 0)
	if _again_t <= 0.0:
		return
	_again_t -= delta
	if _again_t <= 0.0 or _combo_peak > 300: # he is at it already
		_again_t = 0.0
		_show_prompt("")
		return
	_show_prompt("Again, from the long rail")
	_again_hold = _again_hold + delta if _held(p) and state in [GROUND, MANUAL] else 0.0
	if _again_hold >= 0.35:
		_again_t = 0.0
		_show_prompt("")
		_face_rail()

func _tick_boss(delta: float) -> void:
	_taunt_t -= delta
	if _taunt_t <= 0.0:
		# only when it will be heard: a dropped line would leave a subtitle nobody says
		var ids: Array[String] = ["taunt_%d" % (1 + _taunt_i % 4)]
		var said := bark(ids, "voss", 0.0)
		_taunt_t = 11.0 if said else 1.0
		_taunt_i += 1 if said else 0

## The curtain call. The results page pauses the game, so this comes right after it is closed.
func _begin_ending() -> void:
	ending_due = false
	if not flyovers or _rig() == null:
		return
	ending = Ending.new()
	ending.begin(self)
	add_child(ending)
	_show_prompt("")
	if G.player.has_method("set_input_enabled"):
		G.player.call("set_input_enabled", false)
	var hud := get_parent().get_node_or_null(^"Hud")
	if hud:
		hud.set("visible", false)
	ending.closed.connect(_end_ending)

func _end_ending(at: Vector3) -> void:
	var what: String = ending.picked if ending else ""
	ending = null
	var hud := get_parent().get_node_or_null(^"Hud")
	if hud:
		hud.set("visible", G.state != "title")
	if _rig():
		_rig().call("chase")
	if G.player and G.player.has_method("set_input_enabled"):
		G.player.call("set_input_enabled", true)
	if at.is_finite():
		G.waypoint_changed.emit(true, at)
		if what != "": # the Plaza is also where a mission starts, and that is not what he picked
			_pin_label = what
			waypoint_label = what

func _tick_free(p: Node3D, pos: Vector3, speed: float, delta: float) -> void:
	if ending_due:
		_ending_wait -= delta
		_ending_age += delta # whatever is still being said goes on over the flight
		if _ending_wait <= 0.0 and (_ending_age >= 4.0 or _clock >= _voice_until and _queued.is_empty()):
			_begin_ending()
			return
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
	var open := true
	for d in _defs: # as list() has it, without building rows sixty times a second
		var id: String = d["id"]
		var done: bool = G.missions_done.has(id)
		if _rings.has(id):
			(_rings[id] as Node3D).visible = done or open
			if next == "" and open and not done:
				next = id
		open = done
	if _pin != Vector3.INF:
		_pin_touched = _pin_touched or near(pos, _pin, 2.0)
		# it stays while he looks round for the phone or the ring
		if _pin_touched and not near(pos, _pin, 15.0):
			_pin = Vector3.INF
	var goal: Vector3 = (_rings[next] as Node3D).position if next != "" else Vector3.INF
	waypoint_label = _title(next)
	var shop_first := wants_shop()
	if shop_first:
		goal = mark("shop")
		waypoint_label = "Shop"
	if _pin != Vector3.INF:
		waypoint_label = _pin_label
	if legends.active >= 0:
		# a running line owns the marker
		_pin = Vector3.INF
		goal = legends.next_point()
		waypoint_label = "Next point"
	_set_waypoint(_pin if _pin != Vector3.INF else goal)
	_tick_trail(next if not shop_first else "shop", pos, delta)
	_tick_guide(next, delta)
	var inside := ""
	var offer := ""
	for key: String in _rings:
		var ring: Node3D = _rings[key]
		(ring.get_node(^"dash") as Node3D).rotate_y(delta * 0.6)
		if not key.begins_with("sa:"): # those have a sign: see _tick_side_markers()
			(ring.get_node(^"logo") as Node3D).rotate_y(delta * 1.5)
			# never a floating logo on top of the hero
			(ring.get_node(^"logo") as Node3D).visible = not near(pos, ring.position, 4.0)
		if key == next and shop_first:
			continue # first things first: [C] belongs to the shop until he has bought something
		if ring.visible and _failed_id == "":
			if key == next and near(pos, ring.position, PROMPT_FROM):
				offer = "Start: " + _title(key)
			elif key.begins_with("sa:") and offer == "" and near(pos, ring.position, 3.5):
				offer = "Score Attack: two minutes, bronze at %s" % commas(medals_in(key.substr(3))[0])
			elif offer == "" and near(pos, ring.position, 3.0):
				offer = "Replay: " + _title(key)
		if ring.visible and near(pos, ring.position, (PROMPT_FROM if _held(p) else TOUCH) if key == next else 2.5):
			# several missions can share a mark: the next story mission wins
			if inside == "" or key == next:
				inside = key
	_tick_phones(p, pos, delta)
	if active != "":
		return # a phone has just started a job
	if offer == "" and _phone_near >= 0:
		offer = "Street job: %s  $%s" % [StreetJobs.TITLES[StreetJobs.TYPES[_phone_near]], commas(StreetJobs.offer(StreetJobs.TYPES[_phone_near]))]
	_show_prompt(offer)
	if _ring_from.is_finite():
		_ring_rest -= delta
		if _ring_rest > 0.0 or near_flat(pos, _ring_from, 8.0):
			return # the results page first, and he has to leave the spot he finished on
		_ring_from = Vector3.INF
	if inside == "":
		_ring_armed = true
		_ring_hold = 0.0
		return
	if not _ring_armed:
		return
	# only the next story mission starts on a touch; replays and score attacks ask for the button
	if _held(p) or inside == next:
		_ring_hold += delta
		if _ring_hold >= 0.4 or inside == next:
			_ring_hold = 0.0
			if inside.begins_with("sa:") and (hunted() or boss_here()):
				_ring_hold = -2.0
				G.toast.emit("Not while they are on you. Lose them first", "bad")
			elif inside.begins_with("sa:"):
				score_attack(inside.substr(3))
			else:
				start(inside)
	else:
		_ring_hold = 0.0

## Something to do on the long ride to a mission.
func _tick_trail(next: String, pos: Vector3, delta: float) -> void:
	if _trail and _trail.id != next:
		_drop_trail()
	if _trail == null and CoinTrail.ROUTES.has(next) and G.city:
		_trail = CoinTrail.new(self, next)
		add_child(_trail)
		if _trail.left() == _trail.coins.size():
			queue_line(next + "_way")
	if _trail:
		_trail.tick(pos, delta)

func _drop_trail() -> void:
	if _trail:
		_trail.queue_free()
	_trail = null

func _title(id: String) -> String:
	for d in _defs:
		if d["id"] == id:
			return d["title"]
	return ""

## A line at the foot of the screen with the button on it, while he is close to something he can start.
func _show_prompt(text: String) -> void:
	if text == _prompt:
		return
	_prompt = text
	var hud := get_parent().get_node_or_null(^"Hud") if get_parent() else null
	if hud and hud.has_method("set_prompt"):
		hud.call("set_prompt", "interact" if text != "" else "", text)

## The very first upgrade: money in hand, nothing bought yet.
func wants_shop() -> bool:
	return G.missions_done.has(_defs[1]["id"]) and _levels() == 0 and G.money >= _cheapest()["cost"]

static func _levels() -> int:
	var n := 0
	for id: String in G.upgrades:
		n += int(G.upgrades[id])
	return n

## {name, cost} of the cheapest thing still for sale.
static func _cheapest() -> Dictionary:
	if G.upgrades == _cheapest_for and not _cheapest_is.is_empty():
		return _cheapest_is
	var out := {"name": "", "cost": 1 << 30}
	for item in shop_items():
		var level := G.upgrade(item["id"])
		if level < int(item["max"]):
			var cost: int = (item["cost"] as Callable).call(level)
			if cost < int(out["cost"]):
				out = {"name": item["name"], "cost": cost}
	_cheapest_for = G.upgrades.duplicate()
	_cheapest_is = out
	return out

## One line that always answers "what now?" while no mission runs. It steps back once he knows the city.
func _tick_guide(next: String, delta: float) -> void:
	if legends.active >= 0 or _failed_id != "":
		_guide = ""
		return
	var text := ""
	if _pin != Vector3.INF:
		text = "Waypoint: %s" % (_pin_label if _pin_label != "" else "on your map")
	elif wants_shop():
		text = "Spend it: first upgrade at the Shoe HQ shop, hold [C] / (L3)"
	elif next != "":
		text = "Next: %s. Ride through the marker" % _title(next)
	if G.missions_done.size() >= 4 and text == _guide_seen:
		return
	if text != _guide:
		_guide = text
		_guide_t = 0.0
		G.mission_objective.emit(text, -1.0)
	var before := _guide_t
	_guide_t += delta
	if G.missions_done.size() >= 4 and before < 9.0 and _guide_t >= 9.0:
		_guide_seen = text
		G.mission_objective.emit("", -1.0)
	if _guide_t < 4.0 or G.missions_done.is_empty():
		return
	var best := _cheapest()
	if _levels() > 0 and _nudged != _levels() and G.money >= int(best["cost"]):
		_nudged = _levels()
		G.toast.emit("You can afford the %s: $%s" % [best["name"], commas(best["cost"])], "money")
	elif _levels() > 0 and _today_told != dailies.today():
		_today_told = dailies.today()
		var open := PackedStringArray()
		for row in dailies.rows():
			if not row["done"]:
				open.append(str(row["title"]).trim_prefix("Today: "))
		if not open.is_empty():
			G.toast.emit("Today: " + ".  ".join(open), "info")

func _tick_score(delta: float) -> void:
	time_left -= delta
	_hud_t -= delta
	if _hud_t <= 0.0:
		_hud_t = 0.1
		G.mission_timer.emit(maxf(0.0, time_left))
		var steps := medals_in(score_district)
		var goal: int = steps[mini(medal_for(score, score_district), 2)]
		var name_ := MEDAL_NAMES[mini(medal_for(score, score_district) + 1, 3)]
		G.mission_objective.emit("%s points\n%s" % [commas(score), "Gold is yours. Keep going" if score >= int(steps[2]) else "%s at %s" % [name_.capitalize(), commas(goal)]], clampf(float(score) / goal, 0.0, 1.0))
	if time_left > 0.0:
		return
	var district := score_district
	var tricks: Variant = G.player.get("tricks") if G.player else null
	if tricks != null and _district() == district:
		score += int(tricks.call("total")) # the line he is on when the clock runs out still counts
	var medal := medal_for(score, district)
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
		dailies.add("medal", 1.0)
		if medal > int(old["medal"]):
			turf.add(district, 0.125 * medal)
		play_sfx("mission_win")
		bark(["medal", "medal_2"], "medal", 5.0)
		G.toast.emit("%s medal: %d%s" % [MEDAL_NAMES[medal].capitalize(), score, "  +$%d" % cash if cash > 0 else ""], "good") # one he has already pays nothing
	else:
		play_sfx("mission_fail")
		bark(["fail", "fail_2"], "fail", 5.0)
		G.toast.emit("No medal: %d of %d" % [score, medals_in(district)[0]], "bad")
	G.mission_finished.emit("score:" + district, "Score Attack: " + district, medal > 0, cash)
	G.save_game()

static func medals_in(district: String) -> Array:
	return DISTRICT_MEDALS.get(district, MEDALS)

static func medal_for(points: int, district := "") -> int:
	var m := 0
	for need: int in medals_in(district):
		if points >= need:
			m += 1
	return m

func _tick_tags(p: Node3D, pos: Vector3, delta: float) -> void:
	var near := -1
	if _held(p):
		for i in _tags.size():
			var t := _tags[i]
			if not t["done"] and near(pos, _tag_front(t), TAG_REACH):
				near = i
				break
	if near < 0:
		_tag_hold = 0.0
		_loop("spray_loop", 0.0)
		return
	# speed fills the can faster, and a wallride does it in one swipe: no need to stop for it
	var pace: float = _pget(p, &"speed", 0.0)
	_tag_hold += delta * (1.0 + pace * 0.35)
	if int(_pget(p, &"state", GROUND)) == WALLRIDE:
		_tag_hold = TAG_HOLD
	_loop("spray_loop", 0.8)
	if _tag_hold < TAG_HOLD:
		return
	_tag_hold = 0.0
	_loop("spray_loop", 0.0)
	if pace > 5.0:
		trick("Wall Swipe" if int(_pget(p, &"state", GROUND)) == WALLRIDE else "Drive-by Tag", 400)
	_paint(near)

## Coins in the lane that is close enough to paint from, so the way past a pink wall shows itself.
func _coins_along(t: Dictionary) -> void:
	var out: Vector3 = t["normal"]
	if absf(out.y) > 0.5 or G.city == null:
		return
	for i in 7:
		var at := _tag_front(t) + out * 0.8 + out.cross(Vector3.UP).normalized() * (i - 3) * 2.6
		at.y = floor_near(at)
		if absf(at.y - _tag_front(t).y) > 0.6 or not _room_at(at):
			continue
		var c := Markers.coin()
		c.position = at + Vector3.UP * 0.95
		c.scale = Vector3.ONE * 1.5
		c.set_meta("wall", t)
		Markers.edge(c)
		add_step_node(c)
		_wall_coins.append(c)

func _tick_wall_coins(pos: Vector3) -> void:
	for c in _wall_coins:
		if not c.visible:
			continue
		c.rotation.y = _clock * 3.0
		var t: Dictionary = c.get_meta("wall")
		if not t["mission"] and not t["done"]: # let off: nothing to do there any more
			c.visible = false
		elif c.position.distance_to(pos + Vector3.UP * 0.8) < 2.1:
			c.visible = false
			G.add_money(CoinTrail.COIN_CASH)
			VFX.burst(c.position, "coin")
			play_sfx("coin_hit")

## In the first three missions and on the rides between them something happens at least every ten seconds: when nothing
## has, coins spring up in his way, or somebody has a word.
func _tick_quiet(p: Node3D, pos: Vector3, state: int, speed: float, delta: float) -> void:
	for c: Node3D in _loose.duplicate():
		c.rotation.y = _clock * 3.0
		var chest := pos + Vector3.UP * 0.8
		if c.position.distance_to(chest) < PULL: # they came up for him: near enough is enough, they fly to him
			c.position = c.position.move_toward(chest, (speed + 9.0) * delta)
		var had := c.position.distance_to(chest) < 2.1
		if had:
			G.add_money(CoinTrail.COIN_CASH)
			VFX.burst(c.position, "coin")
			play_sfx("coin_hit")
			if _loose.size() == 1:
				G.add_money(CoinTrail.GROUP_CASH)
				trick("Coin Line", CoinTrail.GROUP_POINTS)
		var past := (c.position - pos).dot(_pget(p, &"heading", Vector3.FORWARD)) < -3.0
		# 2.5 s and he has none of them: something turned him away, and new ones come up where he is going now
		if had or past or _quiet > QUIET + 0.5 or c.position.distance_to(pos) > 45.0 or _clock > float(c.get_meta("until")):
			_loose.erase(c)
			c.queue_free()
	if G.missions_done.has(_defs[2]["id"]) or _def.has("job") and active != "" or score_district != "" or legends.active >= 0 or _intro_left > 0.0 or pieces.filming():
		_quiet = 0.0
		return
	_quiet += delta
	if _quiet < QUIET or not _loose.is_empty():
		return
	if speed < 1.0 and bark(["idle_1", "idle_2", "idle_3", "idle_4"], "quiet", 9.0):
		pass
	elif (state == GROUND or state == MANUAL) and _spring(p, pos, speed):
		_quiet = 3.0
	else:
		_quiet = QUIET - 0.3

## Four coins in his own lane, far enough ahead to see them come up.
func _spring(p: Node3D, pos: Vector3, speed: float) -> bool:
	var ahead := (_pget(p, &"heading", Vector3.FORWARD) as Vector3) * Vector3(1, 0, 1)
	if ahead.length() < 0.5 or G.city == null or not G.city.is_inside_tree():
		return false
	ahead = ahead.normalized()
	var spots: Array[Vector3] = []
	for yaw: float in [0.0, 0.2, -0.2, 0.45, -0.45, 0.8, -0.8, 1.2, -1.2, 1.5, -1.5]: # with his nose to a wall: beside him
		var lane := _lane(pos, ahead.rotated(Vector3.UP, yaw), maxf(9.0, speed * 1.2) if speed > 4.0 else 5.0)
		if lane.size() > spots.size():
			spots = lane
		if spots.size() >= 3 or yaw == 0.0 and spots.size() == 2: # straight ahead two are better than four at his side
			break
	if spots.size() < 2:
		return false
	for at in spots:
		var c := Markers.coin()
		c.position = at
		c.set_meta("until", _clock + 5.0)
		Markers.edge(c)
		add_child(c)
		c.scale = Vector3.ONE * 0.1
		create_tween().bind_node(c).tween_property(c, "scale", Vector3.ONE * 1.5, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		VFX.burst(at, "coin")
		_loose.append(c)
	_springs += 1
	play_sfx("combo_tick")
	return true

## Up to four places on open ground in that direction, 3 m apart.
func _lane(pos: Vector3, along: Vector3, from: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var space := G.city.get_world_3d().direct_space_state
	var was := pos + Vector3.UP * 0.9
	for i in 4:
		var at := pos + along * (from + i * 3.0)
		at.y = floor_near(at) + 0.95
		if absf(at.y - was.y) > 1.2 or not space.intersect_ray(PhysicsRayQueryParameters3D.create(was, at, 1)).is_empty() or not _room_at(at + Vector3.DOWN * 0.95):
			break
		out.append(at)
		was = at
	return out

## Once in "Paint the Town": Voss comes over the street to see who is spoiling his walls.
func _voss_over(p: Node3D, pos: Vector3) -> bool:
	if _flyby == null or p == null or active != "m2" or _shown.has("voss"):
		return false
	_shown["voss"] = true
	var ahead := (_pget(p, &"heading", Vector3.FORWARD) as Vector3) * Vector3(1, 0, 1)
	_flyby.call("fly", pos + ahead * 20.0 + Vector3.UP * 6.0, ahead.normalized() if ahead.length() > 0.5 else Vector3.FORWARD, false)
	say("taunt_3")
	return true

## Twice past a marked wall and nothing on it: she says what is missing while he is still around.
func _tick_pass(pos: Vector3) -> void:
	var gap := INF
	for t in _tags:
		if t["mission"] and not t["done"] and pos.distance_to(_tag_front(t)) < gap:
			_reach.position = _tag_front(t)
			gap = pos.distance_to(_reach.position)
	_reach.visible = gap < 45.0
	if gap == INF:
		_tag_by = false
	elif gap < 16.0:
		_tag_by = true
	elif gap > 22.0 and _tag_by:
		_tag_by = false
		_tag_missed += 1
		_tag_due = _clock + 4.0
	# as soon as nobody talks, but in a street full of shouting he is told all the same
	if _tag_missed >= 2 and gap < 45.0 and (_clock >= _voice_until or _clock >= _tag_due):
		_tag_missed = 0
		tip("Closer, hotshot. Ride right along the paint and hold [C]  /  (L3).")

## The walls of The Cut throw a beginner back in. After a while down there the marker shows the nearest ramp out.
func _tick_drain(pos: Vector3, delta: float) -> void:
	var down := pos.y < -1.5 and absf(pos.x - Cut.CX) < Cut.HX + Cut.R and absf(pos.z) < Cut.HZ + Cut.R
	if not down or _asked == Vector3.INF or _asked.y < -1.5:
		if _drain_t > 0.0 and (pos.y > -0.5 or _asked == Vector3.INF or _asked.y < -1.5):
			_drain_t = 0.0
			_set_waypoint(_asked)
		return
	var before := _drain_t
	_drain_t += delta
	if _drain_t < DRAIN_AFTER:
		return
	if before < DRAIN_AFTER and active != "":
		tip("Way out: the straight ramps with the rails, on the city side.")
	_set_waypoint(_asked)

## The marker may stand somewhere on the way to what was asked for.
func _by_way_of(at: Vector3) -> Vector3:
	if _drain_t < DRAIN_AFTER or at == Vector3.INF or G.player == null:
		return at
	var pos := G.player.position
	var z := INF
	for r: Array in Cut.ROLL_INS:
		var mid := (float(r[0]) + float(r[1])) * 0.5
		if absf(mid - pos.z) < absf(z - pos.z):
			z = mid
	# straight up the middle: first level with the foot, then the top
	if absf(z - pos.z) > 2.5 and pos.y < Cut.FLOOR + 1.0:
		return Vector3(Cut.CX + 1.0, Cut.FLOOR, z)
	return Vector3(Cut.CX + Cut.HX + Cut.R + 3.0, Cut.RIM, z)

func _paint(i: int) -> void:
	var t := _tags[i]
	_tag_missed = 0
	_tag_by = false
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
	dailies.add("tag", 1.0)
	var fight := false
	for g in _goals:
		if g["type"] == "tag" and not g["done"]:
			if not t["mission"]:
				_drop_far_mark(_tag_front(t))
			advance(g, 1.0)
			# the first wall brings them; after a knockout the next one does, until he has beaten them once
			fight = not _crew_won and not g["done"] and not _goals.any(func(o: Dictionary) -> bool: return o["type"] == "crew")
	var left := _tags.filter(func(x: Dictionary) -> bool: return x["mission"] and not x["done"]).size()
	if fight:
		_call_crew(_tag_front(t))
	elif left == 2 and not hunted() and _voss_over(G.player, G.player.position if G.player else Vector3.ZERO):
		pass
	else:
		bark(["tag_1", "tag_2"], "tag", 6.0)
	t["mission"] = false

## He painted a rival wall nobody had marked: it counts, and the farthest marked one is let off.
func _drop_far_mark(from: Vector3) -> void:
	var far := -1
	for i in _tags.size():
		if _tags[i]["mission"] and (far < 0 or (_tags[i]["pos"] as Vector3).distance_to(from) > (_tags[far]["pos"] as Vector3).distance_to(from)):
			far = i
	if far >= 0:
		_tags[far]["mission"] = false

## Every wall in the district is ours now, for good.
func paint_district(district: String) -> void:
	var done: Dictionary = G.collectibles.get("tags", {})
	for i in _tags.size():
		if _tags[i]["district"] == district and not _tags[i]["done"]:
			_tags[i]["done"] = true
			done[str(i)] = true
			_show_tag(i, true)
			VFX.burst(_tags[i]["pos"], "spray")
	G.collectibles["tags"] = done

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

## Hidden lines and perches with a brass star on them. Riding one pays once and puts it on the map.
static func secrets() -> Array[Dictionary]:
	return Secrets.LIST

func _tick_secrets(pos: Vector3, state: int, delta: float) -> void:
	_secret_t -= delta
	if _secret_t > 0.0 or state == BAIL:
		return
	_secret_t = 0.03
	var got: Dictionary = G.collectibles.get("secrets", {})
	for e in Secrets.LIST:
		if got.has(e["id"]) or pos.distance_squared_to(e["pos"]) > float(e["radius"]) * float(e["radius"]):
			continue
		# a line or a transfer is ridden, not visited
		if e["kind"] != "perch" and not _combo_alive():
			continue
		got[e["id"]] = true
		G.collectibles["secrets"] = got
		trick(e["name"], 1500)
		G.add_money(SECRET_CASH)
		VFX.burst(pos + Vector3.UP, "coin")
		play_sfx("pickup")
		G.toast.emit("Secret: %s  %d of %d  +$%d" % [e["name"], got.size(), Secrets.LIST.size(), SECRET_CASH], "good")
		if got.size() == Secrets.LIST.size():
			G.add_money(SECRET_BONUS)
			G.toast.emit("Every secret in the city  +$%s" % commas(SECRET_BONUS), "money")
			Looks.grant("secrets")
		G.save_game()

## What is found, by name and place, and one clue to the next.
func secret_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var got: Dictionary = G.collectibles.get("secrets", {})
	var clue: Dictionary = {}
	for e in Secrets.LIST:
		if got.has(e["id"]):
			out.append({"id": "secret_" + str(e["id"]), "title": "Secret: " + str(e["name"]), "name": e["name"], "blurb": e["how"], "reward": 0, "pos": e["pos"], "done": true, "unlocked": true, "active": false})
		elif clue.is_empty():
			clue = e
	if not clue.is_empty():
		out.push_front({"id": "secret_next", "title": "Secrets  %d of %d" % [got.size(), Secrets.LIST.size()], "name": "Secrets", "blurb": "Look for brass stars. One is somewhere in %s: start from %s." % [clue["district"], str(clue["from"]).left(1).to_lower() + str(clue["from"]).substr(1)],
			"reward": SECRET_CASH, "done": false, "unlocked": true, "active": false})
	return out

func _tick_gaps(pos: Vector3, state: int) -> void:
	if state == AIR:
		for gap in _gaps:
			if gap.has("hoop") and _threads(gap, _prev_pos, pos):
				_award_gap(gap)
	if state == AIR and _prev_state != AIR:
		_takeoff = _prev_pos
	elif _prev_state == AIR and state != AIR and state != BAIL:
		for gap in _gaps:
			if not gap.has("hoop") and _cleared(gap, _takeoff, pos):
				_award_gap(gap)

## Flown through the hoop (it stands across x) since the last frame.
func _threads(gap: Dictionary, from: Vector3, to: Vector3) -> bool:
	var c: Vector3 = gap["hoop"]
	if (from.x - c.x) * (to.x - c.x) > 0.0 or is_equal_approx(from.x, to.x) or from.distance_to(to) > 6.0:
		return false
	var at := from.lerp(to, (c.x - from.x) / (to.x - from.x)) + Vector3.UP
	return Vector2(at.y - c.y, at.z - c.z).length() < float(gap["radius"])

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
	trick(gap_name, reward)
	for g in _goals:
		if g["type"] == "flight" and g["gap"] == gap_name:
			advance(g, 1.0)
	if first:
		G.add_money(reward)
		G.collected.emit("gap", got.size(), _gaps.size())
	G.toast.emit("GAP: %s%s" % [gap_name, "  +$%d" % reward if first else ""], "good")
	bark(["gap", "gap_2", "gap_3"], "gap", 40.0)

## Adds to the live combo.
func trick(trick_name: String, points: int) -> void:
	if G.player == null:
		return
	for c in G.player.get_children():
		if c.has_method("add") and c.has_method("bank"):
			c.call("add", trick_name, points)

func _tick_ambient(pos: Vector3, speed: float, delta: float) -> void:
	_idle_t = _idle_t + delta if speed < 0.5 and active == "" else 0.0
	if _idle_t > 30.0:
		_idle_t = 0.0
		bark(["idle_1", "idle_2", "idle_3", "idle_4"], "idle", 60.0)
	if speed > 7.0 and _clock >= float(_bark_ready.get("near", 0.0)):
		for v: Node3D in get_tree().get_nodes_in_group(&"vehicles"):
			var d := v.position.distance_squared_to(pos)
			if d > 6.0 and d < 12.0 and v != _limo:
				bark(["near_1", "near_2", "near_3", "near_4"], "near", 40.0)
				break

# ---------------------------------------------------------------- events

func _hook_player(p: Node3D) -> void:
	if p == _player_hooked:
		return
	_player_hooked = p
	_prev_pos = p.position
	# signals catch moments shorter than a frame
	if p.has_signal(&"ollied"):
		p.connect(&"ollied", func(_power: Variant = null) -> void:
			_popped_at = _clock
			_event_goal("ollie"))
	if p.has_signal(&"trick_started"):
		p.connect(&"trick_started", func(n: String) -> void:
			if n.to_lower().contains("flip") and _clock - _popped_at < 2.5:
				_event_goal("flip"))

func _event_goal(type: String) -> void:
	_shown[type] = true
	if type == "ollie" and _def.get("safe", false) and not G.collectibles.get("first_ollie", false):
		G.collectibles["first_ollie"] = true # once in a life: the first thing the game asks for gets an answer
		play_sfx("sting_bank")
		var hud := get_parent().get_node_or_null(^"Hud") if get_parent() else null
		if hud and hud.has_method("cheer"):
			hud.call("cheer", "OLLIE", "Back on the board")
	for g in _goals:
		if g["type"] == type:
			advance(g, 1.0)

func _on_trick(trick_name: String, _points: int) -> void:
	if trick_name.to_lower().contains("flip") and _clock - _popped_at < 2.5:
		_event_goal("flip")
	for g in _goals:
		if g["type"] == "bet" and G.player and near(G.player.position, g["pos"], g["radius"]) and Tricks.counts(trick_name, String(g["trick"])):
			advance(g, 1.0)
		if g["type"] == "tricks" and not g["done"]:
			var want: Array = g["list"]
			var have: Array = g.get("seen", [])
			for w: String in want:
				if not have.has(w) and Tricks.counts(trick_name, w):
					have.append(w)
			g["seen"] = have
			g["need"] = float(want.size())
			g["have"] = float(have.size())
			g["done"] = have.size() == want.size()

func _on_banked(total: int, _line: String) -> void:
	_best_combo = maxi(_best_combo, total)
	dailies.add("combo", total)
	if active != "" and _step.has("trick_time") and total >= 800 and time_left > 0.0:
		var was := time_left
		time_left = maxf(was, minf(float(_step["time"]), was + float(_step["trick_time"]))) # a retry may start above the full clock
		if time_left - was >= 1.0:
			G.toast.emit("Combo: +%d seconds" % roundi(time_left - was), "good")
	for g in _goals:
		pieces.on_banked(g, total)
		if g["type"] == "bank" and not g["done"]:
			if total >= int(g["score"]):
				advance(g, g["need"])
			elif total >= 300 and not _def.has("job"):
				_fell_short(g, total)
	_combo_peak = 0
	var district := _district()
	if score_district != "" and district == score_district:
		score += total
	if district != "":
		turf.add(district, minf(total / 100000.0, 0.2) * (1.0 + 0.25 * int(_pget(G.player, &"flow", 0)) if G.player else 1.0))
	if total >= 5000:
		bark(["combo_1", "combo_2", "combo_3", "combo_4", "combo_5", "combo_6", "combo_7", "combo_8", "combo_9"], "combo", 30.0)

func _on_combo_lost() -> void:
	if _combo_peak >= 800 and active != "" and not _def.has("job"): # falling off a good one is a try as well
		for g in _goals:
			if g["type"] == "bank" and not g["done"]:
				_fell_short(g, mini(_combo_peak, int(g["score"])))
	_combo_peak = 0
	if _step.get("combo_alive", false) and active != "":
		fail("Combo dropped.")

func _on_bailed() -> void:
	if active != "" and _step.get("no_bail", false):
		_def["fallen"] = int(_def.get("fallen", 0)) + 1
		var left: int = RUN_FALLS - int(_def["fallen"])
		if left <= 0:
			_bark_bail()
			fail("The package is in pieces.")
			return
		G.toast.emit("Package dented: a third of the pay gone. %d fall%s left" % [left - 1, "" if left == 2 else "s"] if left > 1 else "Package hanging by a thread. No more falls", "bad")
	if active != "" and _step.has("bail_penalty") and time_left > 0.0:
		var penalty: float = _step["bail_penalty"]
		if _step.has("least"): # one fall must not cost a whole short leg
			penalty = minf(penalty, _leg_time / 3.0)
		time_left = maxf(0.01, time_left - penalty)
		G.toast.emit("Bail! -%d seconds" % int(penalty), "bad")
	_bark_bail()

func _bark_bail() -> void:
	var ids: Array[String] = ["bail_1", "bail_2", "bail_4", "bail_5"]
	if _speaker_at("RAZORBACK") != Vector3.INF:
		ids.append_array(["bail_3", "bail_6"]) # somebody has to be there to jeer
	bark(ids, "bail", 25.0)

func _on_enemy_downed(kind: String, position_: Vector3) -> void:
	dailies.add("down", 1.0)
	if kind == "thug" or kind == "enforcer":
		_reinforce_t = 0.0
		for g in _goals:
			if g["type"] == "defeat":
				advance(g, 1.0)
		var district := _district(position_)
		if district != "":
			turf.add(district, 0.03)
	elif kind == "boss":
		_boss_fell()

## The fight is won here; the page that says so waits until his fall has been seen.
func _boss_fell() -> void:
	_beaten = true
	var go := _launches
	await get_tree().create_timer(BOSS_FALL, true, false, true).timeout
	if go == _launches and _beaten and active != "":
		_event_goal("boss")

func _on_player_down() -> void:
	_slammed = true
	_quiet = -4.0 # enough going on
	lost_down = false
	if active != "" and (_def.get("safe", false) or _beaten):
		G.heal(G.max_hp) # a last blast cannot take back a win
	elif active != "":
		fail("You got dropped.")
		lost_down = not restarting()
	elif score_district != "":
		time_left = 0.0 # what is banked so far counts

func _on_hp(hp: float, max_hp: float) -> void:
	if hp > 0.0 and hp < max_hp * 0.3:
		bark(["hp_low_1", "hp_low_2"], "hp", 20.0)

func _on_heat(level: int) -> void:
	if level > _last_heat:
		bark(["heat_%d" % clampi(level, 1, 3), "heat_%db" % clampi(level, 1, 3)], "heat", 8.0)
	elif level == 0 and _last_heat > 0:
		if G.hp > 0.0:
			dailies.add("escape", 1.0)
		bark(["heat_off", "heat_off_b"], "heat_off", 8.0)
	_last_heat = level

func _on_crate(crate: MissionTargets.Crate) -> void:
	for g in _goals:
		if g["type"] == "destroy":
			advance(g, 1.0)
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx and crate.is_inside_tree():
		sfx.call("play_at", "break_wood", crate.global_position)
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
	turf.build_beacons()
	for d in _defs:
		_add_ring(d["id"], mark(d["mark"]), false)
	for district: String in DISTRICT_MARKS:
		_add_ring("sa:" + district, mark(DISTRICT_MARKS[district]) + Vector3(7, 0, 0), true)
	for i in StreetJobs.PHONE_MARKS.size():
		var ph := Markers.phone()
		Weld.weld_children(ph.get_node(^"post")) # some forty keys and beads of cord: a handful of meshes
		ph.position = phone_pos(i)
		var to := mark(StreetJobs.PHONE_MARKS[i]) - ph.position
		ph.rotation.y = atan2(to.x, to.z) # faces the middle of the place
		add_child(ph)
		phones.append(ph)
	var rig: Node = G.camera.get_parent() if is_instance_valid(G.camera) else null
	if rig:
		rig.set("_props_city", null) # it gathered what to avoid before the phones stood there: look again
		rig.call("_find_props") # at once: with enemies about, a phone is folded into the ground a moment later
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

func logo_points() -> PackedVector3Array:
	return PackedVector3Array(MissionData.LOGOS)

func _add_ring(key: String, pos: Vector3, side: bool) -> void:
	var r := Markers.side_ring("score") if side else Markers.ring(BLUE)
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
func _pick_mission_tags(count: int, walls: Array = []) -> void:
	var picked := 0
	var rival := _tags.filter(func(x: Dictionary) -> bool: return not x["done"]).size()
	# the nearest first, so the first wall is just down the road
	var from := G.player.position if G.player else mark("hq")
	var order := _tags.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["done"] != b["done"]:
			return b["done"]
		return (a["pos"] as Vector3).distance_squared_to(from) < (b["pos"] as Vector3).distance_squared_to(from))
	if not walls.is_empty(): # these, close together and in plain sight; others only for one he has painted already
		var named := walls.filter(func(i: int) -> bool: return i < _tags.size()).map(func(i: int) -> Dictionary: return _tags[i])
		order = named + order.filter(func(t: Dictionary) -> bool: return not named.any(func(n: Dictionary) -> bool: return is_same(n, t)))
	for district: String in (["Diamond Plaza", "Neon Row", ""] if walls.is_empty() else [""]):
		var quota := count if district == "" else picked + ceili(count / 2.0)
		# rival walls first; ones already ours only when those run out
		for t in order:
			if picked >= mini(quota, count):
				break
			if t["mission"] or (district != "" and t["district"] != district):
				continue
			if t["done"] and rival >= count:
				continue
			if t["done"]:
				# replay: the Razorbacks painted over it
				t["done"] = false
				t["lent"] = true
				_show_tag(_tags.find(t), false)
			t["mission"] = true
			picked += 1
			_coins_along(t)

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

## "Grind the long rail" is no use with the rail behind him: a blink, and he rolls towards its near end. Of the long
## rails it takes the one that is the nearest rail in the picture as well, for whoever is told "the rail" takes that one.
func _face_rail() -> void:
	var p := G.player
	var rails := _long_rails()
	if rails.is_empty() or p == null or not p.has_method("teleport") or not is_inside_tree() or not G.city.is_inside_tree():
		return
	var best := INF
	var spot := Vector3.INF
	var dir := Vector3.ZERO
	for i in mini(6, rails.size()):
		var found := _rail_spot(rails[i], p.position)
		if float(found[0]) + i * 12.0 < best:
			best = float(found[0]) + i * 12.0
			spot = found[1]
			dir = found[2]
			_rail_pick = rails[i]
	_light_rail.call_deferred()
	if not spot.is_finite():
		_rail_pick = rails[0]
		spot = p.position
		dir = ((rails[0].sample(rails[0].length * 0.5) - spot) * Vector3(1, 0, 1)).normalized()
	p.call("teleport", spot, dir)
	p.set("velocity", dir * 2.5) # time to read the line and look
	p.set("speed", 2.5)
	_prev_pos = p.position
	if _rig() and _rig().has_method("snap"):
		_rig().call("snap")
	_blink()

## The rail that is meant glows gold from end to end for as long as the step runs: half the Plaza has lit edges.
func _light_rail() -> void:
	var r := _long_rail()
	if r == null or active == "":
		return
	for n: Variant in _step_nodes.duplicate():
		if is_instance_valid(n) and (n as Node).has_meta("lit_rail"):
			if (n as Node).get_meta("lit_rail") == r:
				return
			_step_nodes.erase(n) # he has been put in front of another one: the light goes with him
			(n as Node).queue_free()
	var glow := Markers.rail_light(r)
	glow.set_meta("lit_rail", r)
	add_step_node(glow)

## [cost, where to stand, which way]: level open ground before one of its ends, from where he sees it.
func _rail_spot(r: Rail, from: Vector3) -> Array:
	var space := G.city.get_world_3d().direct_space_state
	var out: Array = [INF, Vector3.INF, Vector3.ZERO]
	for far: bool in [false, true]:
		var end := r.sample(r.length if far else 0.0)
		var on := (r.sample(r.length - 2.0 if far else 2.0) - end) * Vector3(1, 0, 1)
		on = on.normalized()
		for back: float in [7.0, 6.0, 5.0]:
			for aside: float in [4.0, -4.0, 3.0, -3.0]: # at a slant: dead straight, his own back would hide it
				var at := end - on * back + on.cross(Vector3.UP) * aside
				var to_end := ((end + on * 1.5) - at) * Vector3(1, 0, 1)
				var clear := true
				var floor_y := INF
				for k in 6: # level ground all the way, and nothing standing on it
					var q := at + to_end * k / 6.5
					var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, end.y + 2.0, q.z), Vector3(q.x, end.y - 3.0, q.z), 1))
					if hit.is_empty() or (floor_y != INF and absf((hit.position as Vector3).y - floor_y) > 0.12):
						clear = false
						break
					floor_y = (hit.position as Vector3).y
				if not clear:
					continue
				at.y = floor_y + 0.1
				# what counts is that he sees it: from behind him, low, so that a ramp in between counts against the spot
				var eye := at - to_end.normalized() * 3.0 + Vector3.UP * 1.1
				var hidden := 0
				for k in 5: # and room on both sides of his way
					for wide: float in [-2.2, 2.2]:
						var q := at + to_end * k / 5.0 + to_end.normalized().cross(Vector3.UP) * wide
						var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, end.y + 2.0, q.z), Vector3(q.x, end.y - 3.0, q.z), 1))
						hidden += 0 if not hit.is_empty() and absf((hit.position as Vector3).y - floor_y) < 0.15 else 1
				for share: float in [0.03, 0.3, 0.6, 0.95]:
					var part := r.sample(r.length * share) + Vector3.UP * 0.12
					hidden += 0 if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, part, 1)).is_empty() else 1
				var cost := at.distance_to(from) + hidden * 100.0 + (70.0 if _nearer_rail(r, eye, to_end.normalized(), eye.distance_to(end)) else 0.0)
				if cost < float(out[0]):
					out = [cost, at, to_end.normalized()]
	return out

## Some other rail in the picture is closer to the lens than this one.
func _nearer_rail(r: Rail, eye: Vector3, ahead: Vector3, reach: float) -> bool:
	for o: Rail in G.city.get("rails"):
		if o == r or o.kind == "curb" or absf(o.points[0].x - eye.x) > 60.0 or absf(o.points[0].z - eye.z) > 60.0:
			continue
		var steps := maxi(2, ceili(o.length / 1.5))
		for k in steps + 1:
			var to := (o.sample(o.length * k / steps) - eye) * Vector3(1, 0, 1)
			if to.length() < reach and to.normalized().dot(ahead) > 0.8:
				return true
	return false

func _blink() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	add_child(layer)
	var fade := layer.create_tween()
	fade.tween_property(black, "modulate:a", 0.0, 0.45).set_delay(0.08)
	fade.tween_callback(layer.queue_free)

func _long_rail_point() -> Vector3:
	return _rail_end() if active == "m1" else mark("loop_a")

func _rail_end() -> Vector3:
	var r := _long_rail()
	if r == null:
		return mark("plaza")
	# the end he will come to, not the middle: that is where he has to press the button
	var near_ := r.sample(minf(1.5, r.length))
	var far := r.sample(maxf(0.0, r.length - 1.5))
	return near_ if G.player == null or near_.distance_to(G.player.position) <= far.distance_to(G.player.position) else far

func _long_rail() -> Rail:
	if _rail_pick != null and G.city and (G.city.get("rails") as Array).has(_rail_pick):
		return _rail_pick
	var all := _long_rails()
	return all[0] if not all.is_empty() else null

## The straight, level ones, closest to where he starts first. The curved ones are longer, but nobody can see where they begin.
func _long_rails() -> Array[Rail]:
	var out: Array[Rail] = []
	if G.city == null:
		return out
	var from := mark("spawn")
	for plain: bool in [true, false]: # any plaza rail will do in a city without such a one
		for r: Rail in G.city.get("rails"):
			var a := r.points[0]
			var b := r.sample(r.length)
			if r.kind != "rail" or r.closed or absf(a.x) > 48.0 or absf(a.z) > 48.0 or a.y > 4.0:
				continue
			if not plain or (r.length >= 10.0 and a.distance_to(b) >= r.length * 0.98 and maxf(a.y, b.y) <= 1.2):
				out.append(r)
		if not out.is_empty():
			if plain:
				out.sort_custom(func(x: Rail, y: Rail) -> bool:
					return minf(x.points[0].distance_to(from), x.sample(x.length).distance_to(from)) < minf(y.points[0].distance_to(from), y.sample(y.length).distance_to(from)))
			else:
				out.sort_custom(func(x: Rail, y: Rail) -> bool: return x.length > y.length)
			break
	return out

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

func _set_waypoint(goal: Vector3) -> void:
	_asked = goal
	var pos := _by_way_of(goal)
	if pos != goal:
		waypoint_label = LABELS["leave"]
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

func spawn_ring(centre: Vector3, count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in count:
		var a := TAU * i / count + 0.4
		var p := centre
		for k in 16: # not inside a wall, a stall or a parked car: he would be pushed out through the pavement
			var b: float = a + [0.0, 0.35, -0.35, 0.7][k % 4]
			p = centre + Vector3(cos(b), 0, sin(b)) * (8.0 - 2.0 * (k / 4))
			p.y = floor_near(p)
			if _room_at(p):
				break
			p = centre
		out.append(p)
	return out

## Can a grown man stand here?
func _room_at(p: Vector3) -> bool:
	if G.city == null or not G.city.is_inside_tree():
		return true
	var cap := CapsuleShape3D.new()
	cap.radius = 0.5
	cap.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.transform.origin = p + Vector3.UP * 1.1
	q.collision_mask = 1
	return G.city.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func spawn_group(kind: String, centre: Vector3, count: int, tag: String, opts: Dictionary = {}) -> Array:
	var out: Array = []
	for p in spawn_ring(centre, count):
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

## The floor on this storey, not the roof above it.
func floor_near(p: Vector3) -> float:
	if G.city and G.city.is_inside_tree() and G.city.has_method("ground_height"):
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.5, p + Vector3.DOWN * 6.0, 1)
		var hit := G.city.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			return (hit.position as Vector3).y
	return ground_at(p)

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

func near_flat(a: Vector3, b: Vector3, radius: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length_squared() < radius * radius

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
	var tricks: Variant = G.player.get("tricks") if G.player else null
	return tricks != null and tricks.call("active")

func play_sfx(id: String) -> void:
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx and sfx.has_method("play"):
		sfx.call("play", id)

func react(kind: String, at: Vector3) -> void:
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx and sfx.has_method("react"):
		sfx.call("react", kind, at)

## Behind the loading screen: puts every marker in the world and shows each mission prop once, so nothing
## is built or compiled while the player is moving. Free the returned node a few frames later.
func warm_up(at: Vector3) -> Node3D:
	_place_world()
	var n := Node3D.new()
	add_child(n)
	n.position = at
	for prop: Node3D in [Markers.bag(), Markers.coin(), Markers.arch(BLUE), Markers.arch(MAGENTA), Markers.beam(Color("#FFB020")), Markers.reach(MAGENTA, TAG_REACH), pieces.warm_drone(), pieces.warm_door(), pieces.warm_dark()]:
		n.add_child(prop)
	var crate := MissionTargets.Crate.new()
	crate.collision_layer = 0
	n.add_child(crate)
	var water := Flood.new()
	n.add_child(water)
	water.position = Vector3(0, -3.0, -4.0)
	if _flyby == null:
		_flyby = Flyby.ready_made(self)
		if _flyby:
			add_child(_flyby)
			_flyby.position = at + Vector3(3, 1, -4) # drawn once with the rest, then asleep
			_flyby.visible = true
			n.tree_exited.connect(_flyby.rest)
	return n

func _loop(id: String, volume: float) -> void:
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx and sfx.has_method("set_loop"):
		sfx.call("set_loop", id, volume, 1.0)
