class_name UpgradeScreen
extends CanvasLayer
## The upgrade screen (action `upgrades`, default U): level, XP bar, points
## to spend and one row per upgrade in content (name, description, rank
## pips, cost, "now -> next" of the number it changes, a buy button greyed
## with the reason when it cannot be bought). Buying goes through
## Session.ask_upgrade (the server decides). The mouse is freed while it
## is open; the game does not pause. See docs/design/levelling.md.

const BACK := Color(0.05, 0.06, 0.08, 0.88)
const ROW_BACK := Color(1.0, 1.0, 1.0, 0.05)
const TEXT := Color(1.0, 1.0, 1.0, 0.92)
const DIM := Color(1.0, 1.0, 1.0, 0.55)
const REFUSED := Color(1.0, 0.7, 0.45, 0.85)
const XP_COLOR := Color(0.55, 0.9, 0.45)
const PIP_ON := "●"
const PIP_OFF := "○"
## Pip colours by tier (UpgradeRules.pips): green, orange, then one of its
## own for each of the 20 tiers (more tiers start the list again).
const TIER_COLORS: Array[Color] = [
	Color(0.55, 0.9, 0.45), Color(1.0, 0.6, 0.2), Color(0.95, 0.3, 0.3), Color(0.75, 0.45, 1.0),
	Color(0.35, 0.65, 1.0), Color(0.3, 0.95, 0.95), Color(1.0, 0.88, 0.3), Color(1.0, 0.5, 0.8),
	Color(0.95, 0.95, 0.95), Color(0.65, 0.42, 0.25), Color(0.2, 0.6, 0.3), Color(0.75, 0.35, 0.1),
	Color(0.6, 0.1, 0.15), Color(0.45, 0.2, 0.7), Color(0.15, 0.3, 0.75), Color(0.1, 0.55, 0.6),
	Color(0.8, 0.65, 0.1), Color(0.75, 0.2, 0.55), Color(0.6, 0.62, 0.68), Color(0.1, 0.1, 0.12)]
const WIDTH := 620.0
## Height of everything on the panel but the rows, and a margin.
const ROOM_OUTSIDE_ROWS := 230.0

var session: Session
## Called with true when it opens and false when it closes.
signal toggled(open: bool)

var _panel: PanelContainer
var _level: Label
var _bar: ProgressBar
var _points: Label
var _status: Label
var _scroll: ScrollContainer
## One per upgrade: {"id", "name", "desc", "why", "pips", "value", "cost", "buy"}.
var _rows: Array[Dictionary] = []


func _init(p_session: Session = null) -> void:
	session = p_session
	layer = 7
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.custom_minimum_size = Vector2(WIDTH, 0.0)
	_panel.add_theme_stylebox_override("panel", _box(BACK, 14.0))
	_panel.visible = false
	add_child(_panel)

	var box := VBoxContainer.new()
	box.name = "Box"
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)

	var title := _label("Upgrades", 22, TEXT)
	box.add_child(title)
	_level = _label("", 15, TEXT)
	_level.name = "Level"
	box.add_child(_level)
	_bar = ProgressBar.new()
	_bar.name = "XpBar"
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0.0, 8.0)
	_bar.max_value = 1.0
	_bar.add_theme_stylebox_override("background", _box(Color(0, 0, 0, 0.5), 0.0))
	_bar.add_theme_stylebox_override("fill", _box(XP_COLOR, 0.0))
	box.add_child(_bar)
	_points = _label("", 16, XP_COLOR)
	_points.name = "Points"
	box.add_child(_points)

	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	_scroll.add_child(rows)
	for u in UpgradeRules.all():
		rows.add_child(_make_row(u))

	_status = _label("", 14, TEXT)
	_status.name = "Status"
	box.add_child(_status)
	box.add_child(_label("%s or Esc to close" % InputDefaults.key_name("upgrades"), 12, DIM))


func is_open() -> bool:
	return _panel != null and _panel.visible


func open() -> void:
	if is_open():
		return
	_status.text = ""
	_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()
	toggled.emit(true)


func close() -> void:
	if not is_open():
		return
	_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	toggled.emit(false)


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func _process(_delta: float) -> void:
	if is_open():
		refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("upgrades"):
		toggle()
	elif is_open() and event.is_action_pressed("ui_cancel"):
		close()
	else:
		return
	get_viewport().set_input_as_handled()


