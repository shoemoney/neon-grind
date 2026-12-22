extends Control
## Key art loading screen. progress >= 1 fades it out.

const Kit := preload("res://ui/ui_kit.gd")
const ART: Texture2D = preload("res://assets/tex/ui/keyart.jpg")
const LOGO: Texture2D = preload("res://assets/tex/ui/logo.png")
const FADE := 0.18

var target := 0.0
var shown := 0.0
var tip := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func show_progress(progress: float, text: String) -> void:
	if progress >= 1.0 and not visible:
		return
	if not visible:
		shown = 0.0
	target = clampf(progress, 0.0, 1.0)
	if not text.is_empty():
		tip = text
	if progress < 1.0:
		modulate.a = 1.0
		shown = target
		visible = true
	queue_redraw()


func _process(delta: float) -> void:
	if not visible or target < 1.0:
		return
	shown = 1.0
	modulate.a -= minf(delta, 0.05) / FADE
	if modulate.a <= 0.0:
		visible = false
	queue_redraw()


static func cover(ci: CanvasItem, tex: Texture2D, area: Vector2, tint: Color = Color.WHITE) -> void:
	var ts := tex.get_size()
	var k := maxf(area.x / ts.x, area.y / ts.y)
	var s := ts * k
	ci.draw_texture_rect(tex, Rect2((area - s) * Vector2(0.75, 0.3), s), false, tint)


func _draw() -> void:
	cover(self, ART, size)
	var h := size.y
	draw_polygon(PackedVector2Array([Vector2(0, h - 420), Vector2(size.x, h - 420), Vector2(size.x, h), Vector2(0, h)]), PackedColorArray([Color(0, 0.01, 0.03, 0), Color(0, 0.01, 0.03, 0), Color(0, 0.01, 0.03, 0.96), Color(0, 0.01, 0.03, 0.96)]))
	draw_texture_rect(LOGO, Rect2(96, 92, 150, 150), false)
	Kit.text(self, Vector2(96, 330), "SHOEMONEY", 84, Kit.WHITE, Kit.WORDMARK)
	Kit.text(self, Vector2(96, 410), "NEON GRIND", 72, Kit.BLUE, Kit.WORDMARK)
	Kit.text(self, Vector2(96, h - 142), "LOADING", 26, Kit.BLUE, Kit.NUM)
	Kit.text(self, Vector2(816, h - 142), "%d%%" % roundi(shown * 100), 34, Kit.WHITE, Kit.NUM, 2)
	Kit.bar(self, Rect2(96, h - 124, 720, 16), shown, Kit.BLUE, Color(1, 1, 1, 0.12), 12)
	Kit.text(self, Vector2(96, h - 66), tip, 26, Kit.WHITE, Kit.BODY)
