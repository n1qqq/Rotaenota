extends RefCounted

# The existing panel is sized by viewport width and cropped at top/bottom.
const RING_RADIUS_RATIO := 0.476

static func lead_beats(distance: float, speed: float) -> float:
	return distance * 4.0 / maxf(speed, 1.0)

static func project(note: Dictionary, time: float, device_angle: float, width: float) -> Dictionary:
	var duration := maxf(.001, note.time_seconds - note.spawn_seconds)
	var progress := clampf((time - note.spawn_seconds) / duration, 0.0, 1.12)
	# Perspective depth yields acceleration toward the player as z approaches zero.
	var perspective := 1.0 / (1.0 + 3.0 * (1.0 - progress))
	var angle := deg_to_rad(float(note.params[0])) if note.get("kind", "") != "rotate" else 0.0
	angle -= device_angle
	var radius := width * RING_RADIUS_RATIO * perspective
	return {"offset": Vector2(cos(angle), -sin(angle)) * radius, "rotation": -angle,
		"scale": perspective, "radial_stretch": 1.0 + .5 * minf(progress, 1.0), "radius": radius}
