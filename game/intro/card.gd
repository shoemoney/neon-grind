extends Control
## The company card, over the first seconds of Dallas. The city comes up through the letters, the letters catch,
## hold, and go out with the thunder, and the city is what is left.

const Kit := preload("res://ui/ui_kit.gd")
const LOGO: Texture2D = preload("res://assets/tex/logo.png")
const GLASS: Shader = preload("res://intro/card.gdshader")
const WORDS: PackedStringArray = ["A ShoeMoney ", "BIG AI", " Production"] ## exact, all three together
const BLACK := 0.2 ## seconds of nothing at the start
const OUT := 0.45 ## seconds the lights take to go
## When the sign gives and when it takes: [seconds, light].
const FLICKER: Array = [[0.0, 0.0], [0.5, 0.35], [0.94, 0.12], [0.97, 1.0], [1.04, 0.3], [1.1, 1.0], [1.7, 0.9], [1.74, 0.5], [1.79, 1.0]]

var t := 0.0
var gone := -1.0 ## seconds since the power went, below 0 not yet
var behind: CanvasItem ## the loading picture may still be fading out down there: black until it is gone
var _open := 0.0
var hold := 1.0 ## how far the picture is held down behind the sign
var logo_at := 0.4 ## share of the height, middle of the diamond
var logo_size := 0.44
var calm := false ## reduced flashes: it fades up and down instead
var _sign := SubViewport.new()
var _paint := Control.new()
var _glass := ColorRect.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sign.transparent_bg = true
	_sign.disable_3d = true
	_sign.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	add_child(_sign)
	_paint.draw.connect(_draw_sign)
	_sign.add_child(_paint)
	var mat := ShaderMaterial.new()
	mat.shader = GLASS
	mat.set_shader_parameter("sign_tex", _sign.get_texture())
	_glass.material = mat
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_glass)


## The power goes.
func out() -> void:
	gone = 0.0


func light() -> float:
	if gone >= 0.0:
		return 1.0 - smoothstep(0.0, OUT, gone) if calm else (1.5 if gone < 0.05 else 0.35 * (1.0 - smoothstep(0.05, OUT * 0.6, gone)))
	if calm:
		return smoothstep(0.3, 1.8, t)
	var lit := 0.0
	for key: Array in FLICKER:
		if t >= float(key[0]):
			lit = key[1]
	return lit


func advance(dt: float) -> void:
	t += dt
	if gone >= 0.0:
		gone += dt
	if t < BLACK:
		_open = 0.0
	elif behind == null or not is_instance_valid(behind) or not behind.is_visible_in_tree() or t > 2.0:
		_open = minf(1.0, _open + dt / 0.9)
	visible = gone < OUT
	_sign.size = Vector2i(maxi(2, int(size.x)), maxi(2, int(size.y)))
	_paint.size = size
	var mat := _glass.material as ShaderMaterial
	mat.set_shader_parameter("power", light())
	mat.set_shader_parameter("veil", hold * (1.0 if gone < 0.0 else 1.0 - smoothstep(0.0, OUT, gone)))
	mat.set_shader_parameter("open", smoothstep(0.0, 1.0, _open) if gone < 0.0 else 1.0)
	mat.set_shader_parameter("fill", smoothstep(1.0, 2.2, t))
	mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	_paint.queue_redraw()


func _draw_sign() -> void:
	var w := _paint.size.x
	var h := _paint.size.y
	var creep := 1.0 + 0.008 * t
	var c := Vector2(w * 0.5, h * logo_at)
	var s := h * logo_size * creep
	_paint.draw_texture_rect(LOGO, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false)
	var fs := int(h * 0.066 * creep)
	var full := Kit.BOLD.get_string_size("".join(WORDS), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := Vector2(c.x - full * 0.5, h * 0.735)
	for i in 3:
		_paint.draw_string(Kit.BOLD, at, WORDS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("19b5ff") if i == 1 else Color("f4f9ff"))
		at.x += Kit.BOLD.get_string_size(WORDS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
