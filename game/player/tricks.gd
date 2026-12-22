class_name Tricks
extends Node
## Combo bookkeeping: line text, base points x multiplier, repetition decay, ground grace, banking.

const GRACE := 0.7
const REPEAT_DECAY := 0.75
const SPECIAL_PER_POINT := 1.0 / 5000.0
const SEP := " + "

var names: PackedStringArray = []
var values: PackedFloat32Array = []
var spin_bonus := 0
var grace := 0.0
var double := false ## Overclock: double points

var _repeats: Dictionary = {}
var _last_factor := 1.0
var _emit_t := 0.0
var _dirty := false


func active() -> bool:
	return not names.is_empty()


func multiplier() -> int:
	return maxi(1, names.size() + spin_bonus)


func base_points() -> int:
	var sum := 0.0
	for v in values:
		sum += v
	return roundi(sum)


func total() -> int:
	return base_points() * multiplier()


func line() -> String:
	return SEP.join(names)


## `fill` is false for special tricks, which spend the meter instead of refilling it.
func add(trick_name: String, points: int, fill: bool = true) -> void:
	var seen: int = _repeats.get(trick_name, 0)
	_repeats[trick_name] = seen + 1
	_last_factor = pow(REPEAT_DECAY, seen) * (2.0 if double else 1.0)
	var worth := points * _last_factor
	names.append(trick_name)
	values.append(worth)
	grace = GRACE
	if fill:
		_fill_special(worth)
	G.trick_landed.emit(trick_name, roundi(worth))
	_sfx("combo_tick", 1.0 + 0.05 * minf(names.size(), 12.0))
	_emit()


## Gap bonus helper.
func gap(gap_name: String, points: int) -> void:
	add(gap_name, points)


## Points that tick up while a grind, manual, grab, wallride or skitch is held (goes to the latest trick).
func accrue(points: float) -> void:
	if values.is_empty():
		return
	var worth := points * _last_factor
	values[values.size() - 1] += worth
	_fill_special(worth)
	_dirty = true


## Prefix the trick at `index` with the spin ("360 Kickflip"), or add a spin air on its own.
func spin(degrees: int, index: int) -> void:
	var steps := degrees / 180
	if index >= 0 and index < names.size():
		names[index] = "%d %s" % [degrees, names[index]]
		spin_bonus += steps
		_emit()
	else:
		add("%d Air" % degrees, 200 * steps)
		spin_bonus += steps - 1
		_emit()


func tick(delta: float, alive: bool) -> void:
	_emit_t -= delta
	if _dirty and _emit_t <= 0.0:
		_emit()
	if not active():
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
	G.add_money(sum / 100)
	_sfx("combo_big" if sum >= 10000 else "combo_bank", 1.0)
	return sum


func lose() -> void:
	if not active():
		return
	_clear()
	G.combo_lost.emit()


func _clear() -> void:
	names.clear()
	values.clear()
	_repeats.clear()
	spin_bonus = 0
	grace = 0.0
	_dirty = false


func _emit() -> void:
	_dirty = false
	_emit_t = 0.1
	G.combo_updated.emit(line(), base_points(), multiplier())


func _fill_special(points: float) -> void:
	var before := G.special
	G.add_special(points * SPECIAL_PER_POINT)
	if before < 0.9 and G.special >= 0.9:
		_sfx("special_ready", 1.0)


func _sfx(id: String, pitch: float) -> void:
	var s := get_node_or_null("/root/Sfx")
	if s and s.has_method("play"):
		s.call("play", id, 0.0, pitch)
