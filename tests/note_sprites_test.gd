extends SceneTree

const BpmMap = preload("res://src/bpm_map.gd")
const Timeline = preload("res://src/chart_timeline.gd")
const NoteVisual = preload("res://src/note_visual.gd")
const View = preload("res://src/gameplay_view.gd")
const Judge = preload("res://src/gameplay_judge.gd")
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
	var map := BpmMap.new()
	map.configure([])
	var timeline := Timeline.new()
	var source := [
		{"type": "t", "params": [0, 1]},
		{"type": "f", "params": [90, 1.0]},
		{"type": "s", "style": "large", "params": [180, 1]},
		{"type": "t", "params": [0, 2]},
		{"type": "s", "style": "small", "params": [90, 2]},
		{"type": "c", "params": [180, 2]},
		{"type": "r", "params": [2]},
		{"type": "f", "params": [0, 3]},
		{"type": "c", "params": [90, 3]}
	]
	timeline.configure(source, map, 1.0)
	var by_id := {}
	for note in timeline.notes: by_id[note.id] = note
	check(NoteVisual.texture_key(by_id[0]) == "tap_2", "Tap shares numeric beat with Flick")
	check(NoteVisual.texture_key(by_id[1]) == "flick_2", "Flick shares numeric beat with Tap")
	check(NoteVisual.texture_key(by_id[2]) == "slide_large", "Large Slide counts but keeps art")
	check(NoteVisual.texture_key(by_id[3]) == "tap", "Small Slide, Catch and Rotate do not count")
	check(NoteVisual.texture_key(by_id[7]) == "flick", "Catch does not trigger a Flick variant")
	check(NoteVisual.texture_key(by_id[5]) == "catch_0", "Catch starts in inactive art")
	var view := View.new()
	view.bpm_map = map
	root.add_child(view)
	check(view.textures["flick"].atlas == View.TEXTURES["flick"], "Default Flick uses Flick_1")
	check(view.textures["tap_2"].atlas == View.TEXTURES["tap_2"], "Tap variant is available")
	check(view.textures["catch_0"].atlas == View.TEXTURES["catch_0"], "Inactive Catch art is available")
	var flick_normal: Vector2 = NoteVisual.display_dimensions({"type": "f"}, view.textures, 100)
	var flick_variant: Vector2 = NoteVisual.display_dimensions({"type": "f", "simultaneous": true}, view.textures, 100)
	check(is_equal_approx(flick_variant.x / flick_normal.x,
		float(view.textures["flick_2"].get_width()) / view.textures["flick"].get_width()), "Flick variant keeps artwork width ratio")
	var catch_start: Vector2 = NoteVisual.display_dimensions({"type": "c"}, view.textures, 100)
	var catch_active: Vector2 = NoteVisual.display_dimensions({"type": "c", "catch_active": true}, view.textures, 100)
	check(is_equal_approx(catch_start.x / catch_active.x,
		float(view.textures["catch_0"].get_width()) / view.textures["catch"].get_width()), "Catch states share one canvas scale")
	var target: Dictionary = by_id[5]
	view.update_notes([target], target.spawn_seconds + .16, 0, 5, Vector2(1280, 720))
	view.activate_catch(target.id)
	check(NoteVisual.texture_key(view.instances[target.id].note) == "catch", "Input activation changes only the target instance")
	view.clear_notes()
	view.update_notes([by_id[8]], by_id[8].spawn_seconds + .16, 0, 5, Vector2(1280, 720))
	check(NoteVisual.texture_key(view.instances[8].note) == "catch_0", "Pooled visual resets for another Catch")
	var judge := Judge.new()
	judge.configure([target])
	var activations := [0]
	judge.catch_activated.connect(func(_id: int): activations[0] += 1)
	judge.advance(target.time_seconds - .121, deg_to_rad(40), true)
	judge.advance(target.time_seconds - .120, 0, true)
	check(activations[0] == 1 and judge.activated_catches.has(target.id), "Inclusive Good boundary activates Catch")
	judge.advance(target.time_seconds - .05, deg_to_rad(40), true)
	check(activations[0] == 1, "Activation stays latched after rotation away")
	judge.rewind(target.time_seconds - .05, target.time_seconds - 2.05)
	check(judge.activated_catches.has(target.id), "Rewind retains per-instance activation")
	var crossing := Judge.new()
	crossing.configure([target])
	crossing.advance(target.time_seconds - .110, deg_to_rad(20), true)
	crossing.advance(target.time_seconds - .100, deg_to_rad(-20), true)
	check(crossing.activated_catches.has(target.id), "Interpolated crossing activates Catch without a matching endpoint")
	var late := Judge.new()
	late.configure([target])
	late.advance(target.time_seconds + .119, deg_to_rad(40), true)
	late.advance(target.time_seconds + .120, 0, true)
	check(late.activated_catches.has(target.id), "Inclusive late boundary activates Catch")
	view.queue_free()
	await process_frame
	print("Note sprite tests: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
