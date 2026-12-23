class_name HotMoney
extends Node
## While Nova is after you every banked combo also fills a pot, faster with more stars and more Flow.
## Lose them and it is yours. Get dropped and it is gone.

const SHARE := 0.02 ## of the combo, per star
const CAP := 25000.0 ## one monster combo is not a pension

signal escaped(amount: int)

var pot := 0

func _ready() -> void:
	G.combo_banked.connect(_on_bank)
	G.heat_changed.connect(_on_heat)
	G.player_down.connect(lose)

func _on_bank(total: int, _line: String) -> void:
	var stars := int(G.heat)
	if stars < 1 or total < 500:
		return
	var flow: Variant = G.player.get("flow") if G.player else null
	pot += roundi(minf(total, CAP) * SHARE * stars * (1.0 + 0.25 * (int(flow) if flow != null else 0)))
	G.toast.emit("Hot money $%d. Lose Nova to keep it" % pot, "money")

func _on_heat(level: int) -> void:
	if level > 0 or pot <= 0:
		return
	if G.hp <= 0.0:
		lose()
		return
	var won := pot
	pot = 0
	G.add_money(won)
	G.toast.emit("Clean getaway  +$%d" % won, "money")
	escaped.emit(won)

## Dropped, failed or restarted: no getaway, no money.
func lose() -> void:
	if pot > 0:
		G.toast.emit("Nova took your hot money: $%d" % pot, "bad")
	pot = 0
