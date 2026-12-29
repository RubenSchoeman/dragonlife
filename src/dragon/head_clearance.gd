class_name HeadClearance
extends RefCounted
## Keeps a dragon's head and the first-person eye out of the terrain
## (owner request 2026-12-29: in first person the view saw through cave
## walls). Plain rules; DragonCamera does the physics casts.
## See docs/design/night_vision.md, "Head out of the walls".
##
## The head: when the snout would go into rock, the neck pulls in (its
## bones' offsets shrink toward the chest, `neck_scale`), quickly; it
## stretches out again slowly once the full neck would be clear.
## The eye: swept as a small sphere from inside the body to the head; it
## stops short of whatever it meets, so the near plane never enters a wall.

## How much of the neck's length can be pulled in (share).
const SHORTEN := 0.65
## Pull a second while the snout is blocked, and back out while clear.
const PULL_IN := 6.0
const PULL_OUT := 1.5
## Metres past the snout tip that must be clear (adult; scaled by size).
const MARGIN := 0.25
## Radius of the eye sphere (m): well over the near plane's corners.
const EYE_RADIUS := 0.15


## The pull after `delta` s (0 = neck out, 1 = pulled in as far as it goes):
## up while the snout is `blocked`, down only while the whole neck would
## be clear (`clear_full`), else held (no flicker at the edge).
static func step(pull: float, blocked: bool, clear_full: bool, delta: float) -> float:
	if blocked:
		return minf(pull + PULL_IN * delta, 1.0)
	if clear_full:
		return maxf(pull - PULL_OUT * delta, 0.0)
	return pull


## Share of the neck's offsets kept at `pull`.
static func neck_scale(pull: float) -> float:
	return 1.0 - SHORTEN * clampf(pull, 0.0, 1.0)


## Where the snout tip would be with the neck out: the drawn `tip` pushed
## away from the neck's base `base` by undoing `scale`.
static func full_tip(base: Vector3, tip: Vector3, scale: float) -> Vector3:
	return base + (tip - base) / maxf(scale, 0.05)


## The eye after a sweep from `anchor` toward `eye` that was free for
## `safe` of the way (0..1, PhysicsDirectSpaceState3D.cast_motion).
static func clear_eye(anchor: Vector3, eye: Vector3, safe: float) -> Vector3:
	return anchor.lerp(eye, clampf(safe, 0.0, 1.0))
