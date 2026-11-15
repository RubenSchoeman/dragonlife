class_name OptionsScreen
extends CanvasLayer
## The Options screen, from the start menu and the pause menu: audio
## (volume per bus), video (window mode, resolution, vsync, view distance,
## quality) and game (your name, autosave). *Apply* writes and applies the
## values (GameOptions), *Back* closes and drops what was not applied; Esc
## is Back. See docs/design/menus.md, "Options".

## After Apply, with the options now in use (Main applies them to the game).
signal applied(options: GameOptions)
signal closed

const WIDTH := 600.0

## The dimmed or dark screen behind the panel.
var backdrop_color := MenuKit.BACKDROP

var _back: ColorRect
var _sliders := {}  # bus -> HSlider
var _slider_values := {}  # bus -> Label
var _window_mode: OptionButton
var _resolution: OptionButton
var _vsync: OptionButton
var _view_distance: OptionButton
var _quality: OptionButton
var _player_name: LineEdit
var _autosave: OptionButton
var _status: Label


func _init(p_layer: int = 21) -> void:
	layer = p_layer
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_back = ColorRect.new()
	_back.name = "Back"
	_back.color = backdrop_color
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.visible = false
	add_child(_back)
	var col := MenuKit.panel(_back, "Panel", WIDTH)
	col.add_child(MenuKit.label("Options", 26, MenuKit.TEXT))

	col.add_child(_heading("Sound"))
	for bus in GameOptions.BUSES:
		_volume_row(col, bus)

	col.add_child(_heading("Picture"))
	_window_mode = MenuKit.choice("WindowMode", [["Windowed", "windowed"], ["Fullscreen", "fullscreen"], ["Borderless", "borderless"]])
	_window_mode.item_selected.connect(func(_i: int) -> void: _update_resolution_enabled())
	MenuKit.field(col, "Window", _window_mode)
	_resolution = MenuKit.choice("Resolution", [])
	MenuKit.field(col, "Window size", _resolution)
	_vsync = MenuKit.choice("Vsync", [["On", true], ["Off", false]])
	_vsync.tooltip_text = "On: no tearing, the frame rate follows the screen. Off: as fast as it can draw."
	MenuKit.field(col, "Vsync", _vsync)
	var distances := []
	for r in GameOptions.VIEW_DISTANCES:
		distances.append(["%d %%" % roundi(r * 100.0), r])
	_view_distance = MenuKit.choice("ViewDistance", distances)
	_view_distance.tooltip_text = "How far land and plants are drawn. Lower is faster."
	MenuKit.field(col, "View distance", _view_distance)
	var levels := []
	for q in GameOptions.QUALITY_LEVELS:
		levels.append([q.capitalize(), q])
	_quality = MenuKit.choice("Quality", levels)
	_quality.tooltip_text = "Low: no shadows, less land detail. High: smoother edges, more land detail."
	MenuKit.field(col, "Quality", _quality)

	col.add_child(_heading("Game"))
	_player_name = MenuKit.line_edit("PlayerName", "")
	_player_name.max_length = GameSetup.MAX_PLAYER_NAME
	_player_name.tooltip_text = "The name New game and Join start with."
	MenuKit.field(col, "Your name", _player_name)
	var saves := []
	for m in GameOptions.AUTOSAVE_MINUTES:
		saves.append(["Off" if m == 0 else ("Every minute" if m == 1 else "Every %d minutes" % m), m])
	_autosave = MenuKit.choice("Autosave", saves)
	_autosave.tooltip_text = "How often the host saves the world by itself."
	MenuKit.field(col, "Autosave", _autosave)

	_status = MenuKit.label("", 14, MenuKit.DIM)
	_status.name = "Status"
	col.add_child(_status)
	MenuKit.buttons(col, "Buttons", [
		MenuKit.button("Back", "BackButton", back),
		MenuKit.button("Apply", "ApplyButton", apply),
	])


func _heading(text: String) -> Label:
	var l := MenuKit.label(text, 17, MenuKit.ACCENT)
	l.name = text + "Heading"
	return l


