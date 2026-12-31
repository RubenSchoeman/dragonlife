class_name OptionsScreen
extends CanvasLayer
## The Options screen, from the start menu and the pause menu. Two pages:
## General — audio (volume per bus), video (window mode, resolution, vsync,
## view distance, quality) and game (your name, autosave) — and Controls (key
## bindings: click an action, press the new key or mouse button; Esc
## cancels). *Apply* writes and applies the values (GameOptions), *Back*
## closes and drops what was not applied; Esc is Back. See
## docs/design/menus.md, "Options" and "Key rebinding".

## After Apply, with the options now in use (Main applies them to the game).
signal applied(options: GameOptions)
signal closed

## Height (px) of the title, tabs, status line, buttons and margins round a page.
const AROUND_PAGE := 225.0
const WIDTH := 640.0
const TABS: Array[String] = ["General", "Controls"]

## The dimmed or dark screen behind the panel.
var backdrop_color := MenuKit.BACKDROP

var _back: ColorRect
var _sliders := {}  # bus -> HSlider
var _slider_values := {}  # bus -> Label
var _window_mode: OptionButton
var _resolution: OptionButton
var _vsync: OptionButton
var _view_distance: OptionButton
## The General page: it scrolls when the window is too low for all of it.
var _general: ScrollContainer
var _tree_distance: OptionButton
var _leaf_distance: OptionButton
var _quality: OptionButton
var _player_name: LineEdit
var _autosave: OptionButton
var _home_marker: OptionButton
var _show_fps: OptionButton
var _status: Label
var _pages := {}  # tab -> Control
var _tab_buttons := {}  # tab -> Button
## The bindings on the screen (not in use until Apply).
var _keys := KeyBindings.new()
var _key_buttons := {}  # action -> Button
## The action waiting for its new key, or "". Use `_wait`.
var _waiting := ""
## True while some Options screen waits for a key (the console then leaves
## its key alone).
static var capturing := false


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
	var tabs: Array[Button] = []
	for t in TABS:
		var b := MenuKit.button(t, t + "Tab", func() -> void: show_tab(t))
		_tab_buttons[t] = b
		tabs.append(b)
	MenuKit.buttons(col, "Tabs", tabs)
	_general = ScrollContainer.new()
	_general.name = "GeneralPage"
	_general.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_general)
	var general := VBoxContainer.new()
	general.name = "Rows"
	general.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	general.add_theme_constant_override("separation", 10)
	_general.add_child(general)
	_pages["General"] = _general
	_build_general(general)
	general.minimum_size_changed.connect(_fit)
	_back.resized.connect(_fit)
	var controls := VBoxContainer.new()
	controls.name = "ControlsPage"
	controls.add_theme_constant_override("separation", 10)
	col.add_child(controls)
	_pages["Controls"] = controls
	_build_controls(controls)

	_status = MenuKit.label("", 14, MenuKit.DIM)
	_status.name = "Status"
	col.add_child(_status)
	MenuKit.buttons(col, "Buttons", [
		MenuKit.button("Back", "BackButton", back),
		MenuKit.button("Apply", "ApplyButton", apply),
	])
	show_tab("General")


## Keeps Back and Apply on the screen, however low the window.
func _fit() -> void:
	var rows := (_general.get_child(0) as Control).get_combined_minimum_size().y
	_general.custom_minimum_size.y = minf(rows, maxf(_back.size.y - AROUND_PAGE, 120.0))


func _build_general(col: VBoxContainer) -> void:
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
	_view_distance.tooltip_text = "How far land and small plants are drawn. Lower is faster."
	MenuKit.field(col, "View distance", _view_distance)
	var trees := []
	for d in GameOptions.TREE_DISTANCES:
		trees.append(["%d m" % d, d])
	_tree_distance = MenuKit.choice("TreeDistance", trees)
	_tree_distance.tooltip_text = "How far trees are drawn (never past the land). Lower is faster."
	MenuKit.field(col, "Tree distance", _tree_distance)
	var leaves := []
	for d in GameOptions.LEAF_DISTANCES:
		leaves.append(["No leaves" if d == 0 else ("All trees" if d == GameOptions.LEAF_DISTANCES[-1] else "%d m" % d), d])
	_leaf_distance = MenuKit.choice("LeafDistance", leaves)
	_leaf_distance.tooltip_text = "How far off trees have leaves; past it they are simple shapes. Lower is faster."
	MenuKit.field(col, "Leafy trees", _leaf_distance)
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
	_home_marker = MenuKit.choice("HomeMarker", [["On", true], ["Off", false]])
	_home_marker.tooltip_text = "A quiet marker on the screen shows the way back to your nest."
	MenuKit.field(col, "Home marker", _home_marker)
	_show_fps = MenuKit.choice("ShowFps", [["On", true], ["Off", false]])
	_show_fps.tooltip_text = "Frames per second (and the frame time) at the top left."
	MenuKit.field(col, "Frame rate", _show_fps)


