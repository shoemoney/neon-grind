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
var _beacons: Dictionary = {} ## district -> material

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
	_tint_beacon(district)
	if control < 1.0 or owned(district):
		return
	G.collectibles["owned_" + district] = true
	paint(district, "shoe")
	G.toast.emit("%s is yours! +$%d every %d s" % [district, INCOME, int(INCOME_EVERY)], "good")
	missions.say("turf_won")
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
	_raiders.clear()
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
	if not _beacons.has(district):
		return
	var share: float = G.turf[district]
	var c := Color("#FF2E88").lerp(Color("#19B5FF"), share)
	(_beacons[district] as StandardMaterial3D).albedo_color = Color(c, 0.05 + 0.09 * share)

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
	G.collectibles["raid"] = district # a save made now gives it back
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
		G.collectibles.erase("raid")
		G.add_turf(d, 1.0)
		G.add_money(400)
		missions.dailies.add("tag", 3.0)
	elif _raid_t <= 0.0:
		G.toast.emit("The Razorbacks dug back into %s." % raid, "bad")
		var crowd := missions.find_crowd()
		if crowd and crowd.has_method("clear"):
			crowd.call("clear", "raid")
		raid = ""
		G.collectibles.erase("raid")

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
