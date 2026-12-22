extends SceneTree
## Prints what the hints call each key on the keyboard layout in use, and what the system alone would call it.
## Needs a display, not a graphics card:
##   Xvfb :77 & DISPLAY=:77 setxkbmap fr; DISPLAY=:77 godot --rendering-method gl_compatibility --path . --script res://tests/shot_ui_keys.gd


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	await process_frame
	var kit: GDScript = load("res://ui/ui_kit.gd")
	print("KEYS display=%s" % DisplayServer.get_name())
	for hint: String in ["nav", "adjust", "tabs", "steer", "level", "accept", "back"]:
		print("KEYS hint %s = %s" % [hint, kit.key_label(hint)])
	# Not bound at the start, but a player may bind them, and these differ from layout to layout.
	for place: int in [KEY_Y, KEY_Z, KEY_X, KEY_SEMICOLON, KEY_BRACKETLEFT, KEY_1, KEY_ALT, KEY_F5, KEY_KP_5, KEY_CAPSLOCK]:
		print("KEYS place %s = %s" % [OS.get_keycode_string(place), kit.key_at(place)])
	for action in InputMap.get_actions():
		if action.begins_with("ui_"):
			continue
		for e in InputMap.action_get_events(action):
			if e is InputEventKey:
				var raw := OS.get_keycode_string(DisplayServer.keyboard_get_keycode_from_physical(e.physical_keycode)) if DisplayServer.get_name() != "headless" else "-"
				print("KEYS %s = %s (system: %s)" % [action, kit.event_token(e), raw])
	quit()
