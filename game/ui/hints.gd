extends Node
## Tips that turn up when a move would help, stay a few seconds and never come back.
## Doing the move first counts as knowing it. What was seen is kept in G.settings.hints_seen.

const Kit := preload("res://ui/ui_kit.gd")
const LIFE := 5.5
const FIGHT_LIFE := 3.5 ## shorter while there is something to dodge
const GAP := 5.0
const START_DELAY := 6.0
## id: [action glyph, text]. The glyph follows the live binding.
const TIPS := {
	"balance": ["steer", "Grind: steer against the tilt to stay on"],
	"level": ["level", "Manual: let go of [W], then tap to stay level"],
	"bash": ["attack", "Board bash whoever is in reach"],
	"blast": ["blast", "Coin blaster: hits from a distance"],
	"heat": ["", "Get out of Nova's sight to cool the heat"],
	"respawn": ["respawn", "Stuck? Go back to the last safe spot"],
	"skitch": ["interact", "Hold near a car to grab on"],
	"grab": ["grab", "Hold in the air to grab, let go to land"],
	"overclock": ["overclock", "Meter full: slow time, double points"],
	"boost": ["boost", "Hold to spend the meter on speed"],
	"manual": ["manual", "Manual after a landing keeps the combo going"],
	"map": ["map", "Open the map to pick the next mission"],
}
const GROUND := 0
const AIR := 1
const GRIND := 2
const MANUAL := 3
const SKITCH := 5
const BAIL := 6

var current := "" ## id on screen
var age := 0.0
var shown_a := 0.0 ## eased 0..1 for the HUD
var last := "" ## keeps drawing while it fades

var _gap := START_DELAY
var _poll := 0.0
var _still := 0.0
var _flat_banks := 0
var _mission := ""
var _missions_ended := 0
var _wired: Object


func _ready() -> void:
	G.overclock_changed.connect(func(on: bool) -> void:
		if on:
			learn("overclock"))
	G.mission_started.connect(func(id: String, _t: String) -> void:
		_mission = id
		if current == "map": # he has picked one
			_close())
	G.mission_finished.connect(func(_id: String, _t: String, ok: bool, _r: int) -> void:
		_mission = ""
		if ok:
			_missions_ended += 1)
	G.combo_banked.connect(func(_n: int, line: String) -> void:
		if not line.contains(" + "):
			_flat_banks += 1)


func seen() -> Dictionary:
	if not G.settings.get("hints_seen") is Dictionary:
		G.settings["hints_seen"] = {}
	return G.settings["hints_seen"]


func learn(id: String) -> void:
	seen()[id] = true
	if current == id:
		_close()


func _close() -> void:
	current = ""
	_gap = GAP


func show_tip(id: String) -> void:
	if current == id or seen().has(id):
		return
	seen()[id] = true
	current = id
	last = id
	age = 0.0
	var sfx := get_node_or_null("/root/Sfx")
	if sfx:
		sfx.call("play", "ui_move", -6.0)


func _wire(p: Node) -> void:
	if _wired == p:
		return
	_wired = p
	for pair: Array in [["attacked", "bash"], ["blasted", "blast"], ["teleported", "respawn"]]:
		if p.has_signal(pair[0]) and pair[1] != "respawn":
			p.connect(pair[0], learn.bind(pair[1]))


## `busy`: enough is being said already, a new tip waits. The two about falling off never do.
func tick(dt: float, fight: bool, busy: bool = false) -> void:
	shown_a = move_toward(shown_a, 1.0 if current != "" else 0.0, dt * 7.0)
	var p := G.player
	if not is_instance_valid(p) or not G.settings.get("hints", true):
		current = ""
		return
	_wire(p)
	if current != "":
		age += dt
		if age > (FIGHT_LIFE if fight else LIFE):
			_close()
	_gap = maxf(0.0, _gap - dt)
	var state: int = int(p.get("state")) if p.get("state") != null else GROUND
	var speed: float = float(p.get("speed")) if p.get("speed") != null else 9.0
	# Knowing it already.
	if p.get("boosting") == true:
		learn("boost")
	if state == MANUAL:
		learn("manual")
	elif state == SKITCH:
		learn("skitch")
	if p.get("grab_kind") is String and p.get("grab_kind") != "":
		learn("grab")
	_still = _still + dt if state == GROUND and speed < 0.4 and Input.is_action_pressed("fwd") else 0.0
	_poll -= dt
	# These two cannot wait: a first fall is a second away.
	if state == MANUAL and not seen().has("level"):
		show_tip("level")
	elif state == GRIND and not seen().has("balance") and absf(float(p.get("balance"))) > 0.2:
		show_tip("balance")
	if _poll > 0.0 or current != "" or busy:
		return
	_poll = 0.15
	var tip := _wanted(p, state, fight)
	if tip != "" and (_gap <= 0.0 or tip in ["respawn", "bash"] and _gap < GAP - 1.0):
		show_tip(tip)


func _wanted(p: Node3D, state: int, fight: bool) -> String:
	var had := seen()
	if _still > 2.5 and not had.has("respawn"):
		return "respawn"
	# The first mission teaches the basics itself.
	if _mission == "m1":
		return ""
	if fight:
		var near := _nearest_foe(p.global_position)
		if near < 4.0 and not had.has("bash"):
			return "bash"
		if near > 6.0 and near < 22.0 and had.has("bash") and not had.has("blast"):
			return "blast"
	if G.heat >= 2.0 and not had.has("heat"):
		return "heat"
	if fight:
		return ""
	if state == AIR and p.get("air_height") != null and float(p.get("air_height")) > 1.6 and not had.has("grab"):
		return "grab"
	if state != GROUND:
		return ""
	if G.special >= 0.999 and not had.has("overclock"):
		return "overclock"
	if G.special > 0.4 and not had.has("boost"):
		return "boost"
	if _flat_banks >= 3 and not had.has("manual"):
		return "manual"
	if _mission == "":
		if not had.has("skitch"):
			for v in get_tree().get_nodes_in_group("vehicles"):
				if v is Node3D and (v as Node3D).global_position.distance_to(p.global_position) < 9.0:
					return "skitch"
		if _missions_ended > 0 and not had.has("map"):
			return "map"
	return ""


func _nearest_foe(at: Vector3) -> float:
	var best := INF
	for n in Kit.npcs(get_tree()):
		if n is Node3D and not str(n.get("kind")).begins_with("ped"):
			best = minf(best, (n as Node3D).global_position.distance_to(at))
	return best
