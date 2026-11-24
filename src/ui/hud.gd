class_name Hud
extends CanvasLayer
## On-screen bars for the local player's vitals (health, food, water,
## stamina, the ability bar), the level and XP bar, a death message, a "Creative" tag and a small aiming
## dot at the screen centre, the frame rate at the top left (an option); for an egg, "Hatching in m:ss" instead of the bars. Only reads state; no game rules here.
## See docs/design/vitals.md.

const BAR_SIZE := Vector2(190.0, 9.0)
const GAP := 6.0
const MARGIN := Vector2(18.0, 18.0)
const COLORS := {
	"health": Color(0.85, 0.2, 0.18),
	"food": Color(0.72, 0.45, 0.2),
	"water": Color(0.25, 0.55, 0.95),
	"stamina": Color(0.95, 0.8, 0.2),
	"energy": Color(0.65, 0.4, 0.95),
}
const XP_COLOR := Color(0.55, 0.9, 0.45)
const XP_BAR_HEIGHT := 5.0
## Room for a human's weapon line under the XP bar (px).
const WEAPON_LINE := 18.0
const LABELS := {"health": "Health", "food": "Food", "water": "Water", "stamina": "Stamina", "energy": "Ability"}
const BACK := Color(0.0, 0.0, 0.0, 0.45)
const TEXT := Color(1.0, 1.0, 1.0, 0.9)
const EXHAUSTED := Color(0.9, 0.3, 0.15)
## Seconds the quiet "Saved" line stays after a save (the last half fades).
const SAVED_SECONDS := 2.5

var session: Session
var _canvas: Control


func _init(p_session: Session = null) -> void:
	session = p_session
	layer = 5


func _ready() -> void:
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)


