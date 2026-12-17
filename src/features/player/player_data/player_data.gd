class_name PlayerData
extends Node

signal player_name_changed(value: String)

@export var player_name: String:
	set(value):
		player_name = value
		player_name_changed.emit(value)
@export var player_id: int
@export var peer_id: int
const TRUST_MIN := -50
const TRUST_MAX := 100
const MAFIA := &"mafia"
const BANKERS := &"bankers"

@export var faction_trust: Dictionary = {}
var skin_color := Color.WHITE
var welfare := preload("res://src/features/city/kela/application/welfare_state.gd").new()


func trust(faction: StringName) -> int:
	return faction_trust.get(faction, 0)


func change_trust(faction: StringName, delta: int) -> void:
	if not Net.is_server or faction == &"":
		return
	faction_trust[faction] = clampi(trust(faction) + delta, TRUST_MIN, TRUST_MAX)


func _to_string() -> String:
	return "(%s, player_id: %s, peer_id: %s, is_local: %s)" % [name, player_id, peer_id, is_local()]


func set_own_name_to(new_name: String) -> void:
	assert(Net.is_client)
	assert(is_local())
	_rpc_set_name.rpc_id(Net.SERVER_ID, new_name)


func is_local() -> bool:
	if Net.is_server:
		return false
	return multiplayer.get_unique_id() == peer_id


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_name(new_name: String) -> void:
	assert(Net.is_server)
	player_name = new_name
