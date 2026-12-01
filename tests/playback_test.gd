extends SceneTree

# godot --headless --path . --script tests/playback_test.gd
var BpmMap: GDScript
var ChartTimeline: GDScript
var Playback: GDScript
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
	check(absf(actual - expected) < 0.00001, "%s: %f != %f" % [message, actual, expected])


func silent_stream() -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(8000 * 2 * 60)
	stream.data = data
	return stream


func test_bpm() -> void:
	var map = BpmMap.new()
	check(map.configure([]) == OK, "Missing BPM uses a documented default")
	near(map.beat_to_seconds(4), 2, "Default 120 BPM")
	check(map.configure([{ "bpm": [60, 8] }, { "bpm": [120, 0] }, { "bpm": [180, 4] }, { "bpm": [240, 4] }]) == OK,
		"Unsorted tempo changes and duplicate beats are accepted")
	near(map.beat_to_seconds(4), 2, "Time at first tempo boundary")
	near(map.beat_to_seconds(8), 3, "Last duplicate tempo wins")
	near(map.beat_to_seconds(10), 5, "Time integrates all BPM segments")
	near(map.beat_to_seconds(-4), -2, "Negative beats extrapolate initial tempo")
	near(map.bpm_at_seconds(2), 240, "Tempo applies at the exact boundary")
	for beat in [-8.0, -0.5, 0, 3.99, 4, 4.01, 7.99, 8, 12.5, 100]:
		near(map.seconds_to_beat(map.beat_to_seconds(beat)), beat, "Beat/seconds round trip")
	for values in [[0, 0], [-1, 0], [120, -1], ["fast", 0], [120], [INF, 0]]:
		check(map.configure([{ "bpm": values }]) != OK, "Invalid BPM is rejected")


func test_playback() -> void:
	for offset in [-2000, -100, 0, 100, 2000]:
		var clock = Playback.new()
		clock.manual_clock = true
		clock.compensate_output_latency = false
		root.add_child(clock)
		clock.configure(silent_stream(), offset)
		clock.start()
		var first_audio: float = clock.initial_lead_seconds + offset / 1000.0
		check(first_audio >= 2.0, "Initial audio silence is never shorter than two seconds")
		clock.advance(first_audio - 0.01)
		check(not clock.player.playing, "No audio before source time zero")
		clock.advance(0.011)
		check(clock.player.playing, "Audio starts at the offset-adjusted boundary")
		check(absf(clock.player.get_playback_position() - (clock.chart_seconds - offset / 1000.0)) < 0.001,
			"Audio source starts at chart time minus audio delay")
		clock.advance(5.0)
		var before: float = clock.chart_seconds
		check(clock.pause(), "Normal playback can pause")
		check(clock.player.stream_paused, "Audio stream is paused")
		clock.advance(100)
		near(clock.chart_seconds, before, "Chart clock freezes while paused")
		check(clock.resume(), "Resume succeeds")
		near(clock.chart_seconds, before - 2, "Chart rewinds exactly two seconds")
		check(clock.player.playing and not clock.player.stream_paused, "Audio restarts after rewind")
		check(absf(clock.player.get_playback_position() - (before - 2 - offset / 1000.0)) < 0.001,
			"Resume seeks audio source back two seconds with offset preserved")
		check(not clock.pause(), "Pause forbidden at replay start")
		clock.advance(1.99)
		check(not clock.pause(), "Pause forbidden until all two seconds replayed")
		clock.advance(0.011)
		check(clock.can_pause() and clock.pause(), "Pause unlocked after replay")
		clock.resume()
		clock.advance(0.5)
		var interrupted: float = clock.chart_seconds
		var target: float = clock.rewind_until_seconds
		check(clock.pause(true), "OS interruption can suspend replay")
		clock.resume()
		near(clock.chart_seconds, interrupted, "Compulsory interruption does not stack another rewind")
		near(clock.rewind_until_seconds, target, "Compulsory interruption preserves replay lock target")
		clock.stop()
		clock.advance(5)
		near(clock.chart_seconds, interrupted, "Stopped clock does not advance")
		check(not clock.player.playing, "Stop releases audio playback")
		clock.free()
	# Rewind into virtual silence: never pass a negative seek to AudioStreamPlayer.
	var clock = Playback.new()
	clock.manual_clock = true
	clock.compensate_output_latency = false
	root.add_child(clock)
	clock.configure(silent_stream(), 0)
	clock.start()
	clock.advance(2.5)
	clock.pause()
	clock.resume()
	near(clock.chart_seconds, -1.5, "Early rewind extends before source start")
	check(not clock.player.playing, "Negative source position replays silence")
	clock.advance(1.51)
	check(clock.player.playing, "Audio restarts after virtual silence")
	check(not clock.can_pause(), "Silence counts toward the same two-second replay")
	clock.advance(0.5)
	check(clock.can_pause(), "Full early replay unlocks pause")
	clock.free()


