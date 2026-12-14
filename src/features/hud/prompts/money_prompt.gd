extends Control

const Style := preload("res://src/features/hud/faction_style.gd")
const MILESTONES_PATH := "res://src/features/hud/personal_menu/information_ui/faction_milestones.gd"
const MilestoneTooltip := preload("res://src/features/hud/personal_menu/information_ui/milestone_tooltip.gd")

## Result of a prompt interaction.
class Result:
	var cancelled := false
	var amount: int = 0

## Default label text shown when no custom title is passed to [method prompt].
const DEFAULT_TITLE := "Put in money"

## Duration of the pop-in played when the prompt appears.
const INTRO_TIME := 0.15

@onready var label: Label = %Label
@onready var line_edit: LineEdit = %LineEdit
@onready var ok_button: Button = %OkButton
@onready var cancel_button: Button = %CancelButton

signal _resolved(result: Result)

var _regex := RegEx.create_from_string(r"\D")
var _max_amount: int = 0
var _preview := Callable()


func _ready() -> void:
	_setup_money_controls()
	%Preview.add_theme_stylebox_override("panel", Style.panel(Color.WHITE, 12))
	line_edit.gui_input.connect(_on_line_edit_gui_input)
	line_edit.text_changed.connect(_on_text_changed)
	line_edit.text_submitted.connect(func(_text: String) -> void: _try_submit())
	ok_button.pressed.connect(_try_submit)
	cancel_button.pressed.connect(_cancel)
	visibility_changed.connect(
		func():
			if not visible:
				_cancel()
	)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		_cancel()
		get_viewport().set_input_as_handled()


## Awaits until player either cancels or inputs a valid amount (0+).
## Cancels any ongoing prompt before starting a new one.
## [title] overrides the prompt's label text when provided.
func prompt(max_val: int, default: int = 0, title: String = "", preview := Callable(), owed: int = 0) -> Result:
	if visible:
		_cancel()

	_max_amount = max_val
	_preview = preview
	_style_prompt(preview.is_valid(), owed)
	label.text = title if not title.is_empty() else DEFAULT_TITLE
	line_edit.text = str(default) if default > 0 else ""
	_update_preview()

	var _prev_mouse_mode := Input.mouse_mode
	if _prev_mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().warp_mouse(ok_button.get_global_rect().get_center())
	show()
	_play_intro()
	line_edit.grab_focus()

	var res: Result = await _resolved
	hide()
	Input.mouse_mode = _prev_mouse_mode
	return res


func _setup_limit_tip() -> void:
	# Loading the loan catalog at startup creates a cycle through the HUD.
	var catalog: Script = load(MILESTONES_PATH)
	var tip := MilestoneTooltip.new("Mafia", Style.MAFIA, catalog.for_faction(PlayerData.MAFIA))
	%LoanLimit.mouse_entered.connect(func() -> void:
		var data: PlayerData = PlayerManager.get_local_player_or_null()
		tip.set_score(data.trust(PlayerData.MAFIA) if data else 0)
	)
	%LoanLimit.add_child(tip)


func _style_prompt(borrowing: bool, owed: int) -> void:
	var repayment := owed > 0
	if borrowing and %LoanLimit.get_child_count() == 0:
		_setup_limit_tip()
	var loan := borrowing or repayment
	%Currency.visible = loan
	%LoanHeader.visible = loan
	label.visible = not loan
	%LoanTitle.text = "Repay Mafia loan" if repayment else "Borrow from Mafia"
	# Repayment is capped by held cash and outstanding debt, not trust.
	%LoanLimit.mouse_filter = Control.MOUSE_FILTER_STOP if borrowing else Control.MOUSE_FILTER_IGNORE
	%LoanLimit.mouse_default_cursor_shape = Control.CURSOR_HELP if borrowing else Control.CURSOR_ARROW
	if repayment:
		%LoanLimit.text = "You owe %s" % MoneyManager.euros(owed)
	else:
		%LoanLimit.text = "Max %s" % MoneyManager.euros(_max_amount)
	$GameWindow/VBoxContainer.add_theme_constant_override("separation", 9 if loan else 4)
	line_edit.add_theme_font_size_override("font_size", 22 if loan else 16)
	cancel_button.text = "Cancel" if loan else "X"
	ok_button.text = ("Borrow" if borrowing else "Repay") if loan else "Continue"
	for button in [cancel_button, ok_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if loan else Control.SIZE_FILL
		button.custom_minimum_size.y = 34 if loan else 0


func _setup_money_controls() -> void:
	var field := Style.panel(Color.WHITE, 7)
	field.set_border_width_all(1)
	field.border_color = Color("#a8abb0")
	var focus := Style.panel(Color.TRANSPARENT, 0)
	focus.set_border_width_all(2)
	focus.border_color = Style.MUTED
	line_edit.add_theme_stylebox_override("normal", field)
	line_edit.add_theme_stylebox_override("focus", focus)
	line_edit.add_theme_color_override("font_color", Color("#26282e"))
	line_edit.add_theme_color_override("caret_color", Color("#26282e"))
	line_edit.add_theme_color_override("selection_color", Style.MUTED)
	line_edit.add_theme_color_override("font_selected_color", Color.WHITE)

	# Keep the action colors legible over the same neutral surface.
	var normal := Style.panel(Color("#39393d"), 4)
	var hover := Style.panel(Color("#454549"), 4)
	var pressed := Style.panel(Color("#242429"), 4)
	for button in [cancel_button, ok_button]:
		var tint := Color("#ff8989") if button == cancel_button else Color("#78f38b")
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", pressed)
		button.add_theme_color_override("font_disabled_color", Color("#414148"))
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, tint)


## Pops the prompt in from the screen center instead of snapping on.
func _play_intro() -> void:
	pivot_offset = size * 0.5
	scale = Vector2(0.9, 0.9)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector2.ONE, INTRO_TIME) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_text_changed(new_text: String) -> void:
	var stripped := _regex.sub(new_text, "", true)
	if stripped.to_int() > _max_amount:
		stripped = str(_max_amount)

	if stripped != new_text:
		var caret_pos := mini(line_edit.caret_column, stripped.length())
		line_edit.text = stripped
		line_edit.caret_column = caret_pos
	_update_preview()


func _update_preview() -> void:
	var amount := line_edit.text.to_int()
	ok_button.disabled = _preview.is_valid() and amount <= 0
	%Preview.visible = _preview.is_valid()
	if not %Preview.visible:
		return
	var terms: Dictionary = _preview.call(amount)
	%Schedule.text = terms.schedule
	%Frequency.text = terms.frequency
	%TotalTitle.text = terms.title
	%Total.text = terms.total
	%Installment.text = terms.installment


func _try_submit() -> void:
	if line_edit.text.is_empty() or ok_button.disabled:
		return
	var res := Result.new()
	res.amount = line_edit.text.to_int()
	_resolved.emit(res)


func _cancel() -> void:
	if _resolved.get_connections().is_empty():
		return
	var res := Result.new()
	res.cancelled = true
	_resolved.emit(res)


func _on_line_edit_gui_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.is_pressed():
		return

	# Allow shortcuts (e.g., Ctrl+C, Ctrl+V, Ctrl+A) and navigational/control keys
	if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return
	if event.unicode == 0:
		return

	# Block non-digit characters from being inserted or replacing the selection
	var char_typed := char(event.unicode)
	if char_typed < "0" or char_typed > "9":
		line_edit.accept_event()