func _build_controls(col: VBoxContainer) -> void:
	col.add_child(MenuKit.label("Click an action, then press its new key or mouse button (Esc cancels).", 13, MenuKit.DIM))
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.custom_minimum_size = Vector2(0.0, 370.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "Keys"
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	for action in KeyBindings.listed():
		var l := MenuKit.label(KeyBindings.label_of(action), 14, MenuKit.TEXT)
		l.custom_minimum_size = Vector2(150.0, 0.0)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(l)
		var b := MenuKit.button("", "Key_" + action, func() -> void: start_rebind(action))
		b.custom_minimum_size = Vector2(110.0, 32.0)
		b.add_theme_font_size_override("font_size", 14)
		grid.add_child(b)
		_key_buttons[action] = b
	MenuKit.buttons(col, "KeyButtons", [MenuKit.button("Reset to defaults", "ResetKeysButton", reset_keys)])


func show_tab(t: String) -> void:
	cancel_rebind()
	for p: String in _pages:
		(_pages[p] as Control).visible = p == t
		(_tab_buttons[p] as Button).add_theme_stylebox_override("normal",
				MenuKit.box(MenuKit.BUTTON_DOWN if p == t else MenuKit.BUTTON, 8.0))


func tab() -> String:
	for p: String in _pages:
		if (_pages[p] as Control).visible:
			return p
	return ""


## Waits for the next key or mouse button press for `action`.
func start_rebind(action: String) -> void:
	cancel_rebind()
	_wait(action)
	(_key_buttons[action] as Button).text = "Press a key…"
	_show_status("Press the new key for %s (Esc cancels)" % KeyBindings.label_of(action), false)


## The action waiting for a key, or "".
func waiting() -> String:
	return _waiting


func cancel_rebind() -> void:
	if _waiting.is_empty():
		return
	_wait("")
	_show_keys()
	_show_status("", false)


## Gives the waiting action `binding`. Returns what the status line says.
func rebind_to(binding: int) -> String:
	var action := _waiting
	if action.is_empty():
		return ""
	if not KeyBindings.usable(binding):
		_show_status("%s cannot be used; press another key (Esc cancels)" % KeyBindings.shown(binding), true)
		return _status.text
	_wait("")
	var swapped := _keys.rebind(action, binding)
	_show_keys()
	var text := "%s: %s" % [KeyBindings.label_of(action), KeyBindings.shown(binding)]
	if not swapped.is_empty():
		var names := PackedStringArray()
		for a in swapped:
			if KeyBindings.LABELS.has(a):
				names.append(KeyBindings.label_of(a))
		text += ". %s now has %s" % [" and ".join(names), KeyBindings.shown(_keys.binding_of(swapped[0]))]
	_show_status(text + " (Apply to keep)", false)
	return _status.text


func reset_keys() -> void:
	cancel_rebind()
	_keys.reset()
	_show_keys()
	_show_status("Keys back to the defaults (Apply to keep)", false)


func _wait(action: String) -> void:
	_waiting = action
	capturing = not action.is_empty()


func _exit_tree() -> void:
	_wait("")


func _show_keys() -> void:
	for action: String in _key_buttons:
		(_key_buttons[action] as Button).text = KeyBindings.shown(_keys.binding_of(action))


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
	show_tab("General")
	_status.text = ""
	_back.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Drops what was not applied.
func back() -> void:
	if not is_open():
		return
	cancel_rebind()
	_back.visible = false
	closed.emit()


## Writes and applies what is on the screen. Returns "" or what is wrong.
func apply() -> String:
	cancel_rebind()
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
	o.tree_distance = MenuKit.value_of(_tree_distance)
	o.leaf_distance = MenuKit.value_of(_leaf_distance)
	o.quality = MenuKit.value_of(_quality)
	o.player_name = _player_name.text.strip_edges()
	o.autosave_minutes = MenuKit.value_of(_autosave)
	o.home_marker = MenuKit.value_of(_home_marker)
	o.show_fps = MenuKit.value_of(_show_fps)
	o.keys = _keys.copy()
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
	MenuKit.select_value(_tree_distance, o.tree_distance)
	MenuKit.select_value(_leaf_distance, o.leaf_distance)
	MenuKit.select_value(_quality, o.quality)
	_player_name.text = o.player_name
	MenuKit.select_value(_autosave, o.autosave_minutes)
	MenuKit.select_value(_home_marker, o.home_marker)
	MenuKit.select_value(_show_fps, o.show_fps)
	_update_resolution_enabled()
	_wait("")
	_keys = o.keys.copy()
	_show_keys()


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


## While an action waits for its key, the next key or button press is it
## (before the buttons or the game see it).
func _input(event: InputEvent) -> void:
	if not is_open() or _waiting.is_empty() or event is InputEventMouseMotion:
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_cancel"):
		cancel_rebind()
		return
	var b := KeyBindings.from_event(event)
	if b != 0:
		rebind_to(b)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		back()
	# Nothing else reaches the game (or the pause menu) while it is open.
	if not event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()
