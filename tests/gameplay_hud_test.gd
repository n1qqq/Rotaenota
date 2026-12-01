extends SceneTree

const Hud = preload("res://src/gameplay_hud.gd")
const Score = preload("res://src/play_score.gd")
var checks := 0
var failures := 0
var pause_count := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func touch(at: Vector2, pressed: bool = true, device: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.index = 3
	event.pressed = pressed
	event.device = device
	root.push_input(event, true)

func run() -> void:
	root.size = Vector2i(1280, 720)
	var base := Control.new()
	root.add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hud = Hud.new()
	base.add_child(hud)
	hud.pause_requested.connect(func(): pause_count += 1)
	hud.update_state(false, false, true, false, "")
	hud.update_score(0, 0, "P.Combo")
	await process_frame
	check(hud.score_label.text == "0000000", "Score starts with seven zeroes")
	hud.update_score(4321, 123, "P.Combo")
	check(hud.score_label.text == "0004321" and hud.combo_label.text == "123", "Score pads to seven digits; combo is unpadded")
	var origin: Vector2 = hud.size * .5
	var area: Control = hud.pause_area
	check(area.get_rect().get_center().is_equal_approx(origin)
		and is_equal_approx(area.size.x, hud.size.x / 3.0) and area.size.x == area.size.y,
		"Circular pause region is centered and has diameter screen width / 3")
	check(hud.combo_label.get_rect().get_center().is_equal_approx(origin), "Combo number is centered on the screen")
	check(hud.combo_caption.position.y >= hud.combo_label.get_rect().end.y - .01, "Combo status sits beneath the number")
	check(is_equal_approx(hud.score_label.get_rect().get_center().x, origin.x)
		and hud.score_label.position.y == 8, "Score is centered at the top")
	for label in [hud.score_label, hud.combo_label]:
		var font: Font = label.get_theme_font("font")
		var font_size: int = label.get_theme_font_size("font_size")
		var advance := font.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		for digit in "123456789":
			check(is_equal_approx(font.get_string_size(digit, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, advance),
				"Numeric font uses equal digit advances: " + digit)
	check(area._has_point(area.size * .5 + Vector2(area.size.x * .49, 0))
		and not area._has_point(area.size * .95), "Circle edge hits but rectangular corners do not")
	touch(origin)
	touch(origin, false)
	check(pause_count == 1, "Physical center touch requests pause once")
	touch(area.position + area.size * .95)
	touch(area.position + area.size * .95, false)
	check(pause_count == 1, "Touch outside circle does not pause")
	touch(origin, true, InputEvent.DEVICE_ID_EMULATION)
	touch(origin, false, InputEvent.DEVICE_ID_EMULATION)
	check(pause_count == 1, "Emulated duplicate touch is ignored")
	var mouse := InputEventMouseButton.new()
	mouse.position = origin
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	root.push_input(mouse, true)
	mouse.pressed = false
	root.push_input(mouse, true)
	check(pause_count == 2, "Physical mouse also activates center pause")
	hud.update_state(false, false, false, false, "")
	touch(origin)
	touch(origin, false)
	check(pause_count == 2, "Rewind/calibration lock disables the center touch")
	hud.update_state(true, false, false, true, "Calibration failed. Hold still and retry.")
	check(hud.pause_panel.visible and hud.resume_button.visible and not hud.resume_button.disabled
		and not hud.pause_area.visible, "Paused calibration failure has a centered Resume/Back menu")
	paused = true
	hud.resume_button.pressed.emit()
	check(pause_count == 3 and hud.can_process(), "Resume remains usable while scene tree is paused")
	paused = false
	hud.update_state(false, true, false, false, "Completed")
	check(hud.pause_panel.visible and not hud.resume_button.visible and hud.back_button.visible,
		"Completed state retains exit without offering resume")
	root.size = Vector2i(1600, 900)
	await process_frame
	check(hud.pause_area.get_rect().get_center().is_equal_approx(hud.size * .5)
		and is_equal_approx(hud.pause_area.size.x, 1600.0 / 3), "Screen resizing preserves circle center and diameter")
	var score = Score.new()
	var notes: Array = []
	for id in range(5): notes.append({"id": id, "type": "t"})
	score.configure(notes)
	check(score.combo_status() == "P.Combo", "Initial running state is All Perfect")
	score.record(0, "perfect+")
	score.record(1, "perfect")
	check(score.combo_status() == "P.Combo" and score.combo == 2, "Perfect and Perfect+ both preserve P.Combo")
	score.record(2, "good")
	check(score.combo_status() == "F.Combo" and score.combo == 3, "Good changes running status to F.Combo")
	score.record(3, "miss")
	score.record(4, "perfect+")
	check(score.combo_status() == "Combo" and score.combo == 1, "Miss permanently ends AP/FC status even after rebuilding combo")
	base.queue_free()
	await process_frame
	if OS.get_cmdline_user_args().has("--capture"):
		await capture_preview()
	print("Gameplay HUD tests: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func capture_preview() -> void:
	root.size = Vector2i(1157, 655)
	var globals = root.get_node("Globals")
	globals.current_level_info = {"path": "res://demo/demo_0/", "config": JSON.parse_string(FileAccess.get_file_as_string("res://demo/demo_0/config.json"))}
	var level = load("res://scn/level.tscn").instantiate()
	root.add_child(level)
	level.gyro_initializer.poll_sensors = false
	level._hud.update_score(482617, 128, "P.Combo")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/gameplay-hud-preview.png")
	# Visible fixtures on the real panel line, independently of calibration.
	level.active_notes = {
		0: {"id": 0, "type": "t", "params": [0.0, 0.0], "time_seconds": 0.0, "spawn_seconds": -2.0},
		1: {"id": 1, "type": "t", "params": [180.0, 0.0], "time_seconds": 0.0, "spawn_seconds": -2.0}}
	level._sync_playfield_geometry()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/gameplay-ring-alignment-preview.png")
	level.active_notes.clear()
	level._sync_playfield_geometry()
	level._on_motion_calibration_failed("Calibration failed. Hold the device still in a supported pose, then retry.")
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/gameplay-pause-preview.png")
	level._level_loaded = false
	level.queue_free()
	paused = false
	await process_frame
