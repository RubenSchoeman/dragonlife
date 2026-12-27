class_name HudStyle
extends RefCounted
## The HUD's medieval look (owner request 2026-12-27), drawn in code: dark
## oak panels in iron and brass frames with rivets, bevelled slots, framed
## bars with a highlight band, parchment key plaques with ink lettering and
## a serif font. Only drawing helpers; Hud decides what goes where.
## See docs/design/rpg_hud.md, "Medieval style".

const WOOD := Color(0.17, 0.11, 0.065, 0.88)
const WOOD_DARK := Color(0.09, 0.055, 0.03, 0.92)
const IRON := Color(0.08, 0.07, 0.06, 0.95)
const BRASS := Color(0.78, 0.6, 0.3, 0.95)
const BRASS_DIM := Color(0.5, 0.38, 0.2, 0.9)
const BRASS_LIT := Color(1.0, 0.82, 0.42, 1.0)
const PARCHMENT := Color(0.9, 0.82, 0.62, 0.95)
const PARCHMENT_EDGE := Color(0.55, 0.42, 0.25, 0.95)
const INK := Color(0.2, 0.12, 0.06, 1.0)
const TEXT := Color(0.96, 0.9, 0.74, 0.95)
const TEXT_DIM := Color(0.96, 0.9, 0.74, 0.4)
## Serif faces tried in turn (whichever the system has), then Godot's own.
const SERIF_FACES := ["Cinzel", "Garamond", "EB Garamond", "Georgia", "Book Antiqua", "Palatino Linotype",
		"DejaVu Serif", "Liberation Serif", "Times New Roman", "serif"]

static var _font: Font


## The HUD font: a system serif face (bold), falling back to Godot's own.
static func font() -> Font:
	if _font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(SERIF_FACES)
		f.font_weight = 600
		f.fallbacks = [ThemeDB.fallback_font]
		_font = f
	return _font


## A framed oak panel: iron outline, brass inner line, rivets in the corners.
static func panel(ci: CanvasItem, r: Rect2, s: float, rivets := true) -> void:
	ci.draw_rect(r.grow(2.0 * s), IRON)
	ci.draw_rect(r, WOOD)
	# Grain: two faint darker bands.
	ci.draw_rect(Rect2(r.position + Vector2(0.0, r.size.y * 0.3), Vector2(r.size.x, maxf(1.0, r.size.y * 0.08))), Color(0, 0, 0, 0.12))
	ci.draw_rect(Rect2(r.position + Vector2(0.0, r.size.y * 0.68), Vector2(r.size.x, maxf(1.0, r.size.y * 0.05))), Color(0, 0, 0, 0.1))
	ci.draw_rect(r.grow(-1.0 * s), BRASS_DIM, false, maxf(1.0, s))
	if rivets and r.size.x > 14.0 * s and r.size.y > 14.0 * s:
		var inset := 4.0 * s
		for p: Vector2 in [r.position + Vector2(inset, inset), Vector2(r.end.x - inset, r.position.y + inset),
				Vector2(r.position.x + inset, r.end.y - inset), r.end - Vector2(inset, inset)]:
			rivet(ci, p, 1.8 * s)


## A round brass rivet with a highlight.
static func rivet(ci: CanvasItem, at: Vector2, r: float) -> void:
	ci.draw_circle(at, r + 0.6, IRON)
	ci.draw_circle(at, r, BRASS)
	ci.draw_circle(at - Vector2(r, r) * 0.3, r * 0.4, Color(1.0, 0.95, 0.75, 0.8))


## A bevelled square slot in a brass frame (lit: glowing gold rim).
static func slot(ci: CanvasItem, r: Rect2, s: float, lit: bool) -> void:
	ci.draw_rect(r.grow(2.5 * s), IRON)
	ci.draw_rect(r.grow(1.5 * s), BRASS_LIT if lit else BRASS_DIM)
	ci.draw_rect(r, WOOD_DARK)
	# Bevel: light along the top and left, shadow along the bottom and right.
	var b := maxf(1.0, 2.0 * s)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, b)), Color(1.0, 0.9, 0.7, 0.18))
	ci.draw_rect(Rect2(r.position, Vector2(b, r.size.y)), Color(1.0, 0.9, 0.7, 0.12))
	ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - b), Vector2(r.size.x, b)), Color(0, 0, 0, 0.45))
	ci.draw_rect(Rect2(Vector2(r.end.x - b, r.position.y), Vector2(b, r.size.y)), Color(0, 0, 0, 0.35))
	if lit:
		ci.draw_rect(r.grow(3.5 * s), Color(BRASS_LIT, 0.35), false, maxf(1.0, s))


