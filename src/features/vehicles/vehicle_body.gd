class_name Vehicle
extends RigidBody3D
## Shared base for rideable physics vehicles: rider attachment, the single
## controller model (the rider's peer simulates the vehicle, the server does while
## it is parked) and the state replication that keeps every other peer eased
## toward the controller.
##
## Rider assignment is server-arbitrated: clients request a board/dismount and only
## the server broadcasts [method _rpc_set_rider], so two players racing for the same
## vehicle can never both attach.
##
## Subclasses override [method _physics_process] and [method _unhandled_input] to
## add their own controls and must call super() in both so rider handling and
## replication keep working.

const SERVER_ID := 1

@export var sync_interval: float = 1.0 / 30.0
## How quickly a remote vehicle converges on the broadcast state.
@export var correction_speed: float = 12.0
@export var rider_animation: String

## Optional wrist targets assigned by vehicles with a steering assembly.
var left_grip: Marker3D
var right_grip: Marker3D

var rider_id: int = 0 # player_id; 0 = no one
var has_rider: bool:
	get:
		return rider_id != 0

## Latest state from the controller: written locally by it, received by everyone
## else and eased toward in _follow.
var net_position: Vector3
var net_rotation: Vector3
var net_linear_velocity: Vector3
var net_angular_velocity: Vector3
var has_net := false
var _send_timer := 0.0
## True once a dismount has been requested, so auto-dismounting a ragdolled rider does
## not spam the server every physics frame while the round-trip lands.
var _dismount_requested := false


func _ready() -> void:
	# Keep simulating so a parked vehicle doesn't fall asleep on remote peers.
	can_sleep = false
	net_position = global_position
	net_rotation = global_rotation
	PlayerManager.player_left.connect(_on_player_left)


# A rider leaving mid-ride would otherwise leave rider_id pointing at a freed
# player: no peer is controller and the vehicle is orphaned. The server clears it.
func _on_player_left(data: PlayerData) -> void:
	if multiplayer.is_server() and data.player_id == rider_id:
		_server_set_rider(0)


func _physics_process(delta: float) -> void:
	if _is_controller():
		# A rider can be ragdolled by a hit that never touched the vehicle (e.g. a
		# melee hit on the player). Detach them, or the RemoteTransform3D keeps
		# pinning the ragdoll to the deck and the rider cannot stand up in place.
		var rider := get_rider()
		if rider != null and rider.is_ragdolled:
			_stop_riding()
		_publish(delta)
	else:
		_follow(delta)


func _unhandled_input(event: InputEvent) -> void:
	# Only the rider's peer may dismount.
	if has_rider and _is_controller() and event.is_action_pressed("e"):
		_stop_riding()


# The peer that simulates the vehicle: the rider's peer while ridden, otherwise
# the server. Exactly one peer satisfies this, so peers never fight over it.
func _is_controller() -> bool:
	if rider_id > 0:
		var data := PlayerManager.get_player_by_id(rider_id)
		return data != null and data.peer_id == multiplayer.get_unique_id()
	return Net.is_server


# Captures the state and forwards it on an interval. A client hands its state to
# the server, which relays it on to the other clients.
func _publish(delta: float) -> void:
	net_position = global_position
	net_rotation = global_rotation
	net_linear_velocity = linear_velocity
	net_angular_velocity = angular_velocity

	_send_timer += delta
	if _send_timer < sync_interval or multiplayer.multiplayer_peer == null:
		return
	_send_timer = 0.0
	_rpc_sync_state.rpc(net_position, net_rotation, net_linear_velocity, net_angular_velocity)


# Eases toward the latest state and coasts at the broadcast velocity.
func _follow(delta: float) -> void:
	if not has_net:
		return
	var k := 1.0 - exp(-correction_speed * delta)
	global_position = global_position.lerp(net_position, k)
	global_basis = global_basis.slerp(Basis.from_euler(net_rotation), k)
	linear_velocity = net_linear_velocity
	angular_velocity = net_angular_velocity


## The rider's player node, or null while parked.
func get_rider() -> Player:
	if rider_id == 0:
		return null
	return PlayerManager.get_player_node_by_id(rider_id)


func get_prompt(player_id: int) -> String:
	return "Ride" if not has_rider else ""


func can_interact(player_id: int) -> bool:
	return not has_rider


func interact(player_id: int) -> void:
	if multiplayer.is_server():
		_server_set_rider(player_id)
	else:
		_rpc_request_ride.rpc_id(SERVER_ID, player_id)


func _stop_riding() -> void:
	if _dismount_requested:
		return
	_dismount_requested = true
	if multiplayer.is_server():
		_server_set_rider(0)
	else:
		_rpc_request_ride.rpc_id(SERVER_ID, 0)


# Board/dismount request from a client. The server is the only arbiter of rider
# state, so two players racing for the same vehicle can never both attach (which
# used to leave each rider's peer believing the *other* one was the controller).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_ride(player_id: int) -> void:
	if not multiplayer.is_server():
		return
	if player_id > 0:
		var data := PlayerManager.get_player_by_id(player_id)
		# Only let a peer claim a player that it actually owns.
		if data == null or data.peer_id != multiplayer.get_remote_sender_id():
			return
	_server_set_rider(player_id)


# Server-only: validates and then broadcasts the one authoritative rider state.
func _server_set_rider(player_id: int) -> void:
	if player_id > 0:
		if has_rider and rider_id != player_id:
			return # already occupied; first rider wins
		if PlayerManager.get_player_by_id(player_id) == null:
			return
	_rpc_set_rider.rpc(player_id)


# Applies a state from the network. The server relays a client's state so the
# other clients receive it too; the controller ignores its own echo.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_sync_state(pos: Vector3, rot: Vector3, lin: Vector3, ang: Vector3) -> void:
	if not _is_controller():
		net_position = pos
		net_rotation = rot
		net_linear_velocity = lin
		net_angular_velocity = ang
		has_net = true
	if multiplayer.is_server():
		_rpc_sync_state.rpc(pos, rot, lin, ang)


# The single place rider state is applied, in order, on every peer. Idempotent:
# whoever the server names is attached, and any previous rider is released.
@rpc("any_peer", "call_local", "reliable")
func _rpc_set_rider(player_id: int) -> void:
	if rider_id == player_id:
		return
	var previous := get_rider()
	if previous:
		previous.in_vehicle = false
		# The RemoteTransform3D forced the vehicle's full tilt onto the rider, so
		# level them back to a yaw-only rotation or they stand up skewed. Skip while
		# ragdolled: a crash detaches after the flop has already started, and
		# ActorRagdoll levels them when the flop ends.
		if not previous.is_ragdolled:
			previous.global_rotation = Vector3(0.0, global_rotation.y, 0.0)
	rider_id = player_id
	_dismount_requested = false
	var net_id := SERVER_ID
	if player_id > 0:
		var data := PlayerManager.get_player_by_id(player_id)
		if data:
			net_id = data.peer_id # player net id
	set_multiplayer_authority(net_id)
	var player := get_rider()
	if player:
		%RemoteTransform3D.remote_path = player.get_path()
		player.board_vehicle(rider_animation, left_grip, right_grip)
	else:
		%RemoteTransform3D.remote_path = ""
