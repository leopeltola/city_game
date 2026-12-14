extends Interactable

@export var lender: Npc


func _ready() -> void:
	# The model is a permanent child of the hand slot, never a lootable item.
	lender.ready.connect(func() -> void: lender.animator.set_idle_override("briefcase_hold"))


func get_prompt(id: int) -> String:
	if lender.is_ragdolled:
		return ""
	var loan := MafiaLoans.get_loan(id)
	var cash := MoneyManager.get_held_money(id)
	if loan == null:
		if MafiaLoans.loan_limit(id) == 0:
			return "Loan refused: Mafia trust too low"
		if cash > 0:
			return "Put cash away to borrow"
		return "Borrow from the mafia"
	if cash <= 0:
		return "Hold cash to repay"
	return "Repay mafia loan"


func can_interact(id: int) -> bool:
	if not active or lender.is_ragdolled:
		return false
	var cash := MoneyManager.get_held_money(id)
	if MafiaLoans.get_loan(id) != null:
		return cash > 0
	return cash == 0 and MafiaLoans.loan_limit(id) > 0


func _preview(amount: int) -> Dictionary:
	var offer := MafiaLoans.Loan.new(amount)
	var count := mini(MafiaLoans.COUNT, offer.total) if amount > 0 else MafiaLoans.COUNT
	var installment := "—"
	if amount > 0:
		var prefix := "~" if offer.total % count != 0 else ""
		installment = prefix + MoneyManager.euros(roundi(float(offer.total) / count)) + " each"
	return {
		"schedule": "%d payments" % count,
		"frequency": "%d min" % (MafiaLoans.INTERVAL / 60),
		"title": "Total (+%d%%)" % MafiaLoans.INTEREST_PERCENT,
		"total": MoneyManager.euros(offer.total) if amount > 0 else "—",
		"installment": installment,
	}


func interact(id: int) -> void:
	if not Net.is_client or not HUD.instance or not can_interact(id):
		return
	var loan := MafiaLoans.get_loan(id)
	if loan == null:
		var result := await HUD.instance.prompt_loan(MafiaLoans.loan_limit(id), _preview)
		if not result.cancelled and result.amount > 0:
			_request.rpc_id(Net.SERVER_ID, result.amount, true)
	else:
		var owed := loan.total - loan.paid
		var limit := mini(MoneyManager.get_held_money(id), owed)
		var bill := loan.schedule(loan.elapsed())
		var suggested := mini(limit, bill.overdue if bill.overdue > 0 else bill.due)
		var result := await HUD.instance.prompt_loan_repayment(limit, suggested, owed)
		if not result.cancelled and result.amount > 0:
			_request.rpc_id(Net.SERVER_ID, result.amount, false)


@rpc("any_peer", "call_remote", "reliable")
func _request(amount: int, borrowing: bool) -> void:
	if not Net.is_server:
		return
	var pd := PlayerManager.get_player_by_peer_id(multiplayer.get_remote_sender_id())
	if pd == null or not can_interact(pd.player_id):
		return
	var player := PlayerManager.get_player_node_by_id(pd.player_id)
	if player == null or player.global_position.distance_to(lender.global_position) > 3.0:
		return
	if borrowing:
		MafiaLoans.borrow(player, amount)
	else:
		MafiaLoans.repay(pd.player_id, amount)
