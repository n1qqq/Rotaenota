extends SceneTree

const Parser = preload("res://src/chart_parser.gd")
const BpmMap = preload("res://src/bpm_map.gd")
const LineView = preload("res://src/line_view.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func run() -> void:
	var chart := Parser.parse_chart("m | bpm : 120 | 0\n" +
		"m | line : 3 | 2 | 4 | 90 | end | 1\n" +
		"m | line : 3 | 0 | 0 | -45 | linear | 1\n" +
		"m | line : 3 | 1 | 2 | 30 | arc_plus | 3\n" +
		"n | t : 30 | 2")
	check(chart.error == "" and chart.lines.size() == 1, "Line nodes parse into a path")
	check(chart.lines[0].nodes[0].index == 0 and chart.lines[0].nodes[2].index == 2, "Physical order does not determine node order")
	check(chart.notes.size() == 1 and chart.metadata.size() == 1, "Notes and BPM remain independent")
	var aliases := Parser.parse_chart("m | l : 0 | 0 | 0 | 0 | linear | 1\n" +
		"meta | line : 0 | 1 | 1 | 30 | linear | 1\n" +
		"meta | l : 0 | 2 | 2 | 60 | linear | 1\n" +
		"m | line : 0 | 3 | 3 | 90 | end | 1\n" +
		"n | s | l : 45 | 2")
	check(aliases.error == "" and aliases.lines.size() == 1 and aliases.lines[0].nodes.size() == 4,
		"All four metadata Line spellings can form one path")
	check(aliases.notes.size() == 1 and aliases.notes[0].style == "small",
		"Line l does not change the small Slide subtype")
	check(Parser.parse_chart("meta | l : 0 | 0 | 0 | 0 | linear | 1").error.begins_with("Line 1:"),
		"Line alias still requires a complete path")
	var function_aliases := {"l": "linear", "pi": "power_in", "po": "power_out",
		"s": "sine_in_out", "ap": "arc_plus", "am": "arc_minus", "w": "wave"}
	for short_name in function_aliases:
		var alias_chart := Parser.parse_chart("m | line : 0 | 0 | 0 | 0 | %s | 1\n" % short_name +
			"m | line : 0 | 1 | 1 | 90 | end | 1")
		check(alias_chart.error == "" and alias_chart.lines[0].nodes[0].function == function_aliases[short_name],
			"Line function alias normalizes to its full name: " + short_name)
		var alias_output := Parser.serialize_line_paths(alias_chart.lines)
		check(alias_output.error == "" and alias_output.text.contains("| %s | 1" % function_aliases[short_name]),
			"Line export uses the full function name: " + short_name)
	check(Parser.parse_chart("m | line : 0 | 0 | 0 | 0 | PI | 1\n" +
		"m | line : 0 | 1 | 1 | 90 | end | 1").error != "", "Function aliases remain case-sensitive")
	check(Parser.parse_chart("m | line : 0 | 0 | 0 | 0 | l | 2\n" +
		"m | line : 0 | 1 | 1 | 90 | end | 1").error != "", "Aliases retain coefficient validation")
	var exported := Parser.serialize_line_paths(chart.lines)
	check(exported.error == "" and exported.text.begins_with("m | line : 0 | 0 | 0 | -45"), "Export renumbers paths and preserves decimal text")
	var map := BpmMap.new()
	map.configure(chart.metadata)
	var view := LineView.new()
	root.add_child(view)
	view.configure(chart.lines, map, 4, 5)
	check(is_equal_approx(view.last_seconds(), 2.0), "Line endpoint extends playback")
	check(view.first_visible_seconds() < 0.0, "Line lead-in extends playback start")
	check(is_equal_approx(LineView._angle(chart.lines[0].nodes[0], chart.lines[0].nodes[1], 0), -45), "Curve starts on node")
	check(is_equal_approx(LineView._angle(chart.lines[0].nodes[0], chart.lines[0].nodes[1], 1), 30), "Curve ends on node")
	for invalid in [
		"m | line : 0 | 0 | 0 | 0 | linear | 1\nm | line : 0 | 0 | 1 | 90 | end | 1",
		"m | line : 0 | 0 | 0 | 0 | linear | 1\nm | line : 0 | 2 | 1 | 90 | end | 1",
		"m | line : 0 | 0 | 2 | 0 | linear | 1\nm | line : 0 | 1 | 1 | 90 | end | 1",
		"m | line : 0 | 0 | 0 | 0 | linear | 3\nm | line : 0 | 1 | 1 | 90 | end | 1",
		"m | line : 0 | 0 | 0 | 0 | linear | 1\nm | line : 0 | 1 | 0 | 360 | end | 1",
		"m | line : 0 | 0 | 0 | 0 | linear | 1\nm | line : 0 | 1 | 1 | 90 | end | 0.5",
		"m | line : 0 | 0 | nan | 0 | linear | 1\nm | line : 0 | 1 | 1 | 90 | end | 1",
		"m | line : 0 | 0 | 0 | 0 | linear | 1\nm | line : 0 | 1 | 1 | 90 | end | 1 | extra"
	]:
		var result := Parser.parse_chart(invalid)
		check(result.error.begins_with("Line ") and result.lines.is_empty(), "Invalid Line rejects entire path with source line")
	view.update_line(0, 0, Vector2(1280, 720), 609.28)
	await process_frame
	view.queue_free()
	await process_frame
	print("Line tests: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
