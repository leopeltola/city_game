class_name HUD
extends Control

static var instance: HUD = null

const MoneyPrompt := preload("res://src/features/hud/prompts/money_prompt.gd")
const WelfarePrompt := preload("res://src/features/city/kela/application/welfare_prompt.gd")

var _stamina_tween: Tween
var _interact_tween: Tween
## Tracks whether the interact label is currently (fading) in, so the per-frame calls
## from InteractRay only animate on the hidden <-> visible transition.
var _interact_label_visible := false

## Duration of the interact label / crosshair swap.
const INTERACT_FADE_TIME := 0.12


func _ready() -> void:
	HUD.instance = self

	%MoneyPrompt.hide()
	%PersonalMenu.hide()


func _exit_tree() -> void:
	if HUD.instance == self:
		HUD.instance = null


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("open_info"):
		print("open info pressed")
		toggle_personal_menu("info")
	elif event.is_action_pressed("open_messages"):
		toggle_personal_menu("messages")


func clear_menus() -> void:
	hide_personal_menu()


func show_msg_toast(from: String, title: String, msg: String) -> void:
	%MessagesToast.show_msg_toast(from, title, msg)


## Sets stamina bar value in the 0-1 range with juice for chunk costs and exhaustion.
func set_stamina(value: float) -> void:
	var target := clampf(value, 0.0, 1.0)
	var delta: float = target - %StaminaBar.value
	var was_depleted := is_zero_approx(%StaminaBar.value)

	%StaminaBar.value = target

	# Discrete chunk cost (e.g. ability or heavy action dropped > 5% in one tick)
	if delta < -0.05:
		punch_stamina(Vector2(1.25, 0.75))
	# Exhaustion pop when reaching 0
	elif is_zero_approx(target) and not was_depleted:
		punch_stamina(Vector2(0.75, 1.3), 8.0)


## Triggers an elastic squash/stretch and optional tilt on the stamina bar.
func punch_stamina(punch_scale: Vector2 = Vector2(1.25, 0.75), shake_deg: float = 0.0) -> void:
	var bar: Control = %StaminaBar
	bar.pivot_offset = bar.size * 0.5

	if _stamina_tween:
		_stamina_tween.kill()

	bar.scale = punch_scale
	if shake_deg > 0.0:
		bar.rotation_degrees = randf_range(-shake_deg, shake_deg)

	_stamina_tween = create_tween().set_parallel(true)
	_stamina_tween.tween_property(bar, "scale", Vector2.ONE, 0.4) \
			.set_trans(Tween.TRANS_ELASTIC) \
			.set_ease(Tween.EASE_OUT)

	if shake_deg > 0.0:
		_stamina_tween.tween_property(bar, "rotation_degrees", 0.0, 0.35) \
				.set_trans(Tween.TRANS_ELASTIC) \
				.set_ease(Tween.EASE_OUT)


func open_personal_menu(tab: StringName = "info") -> void:
	if is_blocking_input():
		return
	%PersonalMenu.show()
	%PersonalMenu.set_tab(tab)


func toggle_personal_menu(tab: StringName = "info") -> void:
	if %PersonalMenu.visible:
		%PersonalMenu.hide()
		return
	else:
		open_personal_menu(tab)


func hide_personal_menu() -> void:
	%PersonalMenu.hide()


@warning_ignore("shadowed_global_identifier")
func prompt_money(max: int = 1_000_000, default: int = 0, title: String = "") -> MoneyPrompt.Result:
	return await %MoneyPrompt.prompt(max, default, title)


func prompt_loan(limit: int, preview: Callable) -> MoneyPrompt.Result:
	return await %MoneyPrompt.prompt(limit, 0, "Borrow money", preview)


func prompt_loan_repayment(limit: int, suggested: int, owed: int) -> MoneyPrompt.Result:
	return await %MoneyPrompt.prompt(limit, suggested, "", Callable(), owed)


func prompt_welfare() -> WelfarePrompt.Result:
	return await %WelfarePrompt.prompt()


func prompt_lockpick(lock: Node, mechanism: RefCounted) -> void:
	%LockPickPrompt.begin(lock, mechanism)


## Returns true while the money prompt is on screen.
func is_money_prompt_open() -> bool:
	return %MoneyPrompt.visible


## Returns true while the welfare prompt is on screen.
func is_welfare_prompt_open() -> bool:
	return %WelfarePrompt.visible


## Returns true while the personal menu is on screen.
func is_personal_menu_open() -> bool:
	return %PersonalMenu.visible


## Returns true while the lockpick prompt is on screen.
func is_lockpick_prompt_open() -> bool:
	return %LockPickPrompt.visible


func show_interact_label(text: String) -> void:
	var label: Control = %InteractLabel
	label.text = text
	# InteractRay calls this every frame while a target is focused; only animate on the
	# transition so the text can keep updating (steal countdown) without re-popping.
	if _interact_label_visible:
		return
	_interact_label_visible = true
	if _interact_tween:
		_interact_tween.kill()

	var crosshair: Control = %Crosshair
	label.pivot_offset = label.size * 0.5
	crosshair.pivot_offset = crosshair.size * 0.5
	label.show()
	label.modulate.a = 0.0
	label.scale = Vector2(0.85, 0.85)

	_interact_tween = create_tween().set_parallel(true)
	_interact_tween.tween_property(label, "modulate:a", 1.0, INTERACT_FADE_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_interact_tween.tween_property(label, "scale", Vector2.ONE, INTERACT_FADE_TIME) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_interact_tween.tween_property(crosshair, "modulate:a", 0.0, INTERACT_FADE_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func hide_interact_label() -> void:
	if not _interact_label_visible:
		return
	_interact_label_visible = false
	if _interact_tween:
		_interact_tween.kill()

	var label: Control = %InteractLabel
	var crosshair: Control = %Crosshair
	_interact_tween = create_tween().set_parallel(true)
	_interact_tween.tween_property(label, "modulate:a", 0.0, INTERACT_FADE_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_interact_tween.tween_property(label, "scale", Vector2(0.85, 0.85), INTERACT_FADE_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_interact_tween.tween_property(crosshair, "modulate:a", 1.0, INTERACT_FADE_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_interact_tween.chain().tween_callback(label.hide)


## Returns true if an active modal or overlay should block player gameplay inputs.
func is_blocking_input() -> bool:
	return is_money_prompt_open() or is_welfare_prompt_open() or is_lockpick_prompt_open()
