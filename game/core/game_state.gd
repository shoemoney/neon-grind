extends Node
## Autoload "G": shared state and the event bus. Systems talk through these signals, never to each other's nodes.

signal combo_updated(line: String, points: int, mult: int)
signal combo_banked(total: int, line: String)
signal combo_lost
signal trick_landed(trick_name: String, points: int)
signal air_ended(air_time: float, height: float)
signal grind_started(rail_kind: String)
signal bailed
signal money_changed(amount: int, delta: int)
signal hp_changed(hp: float, max_hp: float)
signal special_changed(value: float) ## 0..1 meter that powers Overclock and special tricks
signal overclock_changed(active: bool)
signal heat_changed(level: int) ## 0..5
signal enemy_downed(kind: String, position: Vector3)
signal player_down ## hp reached zero
signal toast(text: String, kind: String) ## kind: info | good | bad | money
signal subtitle(speaker: String, text: String, duration: float)
signal mission_started(id: String, title: String)
signal mission_objective(text: String, progress: float) ## progress < 0 hides the bar
signal mission_timer(seconds: float) ## < 0 hides
signal mission_finished(id: String, title: String, success: bool, reward: int)
signal waypoint_changed(active: bool, position: Vector3)
signal turf_changed(district: String, control: float) ## 0 = rival owned, 1 = ShoeMoney owned
signal boss_hp(title: String, fraction: float) ## < 0 hides
signal game_state_changed(state: String) ## title | play | pause | shop
signal collected(kind: String, count: int, total: int)
signal stat_changed

const SAVE_PATH := "user://neon_grind.save"
const SAVE_VERSION := 2 ## 1.0 saves carry no number; every key they have is still read
const DISTRICTS: PackedStringArray = ["Diamond Plaza", "The Cut", "Razorback Yard", "Chrome Heights", "Neon Row"]

var player: Node3D ## Skater
var city: Node3D ## City
var camera: Camera3D
var state := "title"

var money := 0
var heat := 0.0 ## 0..5, floor() is the displayed level
var heat_locked := false ## a duel: Nova takes no notice, whatever he does
var hp := 100.0
var max_hp := 100.0
var special := 0.0
var last_hit_by := "" ## set by combat, read by the SLAMMED page, cleared when he is up again
var best_combo := 0
var total_score := 0
var missions_done: Dictionary = {}
var upgrades: Dictionary = {"pop": 0, "speed": 0, "balance": 0, "armor": 0, "blaster": 0, "overclock": 0}
var turf: Dictionary = {}
var collectibles: Dictionary = {}
var settings: Dictionary = {"music": 0.7, "sfx": 0.9, "voice": 1.0, "sensitivity": 1.0, "shake": 1.0, "quality": 2, "invert_y": false, "subtitles": true}
var save_enabled := true
var save_path := SAVE_PATH ## tests write elsewhere

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for d in DISTRICTS:
		turf[d] = 0.0
	load_game()
	var dog := load("res://core/watchdog.gd") as GDScript
	if dog.wanted(get_tree()):
		add_child(dog.new())

func set_state(s: String) -> void:
	state = s
	get_tree().paused = s == "pause" or s == "shop"
	game_state_changed.emit(s)

func upgrade(id: String) -> int:
	return int(upgrades.get(id, 0))

func add_money(d: int) -> void:
	money = maxi(0, money + d)
	money_changed.emit(money, d)

func add_heat(d: float) -> void:
	if heat_locked and d > 0.0:
		return
	var before := int(heat)
	heat = clampf(heat + d, 0.0, 5.0)
	if int(heat) != before:
		heat_changed.emit(int(heat))

func add_special(d: float) -> void:
	special = clampf(special + d, 0.0, 1.0)
	special_changed.emit(special)

func damage_player(amount: float, from: Vector3 = Vector3.ZERO) -> void:
	if hp <= 0.0 or state != "play":
		return
	hp = maxf(0.0, hp - amount * (1.0 - 0.12 * upgrade("armor")))
	hp_changed.emit(hp, max_hp)
	if player and player.has_method("on_hit"):
		player.call("on_hit", amount, from)
	if hp <= 0.0:
		player_down.emit()

func heal(amount: float) -> void:
	hp = minf(max_hp, hp + amount)
	hp_changed.emit(hp, max_hp)

func add_turf(district: String, d: float) -> void:
	if not turf.has(district):
		return
	turf[district] = clampf(float(turf[district]) + d, 0.0, 1.0)
	turf_changed.emit(district, float(turf[district]))

## What a banked combo is worth in cash: 3 % of the first 10,000 points, little on top for monster combos.
static func combo_cash(total: int) -> int:
	return roundi(minf(total, 10000.0) * 0.03 + maxf(0.0, total - 10000.0) * 0.005)

func bank(total: int, line: String) -> void:
	total_score += total
	best_combo = maxi(best_combo, total)
	combo_banked.emit(total, line)

func save_text() -> String:
	return JSON.stringify({"version": SAVE_VERSION, "money": money, "best_combo": best_combo, "total_score": total_score, "missions_done": missions_done, "upgrades": upgrades, "turf": turf, "collectibles": collectibles, "settings": settings})

## Written beside the old save and swapped in, so a crash or power cut never leaves half a file.
func save_game() -> void:
	if not save_enabled:
		return
	var part := save_path + ".new"
	var f := FileAccess.open(part, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(save_text())
	f.close()
	if f.get_error() != OK or DirAccess.rename_absolute(part, save_path) != OK:
		push_warning("Could not write the save file")

func load_game() -> void:
	if OS.has_environment("NG_NOSAVE"):
		save_enabled = false
		return
	if FileAccess.file_exists(save_path):
		apply_save(FileAccess.get_file_as_string(save_path))

## Reads any save since 1.0. Unknown or damaged fields keep their defaults. False when it is not a save.
func apply_save(text: String) -> bool:
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return false
	var d: Dictionary = data
	money = _whole(d.get("money"))
	best_combo = _whole(d.get("best_combo"))
	total_score = _whole(d.get("total_score"))
	missions_done = _dict(d.get("missions_done"))
	collectibles = _dict(d.get("collectibles"))
	for key: String in ["upgrades", "turf", "settings"]:
		var target: Dictionary = get(key)
		target.merge(_dict(d.get(key)), true)
	return true

static func _whole(v: Variant) -> int:
	return maxi(0, int(v)) if v is float or v is int else 0

static func _dict(v: Variant) -> Dictionary:
	return v if v is Dictionary else {}

func reset_progress() -> void:
	money = 0
	best_combo = 0
	total_score = 0
	missions_done = {}
	collectibles = {}
	for k: String in upgrades:
		upgrades[k] = 0
	for k: String in turf:
		turf[k] = 0.0
	heat = 0.0
	hp = max_hp
	special = 0.0
	save_game()
