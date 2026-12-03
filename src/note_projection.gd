extends RefCounted

# Radius of the judgement line relative to the displayed Panel.png width.
const RING_RADIUS_RATIO := 0.476

static func lead_beats(distance: float, speed: float) -> float:
	return clampf(distance, 1, 10) * 6.0 / pow(clampf(speed, 1, 8), 2)

static func size_scale(setting: float) -> float:
	return 2.0 + (clampf(setting, 1, 10) - 1.0) * 5.0 / 9.0

static func project(note: Dictionary, time: float, device_angle: float, width: float, judgement_radius: float = -1.0, current_beat: float = NAN, speed: float = 4.0) -> Dictionary:
	# Standalone previews without a BPM map use 120 BPM. Live play supplies beats.
	if is_nan(current_beat): current_beat = time * 2.0
	var remaining := maxf(0, float(note.get("beat", note.time_seconds * 2.0)) - current_beat)
	var depth := remaining / (20.0 / pow(clampf(speed, 1, 8), 2))
	var progress := maxf(0, 1.0 - depth)
	var perspective := 1.0 / (1.0 + 3.0 * depth)
	var angle := deg_to_rad(float(note.params[0])) if note.get("kind", "") != "rotate" else 0.0
	angle -= device_angle
	var line_radius := width * RING_RADIUS_RATIO if judgement_radius <= 0 else judgement_radius
	var radius := line_radius * perspective
	return {"offset": Vector2(cos(angle), -sin(angle)) * radius, "rotation": -angle,
		"scale": perspective, "radial_stretch": 1.0 + progress, "radius": radius,
		"alpha": clampf((time - note.spawn_seconds) / .150, 0, 1)}
