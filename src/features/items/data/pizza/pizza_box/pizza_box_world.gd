class_name PizzaBoxWorld
extends ItemWorld


func _ready() -> void:
	super()
	_update_visuals()
	_update_note()
	ItemManager.item_data_changed.connect(_on_item_data_changed)


# The note is written by the mission board while the box is held, so the label has to
# react to live item data rather than only reading it once on spawn.
func _on_item_data_changed(changed_id: int, key: StringName) -> void:
	if changed_id != item_id:
		return
	if key == &"is_empty":
		_update_visuals()
	elif key == &"location" or key == &"reward":
		_update_note()


func _update_note() -> void:
	var location: StringName = ItemManager.get_item_data(item_id, &"location", &"")
	if location == &"":
		%NoteLabel.hide()
		return
	var reward := int(ItemManager.get_item_data(item_id, &"reward", 0))
	%NoteLabel.text = "%s — %d€" % [String(location), reward]
	%NoteLabel.show()


func get_prompt(player_id: int) -> String:
	var item := _interactor_equipped(player_id)
	if item != null and can_pack(item_id, item.item_id):
		return "Pack Pizza"
	return super.get_prompt(player_id)


func _handle_use(player_id: int, _inventory: PlayerInventory) -> bool:
	var item := _interactor_equipped(player_id)
	if item == null or not can_pack(item_id, item.item_id):
		return false
	_rpc_pack_held_pizza.rpc_id(1, item.item_id)
	return true


@rpc("any_peer", "reliable", "call_remote")
func _rpc_pack_held_pizza(pizza_id: int) -> void:
	if Net.is_server and interaction_area.active:
		pack(item_id, pizza_id)


static func can_pack(box_id: int, pizza_id: int) -> bool:
	return ItemManager.get_item_data(box_id, &"type") == "pizza_box" \
		and ItemManager.get_item_data(box_id, &"is_empty", true) \
		and ItemManager.get_item_data(pizza_id, &"type") == "pizza" \
		and ItemManager.get_item_data(pizza_id, &"state") == "cooked"


## Both interaction directions use the same server-side transformation.
static func pack(box_id: int, pizza_id: int) -> void:
	if not Net.is_server or not can_pack(box_id, pizza_id):
		return
	ItemManager.set_and_sync_item_data(box_id, &"is_empty", false)
	ItemManager.destroy_item(pizza_id)


func _update_visuals() -> void:
	%pizza.visible = not ItemManager.get_item_data(item_id, &"is_empty", true)
