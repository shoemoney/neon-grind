class_name Tricks
extends Node
## Combo bookkeeping: line text, base points x multiplier, repetition decay, ground grace, banking.

const GRACE := 0.7
## Worth of the 1st, 2nd, 3rd and every later use of the same trick in one combo.
const DECAY: PackedFloat32Array = [1.0, 0.6, 0.35, 0.15]
const MULT_USES := 2 ## a trick adds to the multiplier only this many times
const KNOCKOUT_MULT := 4 ## most a fight can add to the multiplier through knockouts
const SPECIAL_PER_POINT := 1.0 / 5000.0
const SEP := " + "

## One per trick in the live combo: {name, points (float), decay (0..1), special (bool), mult (bool)}.
var entries: Array[Dictionary] = []
var spin_bonus := 0
var knockouts := 0 ## counted toward the multiplier, up to KNOCKOUT_MULT
var grace := 0.0
var double := false ## Overclock: double points
var fed := 0.0 ## meter filled by tricks; Overclock reads and clears it
var combo_id := 0 ## changes every time a combo ends

var _repeats: Dictionary = {}
var _emit_t := 0.0
var _dirty := false


func active() -> bool:
	return not entries.is_empty()


func multiplier() -> int:
	var n := spin_bonus + knockouts
	for e in entries:
		if e.mult:
			n += 1
	return maxi(1, n)


func base_points() -> int:
	var sum := 0.0
	for e in entries:
		sum += float(e.points)
	return roundi(sum)


func total() -> int:
	return base_points() * multiplier()


func line() -> String:
	var names := PackedStringArray()
	for e in entries:
		names.append(e.name)
	return SEP.join(names)


## Returns the entry index. `fill` is false for special tricks, which spend the meter.
func add(trick_name: String, points: int, fill: bool = true, special: bool = false) -> int:
	var seen: int = _repeats.get(trick_name, 0)
	_repeats[trick_name] = seen + 1
	return _enter(trick_name, points, seen, true, fill, special)


func _enter(trick_name: String, points: int, seen: int, multiplies: bool, fill: bool = true, special: bool = false) -> int:
	var decay := DECAY[mini(seen, DECAY.size() - 1)]
	var worth := points * decay * (2.0 if double else 1.0)
	entries.append({"name": trick_name, "points": worth, "decay": decay, "special": special or not fill, "mult": multiplies and seen < MULT_USES})
	grace = GRACE
	if fill:
		_fill_special(worth)
	G.trick_landed.emit(trick_name, roundi(worth))
	_sfx("combo_tick", 1.0 + 0.05 * minf(entries.size(), 12.0))
	_emit()
	return entries.size() - 1


## A blow (ai/combat.gd). It decays and multiplies by `type` ("light", "heavy", "air"...), so new names for
## the same swing earn nothing extra. With no type it is a flourish: points, never multiplier.
func strike(trick_name: String, points: int, type: String = "") -> int:
	var key := "strike:" + (type if type != "" else trick_name)
	var seen: int = _repeats.get(key, 0)
	_repeats[key] = seen + 1
	return _enter(trick_name, points, seen, type != "")


func knockout() -> void:
	knockouts = mini(KNOCKOUT_MULT, knockouts + 1)


## Gap bonus helper.
func gap(gap_name: String, points: int) -> void:
	add(gap_name, points)


## Points that tick up while a grind, manual, grab, wallride or skitch is held. -1 is the latest trick.
func accrue(points: float, index: int = -1) -> void:
	if entries.is_empty():
		return
	var e := entries[index if index >= 0 and index < entries.size() else entries.size() - 1]
	var worth := points * float(e.decay) * (2.0 if double else 1.0)
	e.points += worth
	_fill_special(worth)
	_dirty = true


## A sketchy landing halves everything from `from` on.
func halve(from: int) -> void:
	for i in range(maxi(0, from), entries.size()):
		entries[i].points *= 0.5
	_emit()


## Prefix the trick at `index` with the spin ("360 Kickflip"), or add a spin air on its own.
func spin(degrees: int, index: int) -> void:
	var steps := degrees / 180
	if index >= 0 and index < entries.size():
		entries[index].name = "%d %s" % [degrees, entries[index].name]
		spin_bonus += steps
	else:
		add("%d Air" % degrees, 200 * steps)
		spin_bonus += steps - 1
	_emit()


func tick(delta: float, alive: bool) -> void:
	_emit_t -= delta
	if _dirty and _emit_t <= 0.0:
		_emit()
	if not active():
		knockouts = 0
		return
	if alive:
		grace = GRACE
		return
	grace -= delta
	if grace <= 0.0:
		bank()


func bank() -> int:
	if not active():
		return 0
	var sum := total()
	var text := line()
	_clear()
	G.bank(sum, text)
	G.add_money(G.combo_cash(sum))
	_sfx("combo_big" if sum >= 10000 else "combo_bank", 1.0)
	return sum


func lose() -> void:
	if not active():
		return
	_clear()
	G.combo_lost.emit()


func _clear() -> void:
	entries.clear()
	_repeats.clear()
	combo_id += 1
	spin_bonus = 0
	knockouts = 0
	grace = 0.0
	_dirty = false


func _emit() -> void:
	_dirty = false
	_emit_t = 0.1
	G.combo_updated.emit(line(), base_points(), multiplier())


func _fill_special(points: float) -> void:
	var before := G.special
	G.add_special(points * SPECIAL_PER_POINT)
	fed += G.special - before
	if before < 0.9 and G.special >= 0.9:
		_sfx("special_ready", 1.0)


func _sfx(id: String, pitch: float) -> void:
	var s := get_node_or_null("/root/Sfx")
	if s and s.has_method("play"):
		s.call("play", id, 0.0, pitch)
