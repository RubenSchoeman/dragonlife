class_name Hud
extends CanvasLayer
## The RPG HUD (docs/design/rpg_hud.md): one block at the bottom centre with
## the status chips, health and stamina, the action bar (bite, claw, the
## ability circle draining with the bar, dig, display; keys and cooldown
## sweeps), the food and water gauges at its ends, the XP bar and level
## badge. Also the aiming dot, the target line, the nesting text, "Saved",
## the frame rate (an option), the home marker and the death message; for an
## egg, "Hatching in m:ss" instead. Only reads state; no game rules here
## (HudLayout, StatusRow, ActionCooldowns hold the plain parts). Drawn in
## a medieval style (HudStyle): oak, iron and brass, parchment key plaques,
## and a line over the action bar naming what R would target.

const COLORS := {
	"health": Color(0.85, 0.2, 0.18),
	"food": Color(0.72, 0.45, 0.2),
	"water": Color(0.25, 0.55, 0.95),
	"stamina": Color(0.95, 0.8, 0.2),
	"energy": Color(0.65, 0.4, 0.95),
}
const XP_COLOR := Color(0.55, 0.9, 0.45)
const RIM := Color(1.0, 1.0, 1.0, 0.25)
const TEXT := HudStyle.TEXT
const DIM := HudStyle.TEXT_DIM
const EXHAUSTED := Color(0.9, 0.3, 0.15)
## Health below this share pulses; food and water gauges below GAUGE_LOW blink.
const HEALTH_LOW := 0.25
const GAUGE_LOW := 0.15
## Top-left texts (frame rate, nesting) keep this margin.
const MARGIN := Vector2(18.0, 18.0)
## Seconds the quiet "Saved" line stays after a save (the last half fades).
const SAVED_SECONDS := 2.5

var session: Session
var _canvas: Control
var _status := StatusRow.new()
## What the HUD drew last frame, for scenarios: the layout and the chips.
var layout: HudLayout
var chips: Array[Dictionary] = []


func _init(p_session: Session = null) -> void:
	session = p_session
	layer = 5


func _ready() -> void:
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(func() -> void:
		var t := Time.get_ticks_usec()
		_draw_hud()
		PerfStats.since(&"later_hud_draw", t))
	add_child(_canvas)


func _process(_delta: float) -> void:
	var t := Time.get_ticks_usec()
	_do_process(_delta)
	PerfStats.since(&"hud", t)


func _do_process(_delta: float) -> void:
	_canvas.queue_redraw()


func _draw_hud() -> void:
	var font := HudStyle.font()
	if GameOptions.active().show_fps:
		_draw_fps(font)
	var v := session.local_vitals() if session != null else null
	if v == null:
		return
	var size := _canvas.size
	# Aiming dot (digging, eating).
	_canvas.draw_circle(size * 0.5, 2.5, Color(1, 1, 1, 0.6))
	_canvas.draw_arc(size * 0.5, 3.5, 0.0, TAU, 12, Color(0, 0, 0, 0.4), 1.0)

	layout = HudLayout.compute(size)
	_draw_target(font, size)
	_draw_sleep(size)
	_draw_message(font, session.nesting.current_message())
	_draw_saved(font, size)

	var d := session.local_dragon
	if d != null and d.is_egg() and not v.dead:
		_draw_egg(font, size, session.hatch_seconds_left(d))
		return
	if d != null and not v.dead and GameOptions.active().home_marker:
		_draw_home(font, size, d)
	var camera := _canvas.get_viewport().get_camera_3d()
	if d != null and not v.dead and camera != null:
		var t := Time.get_ticks_usec()
		ScentCompass.draw(_canvas, size, layout.scale, session, d, camera)
		PerfStats.since(&"later_scent_draw", t)

	var blink := int(Time.get_ticks_msec() / 250) % 2 == 0
	_draw_backplate()
	_draw_health(font, v)
	_draw_stamina(font, v, blink)
	_draw_gauge(layout.food, v.food.fraction(), COLORS["food"], &"meat", layout.food_icon, blink)
	_draw_gauge(layout.water, v.water.fraction(), COLORS["water"], &"drop", layout.water_icon, blink)
	if d != null:
		_draw_action_bar(font, d, v)
	else:
		_draw_human_line(font)
	_draw_xp(font, session.local_body.experience.xp)
	chips = _status.update(status_state(session))
	_draw_chips(font)
	if session.settings.creative:
		_text(font, layout.creative_at, "Creative", 14, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 200.0)

	if v.dead:
		var msg := "You died" if v.respawn_in <= 0.0 else "You died. Back in %d s" % ceili(v.respawn_in)
		_canvas.draw_string(font, Vector2(0.0, size.y * 0.4), msg, HORIZONTAL_ALIGNMENT_CENTER, size.x, 36, Color(1, 0.85, 0.8))


