class_name ConsoleOverlay
extends CanvasLayer
## On-screen debug console: the `toggle_console` action (default `)
## opens a text line; Enter runs it through the DebugConsole autoload and
## shows the output. While open, the player's dragon ignores the keyboard.

const MAX_LINES := 14

## Called with true when the console opens and false when it closes.
signal toggled(open: bool)

var _panel: PanelContainer
var _output: Label
var _line: LineEdit
var _history: PackedStringArray = []
var _history_pos := 0
var _lines: PackedStringArray = []


func _init() -> void:
	layer = 20


func _ready() -> void:
	DebugConsole.posted.connect(print_line)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_panel.offset_bottom = 300.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.07, 0.82)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var box := VBoxContainer.new()
	_panel.add_child(box)
	_output = Label.new()
	_output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_output.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_output.clip_text = true
	_output.add_theme_font_size_override("font_size", 13)
	box.add_child(_output)
	_line = LineEdit.new()
	_line.placeholder_text = "command (help lists them), Enter to run, ` to close"
	_line.text_submitted.connect(_on_submitted)
	box.add_child(_line)
	_panel.visible = false


func is_open() -> bool:
	return _panel.visible


func set_open(open: bool) -> void:
	if open == is_open():
		return
	_panel.visible = open
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_line.clear()
		_line.grab_focus()
	else:
		_line.release_focus()
	toggled.emit(open)


func _input(event: InputEvent) -> void:
	# A key pressed for a rebinding is not the console's.
	if OptionsScreen.capturing:
		return
	if event.is_action_pressed("toggle_console"):
		set_open(not is_open())
		get_viewport().set_input_as_handled()
		return
	if not is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		set_open(false)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
		if _history.is_empty():
			return
		_history_pos = clampi(_history_pos + (-1 if event.is_action_pressed("ui_up") else 1), 0, _history.size())
		_line.text = _history[_history_pos] if _history_pos < _history.size() else ""
		_line.caret_column = _line.text.length()
		get_viewport().set_input_as_handled()


func _on_submitted(text: String) -> void:
	_line.clear()
	if text.strip_edges().is_empty():
		return
	_history.append(text)
	_history_pos = _history.size()
	print_line("> " + text)
	print_line(DebugConsole.execute(text))


func print_line(text: String) -> void:
	if text.is_empty():
		return
	_lines.append_array(text.split("\n"))
	if _lines.size() > MAX_LINES:
		_lines = _lines.slice(_lines.size() - MAX_LINES)
	_output.text = "\n".join(_lines)