## A framed bar filling from the left: iron case, brass rim, pointed brass
## caps at both ends, a light band along the top of the fill.
static func bar(ci: CanvasItem, r: Rect2, fraction: float, color: Color, s: float) -> void:
	var cap := r.size.y * 0.5 + 3.0 * s
	for side in [-1.0, 1.0]:
		var x := r.position.x - 2.0 * s if side < 0.0 else r.end.x + 2.0 * s
		var tip := Vector2(x + side * cap, r.get_center().y)
		var pts := PackedVector2Array([Vector2(x, r.position.y - 2.5 * s), tip, Vector2(x, r.end.y + 2.5 * s)])
		ci.draw_colored_polygon(pts, BRASS_DIM)
		ci.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2]]), IRON, maxf(1.0, s))
	ci.draw_rect(r.grow(2.0 * s), IRON)
	ci.draw_rect(r, Color(0.05, 0.03, 0.02, 0.9))
	var w := r.size.x * clampf(fraction, 0.0, 1.0)
	if w > 0.0:
		ci.draw_rect(Rect2(r.position, Vector2(w, r.size.y)), color.darkened(0.15))
		ci.draw_rect(Rect2(r.position, Vector2(w, r.size.y * 0.4)), color.lightened(0.18))
		ci.draw_rect(Rect2(Vector2(r.position.x, r.end.y - maxf(1.0, r.size.y * 0.18)), Vector2(w, maxf(1.0, r.size.y * 0.18))), Color(0, 0, 0, 0.25))
	ci.draw_rect(r.grow(1.0 * s), BRASS_DIM, false, maxf(1.0, s))
	# Tick marks every tenth, like notches on a sword's fuller.
	if r.size.x > 120.0 * s:
		for i in range(1, 10):
			var tx := r.position.x + r.size.x * i / 10.0
			ci.draw_line(Vector2(tx, r.position.y), Vector2(tx, r.position.y + r.size.y * 0.3), Color(0, 0, 0, 0.35), maxf(1.0, s))


## An upright framed gauge filling from the bottom, a brass cap on top.
static func gauge(ci: CanvasItem, r: Rect2, fraction: float, color: Color, s: float) -> void:
	ci.draw_rect(r.grow(2.0 * s), IRON)
	ci.draw_rect(r, Color(0.05, 0.03, 0.02, 0.9))
	var h := r.size.y * clampf(fraction, 0.0, 1.0)
	if h > 0.0:
		ci.draw_rect(Rect2(r.position.x, r.end.y - h, r.size.x, h), color.darkened(0.15))
		ci.draw_rect(Rect2(r.position.x, r.end.y - h, r.size.x * 0.4, h), color.lightened(0.18))
	ci.draw_rect(r.grow(1.0 * s), BRASS_DIM, false, maxf(1.0, s))
	var top := Vector2(r.get_center().x, r.position.y - 2.0 * s)
	ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-r.size.x * 0.5 - 3.0 * s, 0.0),
			top + Vector2(0.0, -r.size.x * 0.6 - 3.0 * s), top + Vector2(r.size.x * 0.5 + 3.0 * s, 0.0)]), BRASS_DIM)


## A round brass-rimmed medallion (the ability circle, the level badge, chips).
static func medallion(ci: CanvasItem, c: Vector2, r: float, s: float, notches := 0) -> void:
	ci.draw_circle(c, r + 2.5 * s, IRON)
	ci.draw_circle(c, r + 1.5 * s, BRASS_DIM)
	ci.draw_circle(c, r, WOOD_DARK)
	ci.draw_arc(c, r - 0.5 * s, PI * 1.1, PI * 1.9, 16, Color(1.0, 0.9, 0.7, 0.15), maxf(1.0, 1.5 * s))
	for i in notches:
		var a := TAU * i / notches - PI * 0.5
		var dir := Vector2(cos(a), sin(a))
		ci.draw_line(c + dir * (r + 0.5 * s), c + dir * (r + 2.5 * s), IRON, maxf(1.0, 1.5 * s))
		if i % 2 == 0:
			rivet(ci, c + dir * (r + 1.5 * s), 1.4 * s)


## A small parchment plaque with ink text (a key: "LMB", "Q", "R").
static func plaque(ci: CanvasItem, at: Vector2, text: String, px: int, s: float) -> Rect2:
	var f := font()
	var w := maxf(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 8.0 * s, 16.0 * s)
	var h := px + 4.0 * s
	var r := Rect2(at - Vector2(w, h) * 0.5, Vector2(w, h))
	ci.draw_rect(r.grow(1.0), PARCHMENT_EDGE)
	ci.draw_rect(r, PARCHMENT)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x, maxf(1.0, s))), Color(1, 1, 1, 0.25))
	ci.draw_string(f, Vector2(r.position.x, r.position.y + h * 0.5 + px * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, px, INK)
	return r


## A scroll banner with text in the middle (the target hint and line): a
## parchment strip with rolled ends.
static func scroll(ci: CanvasItem, centre: Vector2, text: String, px: int, s: float, ink := INK) -> Rect2:
	var f := font()
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 22.0 * s
	var h := px + 10.0 * s
	var r := Rect2(centre - Vector2(w, h) * 0.5, Vector2(w, h))
	ci.draw_rect(r.grow(1.0), PARCHMENT_EDGE)
	ci.draw_rect(r, PARCHMENT)
	for x in [r.position.x, r.end.x]:
		var roll := Rect2(Vector2(x - 3.0 * s, r.position.y - 2.0 * s), Vector2(6.0 * s, h + 4.0 * s))
		ci.draw_rect(roll, PARCHMENT_EDGE)
		ci.draw_rect(roll.grow(-1.0 * s), PARCHMENT.darkened(0.1))
	ci.draw_string(f, Vector2(r.position.x, r.position.y + h * 0.5 + px * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, px, ink)
	return r


## Text with a dark shadow in the HUD's parchment white (serif).
static func text(ci: CanvasItem, pos: Vector2, s: String, align: HorizontalAlignment, width: float, px: int, color: Color) -> void:
	var f := font()
	ci.draw_string(f, pos + Vector2(1.0, 1.0), s, align, width, px, Color(0, 0, 0, 0.7 * color.a))
	ci.draw_string(f, pos, s, align, width, px, color)
