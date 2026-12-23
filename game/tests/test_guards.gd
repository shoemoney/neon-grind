extends SceneTree
## Guards for wiring no other suite would miss: a first launch and a second one of the real game, played
## through its menus with real key presses, saving to disk in between.
## Each launch is its own process whose user:// is a throwaway folder; a player's save is never in reach.
## test_guards_street.gd builds on the helpers here.

var g: Node
var main: Node
var menus: Node
var s: CharacterBody3D
var fails := 0
var heard := "" ## what the last launch printed

const MOST_FRAMES := 24000 ## several times what the longest launch here takes


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_launch_all()
	elif args[0] == "mouse":
		_mouse()
	elif not OS.get_user_data_dir().simplify_path().begins_with(args[1].simplify_path() + "/"):
		print("  FAIL user:// is %s, outside the test folder: nothing was run" % OS.get_user_data_dir())
		quit(1)
	else:
		(_first_launch if args[0] == "first" else _second_launch).call_deferred()


## A script error ends the checks but not the game, which would then play on for ever.
func _process(_delta: float) -> bool:
	if Engine.get_process_frames() == MOST_FRAMES:
		print("  FAIL not finished after %d frames: a script error above stopped the checks" % MOST_FRAMES)
		quit(1)
	return false


# ---------------------------------------------------------------- the launches

func _launch_all() -> void:
	var temp := DirAccess.create_temp("ng_guards_%d" % OS.get_process_id()) # deleted with everything in it when this goes out of scope
	if temp == null:
		print("  FAIL no temporary folder")
		quit(1)
		return
	var folder := temp.get_current_dir()
	for variable: String in ["XDG_DATA_HOME", "HOME", "APPDATA"]: # Linux, macOS, Windows
		OS.set_environment(variable, folder)
	OS.unset_environment("NG_NOSAVE") # it also turns off the mouse and the pause on losing focus
	OS.set_environment("NG_REHEARSE", "0")
	_no_private_paths()
	launch(["first", folder])
	launch(["again", folder])
	_launch_mouse()
	print("test_guards: %s" % ("all launches pass" if fails == 0 else "FAILED"))
	quit(mini(fails, 1))


## Runs this suite once more as its own process, in `project`, and waits for it.
func launch(args: Array, project := "res://", program := OS.get_executable_path(), engine: Array = ["--headless", "--fixed-fps", "120"]) -> void:
	var out: Array = []
	var suite: String = (get_script() as Script).resource_path
	var code := OS.execute(program, engine + ["--path", ProjectSettings.globalize_path(project), "--script", suite, "--"] + args, out, true)
	heard = out[0] if not out.is_empty() else ""
	print("--- %s launch" % args[0])
	for line in heard.split("\n", false):
		if not ["Loading resource: ", "Completed load", "BasisU: "].any(func(chatter: String) -> bool: return line.begins_with(chatter)):
			print(line)
	check(code == 0, "%s launch: exit %d" % [args[0], code])


## A headless display has no mouse mode, so this one wants a screen: a private one, never the desktop.
func _launch_mouse() -> void:
	const WHAT := "the mouse is caught in play and free in menus"
	if OS.execute("sh", ["-c", "command -v xvfb-run"]) != 0:
		print("  skip %s: xvfb-run is not installed" % WHAT)
		return
	var before := fails
	launch(["mouse"], "res://", "timeout", ["60", "xvfb-run", "-a", OS.get_executable_path(), "--audio-driver", "Dummy", "--rendering-method", "gl_compatibility"])
	if not heard.contains(WHAT): # the engine found no way to draw there, so nothing was tested
		fails = before
		print("  skip %s: no virtual screen came up" % WHAT)


## The repository is public. Looks through every file that is in it, or would be with the next commit.
func _no_private_paths() -> void:
	var out: Array = []
	var pattern := "(^|[^A-Za-z0-9_./~}-])(file://)?/(%s)/[A-Za-z0-9_.-]" % "home|data"
	var code := OS.execute("git", ["-C", ProjectSettings.globalize_path("res://").path_join(".."), "grep", "--untracked", "-n", "-a", "-o", "-E", pattern, "--", ".", ":!.github/tracked.sh", ":!game/tools/pck.py"], out) # those two look for the same thing
	if code != 0 and code != 1: # 1 is "nothing found"
		print("  skip no file names a folder on somebody's machine: this is not a git checkout")
		return
	var where: Dictionary = {}
	for line: String in str(out[0]).split("\n", false):
		where[":".join(line.split(":").slice(0, 2))] = true # the place, not the path: this log is public too
	check(where.is_empty(), "no file names a folder on somebody's machine %s" % ["" if where.is_empty() else where.keys().slice(0, 12)])


