extends Node
## Run with godot --headless res://tests/mafia_loans.tscn

class TestDropper extends ItemDropper:
	func _ready() -> void:
		pass


class Borrower extends Player:
	var held: ItemEquip

	func get_equipped_item() -> ItemEquip:
		return held


func _ready() -> void:
	Net.is_connected = true
	assert(MoneyManager.euros(999) == "999€")
	assert(MoneyManager.euros(4000) == "4 000€")
	assert(MoneyManager.euros(-1234567) == "-1 234 567€")
	assert("Pay 1 200€ after 5 minutes." in MafiaLoans.Loan.new(4000).terms())
	get_tree().create_timer(5).timeout.connect(get_tree().quit.bind(1))
	var loan := MafiaLoans.Loan.new(1000)
	assert(loan.total == 1200)
	assert(loan.schedule(0).seconds == 300)
	assert(loan.schedule(180).due == 300)
	loan.paid = 40
	assert(loan.schedule(299).due == 260)
	assert(loan.schedule(300).overdue == 260)
	assert(loan.schedule(480).due == 560)
	loan.paid = 850
	assert(loan.schedule(301).seconds == 599)
	assert(loan.schedule(301).due == 50)
	assert(loan.schedule(1200).overdue == 350)
	assert(loan.schedule(1300).due == 0)
	loan.paid = 1200
	assert(loan.schedule(1200).overdue == 0)
	var odd := MafiaLoans.Loan.new(123)
	assert(odd.total == 148)
	assert(MafiaLoans.Loan.new(101).terms() == (
		"Pay 31€ after 5 minutes.\nPay 31€ after 10 minutes.\n"
		+ "Pay 30€ after 15 minutes.\nPay 30€ after 20 minutes."))
	for amount in range(1, 4001):
		var offer := MafiaLoans.Loan.new(amount)
		assert(offer.target(4) == offer.total)
		for i in 4:
			offer.paid = offer.target(i)
			assert(offer.schedule(i * 300).due == offer.target(i + 1) - offer.paid)
	_test_trust()
	assert(await _test_cash())
	print("Mafia loan tests passed")
	get_tree().quit()


func _test_trust() -> void:
	var data := PlayerData.new()
	assert(data.trust(PlayerData.MAFIA) == 0)
	data.change_trust(PlayerData.MAFIA, 5)
	data.change_trust(PlayerData.BANKERS, -2)
	assert(data.trust(PlayerData.MAFIA) == 5)
	assert(data.trust(PlayerData.BANKERS) == -2)
	data.change_trust(PlayerData.MAFIA, 1000)
	assert(data.trust(PlayerData.MAFIA) == PlayerData.TRUST_MAX)
	data.change_trust(PlayerData.MAFIA, -2000)
	assert(data.trust(PlayerData.MAFIA) == -50)
	data.player_id = 42
	PlayerManager._player_data[42] = data
	assert(MafiaLoans.loan_limit(42) == 0)
	data.change_trust(PlayerData.MAFIA, -PlayerData.TRUST_MIN + 20)
	assert(MafiaLoans.loan_limit(42) == 10000)
	for role in ["lender", "bounty_fixer", "police"]:
		var scene := load("res://src/features/npc/%s/%s.tscn" % [role, role]) as PackedScene
		var npc := scene.instantiate() as Npc
		npc.cash = 0
		if role == "police":
			npc.set("key_drop_chance", 0.0)
		npc._on_hit_received(1.0, 42)
		npc._on_hit_received(1.0, 42)
		npc.free()
	assert(data.trust(PlayerData.MAFIA) == 12)
	assert(data.trust(PlayerData.BANKERS) == -6)
	assert(MafiaLoans.loan_limit(42) == 4000)
	PlayerManager._player_data.erase(42)
	data.free()
	assert(MafiaLoans.limit_for_trust(-10) == 0)
	assert(MafiaLoans.limit_for_trust(-9) == 4000)
	assert(MafiaLoans.limit_for_trust(100) == 50000)
	var previous := 0
	for threshold in MafiaLoans.LIMITS:
		assert(MafiaLoans.limit_for_trust(threshold - 1) == previous)
		previous = MafiaLoans.LIMITS[threshold]
		assert(MafiaLoans.limit_for_trust(threshold) == previous)


