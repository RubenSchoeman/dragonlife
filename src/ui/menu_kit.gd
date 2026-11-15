class_name MenuKit
extends RefCounted
## Shared look of the menus (start, pause, options): colours, a panel, labels,
## buttons and form rows built in code. See docs/design/menus.md.

const BACKDROP := Color(0.04, 0.05, 0.07, 1.0)
const PANEL := Color(0.08, 0.09, 0.12, 0.94)
const TEXT := Color(1.0, 1.0, 1.0, 0.92)
const DIM := Color(1.0, 1.0, 1.0, 0.55)
const ACCENT := Color(0.95, 0.55, 0.2)
const WARN := Color(1.0, 0.7, 0.45, 0.95)
const BUTTON := Color(1.0, 1.0, 1.0, 0.08)
const BUTTON_HOVER := Color(1.0, 1.0, 1.0, 0.16)
const BUTTON_DOWN := Color(0.95, 0.55, 0.2, 0.6)
const LABEL_WIDTH := 150.0


static func box(color: Color, margin: float = 0.0, radius: float = 6.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(int(radius))
	b.set_content_margin_all(margin)
	return b


## A centred panel with a column inside; returns the column.
static func panel(parent: Node, panel_name: String, width: float) -> VBoxContainer:
	var p := PanelContainer.new()
	p.name = panel_name
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(width, 0.0)
	p.add_theme_stylebox_override("panel", box(PANEL, 22.0, 10.0))
	parent.add_child(p)
	var col := VBoxContainer.new()
	col.name = "Box"
	col.add_theme_constant_override("separation", 10)
	p.add_child(col)
	return col


static func label(text: String, font_size: int = 15, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func button(text: String, button_name: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.name = button_name
	b.text = text
	b.custom_minimum_size = Vector2(0.0, 36.0)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_stylebox_override("normal", box(BUTTON, 8.0))
	b.add_theme_stylebox_override("hover", box(BUTTON_HOVER, 8.0))
	b.add_theme_stylebox_override("pressed", box(BUTTON_DOWN, 8.0))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), 8.0))
	b.add_theme_stylebox_override("disabled", box(Color(1, 1, 1, 0.03), 8.0))
	b.pressed.connect(on_press)
	return b


## A row "Label  [control]" for a form; returns the row.
static func field(parent: Node, text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = control.name + "Row"
	row.add_theme_constant_override("separation", 12)
	var l := label(text, 15, TEXT)
	l.custom_minimum_size = Vector2(LABEL_WIDTH, 0.0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	parent.add_child(row)
	return row


static func line_edit(edit_name: String, text: String, placeholder: String = "") -> LineEdit:
	var e := LineEdit.new()
	e.name = edit_name
	e.text = text
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(0.0, 32.0)
	return e


## A drop-down of (text, value) pairs; the value is the item's metadata.
static func choice(choice_name: String, items: Array) -> OptionButton:
	var o := OptionButton.new()
	o.name = choice_name
	o.custom_minimum_size = Vector2(0.0, 32.0)
	for i in items.size():
		o.add_item(str(items[i][0]), i)
		o.set_item_metadata(i, items[i][1])
	return o


## Selects the item whose value is `value`; false when there is none.
static func select_value(o: OptionButton, value: Variant) -> bool:
	for i in o.item_count:
		if o.get_item_metadata(i) == value:
			o.select(i)
			return true
	return false


static func value_of(o: OptionButton) -> Variant:
	return o.get_item_metadata(o.selected) if o.selected >= 0 else null


## A row of buttons, right-aligned, expanding evenly.
static func buttons(parent: Node, row_name: String, list: Array[Button]) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	row.add_theme_constant_override("separation", 10)
	for b in list:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	parent.add_child(row)
	return row
