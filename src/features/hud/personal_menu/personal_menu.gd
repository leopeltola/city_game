extends Control

@onready var _finances: FinancesUI = %Finances

var _prev_mouse_mode: Input.MouseMode


func _ready() -> void:
	%TabContainer.item_rect_changed.connect(_align_close_button)
	_align_close_button()
	%CloseButton.pressed.connect(
		func():
			hide()
	)
	visibility_changed.connect(_on_visibility_changed)


func _align_close_button() -> void:
	var tabs: TabContainer = %TabContainer
	var button: Button = %CloseButton
	button.global_position = tabs.global_position + Vector2(tabs.size.x - button.size.x, 0)


func _on_visibility_changed() -> void:
	if visible:
		_prev_mouse_mode = Input.mouse_mode
		if _prev_mouse_mode != Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = _prev_mouse_mode


func set_tab(tab: StringName) -> void:
	match tab:
		"info":
			%TabContainer.current_tab = 0
		"messages":
			%TabContainer.current_tab = 1
		"finances":
			%TabContainer.current_tab = 2
			_finances.refresh_from_server()
		_:
			assert(false, "Tab '%s' not found in PersonalMenu" % tab)
