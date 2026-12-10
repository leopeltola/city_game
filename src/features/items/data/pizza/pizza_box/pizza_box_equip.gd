extends ItemEquip

@onready var _note: Note = %Note


func _ready() -> void:
	super()
	_update_visuals()

	_update_note()
	ItemManager.item_data_changed.connect(_on_item_data_changed)


func _on_unequipped() -> void:
	super()
	if ItemManager.item_data_changed.is_connected(_on_item_data_changed):
		ItemManager.item_data_changed.disconnect(_on_item_data_changed)


func _on_item_data_changed(changed_id: int, key: StringName) -> void:
	if changed_id != item_id:
		return
	if key == &"is_empty":
		_update_visuals()
	elif key == &"location" or key == &"reward":
		_update_note()


func _update_note() -> void:
	var location: StringName = ItemManager.get_item_data(item_id, &"location", &"")
	var reward := int(ItemManager.get_item_data(item_id, &"reward", 0))
	_note.show_delivery(location, reward)


func _update_visuals() -> void:
	%pizza.visible = not ItemManager.get_item_data(item_id, &"is_empty", true)
