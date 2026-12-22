extends RefCounted
## What money buys once the upgrades are in: boards, jacket prints and Shoe HQ in three stages.
## They show, they do nothing else. Owned things are in G.collectibles["goods"], worn ones in ["worn"].

## wheel, truck and grip are the colours of the parts; the underside is story/hustle_board_<id>.webp.
const BOARDS := [
	{"id": "lone_star", "name": "Lone Star", "desc": "Brass star, navy and cream.", "price": 3000, "wheel": "#F2E8CC", "truck": "#C9A24A", "grip": "#1E4A8C"},
	{"id": "rattler", "name": "Rattler", "desc": "Six feet of bad news.", "price": 4500, "wheel": "#F4F4F4", "truck": "#2A2E22", "grip": "#7ED81C"},
	{"id": "night_market", "name": "Night Market", "desc": "Neon Row after midnight.", "price": 6000, "wheel": "#FF8A2A", "truck": "#3A2A4A", "grip": "#B8277E"},
	{"id": "static", "name": "Dead Air", "desc": "It looks back.", "price": 7500, "wheel": "#12E6E6", "truck": "#E8ECF0", "grip": "#DDE6EA"},
	{"id": "hazard", "name": "Hazard Pay", "desc": "Wear a helmet. Or do not.", "price": 9000, "wheel": "#FFC400", "truck": "#1A1A1A", "grip": "#F2B200"},
	{"id": "longhorn", "name": "Chrome Longhorn", "desc": "Horns from nose to tail.", "price": 10500, "wheel": "#B26CFF", "truck": "#DCE4F0", "grip": "#6A2FD0"},
	{"id": "ransom", "name": "Baron's Ransom", "desc": "His jaw, under your feet.", "price": 12500, "wheel": "#E8B84A", "truck": "#E8B84A", "grip": "#C41622"},
	{"id": "gold", "name": "Solid Gold", "desc": "Because you can.", "price": 15000, "wheel": "#FFD766", "truck": "#FFC93C", "grip": "#E0A92E"},
]
const PRINTS := [
	{"id": "tusk", "name": "Tusk Hunter", "desc": "Across the back, for the gang to read.", "price": 5000, "color": "#FF2E88"},
	{"id": "storm", "name": "Storm Drain", "desc": "The day The Cut flooded.", "price": 5000, "color": "#19D8E6"},
	{"id": "viper", "name": "Two Vipers", "desc": "One for each fist.", "price": 6000, "color": "#B4F01E"},
	{"id": "star", "name": "Barbed Star", "desc": "Texas, the sharp kind.", "price": 7000, "color": "#FFC45A"},
	{"id": "crown", "name": "Paid", "desc": "For whoever is behind you.", "price": 9000, "color": "#C56CFF"},
]
const HQ := [
	{"name": "HQ: Lights On", "desc": "Strings of lamps and a lit front.", "price": 15000},
	{"name": "HQ: Roof Drop", "desc": "Two rails from the roof to the plaza, under a neon sign.", "price": 40000},
	{"name": "HQ: Trophy Wall", "desc": "Every medal on the front, two beams in the sky.", "price": 80000},
]

static func has(id: String) -> bool:
	return (G.collectibles.get("goods", {}) as Dictionary).has(id)

static func hq_stage() -> int:
	var n := 0
	while n < HQ.size() and has("hq_%d" % (n + 1)):
		n += 1
	return n

## The id worn as "board" or "jacket"; "" is what he came with.
static func worn(kind: String) -> String:
	return str((G.collectibles.get("worn", {}) as Dictionary).get(kind, ""))

static func find(id: String) -> Dictionary:
	for d: Dictionary in BOARDS + PRINTS:
		if d["id"] == id:
			return d
	return {}

static func kind_of(id: String) -> String:
	if id.begins_with("hq"):
		return "hq"
	return "board" if BOARDS.any(func(d: Dictionary) -> bool: return d["id"] == id) else "jacket"

static func texture(id: String) -> Texture2D:
	var path := "res://story/hustle_%s_%s.webp" % ["board" if kind_of(id) == "board" else "print", id]
	return load(path) if ResourceLoader.exists(path) else null

## What `id` costs now, or -1 when there is nothing left to pay.
static func price(id: String) -> int:
	if id == "hq":
		return int(HQ[hq_stage()]["price"]) if hq_stage() < HQ.size() else -1
	return -1 if has(id) or find(id).is_empty() else int(find(id)["price"])

## Buys it and puts it on.
static func buy(id: String) -> bool:
	var cost := price(id)
	if cost < 0 or G.money < cost:
		return false
	var got: Dictionary = G.collectibles.get("goods", {})
	got["hq_%d" % (hq_stage() + 1) if id == "hq" else id] = true
	G.collectibles["goods"] = got
	G.add_money(-cost)
	if id != "hq":
		_put_on(id, true)
	G.stat_changed.emit()
	G.save_game()
	return true

## Puts an owned thing on, or takes it off when he is wearing it.
static func wear(id: String) -> void:
	if not has(id) or kind_of(id) == "hq":
		return
	_put_on(id, worn(kind_of(id)) != id)
	G.stat_changed.emit()
	G.save_game()

static func _put_on(id: String, on: bool) -> void:
	var w: Dictionary = G.collectibles.get("worn", {})
	w[kind_of(id)] = id if on else ""
	G.collectibles["worn"] = w

## Rows for the shop, HQ with a picture of the stage he would get: boards, prints, then HQ as one row that moves on by stages.
static func rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in BOARDS + PRINTS:
		var id: String = d["id"]
		var kind := kind_of(id)
		out.append({"id": id, "kind": kind, "name": d["name"], "desc": d["desc"], "price": price(id), "owned": has(id), "worn": worn(kind) == id,
			"can_buy": price(id) >= 0 and G.money >= price(id), "color": Color(str(d.get("color", d.get("grip", "")))), "texture": texture(id)})
	var n := hq_stage()
	var next: Dictionary = HQ[mini(n, HQ.size() - 1)]
	out.append({"id": "hq", "kind": "hq", "name": next["name"], "desc": next["desc"], "price": price("hq"), "owned": n == HQ.size(), "worn": false,
		"can_buy": price("hq") >= 0 and G.money >= price("hq"), "color": Color("#19B5FF"), "texture": load("res://story/hustle_hq_%d.webp" % mini(n + 1, HQ.size())), "stage": n, "stages": HQ.size()})
	return out

## Everything on the shelf together.
static func total() -> int:
	var sum := 0
	for d: Dictionary in BOARDS + PRINTS + HQ:
		sum += int(d["price"])
	return sum
