class_name ActorNetworkSync
extends Node
## Plays remote transforms over one replication interval, then filters packet jitter.

@export var interp_speed := 24.0
## Snap immediately on teleports instead of playing the entire displacement.
@export var max_snap_distance := 5.0

@onready var _sync: MultiplayerSynchronizer = %MultiplayerSynchronizer
var _target := Transform3D.IDENTITY
var _sample := Transform3D.IDENTITY
var _remaining := 0.0
var _interp_ready := false
var disabled := false:
	set(value):
		disabled = value
		if value:
			reset()


func reset() -> void:
	_interp_ready = false


func interpolate(delta: float) -> void:
	if disabled:
		return
	var h := owner as Humanoid
	var incoming := Transform3D(Basis.from_euler(h.network_rotation), h.network_position)
	if not _interp_ready or h.global_position.distance_squared_to(incoming.origin) > max_snap_distance * max_snap_distance:
		_target = incoming
		_sample = incoming
		_remaining = 0.0
		_interp_ready = true
		h.global_transform = incoming
		h.reset_physics_interpolation()
		return

	# Start from the current sample if a packet arrives early. Hold the endpoint
	# on late packets so we never predict movement through a stop or a wall.
	if incoming != _target:
		_target = incoming
		_remaining = _sync.replication_interval
	if _remaining <= delta:
		_sample = _target
		_remaining = 0.0
	else:
		_sample = _sample.interpolate_with(_target, delta / _remaining)
		_remaining -= delta

	var k := 1.0 - exp(-interp_speed * delta)
	h.global_transform = h.global_transform.interpolate_with(_sample, k)
