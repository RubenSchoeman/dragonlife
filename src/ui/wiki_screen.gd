class_name WikiScreen
extends CanvasLayer
## The player wiki in the game (Wiki in the pause menu): the pages of
## docs/wiki/ drawn from their Markdown. Left: a search box and the contents
## (as the wiki's home page groups them), or the search results while there
## is a search. Right: the page; its links open other pages or jump to a
## heading. Back returns to the page before, Home to the wiki's home page;
## Esc or Close closes it. While open it swallows the game's keys.
## See docs/design/menus.md, "Wiki".

signal closed

const MARGIN := 48.0
const SIDE_WIDTH := 270.0
const FONT_SIZE := 16

## The dimmed or dark screen behind the panel.
var backdrop_color := Color(0, 0, 0, 0.45)
var pages: WikiPages

var _back: ColorRect
var _page: RichTextLabel
var _search: LineEdit
var _list: VBoxContainer
var _title: Label
var _back_button: Button
var _file := ""
var _history: Array = []  # [file, scroll] before each jump


func _init(p_layer: int = 9, p_pages: WikiPages = null) -> void:
	layer = p_layer
	pages = p_pages if p_pages != null else WikiPages.new()
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_back = ColorRect.new()
	_back.name = "Back"
	_back.color = backdrop_color
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.visible = false
	add_child(_back)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = MARGIN
	panel.offset_top = MARGIN * 0.6
	panel.offset_right = -MARGIN
	panel.offset_bottom = -MARGIN * 0.6
	panel.add_theme_stylebox_override("panel", MenuKit.box(MenuKit.PANEL, 18.0, 10.0))
	_back.add_child(panel)
	var col := VBoxContainer.new()
	col.name = "Box"
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)

	var top := HBoxContainer.new()
	top.name = "Top"
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)
	var heading := MenuKit.label("Wiki", 24, MenuKit.TEXT)
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(heading)
	_title = MenuKit.label("", 16, MenuKit.DIM)
	_title.name = "PageTitle"
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_title)
	_back_button = MenuKit.button("Back", "BackButton", go_back)
	_back_button.custom_minimum_size.x = 90.0
	top.add_child(_back_button)
	var home := MenuKit.button("Home", "HomeButton", func() -> void: show_page(WikiPages.HOME))
	home.custom_minimum_size.x = 90.0
	top.add_child(home)
	var close_button := MenuKit.button("Close", "CloseButton", close)
	close_button.custom_minimum_size.x = 90.0
	top.add_child(close_button)

	var body := HBoxContainer.new()
	body.name = "Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	col.add_child(body)
	var side := VBoxContainer.new()
	side.name = "Side"
	side.custom_minimum_size = Vector2(SIDE_WIDTH, 0.0)
	side.add_theme_constant_override("separation", 8)
	body.add_child(side)
	_search = MenuKit.line_edit("Search", "", "Search the wiki")
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t: String) -> void: _fill_list())
	_search.text_submitted.connect(func(_t: String) -> void: _open_first_result())
	side.add_child(_search)
	var scroll := ScrollContainer.new()
	scroll.name = "ListScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)

	_page = RichTextLabel.new()
	_page.name = "Page"
	_page.bbcode_enabled = true
	_page.scroll_active = true
	_page.selection_enabled = true
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_page.focus_mode = Control.FOCUS_CLICK
	for key in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size"]:
		_page.add_theme_font_size_override(key, FONT_SIZE)
	_page.add_theme_font_size_override("mono_font_size", FONT_SIZE - 1)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Consolas", "Liberation Mono", "monospace"])
	_page.add_theme_font_override("mono_font", mono)
	_page.add_theme_color_override("default_color", MenuKit.TEXT)
	_page.add_theme_constant_override("line_separation", 3)
	_page.add_theme_constant_override("table_h_separation", 0)
	_page.add_theme_constant_override("table_v_separation", 0)
	_page.meta_clicked.connect(func(meta: Variant) -> void: follow(str(meta)))
	body.add_child(_page)
	_fill_list()


func is_open() -> bool:
	return _back != null and _back.visible


## Opens at a page (the home page by default), optionally at a heading.
func open(file: String = WikiPages.HOME, anchor: String = "") -> void:
	_back.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_history.clear()
	if _file == "" or file != WikiPages.HOME or anchor != "":
		show_page(file, anchor, false)
	_update_back()


func close() -> void:
	if not is_open():
		return
	_back.visible = false
	closed.emit()


