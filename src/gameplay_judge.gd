extends RefCounted

signal judged(id: int, result: String, error: float, detail: String)
signal released(id: int)
signal catch_activated(id: int)

const Rules = preload("res://src/judgement_rules.gd")
const InputHistory = preload("res://src/input_history.gd")
var history = InputHistory.new()
var notes: Array[Dictionary] = []
var pending: Dictionary = {}
var results: Dictionary = {}
var activated_catches: Dictionary = {}
var _next := 0
var _minimum_time := -INF
var time := -INF
var center := Vector2.ZERO
var screen_width := 1280.0
var ring_radius := 600.0
var acceleration := 0.0
var acceleration_valid := false
var angular_velocity := 0.0
var velocity_valid := false
var use_rotate_acceleration := false
var spatial_plus_window := Rules.PLUS_WINDOW

func configure(source: Array) -> void:
	notes.assign(source)
	notes.sort_custom(func(a, b):
		return a.id < b.id if a.time_seconds == b.time_seconds else a.time_seconds < b.time_seconds)
	pending.clear()
	results.clear()
	activated_catches.clear()
	history.clear()
	_next = 0
	_minimum_time = -INF
	time = -INF

func set_geometry(origin: Vector2, width: float, radius: float) -> void:
	center = origin
	screen_width = maxf(1.0, width)
	ring_radius = radius

func clear_input() -> void:
	history.clear()
	acceleration_valid = false
	velocity_valid = false

func rewind(pause_time: float, rewind_time: float) -> void:
	_minimum_time = maxf(_minimum_time, pause_time - .200)
	pending.clear()
	_next = 0
	time = rewind_time
	clear_input()

func _enqueue(now: float) -> void:
	while _next < notes.size() and notes[_next].time_seconds - Rules.TAP_EARLY <= now + Rules.EPS:
		var note := notes[_next]
		_next += 1
		if results.has(note.id) or note.time_seconds < _minimum_time or Rules.kind(note.type) == "line": continue
		pending[note.id] = {"note": note, "kind": Rules.kind(note.type), "best": "", "error": 0.0, "confirmed": false}

# Call on timestamped sensor frames and touch events, using the same chart clock.
func advance(now: float, angle: float, angle_valid: bool, angular_acceleration: float = 0.0, accel_valid: bool = false, velocity: float = 0.0, speed_valid: bool = false) -> void:
	if now < time - Rules.EPS: return
	time = now
	history.sample_motion(now, angle, angle_valid)
	history.sample_contacts(now)
	acceleration = angular_acceleration
	acceleration_valid = accel_valid
	angular_velocity = velocity
	velocity_valid = speed_valid
	_enqueue(now)
	_evaluate()

func press(id: int, position: Vector2) -> void:
	history.press(id, position, time)
	# Only Tap and Slide share the per-contact blocking queue. Others never consume a click.
	for state in pending.values():
		if state.kind not in ["tap", "slide"] or not _matches(state, id): continue
		var error: float = time - state.note.time_seconds
		if error < -Rules.TAP_EARLY - Rules.EPS or error > Rules.WINDOW + Rules.EPS: continue
		if state.kind == "tap":
			var result := Rules.tap_result(error)
			if result != "":
				_confirm(state, result, error)
				_release(state)
		elif not state.confirmed and absf(error) <= Rules.PLUS_WINDOW + Rules.EPS:
			_confirm(state, Rules.PERFECT_PLUS, error)
			_release(state)
		break
	_evaluate()

func move(id: int, position: Vector2) -> void:
	history.move(id, position, time)
	_evaluate()

func release_touch(id: int) -> void:
	history.release(id)

func _matches(state: Dictionary, id: int) -> bool:
	if not history.motion_valid: return false
	if history.touches[id].position.distance_squared_to(center) < 1.0: return false
	return Rules.touch_matches(deg_to_rad(float(state.note.params[0])), history.touch_angle(id, center), history.device_angle)

func _blocked(state: Dictionary, id: int) -> bool:
	for earlier in pending.values():
		if earlier.note.id == state.note.id: return false
		if earlier.kind in ["tap", "slide"] and _matches(earlier, id): return true
	return false

