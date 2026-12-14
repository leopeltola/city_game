extends Node
## Session loans. Only the server and the borrower keep a copy.

const Briefcase := preload("res://src/features/items/data/briefcase/briefcase_equip.gd")
const REFUSAL_TRUST := -10
# Minimum trust for each loan cap, in ascending order.
const LIMITS := {REFUSAL_TRUST + 1: 4000, 20: 10000, 40: 20000, 65: 35000, 90: 50000}
const INTEREST_PERCENT := 20
const COUNT := 4
const INTERVAL := 300
const NOTICE := 120

class Loan:
	var principal: int
	var total: int
	var started_ms := Time.get_ticks_msec()
	var paid := 0
	var last_notice := 0

	func _init(amount: int) -> void:
		principal = amount
		total = amount + ceili(amount * INTEREST_PERCENT / 100.0)

	# Distribute leftover euros across the first payments, keeping the sum exact.
	func target(number: int) -> int:
		return floori(float(total) / COUNT) * number + mini(number, total % COUNT)

	func terms() -> String:
		var lines: Array[String] = []
		for i in range(1, mini(total, COUNT) + 1):
			lines.append("Pay %s after %d minutes." % [MoneyManager.euros(target(i) - target(i - 1)), i * INTERVAL / 60])
		return "\n".join(lines)

	func elapsed() -> int:
		return floori((Time.get_ticks_msec() - started_ms) / 1000.0)

	# Deadlines stay anchored to origination, even after partial or early payments.
	func schedule(seconds: int) -> Dictionary:
		var matured := mini(COUNT, floori(float(seconds) / INTERVAL))
		var overdue := maxi(0, target(matured) - paid)
		var next := matured + 1
		while next <= COUNT and target(next) <= maxi(paid, target(matured)):
			next += 1
		return {
			"overdue": overdue,
			"number": next,
			"due": target(next) - paid if next <= COUNT else 0,
			"seconds": next * INTERVAL - seconds if next <= COUNT else 0,
		}

var _loans: Dictionary[int, Loan] = {}


func _ready() -> void:
	Net.connection_closed.connect(func() -> void: _loans.clear())
	PlayerManager.player_left.connect(func(pd: PlayerData) -> void: _loans.erase(pd.player_id))
	var timer := Timer.new()
	add_child(timer)
	timer.timeout.connect(_check_reminders)
	timer.start(1.0)


func get_loan(player_id: int) -> Loan:
	return _loans.get(player_id)


func limit_for_trust(score: int) -> int:
	var limit := 0
	for threshold in LIMITS:
		if score < threshold:
			break
		limit = LIMITS[threshold]
	return limit


func loan_limit(id: int) -> int:
	var data := PlayerManager.get_player_by_id(id)
	return limit_for_trust(data.trust(PlayerData.MAFIA) if data else 0)


func borrow(player: Player, amount: int) -> void:
	var id := player.player_id
	if amount <= 0 or amount > loan_limit(id):
		return
	if not Net.is_server or _loans.has(id) or MoneyManager.get_held_money(id) > 0:
		return
	var loan := Loan.new(amount)
	_loans[id] = loan
	var receipt := _pay_out(player, amount)
	_sync(id)
	MessageManager.send_message_to(id, "Mafia", "Loan issued",
		"You borrowed %s. %s\nYou'll repay %s in total, including %s interest.\nBring cash to the bar at these times after borrowing.\n%s"
		% [MoneyManager.euros(amount), receipt, MoneyManager.euros(loan.total),
			MoneyManager.euros(loan.total - amount), loan.terms()])


