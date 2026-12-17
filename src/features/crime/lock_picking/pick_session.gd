extends Node
## One picker per cylinder. Only inputs cross the trust boundary.
signal unlocked
signal ended(result: String)

const Mechanism = preload("pin_mechanism.gd")
const CLICK = preload("res://assets/sfx/lock_picking/lockpick_click.ogg")
const SNAP = preload("res://assets/sfx/kenney_impacts/impactMetal_light_002.ogg")
const OPEN = preload("assets/audio/door_unlocked.mp3")
const LOOPS = [
	preload("assets/audio/too_little_tension.mp3"),
	preload("assets/audio/correct_tension.mp3"),
	preload("assets/audio/high_tension.mp3"),
	preload("assets/audio/excessive_tension.mp3"),
]

@onready var door = get_parent()
# Prevent overlapping attempts on adjacent doors with the same tool.
static var _busy: Dictionary[int, bool] = {}
var _picker: Player
var _peer := 0
var _item := -1
var _state: Mechanism
var _start_ms: int
var _last_ms: int
var _ticks: int
var _sound := -1
var _loop: AudioStreamPlayer3D


func _ready() -> void:
	set_physics_process(false)


func _exit_tree() -> void:
	if _state:
		_busy.erase(_peer)
		if Net.is_server:
			ItemManager.apply_pick_wear(_item, _state.condition)


func request() -> void:
	_start.rpc_id(1)


func submit(samples: PackedByteArray, cancel := false) -> void:
	_input_batch.rpc_id(1, samples, cancel)


@rpc("any_peer", "call_local", "reliable")
func _start() -> void:
	if not multiplayer.is_server() or _state:
		return
	var sender := multiplayer.get_remote_sender_id()
	var user: PlayerData = PlayerManager.get_player_by_peer_id(sender)
	if _busy.has(sender) or not user or user.player_id == door.owner_id or door.owner_id <= 0:
		return
	var player: Player = PlayerManager.get_player_node_by_id(user.player_id)
	if not player or not player.has_item_of_type_equipped(&"lock_pick_set"):
		return
	_picker = player
	_item = player.get_equipped_item().item_id
	if not _valid():
		return
	var pattern := hash(str(door.get_path()))
	var remaining: float = ItemManager.get_item_data(_item, &"condition", 100.0)
	_state = Mechanism.new(door.lock_profile, pattern, remaining)
	_peer = sender
	_busy[sender] = true
	set_physics_process(true)
	_ticks = 0
	_start_ms = Time.get_ticks_msec()
	_last_ms = _start_ms
	_picker.struck.connect(_interrupt)
	CrimeManager.add_guilt(user.player_id, "Burglary", 90, 200)
	_begin.rpc_id(sender, pattern, remaining)


func _valid() -> bool:
	if not is_instance_valid(_picker) or not _picker.is_inside_tree():
		return false
	if _picker.arrested or _picker.is_action_locked() or not door.locked or door.is_open:
		return false
	var equip := _picker.get_equipped_item()
	return equip and equip.item_id == _item and ItemManager.has_item(_item) and (
		_picker.global_position.distance_to(door.door_lock.global_position) <= 3.0)


func _physics_process(_delta: float) -> void:
	if _state and (not _valid() or Time.get_ticks_msec() - _last_ms > 3000):
		_interrupt()


@rpc("authority", "call_local", "reliable")
func _begin(pattern: int, remaining: float) -> void:
	if not HUD.instance or HUD.instance.is_blocking_input():
		submit(PackedByteArray(), true)
		return
	HUD.instance.prompt_lockpick(self, Mechanism.new(door.lock_profile, pattern, remaining))


@rpc("any_peer", "call_local", "reliable")
func _input_batch(samples: PackedByteArray, cancel: bool) -> void:
	if not _state or multiplayer.get_remote_sender_id() != _peer:
		return
	_last_ms = Time.get_ticks_msec()
	_ticks += samples.size()
	if not _valid() or samples.size() > 6 or _ticks * Mechanism.STEP > (_last_ms - _start_ms) * 0.001 + 0.25:
		_interrupt()
		return
	var previous := _state.pin
	for sample in samples:
		_state.step(sample != 0)
	if _state.condition <= 0:
		_finish("Broken")
	elif cancel:
		_interrupt()
	elif _state.finished():
		_finish("Unlocked")
		unlocked.emit()
	else:
		if previous != _state.pin:
			Audio.play_sfx_3d(CLICK, door.door_lock.global_position, -4, 5, true)
		var sound := -1 if _state.tension == 0 else int(_state.zone)
		if sound != _sound:
			_sound = sound
			_mix.rpc(sound)


func _interrupt() -> void:
	_finish("")


func _finish(result: String) -> void:
	if is_instance_valid(_picker):
		_picker.struck.disconnect(_interrupt)
	var remaining := _state.condition
	_busy.erase(_peer)
	set_physics_process(false)
	_state = null
	_sound = -1
	_mix.rpc(-1)
	if _peer == 1 or multiplayer.get_peers().has(_peer):
		_end.rpc_id(_peer, result)
	ItemManager.apply_pick_wear(_item, remaining)
	if result != "":
		Audio.play_sfx_3d(OPEN if result == "Unlocked" else SNAP,
			door.door_lock.global_position, 0, 9 if result == "Unlocked" else 15, true)


@rpc("authority", "call_local", "reliable")
func _end(result: String) -> void:
	ended.emit(result)


@rpc("authority", "call_local", "reliable")
func _mix(zone: int) -> void:
	if _loop:
		var fade := create_tween()
		fade.tween_property(_loop, "volume_db", -55, 0.12)
		fade.tween_callback(_loop.queue_free)
		_loop = null
	if zone < 0:
		return
	_loop = AudioStreamPlayer3D.new()
	var clip: AudioStreamMP3 = LOOPS[zone].duplicate()
	clip.loop = true
	_loop.stream = clip
	_loop.bus = &"Sfx"
	_loop.max_distance = [3, 4, 7, 11][zone]
	_loop.volume_db = -45
	add_child(_loop)
	_loop.global_position = door.door_lock.global_position
	_loop.play()
	create_tween().tween_property(_loop, "volume_db", -10.0 + zone * 2, 0.09)
