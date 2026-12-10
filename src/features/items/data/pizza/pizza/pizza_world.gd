extends ItemWorld

class_name PizzaWorld

# Pizza states: empty, filled, cooked

func _ready() -> void:
	super()
	_update_visuals()
	ItemManager.item_data_changed.connect(_on_item_data_changed)


func get_prompt(player_id: int) -> String:
	var item := _interactor_equipped(player_id)
	if item != null and PizzaBoxWorld.can_pack(item.item_id, item_id):
		return "Pack Pizza"
	if item != null and _can_add_sauce(item.item_id):
		return "Add Pizza Sauce"
	if has_right_to_pick_up(player_id):
		match ItemManager.get_item_data(item_id, &"state", "empty"):
			"empty":
				return "Pick up Pizza Base"
			"filled":
				return "Pick up Unbaked Pizza"
			"cooked":
				return "Pick up Cooked Pizza"
	return super.get_prompt(player_id)


## Pouring sauce fills the pizza instead of pocketing it.
func _handle_use(player_id: int, _inventory: PlayerInventory) -> bool:
	var item := _interactor_equipped(player_id)
	if item == null:
		return false
	if PizzaBoxWorld.can_pack(item.item_id, item_id):
		_rpc_pack_into_held_box.rpc_id(1, item.item_id)
		return true
	if _can_add_sauce(item.item_id):
		_rpc_add_sauce.rpc_id(1, item.item_id)
		return true
	return false


func _can_add_sauce(sauce_id: int) -> bool:
	return ItemManager.get_item_data(sauce_id, &"type") == "pizza_sauce" \
		and ItemManager.get_item_data(item_id, &"state") == "empty"


@rpc("any_peer", "reliable", "call_remote")
func _rpc_pack_into_held_box(box_id: int) -> void:
	if Net.is_server and interaction_area.active:
		PizzaBoxWorld.pack(box_id, item_id)


@rpc("any_peer", "reliable", "call_remote")
func _rpc_add_sauce(sauce_id: int) -> void:
	if not Net.is_server or not interaction_area.active or not _can_add_sauce(sauce_id):
		return
	ItemManager.set_and_sync_item_data(item_id, &"state", "filled")
	ItemManager.destroy_item(sauce_id)


func _on_item_data_changed(changed_id: int, key: StringName) -> void:
	if changed_id == item_id and key == &"state":
		_update_visuals()


func _update_visuals() -> void:
	%pizza_ingredients.visible = ItemManager.get_item_data(item_id, &"state", "empty") != "empty"
