extends Node2D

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

func update_notes(notes: Array, time: float, angle: float, size_setting: float, screen_size: Vector2) -> void:
	visible_notes.assign(notes)
	visible_notes.sort_custom(Rules.draw_before)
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
	for note in visible_notes:
		var type := Rules.kind(note.type)
		if type == "line": continue
		var data: Dictionary = note.duplicate()
		data.kind = type
		var pose := NoteProjection.project(data, chart_time, device_angle, viewport_size.x)
		if type == "rotate":
			_draw_rotate(note, pose, origin)
			continue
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
