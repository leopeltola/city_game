class_name CameraEquip
extends ItemEquip
## Camera gear toggled with the "camera" action (C). Not backed by a real item
## (is_unarmed()), so it is always available. The equip host mounts/lowers it and
## restores the held slot item; getting hit lowers it too.
##
## While mounted, the rig idle comes from idle_animation_override ("camera_idle",
## set on the scene). LMB plays the "camera_take_shot" clip on every peer and, on
## the local player, captures the SubViewport after a short delay, streams the image
## to every peer via ImageManager, and has a photo item placed in hand. The shutter
## click and flash fire partway through the clip, on every peer.

const TAKE_SHOT_ANIM := "camera_take_shot"
const TAKE_SHOT_START_BLEND := 0.1
const TAKE_SHOT_END_BLEND := 0.15
const CAPTURE_DELAY := 1.0
## Delay from the start of the shot clip to the shutter click and to the flash, so both
## land on the animation's mechanical beat instead of on input.
const SHUTTER_SOUND_DELAY := 0.7
const FLASH_DELAY := 1.0

## Shutter click played on every peer when a shot is taken.
@export var shutter_sound: AudioStream = null
## Peak energy of the one-shot flash and how long it takes to fade out.
@export var flash_energy := 6.0
@export var flash_duration := 0.1

## Beyond this distance (m) a player scores nothing from the distance factor.
const MAX_IDENT_DISTANCE := 15.0
## Collision layers tested by identifiability raycasts: environment + player.
const RAY_MASK := 1 | 2
## Body points sampled per player, weighted by how much they carry identity.
const BODY_SAMPLES: Array[Dictionary] = [
	{ "offset": Vector3(0.0, 1.65, 0.0), "weight": 3.0 }, # head
	{ "offset": Vector3(0.0, 1.25, 0.0), "weight": 2.0 }, # chest
	{ "offset": Vector3(0.0, 0.85, 0.0), "weight": 1.0 }, # hips
]

## True while a shot clip is playing, so LMB doesn't machine-gun the shutter.
var _busy := false
## True from the shot until the captured photo item is in hand; gates further shots.
var _capturing := false
var _animator: ActorAnimator = null

@onready var _photo_camera: Camera3D = %SubViewport/Camera3D
@onready var _flash_light: OmniLight3D = %FlashLight
var _flash_tween: Tween = null


func _on_equipped() -> void:
	super()
	_busy = false
	_capturing = false
	_reset_flash()


func _on_unequipped() -> void:
	super()
	_capturing = false
	_reset_flash()
	_unhook_animator()
	_busy = false
	if is_instance_valid(player) and is_instance_valid(player.animator):
		player.animator.cancel_action(0.1)


func _unhandled_input(event: InputEvent) -> void:
	if not player.is_local or (HUD.instance and HUD.instance.is_blocking_input()):
		return
	if event.is_action_pressed("left_click"):
		_request_take_shot()
		get_viewport().set_input_as_handled()


func _request_take_shot() -> void:
	if _busy or _capturing:
		return
	_rpc_take_shot.rpc()


## Plays the shutter clip on every peer. Capture runs only on the local player.
@rpc("any_peer", "call_local", "reliable")
func _rpc_take_shot() -> void:
	if _busy:
		return
	if not _hook_animator():
		return
	_busy = true
	player.animator.play_action(TAKE_SHOT_ANIM, TAKE_SHOT_START_BLEND, TAKE_SHOT_END_BLEND)
	_play_flash()
	_play_shutter()
	if player.is_local:
		_capturing = true
		_capture_photo()


## Waits for the clip's mechanical beat, then fires the one-shot flash. Runs on every
## peer from _rpc_take_shot, so the flash is visible to everyone nearby.
func _play_flash() -> void:
	await get_tree().create_timer(FLASH_DELAY).timeout
	if not is_instance_valid(self) or not is_inside_tree() or not is_instance_valid(_flash_light):
		return
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_light.light_energy = flash_energy
	_flash_light.visible = true
	_flash_tween = create_tween()
	_flash_tween.tween_property(_flash_light, "light_energy", 0.0, flash_duration)
	_flash_tween.tween_callback(_flash_light.hide)


