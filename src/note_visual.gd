extends Node2D

const Rules = preload("res://src/judgement_rules.gd")
const NoteProjection = preload("res://src/note_projection.gd")
# Reference radius measured in the original 1890 x 1890 Rotate artwork.
const ROTATE_TEXTURE_RADIUS := 735.0
var note: Dictionary = {}
var textures: Dictionary = {}
var chart_time := 0.0
var device_angle := 0.0
var note_size := 1.0
var viewport_size := Vector2(1280, 720)
var judgement_radius := -1.0
var current_beat := NAN
var note_speed := 4.0

func bind_note(data: Dictionary, shared_textures: Dictionary) -> void:
	note = data
	textures = shared_textures
	hide()

func display(time: float, angle: float, size_setting: float, screen_size: Vector2, line_radius: float = -1.0, beat: float = NAN, speed: float = 4.0) -> void:
	chart_time = time
	device_angle = angle
	note_size = size_setting
	viewport_size = screen_size
	judgement_radius = line_radius
	current_beat = beat
	note_speed = speed
	modulate.a = clampf((time - note.spawn_seconds) / .150, 0, 1)
	show()
	queue_redraw()

func recycle() -> void:
	hide()
	note = {}

static func texture_key(data: Dictionary) -> String:
	var type: String = Rules.kind(data.type)
	if type == "rotate": return data.get("direction", "clockwise")
	if type == "slide": return "slide_large" if data.get("style", "small") == "large" else "slide"
	if type == "tap": return "tap_2" if data.get("simultaneous", false) else "tap"
	if type == "flick": return "flick_2" if data.get("simultaneous", false) else "flick"
	if type == "catch": return "catch" if data.get("catch_active", false) else "catch_0"
	return ""

static func display_dimensions(data: Dictionary, shared_textures: Dictionary, diameter: float) -> Vector2:
	var type: String = Rules.kind(data.type)
	var key := texture_key(data)
	var reference_width: float = shared_textures["tap"].get_width() if type in ["tap", "flick"] else shared_textures[key].get_width()
	if type == "catch": reference_width = shared_textures["catch"].get_width()
	return shared_textures[key].get_size() * diameter / reference_width

func _draw() -> void:
	if note.is_empty(): return
	var origin := viewport_size * .5
	var type := Rules.kind(note.type)
	if type == "line": return
	var data: Dictionary = note.duplicate()
	data.kind = type
	var pose := NoteProjection.project(data, chart_time, device_angle, viewport_size.x, judgement_radius, current_beat, note_speed)
	if type == "rotate":
		_draw_rotate(note, pose, origin)
		return
	var key := texture_key(note)
	var texture: Texture2D = textures[key]
	var diameter: float = viewport_size.x * .045 * NoteProjection.size_scale(note_size) * pose.scale
	if type == "catch": diameter *= .65
	if key == "slide": diameter *= .5
	if key == "slide_large": diameter *= 1.05
	# All Tap/Flick canvases share the base Tap scale. Catch states share the
	# active Catch scale. Cropping removes transparent pixels without resizing
	# each image to the same visible width.
	var dimensions := display_dimensions(note, textures, diameter)
	# Non-Rotate artwork faces local +X (image right). Rotate that forward axis
	# onto the outward screen radius, including the device's current rotation.
	draw_set_transform(origin + pose.offset, pose.rotation, Vector2(pose.radial_stretch, 1))
	draw_texture_rect(texture, Rect2(-dimensions / 2, dimensions), false)
	draw_set_transform(Vector2.ZERO)


# Uniformly enlarge the original ring until its centerline reaches the panel.
# Rotate artwork stays screen-aligned and ignores Note Size and radial stretch.
func _draw_rotate(note: Dictionary, pose: Dictionary, origin: Vector2) -> void:
	var texture: Texture2D = textures[note.get("direction", "clockwise")]
	var uniform_scale: float = pose.radius / ROTATE_TEXTURE_RADIUS
	var dimensions := texture.get_size() * uniform_scale
	draw_texture_rect(texture, Rect2(origin - dimensions / 2, dimensions), false)
