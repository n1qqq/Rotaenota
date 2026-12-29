extends SceneTree

const NoteProjection = preload("res://src/note_projection.gd")
const BpmMap = preload("res://src/bpm_map.gd")
const Timeline = preload("res://src/chart_timeline.gd")
const View = preload("res://src/gameplay_view.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func run() -> void:
	var bpm := BpmMap.new()
	bpm.configure([{"bpm": [120, 0]}, {"bpm": [240, 4]}])
	var timelines: Array = []
	for distance in [5, 10]:
		var timeline := Timeline.new()
		timeline.configure([{"type": "t", "params": [90, 4]}], bpm, NoteProjection.lead_beats(distance, 4))
		timelines.append(timeline)
	check(is_equal_approx(timelines[0].notes[0].spawn_seconds, 1.0625), "Default lead time is .9375 seconds at 120 BPM")
	check(is_equal_approx(timelines[1].notes[0].spawn_seconds, .125), "Double distance doubles lead beats")
	for time in [1.3, 1.7, 2.0, 2.1]:
		var a := NoteProjection.project(timelines[0].notes[0], time, 0, 1000, -1, bpm.seconds_to_beat(time))
		var b := NoteProjection.project(timelines[1].notes[0], time, 0, 1000, -1, bpm.seconds_to_beat(time))
		check(a.offset == b.offset and a.scale == b.scale and a.radial_stretch == b.radial_stretch, "Distance never changes shared trajectory")
		if time >= 2: check(a.radius == 476 and a.radial_stretch == 2, "At and after timing, center stays on ring")
	var note: Dictionary = timelines[0].notes[0].duplicate()
	note.beat = 6
	var before := NoteProjection.project(note, 1.999999, 0, 1000, -1, bpm.seconds_to_beat(1.999999))
	var after := NoteProjection.project(note, 2.000001, 0, 1000, -1, bpm.seconds_to_beat(2.000001))
	check(absf(before.radius - after.radius) < .001, "BPM boundary is continuous")
	for speed in [1.0, 4.0, 8.0]:
		check(is_equal_approx(NoteProjection.lead_beats(5, speed), 30 / (speed * speed)), "Speed is squared")
	for entry in [[1, 2.0], [5, 38.0 / 9], [10, 7.0]]:
		check(is_equal_approx(NoteProjection.size_scale(entry[0]), entry[1]), "Size range maps to 2..7")
	var view := View.new()
	root.add_child(view)
	var expected := {"tap": Rect2(118, 119, 235, 236), "flick": Rect2(119, 16, 232, 448),
		"slide_large": Rect2(119, 118, 234, 236), "slide": Rect2(174, 175, 124, 124), "catch": Rect2(168, 192, 113, 90)}
	for key in expected:
		check(view.textures[key].region == expected[key], "Alpha threshold crop for " + key)
	var fixture: Dictionary = timelines[0].notes[0]
	for delta in [0.0, .075, .15, .075, 0.0]:
		view.update_notes([fixture], fixture.spawn_seconds + delta, .7, 5, Vector2(1000, 625))
		check(is_equal_approx(view.instances[0].modulate.a, delta / .15), "Fade follows chart time including rewind")
	if OS.get_cmdline_user_args().has("--capture"):
		view.clear_notes()
		root.size = Vector2i(1280, 800)
		var rotate := {"id": 8, "type": "r", "params": [0], "beat": 0.0,
			"time_seconds": 0.0, "spawn_seconds": -1.0, "direction": "clockwise"}
		view.update_notes([rotate], 0, 0, 1, Vector2(1280, 800))
		await process_frame
		await RenderingServer.frame_post_draw
		var original := root.get_texture().get_image()
		view.update_notes([rotate], 0, 1.3, 10, Vector2(1280, 800))
		await process_frame
		await RenderingServer.frame_post_draw
		check(original.get_data() == root.get_texture().get_image().get_data(), "Rendered Rotate pixels ignore angle and Note Size")
		var fixtures: Array = [rotate]
		for entry in [[0, "t", 0, "small"], [1, "f", 180, "small"], [2, "s", 30, "small"], [3, "s", 150, "large"], [4, "c", -30, "small"]]:
			fixtures.append({"id": entry[0], "type": entry[1], "params": [entry[2], 0], "style": entry[3],
				"beat": 0.0, "time_seconds": 0.0, "spawn_seconds": -2.0})
		view.update_notes(fixtures, -.2, 0, 5, Vector2(1280, 800))
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/rendering-sync-preview.png")
	view.queue_free()
	await process_frame
	print("Rendering sync tests: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
