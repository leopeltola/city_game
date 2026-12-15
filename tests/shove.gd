extends Node
## Run with godot --headless --fixed-fps 60 res://tests/shove.tscn

const ACTOR := preload("res://src/features/humanoid/humanoid.tscn")


func _spawn_actor() -> Humanoid:
	var actor: Humanoid = ACTOR.instantiate()
	# The bat animation expects the audio node normally supplied by Player.
	var audio := AudioStreamPlayer3D.new()
	audio.name = "AudioStreamPlayer3D"
	actor.add_child(audio)
	add_child(actor)
	actor.set_physics_process(false)
	return actor


func _ready() -> void:
	var actor := _spawn_actor()
	actor.is_local = true
	var host := EquipHost.new()
	host.player = actor
	host._equip_root = actor.get_node("EquipRoot")
	host._right_equip_slot = actor.get_node("RightItemSlot")
	host._left_equip_slot = actor.get_node("LeftItemSlot")
	actor.equipment = host
	actor.add_child(host)
	host.mount_unarmed()
	var fists := host.get_equipped_node() as FistsEquip
	fists.attack_sound = null
	fists.hit_sound = null

	var target := _spawn_actor()
	# Off-center contact should not steer the impulse toward the target's root.
	target.position = Vector3(0.1, 0.0, -0.9)

	fists._request_attack()
	assert(actor.animator.current_override() == "fists_up_punch_left")
	actor.animator.cancel_action()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	var animation := actor.animator.anim_player
	animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for pitch: float in [0.0, 60.0, -30.0]:
		target.velocity = Vector3.ZERO
		target.animator.play_action("bat_attack")
		fists._unhandled_input(click)
		assert(actor.animator.current_override() == "shove")
		assert(Combat.item_drop_chance(fists._active_attack.damage) == 0.0)
		# First exercise the NPC fallback, then change player aim during wind-up.
		if pitch != 0.0:
			if actor.sight_pivot == null:
				actor.sight_pivot = Node3D.new()
				actor.add_child(actor.sight_pivot)
			actor.sight_pivot.rotation.x = deg_to_rad(pitch)
		for frame in 40:
			animation.advance(1.0 / 60.0)
			await get_tree().physics_frame
			if frame == 22:
				assert(fists._hit_shapes.all(func(sc): return sc.enabled))
		assert(fists._hit_shapes.all(func(sc): return not sc.enabled))
		assert(target.animator.current_override() == "stagger")
		assert(not target.is_ragdolled)
		var expected := Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(pitch)) * 14.0
		assert(target.velocity.is_equal_approx(expected))
		animation.advance(1.0)
	fists._request_attack()
	assert(actor.animator.current_override() == "fists_up_punch_right")
	print("Shove passed")
	get_tree().quit()
