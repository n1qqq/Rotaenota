extends Control

var page := 0
var size_ctrls: HBoxContainer
var size_label: LineEdit
var distance_ctrls: HBoxContainer
var distance_label: LineEdit
var sensor_options: VBoxContainer
var feedback_toggle: CheckButton
var rotate_acceleration_toggle: CheckButton
var previous_page: Button
var next_page: Button
var page_label: Label

func _ready():
	gyro_button.offset_right = viewport.x * .125
	gyro_button.offset_left = -gyro_button.offset_right
	speed_label.custom_minimum_size = Vector2(viewport.x * .25, 0)
	offset_label.custom_minimum_size = Vector2(viewport.x * .25, 0)
	gyro_button.offset_top = viewport.y * .1
	speed_ctrls.offset_top = viewport.y * .3
	offset_ctrls.offset_top = viewport.y * .45
	# Copy the six adjustment buttons before connecting the speed handlers.
	size_ctrls = speed_ctrls.duplicate()
	size_ctrls.name = "SizeControls"
	add_child(size_ctrls)
	distance_ctrls = speed_ctrls.duplicate()
	distance_ctrls.name = "DistanceControls"
	add_child(distance_ctrls)
	size_label = _numeric_editor(size_ctrls, "Note Size", "note_size")
	distance_label = _numeric_editor(distance_ctrls, "Note Distance", "note_distance")
	speed_label = _numeric_editor(speed_ctrls, "Note Speed", "note_speed")
	# Size is integral: expose just the -1 / +1 pair.
	for button_name in ["ss", "s", "t", "tt"]:
		size_ctrls.get_node(button_name).hide()
	size_ctrls.get_node("sss").text = "↓"
	size_ctrls.get_node("ttt").text = "↑"
	size_ctrls.alignment = BoxContainer.ALIGNMENT_CENTER
	distance_ctrls.offset_top = offset_ctrls.offset_top
	for row in [speed_ctrls, offset_ctrls, size_ctrls, distance_ctrls]:
		var half_width: float = (viewport.x * .25 + 340 + 11 * row.get_theme_constant("separation")) / 2.0
		row.offset_left = -half_width
		row.offset_right = half_width
		row.offset_bottom = row.offset_top + 50
	sensor_options = VBoxContainer.new()
	add_child(sensor_options)
	var sensor_pause := CheckButton.new()
	sensor_pause.clip_text = true
	sensor_pause.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sensor_pause.text = "Pause on sensor failure"
	sensor_pause.button_pressed = Globals.pause_on_sensor_failure
	sensor_pause.toggled.connect(func(enabled: bool): Globals.pause_on_sensor_failure = enabled)
	sensor_options.add_child(sensor_pause)
	feedback_toggle = CheckButton.new()
	add_child(feedback_toggle)
	feedback_toggle.clip_text = true
	feedback_toggle.text = "Show EARLY/LATE/OFF"
	feedback_toggle.button_pressed = Globals.show_timing_feedback
	feedback_toggle.toggled.connect(func(enabled: bool): Globals.show_timing_feedback = enabled)
	rotate_acceleration_toggle = CheckButton.new()
	add_child(rotate_acceleration_toggle)
	rotate_acceleration_toggle.clip_text = true
	rotate_acceleration_toggle.text = "Also enable angular acceleration judgment"
	rotate_acceleration_toggle.tooltip_text = "Keep angular velocity enabled and use the better judgment from either method."
	rotate_acceleration_toggle.button_pressed = Globals.rotate_acceleration
	rotate_acceleration_toggle.toggled.connect(func(enabled: bool): Globals.rotate_acceleration = enabled)
	resized.connect(_layout_page_two_options)
	back_button.resized.connect(_layout_page_two_options)
	_layout_page_two_options()
	_setup_pagination()
	back_button.pressed.connect(_on_back_button_pressed)
	gyro_button.item_selected.connect(_on_gyro_selected)
	for item in speed_ctrls.get_children():
		if item is Button:
			item.pressed.connect(_on_speed_buttons_pressed.bind(item.name))
	for item in offset_ctrls.get_children():
		if item is Button:
			item.pressed.connect(_on_offset_buttons_pressed.bind(item.name))
	for item in size_ctrls.get_children():
		if item is Button:
			item.pressed.connect(_on_size_buttons_pressed.bind(item.name))
	for item in distance_ctrls.get_children():
		if item is Button:
			item.pressed.connect(_on_distance_buttons_pressed.bind(item.name))
	read_settings()
	show_page(0)
	show_panel()

func _layout_page_two_options() -> void:
	if not is_instance_valid(rotate_acceleration_toggle): return
	# Use the actual SET! bounds, including its theme minimum size. All three
	# toggles share one rectangle size; the left pair forms a contiguous column.
	var right: float = back_button.get_rect().end.x
	var left := viewport.x * .03
	var column_width := maxf(1, (right - left - 24) * .5)
	var row_height := maxf(50, feedback_toggle.get_combined_minimum_size().y)
	var top: float = back_button.get_rect().end.y + 8
	var cell := Vector2(column_width, row_height)
	feedback_toggle.position = Vector2(right - column_width, top)
	feedback_toggle.size = cell
	sensor_options.position = Vector2(left, top)
	sensor_options.size = cell
	rotate_acceleration_toggle.position = Vector2(left, top + row_height)
	rotate_acceleration_toggle.size = cell
	# Keep the adjustment rows below both toggles on shorter landscape screens.
	size_ctrls.offset_top = maxf(speed_ctrls.offset_top, top + row_height * 2 + 12)
	size_ctrls.offset_bottom = size_ctrls.offset_top + 50
	distance_ctrls.offset_top = size_ctrls.offset_top + offset_ctrls.offset_top - speed_ctrls.offset_top
	distance_ctrls.offset_bottom = distance_ctrls.offset_top + 50

