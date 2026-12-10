@tool
class_name Note
extends Node3D

@export var text = "Note to self":
	set(val):
		text = val
		_update()

@onready var _label: Label3D = %Label3D


func _ready() -> void:
	_update()


func show_delivery(destination: StringName, reward: int) -> void:
	visible = destination != &""
	if visible:
		text = "%s\n€%d" % [String(destination).capitalize(), reward]


func _update() -> void:
	if _label != null:
		_label.text = text