# --- What the status row shows -------------------------------------------------

## The local player's statuses for StatusRow.update (see its doc): burning
## and wet from the server's copy, frozen or slowed from the dragon's own
## effects and the ground it stands in, carrying, exhausted, the hunt sense.
static func status_state(s: Session) -> Dictionary:
	var st := {}
	if s == null or s.local_body == null:
		return st
	var v := s.local_vitals()
	if v.dead:
		return st
	var server := s.local_status()
	if server.burn_left > 0.0:
		st[StatusRow.BURNING] = server.burn_left
	if server.wet_left > 0.0:
		st[StatusRow.WET] = server.wet_left
	var h := s.local_body as HumanBody
	if h != null and h.motion.is_down():
		st[StatusRow.DOWN] = h.motion.down_left
	if v.exhausted:
		st[StatusRow.EXHAUSTED] = clampf(v.stamina.fraction() / maxf(v.def.exhaustion_recover, 0.01), 0.0, 1.0)
	var d := s.local_dragon
	if d == null:
		return st
	var fx := d.effects
	var in_patch := d.patch_slow < 1.0
	if fx.is_slowed() or in_patch:
		var cold := fx.is_frozen() or (in_patch and d.patch_cold)
		st[StatusRow.FROZEN if cold else StatusRow.SLOWED] = INF if in_patch else fx.slow_left
	if d.motion.load > 0.0:
		st[StatusRow.CARRYING] = d.motion.load
	if s.hunting != null:
		var left: Array = s.hunting.local_left()
		st[StatusRow.HUNTING] = left[0]
		st[&"hunt_wait"] = left[1]
	return st


# --- Drawing -------------------------------------------------------------------

func _px(size: float) -> int:
	return maxi(roundi(size * layout.scale), 8)


func _text(font: Font, at: Vector2, text: String, size: float, color: Color,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, width: float = 0.0) -> void:
	var px := _px(size)
	var w := width * layout.scale
	var pos := at
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		w = maxf(w, 400.0)
		pos.x -= w * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		pos.x -= w
	pos.y += px * 0.35
	HudStyle.text(_canvas, pos, text, align, w if w > 0.0 else -1.0, px, color)


func _bar(rect: Rect2, fraction: float, color: Color) -> void:
	HudStyle.bar(_canvas, rect, fraction, color, layout.scale)


## The oak board the whole block sits on: from the gauges to the level
## badge, from over the health bar to under the XP bar.
func _draw_backplate() -> void:
	var s := layout.scale
	var left := layout.food.position.x - 10.0 * s
	var right := layout.badge_centre.x + layout.badge_radius + 8.0 * s
	var top := layout.health.position.y - 9.0 * s
	var bottom := layout.xp.end.y + 7.0 * s
	HudStyle.panel(_canvas, Rect2(left, top, right - left, bottom - top), s)


func _draw_health(font: Font, v: Vitals) -> void:
	var f := v.health.fraction()
	var color: Color = COLORS["health"]
	if f < HEALTH_LOW and not v.dead:
		color = color.lerp(Color(1.0, 0.55, 0.5), 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0))
	_bar(layout.health, f, color)
	var r := layout.health
	_text(font, Vector2(r.get_center().x, r.get_center().y), "%d / %d" % [ceili(v.health.value), roundi(v.health.max_value)], 11, TEXT)


