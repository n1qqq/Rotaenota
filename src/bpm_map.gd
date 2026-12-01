extends RefCounted

# A BPM change takes effect at its beat. Duplicate beats use the last declaration.
# Beat zero is always chart time zero; negative chart time uses the first tempo.
const DEFAULT_BPM := 120.0
var segments: Array[Dictionary] = []
var error_message := ""


func configure(metadata: Array) -> Error:
	segments.clear()
	error_message = ""
	var changes := {0.0: DEFAULT_BPM}
	for meta in metadata:
		if not meta is Dictionary or not meta.has("bpm"):
			continue
		var values = meta.bpm
		if not values is Array or values.size() != 2:
			return _invalid("BPM requires: tempo | beat")
		if not _finite_number(values[0]) or not _finite_number(values[1]):
			return _invalid("BPM and beat must be finite numbers")
		if values[0] <= 0 or values[1] < 0:
			return _invalid("BPM must be positive; BPM change beats must be nonnegative")
		changes[float(values[1])] = float(values[0])
	var beats := changes.keys()
	beats.sort()
	var seconds := 0.0
	for beat in beats:
		if not segments.is_empty():
			var previous: Dictionary = segments.back()
			seconds += (beat - previous.beat) * 60.0 / previous.bpm
		segments.append({"beat": float(beat), "seconds": seconds, "bpm": changes[beat]})
	return OK


func _invalid(message: String) -> Error:
	error_message = message
	segments.clear()
	return ERR_INVALID_DATA


static func _finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _segment_at(value: float, key: String) -> Dictionary:
	var low := 0
	var high := segments.size()
	while low < high:
		var middle := (low + high) / 2
		if segments[middle][key] <= value:
			low = middle + 1
		else:
			high = middle
	return segments[maxi(0, low - 1)]


func beat_to_seconds(beat: float) -> float:
	var segment := _segment_at(beat, "beat")
	return segment.seconds + (beat - segment.beat) * 60.0 / segment.bpm


func seconds_to_beat(seconds: float) -> float:
	var segment := _segment_at(seconds, "seconds")
	return segment.beat + (seconds - segment.seconds) * segment.bpm / 60.0


func bpm_at_seconds(seconds: float) -> float:
	return _segment_at(seconds, "seconds").bpm
