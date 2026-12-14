class_name InformationUI
extends MarginContainer
## Shows the local player's outfit in a live, interactive portrait.

@onready var _preview: SubViewportContainer = %Preview
@onready var _preview_viewport: SubViewport = %PreviewViewport
@onready var _portrait: CharacterPortrait = %Portrait
@onready var _name_label: Label = %PlayerNameLabel

const Milestones := preload("faction_milestones.gd")
const MilestoneTooltip := preload("milestone_tooltip.gd")

const HAT_ICON := """<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" fill="white">
	<path d="M5 15 7 7Q8 4 11 5L13 5.7Q14 6 15 5.7L17 5Q20 4 21 7L23 15Q14 16.5 5 15Z"/>
	<path d="M4.5 17Q14 18.5 23.5 17L26 19Q28 21 25 22Q14 25 3 22Q0 21 2 19Z"/>
</svg>"""
const BANK_ICON := """<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" fill="white">
	<path d="M3 7 12 2.5Q14 1.5 16 2.5L25 7Q28 9 25 10H3Q0 9 3 7Z"/>
	<path stroke="white" stroke-width="3.7" stroke-linecap="round" d="M6 13.5v6M14 13.5v6M22 13.5v6M3.5 24.5h21"/>
</svg>"""

var _mafia: TrustCard
var _bankers: TrustCard


class TrustCard extends PanelContainer:
	var value := Label.new()
	var tip: MilestoneTooltip
	var score: int

	func _init(faction: StringName, title: String, color: Color, svg: String) -> void:
		var panel := StyleBoxFlat.new()
		panel.bg_color = color
		panel.set_corner_radius_all(8)
		panel.set_content_margin_all(12)
		add_theme_stylebox_override("panel", panel)
		custom_minimum_size.x = 300
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		add_child(row)
		var icon := TextureRect.new()
		icon.texture = DPITexture.create_from_string(svg)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
		var heading := Label.new()
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		heading.text = title
		heading.add_theme_color_override("font_color", Color.WHITE)
		heading.add_theme_font_size_override("font_size", 19)
		row.add_child(heading)
		value.add_theme_color_override("font_color", Color.WHITE)
		value.add_theme_font_size_override("font_size", 24)
		row.add_child(value)

		tip = MilestoneTooltip.new(title, color, Milestones.for_faction(faction))
		add_child(tip)

	func refresh(points: int) -> void:
		if points == score and not value.text.is_empty():
			return
		score = points
		value.text = "%+d" % score if score else "0"
		tip.set_score(score)


func _ready() -> void:
	var details := _name_label.get_parent() as VBoxContainer
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	details.add_theme_constant_override("separation", 12)
	_name_label.add_theme_font_size_override("font_size", 25)
	_name_label.clip_text = true
	details.add_child(HSeparator.new())
	var header := Label.new()
	header.text = "FACTION TRUST"
	header.add_theme_color_override("font_color", Color("#484550"))
	header.add_theme_font_size_override("font_size", 14)
	details.add_child(header)
	_mafia = TrustCard.new(PlayerData.MAFIA, "Mafia", Color("#692538"), HAT_ICON)
	_bankers = TrustCard.new(PlayerData.BANKERS, "Bankers", Color("#173e60"), BANK_ICON)
	details.add_child(_mafia)
	details.add_child(_bankers)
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
		_bankers.refresh(player.player_data.trust(PlayerData.BANKERS))
		_mafia.refresh(player.player_data.trust(PlayerData.MAFIA))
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