func _volume_row(col: VBoxContainer, bus: String) -> void:
	var line := HBoxContainer.new()
	line.name = "Volume" + bus
	line.add_theme_constant_override("separation", 10)
	var slider := HSlider.new()
	slider.name = "Volume" + bus + "Slider"
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 5
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(slider)
	var value := MenuKit.label("", 15, MenuKit.TEXT)
	value.custom_minimum_size = Vector2(52.0, 0.0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.add_child(value)
	slider.value_changed.connect(func(v: float) -> void: value.text = "%d %%" % roundi(v))
	MenuKit.field(col, bus, line)
	_sliders[bus] = slider
	_slider_values[bus] = value


func is_open() -> bool:
	return _back != null and _back.visible


## Shows the options in use.
func open() -> void:
	fill(GameOptions.active())
	_status.text = ""
	_back.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Drops what was not applied.
func back() -> void:
	if not is_open():
		return
	_back.visible = false
	closed.emit()


## Writes and applies what is on the screen. Returns "" or what is wrong.
func apply() -> String:
	var o := edited()
	var why := o.problem()
	if not why.is_empty():
		_show_status(why, true)
		return why
	var err := o.write()
	GameOptions.set_active(o)
	o.apply_engine(get_viewport())
	applied.emit(o)
	if err != OK:
		why = "Applied, but could not write %s (error %d)" % [GameOptions.path, err]
		_show_status(why, true)
		return why
	_show_status("Applied", false)
	return ""


## The values on the screen.
func edited() -> GameOptions:
	var o := GameOptions.new()
	for bus: String in _sliders:
		o.volume[bus] = roundi((_sliders[bus] as HSlider).value)
	o.window_mode = MenuKit.value_of(_window_mode)
	o.resolution = MenuKit.value_of(_resolution)
	o.vsync = MenuKit.value_of(_vsync)
	o.view_distance = MenuKit.value_of(_view_distance)
	o.quality = MenuKit.value_of(_quality)
	o.player_name = _player_name.text.strip_edges()
	o.autosave_minutes = MenuKit.value_of(_autosave)
	return o


## Puts options on the screen (scenarios; the same controls a player uses).
func fill(o: GameOptions) -> void:
	for bus: String in _sliders:
		(_sliders[bus] as HSlider).value = o.volume[bus]
		(_slider_values[bus] as Label).text = "%d %%" % int(o.volume[bus])
	MenuKit.select_value(_window_mode, o.window_mode)
	_fill_resolutions(o.resolution)
	MenuKit.select_value(_vsync, o.vsync)
	MenuKit.select_value(_view_distance, o.view_distance)
	MenuKit.select_value(_quality, o.quality)
	_player_name.text = o.player_name
	MenuKit.select_value(_autosave, o.autosave_minutes)
	_update_resolution_enabled()


## The listed sizes that fit the screen, and the chosen one.
func _fill_resolutions(chosen: Vector2i) -> void:
	_resolution.clear()
	var screen := Vector2i(1 << 20, 1 << 20)
	if DisplayServer.get_name() != "headless":
		screen = DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	var sizes: Array[Vector2i] = []
	for r in GameOptions.RESOLUTIONS:
		if r.x <= screen.x and r.y <= screen.y:
			sizes.append(r)
	if not sizes.has(chosen):
		sizes.append(chosen)
		sizes.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x * a.y < b.x * b.y)
	for i in sizes.size():
		_resolution.add_item("%d × %d" % [sizes[i].x, sizes[i].y], i)
		_resolution.set_item_metadata(i, sizes[i])
	MenuKit.select_value(_resolution, chosen)


func _update_resolution_enabled() -> void:
	var windowed: bool = MenuKit.value_of(_window_mode) == "windowed"
	_resolution.disabled = not windowed
	_resolution.tooltip_text = "" if windowed else "Only for a window"


func _show_status(text: String, warn: bool) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", MenuKit.WARN if warn else MenuKit.DIM)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		back()
	# Nothing else reaches the game (or the pause menu) while it is open.
	if not event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()
