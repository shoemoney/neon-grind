extends Control
## Key art loading screen. progress >= 1 fades it out.

const Kit := preload("res://ui/ui_kit.gd")
const ART: Texture2D = preload("res://assets/tex/ui/keyart.jpg")
const LOGO: Texture2D = preload("res://assets/tex/ui/logo.png")
const FADE := 0.18
const HOLD := 1.0 ## seconds ESC or (B) is held to give up
const SHOW_LEFT := 6.0 ## seconds before a guess at the time left is worth anything
const HOW: PackedStringArray = ["SPACE: hold to crouch, let go to pop the ollie", "J flips the board, K grabs it: hold a direction to choose the trick",
	"L on a rail or ledge grinds it. Steer against the tilt", "A manual between two tricks keeps the line alive", "The same trick again pays less: mix them",
	"Grind a red wall tag away and the block turns blue", "Gold flash: parry. Red floor: move", "A full meter is one Overclock. Save it for the big line"]
const EVERY := 4.5 ## seconds a line of the above stays

signal quit_asked

var target := 0.0
var shown := 0.0
var tip := ""
var left := 0.0 ## seconds still to wait, as far as the pace so far tells; 0: not said
var _began := 0
var _held := 0.0
var _closing := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func show_progress(progress: float, text: String) -> void:
	if progress >= 1.0 and not visible:
		return
	if not visible or _began == 0:
		shown = 0.0
		left = 0.0
		_began = Time.get_ticks_msec()
	target = clampf(progress, 0.0, 1.0)
	if not text.is_empty():
		tip = text
	if progress < 1.0:
		modulate.a = 1.0
		shown = target
		visible = true
	queue_redraw()


## The window's cross or a held key: the last picture says what is going on.
func closing() -> void:
	_closing = true
	tip = "Saved. Closing..."
	queue_redraw()


## "about 15 s left", in steps of five so it does not flicker; a guess from the pace so far, and only once there is one.
static func guess(elapsed: float, progress: float, was: float) -> float:
	if elapsed < SHOW_LEFT or progress < 0.1 or progress >= 0.99:
		return 0.0
	var now := elapsed * (1.0 - progress) / progress
	return now if was <= 0.0 else lerpf(was, now, 0.05)


static func said(seconds: float) -> String:
	return "" if seconds <= 0.0 else "about %d s left" % (maxi(1, roundi(seconds / 5.0)) * 5)


func _process(delta: float) -> void:
	if not visible:
		return
	if target < 1.0:
		left = guess((Time.get_ticks_msec() - _began) / 1000.0, shown, left)
		var held := Input.is_physical_key_pressed(KEY_ESCAPE) or Input.is_joy_button_pressed(0, JOY_BUTTON_B)
		_held = _held + minf(delta, 0.1) if held else 0.0
		if _held >= HOLD and not _closing:
			quit_asked.emit()
		queue_redraw() # something always moves
		return
	shown = 1.0
	modulate.a -= minf(delta, 0.05) / FADE
	if modulate.a <= 0.0:
		visible = false
	queue_redraw()


static func cover(ci: CanvasItem, tex: Texture2D, area: Vector2, tint: Color = Color.WHITE, zoom := 1.0) -> void:
	var ts := tex.get_size()
	var k := maxf(area.x / ts.x, area.y / ts.y) * zoom
	var s := ts * k
	ci.draw_texture_rect(tex, Rect2((area - s) * Vector2(0.75, 0.3), s), false, tint)


func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	cover(self, ART, size, Color.WHITE, 1.05 + 0.04 * sin(t * 0.21)) # the city comes closer and goes again
	var h := size.y
	draw_polygon(PackedVector2Array([Vector2(0, h - 420), Vector2(size.x, h - 420), Vector2(size.x, h), Vector2(0, h)]), PackedColorArray([Color(0, 0.01, 0.03, 0), Color(0, 0.01, 0.03, 0), Color(0, 0.01, 0.03, 0.96), Color(0, 0.01, 0.03, 0.96)]))
	draw_texture_rect(LOGO, Rect2(96, 92, 150, 150), false)
	Kit.text(self, Vector2(96, 330), "SHOEMONEY", 84, Kit.WHITE, Kit.WORDMARK)
	Kit.text(self, Vector2(96, 410), "NEON GRIND", 72, Kit.BLUE, Kit.WORDMARK)
	Kit.text(self, Vector2(96, h - 142), "LOADING", 26, Kit.BLUE, Kit.NUM)
	Kit.text(self, Vector2(816, h - 142), "%d%%" % roundi(shown * 100), 34, Kit.WHITE, Kit.NUM, 2)
	Kit.bar(self, Rect2(96, h - 124, 720, 16), shown, Kit.BLUE, Color(1, 1, 1, 0.12), 12)
	# a light that runs along the bar: the eye sees the game is alive between two steps of it
	var run := fposmod(t * 0.55, 1.0)
	draw_rect(Rect2(96 + 690.0 * run, h - 124, 30, 16), Color(1, 1, 1, 0.22 * sin(run * PI)))
	Kit.text(self, Vector2(96, h - 66), tip, 26, Kit.WHITE, Kit.BODY)
	Kit.text(self, Vector2(690, h - 142), said(left), 24, Kit.SKY, Kit.BODY, 2)
	if target < 1.0 and (Time.get_ticks_msec() - _began) / 1000.0 > 2.0:
		var n := int(t / EVERY)
		var a := clampf(minf(fposmod(t, EVERY), EVERY - fposmod(t, EVERY)) / 0.4, 0.0, 1.0)
		Kit.text(self, Vector2(size.x - 96, h - 66), HOW[n % HOW.size()], 26, Color(Kit.WHITE, a), Kit.BODY, 2)
		Kit.text(self, Vector2(size.x - 96, h - 110), "HOW TO RIDE", 22, Color(Kit.BLUE, a), Kit.NUM, 2)
		Kit.text(self, Vector2(size.x - 96, 70), "Hold ESC or (B) to quit" if _held <= 0.0 else "Keep holding to quit", 22, Kit.SKY, Kit.BODY, 2)
