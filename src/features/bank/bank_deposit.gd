extends Interactable
## ATM. Accepts held cash for deposits and an equipped debit card for withdrawals.

const PROMPT_DEPOSIT := "Deposit money"
const PROMPT_WITHDRAW := "Withdraw cash"
const PROMPT_NO_FUNDS := "No funds to withdraw"
const PROMPT_NEED_ITEM := "Equip cash or a debit card"
const WITHDRAW_RANGE := 4.0

const CASH_SFX: AudioStream = preload("res://assets/sfx/slot_machine/cash_register.ogg")

@onready var _cash_spawn: Marker3D = $CashSpawn


func get_prompt(player_id: int) -> String:
	if MoneyManager.get_equipped_card_id(player_id) != -1:
		return PROMPT_WITHDRAW if MoneyManager.get_payable(player_id) > 0 else PROMPT_NO_FUNDS
	return PROMPT_DEPOSIT if MoneyManager.get_held_money(player_id) > 0 else PROMPT_NEED_ITEM


func can_interact(player_id: int) -> bool:
	if not active:
		return false
	if MoneyManager.get_equipped_card_id(player_id) != -1:
		return MoneyManager.get_payable(player_id) > 0
	return MoneyManager.get_held_money(player_id) > 0


func interact(player_id: int) -> void:
	if not HUD.instance or not can_interact(player_id):
		return

	var card_id := MoneyManager.get_equipped_card_id(player_id)
	if card_id != -1:
		var limit := MoneyManager.get_payable(player_id)
		var result := await HUD.instance.prompt_money(limit, 0,
			"Withdraw cash (max %s)" % MoneyManager.euros(limit))
		if result.cancelled or result.amount <= 0:
			return
		if Net.is_server:
			_withdraw(player_id, card_id, result.amount)
		elif Net.is_client:
			_request_withdrawal.rpc_id(Net.SERVER_ID, card_id, result.amount)
		return

	var total := MoneyManager.get_held_money(player_id)
	if total <= 0:
		return

	var result := await HUD.instance.prompt_money(total, total, "Deposit money")
	if result.cancelled or result.amount <= 0:
		return
	if MoneyManager.deposit(player_id, mini(result.amount, total)):
		Audio.play_sfx_3d(CASH_SFX, global_position, -6.0, 25.0, true)


@rpc("any_peer", "call_remote", "reliable")
func _request_withdrawal(card_id: int, amount: int) -> void:
	if not Net.is_server:
		return
	var data: PlayerData = PlayerManager.get_player_by_peer_id(multiplayer.get_remote_sender_id())
	if data:
		_withdraw(data.player_id, card_id, amount)


func _withdraw(player_id: int, card_id: int, amount: int) -> void:
	var player: Player = PlayerManager.get_player_node_by_id(player_id)
	if not player or not active or player.global_position.distance_to(global_position) > WITHDRAW_RANGE:
		return
	if MoneyManager.withdraw(player_id, card_id, amount, _cash_spawn.global_position):
		Audio.play_sfx_3d(CASH_SFX, global_position, -6.0, 25.0, true)
	else:
		MessageManager.send_message_to(player_id, "Bank", "Withdrawal declined",
			"Check your equipped debit card and available balance.")
