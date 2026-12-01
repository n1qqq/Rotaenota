extends Node2D

const Rules = preload("res://src/judgement_rules.gd")
const NoteProjection = preload("res://src/note_projection.gd")
var note: Dictionary = {}
var textures: Dictionary = {}
var chart_time := 0.0
var device_angle := 0.0
var note_size := 1.0
var viewport_size := Vector2(1280, 720)
var judgement_radius := -1.0

func bind_note(data: Dictionary, shared_textures: Dictionary) -> void:
	note = data
	textures = shared_textures
	hide()

func display(time: float, angle: float, size_setting: float, screen_size: Vector2, line_radius: float = -1.0) -> void:
	chart_time = time
	device_angle = angle
	note_size = size_setting
	viewport_size = screen_size
	judgement_radius = line_radius
	show()
	queue_redraw()

func recycle() -> void:
	hide()
	note = {}

func _draw() -> void:
	if note.is_empty(): return
	var origin := viewport_size * .5
	var type := Rules.kind(note.type)
	if type == "line": return
	var data: Dictionary = note.duplicate()
	data.kind = type
	var pose := NoteProjection.project(data, chart_time, device_angle, viewport_size.x, judgement_radius)
	if type == "rotate":
		_draw_rotate(note, pose, origin)
		return
	var key := "slide_large" if type == "slide" and note.get("style", "small") == "large" else type
	var texture: Texture2D = textures[key]
	var diameter: float = viewport_size.x * .045 * note_size * pose.scale
	if type == "catch": diameter *= .65
	if key == "slide_large": diameter *= 1.4
	var dimensions := texture.get_size() * diameter / texture.get_width()
	draw_set_transform(origin + pose.offset, pose.rotation, Vector2(pose.radial_stretch, 1))
	draw_texture_rect(texture, Rect2(-dimensions / 2, dimensions), false)
	draw_set_transform(Vector2.ZERO)


# Map a texture annulus to a ring so its thickness stretches radially on BOTH
# sides of the center, without stretching the entire ring along one screen axis.
func _draw_rotate(note: Dictionary, pose: Dictionary, origin: Vector2) -> void:
	var texture: Texture2D = textures[note.get("direction", "clockwise")]
	var half_thickness: float = pose.radius * .16 * note_size * pose.radial_stretch
	var inner: float = maxf(0, pose.radius - half_thickness)
	var outer: float = pose.radius + half_thickness
	for i in range(96):
		var a := TAU * i / 96.0
		var b := TAU * (i + 1) / 96.0
		var vertices := PackedVector2Array()
		var uvs := PackedVector2Array()
		for corner in [[a, inner, .34], [a, outer, .49], [b, outer, .49], [b, inner, .34]]:
			var theta: float = corner[0] + device_angle
			vertices.append(origin + Vector2(cos(theta), sin(theta)) * corner[1])
			uvs.append(Vector2(.5, .5) + Vector2(cos(corner[0]), sin(corner[0])) * corner[2])
		draw_polygon(vertices, PackedColorArray([Color.WHITE]), uvs, texture)
