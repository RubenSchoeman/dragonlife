class_name HudIcons
extends RefCounted
## Flat icons drawn in code for the HUD (no textures): the ability elements
## (AbilityDef.ICONS), the status chips and the action slots. Each is
## shapes in a -1..1 box (y down), drawn at a centre and radius onto any
## CanvasItem. See docs/design/rpg_hud.md.

## Status chip id -> icon, and its colour.
const STATUS_ICONS := {
	&"burning": &"flame", &"frozen": &"snowflake", &"wet": &"drop", &"slowed": &"snail",
	&"carrying": &"carry", &"exhausted": &"tired", &"hunting": &"eye", &"down": &"fallen",
}
const STATUS_COLORS := {
	&"burning": Color(1.0, 0.5, 0.12), &"frozen": Color(0.75, 0.9, 1.0), &"wet": Color(0.35, 0.65, 1.0),
	&"slowed": Color(0.7, 0.6, 0.45), &"carrying": Color(0.9, 0.85, 0.75), &"exhausted": Color(0.95, 0.4, 0.2),
	&"hunting": Color(0.95, 0.75, 0.35), &"down": Color(0.85, 0.85, 0.95),
}
## Action slot -> icon.
const SLOT_ICONS := {&"bite": &"jaws", &"claw": &"slashes", &"tail": &"tail", &"gust": &"wings", &"dig": &"pick", &"display": &"waves", &"night": &"eye"}

const FLAME := [Vector2(0.0, -1.0), Vector2(0.3, -0.5), Vector2(0.62, -0.05), Vector2(0.6, 0.45), Vector2(0.32, 0.82),
		Vector2(0.0, 0.94), Vector2(-0.32, 0.82), Vector2(-0.6, 0.45), Vector2(-0.62, 0.0), Vector2(-0.4, -0.35),
		Vector2(-0.25, -0.05), Vector2(-0.18, -0.55)]
const ROCK := [Vector2(-0.85, 0.7), Vector2(-0.75, -0.1), Vector2(-0.3, -0.7), Vector2(0.35, -0.65), Vector2(0.85, -0.05),
		Vector2(0.8, 0.7)]
const BOLT := [Vector2(0.25, -1.0), Vector2(-0.5, 0.12), Vector2(-0.05, 0.12), Vector2(-0.28, 1.0), Vector2(0.52, -0.18),
		Vector2(0.06, -0.18)]
const CRYSTAL := [Vector2(0.0, -1.0), Vector2(0.5, -0.35), Vector2(0.3, 0.9), Vector2(-0.3, 0.9), Vector2(-0.5, -0.35)]
const VOLCANO := [Vector2(-0.95, 0.9), Vector2(-0.3, -0.15), Vector2(0.3, -0.15), Vector2(0.95, 0.9)]
const JAW_TOP := [Vector2(-0.9, -0.75), Vector2(0.9, -0.75), Vector2(0.9, -0.15), Vector2(0.6, 0.2), Vector2(0.3, -0.15),
		Vector2(0.0, 0.2), Vector2(-0.3, -0.15), Vector2(-0.6, 0.2), Vector2(-0.9, -0.15)]
const JAW_BOTTOM := [Vector2(-0.9, 0.75), Vector2(-0.9, 0.4), Vector2(-0.6, 0.05), Vector2(-0.3, 0.4), Vector2(0.0, 0.05),
		Vector2(0.3, 0.4), Vector2(0.6, 0.05), Vector2(0.9, 0.4), Vector2(0.9, 0.75)]
const SHADE := Color(0.0, 0.0, 0.0, 0.35)


