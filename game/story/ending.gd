extends CanvasLayer
## Curtain call after Voss: a flight over the five districts as their lights turn blue, then one page that says
## what is still out there. Any button skips the flight after a second; the page ends with a choice, and "just skate"
## is always one of them.

signal closed(at: Vector3) ## where he wants to go next, Vector3.INF for nowhere

const Kit := preload("res://ui/ui_kit.gd")
const Secrets := preload("res://world/parks/secrets.gd") ## for the count
const SHOT := 3.6 ## seconds over each district
const SKIP_AFTER := 1.0

var picked := "" ## what the marker is called when he goes for a row that is no mission
var missions: Missions
var t := 0.0
var page := false
var rows: Array[Dictionary] = []
var pick := 0
var _canvas := Control.new()
var _seen := -1
var _was: Dictionary = {}


## {name, done, all, pos, note} for each thing left in the city. The emptiest one is recommended.
static func what_is_left(m: Missions) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var foreign := ""
	for d: String in G.DISTRICTS:
		if foreign == "" and not m.turf.owned(d):
			foreign = d
	out.append({"name": "Districts", "done": StreetJobs.districts_owned(), "all": G.DISTRICTS.size(), "note": "Bank combos and paint walls in %s" % foreign,
		"label": foreign, "pos": m.mark(Missions.DISTRICT_MARKS[foreign]) if foreign != "" else Vector3.INF})
	var lines := LegendLines.LINES.size()
	var open := range(lines).filter(func(i: int) -> bool: return LegendLines.best(i) <= 0)
	out.append({"name": "Legend Lines", "done": lines - open.size(), "all": lines, "note": "Next: %s" % (LegendLines.LINES[open[0]]["name"] if not open.is_empty() else ""),
		"pos": LegendLines.LINES[open[0]]["start"] if not open.is_empty() else Vector3.INF})
	var got: Dictionary = G.collectibles.get("secrets", {})
	# a secret stays one: a clue, and no marker
	out.append({"name": "Secrets", "done": got.size(), "all": Secrets.LIST.size(), "note": m.secret_rows()[0]["blurb"], "pos": Vector3.INF})
	var logos: Dictionary = G.collectibles.get("logos", {})
	var spots := m.logo_points()
	var spot := range(spots.size()).filter(func(i: int) -> bool: return not logos.has(str(i)))
	out.append({"name": "Diamond logos", "done": spots.size() - spot.size(), "all": spots.size(), "note": "$100 each, $5,000 for all of them",
		"label": "Diamond logo", "pos": spots[spot[0]] if not spot.is_empty() else Vector3.INF})
	var medals := 0
	var short := ""
	for row in m.list():
		medals += int(row["medals"])
		if short == "" and int(row["medals"]) < 3:
			short = row["id"]
	out.append({"name": "Mission medals", "done": medals, "all": m.list().size() * 3, "note": "Next: %s" % m._title(short),
		"pos": m.mark(MissionData.missions().filter(func(d: Dictionary) -> bool: return d["id"] == short)[0]["mark"]) if short != "" else Vector3.INF})
	return out


func begin(m: Missions) -> void:
	missions = m
	layer = 40
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_all)
	_canvas.gui_input.connect(_on_click)
	add_child(_canvas)
	for d: String in G.DISTRICTS:
		_was[d] = G.turf[d]


func _process(delta: float) -> void:
	if G.state != "play":
		return
	var combat := get_tree().get_first_node_in_group("combat")
	if combat:
		combat.set("_immune", 0.5) # nobody gets to hit him while he watches
	t += minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	if not page:
		var i := int(t / SHOT)
		if i >= G.DISTRICTS.size():
			_open_page()
		else:
			_fly(i, fmod(t, SHOT) / SHOT)
	_canvas.queue_redraw()


func _fly(i: int, k: float) -> void:
	var district: String = G.DISTRICTS[i]
	var at := missions.mark(Missions.DISTRICT_MARKS[district])
	if i != _seen:
		_seen = i
		if missions.turf.owned(district):
			missions.turf.party(at + Vector3.UP * 4.0, SHOT)
			missions.play_sfx("combo_big")
	if missions.turf.owned(district): # the others still wear Voss's colours, and the page says so
		missions.turf.show_beacon(district, smoothstep(0.15, 0.55, k))
	# the drain is a slot between buildings: look down its length
	var from := -PI * 0.5 - 0.17 if district == "The Cut" else 0.9 + i * 1.3
	var side := Vector3.RIGHT.rotated(Vector3.UP, from + k * 0.35)
	var rig := missions._rig()
	if rig:
		rig.call("cinematic", at + side * lerpf(46.0, 36.0, k) + Vector3.UP * lerpf(24.0, 17.0, k), at + Vector3.UP * 7.0, 0.5)


func _open_page() -> void:
	page = true
	t = 0.0
	rows = what_is_left(missions)
	pick = recommended(rows)
	rows.append({"name": "Just skate", "done": 0, "all": 0, "note": "The city is not going anywhere", "pos": Vector3.INF})


static func _all_mine(list: Array[Dictionary]) -> bool:
	return int(list[0]["done"]) >= int(list[0]["all"])


## The city is his only when all of it is.
static func headline(list: Array[Dictionary]) -> String:
	return "DALLAS IS YOURS" if _all_mine(list) else "VOSS IS OUT"


