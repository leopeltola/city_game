extends Node3D
## A short, world-anchored burst. Orient once so each viewer sees the silhouette.

var heavy := false


func _ready() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera:
		global_basis = camera.global_basis
	rotate_object_local(Vector3.BACK, randf_range(-0.3, 0.3))
	scale = Vector3.ONE * (1.15 if heavy else 0.8)
	var rays := 9 if heavy else 7
	var puffs := 6 if heavy else 4

	var flash := _mesh(7, 3, Color("#fff4d2"))
	var gold := _mesh(4, 1, Color("#ffb444"))
	var ivory := _mesh(4, 1, Color("#fff1bf"))
	var dust := _mesh(7, 3, Color("#e6d6bf"), false)
	var tween := create_tween().set_parallel()
	tween.set_speed_scale(0.8 if heavy else 1.15)

	var core := _piece(flash, Vector3.ZERO, Vector3.ONE * 0.34)
	tween.tween_property(core, "scale", Vector3.ZERO, 0.105).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	for i in rays:
		var angle := TAU * i / rays + randf_range(-0.13, 0.13)
		var axis := Vector3.UP.rotated(Vector3.BACK, angle)
		var long_ray := i % 2 == 0
		var length := 0.41 if long_ray else 0.24
		var duration := randf_range(0.14, 0.21)
		var ray := _piece(ivory if long_ray else gold, axis * length * 0.5, Vector3(0.085, length, 0.085))
		ray.rotation.z = angle
		var end := axis * (length + randf_range(0.14, 0.28))
		tween.tween_property(ray, "position", end, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(ray, "scale", Vector3.ZERO, duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

	for i in puffs:
		var angle := TAU * (i + 0.5) / puffs
		var axis := Vector3.RIGHT.rotated(Vector3.BACK, angle)
		var puff := _piece(dust, axis * 0.09, Vector3.ONE * 0.05)
		var end := axis * randf_range(0.32, 0.53) + Vector3.UP * 0.12
		var duration := randf_range(0.26, 0.38)
		tween.tween_property(puff, "position", end, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(puff, "scale", Vector3.ONE * randf_range(0.1, 0.18), 0.07)
		tween.tween_property(puff, "scale", Vector3.ZERO, duration - 0.07).set_delay(0.07)

	tween.finished.connect(queue_free)


func _mesh(segments: int, rings: int, color: Color, unshaded := true) -> SphereMesh:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	if unshaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var shape := SphereMesh.new()
	shape.radial_segments = segments
	shape.rings = rings
	shape.material = material
	return shape


func _piece(shape: Mesh, offset: Vector3, size: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = shape
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.position = offset
	piece.scale = size
	add_child(piece)
	return piece
