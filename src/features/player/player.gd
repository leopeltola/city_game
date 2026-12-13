class_name Player
extends Humanoid
## The locally-controlled player character. Adds identity (player_id / PlayerData),
## mouse-look, the camera, stamina, HUD wiring and the full slot inventory on top of
## the shared Humanoid base.

@export var jump_sfx: AudioStream

@export var player_id := 0:
	set(val):
		player_id = val
		if player_id == 0:
			return
		is_local = player_data.is_local()
var player_data: PlayerData:
	get:
		return PlayerManager.get_player_by_id(player_id)

@export var mouse_sensitivity: float = 0.003
## Fraction of the normal head tracking applied while riding.
@export_range(0.0, 1.0) var riding_head_look_weight: float = 0.25

# The mounted view is aimed down enough to keep the handlebars in frame.
const RIDING_LOOK_CENTER := deg_to_rad(-15.0)
const RIDING_LOOK_DOWN := deg_to_rad(24.0)
const RIDING_PULL_UP := deg_to_rad(105.0)
const RIDING_VIEW_LEAD := deg_to_rad(5.0)

@export_group("Stamina")
@export var max_stamina: float = 100.0
## Stamina drained per second while sprinting (~4.5 seconds of continuous sprinting).
@export var stamina_drain_rate: float = 22.0
## Stamina recovered per second when not sprinting (~2.5 seconds to full recovery).
@export var stamina_regen_rate: float = 40.0

var stamina: float = 100.0
## Vertical mouse drag relative to level. Positive drag pitches the vehicle itself.
var _riding_drag := 0.0
var riding_pitch_input: float:
	get:
		# Give the rider finer control as the deck approaches the tipping point.
		var high_pull := maxf(_riding_drag - deg_to_rad(20.0), 0.0)
		return _riding_drag - high_pull * 0.6

## Set by vehicles when boarding/leaving. Locks all normal player movement etc stuff
var in_vehicle: bool = false:
	set(val):
		if in_vehicle == val:
			return
		in_vehicle = val
		locomotion.disabled = in_vehicle
		network_sync.disabled = in_vehicle
		equipment.set_stowed(in_vehicle)
		if _head_look != null:
			var weight_scale := riding_head_look_weight if in_vehicle else 1.0
			_head_look.influence = _head_look_weight * weight_scale
		_riding_drag = 0.0
		if in_vehicle:
			sight_pivot.rotation.x = RIDING_LOOK_CENTER
		else:
			sight_pivot.rotation.x = minf(sight_pivot.rotation.x - RIDING_LOOK_CENTER, 0.0)
			animator.clear_idle_override()
			_clear_rider_grip()

## True while cuffed by the police: input is disabled and the client auto-walks the
## player to the cell. Replicated through _rpc_set_arrested.
var arrested := false
## Global position the client auto-walks to while arrested.
var escort_target := Vector3.ZERO
## True once the client has told the server it reached the cell.
var _arrival_sent := false

## Local pathfinding helper used only while being escorted.
@onready var nav_agent: NavigationAgent3D = %NavigationAgent3D

@onready var sight_pivot: Node3D = %SightPivot
@onready var _head_look := skeleton.get_node_or_null("LookAtModifier3D") as LookAtModifier3D
@onready var _head_look_weight: float = _head_look.influence if _head_look != null else 0.0

var _rider_grip: CopyTransformModifier3D


func board_vehicle(ride_animation: String, left_grip: Node3D, right_grip: Node3D) -> void:
	animator.set_idle_override(ride_animation)
	animator.cancel_action()
	in_vehicle = true
	if left_grip != null and right_grip != null:
		_set_rider_grip(left_grip, right_grip)


func _set_rider_grip(left_grip: Node3D, right_grip: Node3D) -> void:
	if _rider_grip == null:
		# The rig has floating hands. Copy wrist position and rotation after
		# HandsPivot's pitch modifier so the finger animation stays intact.
		_rider_grip = CopyTransformModifier3D.new()
		_rider_grip.name = "RiderGrip"
		_rider_grip.active = false
		skeleton.add_child(_rider_grip)
		_rider_grip.set_setting_count(2)
		_rider_grip.set_apply_bone_name(0, "Hand.L")
		_rider_grip.set_apply_bone_name(1, "Hand.R")
		for i in 2:
			_rider_grip.set_reference_type(i, CopyTransformModifier3D.REFERENCE_TYPE_NODE)
			_rider_grip.set_copy_flags(i, CopyTransformModifier3D.TRANSFORM_FLAG_POSITION
				| CopyTransformModifier3D.TRANSFORM_FLAG_ROTATION)
	_rider_grip.set_reference_node(0, _rider_grip.get_path_to(left_grip))
	_rider_grip.set_reference_node(1, _rider_grip.get_path_to(right_grip))
	_rider_grip.active = not is_ragdolled


