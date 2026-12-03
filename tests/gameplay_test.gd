extends SceneTree

const Rules = preload("res://src/judgement_rules.gd")
const Judge = preload("res://src/gameplay_judge.gd")
const History = preload("res://src/input_history.gd")
const Score = preload("res://src/play_score.gd")
const NoteProjection = preload("res://src/note_projection.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func near(actual: float, expected: float, message: String) -> void:
	check(absf(actual - expected) < .00001, "%s: %f != %f" % [message, actual, expected])

func note(id: int, type: String, time: float = 1.0, angle: float = 0.0) -> Dictionary:
	return {"id": id, "type": type, "time_seconds": time, "spawn_seconds": time - 2,
		"params": [time] if type == "r" else [angle, time], "direction": "clockwise"}

func judge_for(notes: Array):
	var judge = Judge.new()
	judge.configure(notes)
	judge.set_geometry(Vector2.ZERO, 1000, 500)
	return judge

func point(degrees: float, radius: float = 500.0) -> Vector2:
	return Vector2(cos(deg_to_rad(degrees)), -sin(deg_to_rad(degrees))) * radius

func test_tap() -> void:
	for entry in [[-.161, ""], [-.160, "miss"], [-.121, "miss"], [-.120, "good"], [-.0801, "good"],
		[-.080, "perfect"], [-.0401, "perfect"], [-.040, "perfect+"], [0, "perfect+"],
		[.040, "perfect+"], [.0401, "perfect"], [.080, "perfect"], [.0801, "good"], [.120, "good"], [.121, ""]]:
		check(Rules.tap_result(entry[0]) == entry[1], "Tap timing boundary %s" % entry[0])
	var judge = judge_for([note(0, "t")])
	judge.advance(.99, 0, true)
	judge.press(0, point(15.01))
	check(judge.results.is_empty(), "Touch outside angular tolerance cannot hit Tap")
	judge.press(1, point(15))
	check(judge.results.get(0) == "perfect+" and judge.pending.is_empty(), "Tap click judges and releases immediately")
	judge = judge_for([note(0, "t")])
	judge.advance(.8, 0, true)
	judge.press(0, point(0))
	judge.advance(1, 0, true)
	check(judge.results.is_empty(), "Holding never retriggers a Tap")
	judge.advance(1.121, 0, true)
	check(judge.results.get(0) == "miss", "Tap auto-misses after +120 ms")

func test_slide_blocking() -> void:
	var judge = judge_for([note(0, "s"), note(1, "t", 1.02, 10)])
	judge.advance(.8, 0, true)
	judge.press(0, point(0))
	judge.advance(.97, 0, true)
	check(judge.results.get(0) == "perfect+" and judge.pending.has(0), "Held Slide confirms early but remains active")
	judge.release_touch(0)
	judge.advance(.99, 0, true)
	judge.press(0, point(0))
	check(not judge.results.has(1), "Confirmed but unreleased Slide blocks a shared-region click")
	judge.advance(1.0, 0, true)
	check(not judge.pending.has(0) and not judge.results.has(1), "Slide releases at timing; held touch does not hit Tap")
	judge.release_touch(0)
	judge.press(0, point(0))
	check(judge.results.get(1) == "perfect+", "A new click after Slide release hits Tap")
	judge = judge_for([note(0, "s"), note(1, "t", 1.02, 10)])
	judge.advance(.8, 0, true)
	judge.press(0, point(-10))
	judge.advance(.97, 0, true)
	judge.release_touch(0)
	judge.advance(.99, 0, true)
	judge.press(0, point(20))
	check(judge.results.get(1) == "perfect+" and judge.pending.has(0), "Non-overlapping contact bypasses Slide blocker")
	judge.advance(1.0, 0, true)
	check(not judge.pending.has(0), "Latched Slide survives finger release and finishes at timing")
	judge = judge_for([note(0, "s")])
	judge.advance(.95, 0, true)
	judge.press(0, point(0))
	check(judge.results.get(0) == "perfect+" and judge.pending.is_empty(), "Clicked Slide releases immediately even early")
	judge = judge_for([note(0, "s")])
	judge.advance(1.09, 0, true)
	judge.press(0, point(0))
	judge.advance(1.121, 0, true)
	check(judge.results.get(0) == "miss", "Slide has no Good outside its +/-80 ms window")

func test_flick() -> void:
	var judge = judge_for([note(0, "f"), note(1, "t", 1.05)])
	judge.advance(1.06, 0, true)
	judge.press(0, point(0))
	check(judge.results.get(1) == "perfect+" and not judge.results.has(0), "Tap may judge before an earlier Flick")
	judge.advance(1.075, .03, true)
	check(judge.results.get(0) == "perfect+", "Rotation with held touch upgrades Flick at +75 ms")
	judge = judge_for([note(0, "f")])
	judge.advance(.90, 0, true)
	judge.press(0, point(0))
	judge.advance(.94, 0, true)
	judge.move(0, point(0, 512))
	check(judge.pending[0].best == "good" and judge.results.is_empty(), "Early Good remains provisional")
	judge.advance(1.04, 0, true)
	judge.move(0, point(0, 600))
	check(judge.results.get(0) == "perfect+" and judge.pending.is_empty(), "Flick upgrades to Perfect+ at +40 ms and releases")
	judge = judge_for([note(0, "f")])
	var feedback: Array = []
	judge.judged.connect(func(_id, _rating, _error, detail): feedback.append(detail))
	judge.advance(.90, 0, true)
	judge.press(0, point(0))
	judge.advance(.94, 0, true)
	judge.move(0, point(0, 512))
	judge.advance(1.121, 0, true)
	check(judge.results.get(0) == "good" and feedback == ["LATE"], "Flick Good finalizes only Late")
	judge = judge_for([note(0, "f")])
	judge.advance(.9, 0, true)
	judge.advance(1.04, 1.0, true)
	judge.advance(1.121, 1.0, true)
	check(judge.results.get(0) == "miss", "Rotation without a contact cannot hit Flick")

func test_history() -> void:
	var history = History.new()
	history.press(0, Vector2.ZERO, 0.0)
	history.move(0, Vector2(20, 0), .02)
	history.move(0, Vector2.ZERO, .04)
	near(history.touch_speed(0, .04, 0), 1000, "Finger speed sums distance through reversals")
	near(history.touch_speed(0, .2, 0), 0, "Old movement expires from the rolling window")
	history.sample_motion(0, deg_to_rad(179), true)
	history.sample_motion(.02, deg_to_rad(-179), true)
	history.sample_motion(.04, deg_to_rad(179), true)
	near(history.rotation_speed(.04, 0), deg_to_rad(100), "Wrapped rotation sums total angular distance")
	history.clear()
	check(history.touches.is_empty() and history.motion.is_empty(), "Pause removes all input history")

func test_catch_rotate() -> void:
	var judge = judge_for([note(0, "c")])
	judge.advance(.92, PI, true)
	check(judge.results.get(0) == "perfect+" and judge.pending.has(0), "Catch opposite side qualifies at -80 ms")
	judge.advance(1, PI, true)
	check(judge.pending.is_empty(), "Early Catch releases at timing")
	judge = judge_for([note(0, "c")])
	judge.advance(.91, deg_to_rad(-20), true)
	judge.advance(.95, deg_to_rad(20), true)
	check(judge.results.get(0) == "perfect+", "Catch detects target crossed between samples")
	judge = judge_for([note(0, "c")])
	judge.advance(.90, deg_to_rad(10), true)
	judge.advance(1.121, deg_to_rad(10), true)
	check(judge.results.get(0) == "good", "Catch within 15 degrees can receive Good")
	judge = judge_for([note(0, "c")])
	judge.advance(.7, 0, true)
	judge.advance(.8, deg_to_rad(40), true)
	judge.advance(1.121, deg_to_rad(40), true)
	check(judge.results.get(0) == "miss", "Catch alignment outside time window never counts")
	judge = judge_for([note(0, "c")])
	judge.advance(1.10, deg_to_rad(-40), true)
	judge.advance(1.13, deg_to_rad(40), true)
	check(judge.results.get(0) == "good", "Catch checks a crossing before deadline even when next sample arrives after it")
	judge = judge_for([note(0, "r")])
	judge.use_rotate_acceleration = true
	judge.advance(.96, 2.0, true, -Rules.ROTATE_PLUS_ACCEL, true)
	check(judge.results.get(0) == "perfect+", "Rotate uses signed acceleration regardless of angle")
	judge = judge_for([note(0, "r")])
	judge.use_rotate_acceleration = true
	judge.advance(.96, 0, true, Rules.ROTATE_PLUS_ACCEL, true)
	judge.advance(1.121, 1, true, 0, true)
	check(judge.results.get(0) == "miss", "Wrong acceleration direction does not hit Rotate")
	judge = judge_for([note(0, "r")])
	judge.use_rotate_acceleration = true
	judge.advance(.96, 0, true, 0, true)
	judge.advance(1.04, -1, true, 0, true)
	judge.advance(1.121, -2, true, 0, true)
	check(judge.results.get(0) == "miss", "No valid velocity or acceleration cannot hit Rotate")
	judge = judge_for([note(0, "r")])
	judge.use_rotate_acceleration = true
	judge.advance(.95, 0, true, -Rules.ROTATE_GOOD_ACCEL, true)
	check(judge.results.is_empty(), "Early Rotate Good remains provisional")
	judge.advance(1.121, 0, true)
	check(judge.results.get(0) == "good", "Rotate Good finalizes Late")

func test_score() -> void:
	var score = Score.new()
	score.configure([note(0, "s"), note(1, "t"), note(2, "c"), note(3, "r"), note(4, "f")])
	for id in range(5): score.record(id, "perfect+")
	check(score.score() == 1010000 and score.grade() == "EX+" and score.achievement() == "†All Perfect†", "All Perfect+ reaches exact maximum")
	check(not score.record(0, "miss") and score.score() == 1010000, "Replays cannot score an ID twice")
	score.configure([note(0, "s"), note(1, "t")])
	score.record(0, "perfect+")
	score.record(1, "good")
	check(score.score() == 404000 and score.achievement() == "Full Combo", "Slide weight is one quarter and Good is 25.25 percent")
	score.configure([note(0, "t"), note(1, "t")])
	score.record(0, "perfect+")
	score.record(1, "perfect")
	check(score.score() == 1005000 and score.achievement() == "All Perfect", "Perfect baseline and All Perfect badge")
	score.configure([note(0, "t"), note(1, "t")])
	score.record(0, "perfect+")
	score.record(1, "miss")
	check(score.combo == 0 and score.max_combo == 1 and score.achievement() == "", "Miss breaks combo; Clear needs an explicit rule")
	check(score.achievement(true) == "Clear" and score.achievement(false) == "Fail", "Clear/Fail can use a supplied outcome")
	for entry in [[1010000, "EX+"], [1008000, "EX+"], [1007999, "EX"], [1000000, "EX"], [999999, "S+"],
		[980000, "S+"], [979999, "S"], [950000, "S"], [949999, "A+"], [900000, "A+"], [899999, "A"],
		[850000, "A"], [849999, "B"], [800000, "B"], [799999, "C"], [700000, "C"], [699999, "D"],
		[600000, "D"], [599999, "E"], [500000, "E"], [499999, "F"], [0, "F"]]:
		score.total_weight = 2500
		score.earned_units = entry[0]
		check(score.grade() == entry[1], "Score-only grade boundary %s" % entry[0])

func test_projection_and_rewind() -> void:
	# Artwork points right at rest; Godot screen rotations are clockwise-positive.
	for example in [[0.0, 0.0, 0.0], [90.0, 0.0, -90.0], [0.0, -20.0, -20.0], [180.0, 0.0, -180.0]]:
		var facing := NoteProjection.project(note(0, "t", 1, example[0]), 1, deg_to_rad(example[1]), 1000)
		near(facing.rotation, deg_to_rad(example[2]), "Texture rotation for note %s / device %s" % [example[0], example[1]])
		var forward := Vector2.RIGHT.rotated(facing.rotation)
		check(forward.is_equal_approx(facing.offset.normalized()), "Image right points outward along the note's screen radius")
	var data := note(0, "t", 1, -10)
	var pose := NoteProjection.project(data, 1, deg_to_rad(-90), 1000)
	check(pose.offset.x > 0 and pose.offset.y < 0, "World-fixed -10 degree note moves to device upper right after clockwise 90 degrees")
	near(pose.radial_stretch, 2, "Radial stretch is 2 at the judgement ring")
	near(pose.radius, 476, "Ring is sized from width")
	near(NoteProjection.lead_beats(5, 4), 1.875, "Distance and squared speed set lead-in beats")
	var order := [note(0, "t"), note(1, "c"), note(2, "f"), note(3, "s"), note(4, "r"), note(5, "c", 2)]
	order.sort_custom(Rules.draw_before)
	check(order.map(func(n): return n.id) == [5, 4, 3, 2, 0, 1], "Later notes below earlier notes; same-time priority order")
	var judge = judge_for([note(0, "s"), note(1, "t", 1.03)])
	judge.advance(.8, 0, true)
	judge.press(0, point(0))
	judge.advance(.96, 0, true)
	judge.rewind(.97, -1.03)
	judge.advance(1.0, 0, true)
	check(judge.results.get(0) == "perfect+" and not judge.pending.has(0), "Confirmed early judgement survives rewind without reappearing")
	judge.press(0, point(0))
	check(judge.results.get(1) == "perfect+", "Unjudged note remains hittable after rewind")

func test_sample_rates_and_feedback() -> void:
	for fps in [30, 60, 120, 240]:
		var judge = judge_for([note(0, "s"), note(1, "f"), note(2, "c"), note(3, "r"), note(4, "t", 1, 180)])
		judge.advance(.8, 0, true)
		judge.press(0, point(0))
		var clicked := false
		for i in range(1, int(fps * .4) + 2):
			var at := .8 + i / float(fps)
			var accel := -Rules.ROTATE_PLUS_ACCEL * 1.1 if at >= .94 and at <= 1.04 else 0.0
			judge.advance(at, 0, true, accel, true, -Rules.ROTATE_PLUS_SPEED if absf(at - 1) <= .08 else 0.0, true)
			judge.move(0, point(0, 500 + (at - .8) * 600))
			if at >= 1.0 and not clicked:
				judge.press(1, point(180))
				clicked = true
		check(judge.results.size() == 5, "All types complete at %d FPS" % fps)
		for id in range(5):
			check(judge.results.get(id) == "perfect+", "Type %d Perfect+ at %d FPS" % [id, fps])
	for entry in [["tap", "perfect", -.06, "EARLY"], ["tap", "good", .1, "LATE"],
		["tap", "perfect+", -.01, ""], ["slide", "perfect+", -.06, ""],
		["catch", "good", -.1, "OFF"], ["catch", "miss", .121, "OFF"],
		["rotate", "good", .121, "OFF"], ["rotate", "miss", .121, ""]]:
		check(Rules.feedback(entry[0], entry[1], entry[2]) == entry[3], "Type-specific timing feedback")

func run() -> void:
	test_tap()
	test_slide_blocking()
	test_flick()
	test_history()
	test_catch_rotate()
	test_rotate_modes()
	test_score()
	test_projection_and_rewind()
	test_sample_rates_and_feedback()
	await test_scene_integration()
	print("Gameplay tests: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func test_scene_integration() -> void:
	root.size = Vector2i(1280, 720)
	var globals = root.get_node("Globals")
	var saved: Array = [globals.current_level_info, globals.gyro_type, globals.offset,
		globals.rotate_acceleration, globals.render_timing, globals.render_pool]
	globals.current_level_info = {"path": "res://demo/demo_0/", "config": JSON.parse_string(FileAccess.get_file_as_string("res://demo/demo_0/config.json"))}
	globals.gyro_type = 0
	globals.offset = 0
	globals.rotate_acceleration = true
	globals.render_timing = 2.0
	globals.render_pool = 4
	var level = load("res://scn/level.tscn").instantiate()
	root.add_child(level)
	check(level.judge.use_rotate_acceleration and level.note_view.pool_limit == 4,
		"Level connects Rotate alternative and pool preferences")
	var first_note: Dictionary = level.chart_timeline.notes[0]
	check(is_equal_approx(level.bpm_map.seconds_to_beat(first_note.spawn_seconds)
		- level.bpm_map.seconds_to_beat(first_note.prepare_seconds), 2.0), "Level applies render timing in beats")
	level.playback.manual_clock = true
	level.playback.compensate_output_latency = false
	level.gyro_initializer.poll_sensors = false
	for screen_size in [Vector2i(1157, 655), Vector2i(1280, 720)]:
		root.size = screen_size
		await process_frame
		var screen: Vector2 = root.get_visible_rect().size
		var panel: Rect2 = level.judgement_panel.get_global_rect()
		var expected_radius := panel.size.x * NoteProjection.RING_RADIUS_RATIO
		check(panel.get_center().is_equal_approx(screen * .5), "Existing panel stays centered at %s" % screen_size)
		near(level.note_view.judgement_radius, expected_radius, "Projection radius follows actual panel before calibration")
		near(level.judge.ring_radius, expected_radius, "Rotational Flick geometry shares the panel radius")
		var fixture := note(50, "t", 0, 0)
		var projected := NoteProjection.project(fixture, 0, 0, screen.x, level.note_view.judgement_radius)
		near(projected.radius, expected_radius, "Timing position lands on the panel at different viewport sizes")
	calibrate_scene(level)
	var at: float = level.chart_timeline.notes[0].time_seconds
	level.playback.advance(level.playback.initial_lead_seconds + at - .030)
	check(level.active_notes.size() == 1 and level.note_view.visible_notes.size() == 1, "Clock schedules real chart visuals")
	var press := InputEventScreenTouch.new()
	press.index = 7
	press.pressed = true
	press.position = root.get_visible_rect().size * .5 + point(180)
	level._unhandled_input(press)
	check(level.score.score() == 1010000 and level.chart_timeline.resolved_ids.get(0) == "perfect+",
		"Real scene touch feeds judgement, score, and replay ledger")
	check(level.active_notes.is_empty() and level.note_view.visible_notes.is_empty(), "Clicked Slide removes visual immediately")
	level._on_pause_pressed()
	level._on_pause_pressed()
	await process_frame
	calibrate_scene(level)
	level.playback.advance(2.1)
	check(level.score.score() == 1010000 and level.active_notes.is_empty(), "Scene rewind preserves score and suppresses judged note")
	level.playback.advance(level.music.get_length() + 3)
	check(level._finished and not level.playback.player.playing and level.gyro_agent == null,
		"Chart completion stops playback and sensors")
	check(level._judgement_label.text.contains("†All Perfect†"), "Result displays highest achievement")
	var visual_fixtures := [note(0, "t"), note(1, "s"), note(2, "f"), note(3, "c"), note(4, "r"), note(5, "r")]
	visual_fixtures[5].direction = "counterclockwise"
	level.note_view.update_notes(visual_fixtures, 1, .4, 1.0, Vector2(1280, 720))
	await process_frame
	check(level.note_view.visible_notes.size() == 6, "All note texture and annulus drawing paths run")
	level.queue_free()
	await process_frame
	# Let the audio mixer retire stopped MP3 playbacks before shutting down Godot.
	await create_timer(.25).timeout
	globals.current_level_info = saved[0]
	globals.gyro_type = saved[1]
	globals.offset = saved[2]
	globals.rotate_acceleration = saved[3]
	globals.render_timing = saved[4]
	globals.render_pool = saved[5]

func calibrate_scene(level: Node) -> void:
	var init = level.gyro_initializer
	init.poll_sensors = false
	for i in range(130):
		if not init.is_calibrating: break
		init.feed_sample(Vector3.ZERO, Vector3.DOWN * 9.80665, 1.0 / 60)
	if is_instance_valid(level.gyro_agent): level.gyro_agent.poll_sensors = false

func test_rotate_modes() -> void:
	var judge = judge_for([note(0, "r")])
	check(not judge.use_rotate_acceleration, "Rotate acceleration alternative defaults off")
	judge.advance(1, 0, true, -Rules.ROTATE_PLUS_ACCEL * 10, true)
	judge.advance(1.121, 0, true)
	check(judge.results.get(0) == "miss", "Acceleration alone is ignored by default")
	for alternative in [false, true]:
		judge = judge_for([note(0, "r")])
		judge.use_rotate_acceleration = alternative
		judge.advance(.92, 2, true, 0, true, -Rules.ROTATE_PLUS_SPEED, true)
		check(judge.results.get(0) == "perfect+", "Steady directional velocity hits Rotate in both modes")
		judge = judge_for([note(0, "r")])
		judge.use_rotate_acceleration = alternative
		judge.advance(1.08, 0, true, Rules.ROTATE_PLUS_ACCEL, true, -Rules.ROTATE_PLUS_SPEED, true)
		check(judge.results.get(0) == "perfect+", "Opposite acceleration cannot cancel velocity Perfect+")
	judge = judge_for([note(0, "r")])
	judge.use_rotate_acceleration = true
	judge.advance(.96, 0, true, -Rules.ROTATE_PLUS_ACCEL, true, -Rules.ROTATE_GOOD_SPEED, true)
	check(judge.results.get(0) == "perfect+", "Acceleration Perfect+ wins over velocity Good")
	judge = judge_for([note(0, "r")])
	judge.use_rotate_acceleration = true
	judge.advance(.96, 0, true, -Rules.ROTATE_GOOD_ACCEL, true, -Rules.ROTATE_GOOD_SPEED, true)
	check(judge.results.is_empty(), "Two Good motions do not add up to Perfect+")
	judge.advance(1.04, 0, true, 0, false, -Rules.ROTATE_PLUS_SPEED, true)
	check(judge.results.get(0) == "perfect+", "Provisional acceleration Good upgrades via velocity")
	for error in [-.12, -.08001, .08001, .12]:
		judge = judge_for([note(0, "r")])
		judge.advance(1 + error, 0, true, 0, false, -Rules.ROTATE_PLUS_SPEED, true)
		check(judge.results.is_empty(), "Outside Perfect+ window velocity Good stays provisional")
		judge.advance(1.121, 0, true)
		check(judge.results.get(0) == "good", "Velocity Good completes Late")
	for velocity in [Rules.ROTATE_PLUS_SPEED, -Rules.ROTATE_GOOD_SPEED * .99]:
		judge = judge_for([note(0, "r")])
		judge.advance(1, 0, true, 0, false, velocity, true)
		judge.advance(1.121, 0, true)
		check(judge.results.get(0) == "miss", "Wrong direction or below minimum velocity misses")
	judge = judge_for([note(0, "r")])
	judge.advance(1, 0, true, 0, false, -Rules.ROTATE_PLUS_SPEED, false)
	judge.advance(1.121, 0, true)
	check(judge.results.get(0) == "miss", "Invalid velocity sample cannot judge")
	var counterclockwise := note(0, "r")
	counterclockwise.direction = "counterclockwise"
	judge = judge_for([counterclockwise])
	judge.advance(1, 0, true, 0, false, Rules.ROTATE_PLUS_SPEED, true)
	check(judge.results.get(0) == "perfect+", "Counterclockwise Rotate uses positive velocity")
