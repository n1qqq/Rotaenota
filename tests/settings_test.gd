extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func run() -> void:
	# Headless defaults to a 64x64 viewport; use a real landscape menu size.
	root.size = Vector2i(1280, 720)
	var globals = root.get_node("Globals")
	var old_size: float = globals.note_size
	var old_distance: float = globals.note_distance
	var old_feedback: bool = globals.show_timing_feedback
	var old_rotate: bool = globals.rotate_acceleration
	globals.rotate_acceleration = false
	var old_speed: float = globals.note_speed
	var old_offset: int = globals.offset
	var panel = load("res://scn/settings.tscn").instantiate()
	root.add_child(panel)
	panel.size = root.get_visible_rect().size * .66
	paused = true
	await process_frame
	check(panel.speed_ctrls.visible and panel.offset_ctrls.visible and not panel.size_ctrls.visible
		and not panel.sensor_options.visible and not panel.distance_ctrls.visible, "First page contains original settings")
	check(not panel.rotate_acceleration_toggle.visible, "Rotate alternative is hidden on page one")
	check(panel.previous_page.disabled and not panel.next_page.disabled, "First page navigation bounds")
	panel.next_page.pressed.emit()
	await process_frame
	check(panel.size_ctrls.visible and panel.sensor_options.visible and panel.distance_ctrls.visible and not panel.speed_ctrls.visible
		and not panel.offset_ctrls.visible, "Second page replaces speed and offset rows")
	check(panel.size_ctrls.position.y >= panel.speed_ctrls.position.y
		and panel.distance_ctrls.position.y - panel.size_ctrls.position.y == panel.offset_ctrls.position.y - panel.speed_ctrls.position.y,
		"Second page adjustment rows preserve their spacing below the toggles")
	var sensor: Rect2 = panel.sensor_options.get_rect()
	var feedback: Rect2 = panel.feedback_toggle.get_rect()
	var rotate: Rect2 = panel.rotate_acceleration_toggle.get_rect()
	var submit: Rect2 = panel.back_button.get_rect()
	check(is_equal_approx(feedback.end.x, submit.end.x) and feedback.position.y >= submit.end.y,
		"Feedback toggle sits below SET! and shares its right edge")
	check(sensor.size.is_equal_approx(feedback.size) and rotate.size.is_equal_approx(feedback.size),
		"All three toggles have equal window dimensions")
	check(is_equal_approx(sensor.position.y, feedback.position.y) and is_equal_approx(rotate.position.x, sensor.position.x)
		and is_equal_approx(rotate.position.y, sensor.end.y), "Sensor aligns with feedback; Rotate docks immediately beneath sensor")
	check(not sensor.intersects(feedback) and not rotate.intersects(feedback)
		and rotate.end.y < panel.size_ctrls.position.y, "Toggles do not overlap one another or the size row")
	check(panel.sensor_options.get_child_count() == 1, "Sensor explanation removed")
	check(panel.rotate_acceleration_toggle.visible and not panel.rotate_acceleration_toggle.button_pressed,
		"Rotate acceleration option is on page two and defaults off")
	panel.rotate_acceleration_toggle.button_pressed = true
	check(globals.rotate_acceleration, "Rotate alternative toggle updates preference")
	check(panel.feedback_toggle.visible, "Timing feedback option is on page two")
	panel.feedback_toggle.button_pressed = not old_feedback
	check(globals.show_timing_feedback != old_feedback, "Timing feedback toggle updates preference")
	globals.note_distance = 5.0
	for button in ["ttt", "tt", "t"]:
		panel.distance_ctrls.get_node(button).pressed.emit()
	check(absf(globals.note_distance - 6.11) < .00001, "Distance increase steps")
	for button in ["sss", "ss", "s"]:
		panel.distance_ctrls.get_node(button).pressed.emit()
	check(absf(globals.note_distance - 5.0) < .00001, "Distance decrease steps")
	globals.note_distance = 10.0
	panel.distance_ctrls.get_node("t").pressed.emit()
	check(globals.note_distance == 10.0, "Distance upper bound")
	globals.note_distance = 1.0
	panel.distance_ctrls.get_node("s").pressed.emit()
	check(globals.note_distance == 1.0, "Distance lower bound")
	globals.note_size = 5.0
	for button in ["ttt", "tt", "t"]:
		panel.size_ctrls.get_node(button).pressed.emit()
	check(globals.note_size == 6, "Size increments by integers; old fractional buttons are inactive")
	for button in ["sss", "ss", "s"]:
		panel.size_ctrls.get_node(button).pressed.emit()
	check(absf(globals.note_size - 5.0) < .00001, "Size supports corresponding decreases")
	globals.note_size = 10.0
	panel.size_ctrls.get_node("ttt").pressed.emit()
	check(globals.note_size == 10.0, "Size upper bound")
	globals.note_size = 1.0
	panel.size_ctrls.get_node("sss").pressed.emit()
	check(globals.note_size == 1.0, "Size lower bound")
	check(globals.note_speed == old_speed and globals.offset == old_offset, "Size buttons do not change speed or offset")
	check(panel.next_page.disabled, "Last page navigation bound")
	panel.previous_page.pressed.emit()
	panel.next_page.pressed.emit()
	check(globals.note_size == 1.0, "Paging preserves edited values")
	for invalid in ["", "abc", "5abc", "NaN", "INF", "5.5"]:
		panel._apply_numeric_input("note_size", invalid)
		check(globals.note_size == 1, "Invalid size input preserves previous value: " + invalid)
	panel._apply_numeric_input("note_size", "99")
	check(globals.note_size == 10, "Manual size clamps to ten")
	panel._apply_numeric_input("note_speed", "0")
	check(globals.note_speed == 1, "Zero speed clamps before division")
	panel._apply_numeric_input("note_speed", "3.25")
	check(globals.note_speed == 3.25, "Fractional speed input accepted")
	panel._apply_numeric_input("note_distance", "7.25")
	check(globals.note_distance == 7.25, "Fractional distance input accepted")
	panel._apply_numeric_input("note_distance", "7oops")
	check(globals.note_distance == 7.25, "Mixed input does not partially parse")
	if OS.get_cmdline_user_args().has("--capture"):
		panel.position = (root.get_visible_rect().size - panel.size) * .5
		await create_timer(.35).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/settings-p2-preview.png")
	panel.queue_free()
	await process_frame
	paused = false
	globals.note_speed = old_speed
	globals.note_size = old_size
	globals.note_distance = old_distance
	globals.show_timing_feedback = old_feedback
	globals.rotate_acceleration = old_rotate
	print("Settings tests: %d failures" % failures)
	quit(0 if failures == 0 else 1)