func _clear_rider_grip() -> void:
	if _rider_grip == null:
		return
	_rider_grip.active = false
	_rider_grip.set_reference_node(0, NodePath())
	_rider_grip.set_reference_node(1, NodePath())


func _on_ragdoll_state_changed(active: bool) -> void:
	if active:
		_clear_rider_grip()


func _ready() -> void:
	super()
	assert(player_id)
	assert(inventory)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	PlayerManager.register_player_node(self)

	stamina = max_stamina
	camera = %Camera3D

	if is_local:
		%Camera3D.make_current()
		%ItemInventoryUI.show()
		%CameraSlot.show()
		if HUD.instance:
			HUD.instance.set_stamina(1.0)
		$Visual/guy/Armature/Skeleton3D/Head.hide()
		%HeadItemSlot.hide()
		prop_system.refresh_base_body()
	else:
		%ItemInventoryUI.queue_free()
		%CameraSlot.queue_free()


func _process(_delta: float) -> void:
	if is_local and in_vehicle and not is_ragdolled:
		_update_riding_view()
	if Input.is_action_pressed("show_player_names") and Net.is_client:
		%NameLabel3D.text = player_data.player_name
		%NameLabel3D.show()
		if is_local:
			%OwnNameLabel.text = player_data.player_name
			%OwnNameLabel.show()
	else:
		%NameLabel3D.hide()
		%OwnNameLabel.hide()