## The emptiest one that still has somewhere to go.
static func recommended(list: Array[Dictionary]) -> int:
	if int(list[0]["done"]) < int(list[0]["all"]):
		return 0 # the headline asks for them
	var best := list.size() - 1
	var least := INF
	for i in list.size():
		var share := float(list[i]["done"]) / maxf(1.0, float(list[i]["all"]))
		if (list[i]["pos"] as Vector3).is_finite() and share < least:
			least = share
			best = i
	return best


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) or not event.is_pressed() or event.is_echo() or G.state != "play":
		return
	if not page:
		if event is InputEventMouseButton:
			return # _on_click
		if t >= SKIP_AFTER:
			_open_page()
		get_viewport().set_input_as_handled()
		return
	var step := 0
	if event.is_action("ui_down") or event.is_action("back"):
		step = 1
	elif event.is_action("ui_up") or event.is_action("fwd"):
		step = -1
	if step != 0:
		pick = posmod(pick + step, rows.size())
		missions.play_sfx("ui_move")
	elif event.is_action("ui_accept") or event.is_action("ollie") or event.is_action("interact"):
		_choose(pick)
	elif event.is_action("ui_cancel") or event.is_action("pause"):
		_choose(rows.size() - 1)
	if not event is InputEventMouseButton:
		get_viewport().set_input_as_handled()


func _on_click(event: InputEvent) -> void:
	if event is InputEventMouseMotion and page:
		var over := _row_at((event as InputEventMouseMotion).position)
		if over >= 0:
			pick = over
	elif event is InputEventMouseButton and event.is_pressed() and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if page:
			var hit := _row_at((event as InputEventMouseButton).position)
			if hit >= 0:
				_choose(hit)
		elif t >= SKIP_AFTER:
			_open_page()


func _choose(i: int) -> void:
	if t < 0.4:
		return # the press that skipped the flight
	missions.play_sfx("ui_ok")
	picked = rows[i].get("label", "")
	closed.emit(rows[i]["pos"])
	queue_free()


func _exit_tree() -> void:
	for d: String in _was:
		missions.turf.show_beacon(d, -1.0)


func _rect(i: int) -> Rect2:
	return Rect2(120, 400 + i * 84, 980, 74)


func _row_at(p: Vector2) -> int:
	for i in rows.size():
		if _rect(i).has_point(p):
			return i
	return -1


func _draw_all() -> void:
	var s := _canvas.size
	if not page:
		_canvas.draw_rect(Rect2(0, 0, s.x, 96), Color.BLACK)
		_canvas.draw_rect(Rect2(0, s.y - 96, s.x, 96), Color.BLACK)
		var i := clampi(int(t / SHOT), 0, G.DISTRICTS.size() - 1)
		var k := fmod(t, SHOT) / SHOT
		var a := smoothstep(0.02, 0.14, k) * (1.0 - smoothstep(0.88, 1.0, k))
		Kit.text(_canvas, Vector2(120, s.y - 190), G.DISTRICTS[i].to_upper(), 92, Color(Kit.WHITE, a), Kit.WORDMARK)
		Kit.text(_canvas, Vector2(124, s.y - 142), "Yours" if missions.turf.owned(G.DISTRICTS[i]) else "Still up for grabs", 28, Color(Kit.SKY if missions.turf.owned(G.DISTRICTS[i]) else Kit.AMBER, a), Kit.BOLD)
		if t >= SKIP_AFTER:
			Kit.text(_canvas, Vector2(s.x - 120, s.y - 38), "Any button: skip", 24, Kit.DIM, Kit.BODY, 2)
		return
	_canvas.draw_rect(Rect2(Vector2.ZERO, s), Color(Kit.INK, 0.72 * smoothstep(0.0, 0.3, t)))
	Kit.text(_canvas, Vector2(120, 236), headline(rows), 104, Kit.WHITE, Kit.WORDMARK)
	Kit.text(_canvas, Vector2(124, 304), "Voss is out of business. This is what he left lying around." if _all_mine(rows) else "%d of %d districts are yours. Nobody is holding the rest." % [rows[0]["done"], rows[0]["all"]], 30, Kit.DIM, Kit.BODY)
	var best := recommended(rows)
	for i in rows.size():
		var row := rows[i]
		var r := _rect(i)
		var on := i == pick
		Kit.panel(_canvas, r, Color(Kit.BLUE_DEEP, 0.85) if on else Kit.GLASS, Kit.BLUE if on else Kit.EDGE)
		Kit.text(_canvas, r.position + Vector2(30, 47), row["name"], 32, Kit.WHITE, Kit.BOLD)
		if int(row["all"]) > 0:
			var full := int(row["done"]) >= int(row["all"])
			Kit.text(_canvas, r.position + Vector2(400, 47), "%d / %d" % [row["done"], row["all"]], 32, Kit.GOLD if full else Kit.SKY, Kit.NUM, 2)
			Kit.text(_canvas, r.position + Vector2(440, 46), "All done" if full else (("Take the rest" if i == 0 else "Start here") if i == best else ""), 24, Kit.GOLD if full else Kit.WHITE, Kit.BOLD)
		if on:
			Kit.text(_canvas, Vector2(1140, r.position.y + 46), row["note"] if not (int(row["all"]) > 0 and int(row["done"]) >= int(row["all"])) else "Nothing left to do here", 28, Kit.WHITE, Kit.BODY)
	Kit.text(_canvas, Vector2(120, 400 + rows.size() * 84 + 46), "Pick one and the marker takes you there", 24, Kit.DIM, Kit.BODY)
