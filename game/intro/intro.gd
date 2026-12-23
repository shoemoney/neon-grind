class_name Intro
extends "res://intro/cut_flare.gd"
## The opening film the game plays. There are three cuts, and the line above is the switch between them:
##   res://intro/cut_skate.gd   he skates from the first frame, 35 s
##   res://intro/cut_flare.gd   the same film with more light and one long jump, 38 s
##   res://intro/cut_story.gd   Dallas, Voss and the Razorbacks first, 47 s
## NG_INTRO=skate, flare or story in the environment shows that one instead, whatever the line above says.
## How to use it, and the machine behind them: intro/film.gd. All are tested by tests/test_intro.gd, whichever plays.

var _instead: Node ## the film the environment asked for; it plays next to this one, which stays dark


## The cut the environment asks for, or "" for the one above.
static func asked() -> String:
	var path := "res://intro/cut_%s.gd" % OS.get_environment("NG_INTRO")
	return path if OS.has_environment("NG_INTRO") and ResourceLoader.exists(path) else ""


func play() -> void:
	var path := asked()
	if path == "" or not is_inside_tree() or path == (get_script() as GDScript).get_base_script().resource_path:
		await super()
		return
	_instead = (load(path) as GDScript).new()
	get_parent().add_child(_instead)
	_instead.connect("finished", func() -> void:
		finished.emit()
		queue_free())
	_instead.call("play")
	await finished


func skip() -> void:
	if is_instance_valid(_instead):
		_instead.call("skip")
	else:
		super()


func _exit_tree() -> void:
	super()
	if is_instance_valid(_instead) and _instead.get("playing"):
		_instead.queue_free()
