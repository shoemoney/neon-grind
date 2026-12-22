extends Node
## Hold-or-toggle: with an action set to TOGGLE, one tap holds it and the next tap lets go.

const KEYS := {"boost": "toggle_boost", "grab": "toggle_grab", "interact": "toggle_skitch"}
const AIR := 1
const SKITCH := 5
const BAIL := 6
const SKITCH_REACH := 7.0

var latched: Dictionary = {} ## action -> seconds held for the player
var _down: Dictionary = {}
var _letting_go: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _player_state() -> int:
	var v: Variant = G.player.get("state") if is_instance_valid(G.player) else null
	return int(v) if v != null else 0


## A latch only makes sense where the action is a hold: grabs in the air, skitches beside a car.
func _fits(action: String) -> bool:
	match action:
		"boost": return true
		"grab": return _player_state() == AIR
	if _player_state() == SKITCH:
		return true
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v is Node3D and is_instance_valid(G.player) and (v as Node3D).global_position.distance_to(G.player.global_position) < SKITCH_REACH:
			return true
	return false


func _input(event: InputEvent) -> void:
	if G.state != "play" or event.is_echo() or event is InputEventMouseMotion:
		return
	for action: String in KEYS:
		if not G.settings.get(KEYS[action], false) or not event.is_action(action):
			continue
		var down := event.get_action_strength(action) >= 0.5
		if down == _down.get(action, false):
			continue
		_down[action] = down
		if down:
			_letting_go[action] = latched.has(action)
		elif _letting_go.get(action, false):
			release(action)
		elif _fits(action):
			latched[action] = 0.0
			Input.action_press(action)


func release(action: String) -> void:
	if latched.erase(action):
		Input.action_release(action)


func release_all() -> void:
	for action: String in latched.keys():
		release(action)
	_down.clear()


func _process(delta: float) -> void:
	if latched.is_empty():
		return
	if G.state != "play":
		release_all()
		return
	var s := _player_state()
	for action: String in latched.keys():
		latched[action] += delta
		var done := s == BAIL
		match action:
			"boost": done = done or G.special <= 0.0
			"grab": done = done or s != AIR
			"interact": done = done or (s != SKITCH and latched[action] > 1.2)
		if done:
			release(action)