func _process(_delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(_delta)
	PerfStats.since(&"hud", t)


func _do_process(_delta: float) -> void:
	_canvas.queue_redraw()


func _draw_hud() -> void:
	var font := ThemeDB.fallback_font
	if GameOptions.active().show_fps:
		_draw_fps(font)
	var v := session.local_vitals() if session != null else null
	if v == null:
		return
	var size := _canvas.size
	# Aiming dot (digging, eating).
	_canvas.draw_circle(size * 0.5, 2.5, Color(1, 1, 1, 0.6))
	_canvas.draw_arc(size * 0.5, 3.5, 0.0, TAU, 12, Color(0, 0, 0, 0.4), 1.0)

	_draw_message(font, session.nesting.current_message())
	_draw_saved(font, size)

	var d := session.local_dragon
	if d != null and d.is_egg() and not v.dead:
		_draw_egg(font, size, session.hatch_seconds_left(d))
		return
	if d != null and not v.dead and GameOptions.active().home_marker:
		_draw_home(font, size, d)
	if d != null and not v.dead:
		_draw_prey(size)

	var bars := Vitals.STATS.size() if d != null else Vitals.STATS.size() - 1
	var y := size.y - MARGIN.y - bars * (BAR_SIZE.y + GAP) - (XP_BAR_HEIGHT + GAP)
	if d == null:
		y -= WEAPON_LINE  # a human's weapon line under the XP bar
	if session.settings.creative:
		_canvas.draw_string(font, Vector2(MARGIN.x, y - 6.0), "Creative", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TEXT)
	var blink := int(Time.get_ticks_msec() / 250) % 2 == 0
	for stat_name in Vitals.STATS:
		if stat_name == "energy" and d == null:
			continue  # a human has no ability bar
		var s := v.stat(stat_name)
		var color: Color = COLORS[stat_name]
		if stat_name == "stamina" and v.exhausted:
			color = EXHAUSTED if blink else color.darkened(0.4)
		var rect := Rect2(Vector2(MARGIN.x, y), BAR_SIZE)
		_canvas.draw_rect(rect.grow(1.0), BACK)
		_canvas.draw_rect(Rect2(rect.position, Vector2(BAR_SIZE.x * s.fraction(), BAR_SIZE.y)), color)
		var label: String = LABELS[stat_name]
		if stat_name == "stamina" and v.exhausted:
			label = "Exhausted"
		_canvas.draw_string(font, Vector2(rect.end.x + 8.0, rect.end.y + 1.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
		y += BAR_SIZE.y + GAP
	_draw_xp(font, y, session.local_body.experience.xp)
	if d != null:
		_draw_hunt(font, y + XP_BAR_HEIGHT + GAP + 2.0)
	var h := session.local_body as HumanBody
	if h != null and not v.dead:
		# The weapon held and what it is doing (a human), under the XP bar.
		var line := weapon_line(h)
		if h.is_mounted():
			line += "      " + ride_line(h)
		_canvas.draw_string(font, Vector2(MARGIN.x, y + XP_BAR_HEIGHT + GAP + WEAPON_LINE - 4.0), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, TEXT)

	if v.dead:
		var msg := "You died" if v.respawn_in <= 0.0 else "You died. Back in %d s" % ceili(v.respawn_in)
		_canvas.draw_string(font, Vector2(0.0, size.y * 0.4), msg, HORIZONTAL_ALIGNMENT_CENTER, size.x, 36, Color(1, 0.85, 0.8))


## The HUD's weapon line for a human player: "Bow: drawn 70 %  (X: next)".
static func weapon_line(h: HumanBody) -> String:
	h.hand.tick(HumanBody.clock())
	return "%s   (%s: next weapon)" % [h.hand.describe(), InputDefaults.key_name("switch_weapon")]


## The HUD's horse line for a mounted human: "Horse 84/120   (E: get off)".
static func ride_line(h: HumanBody) -> String:
	return "%s %.0f/%.0f   (%s: get off)" % [h.horse.display_name if h.horse.display_name != "" else String(h.horse.id),
			maxf(h.horse_health, 0.0), h.horse_max(), InputDefaults.key_name("dig")]


## Where the home marker is drawn now: {at, edge, dir, alpha, distance},
## or {} when it is not shown.
func home_spot(d: Dragon, size: Vector2) -> Dictionary:
	var home := HomeMarker.home_of(d, session.nesting, session.world)
	var camera := _canvas.get_viewport().get_camera_3d() if _canvas != null else null
	if home == Vector3.INF or camera == null:
		return {}
	var distance := Vector2(home.x - d.global_position.x, home.z - d.global_position.z).length()
	var raid := HomeMarker.raid_coming(d, session.nesting)
	var alpha := HomeMarker.alpha(distance)
	if raid:
		alpha = maxf(alpha, HomeMarker.RAID_ALPHA)
	if alpha <= 0.0:
		return {}
	var point := home + Vector3.UP * HomeMarker.LIFT
	var spot := HomeMarker.place(camera.unproject_position(point), camera.is_position_behind(point), size)
	return {"at": spot[0], "edge": spot[1], "dir": spot[2], "alpha": alpha, "distance": distance, "raid": raid}


## The quiet diamond that shows the way home (HomeMarker).
func _draw_home(font: Font, size: Vector2, d: Dragon) -> void:
	var spot := home_spot(d, size)
	if spot.is_empty():
		return
	var at: Vector2 = spot["at"]
	var alpha: float = spot["alpha"]
	var distance: float = spot["distance"]
	var raid: bool = spot["raid"]
	var line := Color(1.0, 0.95, 0.8, alpha) if not raid else Color(1.0, 0.35, 0.25, alpha)
	var shade := Color(0.0, 0.0, 0.0, alpha * 0.8)
	var r := 7.0
	var pts: PackedVector2Array
	if spot["edge"]:
		# Off screen: a small arrow on the edge, pointing the way.
		var dir: Vector2 = spot["dir"]
		var side := dir.orthogonal()
		pts = PackedVector2Array([at + dir * r * 1.3, at - dir * r * 0.6 + side * r, at - dir * r * 0.2, at - dir * r * 0.6 - side * r, at + dir * r * 1.3])
	else:
		pts = PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.75, 0), at + Vector2(0, r), at + Vector2(-r * 0.75, 0), at + Vector2(0, -r)])
	_canvas.draw_polyline(pts, shade, 3.5, true)
	_canvas.draw_polyline(pts, line, 1.5, true)
	var text := HomeMarker.distance_text(distance)
	if raid:
		text = "Raid! " + text
		# A crossed pair of strokes over the diamond: the raid sign.
		_canvas.draw_line(at + Vector2(-r, -r * 1.8), at + Vector2(r, -r * 0.4), line, 2.0, true)
		_canvas.draw_line(at + Vector2(r, -r * 1.8), at + Vector2(-r, -r * 0.4), line, 2.0, true)
	var below := at + Vector2(-40.0, r + 14.0)
	if spot["edge"] and (spot["dir"] as Vector2).y > 0.5:
		below = at + Vector2(-40.0, -r - 8.0)
	_canvas.draw_string(font, below + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_CENTER, 80.0, 11, shade)
	_canvas.draw_string(font, below, text, HORIZONTAL_ALIGNMENT_CENTER, 80.0, 11, line)


## A small downward chevron over everything the hunt sense lights, so
## far-off prey a few pixels tall stands out.
func _draw_prey(size: Vector2) -> void:
	var hunting := session.hunting
	var glow := hunting.glow_now() if hunting != null else 0.0
	if glow <= 0.0:
		return
	var camera := _canvas.get_viewport().get_camera_3d()
	if camera == null:
		return
	var screen := Rect2(Vector2.ZERO, size)
	for p: Array in hunting.lit_points():
		var point: Vector3 = p[0]
		if camera.is_position_behind(point):
			continue
		var at := camera.unproject_position(point)
		if not screen.has_point(at):
			continue
		var tint: Color = HuntService.DRAGON_TINT if p[1] else HuntService.ANIMAL_TINT
		tint.a = 0.85 * glow
		var r := 5.0
		var pts := PackedVector2Array([at + Vector2(-r, -r * 0.8), at, at + Vector2(r, -r * 0.8)])
		_canvas.draw_polyline(pts, Color(0, 0, 0, 0.5 * glow), 3.5, true)
		_canvas.draw_polyline(pts, tint, 2.0, true)