func _physics_process(delta: float) -> void:
	super(delta)
	if not is_local or is_ragdolled:
		return

	if Input.is_action_pressed("sprint") and Input.is_physical_key_pressed(KEY_SHIFT):
		stamina = maxf(stamina - stamina_drain_rate * delta, 0.0)
	else:
		stamina = minf(stamina + stamina_regen_rate * delta, max_stamina)

	if HUD.instance:
		HUD.instance.set_stamina(stamina / max_stamina)

	%RunParticles.emitting = is_sprinting and is_on_floor()
	%Camera3D.fov = lerpf(%Camera3D.fov, 105, 0.1) if is_sprinting else lerpf(%Camera3D.fov, 75, 0.1)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local or is_ragdolled or (HUD.instance and HUD.instance.is_blocking_input()):
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var effective_sensitivity := mouse_sensitivity * look_drag_multiplier
		if not in_vehicle:
			rotate_y(-event.relative.x * effective_sensitivity)
		_apply_vertical_look(-event.relative.y * effective_sensitivity)
	if event.is_action_pressed("free_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_released("free_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _apply_vertical_look(pitch_delta: float) -> void:
	if in_vehicle:
		_riding_drag = clampf(_riding_drag + pitch_delta, -RIDING_LOOK_DOWN, RIDING_PULL_UP)
		_update_riding_view()
	else:
		sight_pivot.rotation.x = clampf(sight_pivot.rotation.x + pitch_delta, deg_to_rad(-85), deg_to_rad(85))


func _update_riding_view() -> void:
	# Only lead by a fraction of the pitch the scooter has yet to travel.
	# Its actual rotation already carries the camera with it.
	var deck_pitch := asin(clampf(-global_basis.z.y, -1.0, 1.0))
	var lead := clampf((riding_pitch_input - maxf(deck_pitch, 0.0)) * 0.4, 0.0, RIDING_VIEW_LEAD)
	sight_pivot.rotation.x = RIDING_LOOK_CENTER + minf(_riding_drag, 0.0) + lead


func _update_locomotion() -> void:
	if in_vehicle:
		return
	if arrested:
		_update_escort_locomotion()
		return
	_jumping()
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_down")
	if HUD.instance and HUD.instance.is_blocking_input():
		input_dir = Vector2.ZERO
	locomotion.desired_direction = (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()

	var sprint_held := Input.is_physical_key_pressed(KEY_SHIFT) and Input.is_action_pressed("sprint")
	locomotion.run_requested = sprint_held and locomotion.desired_direction != Vector3.ZERO


## Auto-walks the cuffed player toward the cell.
func _update_escort_locomotion() -> void:
	locomotion.run_requested = false

	if _arrival_sent:
		locomotion.desired_direction = Vector3.ZERO
		return

	if is_instance_valid(nav_agent) and not nav_agent.is_navigation_finished():
		var dir := nav_agent.get_next_path_position() - global_position
		dir.y = 0.0
		if dir.length_squared() < 0.001:
			dir = escort_target - global_position
			dir.y = 0.0
		locomotion.desired_direction = dir.normalized()
	else:
		locomotion.desired_direction = Vector3.ZERO

	if global_position.distance_to(escort_target) < 1.6:
		_arrival_sent = true
		CrimeManager.notify_arrived_at_jail(player_id)


func is_action_locked() -> bool:
	return super() or arrested or in_vehicle


func can_sprint() -> bool:
	return stamina > 0.0 and status.can_sprint()


## Consumes a fixed amount of stamina. Returns true if the cost was met.
func consume_stamina(amount: float) -> bool:
	if stamina < amount:
		if is_local and HUD.instance:
			HUD.instance.punch_stamina(Vector2(0.85, 1.15), 10.0)
		return false

	stamina = maxf(stamina - amount, 0.0)
	if is_local and HUD.instance:
		HUD.instance.set_stamina(stamina / max_stamina)
	return true


## Checks whether the player currently has at least the specified amount of stamina.
func has_stamina(amount: float) -> bool:
	return stamina >= amount


func _on_hit_received(damage: float, _attacker_id: int = 0) -> void:
	if not is_local:
		return
	if randf() < Combat.item_drop_chance(damage):
		_spawn_knocked_item()
	if is_instance_valid(camera):
		camera.add_damage_impact(damage)
	# Put the camera away before the knock; camera_out replicates to every peer.
	if equipment != null and equipment.camera_out:
		equipment.camera_out = false


## Crime label used when another player assaults this player.
func get_crime_label() -> String:
	if player_data != null:
		return player_data.player_name
	return "a player"


func _jumping() -> void:
	if Input.is_action_just_pressed("jump"):
		if HUD.instance and HUD.instance.is_blocking_input():
			return
		if locomotion.do_jump():
			_rpc_play_sfx.rpc("jump")
	elif Input.is_action_just_released("jump"):
		locomotion.cut_jump()


@rpc("any_peer", "reliable", "call_local")
func _rpc_play_sfx(id: StringName) -> void:
	match id:
		"jump":
			Audio.play_sfx_3d(jump_sfx, global_position)


## Sets the cuffed state and (on the target client) the cell to auto-walk to.
@rpc("any_peer", "reliable", "call_local")
func _rpc_set_arrested(value: bool, target: Vector3) -> void:
	if not value:
		# Is being freed from arrest (means arrived in jail)
		await get_tree().create_timer(1).timeout
	arrested = value
	escort_target = target
	if value:
		_arrival_sent = false
		equipment.mount_scene(preload("res://src/features/items/data/handcuffs/handcuffs_equip.tscn"))
	if value and is_instance_valid(nav_agent):
		nav_agent.target_position = target
	if not arrested:
		equipment.mount_unarmed()


## Teleports the player (server fallback when the escort never arrives).
@rpc("any_peer", "reliable", "call_local")
func _rpc_force_position(pos: Vector3) -> void:
	global_position = pos
	network_position = pos
	network_sync.reset()
	reset_physics_interpolation()


## The server handles storage and destruction after requesting removal.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_confiscate(ids: Array[int]) -> void:
	if multiplayer.get_remote_sender_id() == 1 and is_instance_valid(inventory):
		(inventory as PlayerInventory).confiscate(ids)


## Knocks a random inventory item out of the player: spawned 1m above them with a
## random upward/sideways launch force.
func _spawn_knocked_item() -> void:
	var dir := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	dir = dir.normalized()

	var force := dir * randf_range(3.0, 6.5) + Vector3.UP * randf_range(2.0, 4.0)
	# Owned by the victim: looting a knocked-out item counts as theft.
	(inventory as PlayerInventory).drop_random_item(global_position + Vector3.UP, force, player_id)


func _to_string() -> String:
	return "Player: %s" % str(player_data)
