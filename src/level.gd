extends Control

signal note_spawned(note: Dictionary)
signal notes_cleared_for_rewind

@onready var chart_parser = preload("res://src/chart_parser.gd")
const GyroInitializer = preload("res://src/gyroscope_initializer.gd")
const GyroAgent = preload("res://src/gyroscope_agent.gd")
const BpmMap = preload("res://src/bpm_map.gd")
const ChartTimeline = preload("res://src/chart_timeline.gd")
const LevelPlayback = preload("res://src/level_playback.gd")
const GameplayJudge = preload("res://src/gameplay_judge.gd")
const GameplayHud = preload("res://src/gameplay_hud.gd")
const GameplayView = preload("res://src/gameplay_view.gd")
const LineView = preload("res://src/line_view.gd")
const NoteProjection = preload("res://src/note_projection.gd")
const PlayScore = preload("res://src/play_score.gd")
var judge = GameplayJudge.new()
var score = PlayScore.new()
var note_view: Node2D
var line_view: Node2D
var _score_label: Label
var _judgement_label: Label
var _device_angle := 0.0
var _finished := false
var _end_time := 0.0
var bpm_map = BpmMap.new()
var chart_timeline = ChartTimeline.new()
var playback: Node
var chart_seconds := 0.0
var chart_beat := 0.0
var active_notes: Dictionary = {}
var _catch_visual_ids: Dictionary = {}
var _hud: Control
var _pause_panel: ColorRect
var gyro_initializer: Node
var gyro_agent: Node
var motion_ready := false
var _motion_message := ""
var _application_focused := true
var _level_loaded := false
@onready var bg = $Aspect2/Background
@onready var notes_container = $Notes
@onready var judgement_panel: TextureRect = $Aspect1/ControlPanel
@onready var bpm: float
@onready var chart_data: Dictionary
@onready var metas: Array[Dictionary] = []	## Meta info. Flipped to avoid frequent revision of indeces
@onready var notes: Array[Dictionary] = []	## Note info. Flipped to avoid frequent revision of indeces
@onready var lines: Array[Dictionary] = []	## Line info. Flipped to avoid frequent revision of indeces
@onready var music: AudioStream

func _ready():
	if not setup() or not initialize_chart_data():
		var lbl = RichTextLabel.new()
		lbl.bbcode_enabled = true
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.size = get_viewport_rect().size
		lbl.clip_contents = false
		lbl.text = "[font_size=30][u]Could not launch %s. Please check resource files.[/u][/font_size]" % \
					Globals.current_level_info.get("config", {}).get("title", "level")
		add_child(lbl)
		await get_tree().create_timer(2).timeout
		get_tree().change_scene_to_file("res://scn/level_select.tscn")
		return
	
	_level_loaded = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for path in ["Aspect0", "Aspect0/ControlPanel", "Aspect1", "Aspect1/ControlPanel", "Aspect2", "Aspect2/Background"]:
		get_node(path).mouse_filter = Control.MOUSE_FILTER_IGNORE
	judge.configure(chart_timeline.notes)
	judge.use_rotate_acceleration = Globals.rotate_acceleration
	score.configure(chart_timeline.notes)
	judge.judged.connect(_on_note_judged)
	judge.released.connect(_on_note_released)
	judge.catch_activated.connect(_on_catch_activated)
	line_view = LineView.new()
	add_child(line_view)
	line_view.configure(lines, bpm_map, Globals.note_speed, Globals.note_distance)
	note_view = GameplayView.new()
	note_view.bpm_map = bpm_map
	note_view.note_speed = Globals.note_speed
	note_view.pool_limit = Globals.render_pool
	add_child(note_view)
	judgement_panel.resized.connect(_sync_playfield_geometry)
	get_viewport().size_changed.connect(_sync_playfield_geometry)
	_sync_playfield_geometry()
	_end_time = music.get_length() + Globals.offset / 1000.0
	for note in chart_timeline.notes:
		_end_time = maxf(_end_time, note.time_seconds + .121)
	_end_time = maxf(_end_time, line_view.last_seconds())
	_setup_motion_controls()
	playback = LevelPlayback.new()
	add_child(playback)
	playback.configure(music, Globals.offset)
	playback.initial_lead_seconds = maxf(playback.initial_lead_seconds, -line_view.first_visible_seconds())
	playback.clock_changed.connect(_on_chart_clock_changed)
	playback.rewound.connect(_on_playback_rewound)
	playback.state_changed.connect(_update_playback_controls)
	_update_playback_controls()
	start_motion_calibration()


