extends Node3D

@export var radius := 7.0
@export var impulse := 40.0

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if multiplayer.is_server():
		_throw_characters()
	if DisplayServer.get_name() == "headless":
		queue_free()
		return

	_rng.seed = 734
	var spark := BoxMesh.new()
	spark.size = Vector3(0.038, 0.32, 0.038)
	spark.material = _hot_material(Color(5, 2.4, 0.45))
	$Sparks.mesh = spark
	$Sparks.restart()

	var flash := create_tween()
	flash.tween_property($Flash, "light_energy", 0.0, 0.43).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var ball := SphereMesh.new()
	ball.radial_segments = 32
	ball.rings = 19
	for i in 16:
		# Distribute the fireball across a hemisphere, with taller central lobes.
		var up := (i + 0.5) / 16.0
		var axis := Vector3(sqrt(1.0 - up * up), up, 0).rotated(Vector3.UP, i * 2.4)
		_puff(ball, axis, false)
	for i in 22:
		_puff(ball, Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 22), true)
	get_tree().create_timer(3.2).timeout.connect(queue_free)


func _throw_characters() -> void:
	for node in get_tree().get_nodes_in_group(&"humanoids"):
		var actor := node as Humanoid
		var offset := actor.global_position - global_position
		var distance := offset.length()
		if distance >= radius:
			continue
		var outward := Vector3(offset.x, 0, offset.z).normalized()
		var direction := (outward + Vector3.UP * 0.85).normalized()
		var strength := impulse * lerpf(1.0, 0.3, distance / radius)
		actor.get_hit(0.0, direction * strength, true, true)


func _hot_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


func _puff(mesh: Mesh, axis: Vector3, dust: bool) -> void:
	var puff := MeshInstance3D.new()
	puff.mesh = mesh
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://src/features/explosion/billow.gdshader")
	material.set_shader_parameter("dust", dust)
	material.set_shader_parameter("seed_offset", axis.x * 17.0 + axis.y * 8.0)
	puff.material_override = material
	puff.rotation = (Vector3.UP if dust else Vector3.ONE) * _rng.randf_range(-PI, PI)
	puff.scale = Vector3.ONE * 0.01
	add_child(puff)

	var size := _rng.randf_range(0.55, 1.5) if dust else _rng.randf_range(0.8, 1.35)
	var extent := Vector3(1.65, 0.85, 1.65) * size if dust else Vector3.ONE * 3.1 * size
	var peak := axis * (_rng.randf_range(3.7, 5.6) if dust else _rng.randf_range(1.3, 2.4))
	var drift := axis * 0.9 + Vector3.UP * (0.32 if dust else size * 3.6)
	var rise := _rng.randf_range(0.27, 0.46) if dust else _rng.randf_range(0.15, 0.29)
	var decay := _rng.randf_range(0.32, 0.62) if dust else _rng.randf_range(1.35, 2.6)
	var motion := create_tween().set_parallel()
	motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.tween_property(puff, "position", peak, rise)
	motion.tween_property(puff, "scale", extent, rise)
	motion.chain().set_trans(Tween.TRANS_LINEAR)
	motion.tween_property(puff, "position", peak + drift, decay)
	motion.tween_property(puff, "rotation:x", 0.0 if dust else 1.2, decay).as_relative()
	motion.tween_property(puff, "scale", extent * 1.18, decay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	motion.chain().tween_callback(puff.queue_free)

	material.set_shader_parameter("lifetime", rise + decay)
	create_tween().tween_method(func(t: float): material.set_shader_parameter(&"age", t), 0.0, rise + decay, rise + decay)