func _draw_stamina(font: Font, v: Vitals, blink: bool) -> void:
	var color: Color = COLORS["stamina"]
	if v.exhausted:
		color = EXHAUSTED if blink else color.darkened(0.4)
	_bar(layout.stamina, v.stamina.fraction(), color)
	if v.exhausted:
		_text(font, layout.stamina.get_center(), "Exhausted", 11, TEXT)


## An upright gauge filling from the bottom, its icon under it.
func _draw_gauge(rect: Rect2, fraction: float, color: Color, icon: StringName, icon_at: Vector2, blink: bool) -> void:
	var fill := color
	if fraction < GAUGE_LOW and blink:
		fill = EXHAUSTED
	HudStyle.gauge(_canvas, rect, fraction, fill, layout.scale)
	HudIcons.draw(_canvas, icon, icon_at, 7.0 * layout.scale, fill if fraction < GAUGE_LOW else color.lightened(0.2))


func _draw_action_bar(font: Font, d: Dragon, v: Vitals) -> void:
	var dead := v.dead
	for name: StringName in layout.slots:
		var rect: Rect2 = layout.slots[name]
		var lit := false
		var cool := 0.0
		var left := 0.0
		var key := HudKeys.of(String(name))
		match name:
			&"bite":
				lit = d.motion.load > 0.0
				cool = d.cooldowns.fraction(ActionCooldowns.BITE)
				left = d.cooldowns.left(ActionCooldowns.BITE)
			&"claw":
				cool = d.cooldowns.fraction(ActionCooldowns.CLAW)
				left = d.cooldowns.left(ActionCooldowns.CLAW)
			&"tail":
				cool = d.cooldowns.fraction(ActionCooldowns.TAIL)
				left = d.cooldowns.left(ActionCooldowns.TAIL)
			&"gust":
				cool = d.cooldowns.fraction(ActionCooldowns.GUST)
				left = d.cooldowns.left(ActionCooldowns.GUST)
			&"dig":
				lit = d.digging
			&"display":
				lit = d.display_anim > 0.0
				left = d.display_cooldown()
				cool = left / (Dragon.DISPLAY_ANIM + Dragon.DISPLAY_REST)
				key = HudKeys.of("target") + " hold"
			&"night":
				# On: the sweep shows the charge used and the seconds left;
				# off: the charge still to fill, and the wait before it may start.
				var nv := d.night_vision
				key = HudKeys.of("night_vision")
				if nv != null:
					lit = nv.on
					cool = 1.0 - nv.fraction()
					left = nv.charge if nv.on else nv.wait()
		HudStyle.slot(_canvas, rect, layout.scale, lit)
		HudIcons.draw(_canvas, HudIcons.SLOT_ICONS[name], rect.get_center(), rect.size.x * 0.3, DIM if dead else TEXT)
		HudIcons.sweep(_canvas, rect.get_center(), rect.size.x * 0.5, cool)
		if left >= 1.0:
			_text(font, rect.get_center(), "%d" % ceili(left), 14, TEXT)
		HudStyle.plaque(_canvas, layout.keys[name], key, _px(10), layout.scale)
	_draw_ability(font, d, v)


## The ability circle: the bar as a draining ring in the ability's colour,
## its element icon, the projectile's cooldown, its key.
func _draw_ability(font: Font, d: Dragon, v: Vitals) -> void:
	var c := layout.ability_centre
	var r := layout.ability_radius
	var s := layout.scale
	HudStyle.medallion(_canvas, c, r, s, 8)
	var ab := d.ability
	if ab == null:
		_canvas.draw_arc(c, r - 3.0 * s, 0.0, TAU, 48, RIM, 1.0, true)
		HudIcons.draw(_canvas, &"", c, r * 0.4, DIM)
	else:
		var color := ab.color
		color.a = 1.0
		if d.breathing:
			var glow := color
			glow.a = 0.25 + 0.1 * sin(Time.get_ticks_msec() / 80.0)
			_canvas.draw_circle(c, r * 0.85, glow)
		HudIcons.ring(_canvas, c, r - 4.0 * s, 6.0 * s, v.energy.fraction(), color)
		var usable := d.ability_usable()
		var icon_color := color if usable else Color(color.darkened(0.5), 0.55)
		HudIcons.draw(_canvas, ab.icon, c, r * 0.5, icon_color)
		if not ab.is_breath():
			HudIcons.sweep(_canvas, c, r * 0.72, d.cooldowns.fraction(ActionCooldowns.ABILITY))
	HudStyle.plaque(_canvas, layout.keys[&"ability"], HudKeys.of("ability"), _px(11), s)


