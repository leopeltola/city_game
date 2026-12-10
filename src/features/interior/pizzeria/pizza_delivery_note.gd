class_name PizzaDeliveryNote
extends Interactable

signal claim_requested(slot: int, order_id: int, box_id: int)

var slot: int
var order_id: int
var destination: StringName
var reward: int

@onready var _note: Note = %Note


func _ready() -> void:
	_note.show_delivery(destination, reward)


func get_prompt(player_id: int) -> String:
	var order := "%s · €%d" % [String(destination).capitalize(), reward]
	var player := PlayerManager.get_player_node_by_id(player_id)
	if get_claimable_box_id(player) != -1:
		return "Attach order for %s" % order
	if player != null and player.has_item_of_type_equipped(&"pizza_box"):
		var box_id := player.get_equipped_item().item_id
		var assigned: StringName = ItemManager.get_item_data(box_id, &"location", &"")
		if assigned != &"":
			return "This box is for %s" % String(assigned).capitalize()
	return "%s · Hold a boxed pizza" % order


func can_interact(player_id: int) -> bool:
	return active and get_claimable_box_id(PlayerManager.get_player_node_by_id(player_id)) != -1


func interact(player_id: int) -> void:
	var box_id := get_claimable_box_id(PlayerManager.get_player_node_by_id(player_id))
	if active and box_id != -1:
		claim_requested.emit(slot, order_id, box_id)


func get_claimable_box_id(player: Player) -> int:
	if player == null or not player.has_item_of_type_equipped(&"pizza_box"):
		return -1
	var box_id := player.get_equipped_item().item_id
	if ItemManager.get_item_data(box_id, &"is_empty", true):
		return -1
	if ItemManager.get_item_data(box_id, &"location", &"") != &"":
		return -1
	return box_id
