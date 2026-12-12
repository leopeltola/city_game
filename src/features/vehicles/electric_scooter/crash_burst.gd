extends "res://src/features/items/melee/melee_impact.gd"
## Keep the familiar hit flash, with a second layer of sparks thrown off the deck.

var severity := 0.0


func _ready() -> void:
	heavy = severity >= 0.5
	super()
	scale *= 1.0 + severity * 0.4

	var sparks := CPUParticles3D.new()
	sparks.emitting = false
	sparks.one_shot = true
	sparks.amount = 8 + roundi(14 * severity)
	sparks.lifetime = 0.48
	sparks.explosiveness = 1.0
	sparks.direction = Vector3.UP
	sparks.spread = 78.0
	sparks.gravity = Vector3.DOWN * 17.0
	sparks.initial_velocity_min = 1.8
	sparks.initial_velocity_max = 3.0 + severity * 2.5
	sparks.particle_flag_align_y = true
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.mesh = _mesh(4, 1, Color("#ffb03d"))
	sparks.mesh.radius = 0.018
	sparks.mesh.height = 0.16
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(0.5, 0.8))
	shrink.add_point(Vector2(1, 0))
	sparks.scale_amount_curve = shrink
	# Independent of the camera-facing flash and its shorter lifetime.
	get_parent().add_child(sparks)
	sparks.global_position = global_position
	sparks.finished.connect(sparks.queue_free)
	sparks.emitting = true
