extends Interactable

@onready var officer: Police = get_parent()


func get_prompt(player_id: int) -> String:
	return "Ask to follow" if can_interact(player_id) else ""


func can_interact(player_id: int) -> bool:
	return active and not officer.is_ragdolled and not CrimeManager.is_player_wanted(player_id)


func interact(player_id: int) -> void:
	if Net.is_client and can_interact(player_id):
		_request_follow.rpc_id(Net.SERVER_ID)


@rpc("any_peer", "call_remote", "reliable")
func _request_follow() -> void:
	if not Net.is_server:
		return
	var data := PlayerManager.get_player_by_peer_id(multiplayer.get_remote_sender_id())
	if data == null or not can_interact(data.player_id):
		return
	var player := PlayerManager.get_player_node_by_id(data.player_id)
	if is_instance_valid(player) and player.global_position.distance_to(officer.global_position) <= 3.0:
		officer.start_following(player)
