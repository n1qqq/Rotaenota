extends Node

signal clock_changed(chart_seconds: float)
signal rewound(previous_seconds: float, current_seconds: float)
signal state_changed

enum State { STOPPED, RUNNING, PAUSED }
const INITIAL_SILENCE_SECONDS := 2.0
const REWIND_SECONDS := 2.0

var state := State.STOPPED
var chart_seconds := 0.0
var audio_delay_seconds := 0.0
var initial_lead_seconds := INITIAL_SILENCE_SECONDS
var rewind_until_seconds := -INF
var player: AudioStreamPlayer
# Deterministic tests drive advance() directly instead of using wall time.
var manual_clock := false
var compensate_output_latency := true
var _last_tick_usec := 0
var _stream_started := false
var _output_latency_seconds := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -20
	player = AudioStreamPlayer.new()
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	_last_tick_usec = Time.get_ticks_usec()


func configure(stream: AudioStream, offset_ms: int) -> void:
	stop()
	player.stream = stream
	audio_delay_seconds = offset_ms / 1000.0
	# Negative offsets start music earlier than beat zero, never before two seconds.
	initial_lead_seconds = INITIAL_SILENCE_SECONDS + maxf(0.0, -audio_delay_seconds)
	_output_latency_seconds = AudioServer.get_output_latency()


func start() -> void:
	if state != State.STOPPED or player.stream == null:
		return
	chart_seconds = -initial_lead_seconds
	rewind_until_seconds = -INF
	_stream_started = false
	state = State.RUNNING
	_last_tick_usec = Time.get_ticks_usec()
	clock_changed.emit(chart_seconds)
	state_changed.emit()


func is_rewinding() -> bool:
	return chart_seconds < rewind_until_seconds - 0.000001


func can_pause() -> bool:
	return state == State.RUNNING and not is_rewinding()


func pause(force: bool = false) -> bool:
	if state != State.RUNNING or (not force and not can_pause()):
		return false
	_capture_wall_time()
	# A clock listener may finish the chart while synchronizing this last tick.
	if state != State.RUNNING:
		return false
	state = State.PAUSED
	player.stream_paused = true
	state_changed.emit()
	return true


func resume() -> bool:
	if state != State.PAUSED:
		return false
	var previous := chart_seconds
	# A compulsory OS interruption during replay preserves the existing replay target.
	# It must not create another rewind or let the player bypass the pause lock.
	if not is_rewinding():
		rewind_until_seconds = previous
		chart_seconds -= REWIND_SECONDS
		rewound.emit(previous, chart_seconds)
	player.stop()
	player.stream_paused = false
	_stream_started = false
	state = State.RUNNING
	_last_tick_usec = Time.get_ticks_usec()
	_sync_audio()
	clock_changed.emit(chart_seconds)
	state_changed.emit()
	return true


func stop() -> void:
	state = State.STOPPED
	rewind_until_seconds = -INF
	_stream_started = false
	if is_instance_valid(player):
		player.stop()
		player.stream_paused = false
	state_changed.emit()


func _exit_tree() -> void:
	stop()


func _process(_delta: float) -> void:
	_capture_wall_time()

func sync_now() -> void:
	_capture_wall_time()


func _capture_wall_time() -> void:
	var now := Time.get_ticks_usec()
	if not manual_clock:
		advance((now - _last_tick_usec) / 1000000.0)
	_last_tick_usec = now


func advance(seconds: float) -> void:
	if state != State.RUNNING or not is_finite(seconds) or seconds < 0.0:
		return
	var was_rewinding := is_rewinding()
	chart_seconds += seconds
	_sync_audio()
	clock_changed.emit(chart_seconds)
	if was_rewinding and not is_rewinding():
		state_changed.emit()


func _sync_audio() -> void:
	if _stream_started or player.stream == null:
		return
	# Source time = chart time - user audio delay. Negative source time is silence.
	# Schedule ahead by estimated driver latency, or seek past a missed frame boundary.
	var delay := 0.0
	if compensate_output_latency:
		delay = AudioServer.get_time_to_next_mix() + _output_latency_seconds
	var source_seconds := chart_seconds - audio_delay_seconds + delay
	if source_seconds < 0.0:
		return
	_stream_started = true
	if source_seconds < player.stream.get_length():
		player.play(source_seconds)
