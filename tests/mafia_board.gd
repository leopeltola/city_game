extends Node
## Run with godot --headless res://tests/mafia_board.tscn
const Job := preload("res://src/features/missions/mafia/job.gd")
const Board := preload("res://src/features/missions/mafia/board.tscn")

func _ready() -> void:
	# OfflineMultiplayerPeer gives the board server authority without a socket.
	Net.is_connected = true
	get_tree().create_timer(5).timeout.connect(get_tree().quit.bind(1))
	var board := Board.instantiate()
	add_child(board)
	await get_tree().process_frame
	assert(board._postings.size() == 2)
	assert(board.get_node("RefillTimer").wait_time == 60)
	board._post_random()
	board._post_random()
	assert(board._postings.size() == 3)
	# Seed the offline roster without sending join RPCs to nonexistent peers.
	for id in [1, 2]:
		var data := PlayerData.new()
		data.player_id = id
		data.peer_id = id + 100
		data.player_name = "Player %d" % id
		add_child(data)
		PlayerManager._player_data[data.peer_id] = data
	board.named_target_chance = 1.0
	for i in 6:
		board.get_node("RefillTimer").timeout.emit()
	assert(board._postings.size() == 5)
	var kinds := []
	var targets := []
	for note in board._postings.values():
		assert(not note.job.kind in kinds)
		kinds.append(note.job.kind)
		if note.job.target_id:
			assert(note.job.target_id not in targets)
			targets.append(note.job.target_id)
			var target := PlayerManager.get_player_by_id(note.job.target_id)
			target.player_name = "Agent %d" % target.player_id
			assert(target.player_name in note.get_node("Note").text)
	assert(not targets.is_empty())
	var copy := ItemManager.create_item_of_type(&"job_copy", {&"job_id": 1})
	var paper := ItemManager.get_item_type(&"job_copy").get_world_item_scene().instantiate()
	paper.item_id = copy
	add_child(paper)
	assert(paper.get_node("Note").text == board._postings[1].job.paper_text(0))
	board._postings[1].free()
	assert(paper.get_node("Note").text == "Job closed")
	board._post_random()
	assert(board._postings.size() == 5 and board._postings.has(6))
	assert(_test_items())
	assert(_test_hits())
	assert(_test_note_text())
	assert(_test_rewards())
	assert(await _test_pickup())
	PlayerManager._player_data.clear()
	print("Mafia board tests passed")
	get_tree().quit()


func _test_items() -> bool:
	var key := ItemManager.create_item_of_type(&"jail_key")
	var evidence := Job.new(2, Job.Kind.EVIDENCE, 1, 100)
	assert(Job.new(1, Job.Kind.KEY, 1, 100).matches_item(1, key))
	assert(not evidence.matches_item(1, key))
	ItemManager.mark_police_evidence(key)
	assert(evidence.matches_item(1, key))
	var photo := Job.new(3, Job.Kind.PHOTO, 1, 100)
	var down := Job.new(4, Job.Kind.DOWN_PHOTO, 1, 100)
	var camera := CameraEquip.new()
	var image := ItemManager.create_item_of_type(&"photo", camera._build_photo_instance_data(1, 2, 1, false))
	assert(photo.matches_item(1, image) and not photo.matches_item(2, image))
	assert(not down.matches_item(1, image))
	image = ItemManager.create_item_of_type(&"photo", camera._build_photo_instance_data(2, 2, 1, true))
	camera.free()
	assert(down.matches_item(1, image) and photo.matches_item(1, image))
	var wanted := Job.new(7, Job.Kind.DOWN_PHOTO, 1, 600, 2, "Sam")
	assert(wanted.matches_item(1, image))
	assert(not wanted.matches_item(2, image))
	var other := ItemManager.create_item_of_type(&"photo", {&"subject_player_id": 3, &"subject_ragdolled": true})
	assert(not wanted.matches_item(1, other))
	return true


