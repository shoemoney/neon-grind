class_name Pacer
extends Node
## FRAME PACING. Between two pictures a game sleeps, and a processor that saves power then runs the next frame at a fraction
## of its speed: the same work took 7 ms or 25. STEADY waits awake instead, so one core stays quick and the pictures come
## evenly. It costs that core's idle time and power (jury/live.md has the numbers), so it runs only while he rides, in a
## window that has the focus, and SAVE POWER leaves the waiting to the engine and the driver as before.
## Sleeping first and waiting awake for the last 2 or 4 ms was measured too: hardly better than sleeping.
## No thread: nothing has to be stopped when the game ends.

const STEADY := 0
const SAVE_POWER := 1
const LIMITS: PackedInt32Array = [60, 120, 0] ## the choices of "frame_limit"; 0 is no limit
const ASK_AGAIN := 60000 ## ms between two looks at the plug
const SUPPLIES := "/sys/class/power_supply"

var on_battery := true ## until we know better: then nothing changes
var awake := false ## waiting awake right now
var _focus := true
var _due := 0 ## when the next frame may begin, in us
var _hz := 0.0
var _asked := -ASK_AGAIN
var _question: Dictionary = {} ## the running system tool that knows about the plug: pid and its output


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.get_name() == "headless" or Engine.get_write_movie_path() != "": # nobody is watching the clock
		set_process(false)
		return
	RenderingServer.frame_post_draw.connect(_wait)
	G.game_state_changed.connect(func(_s: String) -> void: _look())
	ask()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_focus = what == NOTIFICATION_APPLICATION_FOCUS_IN
		if is_node_ready():
			_look()


func _process(_delta: float) -> void:
	if awake and _due == 0:
		_due = Time.get_ticks_usec() # from the start of a frame: from the end of one, the engine's limiter would lag behind ours and sleep
	if not _question.is_empty() and not OS.is_process_running(_question.pid):
		var pipe: FileAccess = _question.stdio
		var said := pipe.get_buffer(4096).get_string_from_utf8()
		_question = {}
		_answer(says_battery(OS.get_name(), said))


## What the machine should have, unless he chose for himself.
func suits() -> int:
	return SAVE_POWER if on_battery else STEADY


## Look whether the machine runs on its battery. Linux says so in a file; elsewhere a tool of the system is asked, unseen,
## and the answer comes some frames later.
func ask() -> void:
	if not _question.is_empty() or Time.get_ticks_msec() - _asked < ASK_AGAIN:
		return
	_asked = Time.get_ticks_msec()
	match OS.get_name():
		"macOS":
			_question = OS.execute_with_pipe("/usr/bin/pmset", ["-g", "batt"], false)
		"Windows":
			_question = OS.execute_with_pipe("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", "'plug:' + (Get-CimInstance Win32_Battery).BatteryStatus"], false)
		"Linux":
			_answer(linux_on_battery())


static func linux_on_battery(at: String = SUPPLIES) -> bool:
	for name_ in DirAccess.get_directories_at(at) if DirAccess.dir_exists_absolute(at) else PackedStringArray():
		var dir := at.path_join(name_)
		if _word(dir, "type") == "Battery" and _word(dir, "scope") != "Device" and _word(dir, "status") == "Discharging": # "Device": a mouse or a pad
			return true
	return false


static func _word(dir: String, file: String) -> String:
	var f := FileAccess.open(dir.path_join(file), FileAccess.READ)
	return f.get_line().strip_edges() if f else ""


## No answer at all counts as a battery: then the game does what it always did.
static func says_battery(system: String, said: String) -> bool:
	if system == "macOS":
		return not said.contains("AC Power")
	return not said.contains("plug:") or said.get_slice("plug:", 1).strip_edges().begins_with("1") # 1 is discharging, nothing is no battery


func _answer(battery: bool) -> void:
	on_battery = battery
	if not G.settings.get("pacing_chosen", false):
		G.settings["pacing"] = suits()
	_look()


## Anything changed: the page, the focus, a setting, the plug.
func _look() -> void:
	var riding: bool = G.state == "play"
	if riding:
		ask()
		_hz = DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	awake = riding and _focus and int(G.settings.get("pacing", SAVE_POWER)) == STEADY
	_due = 0


static func limit(settings: Dictionary) -> int:
	return LIMITS[clampi(int(settings.get("frame_limit", LIMITS.size() - 1)), 0, LIMITS.size() - 1)]


## Microseconds from one frame to the next: the limit, or the screen when that is slower. 0: as fast as it goes.
static func period(fps: int, vsync: bool, hz: float) -> float:
	if vsync and hz > 1.0 and (fps == 0 or hz < fps * 0.99):
		return 1000000.0 / (hz * 1.001) # a hair ahead of the screen: the driver holds us back a moment, and no picture is ever missing
	return ceilf(1000000.0 / fps) if fps > 0 else 0.0


## Right after a picture is handed over. The engine's own limiter comes next and finds nothing left to wait for.
func _wait() -> void:
	if not awake or _due == 0:
		return
	var step := int(period(Engine.max_fps, DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED, _hz))
	if step == 0:
		return
	# after a slow frame the next may come early, but never two; a moment more than the engine allows itself, so it stays behind
	_due = maxi(_due + step, Time.get_ticks_usec() - step + 100)
	while Time.get_ticks_usec() < _due:
		pass
