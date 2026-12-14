class_name FinancesUI
extends MarginContainer
## Finances tab: the local player's bank balance, mafia loan, cards and history.
##
## Rebuilds on show and whenever [MoneyManager] reports a change for the local player.

const Style := preload("res://src/features/hud/faction_style.gd")
const COLOR_POSITIVE := Color("#136344")
const COLOR_NEGATIVE := Color("#982c3e")
const COLOR_MUTED := Style.MUTED

@onready var _balance_label: Label = %BalanceLabel
@onready var _cards_container: VBoxContainer = %CardsContainer
@onready var _history_container: VBoxContainer = %HistoryContainer


func _ready() -> void:
	%Mafia.configure("Mafia", Style.HAT_ICON, Style.MAFIA, "No active loan")
	%Bank.configure("Bank", Style.BANK_ICON, Style.BANK, "Unavailable")
	var timer := Timer.new()
	add_child(timer)
	timer.timeout.connect(_refresh_loan)
	timer.start(0.5)
	visibility_changed.connect(_on_visibility_changed)
	MoneyManager.balance_changed.connect(func(_player_id: int, _balance: int) -> void: _refresh_if_visible())
	MoneyManager.history_changed.connect(func(_player_id: int) -> void: _refresh_if_visible())
	MoneyManager.card_changed.connect(func(_player_id: int) -> void: _refresh_if_visible())


## Rebuilds every section from the local player's current data.
func refresh() -> void:
	var player: Player = PlayerManager.get_local_player_node_or_null()
	if player == null:
		return
	var player_id := player.player_id
	_balance_label.text = MoneyManager.euros(MoneyManager.get_balance(player_id))
	_refresh_loan()
	_refresh_cards(player_id)
	_refresh_history(player_id)


## Rebuilds and asks the server for the latest history. Use when the tab is opened, so a
## client that missed earlier pushes still gets the full list.
func refresh_from_server() -> void:
	MafiaLoans.request_update()
	MoneyManager.request_history()
	refresh()


func _refresh_loan() -> void:
	if not is_visible_in_tree():
		return
	var player := PlayerManager.get_local_player_node_or_null()
	if player:
		_show_loan(MafiaLoans.get_loan(player.player_id))


func _show_loan(loan: MafiaLoans.Loan) -> void:
	if loan == null:
		%Mafia.show_status("No active loan")
		return
	var bill := loan.schedule(loan.elapsed())
	%Mafia.show_payment(loan.principal, loan.paid, loan.total, bill, bill.seconds <= MafiaLoans.NOTICE)


func _refresh_if_visible() -> void:
	if visible:
		refresh()


func _on_visibility_changed() -> void:
	if visible:
		refresh_from_server()


func _refresh_cards(player_id: int) -> void:
	for child in _cards_container.get_children():
		child.queue_free()

	var ids := MoneyManager.get_card_item_ids(player_id)
	if ids.is_empty():
		_add_card("No debit card")
		return

	for item_id: int in ids:
		var number := MoneyManager.get_card_number(item_id)
		var text := "Debit card •••• %04d" % number
		if _card_is_held(player_id, item_id):
			text += "  (in hand)"
		_add_card(text)


func _add_card(text: String) -> void:
	var label := _make_label(text, COLOR_MUTED)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cards_container.add_child(label)


# True when the card is the local player's actively equipped item.
func _card_is_held(player_id: int, item_id: int) -> bool:
	var player: Player = PlayerManager.get_player_node_by_id(player_id)
	if player == null or player.inventory == null:
		return false
	return player.inventory.get_active_item_id() == item_id


func _refresh_history(player_id: int) -> void:
	for child in _history_container.get_children():
		child.queue_free()

	var entries := MoneyManager.get_history(player_id)
	if entries.is_empty():
		_history_container.add_child(_make_label("No transactions yet.", COLOR_MUTED))
		return

	# Newest first.
	for i in range(entries.size() - 1, -1, -1):
		var entry: Dictionary = entries[i]
		var amount: int = entry.get("amount", 0)
		var label: String = entry.get("label", "")
		var time: int = entry.get("time", 0)
		var sign := "+" if amount >= 0 else "-"
		var color := COLOR_POSITIVE if amount >= 0 else COLOR_NEGATIVE
		_history_container.add_child(
			_make_row(
				_format_time(time), label,
				sign + MoneyManager.euros(absi(amount)),
				color,
			)
		)


func _make_label(text: String, color: Color = Color(0, 0, 0, 0)) -> Label:
	var label := Label.new()
	label.text = text
	if color != Color(0, 0, 0, 0):
		label.add_theme_color_override("font_color", color)
	return label


func _make_row(time: String, left_text: String, right_text: String, right_color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)

	var timestamp := _make_label(time, COLOR_MUTED)
	timestamp.add_theme_font_size_override("font_size", 14)
	row.add_child(timestamp)
	var left := _make_label(left_text)
	left.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)

	var right := _make_label(right_text, right_color)
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(right)

	return row


func _format_time(unix_time: int) -> String:
	if unix_time <= 0:
		return "--:--"
	var dt := Time.get_datetime_dict_from_unix_time(unix_time)
	return "%02d:%02d" % [dt.hour, dt.minute]
