class_name CameraFrame
extends RefCounted
## The player's view frame (docs/design/gecko_climb.md, "The camera follows
## the dragon"): a rotation whose up is the world's, or while climbing the
## surface's, eased toward it. The camera's orbit yaw and pitch are kept in
## this frame, so the view rolls with the dragon (upside down on a ceiling)
## and its look turns with the body as it goes round a curve or a corner.
## Back at the world's up the frame settles to none, and its yaw and pitch
## are world angles again. Plain class.

## How fast (1/s) the view's up turns toward its target.
const RATE := 4.0
## Within this (rad) of the world's up, heading back there, it settles.
const SETTLE := 0.01

var q := Quaternion.IDENTITY


## The view's up (world).
func up() -> Vector3:
	return q * Vector3.UP


## True when the frame is the world's (no roll): yaw and pitch are world
## angles.
func is_level() -> bool:
	return q.is_equal_approx(Quaternion.IDENTITY)


## The look along `yaw`, `pitch` (rad) in a frame (as Basis.from_euler: yaw 0
## along -Z, + left; + pitch up).
static func dir(yaw: float, pitch: float) -> Vector3:
	return -Basis.from_euler(Vector3(pitch, yaw, 0.0)).z


## The yaw and pitch (Vector2) of direction `d`.
static func angles_of(d: Vector3) -> Vector2:
	var n := d.normalized()
	return Vector2(atan2(-n.x, -n.z), asin(clampf(n.y, -1.0, 1.0)))


## The world look of `yaw`, `pitch` in this frame.
func world_dir(yaw: float, pitch: float) -> Vector3:
	return q * dir(yaw, pitch)


## The view's basis (world) for `yaw`, `pitch` in this frame.
func basis(yaw: float, pitch: float) -> Basis:
	return Basis(q) * Basis.from_euler(Vector3(pitch, yaw, 0.0))


## Turns the up toward `target_up` (world, unit) for `delta` s. The frame is
## carried round the shortest way, so the look turns with it. Settling back
## on the world's up it becomes none, and `angles` (the yaw and pitch in the
## frame) come back as world angles; otherwise as they were.
func step(target_up: Vector3, delta: float, angles: Vector2) -> Vector2:
	var now := up()
	var target := target_up.normalized()
	var angle := now.angle_to(target)
	if target.is_equal_approx(Vector3.UP) and angle < SETTLE:
		if is_level():
			return angles
		var look := world_dir(angles.x, angles.y)
		q = Quaternion.IDENTITY
		return angles_of(look)
	if angle < 0.0001:
		return angles
	var axis := now.cross(target)
	if axis.length() < 0.0001:
		axis = q * Vector3.RIGHT  # straight over: roll over the view's side
	var turn := angle * (1.0 - exp(-RATE * delta)) if angle > SETTLE else angle
	q = (Quaternion(axis.normalized(), turn) * q).normalized()
	return angles
