@tool
extends Control
## The printed barcode runs vertically on the source form.
@export var texture: Texture2D:
	set(value):
		texture = value
		queue_redraw()


func _draw() -> void:
	if texture:
		# Transposing also swaps the destination axes.
		draw_texture_rect(texture, Rect2(Vector2.ZERO, Vector2(size.y, size.x)), false, Color.WHITE, true)
