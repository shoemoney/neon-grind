extends Node
## NG_SMOKE=<seconds>: one whole visit, driven through the real menus with real key events, then the game's own way out.
## Title, new game, skate for that long, pause, quit to title, quit. tools/smoke.sh starts builds with it and reads the
## SMOKE lines; the last one is "SMOKE bye". A step that takes too long ends the game with exit code 3.
## With a window it also looks at its own picture at four moments; an empty one fails the run.
## NG_SMOKE_SHOTS=<folder> keeps those pictures. NG_SMOKE_SLOW=1 is for a machine without a graphics card.

const PATIENCE := 240.0 ## seconds for loading; a first launch on a slow machine compiles every shader
const STEP := 20.0
const SHADES := 24 ## a picture of the game has far more colours than this, an empty or broken one has a handful

var _main: Node
var _menus: Menus
var _doing := "loading"
var _slow := OS.has_environment("NG_SMOKE_SLOW")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main = get_parent()
	if _slow:
		G.settings["quality"] = 0 # before the look is built
	_go()


func _go() -> void:
	var began := Time.get_ticks_msec()
	if not await _until(func() -> bool: return _main.get("ready_to_play") == true, "loading", PATIENCE * (6.0 if _slow else 1.0)):
		return
	_menus = _main.get("menus")
	_say("loaded in %.1f s, %s, %s, %s, version %s" % [(Time.get_ticks_msec() - began) / 1000.0, DisplayServer.get_name(), RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_name(), ProjectSettings.get_setting("application/config/version")])
	if DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() != "forward_plus":
		var how := "drawn by %s, not the way players see it" % RenderingServer.get_current_rendering_method()
		if not _slow:
			_fail(how)
			return
		_say(how)
	if _menus.page != "title_press": # the opening film: watch a little of it, then skip it as anybody would
		await _wait(4.0)
		for i in 5:
			if _menus.page == "title_press":
				break
			if i == 0:
				await _picture("1_intro", false) # it begins in the dark
			_say("intro, skipped")
			_tap(KEY_ESCAPE)
			await _wait(1.5)
	if not await _until(func() -> bool: return _menus.page == "title_press", "title"):
		return
	_say("title")
	await _wait(2.5)
	if not await _picture("2_title"):
		return
	_tap(KEY_ENTER)
	if not await _choose("title", "new"):
		return
	if not await _until(func() -> bool: return _menus.page in ["", "confirm_new", "setup"], "new game"):
		return
	if _menus.page == "confirm_new" and not await _choose("confirm_new", "erase"):
		return
	await _wait(0.5)
	if _menus.page == "setup" and not await _choose("setup", "begin"):
		return
	if not await _until(func() -> bool: return G.state in ["play", "pause"], "play"): # paused: another window took the focus just now
		return
	_say("play")
	if not await _skate(maxf(1.0, OS.get_environment("NG_SMOKE").to_float())):
		return
	if not await _picture("4_after"):
		return
	_tap(KEY_ESCAPE)
	if not await _choose("pause", "quit_title") or not await _choose("confirm_title", "leave"):
		return
	if not await _until(func() -> bool: return _menus.page == "title_press", "back at the title"):
		return
	_say("title again")
	await _wait(1.0)
	_tap(KEY_ENTER)
	if not await _choose("title", "quit"):
		return
	_doing = "quitting"
	_say("bye") # the last word: from here only the exit code can tell
	await _choose("confirm_quit", "leave")


## Rolls, turns and ollies. Whatever page comes up on the way (knocked down, lost focus) is answered with its marked choice.
func _skate(secs: float) -> bool:
	var me: Node3D = G.player
	var at := me.global_position
	var far := 0.0
	var frames := Engine.get_process_frames()
	var pages := 0
	var held := false
	var from := Time.get_ticks_msec()
	var beat := 0
	var seen := false
	while Time.get_ticks_msec() - from < secs * 1000.0:
		if _menus.page != "":
			pages += 1
			if held:
				_key(KEY_W, false)
				held = false
			await _wait(1.2)
			if _menus.page != "":
				_tap(KEY_ENTER)
			await _wait(0.4)
			continue
		if not seen and beat >= 3:
			seen = true
			if not await _picture("3_play"):
				return false
		if not held:
			_key(KEY_W, true)
			held = true
		beat += 1
		var turn: Key = KEY_A if beat % 4 < 2 else KEY_D
		_key(turn, true)
		await _wait(0.25)
		_key(turn, false)
		_key(KEY_SPACE, true)
		await _wait(0.2)
		_key(KEY_SPACE, false)
		await _wait(0.45)
		var step := me.global_position.distance_to(at)
		at = me.global_position
		far += step if step < 30.0 else 0.0 # a respawn is not skating
	_key(KEY_W, false)
	_say("skated %.0f m in %.0f s, %.0f fps, %d pages answered" % [far, secs, (Engine.get_process_frames() - frames) * 1000.0 / (Time.get_ticks_msec() - from), pages])
	if far < (0.5 if _slow else secs): # a metre a second is a very low bar: below it the keys do not reach him
		_fail("he hardly moved")
		return false
	if _menus.page != "":
		_tap(KEY_ENTER)
		await _wait(1.2)
	return true


## Walks the marker to the item with the arrow keys and presses Enter.
func _choose(page: String, id: String) -> bool:
	if not await _until(func() -> bool: return _menus.page == page, "page %s" % page):
		return false
	await _wait(0.8) # pages ignore keys for a moment after opening
	for i in 24:
		if _menus.selected_id() == id:
			_tap(KEY_ENTER)
			await _wait(0.3)
			return true
		_tap(KEY_DOWN)
		await _wait(0.12)
	_fail("no %s on page %s" % [id, page])
	return false


func _until(done: Callable, what: String, limit := STEP) -> bool:
	_doing = what
	var end := Time.get_ticks_msec() + int((maxf(limit, 180.0) if _slow else limit) * 1000.0)
	while not done.call():
		if Time.get_ticks_msec() > end:
			_fail("waited %.0f s" % limit)
			return false
		await get_tree().process_frame
	return true


func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout
	if _slow: # the menus count in game time, which stands nearly still at one frame a second
		for i in 4:
			await get_tree().process_frame


## False when the window shows nothing, or one flat colour.
func _picture(what: String, must := true) -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		_fail("no picture of %s" % what)
		return false
	if OS.has_environment("NG_SMOKE_SHOTS"):
		img.save_jpg(OS.get_environment("NG_SMOKE_SHOTS").path_join(what + ".jpg"), 0.92)
	img.convert(Image.FORMAT_RGB8)
	img.resize(96, 54, Image.INTERPOLATE_BILINEAR)
	var shades := {}
	var light := 0.0
	for y in 54:
		for x in 96:
			var c := img.get_pixel(x, y)
			light += c.get_luminance()
			shades[(int(c.r * 15.0) << 8) | (int(c.g * 15.0) << 4) | int(c.b * 15.0)] = true
	_say("picture %s: %d shades, brightness %.3f" % [what, shades.size(), light / (96.0 * 54.0)])
	if must and shades.size() < SHADES:
		_fail("nothing to see on %s" % what)
		return false
	return true


func _tap(code: Key) -> void:
	_key(code, true)
	_key.call_deferred(code, false)


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _say(what: String) -> void:
	printerr("SMOKE ", what) # not print(): a release build keeps those back until it ends, and a hang would hide them


func _fail(why: String) -> void:
	_say("STUCK at %s: %s (page '%s', state %s)" % [_doing, why, _menus.page if _menus else "-", G.state])
	get_tree().quit(3)