## Kills any in-flight flash and turns the light off, so lowering the camera mid-flash
## cannot leave it lit.
func _reset_flash() -> void:
	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null
	if is_instance_valid(_flash_light):
		_flash_light.light_energy = 0.0
		_flash_light.visible = false


## Waits for the clip's mechanical beat, then plays the shutter click on every peer, at
## the camera's world position.
func _play_shutter() -> void:
	await get_tree().create_timer(SHUTTER_SOUND_DELAY).timeout
	if not is_instance_valid(self) or not is_inside_tree() or shutter_sound == null:
		return
	Audio.play_sfx_3d(shutter_sound, _photo_camera.global_position, 0.0, 30.0)


## Waits for the shutter to settle, grabs the SubViewport frame, and turns it into
## a photo item in hand. Aborts if the camera is lowered mid-capture.
func _capture_photo() -> void:
	await get_tree().create_timer(CAPTURE_DELAY).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var subject := _photographed_player()
	%SubViewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var img: Image = %SubViewport.get_texture().get_image()
	%SubViewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if img == null or img.is_empty():
		_capturing = false
		return
	var webp := img.save_webp_to_buffer()
	if webp.is_empty():
		_capturing = false
		return
	_request_photo_item(webp, subject)


func _request_photo_item(webp: PackedByteArray, subject: Dictionary) -> void:
	var photo_id := ImageManager.register_image(webp)
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		_rpc_request_photo_item.rpc(photo_id, subject.player_id, subject.identifiability, subject.ragdolled)
	else:
		_create_photo_item_local(photo_id, subject.player_id, subject.identifiability, subject.ragdolled)


## Finds the player this photo best identifies: the in-frustum candidate with the
## highest score from body raycasts and distance. Snapshot their pose at the
## shutter, since they may stand up during image transfer.
func _photographed_player() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var origin := _photo_camera.global_position
	var best := { "player_id": 0, "identifiability": 0, "ragdolled": false }

	for target: Player in PlayerManager.get_player_nodes():
		if target == player or not is_instance_valid(target):
			continue
		# Players held in a jail cell cannot be photographed for identification.
		if _is_jailed(target.player_id):
			continue
		var points := _body_points(target)
		var chest := points[1]
		if not _photo_camera.is_position_in_frustum(chest):
			continue

		var visible_weight := 0.0
		var total_weight := 0.0
		for i in BODY_SAMPLES.size():
			var sample := BODY_SAMPLES[i]
			total_weight += sample.weight
			if _sample_visible(space, origin, target, points[i]):
				visible_weight += sample.weight

		var distance_factor := clampf(1.0 - origin.distance_to(chest) / MAX_IDENT_DISTANCE, 0.0, 1.0)
		var identifiability := clampi(int(roundf(200.0 * visible_weight / total_weight * distance_factor)), 0, 100)
		if identifiability > best.identifiability:
			best = { "player_id": target.player_id, "identifiability": identifiability, "ragdolled": target.is_ragdolled }

	return best


func _body_points(target: Player) -> Array[Vector3]:
	if target.is_ragdolled:
		var head := target.ragdoll.bone_position("Head_2")
		var hips := target.ragdoll.bone_position("Root")
		return [head, hips.lerp(head, 0.5), hips]
	var points: Array[Vector3] = []
	for sample in BODY_SAMPLES:
		points.append(target.global_position + sample.offset)
	return points


## True while [param player_id] is inside a jail cell.
func _is_jailed(player_id: int) -> bool:
	for node: Node in get_tree().get_nodes_in_group("jail_cell"):
		var cell := node as JailCell
		if cell != null and cell.is_occupant(player_id):
			return true
	return false


