extends Node
## macOS draws nothing into a window that is wholly covered, and the movie writer then records the last picture again and
## again. On a shared machine another film's window can lie over ours: draw the frame ourselves then. Film scripts add this.


func _init() -> void:
	process_priority = 100000
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if not DisplayServer.window_can_draw():
		RenderingServer.force_draw(false, delta)
