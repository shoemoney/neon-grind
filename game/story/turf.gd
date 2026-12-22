class_name TurfWar
extends Node
## District control. Gains are applied in quarter steps (so the HUD only speaks at 25/50/75/100),
## owned districts show our tags, thin out thugs, pay income and get raided now and then.

const STEP := 0.25
const INCOME_EVERY := 30.0
const INCOME := 50
const RAID_TIME := 120.0

var missions: Missions
var raid: String = "" ## district under counter-attack
var raid_wait := 180.0
var _raiders: Array = []
var _raid_t := 0.0
var _income_t := 0.0
var _party_t := 0.0
var _party_at := Vector3.ZERO
var _burst_t := 0.0

func _ready() -> void:
	G.turf_changed.connect(_on_turf)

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
	if control < 1.0 or owned(district):
		return
	G.collectibles["owned_" + district] = true
	paint(district, "shoe")
	G.toast.emit("%s is yours! +$%d every %d s" % [district, INCOME, int(INCOME_EVERY)], "good")
	missions.say("turf_won")
	missions.play_sfx("mission_win")
	_party_at = missions.mark(Missions.DISTRICT_MARKS[district])
	_party_t = 5.0
	G.save_game()

## Every wall tag in the district flips to the new owner.
func paint(district: String, who: String) -> void:
	var city := G.city
	if city == null or not city.has_method("set_tag"):
		return
	var spots: Array = city.get("tag_spots")
	for i in spots.size():
		if spots[i]["district"] == district:
			city.call("set_tag", i, who)

func tick(delta: float, free: bool) -> void:
	_tick_party(delta)
	var crowd := missions.find_crowd()
	if crowd and "ambient_gangs" in crowd:
		# the only standing Razorback crew lives in the Yard
		var clean := owned("Razorback Yard")
		if clean and crowd.get("ambient_gangs"):
			crowd.call("clear", "ambient")
		crowd.set("ambient_gangs", not clean)
	_income_t += delta
	if _income_t >= INCOME_EVERY:
		_income_t = 0.0
		var n := 0
		for d: String in G.turf:
			n += 1 if owned(d) else 0
		if n > 0:
			G.add_money(INCOME * n)
			G.toast.emit("Turf income +$%d" % (INCOME * n), "money")
	if raid != "":
		_tick_raid(delta)
		return
	if not free:
		return
	raid_wait -= delta
	if raid_wait > 0.0:
		return
	raid_wait = randf_range(150.0, 260.0)
	var mine: Array[String] = []
	for d: String in G.DISTRICTS:
		if owned(d):
			mine.append(d)
	if not mine.is_empty():
		start_raid(mine.pick_random())

func start_raid(district: String) -> void:
	G.collectibles.erase("owned_" + district)
	G.add_turf(district, -STEP)
	paint(district, "rival")
	raid = district
	_raid_t = RAID_TIME
	var centre := missions.mark(Missions.DISTRICT_MARKS[district])
	_raiders = missions.spawn_group("thug", centre, 4, "raid")
	G.toast.emit("Razorbacks are back in %s! Run them off." % district, "bad")
	missions.bark(["thug_2"], "raid", 5.0)

func _tick_raid(delta: float) -> void:
	_raid_t -= delta
	var left := 0
	for a: Variant in _raiders:
		left += 1 if Missions.alive(a) else 0
	if left == 0:
		var d := raid
		raid = ""
		G.add_turf(d, 1.0)
		G.add_money(400)
	elif _raid_t <= 0.0:
		G.toast.emit("The Razorbacks dug back into %s." % raid, "bad")
		var crowd := missions.find_crowd()
		if crowd and crowd.has_method("clear"):
			crowd.call("clear", "raid")
		raid = ""

## A few seconds of cash fireworks over the district.
func _tick_party(delta: float) -> void:
	if _party_t <= 0.0:
		return
	_party_t -= delta
	_burst_t -= delta
	if _burst_t <= 0.0:
		_burst_t = 0.25
		var at := _party_at + Vector3(randf_range(-10, 10), randf_range(3, 9), randf_range(-10, 10))
		VFX.burst(at, "cash" if randf() < 0.6 else "coin")