## The hunt sense under the XP bar: "Hunting" with a bar emptying while
## it lasts, then a dim line until it can be used again.
func _draw_hunt(font: Font, y: float) -> void:
	var hunting := session.hunting
	if hunting == null:
		return
	var left: Array = hunting.local_left()
	if left[0] > 0.0:
		var rect := Rect2(Vector2(MARGIN.x, y), Vector2(BAR_SIZE.x, 3.0))
		_canvas.draw_rect(rect.grow(1.0), BACK)
		_canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x * left[0] / maxf(hunting.local_seconds, 0.01), rect.size.y)), HuntService.ANIMAL_TINT)
		_canvas.draw_string(font, Vector2(rect.end.x + 8.0, rect.end.y + 3.0), "Hunting", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
	elif left[1] > 0.0:
		_canvas.draw_string(font, Vector2(MARGIN.x, y + 8.0), "Hunt sense in %d s" % ceili(left[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.45))


## The level and a thin bar of the way to the next one, under the vitals.
func _draw_xp(font: Font, y: float, xp: float) -> void:
	var level := LevelRules.level_for(xp)
	var rect := Rect2(Vector2(MARGIN.x, y), Vector2(BAR_SIZE.x, XP_BAR_HEIGHT))
	_canvas.draw_rect(rect.grow(1.0), BACK)
	_canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x * LevelRules.progress(xp), rect.size.y)), XP_COLOR)
	var label := "Level %d" % level
	if level >= LevelRules.def().max_level:
		label += " (max)"
	_canvas.draw_string(font, Vector2(rect.end.x + 8.0, rect.end.y + 3.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)


## "Saved" at the bottom right for a moment after a save (autosave too).
func _draw_saved(font: Font, size: Vector2) -> void:
	var alpha := saved_alpha(session.last_saved_msec, Time.get_ticks_msec())
	if alpha <= 0.0:
		return
	var at := Vector2(0.0, size.y - MARGIN.y)
	var width := size.x - MARGIN.x
	_canvas.draw_string(font, at + Vector2(1.0, 1.0), "Saved", HORIZONTAL_ALIGNMENT_RIGHT, width, 14, Color(0, 0, 0, 0.5 * alpha))
	_canvas.draw_string(font, at, "Saved", HORIZONTAL_ALIGNMENT_RIGHT, width, 14, Color(1, 1, 1, 0.75 * alpha))


## How visible the "Saved" line is (0 = gone) `now_msec` after a save.
static func saved_alpha(saved_msec: int, now_msec: int) -> float:
	if saved_msec < 0:
		return 0.0
	var t := (now_msec - saved_msec) / 1000.0
	if t < 0.0 or t >= SAVED_SECONDS:
		return 0.0
	return clampf((SAVED_SECONDS - t) / (SAVED_SECONDS * 0.5), 0.0, 1.0)


## Frames per second and the last frame's time, at the very top left.
func _draw_fps(font: Font) -> void:
	var text := fps_text(Engine.get_frames_per_second(), get_process_delta_time())
	var at := Vector2(MARGIN.x * 0.5, 14.0)
	_canvas.draw_string(font, at + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0, 0, 0, 0.6))
	_canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)


## "60 fps  16.7 ms".
static func fps_text(fps: float, delta: float) -> String:
	return "%d fps  %.1f ms" % [roundi(fps), delta * 1000.0]


## Lines of text at the top left (the nesting report).
func _draw_message(font: Font, lines: PackedStringArray) -> void:
	var at := MARGIN + Vector2(0.0, 16.0)
	for line in lines:
		_canvas.draw_string(font, at + Vector2(1.0, 1.0), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, 0.6))
		_canvas.draw_string(font, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, TEXT)
		at.y += 20.0


## An egg has no bars to watch: only when it hatches.
func _draw_egg(font: Font, size: Vector2, seconds: float) -> void:
	var text := "Hatching soon"
	if is_inf(seconds):
		text = "Not hatching (growth stopped)"
	elif seconds > 0.5:
		var s := ceili(seconds)
		text = "Hatching in %d:%02d" % [s / 60, s % 60]
	var at := Vector2(MARGIN.x, size.y - MARGIN.y)
	_canvas.draw_string(font, at + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0, 0, 0, 0.6))
	_canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, TEXT)
	_canvas.draw_string(font, at + Vector2(0.0, -28.0), "You are an egg. Move keys rock it.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT)