func _offer(state: Dictionary, result: String, error: float) -> void:
	if state.confirmed or Rules.RANK[result] <= Rules.RANK[state.best]: return
	state.best = result
	state.error = error
	if result == Rules.PERFECT_PLUS: _confirm(state, result, error)

func _confirm(state: Dictionary, result: String, error: float) -> void:
	if state.confirmed: return
	state.confirmed = true
	state.best = result
	state.error = error
	results[state.note.id] = result
	judged.emit(state.note.id, result, error, Rules.feedback(state.kind, result, error))

func _release(state: Dictionary) -> void:
	pending.erase(state.note.id)
	released.emit(state.note.id)

func _evaluate() -> void:
	for state in pending.values():
		var error: float = time - state.note.time_seconds
		var check_history: bool = state.kind == "catch" and error >= -Rules.WINDOW - Rules.EPS
		if check_history and not activated_catches.has(state.note.id) and history.motion_valid:
			var at: float = state.note.time_seconds
			var angle: float = deg_to_rad(float(state.note.params[0]))
			if history.catch_error(angle, at - Rules.WINDOW, minf(time, at + Rules.WINDOW)) <= Rules.CATCH_GOOD_ANGLE + Rules.EPS:
				activated_catches[state.note.id] = true
				catch_activated.emit(state.note.id)
		if not state.confirmed and (absf(error) <= Rules.WINDOW + Rules.EPS or check_history):
			match state.kind:
				"slide":
					if absf(error) <= Rules.PLUS_WINDOW + Rules.EPS:
						for id in history.touches:
							if _matches(state, id) and not _blocked(state, id):
								_offer(state, Rules.PERFECT_PLUS, error)
								break
				"flick":
					for id in history.touches:
						if not _matches(state, id): continue
						var start: float = state.note.time_seconds - Rules.WINDOW
						var speed := maxf(history.touch_speed(id, time, start), history.relative_speed(id, time, start, ring_radius))
						if speed >= screen_width * .5 and absf(error) <= Rules.PLUS_WINDOW + Rules.EPS:
							_offer(state, Rules.PERFECT_PLUS, error)
						elif speed >= screen_width * .25:
							_offer(state, Rules.GOOD, error)
				"catch":
					if history.motion_valid:
						var at: float = state.note.time_seconds
						var angle := deg_to_rad(float(state.note.params[0]))
						if history.catch_error(angle, at - spatial_plus_window, minf(time, at + spatial_plus_window)) <= Rules.CATCH_PLUS_ANGLE + Rules.EPS:
							_offer(state, Rules.PERFECT_PLUS, error)
						elif history.catch_error(angle, at - Rules.WINDOW, minf(time, at + Rules.WINDOW)) <= Rules.CATCH_GOOD_ANGLE + Rules.EPS:
							_offer(state, Rules.GOOD, error)
				"rotate":
					var direction := -1.0 if state.note.get("direction", "clockwise") == "clockwise" else 1.0
					# Normalize independently: neither channel can cancel the other or
					# combine two sub-threshold motions into a higher judgement.
					var strength := 0.0
					if velocity_valid:
						strength = maxf(strength, angular_velocity * direction / Rules.ROTATE_PLUS_SPEED)
					if use_rotate_acceleration and acceleration_valid:
						strength = maxf(strength, acceleration * direction / Rules.ROTATE_PLUS_ACCEL)
					if strength >= 1.0 - Rules.EPS and absf(error) <= spatial_plus_window + Rules.EPS:
						_offer(state, Rules.PERFECT_PLUS, error)
					elif strength >= .5 - Rules.EPS:
						_offer(state, Rules.GOOD, error)
		if state.confirmed and error >= -Rules.EPS:
			_release(state)
		elif error > Rules.WINDOW + Rules.EPS:
			# Non-tap Good stays provisional until the late deadline, allowing upgrades.
			_confirm(state, Rules.MISS if state.best == "" else state.best, maxf(error, state.error))
			_release(state)
