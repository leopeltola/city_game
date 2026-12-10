@tool
class_name Note
extends Node3D

@export var text = "Note to self":
	set(val):
		text = val
		_update()


func _ready() -> void:
	_update()


func _update() -> void:
	%Label3D.text = text
