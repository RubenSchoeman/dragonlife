class_name RadialMenu
extends CanvasLayer
## The call wheel: the radial menu of emotes (T opens and closes it for the
## dragon targeted; Targeting keeps its state).
## While it is open the captured mouse moves a virtual cursor instead of
## the camera; the sector it points at is lit and is what the
## bite button sends (the centre sends nothing); the keys stand under it. Drawn in code. Only with a screen.
## See docs/design/kin.md, "Task c2 — plan".

const RADIUS := 130.0
const INNER := 38.0
const BACK := Color(0.05, 0.06, 0.08, 0.55)
const LIT := Color(0.55, 0.78, 1.0, 0.55)
const EDGE := Color(1.0, 1.0, 1.0, 0.25)
const TEXT := Color(1.0, 1.0, 1.0, 0.92)

var targeting: Targeting
var _canvas: Control


func _init(p_targeting: Targeting = null) -> void:
	targeting = p_targeting
	name = "RadialMenu"
	layer = 6


func _ready() -> void:
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_menu)
	add_child(_canvas)


func _process(_delta: float) -> void:
	_canvas.visible = targeting.menu_open
	if targeting.menu_open:
		_canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if targeting.menu_open and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		targeting.move_cursor((event as InputEventMouseMotion).relative)
		get_viewport().set_input_as_handled()


func _draw_menu() -> void:
	var items := targeting.menu_items
	if items.is_empty():
		return
	var font := ThemeDB.fallback_font
	var c := _canvas.size * 0.5
	var n := items.size()
	var lit := EmoteRules.sector(targeting.menu_cursor, n)
	var width := TAU / n
	for i in n:
		# Sector i is centred on straight up, then clockwise (EmoteRules.sector).
		var mid := -PI * 0.5 + width * i
		var pts := PackedVector2Array()
		var steps := maxi(4, int(24.0 / n) + 2)
		var a0 := mid - width * 0.5
		if n == 1:
			a0 = mid - PI
		for k in steps + 1:
			var a := a0 + (width if n > 1 else TAU) * k / steps
			pts.append(c + Vector2(cos(a), sin(a)) * RADIUS)
		for k in range(steps, -1, -1):
			var a := a0 + (width if n > 1 else TAU) * k / steps
			pts.append(c + Vector2(cos(a), sin(a)) * INNER)
		_canvas.draw_colored_polygon(pts, LIT if i == lit else BACK)
		_canvas.draw_polyline(pts, EDGE, 1.0, true)
		var at := c + EmoteRules.sector_dir(i, n) * (INNER + RADIUS) * 0.5 if n > 1 else c + Vector2(0.0, -(INNER + RADIUS) * 0.5)
		var text := EmoteRules.label(items[i])
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		_canvas.draw_string(font, at + Vector2(-w * 0.5, 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT)
	var name_text := targeting.target_name()
	var nw := font.get_string_size(name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	_canvas.draw_string(font, c + Vector2(-nw * 0.5, -RADIUS - 12.0), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TEXT)
	var hint := "[%s] Send   [%s] Close" % [InputDefaults.key_name("bite"), InputDefaults.key_name("call_wheel")]
	var hw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	_canvas.draw_string(font, c + Vector2(-hw * 0.5, RADIUS + 22.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT)
	_canvas.draw_circle(c + targeting.menu_cursor, 4.0, TEXT)
