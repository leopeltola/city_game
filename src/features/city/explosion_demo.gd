extends Marker3D

const EXPLOSION := preload("res://src/features/explosion/explosion.tscn")

@export_range(1, 60) var interval := 10.0


func _ready() -> void:
	if multiplayer.is_server():
		var timer := Timer.new()
		add_child(timer)
		timer.timeout.connect(_detonate.rpc)
		timer.start(interval)


@rpc("authority", "call_local", "reliable")
func _detonate() -> void:
	add_child(EXPLOSION.instantiate())
