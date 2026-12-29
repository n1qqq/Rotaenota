extends Node2D

const NoteProjection = preload("res://src/note_projection.gd")
const LINE_COLOR := Color("#d0fff7")
const MAX_POINTS := 1024
var paths: Array = []
var bpm_map: RefCounted
var note_speed := 4.0
var note_distance := 5.0
var judgement_radius := -1.0
var chart_seconds := 0.0
var device_angle := 0.0
var screen_size := Vector2(1280, 720)

func configure(source_paths: Array, map: RefCounted, speed: float, distance: float) -> void:
	paths = source_paths
	bpm_map = map
	note_speed = speed
	note_distance = distance
	queue_redraw()

func update_line(time: float, angle: float, viewport_size: Vector2, radius: float) -> void:
	chart_seconds = time
	device_angle = angle
	screen_size = viewport_size
	judgement_radius = radius
	queue_redraw()

func first_visible_seconds() -> float:
	var earliest := INF
	var lead: float = NoteProjection.lead_beats(note_distance, note_speed)
	for path in paths:
		var beat: float = path.nodes[0].beat
		var seconds: float = bpm_map.beat_to_seconds(beat)
		earliest = minf(earliest, minf(bpm_map.beat_to_seconds(beat - lead), seconds - .160))
	return earliest

func last_seconds() -> float:
	var latest := -INF
	for path in paths:
		latest = maxf(latest, bpm_map.beat_to_seconds(path.nodes.back().beat))
	return latest

func _draw() -> void:
	if bpm_map == null: return
	var current_beat: float = bpm_map.seconds_to_beat(chart_seconds)
	var far_beat := maxf(current_beat + NoteProjection.lead_beats(note_distance, note_speed),
		bpm_map.seconds_to_beat(chart_seconds + .160))
	var width := .003 * maxf(screen_size.x, screen_size.y)
	for path in paths:
		var nodes: Array = path.nodes
		for i in range(nodes.size() - 1):
			var start: Dictionary = nodes[i]
			var finish: Dictionary = nodes[i + 1]
			var samples: Array[Dictionary] = []
			if start.beat == finish.beat:
				if start.beat <= current_beat or start.beat > far_beat: continue
				samples.append(_sample(start, finish, 0.0, current_beat))
				samples.append(_sample(start, finish, 1.0, current_beat))
			else:
				var low: float = maxf(start.beat, current_beat)
				var high: float = minf(finish.beat, far_beat)
				if high <= low: continue
				var u0: float = (low - start.beat) / (finish.beat - start.beat)
				var u1: float = (high - start.beat) / (finish.beat - start.beat)
				var seeds := mini(128, maxi(16, ceili(absf(finish.angle - start.angle) / 30.0)))
				for j in range(seeds + 1):
					var u := lerpf(u0, u1, float(j) / seeds)
					var point := _sample(start, finish, u, current_beat)
					if not samples.is_empty():
						_subdivide(start, finish, samples.back(), point, current_beat, samples, 0)
					else: samples.append(point)
			_draw_samples(samples, width)

func _draw_samples(samples: Array[Dictionary], width: float) -> void:
	for i in range(1, samples.size()):
		var a: Dictionary = samples[i - 1]
		var b: Dictionary = samples[i]
		var alpha: float = (a.alpha + b.alpha) * .5
		if alpha <= 0.0: continue
		var color := LINE_COLOR
		color.a = alpha
		draw_line(a.position, b.position, color, width, true)
		draw_circle(a.position, width * .5, color, true)
		draw_circle(b.position, width * .5, color, true)

func _subdivide(start: Dictionary, finish: Dictionary, a: Dictionary, b: Dictionary,
		current_beat: float, points: Array[Dictionary], depth: int) -> void:
	var middle := _sample(start, finish, (a.u + b.u) * .5, current_beat)
	if depth < 8 and points.size() < MAX_POINTS - 1 and middle.position.distance_to((a.position + b.position) * .5) > .75:
		_subdivide(start, finish, a, middle, current_beat, points, depth + 1)
		_subdivide(start, finish, middle, b, current_beat, points, depth + 1)
	else: points.append(b)

func _sample(start: Dictionary, finish: Dictionary, u: float, current_beat: float) -> Dictionary:
	var beat: float = lerpf(start.beat, finish.beat, u)
	var angle: float = _angle(start, finish, u)
	var depth := maxf(0.0, beat - current_beat) / (20.0 / (note_speed * note_speed))
	var q := 1.0 / (1.0 + 3.0 * depth)
	var radius := (judgement_radius if judgement_radius > 0 else screen_size.x * NoteProjection.RING_RADIUS_RATIO) * q
	var radians := deg_to_rad(angle) - device_angle
	var position := screen_size * .5 + Vector2(cos(radians), -sin(radians)) * radius
	var spawn := minf(bpm_map.beat_to_seconds(beat - NoteProjection.lead_beats(note_distance, note_speed)),
		bpm_map.beat_to_seconds(beat) - .160)
	return {"u": u, "position": position, "alpha": clampf((chart_seconds - spawn) / .150, 0.0, 1.0)}

static func _angle(start: Dictionary, finish: Dictionary, u: float) -> float:
	if u <= 0.0: return start.angle
	if u >= 1.0: return finish.angle
	var k := 1.0
	match start.coefficient:
		"1/3": k = 1.0 / 3.0
		"1/2": k = .5
		"2": k = 2.0
		"3": k = 3.0
	var easing := u
	var deviation := 0.0
	match start.function:
		"power_in": easing = pow(u, k)
		"power_out": easing = 1.0 - pow(1.0 - u, k)
		"sine_in_out": easing = (1.0 - cos(k * PI * u)) * .5 + u * (1.0 + cos(k * PI)) * .5
		"arc_plus": deviation = 30.0 * (sin(k * PI * u) - u * sin(k * PI))
		"arc_minus": deviation = -30.0 * (sin(k * PI * u) - u * sin(k * PI))
		"wave": deviation = 15.0 * (sin(k * 4.0 * PI * u) - u * sin(k * 4.0 * PI))
	return start.angle + (finish.angle - start.angle) * easing + deviation
