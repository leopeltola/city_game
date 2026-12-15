class_name ActorNetworkSync
extends Node
## Play remote poses on the sender's physics timeline.

class Snapshot:
	var tick: int
	var pose: Transform3D

	func _init(h: Humanoid) -> void:
		tick = h.network_tick
		pose = Transform3D(Basis.from_euler(h.network_rotation), h.network_position)


@export var max_snap_distance := 5.0
@export var buffer_intervals := 2.0
@onready var _sync: MultiplayerSynchronizer = %MultiplayerSynchronizer
var _samples: Array[Snapshot] = []
var _play_tick := 0
var disabled := false:
	set(value):
		disabled = value
		if value:
			reset()


func reset() -> void:
	_samples.clear()


func interpolate() -> void:
	if disabled:
		return
	var h := owner as Humanoid
	var interval := maxi(1, roundi(_sync.replication_interval * Engine.physics_ticks_per_second))
	var delay := roundi(interval * buffer_intervals)
	if _samples.is_empty() or h.network_tick > _samples[-1].tick:
		var incoming := Snapshot.new(h)
		# Restart playback on spawn, teleport or return to visibility.
		if _samples.is_empty() or incoming.tick - _samples[-1].tick > 6 * interval \
				or incoming.pose.origin.distance_to(_samples[-1].pose.origin) > max_snap_distance:
			_samples.assign([incoming])
			_play_tick = incoming.tick - delay
			h.global_transform = incoming.pose
			h.reset_physics_interpolation()
			return
		_samples.append(incoming)

	# Play one tick per step. Bound backlog after stalls and never extrapolate.
	var latest := _samples[-1].tick
	_play_tick = clampi(_play_tick + 1, latest - delay - interval, latest)
	while _samples.size() > 1 and _samples[1].tick <= _play_tick:
		_samples.pop_front()
	var a := _samples[0]
	if _samples.size() == 1 or _play_tick <= a.tick:
		h.global_transform = a.pose
		return
	var b := _samples[1]
	var weight := float(_play_tick - a.tick) / (b.tick - a.tick)
	h.global_transform = a.pose.interpolate_with(b.pose, weight)