## Draws `icon` at `c` with radius `r` in `color` onto `ci`. An unknown or
## empty name draws a plain orb.
static func draw(ci: CanvasItem, icon: StringName, c: Vector2, r: float, color: Color) -> void:
	var light := color.lightened(0.45)
	match icon:
		&"flame":
			_poly(ci, FLAME, c, r, color)
			_poly(ci, FLAME, c + Vector2(0.0, r * 0.35), r * 0.5, light)
		&"snowflake":
			_snowflake(ci, c, r, color)
		&"drop":
			_drop(ci, c, r, color)
			ci.draw_circle(c + Vector2(-0.22, 0.28) * r, r * 0.14, light)
		&"rock":
			_poly(ci, ROCK, c, r, color)
			ci.draw_line(c + Vector2(-0.3, -0.7) * r, c + Vector2(0.0, 0.7) * r, color.darkened(0.35), maxf(r * 0.1, 1.0))
		&"bolt":
			_poly(ci, BOLT, c, r, color)
		&"crystal":
			_poly(ci, CRYSTAL, c, r, color)
			_poly(ci, [Vector2(0.0, -1.0), Vector2(0.5, -0.35), Vector2(0.3, 0.9), Vector2(0.0, 0.9)], c, r, light)
		&"steam":
			_cloud(ci, c, r, color)
		&"magma":
			_poly(ci, VOLCANO, c, r, color.darkened(0.45))
			_poly(ci, FLAME, c + Vector2(0.0, -0.45) * r, r * 0.5, color)
		&"hail":
			_snowflake(ci, c + Vector2(0.0, -0.2) * r, r * 0.75, color)
			for x: float in [-0.55, 0.0, 0.55]:
				ci.draw_circle(c + Vector2(x, 0.8) * r, r * 0.16, light)
		&"mud":
			_drop(ci, c + Vector2(0.0, -0.1) * r, r * 0.85, color)
			ci.draw_circle(c + Vector2(-0.6, 0.8) * r, r * 0.2, color)
			ci.draw_circle(c + Vector2(0.55, 0.85) * r, r * 0.15, color)
		&"snail":
			_poly(ci, [Vector2(-0.95, 0.75), Vector2(0.9, 0.75), Vector2(0.9, 0.45), Vector2(-0.7, 0.45)], c, r, color.darkened(0.2))
			ci.draw_circle(c + Vector2(0.1, 0.0) * r, r * 0.55, color)
			ci.draw_arc(c + Vector2(0.1, 0.0) * r, r * 0.3, 0.0, TAU, 16, color.darkened(0.4), maxf(r * 0.1, 1.0))
			ci.draw_line(c + Vector2(-0.7, 0.45) * r, c + Vector2(-0.9, -0.2) * r, color.darkened(0.2), maxf(r * 0.1, 1.0))
		&"carry":
			ci.draw_circle(c + Vector2(0.0, 0.35) * r, r * 0.45, color)
			for x: float in [-0.5, 0.0, 0.5]:
				ci.draw_line(c + Vector2(x * 0.6, -0.9) * r, c + Vector2(x, -0.1) * r, color.darkened(0.25), maxf(r * 0.16, 1.0))
		&"tired":
			_zed(ci, c + Vector2(-0.3, 0.2) * r, r * 0.7, color)
			_zed(ci, c + Vector2(0.5, -0.45) * r, r * 0.45, color)
		&"eye":
			var pts: Array = []
			for i in 9:
				var a := PI * i / 8.0
				pts.append(Vector2(-cos(a), -sin(a) * 0.6))
			for i in range(1, 8):
				var a := PI * i / 8.0
				pts.append(Vector2(cos(a), sin(a) * 0.6))
			_poly(ci, pts, c, r, color)
			ci.draw_circle(c, r * 0.32, color.darkened(0.7))
		&"jaws":
			_poly(ci, JAW_TOP, c, r, color)
			_poly(ci, JAW_BOTTOM, c, r, color.darkened(0.15))
		&"slashes":
			for i in 3:
				var x := -0.55 + 0.55 * i
				ci.draw_line(c + Vector2(x + 0.35, -0.85) * r, c + Vector2(x - 0.35, 0.85) * r, color, maxf(r * 0.2, 1.5))
		&"tail":
			# A tail curling round from the left, a spade at its tip, and a
			# swish line behind it.
			ci.draw_arc(c + Vector2(0.1, -0.15) * r, r * 0.62, PI * 0.55, PI * 1.95, 14, color, maxf(r * 0.22, 1.5))
			_poly(ci, [Vector2(0.62, -0.42), Vector2(0.95, -0.05), Vector2(0.62, 0.2), Vector2(0.5, -0.08)], c, r, color)
			ci.draw_arc(c + Vector2(0.1, -0.15) * r, r * 0.95, PI * 0.65, PI * 1.1, 8, color.darkened(0.3), maxf(r * 0.1, 1.0))
		&"fallen":
			# A figure lying on its back, stars over its head.
			ci.draw_circle(c + Vector2(-0.6, 0.35) * r, r * 0.22, color)
			ci.draw_line(c + Vector2(-0.4, 0.4) * r, c + Vector2(0.45, 0.4) * r, color, maxf(r * 0.22, 1.5))
			ci.draw_line(c + Vector2(0.45, 0.4) * r, c + Vector2(0.85, 0.15) * r, color, maxf(r * 0.16, 1.2))
			ci.draw_line(c + Vector2(0.45, 0.4) * r, c + Vector2(0.9, 0.55) * r, color, maxf(r * 0.16, 1.2))
			for k in 3:
				var at := c + Vector2(-0.75 + 0.35 * k, -0.35 - 0.15 * (k % 2)) * r
				ci.draw_line(at - Vector2(0.12, 0.0) * r, at + Vector2(0.12, 0.0) * r, color, maxf(r * 0.08, 1.0))
				ci.draw_line(at - Vector2(0.0, 0.12) * r, at + Vector2(0.0, 0.12) * r, color, maxf(r * 0.08, 1.0))
		&"wings":
			# Two wings spread up and out, and gust lines blown down under them.
			for s: float in [-1.0, 1.0]:
				_poly(ci, [Vector2(0.08 * s, -0.2), Vector2(0.5 * s, -0.85), Vector2(0.95 * s, -0.6), Vector2(0.75 * s, -0.3),
						Vector2(0.55 * s, -0.15), Vector2(0.35 * s, -0.05)], c, r, color)
			for i in 3:
				var x := -0.5 + 0.5 * i
				ci.draw_line(c + Vector2(x, 0.2) * r, c + Vector2(x - 0.12, 0.9) * r, color.darkened(0.25), maxf(r * 0.14, 1.2))
		&"pick":
			ci.draw_line(c + Vector2(-0.75, 0.85) * r, c + Vector2(0.35, -0.35) * r, color.darkened(0.3), maxf(r * 0.2, 1.5))
			_poly(ci, [Vector2(-0.35, -0.85), Vector2(0.2, -0.65), Vector2(0.65, -0.2), Vector2(0.9, 0.35),
					Vector2(0.45, -0.05), Vector2(-0.05, -0.45)], c, r, color)
		&"waves":
			ci.draw_circle(c + Vector2(-0.65, 0.0) * r, r * 0.2, color)
			for i in 3:
				ci.draw_arc(c + Vector2(-0.65, 0.0) * r, r * (0.5 + 0.38 * i), -0.75, 0.75, 10, color, maxf(r * 0.13, 1.0))
		&"eye":
			# An almond eye with a slit pupil.
			var lid := PackedVector2Array()
			for i in 16:
				var a := TAU * i / 16.0
				lid.append(c + Vector2(cos(a) * 0.95, sin(a) * 0.5) * r)
			ci.draw_colored_polygon(lid, color)
			ci.draw_circle(c, r * 0.36, color.darkened(0.6))
			_poly(ci, [Vector2(0.0, -0.34), Vector2(0.09, 0.0), Vector2(0.0, 0.34), Vector2(-0.09, 0.0)], c, r, light)
		&"meat":
			ci.draw_line(c + Vector2(-0.65, 0.65) * r, c + Vector2(0.1, -0.1) * r, Color(0.95, 0.92, 0.85), maxf(r * 0.22, 1.5))
			ci.draw_circle(c + Vector2(-0.75, 0.55) * r, r * 0.16, Color(0.95, 0.92, 0.85))
			ci.draw_circle(c + Vector2(-0.55, 0.78) * r, r * 0.16, Color(0.95, 0.92, 0.85))
			ci.draw_circle(c + Vector2(0.25, -0.25) * r, r * 0.6, color)
		_:
			ci.draw_circle(c, r * 0.7, color)
			ci.draw_circle(c + Vector2(-0.25, -0.25) * r, r * 0.22, light)