## A human: the weapon held (and the horse) where the action bar would be.
func _draw_human_line(font: Font) -> void:
	var h := session.local_body as HumanBody
	if h == null or h.vitals.dead:
		return
	var line := weapon_line(h)
	if h.is_mounted():
		line += "      " + ride_line(h)
	_text(font, Vector2(layout.bar.get_center().x, layout.ability_centre.y), line, 14, TEXT)


## The level badge at the right end of a thin bar of the way to the next.
func _draw_xp(font: Font, xp: float) -> void:
	var level := LevelRules.level_for(xp)
	var top := level >= LevelRules.def().max_level
	_bar(layout.xp, 1.0 if top else LevelRules.progress(xp), XP_COLOR)
	var c := layout.badge_centre
	HudStyle.medallion(_canvas, c, layout.badge_radius, layout.scale)
	_canvas.draw_arc(c, layout.badge_radius - 1.0 * layout.scale, 0.0, TAU, 24, HudStyle.BRASS_LIT if top else XP_COLOR, 1.5, true)
	_text(font, c, str(level), 11, TEXT)


func _draw_chips(font: Font) -> void:
	var r := layout.chip_radius
	for i in chips.size():
		var chip: Dictionary = chips[i]
		var id: StringName = chip["id"]
		var c := layout.chip_at(i, chips.size())
		var color: Color = HudIcons.STATUS_COLORS.get(id, TEXT)
		if chip["dim"]:
			color.a = 0.45
		HudStyle.medallion(_canvas, c, r, layout.scale * 0.6)
		HudIcons.ring(_canvas, c, r - 1.5 * layout.scale, 2.5 * layout.scale, float(chip["ring"]), color, Color(0, 0, 0, 0.35))
		HudIcons.draw(_canvas, HudIcons.STATUS_ICONS.get(id, &""), c, r * 0.55, color)
		var text: String = chip["text"]
		if text != "":
			_text(font, c + Vector2(0.0, r + 7.0 * layout.scale), text, 11, Color(TEXT, 0.45 if chip["dim"] else 0.9))


# --- Lines and markers kept from the old HUD -----------------------------------

## At the bottom, over the HUD's backplate (owner play-test 2026-12-29:
## nothing in the middle of the screen): what a press of R would target
## ("[R] Target Deer", or "Next: Wolf" while one is held; the thing itself
## glows, TargetMarker), and over that the target held, "Deer, 23 m".
func _draw_target(_font: Font, size: Vector2) -> void:
	if session.targeting == null or session.targeting.menu_open:
		return
	var s := layout.scale
	var px := _px(13)
	var row := px + 12.0 * s
	# Just over the oak backplate (its top is 9 px over the health bar).
	var y := layout.health.position.y - 9.0 * s - px * 0.5 - 10.0 * s
	var hint := target_hint(session)
	if not hint.is_empty():
		var w := HudStyle.font().get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 16.0 * s
		var key_w := 28.0 * s
		var left := size.x * 0.5 - (w + key_w) * 0.5
		HudStyle.panel(_canvas, Rect2(left + key_w, y - px * 0.5 - 3.0 * s, w, px + 6.0 * s), s, false)
		HudStyle.text(_canvas, Vector2(left + key_w, y + px * 0.35), hint, HORIZONTAL_ALIGNMENT_CENTER, w, px, TEXT)
		HudStyle.plaque(_canvas, Vector2(left + key_w * 0.4, y), HudKeys.of("target"), _px(12), s)
		y -= row
	var line := target_line(session)
	if not line.is_empty():
		var w := HudStyle.font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 16.0 * s
		HudStyle.panel(_canvas, Rect2(size.x * 0.5 - w * 0.5, y - px * 0.5 - 3.0 * s, w, px + 6.0 * s), s, false)
		HudStyle.text(_canvas, Vector2(0.0, y + px * 0.35), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, TEXT)


