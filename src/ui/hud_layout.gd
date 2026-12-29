class_name HudLayout
extends RefCounted
## Where every piece of the RPG HUD goes for a screen size (plain): one
## block at the bottom centre, from the top: the status row, health,
## stamina, the action bar (bite, claw, tail, gust, the ability circle, dig, display)
## with the food and water gauges at its ends and the keys under it, then
## the XP bar with the level badge. Scaled by the screen height.
## See docs/design/rpg_hud.md, "Layout".

## Sizes at scale 1 (px).
const SLOT := 46.0
const GAP := 8.0
const ABILITY_RADIUS := 34.0
const HEALTH_HEIGHT := 14.0
const STAMINA_HEIGHT := 8.0
const XP_HEIGHT := 5.0
const LABEL_HEIGHT := 16.0
const GAUGE_WIDTH := 10.0
const CHIP_RADIUS := 13.0
const CHIP_TEXT := 13.0
const BADGE_RADIUS := 10.0
const MARGIN := 18.0
## Screen height that is scale 1, and the scale's limits.
const BASE_HEIGHT := 1080.0
const MIN_SCALE := 0.75
const MAX_SCALE := 1.5
## Action bar slots, left to right (the ability circle after the four strikes).
const SLOTS: Array[StringName] = [&"bite", &"claw", &"tail", &"gust", &"ability", &"dig", &"display", &"night"]

var scale := 1.0
## The action bar's square slots by name (every slot but the ability).
var slots := {}
## The ability circle.
var ability_centre := Vector2.ZERO
var ability_radius := ABILITY_RADIUS
## The whole action bar (squares and circle).
var bar := Rect2()
var health := Rect2()
var stamina := Rect2()
var xp := Rect2()
var food := Rect2()
var water := Rect2()
## Where the food and water icons go (under their gauges).
var food_icon := Vector2.ZERO
var water_icon := Vector2.ZERO
var badge_centre := Vector2.ZERO
var badge_radius := BADGE_RADIUS
## Where the key label of each slot is centred (by slot name, ability too).
var keys := {}
## Centre of the first status chip; the next ones go `chip_step` right.
## The row is centred over the health bar for `chips` chips (`chip_at`).
var chip_radius := CHIP_RADIUS
var chip_y := 0.0
var chip_step := 0.0
## Where a "Creative" tag ends (right-aligned to this point).
var creative_at := Vector2.ZERO
## The screen.
var screen := Vector2.ZERO


static func scale_for(screen_size: Vector2) -> float:
	return clampf(screen_size.y / BASE_HEIGHT, MIN_SCALE, MAX_SCALE)


static func compute(screen_size: Vector2) -> HudLayout:
	var l := HudLayout.new()
	l.screen = screen_size
	var s := scale_for(screen_size)
	l.scale = s
	var slot := SLOT * s
	var gap := GAP * s
	var r := ABILITY_RADIUS * s
	l.ability_radius = r
	# A gap between each two neighbours; the circle's two are its own.
	var width := (SLOTS.size() - 1) * slot + (SLOTS.size() - 1) * gap + 2.0 * r
	var left := (screen_size.x - width) * 0.5
	var bottom := screen_size.y - MARGIN * s
	l.xp = Rect2(left, bottom - XP_HEIGHT * s, width, XP_HEIGHT * s)
	var slot_bottom := l.xp.position.y - gap - LABEL_HEIGHT * s
	var mid_y := slot_bottom - slot * 0.5
	var x := left
	for i in SLOTS.size():
		var name := SLOTS[i]
		if name == &"ability":
			l.ability_centre = Vector2(x + gap + r, mid_y)
			l.keys[name] = Vector2(l.ability_centre.x, l.ability_centre.y + r)
			x += 2.0 * gap + 2.0 * r
			continue
		var rect := Rect2(x, slot_bottom - slot, slot, slot)
		l.slots[name] = rect
		l.keys[name] = Vector2(rect.get_center().x, slot_bottom + LABEL_HEIGHT * s * 0.5)
		var last := i == SLOTS.size() - 1
		x += slot + (gap if not last and SLOTS[i + 1] != &"ability" else 0.0)
	var top := mid_y - r
	l.bar = Rect2(left, top, width, slot_bottom + LABEL_HEIGHT * s - top)
	l.stamina = Rect2(left, top - gap - STAMINA_HEIGHT * s, width, STAMINA_HEIGHT * s)
	l.health = Rect2(left, l.stamina.position.y - gap * 0.5 - HEALTH_HEIGHT * s, width, HEALTH_HEIGHT * s)
	var gauge_top := top
	var gauge_h := slot_bottom - gauge_top
	l.food = Rect2(left - 2.0 * gap - GAUGE_WIDTH * s, gauge_top, GAUGE_WIDTH * s, gauge_h)
	l.water = Rect2(left + width + 2.0 * gap, gauge_top, GAUGE_WIDTH * s, gauge_h)
	l.food_icon = Vector2(l.food.get_center().x, slot_bottom + LABEL_HEIGHT * s * 0.5)
	l.water_icon = Vector2(l.water.get_center().x, slot_bottom + LABEL_HEIGHT * s * 0.5)
	l.badge_radius = BADGE_RADIUS * s
	l.badge_centre = Vector2(l.xp.end.x + gap + l.badge_radius, l.xp.get_center().y)
	l.chip_radius = CHIP_RADIUS * s
	l.chip_step = 2.0 * l.chip_radius + gap * 1.5
	l.chip_y = l.health.position.y - gap - CHIP_TEXT * s - l.chip_radius
	l.creative_at = Vector2(l.food.position.x, l.health.end.y)
	return l


## Centre of chip `i` of `count`, the row centred over the health bar.
func chip_at(i: int, count: int) -> Vector2:
	var row := chip_step * (count - 1)
	return Vector2(health.get_center().x - row * 0.5 + chip_step * i, chip_y)


## The box holding everything the layout places (for tests).
func bounds() -> Rect2:
	var b := health.merge(xp).merge(food).merge(water).merge(bar)
	b = b.merge(Rect2(badge_centre - Vector2.ONE * badge_radius, Vector2.ONE * badge_radius * 2.0))
	return b.merge(Rect2(Vector2(health.position.x, chip_y - chip_radius), Vector2(health.size.x, chip_radius * 2.0)))
