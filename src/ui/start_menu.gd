class_name StartMenu
extends CanvasLayer
## The start menu shown when the game is launched without game arguments:
## New game (world name, seed, your name, dragon type, start as, mode,
## difficulty), Load game (the saves, with Play and Delete), Quit. Builds a
## NetConfig (GameSetup, SaveCatalog) and hands it to Main through
## `start_requested`. See docs/design/menus.md.

signal start_requested(config: NetConfig)

const WIDTH := 560.0
const PAGES: Array[String] = ["Main", "NewGame", "Load", "Confirm"]

## Where the saves are listed from (tests may point elsewhere).
var saves_root := WorldSave.SAVES_DIR
## A message for the main page (why the last game ended or failed).
var message := ""

var _backdrop: ColorRect
var _pages := {}
var _load_button: Button
var _message: Label
var _world_name: LineEdit
var _seed: LineEdit
var _player_name: LineEdit
var _dragon: OptionButton
var _start: OptionButton
var _mode: OptionButton
var _difficulty: OptionButton
var _new_problem: Label
var _save_rows: VBoxContainer
var _load_note: Label
var _confirm_text: Label
## The save the Confirm page asks about.
var _to_delete := ""
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()


func _ready() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.color = MenuKit.BACKDROP
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_backdrop)
	_build_main()
	_build_new_game()
	_build_load()
	_build_confirm()
	show_page("Main")


func _build_main() -> void:
	var col := MenuKit.panel(self, "Main", WIDTH)
	var title := MenuKit.label("DragonLife", 40, MenuKit.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var sub := MenuKit.label("Hatch, grow, hunt, nest, raise a line.", 15, MenuKit.DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	col.add_child(MenuKit.button("New game", "NewGameButton", func() -> void: open_new_game()))
	_load_button = MenuKit.button("Load game", "LoadButton", func() -> void: open_load())
	col.add_child(_load_button)
	col.add_child(MenuKit.button("Quit", "QuitButton", func() -> void: get_tree().quit()))
	_message = MenuKit.label("", 14, MenuKit.WARN)
	_message.name = "Message"
	col.add_child(_message)
	_pages["Main"] = col.get_parent()


func _build_new_game() -> void:
	var col := MenuKit.panel(self, "NewGame", WIDTH)
	col.add_child(MenuKit.label("New game", 26, MenuKit.TEXT))
	_world_name = MenuKit.line_edit("WorldName", "World")
	MenuKit.field(col, "World name", _world_name)
	_seed = MenuKit.line_edit("Seed", "", "random")
	_seed.tooltip_text = "Empty for a random world. The same seed always makes the same world."
	MenuKit.field(col, "Seed", _seed)
	_player_name = MenuKit.line_edit("PlayerName", "Dragon")
	_player_name.max_length = GameSetup.MAX_PLAYER_NAME
	MenuKit.field(col, "Your name", _player_name)
	var species := []
	for def: DragonDef in ContentRegistry.all("dragons"):
		species.append([def.display_name if not def.display_name.is_empty() else String(def.id).capitalize(), def.id])
	_dragon = MenuKit.choice("Dragon", species)
	MenuKit.field(col, "Dragon", _dragon)
	_start = MenuKit.choice("StartAs", [["Egg (the whole life)", &"egg"], ["Adult", &"adult"]])
	MenuKit.field(col, "Start as", _start)
	_mode = MenuKit.choice("Mode", [["Survival", false], ["Creative (no hunger, no harm)", true]])
	MenuKit.field(col, "Mode", _mode)
	var levels := []
	for p: String in WorldSettings.PRESETS:
		levels.append([p.capitalize(), p])
	_difficulty = MenuKit.choice("Difficulty", levels)
	MenuKit.select_value(_difficulty, "normal")
	MenuKit.field(col, "Difficulty", _difficulty)
	_new_problem = MenuKit.label("", 14, MenuKit.WARN)
	_new_problem.name = "Problem"
	col.add_child(_new_problem)
	MenuKit.buttons(col, "Buttons", [
		MenuKit.button("Back", "BackButton", func() -> void: show_page("Main")),
		MenuKit.button("Start", "StartButton", func() -> void: start_new_game()),
	])
	_pages["NewGame"] = col.get_parent()


func _build_load() -> void:
	var col := MenuKit.panel(self, "Load", WIDTH)
	col.add_child(MenuKit.label("Load game", 26, MenuKit.TEXT))
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0.0, 320.0)
	col.add_child(scroll)
	_save_rows = VBoxContainer.new()
	_save_rows.name = "Rows"
	_save_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_save_rows)
	_load_note = MenuKit.label("", 14, MenuKit.WARN)
	_load_note.name = "Note"
	col.add_child(_load_note)
	MenuKit.buttons(col, "Buttons", [MenuKit.button("Back", "BackButton", func() -> void: show_page("Main"))])
	_pages["Load"] = col.get_parent()


