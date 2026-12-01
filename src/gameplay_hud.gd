extends Control

signal pause_requested
signal back_requested

# The hit shape must be circular too, not just a circular-looking rectangle.
class PauseArea extends Control:
	signal pressed
	var disabled := true

	func _has_point(point: Vector2) -> bool:
		return point.distance_squared_to(size * .5) <= pow(size.x * .5, 2)

	func _gui_input(event: InputEvent) -> void:
		# Both emulation directions can be enabled: handle the physical event once.
		if disabled or event.device == InputEvent.DEVICE_ID_EMULATION: return
		if event is InputEventScreenTouch and event.pressed:
			accept_event()
			pressed.emit()
		elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION \
				and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			accept_event()
			pressed.emit()

var pause_area: PauseArea
var score_label: Label
var combo_label: Label
var combo_caption: Label
var feedback_label: Label
var pause_panel: ColorRect
var resume_button: Button
var back_button: Button
var _title: Label
var _message: Label
var _menu: VBoxContainer
var numeric_font: FontVariation
var score_font: FontVariation

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 10
	# Ship with Godot's built-in font; tabular figures work on every platform
	# without depending on a particular installed desktop font.
	numeric_font = FontVariation.new()
	numeric_font.base_font = ThemeDB.fallback_font
	numeric_font.opentype_features = {"tnum": 1}
	score_font = numeric_font.duplicate()
	pause_area = PauseArea.new()
	pause_area.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_area.pressed.connect(func(): pause_requested.emit())
	add_child(pause_area)
	combo_label = _label(self)
	combo_label.add_theme_font_override("font", numeric_font)
	combo_caption = _label(self)
	feedback_label = _label(self)
	score_label = _label(self)
	score_label.add_theme_font_override("font", score_font)
	pause_panel = ColorRect.new()
	pause_panel.color = Color(0.015, .02, .04, .84)
	pause_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(pause_panel)
	pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_panel.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu = VBoxContainer.new()
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_theme_constant_override("separation", 16)
	center.add_child(_menu)
	_title = _label(_menu)
	_message = _label(_menu)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	resume_button = Button.new()
	resume_button.text = "Resume"
	resume_button.pressed.connect(func(): pause_requested.emit())
	_menu.add_child(resume_button)
	back_button = Button.new()
	back_button.text = "Back"
	back_button.pressed.connect(func(): back_requested.emit())
	_menu.add_child(back_button)
	pause_panel.hide()
	resized.connect(_layout)
	_layout()

func _label(parent: Node) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, .7))
	label.add_theme_constant_override("outline_size", 4)
	parent.add_child(label)
	return label

func _layout() -> void:
	if not is_instance_valid(pause_area): return
	var width := size.x
	var diameter := width / 3.0
	pause_area.size = Vector2.ONE * diameter
	pause_area.position = (size - pause_area.size) * .5
	score_font.spacing_glyph = maxi(1, roundi(width * .004))
	combo_label.add_theme_font_size_override("font_size", maxi(1, roundi(width * .075)))
	combo_caption.add_theme_font_size_override("font_size", maxi(1, roundi(width * .020)))
	score_label.add_theme_font_size_override("font_size", maxi(1, roundi(width * .033)))
	feedback_label.add_theme_font_size_override("font_size", maxi(1, roundi(width * .020)))
	combo_label.size = Vector2(width, maxf(width * .10, combo_label.get_combined_minimum_size().y))
	combo_label.position = (size - combo_label.size) * .5
	combo_caption.position = Vector2(0, combo_label.get_rect().end.y)
	combo_caption.size = Vector2(width, width * .035)
	feedback_label.position = Vector2(0, combo_caption.get_rect().end.y + width * .01)
	feedback_label.size = Vector2(width, width * .04)
	score_label.position = Vector2(0, 8)
	score_label.size = Vector2(width, width * .055)
	_menu.custom_minimum_size.x = minf(width * .6, 600)
	_title.add_theme_font_size_override("font_size", maxi(20, roundi(width * .03)))
	_message.add_theme_font_size_override("font_size", maxi(16, roundi(width * .018)))
	for button in [resume_button, back_button]:
		button.custom_minimum_size.y = maxf(48, size.y * .075)

func update_score(value: int, combo: int, caption: String) -> void:
	score_label.text = "%07d" % value
	combo_label.text = str(combo)
	combo_caption.text = caption

func update_state(paused: bool, finished: bool, can_pause: bool, can_resume: bool, message: String) -> void:
	pause_panel.visible = paused or finished
	pause_area.visible = not pause_panel.visible
	pause_area.disabled = not can_pause
	combo_label.visible = not pause_panel.visible
	combo_caption.visible = not pause_panel.visible
	feedback_label.visible = not pause_panel.visible
	_title.text = "Completed" if finished else "Paused"
	_message.text = message
	_message.visible = not message.is_empty()
	resume_button.visible = not finished
	resume_button.disabled = not can_resume
