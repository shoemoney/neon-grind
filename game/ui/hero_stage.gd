extends Control
## The real hero model posing beside a menu panel, wearing the chosen glow tint.

const Kit := preload("res://ui/ui_kit.gd")
const MODEL := "res://assets/models/hero.glb"

var tint := Color("19b5ff")
var board := Color.WHITE ## the other half of the look: deck and floor ring

const Wear := preload("res://story/hustle_wear.gd")

var deck := "" ## board from the shop, "" is his own
var jacket := "" ## print on his back
var pose := "" ## "board" holds the board up, "jacket" turns him round
var close := false ## head and jacket fill the frame
var _cam: Camera3D

var _board: Node3D
var _on: Array = []
var _turn := 0.0
var _vp: SubViewport
var _hero: Node3D
var _rim: OmniLight3D
var _t := 0.0
var _seen: Array = [] ## what he wore and held a moment ago


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _build() -> void:
	if _vp or not ResourceLoader.exists(MODEL):
		return
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.size = _pixels()
	_vp.scaling_3d_scale = 2.0
	add_child(_vp)
	var cam := Camera3D.new()
	_cam = cam
	cam.fov = 32.0
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.56, 0.6, 0.8)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	cam.environment = env
	cam.position = Vector3(0, 1.0, -3.7)
	cam.rotation = Vector3(0, PI, 0)
	_vp.add_child(cam)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28, 145, 0)
	key.light_energy = 1.3
	key.light_color = Color(1.0, 0.92, 0.86) # only a little warm: any warmer and his black leather goes brown
	key.light_specular = 0.4 # at full it lay as one white sheet over scalp and cheek
	_vp.add_child(key)
	_rim = OmniLight3D.new()
	_rim.position = Vector3(-1.1, 1.8, 0.9)
	_rim.light_energy = 5.0
	_rim.omni_range = 4.0
	_rim.light_specular = 0.2 # any more glazes the eye on that side cyan
	_vp.add_child(_rim)
	_hero = load("res://player/humanoid.gd").call("create", "hero")
	_hero.rotation.y = 0.35
	_vp.add_child(_hero)
	load("res://player/rider_visual.gd").call("dress", _hero) # the skin and leather he wears in the city
	HeroBody.fair(_hero, HeroBody.SHOP)
	_board = Board.new()
	_vp.add_child(_board)


## As many pixels as he covers on the screen. The scene in it is drawn at twice that and averaged by the engine: smooth
## edges without a set of MSAA shaders used nowhere else. Done here at the end instead, half the page positions miss
## the grid and his outline turns to steps.
func _pixels() -> Vector2i:
	return Vector2i((size.max(Vector2(64, 64)) * get_viewport().get_final_transform().get_scale()).round())


func tick(delta: float) -> void:
	_build()
	if _vp == null:
		return
	_t += delta
	_cam.position = _cam.position.lerp(Vector3(0, 1.36, -2.35) if close and pose != "board" else Vector3(0, 1.0, -3.7), 1.0 - exp(-9.0 * delta) if delta > 0.0 else 1.0)
	var want := _pixels()
	if _vp.size != want:
		_vp.size = want
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_turn = lerpf(_turn, 1.0 if pose == "jacket" else 0.0, 1.0 - exp(-7.0 * delta))
	_hero.rotation.y = 0.3 + sin(_t * 0.5) * 0.22 + _turn * PI
	if _on != [deck, jacket]:
		_on = [deck, jacket]
		Wear.dress_board(_board, deck)
		Wear.dress_back(_hero, jacket)
	_board.call("set_glow", board)
	_board.visible = pose == "board"
	# nose up in front of him, art to the camera, rocking a little
	_board.transform = Transform3D(Basis(Vector3.UP, 0.12 * sin(_t * 0.9)) * Basis(Vector3.BACK, PI) * Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3.ONE * 1.5), Vector3(0.0, 0.82, -0.75))
	_hero.call("set_glow", tint)
	var face: Face = _hero.get("face")
	if face:
		face.feel("sure")
		face.present(_cam.global_position, false) # alive as on the title; the shop's own skin gain stays
		var seen := [tint, board, deck, jacket, pose]
		if seen != _seen:
			if not _seen.is_empty():
				face.glance("board" if pose == "board" else "chest", 1.0)
			_seen = seen
	_rim.light_color = board
	queue_redraw()


## Builds the stage and draws it once, so the first page that shows him does not stall.
func warm() -> void:
	if size.x < 64.0:
		size = Vector2(440, 840)
	tick(0.0)
	if _vp == null:
		return
	for i in 2:
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await get_tree().process_frame
	idle()


func idle() -> void:
	if _vp:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _draw() -> void:
	if close and pose != "board": # no feet, no floor to stand them on
		if _vp:
			# down to the belt he is solid, from there he melts into the page: a cut would show as an edge
			var belt := 0.74
			draw_texture_rect_region(_vp.get_texture(), Rect2(0, 0, size.x, size.y * belt), Rect2(0, 0, _vp.size.x, _vp.size.y * belt))
			draw_polygon([Vector2(0, size.y * belt), Vector2(size.x, size.y * belt), size, Vector2(0, size.y)],
				[Color.WHITE, Color.WHITE, Color(1, 1, 1, 0), Color(1, 1, 1, 0)], [Vector2(0, belt), Vector2(1, belt), Vector2.ONE, Vector2(0, 1)], _vp.get_texture())
		return
	var base := Vector2(size.x * 0.5, size.y * 0.905)
	draw_set_transform(base, 0.0, Vector2(1.0, 0.24))
	draw_circle(Vector2.ZERO, size.x * 0.36, Color(board, 0.14))
	draw_arc(Vector2.ZERO, size.x * 0.36, 0, TAU, 48, Color(board, 0.9), 4.0, true)
	draw_arc(Vector2.ZERO, size.x * 0.27, 0, TAU, 48, Color(board, 0.35), 2.0, true)
	draw_set_transform(Vector2.ZERO)
	if _vp:
		draw_texture_rect(_vp.get_texture(), Rect2(Vector2.ZERO, size), false)
