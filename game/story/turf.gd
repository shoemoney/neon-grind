class_name TurfWar
extends Node
## District control. Gains are applied in quarter steps (so the HUD only speaks at 25/50/75/100).
## Owned districts show our tags, thin out thugs, fill the till at Shoe HQ and get raided now and then.
## Also home to the nodes behind the shop goods: what he wears (Wear) and what HQ looks like (HqStage).

const STEP := 0.25
const Run := preload("res://story/hustle_run.gd")
const Raids := preload("res://story/hustle_raids.gd")
const Wear := preload("res://story/hustle_wear.gd")
const HqStage := preload("res://story/hustle_hq.gd")
const TILL_FULL := 200 ## dollars per district; standing still never makes more than one till
const TILL_TIME := 480.0 ## seconds to fill it
const TILL_REACH := 6.0
const RAID_PAY := 300 ## per district held
const RAID_GAP := Vector2(480.0, 720.0)

var missions: Missions
var raid: String = "" ## district under counter-attack
var raid_wait := 300.0
var raids := Raids.new()
var hq := HqStage.new()
var _last_kind := ""
var _card_t := 0.0
var _pin := Vector3.INF ## the raid's own marker on his map
var _till_told := false
var _job := "" ## the street job that is running
var _party_t := 0.0
var _party_at := Vector3.ZERO
var _burst_t := 0.0
var _beacons: Dictionary = {} ## district -> material

func _ready() -> void:
	G.turf_changed.connect(_on_turf)
	G.mission_finished.connect(_on_finished)
	G.player_down.connect(func() -> void:
		if missions.active == "" or missions.active == _job:
			Run.broken())
	missions.legends.ridden.connect(func(index: int) -> void: Run.done("line_%d" % index, StreetJobs.TYPES))
	raids.m = missions
	hq.turf = self
	for n: Node in [raids, hq, Wear.new()]:
		add_child(n)

## Jobs and score attacks count towards the run.
func _on_finished(id: String, _title: String, success: bool, _reward: int) -> void:
	if id.begins_with("job_"):
		_job = ""
		if success:
			Run.done(id, StreetJobs.TYPES)
		else:
			Run.broken()
	elif id.begins_with("score:") and success:
		if _reward == 0: # its medal is in already: the run is still worth something
			var purse := StreetJobs.round_pay(150.0 * Missions.medal_for(missions.score, id.trim_prefix("score:")) * Run.rate(id) * Run.bonus())
			G.add_money(purse)
			G.toast.emit("Score attack purse  +$%d" % purse, "money")
		Run.done(id, StreetJobs.TYPES)

func add(district: String, amount: float) -> void:
	if not G.turf.has(district) or district == raid:
		return
	var pending: Dictionary = G.collectibles.get("turf_pending", {})
	var control: float = G.turf[district]
	var sum := float(pending.get(district, 0.0)) + amount
	var target := floorf((control + sum) / STEP + 0.001) * STEP
	if target > control:
		sum = maxf(0.0, control + sum - target)
		G.add_turf(district, target - control)
	pending[district] = sum
	G.collectibles["turf_pending"] = pending

func owned(district: String) -> bool:
	return G.collectibles.has("owned_" + district)

## Voss comments as more of the city turns blue: once per fifth of the map.
func _voss_reacts() -> void:
	var total := 0.0
	for d: String in G.turf:
		total += float(G.turf[d])
	var step := mini(int(total / G.turf.size() / 0.2 + 0.001), 4)
	if step > int(G.collectibles.get("voss_turf", 0)):
		G.collectibles["voss_turf"] = step
		missions.queue_line("voss_turf_%d" % step)

func _on_turf(district: String, control: float) -> void:
	_voss_reacts()
	_tint_beacon(district)
	if control < 1.0 or owned(district):
		return
	G.collectibles["owned_" + district] = true
	paint(district, "shoe")
	G.toast.emit("%s is yours! Its rent waits for you at Shoe HQ" % district, "good")
	missions.say("turf_won")
	if district == "Razorback Yard":
		missions.queue_line("yard_block")
	missions.play_sfx("mission_win")
	party(missions.mark(Missions.DISTRICT_MARKS[district]), 5.0)
	if StreetJobs.districts_owned() == G.DISTRICTS.size():
		Looks.grant("landlord")
	G.save_game()

