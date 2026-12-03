extends Node

enum GYRO { HANDHOLD, DESKTOP, ACCEL }

var pause_on_sensor_failure := false
var note_size := 5.0
var note_distance := 5.0
var show_timing_feedback := false
var rotate_acceleration := false

const settings_path = "user://preferences.json"
@onready var current_level_info: Dictionary
@onready var bg_brightness := .5
@onready var gyro_type := GYRO.HANDHOLD		## HANDHOLD, DESKTOP, or ACCEL
@onready var note_speed := 4.				## 1.0 ~ 8.0
@onready var offset := 0					## Audio delay in ms: positive delays music relative to the chart.
@onready var render_timing := 4.			## Beats to prepare hidden visuals before their appearance.
@onready var render_pool := 128				## Retained pool capacity; visible density may temporarily exceed it.


func _ready() -> void:
	load_config()

func load_config(path: String = settings_path) -> void:
	if not FileAccess.file_exists(path):
		return
	var file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("Could not read preferences: %s" % error_string(FileAccess.get_open_error()))
		return
	var json = JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		push_warning("Invalid preferences JSON; keeping current settings.")
		return
	var data: Dictionary = json.data
	if data.get("pause_on_sensor_failure") is bool:
		pause_on_sensor_failure = data.pause_on_sensor_failure
	if data.get("show_timing_feedback") is bool:
		show_timing_feedback = data.show_timing_feedback
	if data.get("rotate_acceleration") is bool:
		rotate_acceleration = data.rotate_acceleration
	# JSON numbers may be floats. Reject invalid fields individually so older
	# configurations can omit keys without losing their valid settings.
	if _valid_number(data.get("gyro_type"), GYRO.HANDHOLD, GYRO.ACCEL, true):
		gyro_type = int(data.gyro_type)
	if _valid_number(data.get("note_speed"), -INF, INF):
		note_speed = clampf(float(data.note_speed), 1, 8)
	if _valid_number(data.get("note_size"), -INF, INF):
		note_size = clampf(roundf(float(data.note_size)), 1, 10)
	if _valid_number(data.get("note_distance"), -INF, INF):
		note_distance = clampf(float(data.note_distance), 1, 10)
	if _valid_number(data.get("offset"), -2000, 2000, true):
		offset = int(data.offset)
	if _valid_number(data.get("render_timing"), 0.0, INF) and data.render_timing > 0:
		render_timing = float(data.render_timing)
	if _valid_number(data.get("render_pool"), 1, 2147483647, true):
		render_pool = int(data.render_pool)


func _valid_number(value: Variant, minimum: float, maximum: float, integer: bool = false) -> bool:
	if not (value is int or value is float):
		return false
	return is_finite(float(value)) and value >= minimum and value <= maximum \
		and (not integer or value == floor(value))


func save_config(path: String = settings_path) -> Error:
	# WRITE creates the file on first use as well as replacing an existing file.
	var file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		var open_error = FileAccess.get_open_error()
		push_warning("Could not save preferences: %s" % error_string(open_error))
		return open_error
	file.store_string(JSON.stringify({
		"pause_on_sensor_failure": pause_on_sensor_failure,
		"gyro_type": gyro_type,
		"note_speed": note_speed,
		"note_size": note_size,
		"note_distance": note_distance,
		"show_timing_feedback": show_timing_feedback,
		"rotate_acceleration": rotate_acceleration,
		"offset": offset,
		"render_timing": render_timing,
		"render_pool": render_pool,
	}, "\t"))
	file.flush()
	var write_error = file.get_error()
	if write_error != OK:
		push_warning("Could not write preferences: %s" % error_string(write_error))
	return write_error
