extends "res://tests/play.gd"
## The film bot again, with every word the HUD and the menus draw written down: no two that can be seen may lie on
## each other. Headless, about two minutes of play (test_ui runs it). OVERLAP_SHOW=1 lists every pair.
##   godot --headless --fixed-fps 120 --path . --script res://tests/play_overlap.gd

const EVERY_N := 6 ## frames between looks; every frame while a page is changing
const SEEN := 0.16 ## fainter than this is not there to be read

var ink: GDScript
var pairs := {} ## "a|b" -> {n, scene, a, b, ra, rb}
var scene_now := ""
var drawn := {} ## ci -> the words on it
var looks := 0
var words := 0
var played := 0.0 ## frames
var _since := 0
var _page := ""
var _hot := 0


func _run() -> void:
	ink = load("res://ui/ui_kit.gd")
	ink.set("probe", {})
	var sizes := OS.get_environment("SIZE").split("x")
	if sizes.size() == 2:
		root.size = Vector2i(int(sizes[0]), int(sizes[1]))
	process_frame.connect(_look)
	await super()


func _scene(name: String, c: Dictionary) -> void:
	scene_now = name
	await super(name, c)


func _finalize() -> void:
	var list: Array = pairs.values()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.n > b.n)
	for p: Dictionary in list.slice(0, 400 if OS.has_environment("OVERLAP_SHOW") else 8):
		print("OVERLAP %4d x  [%s]  \"%s\" %s  over  \"%s\" %s  %s" % [p.n, p.scene, p.a, str(p.ra), p.b, str(p.rb), p.at])
	print("LOOKED %d times at %d words over %.0f s of play" % [looks, words, played / 60.0])
	if list.is_empty() and looks > 500 and words > 5000:
		print("OVERLAP none")


func _items(n: Node, into: Array[CanvasItem]) -> void:
	if n is CanvasItem:
		into.append(n)
	for c in n.get_children(true):
		_items(c, into)


func _layers() -> Array[CanvasItem]:
	var all: Array[CanvasItem] = []
	for which: String in ["hud", "menus"]:
		var layer: Node = main.get(which) if main else null
		if layer:
			_items(layer, all)
	return all


## Each item's words are kept from one drawing to the next, as the screen keeps them: `draw` comes after the drawing.
func _commit(c: CanvasItem) -> void:
	var probe: Dictionary = ink.get("probe")
	var id := c.get_instance_id()
	drawn[id] = probe.get(id, [])
	probe.erase(id)


func _look() -> void:
	if main == null or not is_instance_valid(main) or main.get("menus") == null:
		return
	if driving:
		played += 1.0
	for c in _layers():
		if not c.has_meta(&"inked"):
			c.set_meta(&"inked", true)
			c.draw.connect(_commit.bind(c))
			(ink.get("probe") as Dictionary).erase(c.get_instance_id())
			c.queue_redraw()
	var page: String = str(main.get("menus").get("page")) + str(main.get("menus").call("tab_index"))
	if page != _page:
		_page = page
		_hot = 40
	_hot -= 1
	_since += 1
	if _since < EVERY_N and _hot <= 0:
		return
	_since = 0
	_read()


## How strongly an item's ink reaches the screen.
func _strength(c: CanvasItem) -> float:
	var a := c.self_modulate.a
	var n: Node = c
	while n:
		if n is CanvasItem:
			if not (n as CanvasItem).visible:
				return 0.0
			a *= (n as CanvasItem).modulate.a
			if n is CanvasGroup:
				a *= (n as CanvasGroup).self_modulate.a
		elif n is CanvasLayer and not (n as CanvasLayer).visible:
			return 0.0
		n = n.get_parent()
	return a


func _read() -> void:
	var seen: Array = []
	var view: Object = main.get("menus").get("view")
	for c in _layers():
		if not drawn.has(c.get_instance_id()):
			continue
		var k := _strength(c)
		var to := c.get_global_transform()
		var clip := Rect2(Vector2.ZERO, (c as Control).size) if c is Control and (c as Control).clip_contents else Rect2()
		if c == view.get("_ghost") and (view.get("ghost_clip") as Rect2).has_area():
			clip = view.get("ghost_clip")
		for e: Array in drawn[c.get_instance_id()]:
			if k * float(e[1]) < SEEN:
				continue
			var r: Rect2 = e[0]
			if clip.has_area() and not clip.intersects(r):
				continue
			seen.append([to * r, str(e[2]), c.get_instance_id()])
	looks += 1
	words += seen.size()
	seen.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Rect2).position.y < (b[0] as Rect2).position.y)
	for i in seen.size():
		var a: Rect2 = (seen[i][0] as Rect2).grow(-1.5)
		for j in range(i + 1, seen.size()):
			var b: Rect2 = (seen[j][0] as Rect2).grow(-1.5)
			if b.position.y >= a.end.y:
				break
			if not a.intersects(b):
				continue
			var cut := a.intersection(b)
			if cut.size.x < 2.0 or cut.size.y < 3.0:
				continue
			var key := "%s|%s" % [_plain(seen[i][1]), _plain(seen[j][1])]
			if not pairs.has(key):
				pairs[key] = {"n": 0, "scene": scene_now, "a": seen[i][1], "b": seen[j][1], "ra": Rect2i(a), "rb": Rect2i(b), "at": "page=%s hud=%.2f mark=%.2f t=%d" % [main.get("menus").get("page"), main.get("hud").get("root").modulate.a, main.get("menus").get("view").get("_mark_a"), Engine.get_process_frames()]}
			pairs[key].n += 1


## Numbers count up: "+$300" and "+$500" are one finding.
func _plain(s: String) -> String:
	var out := ""
	for ch in s:
		if not (ch >= "0" and ch <= "9"):
			out += ch
	return out
