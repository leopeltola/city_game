class_name PizzaOven
extends Node3D

var is_cooking := false


func _ready() -> void:
	%OvenInteractableArea.interacted.connect(_on_interacted)


func _on_interacted(player_id: int) -> void:
	var player := PlayerManager.get_player_node_by_id(player_id)
	if player == null:
		return
	var item := player.get_equipped_item()
	if item != null:
		_rpc_cook_pizza.rpc_id(1, item.item_id)


@rpc("any_peer", "reliable", "call_remote")
func _rpc_cook_pizza(pizza_id: int) -> void:
	if not Net.is_server or is_cooking or not can_bake(pizza_id):
		return
	_rpc_sync_cooking.rpc()
	ItemManager.destroy_item(pizza_id)
	%PizzaTimer.start()


static func can_bake(pizza_id: int) -> bool:
	return ItemManager.get_item_data(pizza_id, &"type") == "pizza" \
		and ItemManager.get_item_data(pizza_id, &"state") == "filled"

@rpc("authority","reliable","call_local")
func _rpc_sync_cooking():
	is_cooking = true
	%AnimationPlayer.play("close")
	%pizza.show()

@rpc("authority","reliable","call_local")
func _rpc_on_pizza_cooked():
	is_cooking = false
	%pizza.hide()
	%AnimationPlayer.play_backwards("close")



func _on_timer_timeout():
	_rpc_on_pizza_cooked.rpc()
	var id: int = ItemManager.create_item_of_type("pizza", { &"state": "cooked" })
	ItemManager.create_world_item_for(id, %PizzaSpawnPos.global_position, %PizzaSpawnPos.global_rotation, Vector3.ZERO)
