extends RefCounted
## Player key and pad bindings over the project's defaults. Saved as short codes in G.settings.binds.

## Everything a player can rebind, in the order it is listed.
const ROWS := [["fwd", "PUSH"], ["back", "BRAKE"], ["left", "STEER LEFT"], ["right", "STEER RIGHT"], ["ollie", "OLLIE"], ["flip", "FLIP"], ["grab", "GRAB"], ["grind", "GRIND / WALLRIDE"], ["manual", "MANUAL / REVERT"], ["boost", "BOOST"], ["overclock", "OVERCLOCK"], ["attack", "BOARD BASH"], ["blast", "COIN BLASTER"], ["interact", "SKITCH / USE"], ["respawn", "RESPAWN"], ["map", "MAP"], ["pause", "PAUSE"]]
const AXES: PackedStringArray = ["fwd", "back", "left", "right", "cam_left", "cam_right", "cam_up", "cam_down"]

static var _defaults: Dictionary = {} ## action -> Array[InputEvent], as the project ships them


static func defaults(action: String) -> Array:
	if _defaults.is_empty():
		for a in InputMap.get_actions():
			if not String(a).begins_with("ui_"):
				_defaults[String(a)] = InputMap.action_get_events(a)
	return _defaults.get(action, [])


static func label(action: String) -> String:
	for row: Array in ROWS:
		if row[0] == action:
			return row[1]
	return action.to_upper()


static func _is_pad(e: InputEvent) -> bool:
	return e is InputEventJoypadButton or e is InputEventJoypadMotion


static func _is_stick(e: InputEvent) -> bool:
	return e is InputEventJoypadMotion and (e as InputEventJoypadMotion).axis < JOY_AXIS_TRIGGER_LEFT


## The one event the menu shows and replaces for this device, or null.
static func primary(action: String, pad: bool) -> InputEvent:
	for e in InputMap.action_get_events(action):
		if _is_pad(e) == pad and not _is_stick(e):
			return e
	return null


static func code(e: InputEvent) -> String:
	if e is InputEventKey:
		var k := e as InputEventKey
		return "k%d" % (k.physical_keycode if k.physical_keycode != 0 else k.keycode)
	if e is InputEventMouseButton:
		return "m%d" % (e as InputEventMouseButton).button_index
	if e is InputEventJoypadButton:
		return "b%d" % (e as InputEventJoypadButton).button_index
	if e is InputEventJoypadMotion:
		var m := e as InputEventJoypadMotion
		return "a%d%s" % [m.axis, "-" if m.axis_value < 0.0 else "+"]
	return ""


static func event(c: String) -> InputEvent:
	var out: InputEvent
	var n := int(c.substr(1))
	match c.left(1):
		"k":
			out = InputEventKey.new()
			(out as InputEventKey).physical_keycode = n as Key
		"m":
			out = InputEventMouseButton.new()
			(out as InputEventMouseButton).button_index = n as MouseButton
		"b":
			out = InputEventJoypadButton.new()
			(out as InputEventJoypadButton).button_index = n as JoyButton
		"a":
			out = InputEventJoypadMotion.new()
			(out as InputEventJoypadMotion).axis = n as JoyAxis
			(out as InputEventJoypadMotion).axis_value = -1.0 if c.ends_with("-") else 1.0
		_:
			return null
	out.device = -1
	return out


## Rebuilds the InputMap from the defaults plus the saved changes.
static func apply(settings: Dictionary) -> void:
	defaults("ollie")
	var binds: Dictionary = settings.get("binds", {})
	var taken: Dictionary = {} ## code -> action, player choices only
	for a: String in binds:
		for device: String in binds[a]:
			taken[str(binds[a][device])] = a
	var swap: bool = settings.get("swap_sticks", false)
	for a: String in _defaults:
		if not InputMap.has_action(a):
			continue
		var mine: Dictionary = binds.get(a, {})
		var placed := {}
		InputMap.action_erase_events(a)
		for e: InputEvent in _defaults[a]:
			var device := "pad" if _is_pad(e) else "key"
			if _is_stick(e):
				if swap and a in AXES:
					e = e.duplicate()
					var m := e as InputEventJoypadMotion
					m.axis = ((m.axis + 2) % 4) as JoyAxis
				InputMap.action_add_event(a, e)
				continue
			if mine.has(device) and not placed.has(device):
				placed[device] = true
				e = event(str(mine[device]))
			elif taken.has(code(e)) and taken[code(e)] != a:
				continue
			if e and not InputMap.action_has_event(a, e):
				InputMap.action_add_event(a, e)
		for device: String in mine:
			if not placed.has(device):
				InputMap.action_add_event(a, event(str(mine[device])))


## Which listed action already answers to this event, or "".
static func user_of(e: InputEvent, but: String = "") -> String:
	for row: Array in ROWS:
		if row[0] == but:
			continue
		for other in InputMap.action_get_events(row[0]):
			if code(other) == code(e):
				return row[0]
	return ""


## Binds and returns what happened, for the menu to show. Two actions that clash trade places, so none is left empty.
static func rebind(settings: Dictionary, action: String, e: InputEvent) -> Dictionary:
	var pad := _is_pad(e)
	var device := "pad" if pad else "key"
	var old := primary(action, pad)
	var clash := user_of(e, action)
	var binds: Dictionary = settings.get("binds", {})
	if not clash.is_empty():
		var theirs := primary(clash, pad)
		if theirs and code(theirs) == code(e):
			if old == null:
				return {"ok": false, "clash": clash}
			var other: Dictionary = binds.get(clash, {})
			other[device] = code(old)
			binds[clash] = other
	var row: Dictionary = binds.get(action, {})
	row[device] = code(e)
	binds[action] = row
	settings["binds"] = binds
	apply(settings)
	return {"ok": true, "clash": clash}


static func reset(settings: Dictionary) -> void:
	settings.erase("binds")
	settings["swap_sticks"] = false
	apply(settings)
