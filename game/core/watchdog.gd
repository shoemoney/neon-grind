extends Node
## A loading page that never ends is the worst thing a player can meet, and then the main thread is stuck inside the engine:
## no script of ours runs there any more, nothing can be skipped. So this looks on from a thread of its own, and after a
## minute without a frame it says so in the log, for whoever is asked for help. It touches nothing. Starting the game again
## from here was tried and taken out: the engine keeps its own command line to itself, so his options would be lost.
## Gone as soon as the game can be played.

const SAY := 60 ## seconds without a frame

var _beat := 0
var _over := false
var _thread := Thread.new()


## Not for tests, films and machines without a screen.
static func wanted(tree: SceneTree) -> bool:
	return DisplayServer.get_name() != "headless" and Engine.get_write_movie_path() == "" and tree.get_script() == null


func _ready() -> void:
	name = "Watchdog"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_thread.start(_watch)


func _process(_delta: float) -> void:
	_beat += 1
	var main := get_tree().current_scene
	if main and main.get("ready_to_play") == true:
		queue_free()


func _exit_tree() -> void:
	_over = true
	if _thread.is_started():
		_thread.wait_to_finish()


## Counts its own steps, so a laptop that slept does not look like a game that hangs. As an error, because only those reach
## the log file at once, and a window that hangs is closed the hard way.
func _watch() -> void:
	var seen := -1
	var steps := 0
	while not _over:
		OS.delay_msec(100)
		if _beat != seen:
			seen = _beat
			steps = 0
			continue
		steps += 1
		if steps == SAY * 10:
			printerr("WATCHDOG: no frame for %d s while loading. If the window stays dead, close the game and start it again: what is built so far is kept." % SAY)
