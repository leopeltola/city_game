extends Control

signal _resolved(result: Result)

## Duration of the fade when the form appears.
const INTRO_TIME := 0.15

@onready var name_edit: LineEdit = %NameLineEdit
@onready var social_assistance_check: CheckBox = %SocialAssistanceCheckbox
@onready var unemployment_check: CheckBox = %UnemploymentCheckbox
@onready var disability_check: CheckBox = %DisabilityCheckbox
@onready var terms_check: CheckBox = %TermsCheckbox

@onready var cancel_button: Button = %CancelButton
@onready var send_button: Button = %SendButton


class Result:
	var player_name: String
	var chosen_benefits: Array[String]
	var terms_accepted: bool
	var cancelled: bool


	@warning_ignore("shadowed_variable")
	func _init(p_name: String, benefits: Array[String], terms: bool, cancelled: bool) -> void:
		self.player_name = p_name
		self.chosen_benefits = benefits
		self.terms_accepted = terms
		self.cancelled = cancelled


	func _to_string() -> String:
		return "WelfareResult pname: %s, benefits: %s, terms accepted: %s, cancelled: %s" % [player_name, chosen_benefits, terms_accepted, cancelled]


@onready var _window: PanelContainer = %Window
var _intro: Tween
var _next_refresh := 0


func _ready() -> void:
	$Modal.visible = is_visible_in_tree()
	%Scroll.resized.connect(_update_columns)
	%Paper.minimum_size_changed.connect(_update_columns)
	%Sidebar.minimum_size_changed.connect(_update_columns)
	_update_columns()
	cancel_button.pressed.connect(_cancel)
	send_button.pressed.connect(_send)
	for checkbox in [social_assistance_check, unemployment_check, disability_check, terms_check]:
		checkbox.pressed.connect(_tick)
	visibility_changed.connect(_sync_visibility)


func _tick() -> void:
	Audio.play_sfx(SoundButton.DEFAULT_CLICK_SFX, -16.0)


func _sync_visibility() -> void:
	$Modal.visible = is_visible_in_tree()
	if not visible:
		_cancel()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		_cancel()
		get_viewport().set_input_as_handled()


## Awaits until player either cancels or sends the application
## Cancels any ongoing prompt before starting a new one.
func prompt() -> Result:
	if visible:
		_cancel()

	name_edit.text = ""
	social_assistance_check.button_pressed = false
	unemployment_check.button_pressed = false
	disability_check.button_pressed = false
	terms_check.button_pressed = false

	show()
	%Scroll.scroll_vertical = 0
	%Scroll.scroll_horizontal = 0
	_update_estimate()
	name_edit.grab_focus()
	_play_intro()
	var _prev_mouse_mode := Input.mouse_mode
	if _prev_mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var result: Result = await _resolved

	hide()
	Input.mouse_mode = _prev_mouse_mode
	return result


func _process(_delta: float) -> void:
	if visible and Time.get_ticks_msec() >= _next_refresh:
		_update_estimate()


func _update_estimate() -> void:
	var now := Time.get_ticks_msec()
	_next_refresh = now + 250
	var pd: PlayerData = PlayerManager.get_local_player_or_null()
	if not pd:
		return
	var state := pd.welfare
	var progress := state.progress(now)
	%Schedule.progress = progress
	var amount := state.amount(now)
	var remaining := state.seconds_to_next_step(now)
	if amount == 0:
		%CurrentPayout.text = "Eligible in %d:%02d" % [floori(remaining / 60.0), remaining % 60]
		%NextPayout.text = "Starting amount   %s" % MoneyManager.euros(state.RATES[1])
		return
	%CurrentPayout.text = "Current payout   %s" % MoneyManager.euros(amount)
	var next := floori(progress) + 1
	if next >= state.RATES.size():
		%NextPayout.text = "Maximum payout reached"
		return
	%NextPayout.text = "Increases to %s in %d:%02d" % [
		MoneyManager.euros(state.RATES[next]), floori(remaining / 60.0), remaining % 60
	]


func _update_columns() -> void:
	# Measure the horizontal layout even while the two panels are stacked.
	var required: float = %Paper.get_combined_minimum_size().x + %Sidebar.get_combined_minimum_size().x
	required += %Columns.get_theme_constant("separation")
	required += _window.get_theme_stylebox("panel").get_minimum_size().x
	required += %ShadowPadding.get_theme_constant("margin_left")
	required += %ShadowPadding.get_theme_constant("margin_right")
	%Columns.vertical = %Scroll.size.x < required


func _play_intro() -> void:
	if _intro:
		_intro.kill()
	$Modal/Shade.modulate.a = 0.0
	_intro = create_tween()
	_intro.tween_property($Modal/Shade, "modulate:a", 1.0, INTRO_TIME)


func _send() -> void:
	var benefits: Array[String]
	if social_assistance_check.button_pressed:
		benefits.append("social_assistance")
	if unemployment_check.button_pressed:
		benefits.append("unemployment")
	if disability_check.button_pressed:
		benefits.append("disability")
	_resolved.emit(Result.new(name_edit.text, benefits, terms_check.button_pressed, false))


func _cancel() -> void:
	_resolved.emit(Result.new(name_edit.text, [], terms_check.button_pressed, true))
