extends MarginContainer

const MailRowItemScene := preload("res://src/features/hud/personal_menu/mail_ui/mail_row_item.tscn")


func _ready() -> void:
	visibility_changed.connect(_refresh)
	MessageManager.message_received.connect(_add_message)
	_refresh()


func _refresh() -> void:
	if not is_visible_in_tree():
		return
	for child in %MailContainer.get_children():
		child.queue_free()
	%Empty.show()
	$VBoxContainer/ScrollContainer.hide()
	for message in MessageManager.get_local_messages():
		_add_message(message)


func _add_message(message: Dictionary) -> void:
	if not is_visible_in_tree():
		return
	%Empty.hide()
	$VBoxContainer/ScrollContainer.show()
	var item := MailRowItemScene.instantiate()
	item.set_message(message)
	%MailContainer.add_child(item)
	%MailContainer.move_child(item, 0)
