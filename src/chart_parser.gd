class_name ChartParser

const LINE_FUNCTION_ALIASES := {
	"l": "linear", "pi": "power_in", "po": "power_out", "s": "sine_in_out",
	"ap": "arc_plus", "am": "arc_minus", "w": "wave", "end": "end"
}


static func parse_chart(text: String) -> Dictionary:
	var chart = {
		"metadata": [],
		"notes": [],
		"lines": [],
		"error": ""
	}
	var lines = text.split("\n")
	var line_nodes: Array[Dictionary] = []
	for index in range(lines.size()):
		var line: String = lines[index]
		# Remove Comments
		line = _preprocess_line(line)
		if line.is_empty():
			continue
		# Separate: ':'
		var parts = line.split(":", false, 1)
		if parts.size() != 2:
			var header := _clean_commands(line.split("|", false))
			if header.size() >= 2 and header[0] in ["m", "meta"] and header[1] in ["l", "line"]:
				chart.error = "Line %d: expected six parameters" % (index + 1)
				return chart
			push_warning("Unknown Format: " + line)
			continue
		var command_part = parts[0].strip_edges()
		var value_part = parts[1].strip_edges()
		# Separate: '|'
		var commands = command_part.split("|", false)
		commands = _clean_commands(commands)
		if commands.size() >= 2 and commands[0] in ["m", "meta"] and commands[1] in ["l", "line"]:
			if commands.size() != 2:
				chart.error = "Line %d: expected m/meta | l/line" % (index + 1)
				return chart
			var node := _parse_line_node(value_part, index + 1)
			if node.is_empty():
				chart.error = "Line %d: invalid Line fields" % (index + 1)
				return chart
			line_nodes.append(node)
			continue
		if commands.is_empty():
			continue
		# Commands Details
		match commands[0]:
			"m", "meta":
				_parse_meta(chart, commands.slice(1), value_part)
			"n", "note":
				_parse_note(chart, commands.slice(1), value_part)
			_:
				push_warning("Unknown Command: " + commands[0])
	chart.error = _build_line_paths(line_nodes, chart.lines)
	if chart.error != "": chart.lines.clear()
	return chart

static func _decimal(value: String, signed: bool = false) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^-?(?:0|[1-9][0-9]*)(?:\\.[0-9]+)?$" if signed else "^(?:0|[1-9][0-9]*)(?:\\.[0-9]+)?$")
	return pattern.search(value) != null and is_finite(value.to_float())

static func _parse_line_node(value: String, source_line: int) -> Dictionary:
	var fields := value.split("|", true)
	if fields.size() != 6: return {}
	for i in range(fields.size()): fields[i] = fields[i].strip_edges()
	if not fields[0].is_valid_int() or not fields[1].is_valid_int(): return {}
	if not _decimal(fields[0]) or not _decimal(fields[1]) or not _decimal(fields[2]) or not _decimal(fields[3], true): return {}
	var fn: String = LINE_FUNCTION_ALIASES.get(fields[4], fields[4])
	var coefficient: String = fields[5]
	if fn in ["linear", "end"]:
		if coefficient != "1": return {}
	elif fn in ["power_in", "power_out", "sine_in_out", "arc_plus", "arc_minus", "wave"]:
		if coefficient not in ["1/3", "1/2", "1", "2", "3"]: return {}
	else: return {}
	return {"path": fields[0].to_int(), "index": fields[1].to_int(), "beat": fields[2].to_float(),
		"angle": fields[3].to_float(), "beat_text": fields[2], "angle_text": fields[3],
		"function": fn, "coefficient": coefficient, "source_line": source_line}

static func serialize_line_paths(paths: Array) -> Dictionary:
	var output: Array[String] = []
	var path_number := 0
	for path in paths:
		var nodes: Array = path.get("nodes", [])
		for index in range(nodes.size()):
			var node: Dictionary = nodes[index]
			var beat_text: String = node.get("beat_text", _output_number(node.get("beat", NAN)))
			var angle_text: String = node.get("angle_text", _output_number(node.get("angle", NAN)))
			output.append("m | line : %d | %d | %s | %s | %s | %s" %
				[path_number, index, beat_text, angle_text, node.get("function", ""), node.get("coefficient", "")])
		path_number += 1
	var serialized := "\n".join(output)
	var parsed := parse_chart(serialized)
	if parsed.error != "": return {"text": "", "error": parsed.error}
	for p in range(paths.size()):
		var originals: Array = paths[p].nodes
		var rounded: Array = parsed.lines[p].nodes
		for i in range(1, originals.size()):
			if float(originals[i].beat) > float(originals[i - 1].beat) and rounded[i].beat == rounded[i - 1].beat:
				return {"text": "", "error": "Line %d: decimal output collapses distinct beats" % originals[i].get("source_line", 0)}
	return {"text": serialized, "error": ""}

