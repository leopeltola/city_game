extends Control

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
func prompt(max_val: int, default: int = 0, title: String = "", preview := Callable()) -> Result:
	if visible:
		_cancel()

	_max_amount = max_val
	_preview = preview
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if preview.is_valid() else HORIZONTAL_ALIGNMENT_LEFT
	$GameWindow/VBoxContainer/HBoxContainer.alignment = BoxContainer.ALIGNMENT_CENTER if preview.is_valid() else BoxContainer.ALIGNMENT_BEGIN
	line_edit.placeholder_text = "Up to %s" % MoneyManager.euros(max_val) if preview.is_valid() else ""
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
