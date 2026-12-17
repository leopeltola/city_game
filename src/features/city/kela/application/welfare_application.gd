extends Interactable

@export var cash_spawn_pos: Node3D
@export var cash_spawn_sfx: AudioStream


func interact(_player_id: int) -> void:
	if not HUD.instance:
		return
	var form := await HUD.instance.prompt_welfare()
	if form.cancelled:
		return
	if Net.is_server:
		_apply(PlayerManager.get_local_player(), form.player_name, form.chosen_benefits, form.terms_accepted)
	else:
		_request.rpc_id(1, form.player_name, form.chosen_benefits, form.terms_accepted)


@rpc("any_peer", "reliable", "call_remote")
func _request(applicant: String, benefits: Array[String], signed_form: bool) -> void:
	if Net.is_server:
		_apply(PlayerManager.get_player_by_peer_id(multiplayer.get_remote_sender_id()), applicant, benefits, signed_form)


func _form_error(expected: String, applicant: String, benefits: Array[String], signed_form: bool) -> String:
	if applicant != expected:
		return "The name in section 1 does not match the population register. Enter your name exactly as registered."
	if benefits.is_empty():
		return "You did not select a benefit in section 2. Tick the box next to the benefit you are applying for."
	if benefits.size() > 1:
		return "You selected more than one benefit in section 2. A separate application is required for each benefit. Tick one box only."
	if benefits[0] not in ["social_assistance", "unemployment", "disability"]:
		return "Unrecognized benefit."
	if not signed_form:
		return "You left the box in section 3 unticked. Tick it to confirm that your assets are below the limit stated on the form."
	return ""


func _apply(pd: PlayerData, applicant: String, benefits: Array[String], signed_form: bool) -> void:
	if not pd:
		return
	var id := pd.player_id
	var player := PlayerManager.get_player_node_by_id(id)
	if not player or player.global_position.distance_to(global_position) > 5.0:
		return
	var error := _form_error(pd.player_name, applicant, benefits, signed_form)
	if not error.is_empty():
		MessageManager.send_message_to(id, "Kela", "Application denied", error)
		return
	var state := pd.welfare
	var now := Time.get_ticks_msec()
	var amount := state.amount(now)
	if amount == 0:
		MessageManager.send_message_to(id, "Kela", "Application denied",
				"The waiting period has not ended. You may reapply in %d seconds." % state.seconds_to_next_step(now))
		return
	if state.cash(player.inventory) + MoneyManager.get_balance(id) >= state.LIMIT:
		MessageManager.send_message_to(id, "Kela", "Application denied", "Your cash and bank deposits together meet or exceed the statutory limit of 500€. No entitlement arises.")
		return

	var fraud := state.recent_drop(now) and randf() < 0.5
	# A fraud finding consumes this claim too, preventing immediate repeat attempts.
	state.reset_accumulation(now)
	if pd.peer_id != 1:
		_decision.rpc_id(pd.peer_id, not fraud)
	elif not fraud:
		_play_cash()
	if fraud:
		CrimeManager.add_guilt(id, "Welfare fraud", 90, 200)
		MessageManager.send_message_to(id, "Kela", "Application denied – welfare fraud", "You discarded cash shortly before filing. Kela considers this a deliberate reduction of assets and has reported the matter as welfare fraud.")
		return

	MessageManager.send_message_to(id, "Kela", "Application approved", "Kela has granted you a single payment of %s. Payment has been issued in cash." % MoneyManager.euros(amount))
	await MoneyManager.spawn_cash_stacks(amount, cash_spawn_pos.global_position, cash_spawn_pos.global_rotation, id)


@rpc("authority", "reliable", "call_remote")
func _decision(paid: bool) -> void:
	PlayerManager.get_local_player().welfare.reset_accumulation(Time.get_ticks_msec())
	if paid:
		_play_cash()


func _play_cash() -> void:
	Audio.play_sfx_3d(cash_spawn_sfx, cash_spawn_pos.global_position, 0, 30)