func test_notes() -> void:
	var map = BpmMap.new()
	map.configure([{ "bpm": [120, 0] }, { "bpm": [60, 4] }])
	var timeline = ChartTimeline.new()
	check(timeline.configure([
		{"type": "t", "params": [0, 4]},
		{"type": "t", "params": [180, 4]},
		{"type": "r", "params": [5]},
		{"type": "c", "params": [90, 8]},
	], map, 2.0) == OK, "Notes compile to mapped times")
	near(timeline.notes[2].time_seconds, 3, "Rotate uses its first parameter as beat")
	near(timeline.notes[2].spawn_seconds, 1.5, "Lead-in beats integrate across BPM changes")
	var shown: Array = timeline.take_visible(1.6)
	check(shown.size() == 3, "Chord notes keep distinct IDs")
	timeline.resolve_note(shown[0].id, "hit")
	timeline.resolve_note(shown[1].id, "miss")
	timeline.rewind_to(1.6)
	shown = timeline.take_visible(1.6)
	check(shown.size() == 1 and shown[0].id == 2, "Unjudged future note reappears, judged notes stay hidden")
	check(timeline.resolved_ids.size() == 2, "Rewind preserves previous results")
	shown = timeline.take_visible(4.1)
	check(shown.size() == 1 and shown[0].id == 3, "Future unseen note still appears once")
	check(timeline.take_visible(20).is_empty(), "Repeated clock updates cannot duplicate notes")


func test_resume_window() -> void:
	var map = BpmMap.new()
	map.configure([{ "bpm": [60, 0] }])
	var timeline = ChartTimeline.new()
	var source: Array = []
	for beat in [9.799, 9.8, 9.801, 10.0, 10.1, 10.05, 10.05, 10.05, 10.05, 20.0]:
		source.append({"type": "t", "params": [0, beat]})
	timeline.configure(source, map, 5.0)
	timeline.take_visible(10.0)
	var results := ["perfect+", "perfect", "good", "miss"]
	for i in range(4):
		timeline.resolve_note(i + 5, results[i])
	timeline.rewind_to(10.0)
	var replay: Array = timeline.take_visible(8.0)
	var ids: Array = replay.map(func(note): return note.id)
	check(ids == [1, 2, 3, 4], "Only unjudged notes at/after pause minus 200 ms reappear, including long lead-ins")
	check(timeline.resolved_ids.size() == 4, "All four judgement results survive rewind")
	check(timeline.take_visible(10).is_empty(), "Recreated notes do not duplicate during replay")
	timeline.rewind_to(11.0)
	check(timeline.take_visible(11.0).is_empty(), "Later pause excludes notes older than the new cutoff")
	replay = timeline.take_visible(15.0)
	check(replay.size() == 1 and replay[0].id == 9, "Unseen future notes appear normally")