## Cash and sparks over a spot; the people nearby cheer.
func party(at: Vector3, seconds: float) -> void:
	_party_at = at
	_party_t = seconds
	missions.react("cheer", at)

## Every wall tag in the district flips to the new owner.
func paint(district: String, who: String) -> void:
	var city := G.city
	if city == null or not city.has_method("set_tag"):
		return
	var spots: Array = city.get("tag_spots")
	for i in spots.size():
		if spots[i]["district"] == district:
			city.call("set_tag", i, who)

## Tags, beacons and gangs as this save left them.
func refresh() -> void:
	raid = ""
	raids.clear(true)
	if missions._pin == _pin:
		missions._pin = Vector3.INF
	_pin = Vector3.INF
	_job = ""
	_till_told = false
	hq.refresh()
	var open: Variant = G.collectibles.get("raid")
	if open is String and G.turf.has(open):
		G.turf[open] = 1.0
		G.collectibles["owned_" + str(open)] = true
	G.collectibles.erase("raid")
	for d: String in G.DISTRICTS:
		if owned(d):
			paint(d, "shoe")
		_tint_beacon(d)

## A slim light over each district: magenta while Voss holds it, blue as it comes over to you.
func build_beacons() -> void:
	for d: String in G.DISTRICTS:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		mat.distance_fade_min_distance = 30.0
		mat.distance_fade_max_distance = 70.0
		var tube := CylinderMesh.new()
		tube.top_radius = 1.6
		tube.bottom_radius = 0.35
		tube.height = 90.0
		tube.radial_segments = 12
		tube.rings = 0
		tube.cap_top = false
		tube.cap_bottom = false
		tube.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = tube
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = missions.mark(Missions.DISTRICT_MARKS[d]) + Vector3.UP * 57.0
		add_child(mi)
		_beacons[d] = mat
		_tint_beacon(d)

func _tint_beacon(district: String) -> void:
	show_beacon(district, -1.0)

## Any share of blue, for the ending; below zero shows it as it is. A bright one also ignores the distance fade.
func show_beacon(district: String, share: float) -> void:
	if not _beacons.has(district):
		return
	var staged := share >= 0.0
	if not staged:
		share = G.turf[district]
	var c := Color("#FF2E88").lerp(Color("#19B5FF"), share)
	(_beacons[district] as StandardMaterial3D).albedo_color = Color(c, (0.12 + 0.4 * share) if staged else 0.05 + 0.09 * share)

func tick(delta: float, free: bool) -> void:
	_tick_party(delta)
	var crowd := missions.find_crowd()
	if crowd and "ambient_gangs" in crowd:
		# the only standing Razorback crew lives in the Yard
		var clean := owned("Razorback Yard")
		if clean and crowd.get("ambient_gangs"):
			crowd.call("clear", "ambient")
		crowd.set("ambient_gangs", not clean)
	Run.tick(delta, StreetJobs.TYPES)
	_watch_job()
	StreetJobs.follow(missions)
	if raid != "" and not free:
		end_raid()
	if missions.boss_here():
		return # rent day can wait until the duel is over
	_tick_till(delta, free)
	missions.legends.hold = raid != ""
	if raid != "":
		_tick_raid(delta)
		return
	if not free or missions.hunted() or missions.legends.active >= 0 or missions.restarting() or missions.ending_due:
		return
	raid_wait -= delta
	if raid_wait > 0.0:
		return
	raid_wait = randf_range(RAID_GAP.x, RAID_GAP.y)
	var mine: Array[String] = []
	for d: String in G.DISTRICTS:
		if owned(d):
			mine.append(d)
	if not mine.is_empty():
		# never the same kind twice running
		_last_kind = Raids.KINDS.filter(func(k: String) -> bool: return k != _last_kind).pick_random()
		start_raid(mine.pick_random(), _last_kind)

## Walking away from a job ends the run just like losing it.
func _watch_job() -> void:
	if _job != "" and missions.active != _job:
		_job = ""
		Run.broken()
	if missions.active.begins_with("job_"):
		_job = missions.active

## Rent in the till at HQ, whole dollars.
func till() -> int:
	return int(float(G.collectibles.get("till", 0.0)))

func till_full() -> int:
	return TILL_FULL * StreetJobs.districts_owned()

