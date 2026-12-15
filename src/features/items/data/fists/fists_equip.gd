class_name FistsEquip
extends MeleeEquip
## LMB alternates jabs. RMB uses both hands without advancing the jab combo.

## Matches the attacks array in fists_equip.tscn.
enum Attack { LEFT, RIGHT, SHOVE }

var _next_punch := Attack.LEFT


func _pick_attack_index() -> int:
	var punch := _next_punch
	_next_punch = Attack.RIGHT if punch == Attack.LEFT else Attack.LEFT
	return punch


func _request_secondary() -> void:
	try_attack(Attack.SHOVE)
