extends Control
## The real hero model posing beside a menu panel, wearing the chosen glow tint.

const Kit := preload("res://ui/ui_kit.gd")
const MODEL := "res://assets/models/hero.glb"

var tint := Color("19b5ff")

var _vp: SubViewport
var _hero: Node3D
var _rim := OmniLight3D.new()
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _build() -> void:
	if _vp or not ResourceLoader.exists(MODEL):
		return
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.size = Vector2i(size.max(Vector2(64, 64)))
	add_child(_vp)
	var cam := Camera3D.new()
	cam.fov = 32.0
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.6, 0.85)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	cam.environment = env
	cam.position = Vector3(0, 1.0, -3.7)
	cam.rotation = Vector3(0, PI, 0)
	_vp.add_child(cam)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28, 145, 0)
	key.light_energy = 1.4
	key.light_color = Color(1.0, 0.94, 0.88)
	_vp.add_child(key)
	_rim.position = Vector3(-1.1, 1.8, 0.9)
	_rim.light_energy = 5.0
	_rim.omni_range = 4.0
	_vp.add_child(_rim)
	_hero = load("res://player/humanoid.gd").call("create", "hero")
	_hero.rotation.y = 0.35
	_vp.add_child(_hero)


func tick(delta: float) -> void:
	_build()
	if _vp == null:
		return
	_t += delta
	var want := Vector2i(size.max(Vector2(64, 64)))
	if _vp.size != want:
		_vp.size = want
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_hero.rotation.y = 0.3 + sin(_t * 0.5) * 0.22
	_hero.call("set_glow", tint)
	_rim.light_color = tint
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
	var base := Vector2(size.x * 0.5, size.y * 0.905)
	draw_set_transform(base, 0.0, Vector2(1.0, 0.24))
	draw_circle(Vector2.ZERO, size.x * 0.36, Color(tint, 0.14))
	draw_arc(Vector2.ZERO, size.x * 0.36, 0, TAU, 48, Color(tint, 0.9), 4.0, true)
	draw_arc(Vector2.ZERO, size.x * 0.27, 0, TAU, 48, Color(tint, 0.35), 2.0, true)
	draw_set_transform(Vector2.ZERO)
	if _vp:
		draw_texture_rect(_vp.get_texture(), Rect2(Vector2.ZERO, size), false)
