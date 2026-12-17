extends Control

const Mechanism = preload("res://src/features/crime/lock_picking/pin_mechanism.gd")
const Cutaway = preload("res://src/features/crime/lock_picking/lock_cutaway.gd")
@onready var viewport: SubViewport = $View/Viewport
@onready var camera: Camera3D = $View/Viewport/Camera3D
var lock_view: Cutaway

var lock: Node
var model: Mechanism
var _player: Player
var _samples := PackedByteArray()
var _elapsed := 0.0
var _previous_mouse: Input.MouseMode
var _result := ""
var _age := 0.0
var _finish_age := 0.0


func _ready() -> void:
	hide()


func begin(session: Node, mechanism: Mechanism) -> void:
	_player = PlayerManager.get_local_player_node_or_null()
	if _player:
		_player.struck.connect(_cancel)
	lock = session
	model = mechanism
	_result = ""
	_age = 0
	_elapsed = 0
	_finish_age = 0
	lock_view = Cutaway.new()
	viewport.add_child(lock_view)
	lock_view.build(model)
	camera.position = Vector3(3, 2.8, 24)
	camera.look_at(Vector3(-0.95, 0, 0))
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_present()
	_samples.clear()
	lock.ended.connect(_end, CONNECT_ONE_SHOT)
	lock.tree_exiting.connect(_close)
	_previous_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	show()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		get_viewport().set_input_as_handled()
		_cancel()
	elif event is InputEventMouseButton:
		get_viewport().set_input_as_handled()


func _cancel() -> void:
	if _result.is_empty():
		lock.submit(_samples, true)
	_close()


func _end(result: String) -> void:
	_result = result
	if result.is_empty():
		_close()


func _close() -> void:
	if not visible:
		return
	if is_instance_valid(_player):
		_player.struck.disconnect(_cancel)
	if is_instance_valid(lock):
		if lock.ended.is_connected(_end):
			lock.ended.disconnect(_end)
		lock.tree_exiting.disconnect(_close)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	lock_view.queue_free()
	Input.mouse_mode = _previous_mouse
	hide()


func _exit_tree() -> void:
	_close()


func _process(delta: float) -> void:
	if not visible:
		return
	_age += delta
	if not _result.is_empty():
		_finish_age += delta
		if _finish_age >= 0.68:
			_close()
	elif not model.finished():
		_elapsed += minf(delta, 0.15)
		while _elapsed >= Mechanism.STEP and visible and not model.finished():
			_elapsed -= Mechanism.STEP
			var pressed := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
			model.step(pressed)
			_samples.append(int(pressed))
			if _samples.size() == 6 or model.finished():
				lock.submit(_samples)
				_samples = PackedByteArray()
	if visible:
		_present()


func _present() -> void:
	var reveal := smoothstep(0, 0.22, _age)
	modulate.a = reveal * (1 - smoothstep(0.48, 0.68, _finish_age))
	var aspect := size.x / maxf(size.y, 1)
	camera.size = maxf(7.7, (model.targets.size() * Cutaway.PITCH + 9.5) / aspect)
	camera.size *= 1.15 - reveal * 0.15
	lock_view.rotation.y = (1 - reveal) * -0.36
	lock_view.pose(model, _age, _finish_age)
