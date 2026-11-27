class_name PauseMenu
extends CanvasLayer
## The pause menu (Esc in a game): Resume, Options, Wiki, Save, Main menu
## and Quit game. In singleplayer the game is paused through TimeControl
## while it is open; in a shared game it runs on. Main opens it; Esc or
## Resume closes it. While open it swallows the game's keys.
## See docs/design/menus.md, "Pause menu, autosave".

## Called with true when it opens and false when it closes.
signal toggled(open: bool)

const WIDTH := 340.0
const DIM := Color(0.0, 0.0, 0.0, 0.45)

var session: Session
## What "Main menu" does after saving (Main sets it to leave_game).
var leave_action: Callable
## What "Quit game" does after saving (scenarios replace it).
var quit_action: Callable
## The Options screen (Main applies its values to the game).
var options: OptionsScreen
## The player wiki (WikiScreen), opened by Wiki.
var wiki: WikiScreen

var _back: ColorRect
var _status: Label
var _save: Button
var _leave: Button
## The time control's paused state found when opening (singleplayer).
var _was_paused := false


func _init(p_session: Session = null) -> void:
	session = p_session
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	if not quit_action.is_valid():
		quit_action = func() -> void: get_tree().quit()
	_back = ColorRect.new()
	_back.name = "Back"
	_back.color = DIM
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.visible = false
	add_child(_back)
	var col := MenuKit.panel(_back, "Panel", WIDTH)
	col.add_child(MenuKit.label("Paused" if _pauses() else "Menu", 24, MenuKit.TEXT))
	if not _pauses() and session != null:
		col.add_child(MenuKit.label("A shared game: it runs on while this menu is open.", 13, MenuKit.DIM))
	col.add_child(MenuKit.button("Resume", "ResumeButton", close))
	col.add_child(MenuKit.button("Options", "OptionsButton", open_options))
	col.add_child(MenuKit.button("Wiki", "WikiButton", open_wiki))
	_save = MenuKit.button("Save", "SaveButton", save)
	col.add_child(_save)
	_leave = MenuKit.button("Main menu", "MainMenuButton", to_main_menu)
	col.add_child(_leave)
	col.add_child(MenuKit.button("Quit game", "QuitButton", quit_game))
	_status = MenuKit.label("", 13, MenuKit.DIM)
	_status.name = "Status"
	col.add_child(_status)
	if session != null and not session.is_server():
		_leave.text = "Leave game"
	var why := save_refusal()
	_save.disabled = why != ""
	_save.tooltip_text = why
	options = OptionsScreen.new(layer + 1)
	options.name = "Options"
	options.backdrop_color = Color(0, 0, 0, 0)
	options.closed.connect(func() -> void: _panel().visible = true)
	add_child(options)
	wiki = WikiScreen.new(layer + 1)
	wiki.name = "Wiki"
	wiki.backdrop_color = Color(0, 0, 0, 0)
	wiki.closed.connect(func() -> void: _panel().visible = true)
	add_child(wiki)


func is_open() -> bool:
	return _back != null and _back.visible


func open() -> void:
	if is_open():
		return
	_back.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _pauses():
		_was_paused = session.time_control.paused
		session.time_control.pause()
		session.apply_time_control()
	_status.text = status_text()
	_status.add_theme_color_override("font_color", MenuKit.DIM)
	toggled.emit(true)


func close() -> void:
	if not is_open():
		return
	if options.is_open():
		options.back()
	if wiki.is_open():
		wiki.close()
	_back.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _pauses():
		session.time_control.paused = _was_paused
		session.apply_time_control()
	toggled.emit(false)


## The Options screen in place of the menu's buttons; Back returns to them.
func open_options() -> void:
	if not is_open():
		return
	_panel().visible = false
	options.open()


## The wiki in place of the menu's buttons; Close or Esc returns to them.
func open_wiki() -> void:
	if not is_open():
		return
	_panel().visible = false
	wiki.open()


func _panel() -> Control:
	return _back.get_node("Panel")


## Saves now (server with a save). Returns the line it shows.
func save() -> String:
	var why := save_refusal()
	if why != "":
		_status.text = why
		return why
	var msg := session.save_world()
	var ok := msg.begins_with("Saved ")
	_status.text = status_text() if ok else msg
	if ok:
		_status.add_theme_color_override("font_color", MenuKit.DIM)
	else:
		_status.add_theme_color_override("font_color", MenuKit.WARN)
	return _status.text


## A server saves, then the game goes back to the start menu.
func to_main_menu() -> void:
	_save_on_the_way_out()
	if leave_action.is_valid():
		leave_action.call()


## A server saves, then the game quits.
func quit_game() -> void:
	_save_on_the_way_out()
	quit_action.call()


## Why Save is greyed ("" when it is not).
func save_refusal() -> String:
	if session == null:
		return "No game"
	if not session.is_server():
		return "Only the host saves a shared game"
	if session.world_save == null:
		return "This game is not saved (started without a save)"
	return ""


## When the game was last saved, and what leaving does to others.
func status_text() -> String:
	if session == null:
		return ""
	var lines: PackedStringArray = []
	if save_refusal() == "":
		lines.append(saved_ago(session.last_saved_msec, Time.get_ticks_msec()))
	var others := _others()
	if session.is_server() and others > 0:
		lines.append("Leaving ends the game for the %d other player%s." % [others, "" if others == 1 else "s"])
	return "\n".join(lines)


## "Saved just now", "Last saved 3 min ago", "Not saved since the game started".
static func saved_ago(saved_msec: int, now_msec: int) -> String:
	if saved_msec < 0:
		return "Not saved since the game started"
	var seconds := (now_msec - saved_msec) / 1000
	if seconds < 30:
		return "Saved just now"
	if seconds < 90:
		return "Last saved a minute ago"
	return "Last saved %d min ago" % roundi(seconds / 60.0)


func _unhandled_input(event: InputEvent) -> void:
	if not is_open() or options.is_open() or wiki.is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		close()
	# Nothing else reaches the game while the menu is open.
	if not event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()


func _save_on_the_way_out() -> void:
	if save_refusal() == "":
		session.save_world()


## Singleplayer pauses while the menu is open.
func _pauses() -> bool:
	return session != null and session.can_control_time()


func _others() -> int:
	if session == null or not session.is_server():
		return 0
	var n := session.players.size()
	if session.config.has_local_player():
		n -= 1
	return maxi(n, 0)
