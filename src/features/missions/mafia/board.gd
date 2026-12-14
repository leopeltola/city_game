extends Node3D
## Server owns postings and settlement. The spawner also reconstructs open
## jobs for late joiners. A slot can be reused, but a posting ID cannot.

const Job := preload("res://src/features/missions/mafia/job.gd")
const Posting := preload("res://src/features/missions/mafia/posting.gd")
const PAPER := preload("res://src/features/missions/mafia/posting.tscn")
const CASH_SOUND := preload("res://assets/sfx/slot_machine/cash_register.ogg")

@export_range(0, 5) var opening_jobs := 2
@export_range(1, 600) var interval_seconds := 60.0
@export_range(0, 1) var named_target_chance := 0.9
@export var target_bonus := 50

var _next_id := 0
var _postings: Dictionary[int, Posting] = {}
var _last_copy: Dictionary[int, int] = {}

@onready var _slots := %NoteSlots.get_children()
@onready var _spawner: MultiplayerSpawner = %NoteSpawner


func _ready() -> void:
	_spawner.spawn_function = _spawn_posting
	if not Net.is_server:
		return
	PlayerManager.player_landed_hit.connect(_on_hit)
	PlayerManager.player_left.connect(_on_player_left)
	await get_tree().process_frame
	for i in opening_jobs:
		_post_random()
	%RefillTimer.one_shot = false
	%RefillTimer.timeout.connect(_post_random)
	%RefillTimer.start(interval_seconds)


func _post_random() -> void:
	var available := range(_slots.size())
	var kinds := Job.Kind.values()
	var players := PlayerManager.get_players()
	var targets: Dictionary[int, int] = {}
	for player in players:
		targets[player.player_id] = 0
	if players.size() < 2:
		for kind in Job.PLAYER_JOBS:
			kinds.erase(kind)
	for note: Posting in _postings.values():
		available.erase(note.slot)
		kinds.erase(note.job.kind)
		if targets.has(note.job.target_id):
			targets[note.job.target_id] += 1
	if available.is_empty() or kinds.is_empty():
		return
	var kind: int = kinds.pick_random()
	var goal := randi_range(3, 10) if kind in Job.COUNTED else 1
	var reward := Job.base_reward(kind, goal) + randi_range(0, 4) * 10
	var target: PlayerData
	if kind in Job.PLAYER_JOBS and kind != Job.Kind.HIT_OR_DOWN and randf() < named_target_chance:
		# Spread contracts across the roster, choosing randomly among ties.
		players.shuffle()
		for player in players:
			if target == null or targets[player.player_id] < targets[target.player_id]:
				target = player
		reward += target_bonus
	_next_id += 1
	_spawner.spawn({
		"id": _next_id, "slot": available.pick_random(), "kind": kind,
		"goal": goal, "reward": reward,
		"target_id": target.player_id if target else 0,
		"target_name": target.player_name if target else "",
	})


func _on_player_left(player: PlayerData) -> void:
	_last_copy.erase(player.player_id)
	# Allow time to redeem existing photos and completed hits before retiring
	# jobs that can no longer be started. Never transfer progress to a new target.
	for note: Posting in _postings.values():
		if note.job.target_id == player.player_id:
			get_tree().create_timer(interval_seconds).timeout.connect(note.queue_free)


func _spawn_posting(data: Dictionary) -> Node:
	var note := PAPER.instantiate() as Posting
	note.job = Job.new(data.id, data.kind, data.goal, data.reward, data.target_id, data.target_name)
	note.name = "Job_%d" % data.id
	note.slot = data.slot
	note.transform = _slots[note.slot].transform
	note.requested.connect(_request)
	_postings[data.id] = note
	note.tree_exiting.connect(func(): _postings.erase(data.id))
	return note


func _on_hit(attacker: int, target: Humanoid, down: bool) -> void:
	if not (target is Police or target is Player):
		return
	var victim := (target as Player).player_id if target is Player else 0
	for note: Posting in _postings.values():
		var job := note.job
		if job.record_hit(attacker, victim, target is Police, down):
			var data := PlayerManager.get_player_by_id(attacker)
			_progress.rpc_id(data.peer_id, job.id, attacker, job.progress(attacker))


@rpc("authority", "call_remote", "reliable")
func _progress(id: int, player_id: int, count: int) -> void:
	if _postings.has(id):
		_postings[id].job.update_progress(player_id, count)


func _request(id: int, action: int, held: int) -> void:
	_use.rpc_id(1, id, action, held)


@rpc("any_peer", "call_remote", "reliable")
func _use(id: int, action: int, held: int) -> void:
	if not Net.is_server or not _postings.has(id) or action == Posting.Action.NONE:
		return
	var data := PlayerManager.get_player_by_peer_id(multiplayer.get_remote_sender_id())
	if data == null:
		return
	var player := PlayerManager.get_player_node_by_id(data.player_id)
	var note := _postings[id]
	if player == null or player.global_position.distance_to(note.global_position) > 3.0:
		return
	if held != player.inventory.get_active_item_id() or action != note.action_for(player):
		return

	var job := note.job
	if action == Posting.Action.COPY:
		# Cover repeated inputs before the new slot replicates back.
		var now := Time.get_ticks_msec()
		if now - int(_last_copy.get(data.player_id, -1000)) < 1000:
			return
		_last_copy[data.player_id] = now
		var copy := ItemManager.create_item_of_type(&"job_copy", {&"job_id": id})
		_receive.rpc_id(data.peer_id, copy)
		return

	# Retire synchronously before touching items, including on simultaneous claims.
	_postings.erase(id)
	note.queue_free()
	if action == Posting.Action.TRADE:
		ItemManager.destroy_item(held)
	var cash := ItemManager.create_item_of_type(&"cash", {&"money": job.reward})
	data.change_trust(PlayerData.MAFIA, 5)
	_receive.rpc_id(data.peer_id, cash)


## Slots belong to the receiving client. Creation and destruction arrive first
## on the same reliable channel, so a surrendered item frees its slot.
@rpc("authority", "call_remote", "reliable")
func _receive(item_id: int) -> void:
	var player := PlayerManager.get_local_player_node_or_null()
	var pos := to_global(Vector3(0, 1, 0.6))
	if ItemManager.get_item_data(item_id, &"type") == "cash":
		Audio.play_sfx_3d(CASH_SOUND, pos, -6.0, 25.0, true)
	if player == null or not player.inventory.try_add_item(item_id):
		ItemManager.create_world_item_for(item_id, pos)