func _test_hits() -> bool:
	var hits := Job.new(1, Job.Kind.HITS, 3, 500, 2, "Sam")
	var flop := Job.new(2, Job.Kind.RAGDOLL, 1, 500, 2, "Sam")
	assert(not hits.record_hit(1, 3, false, true))
	assert(not flop.record_hit(1, 3, false, true))
	assert(not flop.record_hit(1, 2, false, false))
	assert(flop.record_hit(1, 2, false, true) and flop.completed(1))
	assert(hits.record_hit(1, 2, false, true) and hits.progress(1) == 1)
	assert(hits.record_hit(1, 2, false, false))
	assert(hits.record_hit(1, 2, false, false) and hits.completed(1))
	var job := Job.new(5, Job.Kind.HIT_OR_DOWN, 3, 100)
	assert(not job.record_hit(1, 1, false, true))
	assert(job.record_hit(1, 2, false, false))
	assert(not job.record_hit(1, 3, false, false))
	assert(job.record_hit(1, 3, false, false))
	assert(not job.completed(1))
	assert(job.record_hit(1, 3, false, false))
	assert(job.completed(1) and not job.completed(2))
	assert(job.record_hit(2, 1, false, true) and job.completed(2))
	var police := Job.new(6, Job.Kind.POLICE, 3, 100)
	assert(not police.record_hit(2, 1, false, true))
	for i in 3:
		assert(police.record_hit(2, 0, true, true))
	assert(police.completed(2))
	return true


func _test_note_text() -> bool:
	var key := Job.new(1, Job.Kind.KEY, 1, 420)
	assert(key.paper_text(1) == "Bring a jail key\n€420")
	var down := Job.new(3, Job.Kind.RAGDOLL, 1, 500, 2, "Sam")
	assert(down.paper_text(1) == "Ragdoll Sam\n€500")
	var hits := Job.new(2, Job.Kind.HITS, 3, 500, 2, "Sam")
	hits.record_hit(1, 2, false, false)
	assert(hits.paper_text(1) == "Hit Sam 3 times (1/3)\n€500")
	assert("You're the target" in hits.paper_text(2))
	hits.update_progress(1, 3)
	assert("Done" in hits.paper_text(1))
	var order := preload("res://src/features/interior/pizzeria/pizza_delivery_note.tscn").instantiate()
	order.destination = &"bank"
	order.reward = 120
	add_child(order)
	assert(order.get_node("Note").text == "Bank\n€120")
	assert(order.get_prompt(1) == "Need a boxed pizza")
	order.queue_free()
	return true


func _test_rewards() -> bool:
	for amount in range(3, 11):
		var police := Job.base_reward(Job.Kind.POLICE, amount)
		assert(police > Job.base_reward(Job.Kind.HITS, amount) + 90)
		assert(police > Job.base_reward(Job.Kind.POLICE, amount - 1))
		assert(police + 40 <= PlayerInventory.CASH_STACK_LIMIT)
	return true


func _test_pickup() -> bool:
	var key := ItemManager.get_item_type(&"jail_key").get_world_item_scene().instantiate() as ItemWorld
	key.item_id = ItemManager.create_item_of_type(&"jail_key")
	key.freeze = true
	key.position = Vector3(5, 1, 0)
	var body := key.get_node("CollisionShape3D") as CollisionShape3D
	var original: Vector3 = body.shape.size
	add_child(key)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert(body.shape.size == original)
	assert(not key.get_collision_layer_value(3))
	var edge := body.global_position + Vector3.RIGHT * (original.x / 2 + 0.01)
	var ray := PhysicsRayQueryParameters3D.create(edge + Vector3.BACK, edge + Vector3.FORWARD, 5)
	ray.collide_with_areas = true
	assert(key.get_world_3d().direct_space_state.intersect_ray(ray).get("collider") == key.interaction_area)
	return true
