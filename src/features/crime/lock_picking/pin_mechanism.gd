extends RefCounted
## Deterministic fixed-step mechanism shared by prediction and server replay.
enum Zone { LOW, IDEAL, HIGH, EXCESSIVE }
const STEP := 1.0 / 60
const TRANSFER := 0.34
const SHOULDER := 0.065

var targets := PackedFloat64Array()
var springs := PackedFloat64Array()
var width: float
var set_time: float
var speed: float
var condition: float
var pin := 0
var tension := 0.0
var progress := 0.0
var transfer := 0.0
var zone := Zone.LOW
var _velocity := 0.0
var _overload := 0.0
var _miss := 0.0


func _init(profile: Resource, pattern: int, remaining: float) -> void:
	width = profile.target_width
	set_time = profile.seconds_per_pin
	speed = profile.tension_speed
	condition = remaining
	var rng := RandomNumberGenerator.new()
	rng.seed = pattern
	for i in profile.pin_count:
		# Alternate short and long lifts. Leave space above for both strain zones.
		var low := width * 0.5 + 0.08
		var high := 0.77 - width * 0.5
		var fraction: float = (rng.randf_range(0.06, 0.94) + i % 2) / 2.0
		targets.append(lerpf(low, high, fraction))
		springs.append(rng.randf_range(0.8, 1.22))


func finished() -> bool:
	return condition <= 0 or pin == targets.size()


func step(pressed: bool) -> void:
	if finished():
		return
	if transfer > 0:
		transfer = maxf(0, transfer - STEP)
		return
	# Each spring resists more as it compresses. Reversing takes time, so
	# the player must ease off before the shoe reaches the upper mark.
	var load_factor := springs[pin] * (0.78 + 0.48 * tension)
	var acceleration := 2.0 - load_factor if pressed else -load_factor
	_velocity = clampf(_velocity + acceleration * speed * 7.5 * STEP, -speed, speed)
	tension = clampf(tension + _velocity * STEP, 0, 1)
	if tension == 0 or tension == 1:
		_velocity = 0
	var offset := tension - targets[pin]
	if offset < -width / 2:
		zone = Zone.LOW
	elif offset <= width / 2:
		zone = Zone.IDEAL
	elif offset <= width / 2 + SHOULDER:
		zone = Zone.HIGH
	else:
		zone = Zone.EXCESSIVE

	# Strain dissipates gradually. Skimming the edge cannot reset it every frame.
	_overload = clampf(_overload + STEP * (1.0 if zone >= Zone.HIGH else -0.55), 0, 0.24)
	if zone >= Zone.HIGH and _overload > 0.085:
		condition = maxf(0, condition - STEP * (46 if zone == Zone.EXCESSIVE else 17))
	if zone == Zone.IDEAL:
		_miss = 0
		progress += STEP / set_time
	else:
		_miss += STEP
		if zone == Zone.HIGH and _miss < 0.1:
			progress += 0.2 * STEP / set_time
		elif _miss > 0.09 or zone == Zone.EXCESSIVE:
			progress = maxf(0, progress - STEP * 1.15)
	if progress >= 1 and condition > 0:
		pin += 1
		transfer = TRANSFER
		tension = 0
		progress = 0
		_velocity = 0
		_miss = 0
		_overload = 0
		zone = Zone.LOW
