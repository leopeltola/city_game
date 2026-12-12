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
		if cash > 0:
			return "Put your cash away to request a loan"
		return "Borrow up to %s from the mafia" % MoneyManager.euros(MafiaLoans.MAX_PRINCIPAL)
	var balance := MoneyManager.euros(loan.total - loan.paid)
	if cash <= 0:
		return "You owe %s. Hold cash to make a payment." % balance
	return "Make a loan payment (%s left)" % balance


func can_interact(id: int) -> bool:
	return active and not lender.is_ragdolled and (
		(MafiaLoans.get_loan(id) != null) == (MoneyManager.get_held_money(id) > 0))


func _preview(amount: int) -> String:
	if amount <= 0:
		return "Enter an amount to see your payments.\nInterest is %d%%, rounded up to whole euros." % MafiaLoans.INTEREST_PERCENT
	var offer := MafiaLoans.Loan.new(amount)
	return "You'll repay %s in total, including %s interest.\n\n%s\n\nAll deadlines start when you take the loan.\nBring cash to the lender at the bar." % [
		MoneyManager.euros(offer.total), MoneyManager.euros(offer.total - amount), offer.terms()]


func interact(id: int) -> void:
	if not Net.is_client or not HUD.instance or not can_interact(id):
		return
	var loan := MafiaLoans.get_loan(id)
	if loan == null:
		var title := "How much do you want to borrow?\nUp to %s at %d%% interest" % [
			MoneyManager.euros(MafiaLoans.MAX_PRINCIPAL), MafiaLoans.INTEREST_PERCENT]
		var result := await HUD.instance.prompt_money(MafiaLoans.MAX_PRINCIPAL, 0, title, _preview)
		if not result.cancelled and result.amount > 0:
			_request.rpc_id(Net.SERVER_ID, result.amount, true)
	else:
		var limit := mini(MoneyManager.get_held_money(id), loan.total - loan.paid)
		var bill := loan.schedule(loan.elapsed())
		var suggested := mini(limit, bill.overdue if bill.overdue > 0 else bill.due)
		var result := await HUD.instance.prompt_money(limit, suggested, "Repay mafia loan")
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

