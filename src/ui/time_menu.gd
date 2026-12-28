class_name TimeMenu
extends CanvasLayer
## The time menu at the top right: the day and hour, and in singleplayer the
## buttons play, pause, x2, x4 and x8 (keys: time_pause, time_faster,
## time_slower). Keeps running while the game is paused. Only reads and
## sets Session.time_control; the rules are in TimeControl.
## See docs/design/world.md, "Time menu".

const MARGIN := Vector2(18.0, 14.0)
const BUTTON_SIZE := Vector2(38.0, 30.0)
const ICON := Color(1.0, 1.0, 1.0, 0.92)
const BACK := Color(0.0, 0.0, 0.0, 0.45)
const HOVER := Color(0.15, 0.15, 0.15, 0.6)
const SELECTED := Color(0.85, 0.5, 0.15, 0.85)
const TEXT := Color(1.0, 1.0, 1.0, 0.9)
## What each button does: a speed, or 0 for pause.
const BUTTONS: Array[float] = [1.0, 0.0, 2.0, 4.0, 8.0]

## The big pause sign in the middle of the screen: bar size (height share
## of the screen), gap, and colours.
const PAUSE_BAR := Vector2(0.035, 0.16)
const PAUSE_GAP := 0.03
const PAUSE_ICON := Color(1.0, 1.0, 1.0, 0.85)
const PAUSE_SHADOW := Color(0.0, 0.0, 0.0, 0.45)

var session: Session
var _clock: Label
## Draws the pause sign while time is paused.
var _pause_sign: Control
var _buttons: Array[Button] = []


func _init(p_session: Session = null) -> void:
	session = p_session
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var box := VBoxContainer.new()
	box.name = "Box"
	box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.offset_left = -MARGIN.x
	box.offset_right = -MARGIN.x
	box.offset_top = MARGIN.y
	box.alignment = BoxContainer.ALIGNMENT_END
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)

	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)
	var group := ButtonGroup.new()
	group.allow_unpress = false
	for what in BUTTONS:
		var b := Button.new()
		b.custom_minimum_size = BUTTON_SIZE
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", _box(BACK))
		b.add_theme_stylebox_override("hover", _box(HOVER))
		b.add_theme_stylebox_override("pressed", _box(SELECTED))
		b.add_theme_stylebox_override("hover_pressed", _box(SELECTED.lightened(0.1)))
		b.tooltip_text = _tooltip(what)
		b.pressed.connect(_on_button.bind(what))
		b.draw.connect(_draw_icon.bind(b, what))
		row.add_child(b)
		_buttons.append(b)
	row.visible = session != null and session.can_control_time()

	_clock = Label.new()
	_clock.name = "Clock"
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.add_theme_font_size_override("font_size", 14)
	_clock.add_theme_color_override("font_color", TEXT)
	_clock.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	box.add_child(_clock)

	_pause_sign = Control.new()
	_pause_sign.name = "PauseSign"
	_pause_sign.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_sign.visible = false
	_pause_sign.draw.connect(_draw_pause_sign)
	add_child(_pause_sign)


func _process(_delta: float) -> void:
	if session == null or session.world == null:
		_clock.text = ""
		return
	var clock := session.world.clock
	var h := clock.hour()
	var label := "Day %d  %02d:%02d" % [clock.day() + 1, int(h), int(fmod(h, 1.0) * 60.0)]
	if session.can_control_time():
		# Asleep, the clock runs faster than the menu says (SleepTime).
		var fast := not session.time_control.paused and clock.speed > session.time_control.speed
		label += "   %s" % ("x%d asleep" % int(clock.speed) if fast else session.time_control.label())
	_clock.text = label
	_show_selected()
	var paused := session.can_control_time() and session.time_control.paused
	if _pause_sign.visible != paused:
		_pause_sign.visible = paused


func _unhandled_input(event: InputEvent) -> void:
	if session == null or not session.can_control_time():
		return
	var c := session.time_control
	if event.is_action_pressed("time_pause"):
		c.toggle_pause()
	elif event.is_action_pressed("time_faster"):
		c.faster()
	elif event.is_action_pressed("time_slower"):
		c.slower()
	else:
		return
	_apply()
	get_viewport().set_input_as_handled()


func _on_button(what: float) -> void:
	if what == 0.0:
		session.time_control.pause()
	else:
		session.time_control.play(what)
	_apply()


func _apply() -> void:
	session.apply_time_control()
	# Paused, the mouse is let go so the buttons can be clicked.
	if session.time_control.paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_selected()


## The button for the current state looks pressed.
func _show_selected() -> void:
	var c := session.time_control
	var current := 0.0 if c.paused else c.speed
	for i in BUTTONS.size():
		if _buttons[i].button_pressed != (BUTTONS[i] == current):
			_buttons[i].set_pressed_no_signal(BUTTONS[i] == current)


## Two big bars in the middle of the screen and "Paused" under them.
func _draw_pause_sign() -> void:
	var size := _pause_sign.size
	var h := size.y
	var bar := Vector2(PAUSE_BAR.x, PAUSE_BAR.y) * h
	var gap := PAUSE_GAP * h
	var top_left := size * 0.5 - Vector2(bar.x + gap * 0.5, bar.y * 0.5)
	for i in 2:
		var at := top_left + Vector2(i * (bar.x + gap), 0.0)
		_pause_sign.draw_rect(Rect2(at + Vector2(4.0, 4.0), bar), PAUSE_SHADOW)
		_pause_sign.draw_rect(Rect2(at, bar), PAUSE_ICON)
	var font := _pause_sign.get_theme_default_font()
	var text := "Paused (%s to play)" % InputDefaults.key_name("time_pause")
	var font_size := 22
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at_text := Vector2((size.x - width) * 0.5, top_left.y + bar.y + gap + font_size)
	_pause_sign.draw_string(font, at_text + Vector2(2.0, 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, PAUSE_SHADOW)
	_pause_sign.draw_string(font, at_text, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, PAUSE_ICON)


func _box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(4)
	return box


func _tooltip(what: float) -> String:
	if what == 0.0:
		return "Pause"
	if what == 1.0:
		return "Play at normal speed"
	return "Time runs %d times as fast" % int(what)


## Play: a triangle. Pause: two bars. Fast forward: two triangles and the
## number.
func _draw_icon(b: Button, what: float) -> void:
	var c := b.size * 0.5
	if what == 0.0:
		b.draw_rect(Rect2(c + Vector2(-6.0, -7.0), Vector2(4.0, 14.0)), ICON)
		b.draw_rect(Rect2(c + Vector2(2.0, -7.0), Vector2(4.0, 14.0)), ICON)
	elif what == 1.0:
		b.draw_colored_polygon(PackedVector2Array([c + Vector2(-5.0, -7.0), c + Vector2(7.0, 0.0), c + Vector2(-5.0, 7.0)]), ICON)
	else:
		var at := c + Vector2(-9.0, 0.0)
		for i in 2:
			var x := at + Vector2(i * 6.0, 0.0)
			b.draw_colored_polygon(PackedVector2Array([x + Vector2(0.0, -5.0), x + Vector2(6.0, 0.0), x + Vector2(0.0, 5.0)]), ICON)
		var font := ThemeDB.fallback_font
		b.draw_string(font, c + Vector2(4.0, 5.0), "%d" % int(what), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ICON)
