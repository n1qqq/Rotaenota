extends RefCounted

# Stable IDs are source note indices, not timestamps (chords can share a time).
# Visibility is reset on rewind; judgement results survive it.
const RESUME_GRACE_SECONDS := 0.2
var notes: Array[Dictionary] = []
var shown_ids: Dictionary = {}
var resolved_ids: Dictionary = {}
var _cursor := 0
var _minimum_note_time := -INF
var error_message := ""


func configure(source_notes: Array, bpm_map: RefCounted, lead_beats: float) -> Error:
	notes.clear()
	shown_ids.clear()
	resolved_ids.clear()
	_cursor = 0
	_minimum_note_time = -INF
	error_message = ""
	for id in range(source_notes.size()):
		var note: Dictionary = source_notes[id].duplicate(true)
		var params: Array = note.get("params", [])
		var beat_index := 0 if note.get("type", "") in ["r", "rotate"] else 1
		if params.size() <= beat_index or not (params[beat_index] is int or params[beat_index] is float):
			error_message = "Note %d is missing a numeric beat" % id
			return ERR_INVALID_DATA
		var beat := float(params[beat_index])
		if not is_finite(beat):
			error_message = "Note %d has a non-finite beat" % id
			return ERR_INVALID_DATA
		note["id"] = id
		note["beat"] = beat
		note["time_seconds"] = bpm_map.beat_to_seconds(beat)
		# Even at extreme tempo/speed, a hittable note must already be visible.
		note["spawn_seconds"] = minf(bpm_map.beat_to_seconds(beat - lead_beats), note.time_seconds - .160)
		notes.append(note)
	notes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.spawn_seconds == b.spawn_seconds:
			return a.id < b.id
		return a.spawn_seconds < b.spawn_seconds)
	return OK


func take_visible(chart_seconds: float) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	while _cursor < notes.size() and notes[_cursor].spawn_seconds <= chart_seconds:
		var note := notes[_cursor]
		_cursor += 1
		if note.time_seconds >= _minimum_note_time and not shown_ids.has(note.id) and not resolved_ids.has(note.id):
			shown_ids[note.id] = true
			result.append(note)
	return result


func resolve_note(id: int, result: String) -> void:
	if id >= 0 and id < notes.size() and shown_ids.has(id):
		resolved_ids[id] = result


func rewind_to(pause_seconds: float) -> void:
	# Eligibility uses judgement time relative to the pause, not spawn/rewind time.
	# Exactly 200 ms before pause remains eligible. Older cutoffs never move back.
	_minimum_note_time = maxf(_minimum_note_time, pause_seconds - RESUME_GRACE_SECONDS)
	shown_ids.clear()
	_cursor = 0
	# Scan from the start so eligible notes whose lead-in began before the rewind
	# position can be recreated immediately on the next clock update.
