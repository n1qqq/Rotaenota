extends RefCounted

const PERFECT_PLUS := "perfect+"
const PERFECT := "perfect"
const GOOD := "good"
const MISS := "miss"
const TOUCH_ANGLE := PI / 12.0
const CATCH_PLUS_ANGLE := PI / 24.0
const CATCH_GOOD_ANGLE := PI / 12.0
const TAP_EARLY := 0.160
const WINDOW := 0.120
const PLUS_WINDOW := 0.080
# 15 degrees / 160 ms, independently tuned from Catch's position tolerance.
const ROTATE_PLUS_SPEED := (PI / 12.0) / 0.160
const ROTATE_GOOD_SPEED := ROTATE_PLUS_SPEED * 0.5
# Starting from rest, 15 degrees in 160 ms: a = 2 * angle / duration^2.
# A tuning estimate, not a requirement imposed by Catch's angular tolerance.
const ROTATE_PLUS_ACCEL := 2.0 * (PI / 12.0) / (0.160 * 0.160)
const ROTATE_GOOD_ACCEL := ROTATE_PLUS_ACCEL * 0.5
const EPS := 0.0000001
const RANK := {"": -1, MISS: 0, GOOD: 1, PERFECT: 2, PERFECT_PLUS: 3}
const LAYER := {"line": 0, "rotate": 1, "slide": 2, "flick": 3, "tap": 4, "catch": 5}

static func kind(type: String) -> String:
	match type:
		"t", "tap": return "tap"
		"s", "slide", "d", "drag": return "slide"
		"f", "flick": return "flick"
		"c", "catch": return "catch"
		"r", "rotate": return "rotate"
	return "line"

static func tap_result(error: float) -> String:
	if error < -TAP_EARLY - EPS or error > WINDOW + EPS:
		return ""
	if absf(error) <= .040 + EPS: return PERFECT_PLUS
	if absf(error) <= .080 + EPS: return PERFECT
	if absf(error) <= WINDOW + EPS: return GOOD
	return MISS

static func touch_matches(note_angle: float, touch_angle: float, device_angle: float) -> bool:
	return absf(wrapf(note_angle - touch_angle - device_angle, -PI, PI)) <= TOUCH_ANGLE + EPS

static func feedback(kind_name: String, result: String, error: float) -> String:
	if kind_name in ["tap", "flick"] and result in [PERFECT, GOOD]:
		return "EARLY" if error < 0 else "LATE"
	if (kind_name == "catch" and result != PERFECT_PLUS) or (kind_name == "rotate" and result in [PERFECT, GOOD]):
		return "OFF"
	return ""

# Draw farther/later notes first. Stable IDs break equal-time/equal-type ties.
static func draw_before(a: Dictionary, b: Dictionary) -> bool:
	if a.time_seconds != b.time_seconds: return a.time_seconds > b.time_seconds
	var a_layer: int = LAYER[kind(a.type)]
	var b_layer: int = LAYER[kind(b.type)]
	if a_layer != b_layer: return a_layer < b_layer
	return a.id > b.id
