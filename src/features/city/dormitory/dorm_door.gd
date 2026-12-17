extends Node3D

## Wooden impact played when the door opens or closes. _rpc_set_door already runs on
## every peer, so no additional networking is needed.
const DOOR_SFX: AudioStream = preload("res://assets/sfx/kenney_impacts/impactWood_medium_000.ogg")
const CASH_SFX: AudioStream = preload("res://assets/sfx/slot_machine/cash_register.ogg")

@export var owner_id: int:
	set(value):
		owner_id = value
		if is_node_ready():
			_update_claim()
@export var door_handle: Node3D
@export var door_lock: Node3D

const Profile = preload("res://src/features/crime/lock_picking/lock_profile.gd")
@export var lock_profile: Profile = Profile.new()
var picking := preload("res://src/features/crime/lock_picking/pick_session.gd").new()

var price: int = 1000

var is_open = false
var locked = false

@onready var animation_player = %AnimationPlayer


func _ready():
	_update_claim()
	picking.name = "Picking"
	add_child(picking)
	picking.unlocked.connect(func(): locked = false)
	door_handle.interacted.connect(_on_interacted)
	door_lock.interacted.connect(_on_lock_used)


func get_owner_id():
	return owner_id


func get_price():
	return price


func _on_interacted(player_id: int) -> void:
	if owner_id > 0 and not locked:
		_rpc_request_open.rpc_id(1)
	elif owner_id < 0:
		if MoneyManager.pay(player_id, price, "Bought an apartment"):
			Audio.play_sfx_3d(CASH_SFX, global_position, -6.0, 25.0, true)
			_rpc_request_claim.rpc_id(1, player_id)


func _on_lock_used(player_id: int) -> void:
	if player_id == owner_id:
		_rpc_request_lock.rpc_id(1)
	elif locked:
		picking.request()


@rpc("any_peer", "reliable", "call_local")
func _rpc_request_lock():
	if not multiplayer.is_server() or is_open:
		return
	var user: PlayerData = PlayerManager.get_player_by_peer_id(multiplayer.get_remote_sender_id())
	if user and user.player_id == owner_id:
		locked = not locked


@rpc("any_peer", "reliable")
func _rpc_request_claim(claimer_id):
	if owner_id < 0:
		_rpc_sync_claim.rpc(claimer_id)


@rpc("authority", "reliable", "call_local")
func _rpc_sync_claim(claimer_id):
	owner_id = claimer_id


func _update_claim() -> void:
	door_handle.claimed = owner_id > 0
	door_lock.claimed = owner_id > 0


@rpc("any_peer", "reliable")
func _rpc_request_open() -> void:
	if not is_multiplayer_authority() or locked:
		return
	_open_door()


## Server-side: forces the door to [param open] (police opening/closing it on a suspect).
func set_open(open: bool) -> void:
	if not is_multiplayer_authority() or is_open == open:
		return
	is_open = open
	_rpc_set_door.rpc(is_open)


func _open_door() -> void:
	if is_open:
		_rpc_set_door.rpc(false)
		is_open = false
	else:
		_rpc_set_door.rpc(true)
		is_open = true


@rpc("authority", "call_local", "reliable")
func _rpc_set_door(open: bool) -> void:
	is_open = open
	door_lock.set_open(open)
	Audio.play_sfx_3d(DOOR_SFX, global_position, -4.0, 25.0)
	if open:
		animation_player.play("open")
		door_handle.set_open(true)
		%NavigationLink3D.enabled = true
	else:
		animation_player.play_backwards("open")
		door_handle.set_open(false)
		%NavigationLink3D.enabled = true
