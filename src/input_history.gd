extends RefCounted

const HISTORY_SECONDS := 0.240
const SPEED_SECONDS := 0.120
var touches: Dictionary = {}
var motion: Array[Dictionary] = []
var device_angle := 0.0
var motion_valid := false

func clear() -> void:
	touches.clear()
	motion.clear()
	motion_valid = false

func sample_motion(time: float, angle: float, valid: bool) -> void:
	device_angle = angle
	motion_valid = valid
	if not valid:
		motion.clear()
		return
	if not motion.is_empty() and time < motion.back().t:
		motion.clear()
	if not motion.is_empty() and is_equal_approx(time, motion.back().t):
		motion.back().angle = angle
	else:
		motion.append({"t": time, "angle": angle})
	_trim(motion, time)

func press(id: int, position: Vector2, time: float) -> void:
	touches[id] = {"position": position, "start": time, "path": [{"t": time, "position": position}]}

func move(id: int, position: Vector2, time: float) -> void:
	if not touches.has(id): return
	var touch: Dictionary = touches[id]
	touch.position = position
	var path: Array = touch.path
	if time < path.back().t: return
	if is_equal_approx(time, path.back().t):
		path.back().position = position
	else:
		path.append({"t": time, "position": position})
	_trim(path, time)

func release(id: int) -> void:
	touches.erase(id)

func sample_contacts(time: float) -> void:
	# Stationary time is part of the trajectory. Otherwise the first movement after
	# a long hold would be smeared across the entire time since the previous event.
	for id in touches:
		move(id, touches[id].position, time)

func _trim(samples: Array, time: float) -> void:
	while samples.size() > 2 and samples[1].t < time - HISTORY_SECONDS:
		samples.pop_front()

func touch_angle(id: int, center: Vector2) -> float:
	var offset: Vector2 = touches[id].position - center
	return atan2(-offset.y, offset.x)

# Sum segment lengths, including reversals. Clip the first segment at the
# current rolling-window boundary; no full-second delay and no net-displacement shortcut.
func touch_speed(id: int, time: float, window_start: float) -> float:
	var touch: Dictionary = touches[id]
	var start := maxf(maxf(time - SPEED_SECONDS, window_start), touch.start)
	if time <= start: return 0.0
	var path: Array = touch.path
	var distance := 0.0
	for i in range(1, path.size()):
		var a: Dictionary = path[i - 1]
		var b: Dictionary = path[i]
		var overlap := maxf(0.0, minf(time, b.t) - maxf(start, a.t))
		if b.t > a.t:
			distance += a.position.distance_to(b.position) * overlap / (b.t - a.t)
	return distance / (time - start)

func rotation_speed(time: float, window_start: float, absolute: bool = true) -> float:
	if motion.size() < 2: return 0.0
	var start := maxf(maxf(time - SPEED_SECONDS, window_start), motion[0].t)
	if time <= start: return 0.0
	var distance := 0.0
	for i in range(1, motion.size()):
		var a: Dictionary = motion[i - 1]
		var b: Dictionary = motion[i]
		var overlap := maxf(0.0, minf(time, b.t) - maxf(start, a.t))
		var delta := wrapf(b.angle - a.angle, -PI, PI)
		if absolute: delta = absf(delta)
		if b.t > a.t: distance += delta * overlap / (b.t - a.t)
	return distance / (time - start)

func relative_speed(id: int, time: float, window_start: float, radius: float) -> float:
	return rotation_speed(time, maxf(window_start, touches[id].start)) * radius

# Interpolate each measured segment, including crossings between samples.
# Opposite screen sides are equivalent, so target headings repeat every PI.
func catch_error(note_angle: float, start: float, end: float) -> float:
	var best := INF
	for sample in motion:
		if sample.t >= start and sample.t <= end:
			best = minf(best, absf(wrapf(note_angle - sample.angle, -PI / 2, PI / 2)))
	for i in range(1, motion.size()):
		var a: Dictionary = motion[i - 1]
		var b: Dictionary = motion[i]
		var left := maxf(start, a.t)
		var right := minf(end, b.t)
		if left > right or b.t <= a.t: continue
		var delta := wrapf(b.angle - a.angle, -PI, PI)
		var from: float = a.angle + delta * (left - a.t) / (b.t - a.t)
		var to: float = a.angle + delta * (right - a.t) / (b.t - a.t)
		var target := note_angle + roundf((from - note_angle) / PI) * PI
		for candidate in [target - PI, target, target + PI]:
			var nearest := clampf(candidate, minf(from, to), maxf(from, to))
			best = minf(best, absf(candidate - nearest))
	return best