func _setup_motion_controls() -> void:
	_hud = GameplayHud.new()
	add_child(_hud)
	_hud.pause_requested.connect(_on_pause_pressed)
	_hud.back_requested.connect(_on_Back_pressed)
	_pause_panel = _hud.pause_panel
	_score_label = _hud.score_label
	_judgement_label = _hud.feedback_label
	_hud.update_score(score.score(), score.combo, score.combo_status())


func _clear_motion_nodes() -> void:
	motion_ready = false
	judge.clear_input()
	for node in [gyro_initializer, gyro_agent]:
		if is_instance_valid(node):
			remove_child(node)
			node.queue_free()
	gyro_initializer = null
	gyro_agent = null


func start_motion_calibration() -> void:
	if not _level_loaded or not _application_focused or get_tree().paused:
		return
	if is_instance_valid(playback) and playback.state == LevelPlayback.State.RUNNING:
		# Recalibration is another way to suspend gameplay; it cannot bypass replay lock.
		if playback.is_rewinding() and motion_ready:
			return
		playback.pause(true)
	_clear_motion_nodes()
	_motion_message = ""
	gyro_initializer = GyroInitializer.new()
	gyro_initializer.process_mode = Node.PROCESS_MODE_ALWAYS
	gyro_initializer.mode = Globals.gyro_type
	gyro_initializer.completed.connect(_on_motion_calibrated)
	gyro_initializer.failed.connect(_on_motion_calibration_failed)
	add_child(gyro_initializer)
	_update_playback_controls()


func _on_motion_calibrated(gravity: Vector3, bias: Vector3) -> void:
	# Construct the scripted node only after calibration has completed.
	var input_mode: int = gyro_initializer.mode
	remove_child(gyro_initializer)
	gyro_initializer.queue_free()
	gyro_initializer = null
	gyro_agent = GyroAgent.new()
	if not gyro_agent.configure(input_mode, gravity, bias):
		gyro_agent.free()
		gyro_agent = null
		_on_motion_calibration_failed("Unsupported calibration pose. Please retry.")
		return
	gyro_agent.process_physics_priority = -10
	add_child(gyro_agent)
	motion_ready = true
	_motion_message = ""
	if is_instance_valid(playback) and not get_tree().paused:
		if playback.state == LevelPlayback.State.STOPPED:
			playback.start()
		elif playback.state == LevelPlayback.State.PAUSED:
			playback.resume()
	_update_playback_controls()


func _on_motion_calibration_failed(reason: String) -> void:
	_clear_motion_nodes()
	_motion_message = reason
	get_tree().paused = true
	_update_playback_controls()


func _notification(what: int) -> void:
	if not _level_loaded:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_application_focused = false
		if is_instance_valid(playback):
			playback.pause(true)
		_clear_motion_nodes()
		get_tree().paused = true
	elif what == NOTIFICATION_PAUSED:
		if is_instance_valid(playback):
			playback.pause(true)
		_clear_motion_nodes()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		_application_focused = true
	elif what == NOTIFICATION_UNPAUSED:
		call_deferred("start_motion_calibration")
	_update_playback_controls()

