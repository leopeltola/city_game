extends Interactable

const CAPACITY := 5
const LOSS_CHANCE := 0.25
const GRADIENT := preload("res://assets/textures/gradient/gradient1_material.tres")

# Only the server keeps item IDs. Clients receive the current prompt and lid state.
var _items: Array[int] = []
var _open := true
var _count := 0
var _types := PackedStringArray()
var _revision := 0
var _motion: Tween


func _ready() -> void:
	for mesh in find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = GRADIENT
	$Hinge.rotation.x = deg_to_rad(-100)
	$Hinge/Close.active = false
	$Hinge/Close.collision_layer = 0
	$Hinge/Close.interacted.connect(_request_close)
	if Net.is_client and not Net.is_server:
		_request_state.rpc_id(1)


func deposit(ids: Array[int]) -> void:
	assert(Net.is_server)
	for id in ids:
		if not ItemManager.has_item(id) or id in _items:
			continue
		if randf() < LOSS_CHANCE:
			ItemManager.destroy_item(id)
			continue
		if _items.size() == CAPACITY:
			ItemManager.destroy_item(_items.pop_front())
		_items.append(id)
		ItemManager.mark_police_evidence(id)
	if not ids.is_empty():
		_publish(_items.is_empty())


func get_prompt(player_id: int) -> String:
	if _count == 0:
		return "Empty"
	if not _open:
		return "Unlock" if can_interact(player_id) else "Needs jail key"
	return "Take %s (%d/%d)" % [ItemManager.get_item_type(_types[0]).display_name, _count, CAPACITY]


func can_interact(player_id: int) -> bool:
	if not active or _count == 0:
		return false
	var player := PlayerManager.get_player_node_by_id(player_id)
	return player != null and (_open or player.has_item_of_type_equipped("jail_key"))


func interact(player_id: int) -> void:
	if can_interact(player_id):
		_use.rpc_id(1, player_id, _revision, false)


func _request_close(player_id: int) -> void:
	_use.rpc_id(1, player_id, _revision, true)


@rpc("any_peer", "call_local", "reliable")
func _use(player_id: int, revision: int, close: bool) -> void:
	if not Net.is_server or revision != _revision or _items.is_empty():
		return
	var data := PlayerManager.get_player_by_id(player_id)
	if data == null or data.peer_id != multiplayer.get_remote_sender_id():
		return
	var player := PlayerManager.get_player_node_by_id(player_id)
	if player == null or player.global_position.distance_to(global_position) > 4.0:
		return
	if close:
		if _open:
			_publish(false)
		return
	if not _open:
		var key := player.inventory.get_active_item_id()
		if ItemManager.get_item_data(key, "type") != "jail_key":
			return
		ItemManager.destroy_item(key)
	else:
		# Use the regular world pickup path, even when the player's pockets are full.
		ItemManager.create_world_item_for(_items.pop_front(), to_global(Vector3(0, 1, 0.72)))
	_publish(true)


func _publish(open: bool) -> void:
	var types := PackedStringArray()
	for id in _items:
		types.append(ItemManager.get_item_data(id, "type"))
	_apply.rpc(open, types, _revision + 1)


@rpc("any_peer", "reliable")
func _request_state() -> void:
	if Net.is_server:
		_apply.rpc_id(multiplayer.get_remote_sender_id(), _open, _types, _revision)


@rpc("authority", "call_local", "reliable")
func _apply(open: bool, types: PackedStringArray, revision: int) -> void:
	_types = types
	_count = types.size()
	_show_contents()
	_revision = revision
	$Hinge/Close.active = open and _count > 0
	$Hinge/Close.collision_layer = 4 if $Hinge/Close.active else 0
	if _open == open:
		return
	_open = open
	if _motion:
		_motion.kill()
	_motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.tween_property($Hinge, "rotation:x", deg_to_rad(-100) if open else 0.0, 0.32)


## Line up the item icons inside the lid in retrieval order.
func _show_contents() -> void:
	for child in $Hinge/Contents.get_children():
		child.queue_free()
	for i in _types.size():
		var icon := Sprite3D.new()
		icon.texture = ItemManager.get_item_type(_types[i]).icon
		icon.pixel_size = 0.235 / maxf(icon.texture.get_width(), icon.texture.get_height())
		icon.position = Vector3((i - (_count - 1) * 0.5) * 0.27, -0.02, 0.43)
		icon.rotation.x = PI / 2
		$Hinge/Contents.add_child(icon)
