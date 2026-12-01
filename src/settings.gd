extends Control

func _ready():
	gyro_button.offset_right = viewport.x * .125
	gyro_button.offset_left = -gyro_button.offset_right
	speed_label.custom_minimum_size = Vector2(viewport.x * .25, 0)
	offset_label.custom_minimum_size = Vector2(viewport.x * .25, 0)
	gyro_button.offset_top = viewport.y * .1
	speed_ctrls.offset_top = viewport.y * .3
	offset_ctrls.offset_top = viewport.y * .45
	var sensor_options := VBoxContainer.new()
	sensor_options.position = Vector2(viewport.x * .03, viewport.y * .53)
	sensor_options.size.x = viewport.x * .6
	add_child(sensor_options)
	var sensor_pause := CheckButton.new()
	sensor_pause.text = "Pause on sensor failure"
	sensor_pause.button_pressed = Globals.pause_on_sensor_failure
	sensor_pause.toggled.connect(func(enabled: bool): Globals.pause_on_sensor_failure = enabled)
	sensor_options.add_child(sensor_pause)
	var sensor_help := Label.new()
	sensor_help.text = "Automatically pause on sampling failure, abnormal readings, or an unsupported device pose.\nOff by default. When off, playback continues; pause and resume to recalibrate."
	sensor_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sensor_options.add_child(sensor_help)
	back_button.pressed.connect(_on_back_button_pressed)
	gyro_button.item_selected.connect(_on_gyro_selected)
	for item in speed_ctrls.get_children():
		if item is Button:
			item.pressed.connect(_on_speed_buttons_pressed.bind(item.name))
	for item in offset_ctrls.get_children():
		if item is Button:
			item.pressed.connect(_on_offset_buttons_pressed.bind(item.name))
	read_settings()
	show_panel()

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
	speed_label.text = set_font_size(str(Globals.note_speed) + " x", 24)
	offset_label.text = set_font_size("Audio delay: " + str(Globals.offset) + " ms", 24)
	gyro_button.selected = Globals.gyro_type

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
	var val: float
	match name:
		"sss":	val = -1.
		"ss":	val = -.1
		"s":	val = -.01
		"f":	val = .01
		"ff":	val = .1
		"fff":	val = 1.
	Globals.note_speed = clampf(Globals.note_speed + val, 1, 8)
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
