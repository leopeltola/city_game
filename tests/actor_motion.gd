extends Node
## Run with godot --headless res://tests/actor_motion.tscn

func _ready() -> void:
	var player := preload("res://src/features/player/player.tscn").instantiate()
	var replication: MultiplayerSynchronizer = player.get_node("MultiplayerSynchronizer")
	assert(is_equal_approx(replication.replication_interval, 1.0 / 30.0))
	assert(replication.replication_config.has_property(^".:network_tick"))
	assert(replication.replication_config.has_property(^".:network_hit_id"))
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
	# The attacker sees a response before any new packets, then smoothly
	# rejoins delayed playback without changing the owner's state.
	for i in 5:
		sync.interpolate()
	actor.set_physics_process(false)
	await get_tree().physics_frame
	var contact := actor.position
	sync.predict_knockback(Vector3.RIGHT * 4.0, 1)
	sync.interpolate()
	assert(actor.position.x > contact.x)
	assert(actor.network_position == contact)
	assert(actor.velocity == Vector3.ZERO)
	for i in range(2, 32):
		if i % 2 == 0:
			actor.network_tick = 120 + i
			actor.network_hit_id = 1 if i >= 4 else 0
			actor.network_position = contact + Vector3.RIGHT * minf(0.6, (i - 2) * dt * 3.0)
		var before := actor.position.x
		sync.interpolate()
		assert(absf(actor.position.x - before) < 0.08)
	assert(actor.position.is_equal_approx(actor.network_position))
	# A 60-degree shove with 10 ticks of pre-contact packets. The remote
	# body must keep rising, reach a single apex and rejoin the owner's arc.
	var launch := actor.position
	var impulse := Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(60.0)) * 14.0
	sync.predict_knockback(impulse, 42)
	var descending := false
	for i in range(1, 101):
		if i % 2 == 0:
			actor.network_tick = 150 + i
			var age := maxi(0, i - 10)
			actor.network_hit_id = 42 if age > 0 else 1
			actor.network_position = launch + Vector3.UP * (
				impulse.y * age * dt - 0.5 * actor.locomotion.gravity * age * (age + 1) * dt * dt
			)
			var travel := mini(age, 17)
			actor.network_position.z += impulse.z * travel * dt + 12.0 * travel * (travel + 1) * dt * dt
		var before := actor.position
		sync.interpolate()
		var step := actor.position - before
		assert(step.length() < 0.25)
		if i <= 20:
			assert(step.y > 0.0)
		if step.y < 0.0:
			descending = true
		if descending:
			assert(step.y <= 0.0)
	assert(descending)
	for i in 5:
		sync.interpolate()
	assert(actor.position.is_equal_approx(actor.network_position))
	# The target is already moving sideways and the shove is stopped by
	# an obstacle on its peer. Compare against identical unpredicted playback.
	var reference: Humanoid = preload("res://src/features/humanoid/humanoid.tscn").instantiate()
	add_child(reference)
	reference.set_physics_process(false)
	reference.network_sync.buffer_intervals = player_buffer
	reference.get_node("MultiplayerSynchronizer").replication_interval = 2 * dt
	sync.reset()
	var start := actor.position
	for i in range(61):
		if i % 2 == 0:
			for body: Humanoid in [actor, reference]:
				body.network_tick = 300 + i
				body.network_hit_id = 43 if i >= 32 else 42
				body.network_position = start + Vector3.RIGHT * i * dt * 4.0
		if i == 16:
			sync.predict_knockback(impulse, 43)
		sync.interpolate()
		reference.network_sync.interpolate()
		var error := actor.position - reference.position
		assert(error.length() <= 0.401)
		assert(absf(error.x) < 0.001)
		if i == 16:
			assert(error.y > 0.05)
		if i >= 48:
			assert(error.is_zero_approx())
	reference.free()
	for i in 5:
		sync.interpolate()
	# A wall 60 cm from the body center must stop the predicted shove.
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	wall.add_child(shape)
	wall.position = actor.position + Vector3(1.1, 0.8, 0.0)
	add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var origin := actor.position.x
	sync.predict_knockback(Vector3.RIGHT * 14.0, 2)
	for i in 6:
		sync.interpolate()
		assert(actor.position.x - origin < 0.4)
	assert(actor.position.x > origin)
	# A second hit takes over even while the first hit's packets arrive.
	sync.predict_knockback(Vector3.UP * 8.0, 4)
	for i in range(1, 21):
		if i % 2 == 0:
			actor.network_tick = 360 + i
			actor.network_hit_id = 2
		var before := actor.position.y
		sync.interpolate()
		assert(actor.position.y > before)
	sync.predict_knockback(Vector3.LEFT * 14.0, 3)
	sync.reset()
	sync.interpolate()
	sync.interpolate()
	assert(actor.position.is_equal_approx(actor.network_position))
	actor.is_local = true
	sync.predict_knockback(Vector3.LEFT * 14.0, 3)
	sync.interpolate()
	assert(actor.position.is_equal_approx(actor.network_position))
	_test_ragdoll_recovery(actor, dt)
	print("Actor motion passed")
	get_tree().quit()


func _test_ragdoll_recovery(actor: Humanoid, dt: float) -> void:
	actor.is_local = false
	assert(is_equal_approx(actor.ragdoll.ragdoll_duration + actor.ragdoll.ragdoll_rise_duration, 1.8))
	var rise_ticks := roundi(actor.ragdoll.ragdoll_rise_duration / dt)
	actor.ragdoll.ragdoll_duration = dt
	actor.ragdoll.start(Vector3.ZERO)
	# Simulate a local bounce ending two metres from the owner's landing.
	var landing := actor.network_position
	actor.global_position = landing + Vector3.LEFT * 2.0
	actor._physics_process(dt)
	var previous := actor.global_position
	for i in range(1, rise_ticks + 13):
		if i % 2 == 0:
			actor.network_tick += 2
			actor.network_position = landing + Vector3.RIGHT * i * dt
		actor._physics_process(dt)
		var step := actor.global_position.x - previous.x
		assert(step >= 0.0 and step < 0.12)
		if i > rise_ticks:
			assert(absf(step - dt) < 0.001)
		previous = actor.global_position
	assert(not actor.is_ragdolled)
