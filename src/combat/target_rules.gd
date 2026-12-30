class_name TargetRules
extends RefCounted
## Which living thing a press of R targets, and when a target is dropped
## (plain; Targeting runs it on the player's own machine). A press picks
## from the bodies in a cone round the crosshair (CombatRules.aim_ray), not
## only the one under it: each is scored by how far off the crosshair it is
## (CombatRules.aim_gap, its size taken off) and how far away, dragons
## preferred; the best scores lowest. Tapping R on the target already held
## goes on to the next best (and round again). A target is kept to
## KEEP_RANGE while it lives. Owner play-test 2026-12-27: picking a dragon
## needed near pixel-perfect aim. See docs/design/kin.md, decision 7 and
## "Forgiving targeting".

## Farthest a press picks a target (m), for a dragon without Keen senses
## (its own is DragonDef.target_range).
const PICK_RANGE := 80.0
## Dragons are picked from this far at least (m): far enough off to call one
## (EmoteRules.CALL_RANGE) before it notices the player.
const DRAGON_RANGE := 200.0
## A target farther than this is dropped (m), at PICK_RANGE; it grows with
## the pick range (`keep_range`).
const KEEP_RANGE := 150.0
## Half-angle (rad, about 17°) of the cone round the crosshair a press picks
## in, the body's size taken off.
const CONE := 0.3
## How much distance counts against angle: a body at PICK_RANGE scores as
## if it were this many cones off the crosshair.
const DIST_WEIGHT := 0.4
## A dragon's score is multiplied by this: of a dragon and an animal about
## as near the crosshair, the dragon is picked (R's orders are for dragons).
const DRAGON_WEIGHT := 0.6
## A press released before this (s) is a tap; held longer, a hold.
const HOLD := 0.25


## A candidate's score (lower is better): `gap` rad off the crosshair (size
## taken off), `dist` m away, a dragon or not.
static func score(gap: float, dist: float, dragon: bool) -> float:
	var s := gap / CONE + DIST_WEIGHT * dist / PICK_RANGE
	return s * (DRAGON_WEIGHT if dragon else 1.0)


## The indices of the candidates (`centres`, `radii`; `dragons`: which are
## dragons, may be empty) in the cone round the crosshair `ray` and within
## `reach` (m, the dragon's target_range; for a dragon `reach_to`) of `from`,
## best first.
static func rank(ray: Array[Vector3], from: Vector3, centres: PackedVector3Array, radii: PackedFloat32Array,
		dragons: PackedByteArray = PackedByteArray(), reach: float = PICK_RANGE) -> PackedInt32Array:
	var found: Array[Vector2] = []  # (score, index)
	for i in centres.size():
		var dist := from.distance_to(centres[i])
		var dragon := i < dragons.size() and dragons[i] != 0
		if dist > reach_to(dragon, reach) + radii[i]:
			continue
		var gap := CombatRules.aim_gap(ray, centres[i], radii[i])
		if gap > CONE:
			continue
		found.append(Vector2(score(gap, dist, dragon), i))
	found.sort()
	var out := PackedInt32Array()
	for f in found:
		out.append(int(f.y))
	return out


## The best candidate (as `rank`), or -1.
static func pick(ray: Array[Vector3], from: Vector3, centres: PackedVector3Array, radii: PackedFloat32Array,
		dragons: PackedByteArray = PackedByteArray()) -> int:
	var ranked := rank(ray, from, centres, radii, dragons)
	return ranked[0] if not ranked.is_empty() else -1


## What a tap of R on the target already held (index `current` in `ranked`)
## goes to: the best-ranked one not yet `visited` in this round; when all
## were, round again from the best that is not the current one; -1 when
## there is no other (the tap clears the target).
static func next(ranked: PackedInt32Array, current: int, visited: PackedInt32Array) -> int:
	for i in ranked:
		if i != current and not visited.has(i):
			return i
	for i in ranked:
		if i != current:
			return i
	return -1


## How far a target is picked (m): a dragon from DRAGON_RANGE at least.
static func reach_to(dragon: bool, reach: float) -> float:
	return maxf(reach, DRAGON_RANGE) if dragon else reach


## Whether a target at `at`, seen from `from`, is kept within `keep` m.
static func keeps(from: Vector3, at: Vector3, alive: bool, keep: float = KEEP_RANGE) -> bool:
	return alive and from.distance_to(at) <= keep


## How far a target is kept (m) for a pick range of `reach` (m): as far
## past it as KEEP_RANGE is past PICK_RANGE.
static func keep_range(reach: float) -> float:
	return reach * KEEP_RANGE / PICK_RANGE


## Whether a press held `held` seconds is a hold (else a tap).
static func is_hold(held: float) -> bool:
	return held >= HOLD