func _pay_out(player: Player, amount: int) -> String:
	var inventory := player.inventory
	var id := player.player_id
	var remaining := _fill(inventory, &"briefcase", Briefcase.MAX_MONEY, amount)
	var receipt := ""
	if remaining < amount:
		receipt = "We put %s in your briefcase. " % MoneyManager.euros(amount - remaining)
	var loose := remaining
	remaining = _fill(inventory, &"cash", PlayerInventory.CASH_STACK_LIMIT, remaining)
	var origin := player.global_position if player.is_inside_tree() else player.position
	# Only the inventory owner can assign new stacks to empty slots.
	for _slot in inventory.item_slots.count(-1):
		if remaining <= 0:
			break
		var stack := mini(remaining, PlayerInventory.CASH_STACK_LIMIT)
		var cash := ItemManager.create_item_of_type(&"cash", { &"money": stack })
		if inventory.is_multiplayer_authority():
			_deliver(id, cash, origin)
		else:
			_deliver.rpc_id(inventory.get_multiplayer_authority(), id, cash, origin)
		remaining -= stack
	if loose > remaining:
		receipt += "You received %s in cash. " % MoneyManager.euros(loose - remaining)
	if remaining > 0:
		MoneyManager.spawn_cash_stacks(remaining, origin + Vector3.UP, Vector3.ZERO, id)
		receipt += "Pick up %s from the floor at the bar." % MoneyManager.euros(remaining)
	return receipt.strip_edges()


func _fill(inventory: PlayerInventory, type: StringName, limit: int, amount: int) -> int:
	for item_id in inventory.item_slots:
		if amount == 0:
			break
		if item_id == -1 or ItemManager.get_item_data(item_id, "type") != type:
			continue
		var current := int(ItemManager.get_item_data(item_id, "money", 0))
		var added := mini(amount, limit - current)
		if added > 0:
			ItemManager.set_and_sync_item_data(item_id, "money", current + added)
			amount -= added
	return amount


@rpc("authority", "call_remote", "reliable")
func _deliver(id: int, cash: int, position: Vector3) -> void:
	var player := PlayerManager.get_player_node_by_id(id)
	if player and player.inventory.try_add_item(cash):
		return
	# A slot may have filled in transit. Only the unstacked remainder is left.
	ItemManager.create_world_item_for(cash, position + Vector3.UP, Vector3.ZERO, Vector3.ZERO, id)


func repay(id: int, amount: int) -> void:
	var loan := get_loan(id)
	if not Net.is_server or loan == null or amount <= 0 or amount > loan.total - loan.paid:
		return
	if not MoneyManager.take_cash(id, amount):
		return
	loan.paid += amount
	var remaining := loan.total - loan.paid
	if remaining == 0:
		_loans.erase(id)
	_sync(id)
	MessageManager.send_message_to(id, "Mafia", "Payment received",
		"Paid %s. " % MoneyManager.euros(amount) +
		("We're square." if remaining == 0 else "You still owe %s." % MoneyManager.euros(remaining)))


func _check_reminders() -> void:
	if not Net.is_server:
		return
	for id in _loans:
		var loan := _loans[id]
		var bill := loan.schedule(loan.elapsed())
		if bill.due == 0 or bill.seconds > NOTICE or bill.number <= loan.last_notice:
			continue
		loan.last_notice = bill.number
		MessageManager.send_message_to(id, "Mafia", "Payment due soon",
			"Bring %s in cash to the bar within %d minutes. That covers everything due by then."
			% [MoneyManager.euros(bill.due), NOTICE / 60])


func request_update() -> void:
	if Net.is_client:
		_request_update.rpc_id(Net.SERVER_ID)


@rpc("any_peer", "call_remote", "reliable")
func _request_update() -> void:
	if Net.is_server:
		var pd := PlayerManager.get_player_by_peer_id(multiplayer.get_remote_sender_id())
		if pd:
			_sync(pd.player_id)


func _sync(id: int) -> void:
	var pd := PlayerManager.get_player_by_id(id)
	if not pd or pd.peer_id == multiplayer.get_unique_id():
		return
	var loan := get_loan(id)
	_receive.rpc_id(pd.peer_id, id, loan.principal if loan else 0, loan.paid if loan else 0,
		Time.get_ticks_msec() - loan.started_ms if loan else 0)


@rpc("authority", "call_remote", "reliable")
func _receive(id: int, principal: int, paid: int, elapsed_ms: int) -> void:
	if principal == 0:
		_loans.erase(id)
		return
	var loan := Loan.new(principal)
	loan.paid = paid
	loan.started_ms -= elapsed_ms
	_loans[id] = loan