func _build_confirm() -> void:
	var col := MenuKit.panel(self, "Confirm", 460.0)
	_confirm_text = MenuKit.label("", 17, MenuKit.TEXT)
	_confirm_text.name = "Question"
	col.add_child(_confirm_text)
	MenuKit.buttons(col, "Buttons", [
		MenuKit.button("Cancel", "CancelButton", func() -> void: open_load()),
		MenuKit.button("Delete", "DeleteButton", func() -> void: confirm_delete()),
	])
	_pages["Confirm"] = col.get_parent()


func show_page(page: String) -> void:
	for p: String in _pages:
		(_pages[p] as Control).visible = p == page
	if page == "Main":
		_load_button.disabled = SaveCatalog.names(saves_root).is_empty()
		_message.text = message
		_message.visible = not message.is_empty()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func page() -> String:
	for p: String in _pages:
		if (_pages[p] as Control).visible:
			return p
	return ""


func open_new_game() -> void:
	_new_problem.text = ""
	_world_name.text = SaveCatalog.unique_name("World", SaveCatalog.names(saves_root))
	show_page("NewGame")


## The New game page's choices.
func setup() -> GameSetup:
	var g := GameSetup.new()
	g.world_name = _world_name.text
	g.seed_text = _seed.text
	g.player_name = _player_name.text
	g.dragon_type = MenuKit.value_of(_dragon)
	g.start_stage = MenuKit.value_of(_start)
	g.creative = MenuKit.value_of(_mode)
	g.difficulty = MenuKit.value_of(_difficulty)
	return g


## Fills the New game page (scenarios; the same controls a player uses).
func fill(g: GameSetup) -> void:
	_new_problem.text = ""
	_world_name.text = g.world_name
	_seed.text = g.seed_text
	_player_name.text = g.player_name
	MenuKit.select_value(_dragon, g.dragon_type)
	MenuKit.select_value(_start, g.start_stage)
	MenuKit.select_value(_mode, g.creative)
	MenuKit.select_value(_difficulty, g.difficulty)


func start_new_game() -> void:
	var g := setup()
	var why := g.problem()
	_new_problem.text = why
	if not why.is_empty():
		return
	start_requested.emit(g.to_config(SaveCatalog.names(saves_root), _rng.randi()))


func open_load() -> void:
	for child in _save_rows.get_children():
		_save_rows.remove_child(child)
		child.queue_free()
	var list := SaveCatalog.list(saves_root)
	for s in list:
		_save_rows.add_child(_save_row(s))
	_load_note.text = "No saved worlds." if list.is_empty() else ""
	show_page("Load")


## The save rows' names, top first (scenarios).
func listed_saves() -> PackedStringArray:
	var out := PackedStringArray()
	for row in _save_rows.get_children():
		if not row.is_queued_for_deletion():
			out.append(row.get_meta("save"))
	return out


func _save_row(s: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.name = "Save_%s" % (s["name"] as String).validate_node_name()
	row.set_meta("save", s["name"])
	row.add_theme_stylebox_override("panel", MenuKit.box(Color(1, 1, 1, 0.05), 10.0))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	row.add_child(line)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	text.add_child(MenuKit.label(s["name"], 17, MenuKit.TEXT))
	var damaged := not (s["error"] as String).is_empty()
	text.add_child(MenuKit.label(SaveCatalog.describe(s), 13, MenuKit.WARN if damaged else MenuKit.DIM))
	var at := SaveCatalog.when(s)
	if not at.is_empty():
		text.add_child(MenuKit.label("Saved %s" % at, 12, MenuKit.DIM))
	if not damaged:
		var play := MenuKit.button("Play", "PlayButton", func() -> void: load_save(s["name"]))
		play.custom_minimum_size = Vector2(80.0, 36.0)
		line.add_child(play)
	var del := MenuKit.button("Delete", "DeleteButton", func() -> void: ask_delete(s["name"]))
	del.custom_minimum_size = Vector2(80.0, 36.0)
	line.add_child(del)
	return row


func load_save(save_name: String) -> void:
	var s := SaveCatalog.summary(saves_root.path_join(save_name))
	if not (s["error"] as String).is_empty():
		_load_note.text = "%s cannot be loaded: %s" % [save_name, s["error"]]
		return
	start_requested.emit(SaveCatalog.config_for(s))


func ask_delete(save_name: String) -> void:
	_to_delete = save_name
	_confirm_text.text = "Delete %s? This cannot be undone." % save_name
	show_page("Confirm")


func confirm_delete() -> void:
	var err := SaveCatalog.delete(_to_delete, saves_root)
	open_load()
	if err != OK:
		_load_note.text = "Could not delete %s (error %d)" % [_to_delete, err]
	elif listed_saves().is_empty():
		show_page("Main")
