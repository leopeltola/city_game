class_name PizzaMissionBoard
extends Node3D
## The server posts orders and consumes each note on the first valid claim.

const DELIVERY_NOTE := preload("res://src/features/interior/pizzeria/pizza_delivery_note.tscn")
const MAX_CLAIM_DISTANCE := 3.0

@export var reward_min := 70
@export var reward_max := 150

var _orders: Array[PizzaDeliveryNote] = []
var _next_order_id := 0

@onready var _spawner: MultiplayerSpawner = %NoteSpawner
@onready var _refill_timer: Timer = %RefillTimer
@onready var _slots: Array[Node] = %NoteSlots.get_children()


func _ready() -> void:
	_spawner.spawn_function = _spawn_note
	if not Net.is_server:
		return
	_orders.resize(_slots.size())
	_refill_timer.timeout.connect(_refill_one_slot)
	# Destinations register during ready, and clients resume processing on game start.
	await get_tree().process_frame
	for slot in _orders.size():
		_post_order(slot)


func _post_order(slot: int) -> void:
	var locations := MissionLocation.get_all().filter(
		func(location: MissionLocation) -> bool: return location.active
	)
	if locations.is_empty():
		return

	# Prefer destinations with fewer open orders, with random ties.
	var order_counts: Dictionary[StringName, int] = {}
	for order in _orders:
		if order != null:
			order_counts[order.destination] = order_counts.get(order.destination, 0) + 1
	locations.shuffle()
	var destination: MissionLocation = locations[0]
	for location: MissionLocation in locations:
		if order_counts.get(location.location_name, 0) < order_counts.get(destination.location_name, 0):
			destination = location

	_next_order_id += 1
	_orders[slot] = _spawner.spawn({
		"slot": slot,
		"id": _next_order_id,
		"destination": destination.location_name,
		"reward": randi_range(reward_min, reward_max),
	}) as PizzaDeliveryNote


func _spawn_note(data: Dictionary) -> Node:
	var note := DELIVERY_NOTE.instantiate() as PizzaDeliveryNote
	note.name = "Order_%d" % data["id"]
	note.slot = data["slot"]
	note.order_id = data["id"]
	note.destination = data["destination"]
	note.reward = data["reward"]
	note.transform = (_slots[note.slot] as Marker3D).transform
	note.claim_requested.connect(_request_claim)
	return note


func _request_claim(slot: int, order_id: int, box_id: int) -> void:
	if Net.is_client:
		_rpc_claim_order.rpc_id(1, slot, order_id, box_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_claim_order(slot: int, order_id: int, box_id: int) -> void:
	if not Net.is_server or slot < 0 or slot >= _orders.size():
		return
	var note := _orders[slot]
	if note == null or note.order_id != order_id or not note.active:
		return

	var data := PlayerManager.get_player_by_peer_id(multiplayer.get_remote_sender_id())
	if data == null:
		return
	var player := PlayerManager.get_player_node_by_id(data.player_id)
	if player == null or player.global_position.distance_to(note.global_position) > MAX_CLAIM_DISTANCE:
		return
	if box_id < 0 or note.get_claimable_box_id(player) != box_id:
		return

	_orders[slot] = null
	note.queue_free()
	# Write the destination last so the note appears with its reward already set.
	ItemManager.set_and_sync_item_data(box_id, &"reward", note.reward)
	ItemManager.set_and_sync_item_data(box_id, &"location", note.destination)
	if _refill_timer.is_stopped():
		_refill_timer.start()


func _refill_one_slot() -> void:
	var slot := _orders.find(null)
	if slot == -1:
		return
	_post_order(slot)
	if _orders.has(null):
		_refill_timer.start()