func _numeric_editor(row: HBoxContainer, title: String, setting: String) -> LineEdit:
	var old_label := row.get_node("Speed")
	var index := old_label.get_index()
	row.remove_child(old_label)
	old_label.queue_free()
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = viewport.x * .25
	row.add_child(column)
	row.move_child(column, index)
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(label)
	var editor := LineEdit.new()
	editor.alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(editor)
	editor.text_submitted.connect(func(_text: String): _apply_numeric_input(setting, editor.text))
	editor.focus_exited.connect(func(): _apply_numeric_input(setting, editor.text))
	return editor

func _apply_numeric_input(setting: String, text: String) -> void:
	var value_text := text.strip_edges()
	if not value_text.is_valid_float():
		read_settings()
		return
	var value := value_text.to_float()
	if not is_finite(value) or (setting == "note_size" and value != floorf(value)):
		read_settings()
		return
	if setting in ["note_speed", "note_size", "note_distance"]:
		Globals.set(setting, clampf(value, 1, 8 if setting == "note_speed" else 10))
	read_settings()

func _setup_pagination() -> void:
	var navigation := HBoxContainer.new()
	add_child(navigation)
	navigation.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	navigation.offset_top = -48
	navigation.offset_bottom = -8
	navigation.alignment = BoxContainer.ALIGNMENT_CENTER
	navigation.add_theme_constant_override("separation", 20)
	previous_page = Button.new()
	previous_page.text = "Previous"
	previous_page.pressed.connect(func(): show_page(page - 1))
	navigation.add_child(previous_page)
	page_label = Label.new()
	navigation.add_child(page_label)
	next_page = Button.new()
	next_page.text = "Next"
	next_page.pressed.connect(func(): show_page(page + 1))
	navigation.add_child(next_page)

func show_page(index: int) -> void:
	page = clampi(index, 0, 1)
	gyro_button.visible = page == 0
	speed_ctrls.visible = page == 0
	offset_ctrls.visible = page == 0
	size_ctrls.visible = page == 1
	distance_ctrls.visible = page == 1
	sensor_options.visible = page == 1
	feedback_toggle.visible = page == 1
	rotate_acceleration_toggle.visible = page == 1
	previous_page.disabled = page == 0
	next_page.disabled = page == 1
	page_label.text = "%d / 2" % (page + 1)

@onready var viewport := get_viewport_rect().size
@onready var back_button = $BackButton
@onready var gyro_button = $GyroButton
@onready var speed_ctrls = $SpeedControls
@onready var speed_label = $SpeedControls/Speed
@onready var offset_ctrls = $OffsetControls
@onready var offset_label = $OffsetControls/Offset

## Returns formatted string with size set
func set_font_size(str: String, size: int) -> String:
	return "[font_size=%d]%s[/font_size]" % [size, str]

## Get settings from Globals. Used as an update fn
func read_settings():
	speed_label.text = str(Globals.note_speed)
	offset_label.text = set_font_size("Audio Delay: " + str(Globals.offset) + " ms", 24)
	gyro_button.selected = Globals.gyro_type
	size_label.text = str(int(Globals.note_size))
	distance_label.text = str(Globals.note_distance)

## Store settings to preferences.json file
func save_settings() -> Error:
	return Globals.save_config()

func show_panel():
	modulate.a = 0
	var tween = create_tween()
	tween.tween_property(self, "modulate:a", 1, .3)

## Encountering logical difficulties here...
func hide_panel():
	var tween = create_tween()
	tween.tween_property(self, "modulate:a", 0, .3)

func _on_gyro_selected(type_id: int):
	Globals.gyro_type = type_id
	read_settings()
	
func _on_speed_buttons_pressed(name: String):
	Globals.note_speed = clampf(snappedf(Globals.note_speed + _decimal_step(name), .01), 1, 8)
	read_settings()

func _on_size_buttons_pressed(name: String):
	if name not in ["sss", "ttt"]: return
	Globals.note_size = clampf(roundf(Globals.note_size) + (-1 if name == "sss" else 1), 1, 10)
	read_settings()

func _decimal_step(name: String) -> float:
	var val: float
	match name:
		"sss":	val = -1.
		"ss":	val = -.1
		"s":	val = -.01
		"t":	val = .01
		"tt":	val = .1
		"ttt":	val = 1.
	return val

func _on_distance_buttons_pressed(name: String):
	Globals.note_distance = clampf(snappedf(Globals.note_distance + _decimal_step(name), .01), 1, 10)
	read_settings()

func _on_offset_buttons_pressed(name: String):
	var val: int
	match name:
		"sss":	val = -100
		"ss":	val = -10
		"s":	val = -1
		"f":	val = 1
		"ff":	val = 10
		"fff":	val = 100
	Globals.offset = clampf(Globals.offset + val, -2000, 2000)
	read_settings()

func _on_back_button_pressed():
	#hide_panel()
	save_settings()
	get_tree().paused = false
	queue_free()
