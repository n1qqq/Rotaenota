extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func run() -> void:
	var globals = root.get_node("Globals")
	var old_size: float = globals.note_size
	var old_speed: float = globals.note_speed
	var old_offset: int = globals.offset
	var panel = load("res://scn/settings.tscn").instantiate()
	root.add_child(panel)
	panel.size = root.get_visible_rect().size * .66
	paused = true
	await process_frame
	check(panel.speed_ctrls.visible and panel.offset_ctrls.visible and not panel.size_ctrls.visible
		and not panel.sensor_options.visible, "First page contains original settings")
	check(panel.previous_page.disabled and not panel.next_page.disabled, "First page navigation bounds")
	panel.next_page.pressed.emit()
	check(panel.size_ctrls.visible and panel.sensor_options.visible and not panel.speed_ctrls.visible
		and not panel.offset_ctrls.visible, "Second page replaces speed and offset rows")
	check(panel.size_ctrls.position.y == panel.speed_ctrls.position.y
		and panel.sensor_options.position.y == panel.offset_ctrls.position.y, "Second page row positions match")
	globals.note_size = 5.0
	for button in ["ttt", "tt", "t"]:
		panel.size_ctrls.get_node(button).pressed.emit()
	check(absf(globals.note_size - 6.11) < .00001, "Size supports +1, +0.1 and +0.01")
	for button in ["sss", "ss", "s"]:
		panel.size_ctrls.get_node(button).pressed.emit()
	check(absf(globals.note_size - 5.0) < .00001, "Size supports corresponding decreases")
	globals.note_size = 10.0
	panel.size_ctrls.get_node("t").pressed.emit()
	check(globals.note_size == 10.0, "Size upper bound")
	globals.note_size = 1.0
	panel.size_ctrls.get_node("s").pressed.emit()
	check(globals.note_size == 1.0, "Size lower bound")
	check(globals.note_speed == old_speed and globals.offset == old_offset, "Size buttons do not change speed or offset")
	check(panel.next_page.disabled, "Last page navigation bound")
	panel.previous_page.pressed.emit()
	panel.next_page.pressed.emit()
	check(globals.note_size == 1.0, "Paging preserves edited values")
	panel.queue_free()
	await process_frame
	paused = false
	globals.note_size = old_size
	print("Settings tests: %d failures" % failures)
	quit(0 if failures == 0 else 1)