## A dark pie over a slot showing `fraction` (0..1) of a cooldown still to
## go, shrinking clockwise from the top.
static func sweep(ci: CanvasItem, c: Vector2, r: float, fraction: float, color: Color = Color(0, 0, 0, 0.6)) -> void:
	if fraction >= 1.0:
		ci.draw_circle(c, r, color)
		return
	var pts := sweep_points(c, r, fraction)
	if not pts.is_empty():
		ci.draw_colored_polygon(pts, color)


## Shortest arc (px) a cooldown pie is drawn with: a thinner sliver cannot be
## triangulated (Godot logs an error each time, at the end of a cooldown).
const SWEEP_MIN_ARC := 1.0


## The pie's outline for `sweep` (centre first), or empty when there is
## nothing to draw or the sliver is too thin to fill.
static func sweep_points(c: Vector2, r: float, fraction: float) -> PackedVector2Array:
	var f := minf(fraction, 1.0)
	if f <= 0.0 or TAU * f * r < SWEEP_MIN_ARC:
		return PackedVector2Array()
	var pts := PackedVector2Array([c])
	var steps := maxi(ceili(32.0 * f), 2)
	var start := -PI * 0.5 + TAU * (1.0 - f)
	for i in steps + 1:
		var a := start + TAU * f * i / steps
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