func _tick_till(delta: float, free: bool) -> void:
	var have := float(G.collectibles.get("till", 0.0))
	var top := float(till_full())
	if have < top:
		have = minf(top, have + top * delta / TILL_TIME)
		G.collectibles["till"] = have
	elif top > 0.0 and free and not _till_told:
		_till_told = true
		G.toast.emit("The till at Shoe HQ is full: $%s. Go and empty it" % Missions.commas(till()), "money")
	if free and have >= 50.0 and G.player and missions.near(G.player.position, missions.mark("hq"), TILL_REACH):
		G.collectibles["till"] = 0.0
		_till_told = false
		G.add_money(int(have))
		G.toast.emit("Rent collected  +$%s" % Missions.commas(int(have)), "money")
		missions.play_sfx("money")
		VFX.burst(hq.pile_at() + Vector3.UP, "cash")
		G.save_game()

func start_raid(district: String, kind: String = "crew") -> void:
	end_raid()
	var held := maxi(1, StreetJobs.districts_owned())
	G.collectibles["raid"] = district # a save made now gives it back
	G.collectibles.erase("owned_" + district)
	G.add_turf(district, -STEP)
	raid = district
	raids.begin(kind, district, held)
	if raids.kind != "paint":
		paint(district, "rival")
	G.toast.emit(raids.says(), "bad")
	missions.bark(["thug_2"], "raid", 5.0)
	_card_t = 0.0

## Something bigger has started: the raid is off and nothing is lost. They try again soon.
func end_raid() -> void:
	if raid == "":
		return
	var d := raid
	_close_raid(true)
	G.collectibles["owned_" + d] = true
	G.add_turf(d, 1.0)
	paint(d, "shoe")
	raid_wait = 150.0

func _close_raid(kept: bool) -> void:
	raids.clear(kept)
	raid = ""
	G.collectibles.erase("raid")
	missions.legends.hold = false
	if missions._pin == _pin:
		missions._pin = Vector3.INF
	_pin = Vector3.INF
	if missions.active == "" and missions.score_district == "":
		G.mission_objective.emit("", -1.0)
		G.mission_timer.emit(-1.0)

func _tick_raid(delta: float) -> void:
	var now: int = raids.tick(delta)
	if now == Raids.WON:
		var d := raid
		var at: Vector3 = G.player.position if G.player else missions.mark(Missions.DISTRICT_MARKS[d])
		_close_raid(true)
		G.add_turf(d, 1.0) # says whose it is and gives the walls their colour back
		var prize := StreetJobs.round_pay(RAID_PAY * StreetJobs.districts_owned() * Run.bonus())
		G.add_money(prize)
		G.toast.emit("Raid beaten  +$%s" % Missions.commas(prize), "money")
		VFX.burst(at + Vector3.UP, "cash")
		missions.dailies.add("tag", 3.0)
		Run.done("raid", StreetJobs.TYPES)
		return
	if now == Raids.LOST:
		_lose_raid()
		return
	# the marker is ours unless he has set one himself
	if missions._pin == Vector3.INF or missions._pin == _pin:
		_pin = raids.target()
		missions._pin = _pin
		missions._pin_label = "Raid"
		missions._pin_touched = false
	_card_t -= delta
	if _card_t <= 0.0:
		_card_t = 0.1
		G.mission_objective.emit(raids.card(), -1.0)
		G.mission_timer.emit(raids.time_left)

## They keep it: a quarter of the control, the walls they painted, and everything in the till.
func _lose_raid() -> void:
	var d := raid
	var took := till()
	G.collectibles["till"] = 0.0
	_close_raid(false)
	raids.take_walls(d)
	G.toast.emit("%s is lost.%s Win it back: bank combos there or paint its walls" % [d, " They emptied the till: $%s." % Missions.commas(took) if took > 0 else ""], "bad")
	missions.play_sfx("mission_fail")
	Run.broken()
	G.save_game()

## A few seconds of cash fireworks over the district.
func _tick_party(delta: float) -> void:
	if _party_t <= 0.0:
		return
	_party_t -= delta
	_burst_t -= delta
	if _burst_t <= 0.0:
		_burst_t = 0.25
		var at := _party_at + Vector3(randf_range(-10, 10), randf_range(3, 9), randf_range(-10, 10))
		if G.camera and G.camera.global_position.distance_to(at) < 7.0:
			return # bills against the lens hide the whole picture
		VFX.burst(at, "cash" if randf() < 0.6 else "coin")
