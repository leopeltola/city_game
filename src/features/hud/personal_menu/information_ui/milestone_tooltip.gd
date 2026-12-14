extends "res://src/features/ui/hover_tooltip.gd"
## Each row spans the gap between two trust boundaries.
const MUTED := Color("#555e6b")
const TRACK := Color("#bbc2ca")
const RAIL_X := 50
var _ink: Color
var _score := 0
var _rows: Dictionary[int, MarginContainer] = {}
var _list := VBoxContainer.new()
var _current: MarginContainer
var _neutral: MarginContainer


func _init(title: String, color: Color, groups: Dictionary) -> void:
	_ink = color
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color.WHITE
	paper.set_corner_radius_all(10)
	paper.set_content_margin_all(14)
	paper.shadow_color = Color(0, 0, 0, 0.24)
	paper.shadow_size = 9
	paper.shadow_offset = Vector2(0, 3)
	add_theme_stylebox_override("panel", paper)
	add_child(_list)
	_list.add_theme_constant_override("separation", 0)
	var header := _label(title + " milestones", 19, color)
	header.custom_minimum_size.y = 43
	header.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_list.add_child(header)
	for minimum: int in groups:
		var row := MarginContainer.new()
		row.custom_minimum_size.y = 40
		row.add_theme_constant_override("margin_left", RAIL_X + 18)
		row.add_theme_constant_override("margin_top", 8)
		row.add_theme_constant_override("margin_bottom", 8)
		_list.add_child(row)
		_rows[minimum] = row
		var text := _label("\n".join(groups[minimum]), 16, MUTED)
		text.custom_minimum_size.x = 200
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(text)
		if minimum <= 0:
			_neutral = row
	_list.sort_children.connect(queue_redraw)
	set_score(0)


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func set_score(score: int) -> void:
	_score = score
	for minimum in _rows:
		if minimum <= score:
			_current = _rows[minimum]
	for row in _rows.values():
		row.get_child(0).add_theme_color_override("font_color", _ink if row == _current else MUTED)
	queue_redraw()


func _draw() -> void:
	if not _current or not _neutral:
		return
	var first := mini(_current.get_index(), _neutral.get_index())
	var last := maxi(_current.get_index(), _neutral.get_index())
	var rect := Rect2(_list.position + _current.position, _current.size)
	draw_rect(Rect2(rect.position + Vector2(RAIL_X + 8, 2),
		rect.size - Vector2(RAIL_X + 4, 4)), _ink.lerp(Color.WHITE, 0.91))
	var end := Vector2.ZERO
	for minimum: int in _rows:
		var row := _rows[minimum]
		var start := _list.position + row.position + Vector2(RAIL_X, 0)
		end = start + Vector2(0, row.size.y)
		var lit := row.get_index() >= first and row.get_index() <= last
		draw_line(start + Vector2(0, 5), end - Vector2(0, 5), _ink if lit else TRACK, 4 if lit else 2)
		# Negative points mark entry from above, e.g. loans stop at -10.
		var boundary := minimum
		if minimum <= 0 and minimum != PlayerData.TRUST_MIN:
			boundary -= 1
		_draw_point(start, boundary)
	_draw_point(end, PlayerData.TRUST_MAX)


func _draw_point(pos: Vector2, boundary: int) -> void:
	var crossed := _score >= boundary if boundary > 0 else _score <= boundary
	var color := _ink if crossed else MUTED
	draw_circle(pos, 5, color, crossed, -1 if crossed else 2, true)
	draw_string(_list.get_theme_font("font", "Label"), pos + Vector2(-RAIL_X, 6),
		"%+d" % boundary, HORIZONTAL_ALIGNMENT_RIGHT, RAIL_X - 14, 15, color)
