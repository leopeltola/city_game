class_name ShopMannequin
extends Node3D

const CASH_SFX: AudioStream = preload("res://assets/sfx/slot_machine/cash_register.ogg")

@export var shown_item: ItemType
@export var price: int = 100
@export var item_container: Node3D
@export var hide_mannequin_body: bool = false


func _ready() -> void:
	%MannequinInteractableArea.interacted.connect(_on_interacted)
	
	if shown_item and item_container:
		var item_instance = shown_item.get_display_item_scene().instantiate()
		item_container.add_child(item_instance)
		
		if hide_mannequin_body and has_node("mannequin/Mannequinbody"):
			$mannequin/Mannequinbody.hide()


func _on_interacted(player_id: int) -> void:
	if shown_item == null:
		return
	var player := PlayerManager.get_player_node_by_id(player_id)
	if player == null or player.inventory == null or not player.inventory.is_multiplayer_authority():
		return
	if not MoneyManager.pay(player_id, price, "Bought %s" % shown_item.display_name):
		return

	Audio.play_sfx_3d(CASH_SFX, global_position, -6.0, 25.0, true)
	var item_id := ItemManager.create_item_of_type(shown_item.name)
	if not player.inventory.try_add_item(item_id):
		ItemManager.create_world_item_for(
			item_id,
			%ItemSpawnPos.global_position,
			%ItemSpawnPos.global_rotation,
		)


func get_price() -> int:
	return price
