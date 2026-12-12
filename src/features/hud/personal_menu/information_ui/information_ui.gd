class_name InformationUI
extends MarginContainer
## Shows the local player's outfit in a live, interactive portrait.

@onready var _preview: SubViewportContainer = %Preview
@onready var _preview_viewport: SubViewport = %PreviewViewport
@onready var _portrait: CharacterPortrait = %Portrait
@onready var _name_label: Label = %PlayerNameLabel


func _ready() -> void:
	_portrait.set_view(CharacterPortrait.View.FULL_BODY)
	_preview.gui_input.connect(_on_preview_input)
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()


func _on_visibility_changed() -> void:
	var active := is_visible_in_tree()
	set_process(active)
	_preview_viewport.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	if not active:
		_set_hovered(null)


func _process(delta: float) -> void:
	var player := PlayerManager.get_local_player_node_or_null()
	_portrait.visible = player != null
	if player == null:
		_set_hovered(null)
		return

	if player.player_data != null:
		_name_label.text = player.player_data.player_name
	_portrait.set_skin_color(player.skin_color)
	_portrait.set_worn(player.prop_system.worn_slots)

	var pointer := _preview.get_local_mouse_position()
	var half_size := _preview.size * 0.5
	var offset := (pointer - half_size) / half_size
	_portrait.follow_pointer(offset.clamp(-Vector2.ONE, Vector2.ONE), delta)

	var hovered: PropEquip = null
	if get_viewport().gui_get_hovered_control() == _preview:
		hovered = _portrait.pick_worn(pointer)
	_set_hovered(hovered)


func _set_hovered(equip: PropEquip) -> void:
	_portrait.set_hovered(equip)
	_preview.mouse_default_cursor_shape = (
		Control.CURSOR_POINTING_HAND if equip != null else Control.CURSOR_ARROW
	)


func _on_preview_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return

	_preview.accept_event()
	var player := PlayerManager.get_local_player_node_or_null()
	if player == null or player.inventory == null or not player.inventory.is_multiplayer_authority():
		return
	var equip := _portrait.pick_worn(event.position)
	if equip == null:
		return

	var slot := equip.item_type.prop_slot
	if player.prop_system.get_worn_item_id(slot) != equip.item_id:
		return
	if player.inventory.unwear_prop_slot(slot):
		_portrait.set_worn(player.prop_system.worn_slots)
		_set_hovered(null)
