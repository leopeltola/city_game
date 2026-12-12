extends CanvasLayer


func set_progress(progress: float) -> void:
	# Leave room for scene setup, peer synchronization and the first frame.
	set_stage("Loading city…", progress * 0.8)


func set_stage(status: String, progress: float) -> void:
	%Status.text = status
	%ProgressBar.value = maxf(%ProgressBar.value, progress)


func finish_when_playable() -> void:
	set_stage("Entering city…", 0.95)
	while true:
		await get_tree().process_frame
		var player := PlayerManager.get_local_player_node_or_null()
		if is_instance_valid(player) and player.is_node_ready() and player.camera.is_current():
			break

	# Allow the camera and deferred spawns to run before revealing the world.
	await get_tree().physics_frame
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		set_stage("Ready", 1.0)
		await RenderingServer.frame_post_draw
	queue_free()