func _first_launch() -> void:
	if not await boot():
		return
	check(not FileAccess.file_exists(_path()), "a first launch starts without a save")
	await press("ui_accept")
	check(menus.get("page") == "title" and not _offers("continue") and menus.call("selected_id") == "new", "first launch: NEW GAME first, no CONTINUE")
	await choose("settings")
	await press("ui_cancel") # leaving the settings writes the file
	check(menus.get("page") == "title" and not _offers("continue"), "first launch: still no CONTINUE after a look at the settings")

	var boss: GDScript = load("res://ai/boss.gd")
	boss.set("checkpoint", 3)
	await choose("new")
	if menus.get("page") == "confirm_new":
		await choose("erase")
	await choose("begin")
	check(g.get("state") == "play" and menus.get("page") == "", "NEW GAME gets him on the street")
	check(boss.get("checkpoint") == 1, "NEW GAME: the boss fight starts from the top again")
	await until(func() -> bool: return main.get("missions").get("active") != "", 6.0)
	main.get("missions").call("abort")
	g.set("missions_done", {"m1": true})

	await _focus_and_restart()
	await _slammed()
	await _shop()
	await _saved()
	await finish("first launch")


func _focus_and_restart() -> void:
	check(g.is_connected("game_state_changed", Callable(main, "_on_state")), "the mouse follows the game state")
	s.call("teleport", main.get("city").get("marks")["plaza"] + Vector3.UP * 0.1, Vector3.FORWARD)
	await wait(0.4)
	var spot := s.global_position
	g.set("hp", 40.0)
	s.global_position += Vector3.UP * 15.0
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(menus.get("page") == "pause" and paused, "losing the window's focus pauses the game")
	if menus.get("page") != "pause":
		menus.call("open_pause")
	await choose("restart")
	await wait(0.1)
	check(g.get("state") == "play" and s.global_position.distance_to(spot) < 2.0 and float(g.get("hp")) == float(g.get("max_hp")),
		"RESTART FROM LAST SPOT puts him back on his feet there (%.1f m off, hp %.0f)" % [s.global_position.distance_to(spot), g.get("hp")])


func _slammed() -> void:
	g.set("hp", g.get("max_hp"))
	g.set("money", 1000)
	g.call("damage_player", 9999.0, s.global_position + Vector3.RIGHT)
	await until(func() -> bool: return menus.get("page") == "down", 4.0)
	check(menus.get("page") == "down", "going down opens the SLAMMED page")
	check(int(g.get("money")) == 950 and int(menus.get("down_bill")) == 50, "it costs 5%% (money %d, bill shown %d)" % [g.get("money"), menus.get("down_bill")])
	if menus.get("page") != "down":
		menus.call("show_down")
	await wait(0.8) # the page ignores the keys he was riding with
	await press("ui_accept")
	await wait(0.2)
	check(menus.get("page") == "" and g.get("state") == "play" and float(g.get("hp")) > 0.0, "GET BACK UP gets him up")


func _shop() -> void:
	g.set("money", 1000)
	s.call("teleport", main.get("city").get("marks")["shop"] + Vector3.UP * 0.1, Vector3.FORWARD)
	await wait(0.5)
	await press("interact")
	check(menus.get("page") == "shop" and g.get("state") == "shop", "the interact key at the counter opens the shop")
	if menus.get("page") != "shop":
		menus.call("open_shop")
	await press("ui_accept")
	var bought: Dictionary = g.get("upgrades")
	check(bought.values().any(func(v: Variant) -> bool: return int(v) > 0) and int(g.get("money")) < 1000, "and sells him something")
	await press("ui_cancel")


## Closing the window saves. The second launch gets the expected values in a note beside the save.
func _saved() -> void:
	g.call("bank", 4321, "Kickflip")
	g.call("add_turf", "Neon Row", 0.25)
	(g.get("settings") as Dictionary)["shake"] = 0.4
	(g.get("collectibles") as Dictionary)["guard"] = true
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var note := _progress()
	check(FileAccess.file_exists(_path()), "closing the window writes the save")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path())) if FileAccess.file_exists(_path()) else null
	check(saved is Dictionary and int((saved as Dictionary).get("money", -1)) == int(g.get("money")), "with what he has now in it")
	check(not FileAccess.file_exists(_path() + ".new"), "and leaves no half-done copy")
	FileAccess.open("user://note.json", FileAccess.WRITE).store_string(note)
	# the power went out during some later save
	FileAccess.open(_path() + ".new", FileAccess.WRITE).store_string("{\"version\": 1, \"mon")


