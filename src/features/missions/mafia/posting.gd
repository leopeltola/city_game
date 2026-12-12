extends Interactable

const Job := preload("res://src/features/missions/mafia/job.gd")
enum Action { NONE, COPY, CLAIM, TRADE }

signal requested(id: int, action: Action, held: int)

var slot: int
var job: Job


func _ready() -> void:
	add_to_group("mafia_postings")
	$Note/Label3D.font_size = 19
	job.changed.connect(_refresh)
	if job.target_id:
		var target := PlayerManager.get_player_by_id(job.target_id)
		if target:
			_watch_target(target)
		else:
			PlayerManager.player_added.connect(_watch_target)
	_refresh()


func _watch_target(player: PlayerData) -> void:
	if player.player_id != job.target_id:
		return
	player.player_name_changed.connect(_rename_target)
	_rename_target(player.player_name)


func _rename_target(value: String) -> void:
	job.target_name = value
	job.changed.emit()


func _refresh() -> void:
	var local := PlayerManager.get_local_player_or_null()
	%Note.text = job.paper_text(local.player_id if local else 0)


func action_for(player: Player) -> Action:
	if not active or player == null or player.is_ragdolled or player.player_id == job.target_id:
		return Action.NONE
	if job.completed(player.player_id):
		return Action.CLAIM
	var held := player.inventory.get_active_item_id()
	var equipped := player.get_equipped_item()
	if held != -1:
		if equipped and equipped.item_id == held and job.matches_item(player.player_id, held):
			return Action.TRADE
		return Action.NONE
	if equipped and not equipped is FistsEquip:
		return Action.NONE
	for item in player.inventory.get_item_ids():
		if ItemManager.get_item_data(item, &"job_id", -1) == job.id:
			return Action.NONE
	return Action.COPY


func get_prompt(player_id: int) -> String:
	var player := PlayerManager.get_player_node_by_id(player_id)
	match action_for(player):
		Action.CLAIM: return "Collect cash"
		Action.TRADE: return "Hand in"
		Action.COPY: return "Take a copy"
	return ""


func can_interact(player_id: int) -> bool:
	return action_for(PlayerManager.get_player_node_by_id(player_id)) != Action.NONE


func interact(player_id: int) -> void:
	var player := PlayerManager.get_player_node_by_id(player_id)
	var action := action_for(player)
	if action != Action.NONE:
		requested.emit(job.id, action, player.inventory.get_active_item_id())
