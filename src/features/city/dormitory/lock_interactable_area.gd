extends Interactable

var claimed = false
var door_open = false

@export var door : Node3D

func _ready():
	prompt = "Lock"


func get_prompt(player_id: int) -> String:
	if not claimed:
		return "Property not owned"
	elif player_id == door.owner_id:
		if door.locked:
			return "Unlock"
		else:
			return "Lock"
	elif door.locked and can_interact(player_id):
		return "Lockpick"
	return "..."


func can_interact(player_id: int) -> bool:
	if not claimed or door_open:
		return false
	if door.owner_id == player_id:
		return true
	var player := PlayerManager.get_player_node_by_id(player_id)
	return door.locked and player and player.has_item_of_type_equipped(&"lock_pick_set")


func set_open(is_open: bool) -> void:
	door_open = is_open

func claim():
	claimed = true