func _second_launch() -> void:
	if not await boot():
		return
	var note := FileAccess.get_file_as_string("user://note.json")
	check(note != "" and _progress() == note, "a second launch has everything back")
	if _progress() != note:
		print("      wanted %s\n      got    %s" % [note, _progress()])
	await press("ui_accept")
	check(_offers("continue") and menus.call("selected_id") == "continue", "with progress saved, CONTINUE is there and first")
	await choose("continue")
	await wait(2.0)
	check(g.get("state") == "play" and main.get("missions").get("active") == "", "CONTINUE goes on without the tutorial (\"%s\")" % main.get("missions").get("active"))
	# the collectibles hold clocks that run while he plays
	var before: Dictionary = JSON.parse_string(note)
	var after: Dictionary = JSON.parse_string(_progress())
	before.erase("collectibles")
	after.erase("collectibles")
	check(before == after, "and from where he was")
	await finish("second launch")


## Only the mouse line of main.gd, on a real (virtual) screen.
func _mouse() -> void:
	OS.unset_environment("NG_NOSAVE")
	root.get_node("G").set("save_enabled", false)
	main = (load("res://main.gd") as GDScript).new()
	s = (load("res://player/skater.gd") as GDScript).new()
	main.set("skater", s)
	var seen: Array = []
	for state: String in ["play", "pause", "play", "title"]:
		main.call("_on_state", state)
		seen.append(Input.mouse_mode)
	var caught := Input.MOUSE_MODE_CAPTURED
	var free := Input.MOUSE_MODE_VISIBLE
	check(DisplayServer.get_name() != "headless" and seen == [caught, free, caught, free], "the mouse is caught in play and free in menus")
	s.free()
	main.free()
	quit(1 if fails > 0 else 0)


func _path() -> String:
	return (g.get_script() as GDScript).get_script_constant_map()["SAVE_PATH"]


## Everything a save must bring back, as text with sorted keys so two processes can compare it.
func _progress() -> String:
	var all := {}
	for key: String in ["money", "best_combo", "total_score", "missions_done", "upgrades", "turf", "collectibles"]:
		all[key] = g.get(key)
	all["shake"] = (g.get("settings") as Dictionary)["shake"]
	return JSON.stringify(JSON.parse_string(JSON.stringify(all)), "", true)


func _offers(id: String) -> bool:
	return (menus.get("items") as Array).any(func(it: Dictionary) -> bool: return it.id == id)


# ---------------------------------------------------------------- helpers

func check(ok: bool, what: String) -> void:
	print("%s %s  (%.0f s)" % ["  ok  " if ok else "  FAIL", what, Time.get_ticks_msec() / 1000.0])
	if not ok:
		fails += 1


## The whole game up to its title screen.
func boot() -> bool:
	await process_frame
	seed(2089)
	g = root.get_node("G")
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 6000:
		if not main.has_method("_on_start") or main.get("ready_to_play"):
			break
		await process_frame
	if not main.has_method("_on_start") or not main.get("ready_to_play"):
		print("  FAIL the game never finished loading (script error above?)")
		quit(1)
		return false
	seed(2089) # loading takes a different number of frames each time
	s = main.get("skater")
	menus = main.get("menus")
	return true


func finish(what: String) -> void:
	print("%s: %d failure(s), %d frames, %.0f s" % [what, fails, Engine.get_process_frames(), Time.get_ticks_msec() / 1000.0])
	main.queue_free()
	await process_frame
	quit(1 if fails > 0 else 0)


func wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


## Waits for `done`, at most this many game seconds.
func until(done: Callable, limit: float) -> bool:
	for i in ceili(limit * Engine.physics_ticks_per_second):
		if done.call():
			return true
		await physics_frame
	return done.call()


## The first key bound to the action, down and up again.
func press(action: String) -> void:
	for down: bool in [true, false]:
		for bound: InputEvent in InputMap.action_get_events(action):
			if bound is InputEventKey:
				var key := bound.duplicate() as InputEventKey
				key.pressed = down
				Input.parse_input_event(key)
				Input.flush_buffered_events()
				break
		for i in 3:
			await physics_frame


## Moves down the open menu to the entry and accepts it.
func choose(id: String) -> void:
	for i in (menus.get("items") as Array).size():
		if menus.call("selected_id") == id:
			break
		await press("ui_down")
	if menus.call("selected_id") != id:
		check(false, "page \"%s\" has %s to choose" % [menus.get("page"), id])
		return
	await press("ui_accept")
