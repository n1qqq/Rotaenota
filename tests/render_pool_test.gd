extends SceneTree

const Timeline = preload("res://src/chart_timeline.gd")
const BpmMap = preload("res://src/bpm_map.gd")
const View = preload("res://src/gameplay_view.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func update_view(view: Node2D, notes: Array, time: float) -> void:
	view.update_notes(notes, time, .3, 1, Vector2(1280, 720))

func fixture(id: int, at: float, kind: String = "t") -> Dictionary:
	return {"id": id, "type": kind, "time_seconds": at, "spawn_seconds": at - 2,
		"params": [0.0, at], "direction": "clockwise"}

func run() -> void:
	var bpm = BpmMap.new()
	bpm.configure([{"bpm": [120, 0]}, {"bpm": [240, 100]}])
	var timeline = Timeline.new()
	var source: Array = []
	for i in range(10000):
		source.append({"type": "t", "params": [0, 105 + i * .01]})
	check(timeline.configure(source, bpm, 5, 4) == OK, "Compile ten thousand notes without rendering them")
	var first: Dictionary = timeline.notes[0]
	check(is_equal_approx(first.spawn_seconds, 50.0) and is_equal_approx(first.prepare_seconds, 48.0),
		"Prepare four beats before appearance across a BPM change")
	check(is_equal_approx(first.time_seconds, 51.25), "Distance maps five beats through the new BPM")
	var view = View.new()
	root.add_child(view)
	check(view.get_child_count() == 0, "Loading the chart creates no note instances")
	view.prepare_notes(timeline.take_prepared(47.999, view.preparation_slots()))
	check(view.instances.is_empty(), "No preparation before render timing")
	view.prepare_notes(timeline.take_prepared(48.0, view.preparation_slots()))
	check(view.instances.size() == 1 and not view.instances[0].visible, "Prepare first note hidden at its timestamp")
	var first_instance: int = view.instances[0].get_instance_id()
	view.prepare_notes(timeline.take_prepared(49.999, view.preparation_slots()))
	check(view.instances.size() == 8, "Preparation budget includes earlier calls in the same frame")
	view.prepare_notes(timeline.take_prepared(49.999, view.preparation_slots()))
	check(view.instances.size() == 8, "Touch clock updates cannot bypass the per-frame preparation budget")
	for i in range(18):
		await process_frame
		view.prepare_notes(timeline.take_prepared(49.999, view.preparation_slots()))
	check(view.instances.size() == 128 and view.get_child_count() == 128,
		"Ten-thousand-note chart retains only the configured 128 prepared instances")
	var hidden := true
	for visual in view.instances.values(): hidden = hidden and not visual.visible
	check(hidden and timeline.shown_ids.is_empty(), "Preparation neither reveals nor marks notes as shown")
	var visible: Array = timeline.take_visible(50)
	update_view(view, visible, 50)
	check(view.instances[0].visible and view.instances[0].get_instance_id() == first_instance,
		"Appearance reveals the already prepared instance")
	check(view.visible_notes.size() == 1, "Only the first note is visible at the distance timestamp")
	update_view(view, [], 50)
	check(not view.instances.has(0) and view.idle.size() == 1 and not view.idle[0].visible,
		"Released visual returns to the hidden pool")
	await process_frame
	view.prepare_notes(timeline.take_prepared(49.999, view.preparation_slots()))
	check(view.instances.has(128) and view.instances[128].get_instance_id() == first_instance,
		"Capacity backpressure preserves the next note and reuses the freed instance")
	view.queue_free()
	await process_frame

	# Visible density takes precedence over speculative pool capacity.
	view = View.new()
	view.pool_limit = 2
	root.add_child(view)
	var chord: Array = [fixture(0, 2, "c"), fixture(1, 2, "t"), fixture(2, 2, "f"), fixture(3, 3, "s")]
	view.prepare_notes(chord.slice(0, 2))
	update_view(view, chord, 1)
	check(view.instances.size() == 4 and view.visible_notes.size() == 4, "Dense chords may exceed capacity without missing visuals")
	check(view.get_child(0).note.id == 3 and view.get_child(1).note.id == 2
		and view.get_child(2).note.id == 1 and view.get_child(3).note.id == 0,
		"Instance ordering preserves timing priority and Catch above Tap above Flick")
	update_view(view, [], 4)
	check(view.instances.is_empty() and view.idle.size() == 2 and view.get_child_count() == 2,
		"Excess instances retire after the dense section")
	view.prepare_notes([fixture(4, 8)])
	check(view.instances.size() == 1 and not view.instances[4].visible, "Reused instance remains hidden for its new note")
	view.clear_notes()
	check(view.instances.is_empty() and view.visible_notes.is_empty() and view.idle.size() == 2,
		"Rewind clears assigned visuals but retains reusable instances")
	view.queue_free()
	await process_frame

	# Rewind eligibility is based on judgement time, never preparation time.
	timeline.configure([{"type": "t", "params": [0, 2]}, {"type": "t", "params": [0, 3]},
		{"type": "t", "params": [0, 4]}, {"type": "t", "params": [0, 5]}], bpm, 1, 4)
	timeline.take_visible(2)
	timeline.resolve_note(2, "perfect+")
	timeline.rewind_to(1.7)
	var prepared: Array = timeline.take_prepared(-.3, 128)
	check(prepared.size() == 1 and prepared[0].id == 1,
		"Rewind prepares only unjudged notes within the 200 ms cutoff or later")
	prepared = timeline.take_prepared(0, 128)
	check(prepared.size() == 1 and prepared[0].id == 3, "Future eligible notes still wait for their preparation timestamp")
	check(not timeline.shown_ids.has(1), "Reprepared notes remain eligible for normal appearance")
	print("Render pool tests: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