func calibrate(level: Node) -> void:
	var init = level.gyro_initializer
	init.poll_sensors = false
	for i in range(130):
		if not init.is_calibrating:
			break
		init.feed_sample(Vector3.ZERO, Vector3.DOWN * 9.80665, 1.0 / 60.0)
	if is_instance_valid(level.gyro_agent):
		level.gyro_agent.poll_sensors = false


func test_scene() -> void:
	var globals = root.get_node("Globals")
	var old_pack: Dictionary = globals.current_level_info
	var old_mode: int = globals.gyro_type
	var old_sensor_pause: bool = globals.pause_on_sensor_failure
	globals.pause_on_sensor_failure = false
	globals.gyro_type = 0
	globals.current_level_info = {"path": "res://demo/demo_0/", "config": JSON.parse_string(FileAccess.get_file_as_string("res://demo/demo_0/config.json"))}
	var level = load("res://scn/level.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	level.playback.manual_clock = true
	level.playback.compensate_output_latency = false
	check(level.playback.state == Playback.State.STOPPED, "No chart/audio before calibration")
	calibrate(level)
	check(level.playback.state == Playback.State.RUNNING, "Calibration starts shared clock")
	level.playback.advance(8)
	var before: float = level.chart_seconds
	level._on_pause_pressed()
	check(paused and level.playback.player.stream_paused and not level.motion_ready, "Pause suspends level, audio and motion")
	level._on_pause_pressed()
	await process_frame
	check(not paused and level.playback.state == Playback.State.PAUSED, "Audio waits during resume calibration")
	calibrate(level)
	near(level.chart_seconds, before - 2, "Resume calibration starts two-second rollback")
	check(level.active_notes.is_empty(), "Rollback clears previous visuals/active notes")
	level._on_pause_pressed()
	check(not paused, "Scene pause button respects replay lock")
	level.playback.advance(2.1)
	level._on_pause_pressed()
	check(paused, "Scene can pause again after replay")
	check(level._pause_panel.visible, "Pause panel is visible while paused")
	level._on_pause_pressed()
	await process_frame
	check(not paused and not level._pause_panel.visible and level.gyro_initializer != null,
		"Resume automatically starts calibration")
	calibrate(level)
	level.playback.advance(2.1)
	level.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(paused and level.playback.state == Playback.State.PAUSED, "Focus loss enters pause")
	level.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await process_frame
	check(paused and level.gyro_initializer == null, "Focus return waits for explicit Resume")
	level._on_pause_pressed()
	await process_frame
	calibrate(level)
	level.playback.advance(2.1)
	level.gyro_agent.feed_sample(Vector3.ZERO, Vector3.ZERO, 0.016)
	level._physics_process(0.016)
	check(not paused and level.playback.state == Playback.State.RUNNING and not level.motion_ready,
		"Sensor failure does not pause when option is off")
	level._on_pause_pressed()
	level._on_pause_pressed()
	await process_frame
	calibrate(level)
	level.playback.advance(2.1)
	globals.pause_on_sensor_failure = true
	level.gyro_agent.feed_sample(Vector3.ZERO, Vector3.ZERO, 0.016)
	level._physics_process(0.016)
	check(paused and level.playback.state == Playback.State.PAUSED, "Sensor failure pauses when enabled")
	level.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	level.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(paused, "Mobile app resume stays in pause menu")
	var player_ref: WeakRef = weakref(level.playback.player)
	level._on_Back_pressed()
	await process_frame
	check(not paused and player_ref.get_ref() == null, "Exit unpauses menu and frees audio player")
	if current_scene != null:
		current_scene.queue_free()
		await process_frame
	globals.current_level_info = old_pack
	globals.gyro_type = old_mode
	globals.pause_on_sensor_failure = old_sensor_pause


func run() -> void:
	BpmMap = load("res://src/bpm_map.gd")
	ChartTimeline = load("res://src/chart_timeline.gd")
	Playback = load("res://src/level_playback.gd")
	test_bpm()
	test_playback()
	test_notes()
	test_resume_window()
	await test_scene()
	print("Playback tests: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