## A ring of `fraction` (0..1) from the top, clockwise, over a dark full ring.
static func ring(ci: CanvasItem, c: Vector2, r: float, width: float, fraction: float, color: Color, back: Color = Color(0, 0, 0, 0.55)) -> void:
	ci.draw_arc(c, r, 0.0, TAU, 48, back, width, true)
	if fraction > 0.0:
		var steps := maxi(ceili(48.0 * fraction), 2)
		ci.draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(fraction, 0.0, 1.0), steps, color, width, true)


static func _poly(ci: CanvasItem, pts: Array, c: Vector2, r: float, color: Color) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(c + p * r)
	ci.draw_colored_polygon(out, color)


static func _snowflake(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	var w := maxf(r * 0.14, 1.0)
	for i in 3:
		var dir := Vector2.from_angle(PI * 0.5 + PI * i / 3.0)
		ci.draw_line(c - dir * r, c + dir * r, color, w)
		for s: float in [-1.0, 1.0]:
			var at := c + dir * r * 0.55 * s
			var side := dir.rotated(PI / 4.0) * r * 0.3 * s
			var side2 := dir.rotated(-PI / 4.0) * r * 0.3 * s
			ci.draw_line(at, at + side, color, w)
			ci.draw_line(at, at + side2, color, w)


static func _drop(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	ci.draw_circle(c + Vector2(0.0, 0.3) * r, r * 0.6, color)
	_poly(ci, [Vector2(0.0, -1.0), Vector2(0.56, 0.1), Vector2(-0.56, 0.1)], c, r, color)


static func _cloud(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	ci.draw_circle(c + Vector2(-0.42, 0.2) * r, r * 0.4, color)
	ci.draw_circle(c + Vector2(0.05, -0.12) * r, r * 0.52, color)
	ci.draw_circle(c + Vector2(0.48, 0.25) * r, r * 0.36, color)
	_poly(ci, [Vector2(-0.42, 0.6), Vector2(0.48, 0.61), Vector2(0.48, 0.2), Vector2(-0.42, 0.2)], c, r, color)
	var w := maxf(r * 0.1, 1.0)
	for x: float in [-0.3, 0.3]:
		ci.draw_line(c + Vector2(x, 0.75) * r, c + Vector2(x + 0.12, 0.98) * r, color, w)


static func _zed(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(-0.5, -0.5) * r, c + Vector2(0.5, -0.5) * r,
			c + Vector2(-0.5, 0.5) * r, c + Vector2(0.5, 0.5) * r])
	ci.draw_polyline(pts, color, maxf(r * 0.22, 1.5))