## True when a ray from the camera reaches [target_point] on [target] without being
## blocked by the environment or another body.
func _sample_visible(space: PhysicsDirectSpaceState3D, origin: Vector3, target: Player, target_point: Vector3) -> bool:
	var mask := RAY_MASK
	if target.is_ragdolled:
		mask |= 1 << (ActorRagdoll.RAGDOLL_LAYER - 1)
	var query := PhysicsRayQueryParameters3D.create(origin, target_point, mask)
	query.exclude = [player.get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return false
	var body: Node = hit["collider"]
	return body == target or (body is PhysicalBone3D and target.is_ancestor_of(body))


## Server-only: creates the photo item for the requesting client and returns its id.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_photo_item(photo_id: int, subject_player_id: int, identifiability: int, down: bool) -> void:
	if not multiplayer.is_server():
		return
	if not ImageManager.has_image(photo_id):
		return
	var item_id = ItemManager.create_item_of_type("photo", _build_photo_instance_data(photo_id, subject_player_id, identifiability, down))
	if item_id == null:
		return
	_rpc_photo_item_created.rpc_id(multiplayer.get_remote_sender_id(), item_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_photo_item_created(item_id: int) -> void:
	if not player.is_local:
		return
	_capturing = false
	_give_photo_item(item_id)


func _create_photo_item_local(photo_id: int, subject_player_id: int, identifiability: int, down: bool) -> void:
	_capturing = false
	var item_id = ItemManager.create_item_of_type("photo", _build_photo_instance_data(photo_id, subject_player_id, identifiability, down))
	if item_id != null:
		_give_photo_item(item_id)


## Builds a photo's replicated instance data. Server-side: snapshots the subject's active
## guilt per crime so accepting one photo can invalidate just those crimes in others.
func _build_photo_instance_data(photo_id: int, subject_player_id: int, identifiability: int, down: bool) -> Dictionary:
	var entries := CrimeManager.get_guilt_entries(subject_player_id)
	var guilt := 0
	for amount: int in entries.values():
		guilt += amount
	return {
		&"photo_id": photo_id,
		&"subject_player_id": subject_player_id,
		&"subject_ragdolled": down and subject_player_id > 0,
		&"guilt": guilt,
		&"guilt_entries": entries,
		&"identifiability": identifiability,
	}


## Equips the photo in the active slot, or drops it as a world item when the
## inventory is full.
func _give_photo_item(item_id: int) -> void:
	if is_instance_valid(player) and player.equipment != null:
		player.equipment.start_camera_cooldown()
	if not is_instance_valid(player) or not is_instance_valid(player.inventory):
		return
	var inv := player.inventory as PlayerInventory
	if inv != null and inv.pickup_item(item_id):
		return
	var pos := player.global_position + player.global_basis * Vector3.FORWARD * 1.2
	ItemManager.create_world_item_for(item_id, pos, player.rotation)


func _hook_animator() -> bool:
	if is_instance_valid(_animator):
		return true
	if not is_instance_valid(player) or not is_instance_valid(player.animator):
		return false
	_animator = player.animator
	_animator.action_finished.connect(_on_animator_action_finished)
	_animator.action_cancelled.connect(_on_animator_action_cancelled)
	return true


func _unhook_animator() -> void:
	if not is_instance_valid(_animator):
		return
	if _animator.action_finished.is_connected(_on_animator_action_finished):
		_animator.action_finished.disconnect(_on_animator_action_finished)
	if _animator.action_cancelled.is_connected(_on_animator_action_cancelled):
		_animator.action_cancelled.disconnect(_on_animator_action_cancelled)
	_animator = null


func _on_animator_action_finished(_anim_name: StringName) -> void:
	_busy = false


func _on_animator_action_cancelled(_anim_name: StringName) -> void:
	_busy = false
