class_name BloodRules
extends RefCounted
## Blood spatter on a hit: how big a burst is, how often one body may
## bleed, and who sees it. Plain rules (no scene tree); the server sends the
## bursts (Session.blood), BloodSpatter draws them. See
## docs/design/fauna.md, "Blood".

## One body bleeds at most this often (s): breath hurts every few ticks.
const EVERY := 0.15
## A burst is seen this far off (m); further, nobody is sent it.
const RANGE := 120.0
const MIN_PIECES := 6
const MAX_PIECES := 40
## Pieces per point of health lost (on top of a few for any hit).
const PIECES_PER_HURT := 0.8


## Pixels in a burst for `lost` health from a body of `size` (1 = an adult
## dragon): more for a harder hit and a bigger body.
static func pieces(lost: float, size: float) -> int:
	if lost <= 0.0:
		return 0
	var n := (4.0 + lost * PIECES_PER_HURT) * sqrt(maxf(size, 0.1))
	return clampi(roundi(n), MIN_PIECES, MAX_PIECES)


## How fast (m/s) the pixels fly from a body of `size`: [min, max].
static func speed(size: float) -> Vector2:
	var s := clampf(sqrt(maxf(size, 0.1)), 0.5, 1.5)
	return Vector2(2.0, 5.5) * s


## Whether a viewer at `viewer` sees a burst at `at`.
static func sees(at: Vector3, viewer: Vector3) -> bool:
	return at.distance_to(viewer) <= RANGE


## The peers of `viewers` (peer -> where its dragon is) that see a burst at `at`.
static func seen_by(at: Vector3, viewers: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for peer: int in viewers:
		if sees(at, viewers[peer]):
			out.append(peer)
	return out
