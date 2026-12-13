extends Node
## Run with godot --headless res://tests/actor_motion.tscn

func _ready() -> void:
	var actor: Humanoid = preload("res://src/features/humanoid/humanoid.tscn").instantiate()
	add_child(actor)
	var sync := actor.network_sync
	var dt := 1.0 / 60.0
	for ticks: int in [3, 6]:
		sync.reset()
		actor.get_node("MultiplayerSynchronizer").replication_interval = ticks * dt
		for i in range(121):
			if i % ticks == 0:
				actor.network_position = Vector3.RIGHT * i * dt * 3.0
			var before := actor.position.x
			sync.interpolate(dt)
			if i > 30:
				assert(absf(actor.position.x - before - 3.0 * dt) < 0.0001)
		for i in range(40):
			sync.interpolate(dt)
		assert(actor.position.is_equal_approx(actor.network_position))
		actor.network_position += Vector3.RIGHT * 10
		sync.interpolate(dt)
		assert(actor.position == actor.network_position)
	print("Actor motion passed")
	get_tree().quit()
