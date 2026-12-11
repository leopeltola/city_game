extends Interactable

const PAYMENT_RANGE := 3.0

@export var fixer: Npc


func get_prompt(player_id: int) -> String:
	if fixer.is_ragdolled:
		return ""
	var bounty := CrimeManager.get_player_bounty(player_id)
	if bounty <= 0:
		return "You have no bounty"
	if MoneyManager.get_held_money(player_id) <= 0:
		return "Hold cash to pay down your bounty"
	return "Pay down bounty (%d€ wanted)" % bounty


func can_interact(player_id: int) -> bool:
	return active and not fixer.is_ragdolled and _payment_limit(player_id) > 0


func interact(player_id: int) -> void:
	var limit := _payment_limit(player_id)
	if not Net.is_client or not HUD.instance or limit <= 0:
		return
	var result := await HUD.instance.prompt_money(limit, limit, "Pay down bounty")
	if not result.cancelled and result.amount > 0:
		_request_payment.rpc_id(Net.SERVER_ID, result.amount)


func _payment_limit(player_id: int) -> int:
	return mini(
		MoneyManager.get_held_money(player_id),
		CrimeManager.get_player_bounty(player_id),
	)


@rpc("any_peer", "call_remote", "reliable")
func _request_payment(amount: int) -> void:
	if not Net.is_server:
		return
	var data := PlayerManager.get_player_by_peer_id(multiplayer.get_remote_sender_id())
	if data == null or not can_interact(data.player_id):
		return
	var player := PlayerManager.get_player_node_by_id(data.player_id)
	if player == null or player.global_position.distance_to(fixer.global_position) > PAYMENT_RANGE:
		return
	CrimeManager.pay_bounty_with_cash(data.player_id, amount)
