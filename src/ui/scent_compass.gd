class_name ScentCompass
extends RefCounted
## The scent compass at the top of the screen: a thin arched line (a
## parabola open at the bottom) for the half circle in front of the view,
## with one fixed mark, north. Each dragon smelled is a small arch of its
## own on the line, in its direction, in its mood's colour: tall and narrow
## when near, low and wide when far. What is behind sits faint at the
## nearer end. Plain geometry here (tested); `draw` paints it for the Hud.
## See docs/design/scent_compass.md.

## The line covers this much to each side of the view's heading (rad).
const HALF_SPAN := PI * 0.5
## Sizes at HUD scale 1 (px): the line's width, the space over it, and a
## marker's height and half width at the edge of the reach and beside you.
const WIDTH := 760.0
const TOP := 52.0
const FAR_HEIGHT := 3.0
const NEAR_HEIGHT := 40.0
const FAR_HALF_WIDTH := 30.0
const NEAR_HALF_WIDTH := 13.0
const POINTS := 20
const BEHIND_ALPHA := 0.4

## How far the line's ends hang under its middle (px; 0 = a straight line;
## the `scent arch` command changes it).
static var sag := 22.0

const LINE := Color(0.96, 0.9, 0.74)
## ScentRules.Mood -> colour. Players are always grey, aggressive dragons
## red and ones that might show interest green (owner request 2027-01-01).
const COLORS: Array[Color] = [
	Color(0.62, 0.63, 0.66),  # a player
	Color(0.35, 0.65, 1.0),  # family
	Color(0.3, 0.9, 0.35),  # might show interest
	Color(0.97, 0.95, 0.88),  # takes no notice
	Color(1.0, 0.88, 0.25),  # afraid of you
	Color(1.0, 0.55, 0.12),  # warns you off
	Color(0.95, 0.16, 0.12),  # aggressive
]


## Radians clockwise from north (-Z) of a flat direction.
static func bearing(dir: Vector3) -> float:
	return atan2(dir.x, -dir.z)


## Where a bearing goes on the line for a view heading: [x in -1..1, behind].
static func place(at: float, heading: float) -> Array:
	var off := angle_difference(heading, at)
	return [clampf(off / HALF_SPAN, -1.0, 1.0), absf(off) > HALF_SPAN]


## A marker's (half width, height) at scale 1, `distance` m off.
static func marker_size(distance: float, reach: float) -> Vector2:
	var near := 1.0 - clampf(distance / maxf(reach, 1.0), 0.0, 1.0)
	return Vector2(lerpf(FAR_HALF_WIDTH, NEAR_HALF_WIDTH, near), lerpf(FAR_HEIGHT, NEAR_HEIGHT, near * near * near))


## The line's point at `x` (-1..1) on a screen `size` at HUD scale `s`.
static func line_point(x: float, size: Vector2, s: float) -> Vector2:
	var half := minf(WIDTH * s, size.x * 0.6) * 0.5
	return Vector2(size.x * 0.5 + x * half, (TOP + sag * x * x) * s)


## A marker's arch: a parabola open at the bottom, its feet on the line.
static func arch(x: float, marker: Vector2, size: Vector2, s: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var centre := line_point(x, size, s)
	var half := line_point(1.0, size, s).x - size.x * 0.5
	for i in POINTS + 1:
		var t := 2.0 * i / POINTS - 1.0
		var px := centre.x + t * marker.x * s
		var foot := line_point(clampf((px - size.x * 0.5) / half, -1.0, 1.0), size, s)
		out.append(Vector2(px, foot.y - marker.y * s * (1.0 - t * t)))
	return out


## Paints it for the local dragon `d`, seen through `camera`.
static func draw(ci: CanvasItem, size: Vector2, s: float, session: Session, d: Dragon, camera: Camera3D) -> void:
	var ahead := -camera.global_basis.z
	if Vector2(ahead.x, ahead.z).length() < 0.05:
		ahead = camera.global_basis.y
	var heading := bearing(ahead)
	_draw_line(ci, size, s)
	_draw_north(ci, size, s, heading)
	var marks: Array[Dictionary] = []
	for id: int in session.scents.smelled:
		var b: PlayerBody = session.bodies.get(id)
		if not is_instance_valid(b):
			continue
		var to := b.global_position - d.global_position
		marks.append({"dist": to.length(), "at": bearing(to), "mood": int(session.scents.smelled[id])})
	for l in session.scents.lairs:
		# The distance on the flat: a lair's height is not sent.
		var to := Vector3(l.x - d.global_position.x, 0.0, l.y - d.global_position.z)
		marks.append({"dist": to.length(), "at": bearing(to), "mood": l.z})
	# The nearest on top.
	marks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["dist"] > b["dist"])
	for m in marks:
		var spot := place(m["at"], heading)
		var color := COLORS[m["mood"]]
		var alpha := BEHIND_ALPHA if spot[1] else 1.0
		var pts := arch(spot[0], marker_size(m["dist"], session.scents.reach), size, s)
		ci.draw_polyline(pts, Color(0, 0, 0, 0.5 * alpha), 5.0 * s, true)
		ci.draw_polyline(pts, Color(color, alpha), 3.0 * s, true)


## The line's points and colours, worked out again only when the screen or
## the arch changes.
static var _line_for := []
static var _line_points := PackedVector2Array()
static var _line_shadow := PackedColorArray()
static var _line_colors := PackedColorArray()


static func _draw_line(ci: CanvasItem, size: Vector2, s: float) -> void:
	var key := [size, s, sag]
	if key != _line_for:
		_line_for = key
		_line_points.clear()
		_line_shadow.clear()
		_line_colors.clear()
		for i in 49:
			var x := i / 24.0 - 1.0
			# Fading out to both ends.
			var a := 1.0 - 0.85 * pow(absf(x), 3.0)
			_line_points.append(line_point(x, size, s))
			_line_shadow.append(Color(0, 0, 0, 0.4 * a))
			_line_colors.append(Color(LINE, 0.75 * a))
	ci.draw_polyline_colors(_line_points, _line_shadow, 4.0 * s, true)
	ci.draw_polyline_colors(_line_points, _line_colors, 1.8 * s, true)


## North: a small brass diamond on the line with an N under it.
static func _draw_north(ci: CanvasItem, size: Vector2, s: float, heading: float) -> void:
	var spot := place(0.0, heading)
	var alpha := BEHIND_ALPHA if spot[1] else 1.0
	var c := line_point(spot[0], size, s)
	var r := 6.0 * s
	var pts := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.7, 0), c + Vector2(0, r), c + Vector2(-r * 0.7, 0)])
	ci.draw_colored_polygon(pts, Color(HudStyle.BRASS_LIT, alpha))
	pts.append(pts[0])
	ci.draw_polyline(pts, Color(HudStyle.IRON, alpha), 1.2 * s, true)
	var px := maxi(roundi(14.0 * s), 9)
	HudStyle.text(ci, c + Vector2(-20.0 * s, r + px), "N", HORIZONTAL_ALIGNMENT_CENTER, 40.0 * s, px, Color(HudStyle.TEXT, alpha))
