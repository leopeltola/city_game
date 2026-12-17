extends Control

const WelfareState := preload("res://src/features/city/kela/application/welfare_state.gd")
const GREEN := Color("#136344")
const MUTED := Color("#53687e")
const TRACK := Color("#b7c8da")

var progress := 0.0:
	set(value):
		if progress != value:
			progress = value
			queue_redraw()

var _highlight := StyleBoxFlat.new()


func _get_minimum_size() -> Vector2:
	return Vector2(0, 42 * WelfareState.RATES.size())


func _ready() -> void:
	_highlight.set_corner_radius_all(8)


func _draw() -> void:
	var rates := WelfareState.RATES
	var row_height := size.y / rates.size()
	var base := Vector2(19, size.y - row_height * 0.5)
	var step := Vector2.UP * row_height
	var current := floori(progress)
	var font := get_theme_default_font()

	_highlight.bg_color = Color("#d0e9df") if current > 0 else Color("#dbe3ee")
	draw_style_box(_highlight, Rect2(0, base.y - current * row_height - 20, size.x, 40))
	draw_line(base, base + step * (rates.size() - 1), TRACK, 4)
	draw_line(base, base + step * progress, GREEN, 4)
	for index in rates.size():
		var point := base + step * index
		var active := index == current
		var color := GREEN if index > 0 and index <= current else MUTED
		draw_circle(point, 9 if active else 6, MUTED if index == 0 else color, true, -1, true)
		if index >= current:
			draw_circle(point, 4, Color.WHITE, true, -1, true)
		if index == 0:
			draw_string(font, point + Vector2(22, 6), "Not eligible", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, MUTED)
			continue
		var caption := "%d min" % (index * WelfareState.STEP_MS / 60000.0)
		draw_string(font, point + Vector2(22, 6), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, color)
		draw_string(font, point + Vector2(115, 7), MoneyManager.euros(rates[index]),
				HORIZONTAL_ALIGNMENT_RIGHT, size.x - 147, 23 if active else 20, color)
