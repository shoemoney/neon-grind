extends SubViewport
## The very first thing on the card, before any loader thread runs. Not for looks: it keeps the world from going black.
## The first skin or bounced light a scene shows makes Godot 4.7 build one more group of every shader there is. When a
## loader thread makes a shader in that very moment, the group is made twice (godotengine/godot issue 126150, seen in
## 4.7.2). The shader then asks for resources nobody has, and a pass that begins with it loses its light and its camera:
## about one start in a hundred showed sky, rain and signs over a black city. Bounced light in an EMPTY world asks for
## that group while nobody else makes shaders. It is drawn in Main's first two steps; Preload.request() comes after them.

var _left := 3 ## frames


func _init() -> void:
	name = "Prime"
	size = Vector2i(128, 128)
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	process_mode = Node.PROCESS_MODE_ALWAYS
	var eye := Camera3D.new()
	eye.environment = Environment.new()
	eye.environment.sdfgi_enabled = true
	eye.environment.sdfgi_cascades = 1
	add_child(eye)


func _process(_delta: float) -> void:
	_left -= 1
	if _left <= 0:
		queue_free()
