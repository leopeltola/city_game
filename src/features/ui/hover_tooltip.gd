extends PanelContainer
## Add to a Control and supply content as children. The panel floats outside
## its parent's layout and never takes pointer events from the hover target.

const GAP := 10.0
var _target: Control


func _ready() -> void:
	hide()
	top_level = true
	z_index = 100
	mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_target = get_parent() as Control
	_target.mouse_entered.connect(_open)
	_target.mouse_exited.connect(hide)
	_target.visibility_changed.connect(hide)
	_target.item_rect_changed.connect(_place)
	get_viewport().size_changed.connect(_place)
	resized.connect(_place)


func _open() -> void:
	reset_size()
	show()
	_place()


func _place() -> void:
	if not visible or not _target:
		return
	var area := get_viewport_rect()
	var rect := _target.get_global_rect()
	var pos := Vector2(rect.end.x + GAP, rect.get_center().y - size.y / 2)
	if pos.x + size.x + GAP > area.end.x:
		pos.x = rect.position.x - GAP - size.x
		if pos.x < GAP:
			pos.x = rect.get_center().x - size.x / 2
			pos.y = rect.end.y + GAP
			if pos.y + size.y + GAP > area.end.y:
				pos.y = rect.position.y - size.y - GAP
	global_position = pos.clamp(Vector2.ONE * GAP, area.end - size - Vector2.ONE * GAP).round()