## The page shown ("" before any).
func current_page() -> String:
	return _file


## Shows a page, at the heading with that anchor if given. The page shown
## before goes on the Back list (unless `remember` is false). False when
## there is no such page.
func show_page(file: String, anchor: String = "", remember: bool = true) -> bool:
	if not pages.exists(file):
		return false
	if remember and _file != "":
		_history.append([_file, _page.get_v_scroll_bar().value])
	if file != _file:
		_file = file
		_page.text = WikiMarkdown.to_bbcode(pages.text(file))
		_title.text = "" if file == WikiPages.HOME else pages.title(file)
		_mark_current()
	_page.scroll_to_line(0)
	if anchor != "":
		scroll_to_anchor(anchor)
	_update_back()
	return true


## Follows a link from the page shown. False when it leads nowhere in the wiki.
func follow(target: String) -> bool:
	var to: Array = WikiPages.resolve(_file, target)
	if to[0] == "":
		return false
	return show_page(to[0], to[1])


## Back to the page (and place) shown before the last jump.
func go_back() -> void:
	if _history.is_empty():
		return
	var last: Array = _history.pop_back()
	show_page(last[0], "", false)
	_page.get_v_scroll_bar().value = last[1]
	_update_back()


func can_go_back() -> bool:
	return not _history.is_empty()


## Scrolls to the heading with that anchor. False when the page has none.
func scroll_to_anchor(anchor: String) -> bool:
	for h in WikiMarkdown.headings(pages.text(_file)):
		if h["slug"] == anchor:
			return scroll_to_text(h["text"], true)
	return false


## Scrolls so the first place showing `text` is at the top (at the start of
## a line when `line_start`). False when the page does not show it.
func scroll_to_text(text: String, line_start: bool = false) -> bool:
	var shown := _page.get_parsed_text()
	var low := shown.to_lower()
	var q := text.to_lower()
	var at := low.find(q)
	while line_start and at > 0 and shown[at - 1] != "\n":
		at = low.find(q, at + 1)
	if at < 0:
		return false
	_page.scroll_to_line(_page.get_character_line(at))
	return true


## The text of the page as shown (no markup).
func shown_text() -> String:
	return _page.get_parsed_text()


## Types a search; the list shows the matching pages.
func search(query: String) -> void:
	_search.text = query
	_fill_list()


## The pages the list offers now, in order.
func listed_pages() -> PackedStringArray:
	var out: PackedStringArray = []
	for c in _list.get_children():
		if c is Button and not c.is_queued_for_deletion():
			out.append(c.get_meta("file"))
	return out


func _fill_list() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var q := _search.text.strip_edges()
	if q.length() >= 2:
		var found := pages.search(q)
		if found.is_empty():
			_list.add_child(MenuKit.label("Nothing found", 14, MenuKit.DIM))
		for r in found:
			_list.add_child(_page_button(r["file"], r["title"], q))
			var s := MenuKit.label(r["snippet"], 12, MenuKit.DIM)
			s.custom_minimum_size.x = SIDE_WIDTH - 20.0
			_list.add_child(s)
	else:
		for sec in pages.sections():
			if sec["title"] != "":
				var l := MenuKit.label(sec["title"], 13, MenuKit.ACCENT)
				_list.add_child(l)
			for f: String in sec["pages"]:
				_list.add_child(_page_button(f, "Home" if f == WikiPages.HOME else pages.title(f), ""))
	_mark_current()


func _page_button(file: String, text: String, query: String) -> Button:
	var b := MenuKit.button(text, "Page_" + file.get_basename(), func() -> void:
		if show_page(file) and query != "":
			scroll_to_text(query))
	b.set_meta("file", file)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0.0, 30.0)
	b.add_theme_font_size_override("font_size", 14)
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return b


func _open_first_result() -> void:
	var listed := listed_pages()
	if not listed.is_empty():
		show_page(listed[0])
		scroll_to_text(_search.text.strip_edges())


func _mark_current() -> void:
	if _list == null:
		return
	for c in _list.get_children():
		if c is Button:
			var on: bool = c.get_meta("file") == _file
			c.add_theme_color_override("font_color", MenuKit.ACCENT if on else MenuKit.TEXT)


func _update_back() -> void:
	if _back_button != null:
		_back_button.disabled = _history.is_empty()


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		close()
	# Nothing else reaches the game while the wiki is open.
	if not event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()
