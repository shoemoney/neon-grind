class_name Looks
extends RefCounted
## Colour sets for the jacket piping and the board. The first 21 come with reputation (StreetJobs.TINTS);
## these are earned, and split the two colours.

const EARNED: Array[Dictionary] = [
	{"id": "gold_lines", "name": "Gold Standard", "board": "#FFC93C", "suit": "#FFFFFF", "how": "clear all 12 Legend Lines"},
	{"id": "landlord", "name": "Landlord", "board": "#19B5FF", "suit": "#3CFFB4", "how": "own all five districts"},
	{"id": "regular", "name": "The Regular", "board": "#FF8A00", "suit": "#19B5FF", "how": "finish today's three, 3 days running"},
	{"id": "spotless", "name": "Spotless", "board": "#FFFFFF", "suit": "#FFFFFF", "how": "win all three medals on any 6 missions"},
	{"id": "getaway", "name": "Getaway", "board": "#57FF57", "suit": "#FFD23C", "how": "escape with $1,500 of hot money"},
	{"id": "secrets", "name": "Brass Star", "board": "#E8B84A", "suit": "#8A6CFF", "how": "find all 16 secrets"},
	{"id": "hostile", "name": "Hostile Takeover", "board": "#FF3355", "suit": "#FFC93C", "how": "beat Baron Voss"},
]

static func total() -> int:
	return StreetJobs.TINTS.size() + EARNED.size()

static func has(id: String) -> bool:
	return (G.collectibles.get("looks", {}) as Dictionary).has(id)

static func unlocked(index: int) -> bool:
	if index < StreetJobs.TINTS.size():
		return index >= 0 and index <= StreetJobs.rep()
	return index < total() and has(EARNED[index - StreetJobs.TINTS.size()]["id"])

static func board(index: int) -> Color:
	return Color(StreetJobs.TINTS[index]) if index < StreetJobs.TINTS.size() else Color(EARNED[index - StreetJobs.TINTS.size()]["board"])

static func suit(index: int) -> Color:
	return Color(StreetJobs.TINTS[index]) if index < StreetJobs.TINTS.size() else Color(EARNED[index - StreetJobs.TINTS.size()]["suit"])

## True the first time.
static func grant(id: String) -> bool:
	if has(id):
		return false
	var got: Dictionary = G.collectibles.get("looks", {})
	got[id] = true
	G.collectibles["looks"] = got
	for e in EARNED:
		if e["id"] == id:
			G.toast.emit("New look: %s. Wear it from the shop" % e["name"], "good")
	return true
