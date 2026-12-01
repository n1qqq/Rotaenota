extends Node2D

const NoteVisual = preload("res://src/note_visual.gd")
const PREPARE_PER_FRAME := 8

const Rules = preload("res://src/judgement_rules.gd")
const NoteProjection = preload("res://src/note_projection.gd")
const TEXTURES := {
	"tap": preload("res://res/notes/Tap.png"),
	"slide": preload("res://res/notes/Slide_Small.png"),
	"slide_large": preload("res://res/notes/Slide_Large.png"),
	"flick": preload("res://res/notes/Flick.png"),
	"catch": preload("res://res/notes/Catch.png"),
	"clockwise": preload("res://res/notes/Rotate_Red.png"),
	"counterclockwise": preload("res://res/notes/Rotate_Blue.png"),
}
var textures: Dictionary = {}
var pool_limit := 128
var instances: Dictionary = {}
var idle: Array[Node2D] = []
var _draw_ids: Array = []
var _prepare_frame := -1
var _prepared_this_frame := 0
var visible_notes: Array[Dictionary] = []
var chart_time := 0.0
var device_angle := 0.0
var note_size := 1.0
var viewport_size := Vector2(1280, 720)

func _ready() -> void:
	for key in TEXTURES:
		if key in ["clockwise", "counterclockwise"]:
			textures[key] = TEXTURES[key]
		else:
			var atlas := AtlasTexture.new()
			atlas.atlas = TEXTURES[key]
			atlas.region = TEXTURES[key].get_image().get_used_rect()
			textures[key] = atlas

# Hidden preparation is bounded both by retained capacity and by a per-frame
# budget. Already visible notes always take priority over speculative instances.
func preparation_slots() -> int:
	if _prepare_frame != Engine.get_process_frames():
		_prepare_frame = Engine.get_process_frames()
		_prepared_this_frame = 0
	return mini(PREPARE_PER_FRAME - _prepared_this_frame, maxi(0, pool_limit - instances.size()))

func prepare_notes(notes: Array) -> void:
	for note in notes:
		if preparation_slots() <= 0: break
		if not instances.has(note.id) and Rules.kind(note.type) != "line":
			_acquire(note)
			_prepared_this_frame += 1

func _acquire(note: Dictionary) -> Node2D:
	var visual: Node2D
	if idle.is_empty():
		visual = NoteVisual.new()
		add_child(visual)
	else:
		visual = idle.pop_back()
	visual.bind_note(note, textures)
	instances[note.id] = visual
	return visual

func _recycle(id: int) -> void:
	var visual: Node2D = instances[id]
	instances.erase(id)
	visual.recycle()
	if instances.size() + idle.size() < pool_limit:
		idle.append(visual)
	else:
		remove_child(visual)
		visual.queue_free()

func clear_notes() -> void:
	for id in instances.keys():
		_recycle(id)
	visible_notes.clear()
	_draw_ids.clear()

func update_notes(notes: Array, time: float, angle: float, size_setting: float, screen_size: Vector2) -> void:
	visible_notes.clear()
	var active: Dictionary = {}
	for note in notes:
		if Rules.kind(note.type) == "line": continue
		visible_notes.append(note)
		active[note.id] = true
	# Prepared future notes remain hidden. A due note no longer in the active
	# ledger has been released and its instance can be reused immediately.
	for id in instances.keys():
		var visual: Node2D = instances[id]
		if visual.note.spawn_seconds <= time and not active.has(id):
			_recycle(id)
	visible_notes.sort_custom(Rules.draw_before)
	var draw_ids: Array = []
	for note in visible_notes:
		var visual: Node2D = instances[note.id] if instances.has(note.id) else _acquire(note)
		visual.display(time, angle, size_setting, screen_size)
		draw_ids.append(note.id)
	if draw_ids != _draw_ids:
		for i in range(draw_ids.size()):
			move_child(instances[draw_ids[i]], i)
		_draw_ids = draw_ids
	chart_time = time
	device_angle = angle
	note_size = size_setting
	viewport_size = screen_size
	queue_redraw()

func _draw() -> void:
	var origin := viewport_size * .5
	var radius := viewport_size.x * NoteProjection.RING_RADIUS_RATIO
	draw_arc(origin, radius, 0, TAU, 160, Color(1, 1, 1, .35), 2.0, true)
	for side in [-1, 1]:
		draw_circle(origin + Vector2(radius * side, 0), 6, Color(1, .4, .7, .8))
