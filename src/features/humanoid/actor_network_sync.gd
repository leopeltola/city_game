class_name ActorNetworkSync
extends Node
## Play remote poses on the sender's physics timeline.

class Snapshot:
	var tick: int
	var hit_id: int
	var pose: Transform3D

	func _init(h: Humanoid) -> void:
		tick = h.network_tick
		hit_id = h.network_hit_id
		pose = Transform3D(Basis.from_euler(h.network_rotation), h.network_position)


@export var max_snap_distance := 5.0
@export var buffer_intervals := 2.0
@onready var _sync: MultiplayerSynchronizer = %MultiplayerSynchronizer
var _samples: Array[Snapshot] = []
var _play_tick := 0
var _timeline_restarted := false
var _push_target := Vector3.ZERO
var _push_offset := Vector3.ZERO
var _push_age := 0.0
var _push_id := 0
var _blend_time := 0.0
var disabled := false:
	set(value):
		disabled = value
		if value:
			reset()


func reset() -> void:
	_samples.clear()
	_push_id = 0


## Preview just the initial impulse, relative to normal playback. Predicting
## the entire flight would require knowing the target's input and velocity.
const MAX_PUSH_LEAD := 0.4
const RESPONSE_TIME := 0.04
const HANDOFF_TIME := 0.2


func predict_knockback(force: Vector3, hit_id: int) -> void:
	var h := owner as Humanoid
	if disabled or h.is_local or h.is_ragdolled:
		return
	if _push_id == 0:
		_push_offset = Vector3.ZERO
	_push_target = (_push_offset + force * RESPONSE_TIME).limit_length(MAX_PUSH_LEAD)
	_push_age = 0.0
	_blend_time = 0.0
	_push_id = hit_id


func _preview_push(h: Humanoid, pose: Transform3D, played_hit: int) -> Vector3:
	var dt := 1.0 / Engine.physics_ticks_per_second
	_push_age += dt
	# Start removing the lead as soon as the interpolated segment includes
	# contact. Time out if a subsequent hit superseded ours between packets.
	if _blend_time == 0.0 and (played_hit == _push_id or _push_age >= 0.5):
		_push_target = _push_offset
		_blend_time = dt
	elif _blend_time > 0.0:
		_blend_time += dt
	if _blend_time >= HANDOFF_TIME:
		_push_id = 0
		return pose.origin
	if _blend_time > 0.0:
		_push_offset = _push_target * (1.0 - smoothstep(0.0, HANDOFF_TIME, _blend_time))
	else:
		_push_offset = _push_offset.lerp(_push_target, 1.0 - exp(-dt / RESPONSE_TIME))

	# Sweep from the received pose so the preview cannot cross a wall or ceiling.
	var collision := KinematicCollision3D.new()
	if h.test_move(pose, _push_offset, collision):
		_push_offset = collision.get_travel()
	return pose.origin + _push_offset


func interpolate() -> void:
	if disabled:
		return
	var h := owner as Humanoid
	h.global_transform = sample_pose()
	if _timeline_restarted:
		h.reset_physics_interpolation()


## Advance the buffer without moving the body, so recovery can use the
## exact pose that normal movement will continue from on the next tick.
func sample_pose() -> Transform3D:
	var h := owner as Humanoid
	_timeline_restarted = false
	var interval := maxi(1, roundi(_sync.replication_interval * Engine.physics_ticks_per_second))
	var delay := roundi(interval * buffer_intervals)
	if _samples.is_empty() or h.network_tick > _samples[-1].tick:
		var incoming := Snapshot.new(h)
		# Restart playback on spawn, teleport or return to visibility.
		if _samples.is_empty() or (_push_id == 0 and incoming.tick - _samples[-1].tick > 6 * interval) \
				or incoming.pose.origin.distance_to(_samples[-1].pose.origin) > max_snap_distance:
			if not _samples.is_empty():
				_push_id = 0
			_samples.assign([incoming])
			_play_tick = incoming.tick - delay
			_timeline_restarted = true
			return incoming.pose
		_samples.append(incoming)

	# Play one tick per step. Bound backlog after stalls and never extrapolate.
	var latest := _samples[-1].tick
	_play_tick = clampi(_play_tick + 1, latest - delay - interval, latest)
	while _samples.size() > 1 and _samples[1].tick <= _play_tick:
		_samples.pop_front()
	var a := _samples[0]
	var pose := a.pose
	var played_hit := a.hit_id
	if _samples.size() > 1 and _play_tick > a.tick:
		var b := _samples[1]
		played_hit = b.hit_id
		var weight := float(_play_tick - a.tick) / (b.tick - a.tick)
		pose = a.pose.interpolate_with(b.pose, weight)
	if _push_id != 0:
		pose.origin = _preview_push(h, pose, played_hit)
	return pose
