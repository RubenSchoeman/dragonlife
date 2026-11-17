class_name CircleFlight
extends RefCounted
## A test autopilot: flies a dragon round a circle at a steady speed and
## height (console `circle`, scenario `siege`). While a dragon has one, its
## own flight rules are skipped and it moves with `velocity_at`. Plain rule:
## no scene tree. See docs/design/siege.md, "Balance (task 4)".

## How hard it steers back onto the circle (1/s).
const RADIAL_GAIN := 0.6
## How hard it holds its height (1/s), and the most it climbs or sinks (m/s).
const HEIGHT_GAIN := 1.0
const MAX_CLIMB := 10.0

var centre := Vector3.ZERO
var radius := 100.0
var speed := 10.0
## Height over the ground (or over `floor`, whichever is higher) (m).
var height := 25.0
## The lowest ground it counts (a castle's plinth top).
var floor_y := -INF
## +1 anticlockwise seen from above, −1 clockwise.
var direction := 1.0


func _init(p_centre := Vector3.ZERO, p_radius := 100.0, p_speed := 10.0, p_height := 25.0) -> void:
	centre = p_centre
	radius = maxf(p_radius, 1.0)
	speed = maxf(p_speed, 0.0)
	height = p_height


## The velocity to fly with at `pos`, where the ground is `ground_y` high.
func velocity_at(pos: Vector3, ground_y: float) -> Vector3:
	var out := Vector3(pos.x - centre.x, 0.0, pos.z - centre.z)
	var r := out.length()
	if r < 0.01:
		out = Vector3.RIGHT
		r = 0.0
	else:
		out /= r
	var tangent := Vector3(-out.z, 0.0, out.x) * direction
	var flat := tangent * speed + out * clampf((radius - r) * RADIAL_GAIN, -speed, speed)
	if flat.length() > speed and speed > 0.0:
		flat = flat.normalized() * speed
	var want_y := maxf(ground_y, floor_y) + height
	var vy := clampf((want_y - pos.y) * HEIGHT_GAIN, -MAX_CLIMB, MAX_CLIMB)
	return Vector3(flat.x, vy, flat.z)


## The yaw facing along a velocity (Dragon's forward is −Z at yaw 0).
static func yaw_of(v: Vector3, fallback: float) -> float:
	if Vector2(v.x, v.z).length() < 0.1:
		return fallback
	return atan2(-v.x, -v.z)