## Shows the local dragon's level, points and each upgrade's row as they
## are; a human's level alone (humans have no upgrades).
func refresh() -> void:
	var body := session.local_body if session != null else null
	if body == null:
		return
	var xp := body.experience.xp
	var level := LevelRules.level_for(xp)
	if level >= LevelRules.def().max_level:
		_level.text = "Level %d (max): %.0f XP" % [level, xp]
	else:
		_level.text = "Level %d: %.0f XP, %.0f to level %d" % [level, xp, LevelRules.xp_for_level(level + 1) - xp, level + 1]
	_bar.value = LevelRules.progress(xp)
	var d := body as Dragon
	_scroll.visible = d != null
	if d == null:
		_points.text = "Humans have no upgrades"
		return
	var ranks := d.experience.upgrades
	var left := UpgradeRules.points_left(xp, ranks)
	_points.text = "%d upgrade point%s to spend" % [left, "" if left == 1 else "s"]
	var has_ability := d.species.ability != &""
	for row in _rows:
		var u := UpgradeRules.by_id(row["id"])
		var rank := int(ranks.get(String(u.id), 0))
		var pips := row["pips"] as RichTextLabel
		var text := pips_bbcode(UpgradeRules.pips(u, rank))
		if pips.text != text:
			pips.text = text
		pips.tooltip_text = "Rank %d of %d (tier %d)" % [rank, UpgradeRules.rank_cap(u), tier_of(u, rank) + 1]
		var p := UpgradeRules.preview(u, d.species, d.stage, ranks)
		var value := row["value"] as Label
		if rank >= UpgradeRules.rank_cap(u):
			value.text = "%s %s" % [p[0], _num(p[1])]
		else:
			value.text = "%s %s" % [p[0], now_next(p[1], p[2])]
		if u.size != 0.0:
			# Tough hide grows the body too.
			var lv := LevelRules.def()
			var now := 1.0 + u.size * UpgradeRules.weight(u, rank, lv)
			var next := 1.0 + u.size * UpgradeRules.weight(u, mini(rank + 1, UpgradeRules.rank_cap(u, lv)), lv)
			value.text += "   Size ×%.2f" % now if rank >= UpgradeRules.rank_cap(u, lv) else "   Size ×" + now_next(now, next).replace("→ ", "→ ×")
		var why := UpgradeRules.refusal(u, xp, ranks, has_ability)
		var buy := row["buy"] as Button
		buy.disabled = why != "" or d.vitals.dead
		buy.tooltip_text = why
		# Under the row only what is about this upgrade; being short of
		# points is said by the points line (and the button's tooltip).
		var why_label := row["why"] as Label
		why_label.text = "Dead dragons buy nothing" if d.vitals.dead else UpgradeRules.blocked(u, xp, ranks, has_ability)
		why_label.visible = why_label.text != ""
	_fit_rows()


## The rows' box is as tall as the rows, but leaves room for the rest of
## the panel on a small screen (more upgrades scroll).
func _fit_rows() -> void:
	var rows := _scroll.get_child(0) as Control
	var room := get_viewport().get_visible_rect().size.y - ROOM_OUTSIDE_ROWS
	_scroll.custom_minimum_size.y = clampf(rows.get_combined_minimum_size().y, 80.0, maxf(room, 80.0))


## The row of `id` (for tests), or {}.
func row_of(id: StringName) -> Dictionary:
	for row in _rows:
		if row["id"] == id:
			return row
	return {}


func _on_buy(id: StringName) -> void:
	var said := session.ask_upgrade(id)
	_status.text = said if said != "" else "Asked the server…"
	refresh()


func _make_row(u: UpgradeDef) -> Control:
	var back := PanelContainer.new()
	back.name = String(u.id)
	back.add_theme_stylebox_override("panel", _box(ROW_BACK, 8.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	back.add_child(row)

	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 1)
	row.add_child(text)
	var name_label := _label(u.display_name, 16, TEXT)
	text.add_child(name_label)
	var desc := _label(u.description, 12, DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(desc)
	var value := _label("", 13, TEXT)
	text.add_child(value)
	var why := _label("", 12, REFUSED)
	why.visible = false
	text.add_child(why)

	var pips := RichTextLabel.new()
	pips.name = "Pips"
	pips.bbcode_enabled = true
	pips.fit_content = true
	pips.scroll_active = false
	pips.autowrap_mode = TextServer.AUTOWRAP_OFF
	pips.custom_minimum_size = Vector2(16.0 * u.max_rank + 8.0, 0.0)
	pips.add_theme_font_size_override("normal_font_size", 16)
	pips.mouse_filter = Control.MOUSE_FILTER_PASS
	pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pips)
	var cost := _label("%d pt" % u.cost, 13, DIM)
	cost.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cost)
	var buy := Button.new()
	buy.name = "Buy"
	buy.text = "Buy"
	buy.focus_mode = Control.FOCUS_NONE
	buy.custom_minimum_size = Vector2(64.0, 30.0)
	buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	buy.pressed.connect(_on_buy.bind(u.id))
	row.add_child(buy)

	_rows.append({"id": u.id, "name": name_label, "desc": desc, "value": value, "why": why, "pips": pips, "cost": cost, "buy": buy})
	return back


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _box(color: Color, pad: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(6)
	b.content_margin_left = pad
	b.content_margin_right = pad
	b.content_margin_top = pad * 0.6
	b.content_margin_bottom = pad * 0.6
	return b


## The tier (0 = the first) of `u`'s last bought rank (0 with none).
static func tier_of(u: UpgradeDef, rank: int) -> int:
	return maxi(rank - 1, 0) / maxi(u.max_rank, 1)


## The colour of tier `tier` (0 = the first).
static func tier_color(tier: int) -> Color:
	return TIER_COLORS[posmod(tier, TIER_COLORS.size())]


## BBCode for pips of these tiers (-1 = unlit).
static func pips_bbcode(tiers: Array[int]) -> String:
	var out := ""
	for t in tiers:
		if t < 0:
			out += "[color=#%s]%s[/color]" % [DIM.to_html(), PIP_OFF]
		else:
			out += "[color=#%s]%s[/color]" % [tier_color(t).to_html(), PIP_ON]
	return out


## "now → next", with as many decimals as it takes to show they differ
## (late tiers change a number only a little).
static func now_next(now: float, next: float) -> String:
	var a := _num(now)
	var b := _num(next)
	var decimals := 3
	while a == b and not is_equal_approx(now, next) and decimals <= 5:
		a = String.num(now, decimals)
		b = String.num(next, decimals)
		decimals += 1
	return "%s → %s" % [a, b]


static func _num(v: float) -> String:
	if absf(v) >= 100.0:
		return "%.0f" % v
	if absf(v) >= 10.0:
		return "%.1f" % v
	return "%.2f" % v