static func _output_number(value: float) -> String:
	if not is_finite(value): return "nan"
	var result := String.num(value, 15)
	while result.contains(".") and result.ends_with("0"): result = result.substr(0, result.length() - 1)
	if result.ends_with("."): result = result.substr(0, result.length() - 1)
	return result

static func _build_line_paths(nodes: Array[Dictionary], paths: Array) -> String:
	var by_path := {}
	for node in nodes:
		if not by_path.has(node.path): by_path[node.path] = []
		by_path[node.path].append(node)
	var ids := by_path.keys()
	ids.sort()
	for id in ids:
		var ordered: Array = by_path[id]
		ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.index < b.index)
		if ordered.size() < 2: return "Line %d: path needs at least two nodes" % ordered[0].source_line
		for i in range(ordered.size()):
			var node: Dictionary = ordered[i]
			if node.index != i: return "Line %d: duplicate or missing node index" % node.source_line
			if (node.function == "end") != (i == ordered.size() - 1):
				return "Line %d: end must appear only on the final node" % node.source_line
			if i > 0:
				var previous: Dictionary = ordered[i - 1]
				if node.beat < previous.beat: return "Line %d: beats must not decrease" % node.source_line
				if node.beat == previous.beat and absf(wrapf(node.angle - previous.angle, -180.0, 180.0)) < 0.0000001:
					return "Line %d: same-beat segment collapses to one point" % node.source_line
		paths.append({"path": id, "nodes": ordered})
	return ""

static func _preprocess_line(line: String) -> String:
	var comment_start = line.find("//")
	if comment_start == -1:
		comment_start = line.find("#")
	# Keep the part before the comment signature
	if comment_start != -1:
		line = line.substr(0, comment_start)
	return line.strip_edges()

static func _clean_commands(commands: Array) -> Array:
	var cleaned = []
	for cmd in commands:
		cmd = cmd.strip_edges()
		if not cmd.is_empty():
			cleaned.append(cmd)
	return cleaned

static func _parse_meta(chart: Dictionary, commands: Array, value: String) -> void:
	if commands.is_empty():
		push_warning("Empty metadata statement.")
		return
	commands = _clean_commands(commands)
	match commands[0]:
		"b", "bpm":
			_parse_bpm(chart, value)

static func _parse_bpm(chart: Dictionary, value: String) -> void:
	chart.metadata.append({ bpm = _parse_values(value) })

static func _parse_note(chart: Dictionary, commands: Array, value: String):
	if commands.is_empty():
		push_warning("Improper format: lacking note type.")
		return
	var note = {
		type = commands[0],
		subtype = commands[1] if commands.size() > 1 else "",
		params = _parse_values(value),
	}
	if note.type in _rotate:
		if note.subtype in _rotate_red:
			note.direction = "clockwise"
		elif note.subtype in _rotate_blue:
			note.direction = "counterclockwise"
	if note.type in _slide:
		if note.subtype in _slide_large:
			note.style = "large"
		elif note.subtype in _slide_small:
			note.style = "small"
	chart.notes.append(note)

static func _parse_values(value_str: String) -> Array:
	var values = []
	for part in value_str.split("|", false):
		part = part.strip_edges()
		if part.is_empty():
			continue
		if part.is_valid_int():
			values.append(part.to_int())
		elif part.is_valid_float():
			values.append(part.to_float())
		else:
			values.append(part)
	return values

const _rotate = 		["r", "rotate"]
const _rotate_red = 	["c", "cw", "clockwise", "r", "red"]
const _rotate_blue = 	["cc", "ccw", "counterclockwise", "b", "blue"]
const _slide = 			["s", "slide", "d", "drag"]
const _slide_small = 	["s", "small", "l", "little"]
const _slide_large = 	["b", "big", "L", "Large"]