func setup() -> bool:
	if not Globals.current_level_info.has("config") or not Globals.current_level_info.has("path"):
		return false
	# Jacket
	var jacket_path = Globals.current_level_info.path + Globals.current_level_info.config.jacket
	if FileAccess.file_exists(jacket_path):
		bg.texture = ImageTexture.create_from_image(Image.load_from_file(jacket_path))
	else:
		bg.texture = preload("res://res/Journey_with_You_jacket.webp")
	bg.modulate = Color(Globals.bg_brightness, Globals.bg_brightness, Globals.bg_brightness)
	# Validation
	var prereq = [
		Globals.current_level_info.path + Globals.current_level_info.config.chart, 
		Globals.current_level_info.path + Globals.current_level_info.config.song
	]
	for file in prereq:
		if !FileAccess.file_exists(file):
			push_error("Directory for chart or music is invalid.")
			return false
	# Chart
	var data := FileAccess.open(prereq[0], FileAccess.READ).get_as_text()
	chart_data = chart_parser.parse_chart(data)
	if chart_data.get("error", "") != "":
		push_error(chart_data.error)
		return false
	# Music
	if prereq[1].to_lower().ends_with("mp3"):
		music = AudioStreamMP3.load_from_file(prereq[1])
	elif prereq[1].to_lower().ends_with("ogg"):
		music = AudioStreamOggVorbis.load_from_file(prereq[1])
	elif prereq[1].to_lower().ends_with("wav"):
		music = AudioStreamWAV.load_from_file(prereq[1])
	else:
		push_error("Unsupported audio format (We support mp3, wav, and ogg vorbis).")
		return false
	return music != null

func _physics_process(_delta: float) -> void:
	if motion_ready and is_instance_valid(gyro_agent) and not gyro_agent.is_calibrated:
		motion_ready = false
		if Globals.pause_on_sensor_failure:
			playback.pause(true)
			get_tree().paused = true
		_motion_message = "Motion input unavailable. Resume to recalibrate."
		_update_playback_controls()

func initialize_chart_data() -> bool:
	if bpm_map.configure(chart_data.metadata) != OK:
		push_error(bpm_map.error_message)
		return false
	if chart_timeline.configure(chart_data.notes, bpm_map, NoteProjection.lead_beats(Globals.note_distance, Globals.note_speed), Globals.render_timing) != OK:
		push_error(chart_timeline.error_message)
		return false
	metas.clear()
	notes.clear()
	lines.clear()
	for meta in chart_data.metadata:
		metas.append(meta)
	for note in chart_timeline.notes:
		notes.append(note)
	for line in chart_data.lines:
		lines.append(line)
	metas.reverse()
	notes.reverse()
	chart_data = {}
	return true


func _on_chart_clock_changed(seconds: float) -> void:
	chart_seconds = seconds
	chart_beat = bpm_map.seconds_to_beat(seconds)
	bpm = bpm_map.bpm_at_seconds(seconds)
	for note in chart_timeline.take_visible(seconds):
		if _catch_visual_ids.has(note.id): note["catch_active"] = true
		active_notes[note.id] = note
		note_spawned.emit(note)
	_update_judgement(seconds)
	line_view.update_line(seconds, _device_angle, get_viewport_rect().size, note_view.judgement_radius)
	note_view.update_notes(active_notes.values(), seconds, _device_angle, Globals.note_size, get_viewport_rect().size)
	note_view.prepare_notes(chart_timeline.take_prepared(seconds, note_view.preparation_slots()))
	if not _finished and seconds >= _end_time and score.results.size() == score.weights.size():
		_finished = true
		playback.stop()
		_clear_motion_nodes()
		var achievement: String = score.achievement()
		_judgement_label.text = "Completed  |  %s  |  %s" % [score.grade(), achievement]
	_update_playback_controls()

