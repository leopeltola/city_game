extends Node
## Run with godot --headless res://tests/actor_motion.tscn

func _ready() -> void:
	var player := preload("res://src/features/player/player.tscn").instantiate()
	var replication: MultiplayerSynchronizer = player.get_node("MultiplayerSynchronizer")
	assert(is_equal_approx(replication.replication_interval, 1.0 / 30.0))
	assert(replication.replication_config.has_property(^".:network_tick"))
	var player_buffer: float = player.get_node("ActorNetworkSync").buffer_intervals
	player.free()

	var actor: Humanoid = preload("res://src/features/humanoid/humanoid.tscn").instantiate()
	add_child(actor)
	var sync := actor.network_sync
	var dt := 1.0 / 60.0
	for ticks: int in [2, 3, 6]:
		sync.reset()
		actor.get_node("MultiplayerSynchronizer").replication_interval = ticks * dt
		for i in range(121):
			if i % ticks == 0:
				actor.network_tick = i
				actor.network_position = Vector3.RIGHT * i * dt * 3.0
			var before := actor.position.x
			sync.interpolate()
			if i > 30:
				assert(absf(actor.position.x - before - 3.0 * dt) < 0.0001)
		for i in range(40):
			sync.interpolate()
		assert(actor.position.is_equal_approx(actor.network_position))
		actor.network_tick += ticks
		actor.network_position += Vector3.RIGHT * 10
		sync.interpolate()
		assert(actor.position == actor.network_position)
	# Uneven sampling plus one tick of delivery jitter on a local connection.
	sync.reset()
	sync.buffer_intervals = player_buffer
	actor.get_node("MultiplayerSynchronizer").replication_interval = 2 * dt
	for i in range(121):
		var phase := i % 8
		if phase in [0, 3, 4, 7]:
			actor.network_tick = i - (1 if phase == 3 else 0)
			actor.network_position = Vector3.RIGHT * actor.network_tick * dt * 3.0
		sync.interpolate()
		if i >= 3:
			assert(absf(actor.position.x - (i - 3) * dt * 3.0) < 0.0001)
	print("Actor motion passed")
	get_tree().quit()