func _test_cash() -> bool:
	var player := Borrower.new()
	PlayerManager._player_nodes[0] = player
	var inventory := PlayerInventory.new()
	inventory.player = player
	player.inventory = inventory
	var dropper := TestDropper.new()
	dropper.name = "ItemDropper"
	inventory.add_child(dropper)
	add_child(inventory)
	MafiaLoans.borrow(player, 4001)
	MafiaLoans.borrow(player, 0)
	assert(MafiaLoans.get_loan(0) == null)
	MafiaLoans.borrow(player, 4000)
	var loan := MafiaLoans.get_loan(0)
	assert(loan.total == 4800 and loan.schedule(0).due == 1200)
	for id in inventory.item_slots:
		assert(ItemManager.get_item_data(id, "money") == 1000)
	MafiaLoans.borrow(player, 100)
	assert(MafiaLoans.get_loan(0) == loan)
	var cash := ItemEquip.new()
	cash.item_id = inventory.get_active_item_id()
	cash.item_type = ItemManager.get_item_type(&"cash")
	player.held = cash
	assert(MoneyManager.get_held_money(0) == 1000)
	MafiaLoans.repay(0, 1001)
	assert(loan.paid == 0)
	MafiaLoans.repay(0, 40)
	assert(MoneyManager.get_held_money(0) == 960)
	loan.started_ms -= 180000
	MafiaLoans._check_reminders()
	MafiaLoans._check_reminders()
	var messages := MessageManager.get_messages_for_player(0)
	assert(messages.size() == 3 and "1 160€" in messages.back().msg)
	for i in 4:
		inventory.active_index = i
		cash.item_id = inventory.get_active_item_id()
		MafiaLoans.repay(0, MoneyManager.get_held_money(0))
	assert(loan.paid == 4000)
	cash.item_id = ItemManager.create_item_of_type(&"cash", { &"money": 800 })
	assert(inventory.try_add_item(cash.item_id))
	MafiaLoans.repay(0, 800)
	assert(MafiaLoans.get_loan(0) == null)
	assert(inventory.get_active_item_id() == -1)
	player.held = null
	var case_id := ItemManager.create_item_of_type(&"briefcase", { &"money": 49500 })
	assert(inventory.try_add_item(case_id))
	MafiaLoans.borrow(player, 100)
	assert(ItemManager.get_item_data(case_id, "money") == 49600)
	assert(inventory.item_slots.count(-1) == 3)
	cash.item_id = case_id
	cash.item_type = ItemManager.get_item_type(&"briefcase")
	player.held = cash
	MafiaLoans.repay(0, 120)
	assert(MafiaLoans.get_loan(0) == null)
	assert(ItemManager.get_item_data(case_id, "money") == 49480)
	player.held = null
	var partial := ItemManager.create_item_of_type(&"cash", { &"money": 800 })
	assert(inventory.try_add_item(partial))
	for i in 2:
		assert(inventory.try_add_item(ItemManager.create_item_of_type(&"jail_key")))
	assert(not inventory.has_free_slot())
	var floor_items := Node3D.new()
	add_child(floor_items)
	var spawner := ItemMultiplayerSpawner.new()
	add_child(spawner)
	spawner.spawn_path = spawner.get_path_to(floor_items)
	MafiaLoans.borrow(player, 2020)
	assert(MafiaLoans.get_loan(0).total == 2424)
	assert(ItemManager.get_item_data(case_id, "money") == 50000)
	assert(ItemManager.get_item_data(partial, "money") == 1000)
	await get_tree().create_timer(MoneyManager.BILL_SPAWN_DELAY + 0.1).timeout
	assert(floor_items.get_child_count() == 2)
	assert(ItemManager.get_item_data(floor_items.get_child(0).item_id, "money") == 1000)
	assert(ItemManager.get_item_data(floor_items.get_child(1).item_id, "money") == 300)
	assert("1 300€" in MessageManager.get_messages_for_player(0).back().msg)
	PlayerManager._player_nodes.clear()
	cash.free()
	inventory.free()
	player.free()
	return true