func _update_judgement(seconds: float) -> void:
	var valid: bool = motion_ready and is_instance_valid(gyro_agent) and gyro_agent.angle_valid
	var accel := 0.0
	var accel_valid := false
	var velocity := 0.0
	if valid:
		_device_angle = gyro_agent.output_angle_rad
		accel = gyro_agent.angular_acceleration_rad_s2
		accel_valid = gyro_agent.acceleration_valid
		velocity = gyro_agent.angular_velocity_rad_s
	_set_judgement_geometry()
	judge.advance(seconds, _device_angle, valid, accel, accel_valid, velocity, valid)

func _set_judgement_geometry() -> void:
	var screen := get_viewport_rect().size
	# AspectRatioContainer determines the actual displayed panel dimensions.
	# Use that same radius for note projection and rotational Flick distance.
	note_view.judgement_radius = judgement_panel.size.x * NoteProjection.RING_RADIUS_RATIO
	judge.set_geometry(screen * .5, screen.x, note_view.judgement_radius)

func _sync_playfield_geometry() -> void:
	if not is_instance_valid(note_view): return
	_set_judgement_geometry()
	line_view.update_line(chart_seconds, _device_angle, get_viewport_rect().size, note_view.judgement_radius)
	note_view.update_notes(active_notes.values(), chart_seconds, _device_angle, Globals.note_size, get_viewport_rect().size)

func _on_note_judged(id: int, result: String, _error: float, detail: String) -> void:
	# Confirmation can precede visual release; a held Slide still blocks shared touches.
	chart_timeline.resolve_note(id, result)
	score.record(id, result)
	_hud.update_score(score.score(), score.combo, score.combo_status())
	_judgement_label.text = result.capitalize()
	if Globals.show_timing_feedback and detail != "":
		_judgement_label.text += "  " + detail

func _on_note_released(id: int) -> void:
	active_notes.erase(id)

func _on_catch_activated(id: int) -> void:
	_catch_visual_ids[id] = true
	if active_notes.has(id): active_notes[id]["catch_active"] = true
	if is_instance_valid(note_view): note_view.activate_catch(id)


func _on_playback_rewound(previous: float, _current: float) -> void:
	# Rebuild eligible visuals while retaining all completed judgements.
	active_notes.clear()
	note_view.clear_notes()
	for note_node in notes_container.get_children():
		note_node.queue_free()
	chart_timeline.rewind_to(previous)
	judge.rewind(previous, _current)
	notes_cleared_for_rewind.emit()


func _on_pause_pressed() -> void:
	if _finished or not _application_focused or is_instance_valid(gyro_initializer):
		return
	if get_tree().paused:
		get_tree().paused = false
	elif is_instance_valid(playback) and playback.pause():
		get_tree().paused = true
	_update_playback_controls()


func _update_playback_controls() -> void:
	if not is_inside_tree() or not is_instance_valid(_hud) or not is_instance_valid(playback):
		return
	var available := _application_focused and not is_instance_valid(gyro_initializer) and not _finished
	_hud.update_state(get_tree().paused, _finished,
		available and playback.can_pause(), available and get_tree().paused,
		_judgement_label.text if _finished else _motion_message)


func _exit_tree() -> void:
	if is_instance_valid(playback):
		playback.stop()

func _input(event):
	# A finger released over a pause/menu button must not leave a stuck contact.
	if event is InputEventScreenTouch and not event.pressed:
		judge.release_touch(event.index)

func _unhandled_input(event):
	if not _level_loaded or _finished or get_tree().paused or playback.state != LevelPlayback.State.RUNNING:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		playback.sync_now()
		if _finished or playback.state != LevelPlayback.State.RUNNING:
			return
		if event is InputEventScreenTouch:
			if event.pressed: judge.press(event.index, event.position)
		else:
			judge.move(event.index, event.position)
		note_view.update_notes(active_notes.values(), chart_seconds, _device_angle, Globals.note_size, get_viewport_rect().size)

func _on_Back_pressed():
	if is_instance_valid(playback):
		playback.stop()
	# Leaving a paused level must not leave the selection menu paused.
	_level_loaded = false
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scn/level_select.tscn")