## Over the bars: resting on a wall or roof, "[Z] Sleep"; asleep, how time
## runs and "[Z] Wake" (docs/design/gecko_climb.md).
func _draw_sleep(size: Vector2) -> void:
	var line := sleep_line(session)
	if line.is_empty():
		return
	var s := layout.scale
	var px := _px(14)
	var w := HudStyle.font().get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 20.0 * s
	var y := size.y * 0.5 - 70.0 * s
	HudStyle.panel(_canvas, Rect2(size.x * 0.5 - w * 0.5, y - px * 0.5 - 4.0 * s, w, px + 8.0 * s), s, false)
	HudStyle.text(_canvas, Vector2(0.0, y + px * 0.35), line, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, TEXT)


## The sleep line's text, or "" (not resting, not asleep).
static func sleep_line(s: Session) -> String:
	var d := s.local_dragon if s != null else null
	if d == null or d.is_dead():
		return ""
	var key := InputDefaults.key_name("tail")
	if d.is_asleep():
		var who := s.sleepers() if s.is_server() else Vector2i(1, 1)
		if who.y > 1 and who.x < who.y:
			return "Asleep: time x%d when everyone sleeps (%d of %d)   [%s] Wake" % [int(SleepTime.SPEED), who.x, who.y, key]
		if s.is_server() or s.config.mode == NetConfig.Mode.SINGLEPLAYER:
			return "Asleep: time x%d   [%s] Wake" % [int(SleepTime.SPEED), key]
		return "Asleep   [%s] Wake" % key
	if d.is_resting():
		return "Resting   [%s] Sleep" % key
	return ""


## What a press of R would do to what the aim dot is on: "Target Deer",
## "Next: Wolf" (a target is held and another is in the cone), or "".
static func target_hint(s: Session) -> String:
	var t := s.targeting if s != null else null
	if t == null or s.local_dragon == null or t.preview_kind == &"":
		return ""
	if t.has_target() and t.preview_kind == t.kind and t.preview_id == t.id:
		return ""
	var name := t.name_of(t.preview_kind, t.preview_id)
	if name.is_empty():
		return ""
	return ("Next: " if t.has_target() else "Target ") + name


## The target line's text, or "" when nothing is targeted.
static func target_line(s: Session) -> String:
	var t := s.targeting if s != null else null
	var d := s.local_dragon if s != null else null
	if t == null or d == null or not t.has_target():
		return ""
	var at := t.target_centre()
	if at == Vector3.INF:
		return ""
	return "%s, %d m" % [t.target_name(), roundi(d.global_position.distance_to(at))]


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
	var point := home + Vector3.UP * HomeMarker.LIFT
	var spot := HomeMarker.place(camera.unproject_position(point), camera.is_position_behind(point), size)
	return {"at": spot[0], "edge": spot[1], "dir": spot[2], "alpha": alpha, "distance": distance, "raid": raid}


## The way home (HomeMarker): only a green translucent circle, on the
## nest or on the screen's edge toward it (owner request 2026-11-26).
func _draw_home(_font: Font, size: Vector2, d: Dragon) -> void:
	var spot := home_spot(d, size)
	if spot.is_empty():
		return
	var at: Vector2 = spot["at"]
	var alpha: float = spot["alpha"]
	var fill := HomeMarker.COLOR
	fill.a = alpha * 0.6
	var rim := HomeMarker.COLOR
	rim.a = alpha
	_canvas.draw_circle(at, HomeMarker.RADIUS, fill)
	_canvas.draw_arc(at, HomeMarker.RADIUS, 0.0, TAU, 24, rim, 1.5, true)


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
