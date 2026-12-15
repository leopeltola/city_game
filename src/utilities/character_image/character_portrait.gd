class_name CharacterPortrait
extends Node3D
## The 3D portrait arrangement: a dressed [Humanoid], its lighting, and the two framing
## cameras. Deliberately viewport-free so the setup can be opened and tuned in the
## editor. [CharacterImage] renders it offscreen through a [SubViewport].

## Portrait framings available.
enum View { FULL_BODY, BUST }

@export var head_look: LookAtModifier3D
@export var hover_material: Material

@onready var _model: Humanoid = %Humanoid
@onready var _full_body_camera: Camera3D = %FullBodyCamera
@onready var _bust_camera: Camera3D = %BustCamera

var _hovered: PropEquip = null
var _original_overlays: Dictionary[MeshInstance3D, Material] = {}


func _ready() -> void:
	# The preview needs animation but never runs movement or network playback.
	_model.set_physics_process(false)
	# The portrait model is not spawned through a MultiplayerSpawner, so its
	# synchronizer would try to replicate a node no other peer knows about.
	for child in _model.get_children():
		if child is MultiplayerSynchronizer:
			child.queue_free()


func set_skin_color(tint: Color) -> void:
	_model.skin_color = tint


## Dresses the model in [param worn_item_ids] (indexed by [enum PropSystem.PropSlot]).
func set_worn(worn_item_ids: Array[int]) -> void:
	if _model.prop_system.worn_slots != worn_item_ids:
		set_hovered(null)
		_model.prop_system.worn_slots = worn_item_ids.duplicate()


## Makes the framing camera for [param view] current.
func set_view(view: View) -> void:
	_camera_for(view).current = true


## Steers the head toward a clamped pointer offset from the center of the preview.
func follow_pointer(offset: Vector2, delta: float) -> void:
	var skeleton := _model.skeleton
	var head_position := skeleton.to_global(skeleton.get_bone_global_pose(head_look.bone).origin)
	var target := Vector3(head_position.x, head_position.y, _full_body_camera.global_position.z)
	target += _full_body_camera.global_basis.x * offset.x * 0.65
	target -= _full_body_camera.global_basis.y * offset.y * 0.45
	head_look.global_position = head_look.global_position.lerp(target, 1.0 - exp(-10.0 * delta))


## Finds the nearest worn mesh under a point in the full-body viewport.
func pick_worn(point: Vector2) -> PropEquip:
	var origin := _full_body_camera.project_ray_origin(point)
	var direction := _full_body_camera.project_ray_normal(point)
	var nearest: PropEquip = null
	var nearest_distance := INF
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null or not mesh_instance.is_visible_in_tree():
			continue
		# Worn visuals use several layers of scene instances below their equip.
		var equip_node := mesh_instance.get_parent()
		while equip_node != _model and not equip_node is PropEquip:
			equip_node = equip_node.get_parent()
		var equip := equip_node as PropEquip
		if equip == null or not equip.worn or equip.is_queued_for_deletion():
			continue
		var distance := _ray_mesh_distance(mesh_instance, origin, direction)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = equip
	return nearest


## Tints the visible parts of a single wearable while the pointer is over it.
func set_hovered(equip: PropEquip) -> void:
	if equip == _hovered:
		return
	for mesh in _original_overlays:
		if is_instance_valid(mesh):
			mesh.material_overlay = _original_overlays[mesh]
	_original_overlays.clear()
	_hovered = equip
	if equip == null:
		return

	for node in equip.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.is_visible_in_tree():
			_original_overlays[mesh] = mesh.material_overlay
			mesh.material_overlay = hover_material


func _ray_mesh_distance(mesh_instance: MeshInstance3D, origin: Vector3, direction: Vector3) -> float:
	var to_local := mesh_instance.global_transform.affine_inverse()
	var local_origin := to_local * origin
	var local_direction := (to_local.basis * direction).normalized()
	if mesh_instance.get_aabb().intersects_ray(local_origin, local_direction) == null:
		return INF

	var faces := mesh_instance.mesh.get_faces()
	var nearest_distance := INF
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(
			local_origin, local_direction, faces[i], faces[i + 1], faces[i + 2]
		)
		if hit != null:
			var world_hit := mesh_instance.to_global(hit)
			nearest_distance = minf(nearest_distance, origin.distance_squared_to(world_hit))
	return nearest_distance


func _camera_for(view: View) -> Camera3D:
	return _bust_camera if view == View.BUST else _full_body_camera
