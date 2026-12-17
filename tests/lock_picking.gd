extends Node
## godot --headless res://tests/lock_picking.tscn

const Mechanism = preload("res://src/features/crime/lock_picking/pin_mechanism.gd")
const Profile = preload("res://src/features/crime/lock_picking/lock_profile.gd")


func _ready() -> void:
	get_tree().create_timer(5).timeout.connect(get_tree().quit.bind(1))
	Net.is_connected = true
	var profile := Profile.new()
	for count in range(1, 9):
		profile.pin_count = count
		var m := Mechanism.new(profile, 54, 100)
		var replay := Mechanism.new(profile, 54, 100)
		for tick in 4000:
			if m.finished():
				break
			var pressed := m.tension + m._velocity * 0.1 < m.targets[m.pin]
			m.step(pressed)
			replay.step(pressed)
		assert(m.pin == count and m.condition == 100)
		assert(replay.finished() and replay.condition == m.condition)

	_test_timing(profile)
	var strained := Mechanism.new(profile, 45, 100)
	while strained.zone == Mechanism.Zone.LOW:
		strained.step(true)
	for tick in 3:
		strained.step(true)
	assert(strained.progress > 0 and strained.condition == 100)
	while strained.zone == Mechanism.Zone.IDEAL:
		strained.step(true)
	for tick in 3:
		strained.step(true)
	assert(strained.condition == 100)
	for tick in 70:
		strained.step(true)
	assert(strained.condition < 100 and not strained.finished())
	var item := ItemManager.create_item_of_type(&"lock_pick_set")
	ItemManager.apply_pick_wear(item, strained.condition)
	var remaining: float = ItemManager.get_item_data(item, &"condition")
	assert(remaining == strained.condition)
	var retry := Mechanism.new(profile, 45, remaining)
	assert(retry.targets == strained.targets and retry.progress == 0)
	for tick in 420:
		retry.step(true)
	assert(retry.finished() and retry.pin == 0 and retry.condition == 0)
	ItemManager.apply_pick_wear(item, retry.condition)
	assert(not ItemManager.has_item(item))
	_test_interruption()
	print("Lock picking passed")
	get_tree().quit()


# Sample every 100 ms. Reversing only after crossing the target should
# overshoot, while anticipating the spring should remain consistently viable.
func _test_timing(profile: Resource) -> void:
	profile.pin_count = 4
	var late_wins := 0
	var early_wins := 0
	for pattern in 20:
		for lead in [0.0, 0.1]:
			var m := Mechanism.new(profile, pattern, 100)
			var pressed := false
			var previous := 0.0
			for tick in 2400:
				if tick % 6 == 0:
					var speed := (m.tension - previous) * 10
					pressed = m.tension + speed * lead < m.targets[m.pin]
					previous = m.tension
				m.step(pressed)
				if m.finished():
					break
			if m.pin == profile.pin_count:
				if lead == 0:
					late_wins += 1
				else:
					early_wins += 1
	print("Timing trials out of 20, reactive ", late_wins, ", predictive ", early_wins)
	assert(late_wins < 5 and early_wins >= 15)


func _test_interruption() -> void:
	var door := preload("res://src/features/city/dormitory/dorm_door.tscn").instantiate()
	add_child(door)
	door.owner_id = 2
	door.locked = true
	assert(door.door_lock.claimed)
	var picker := Player.new()
	var session = door.picking
	var item := ItemManager.create_item_of_type(&"lock_pick_set")
	session._picker = picker
	session._peer = 1
	session._item = item
	session._state = Mechanism.new(door.lock_profile, 42, 78)
	picker.struck.connect(session._interrupt)
	var prompt := preload("res://src/features/hud/prompts/lock_pick_prompt.tscn").instantiate()
	add_child(prompt)
	prompt.begin(session, Mechanism.new(door.lock_profile, 42, 78))
	assert(prompt.visible)
	picker._on_hit_received(1)
	assert(not prompt.visible and door.locked and session._state == null)
	assert(ItemManager.get_item_data(item, &"condition") == 78.0)
	picker.free()
