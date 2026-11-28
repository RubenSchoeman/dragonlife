class_name TargetRules
extends RefCounted
## Which living thing a press of R targets, and when a target is dropped
## (plain; Targeting runs it on the player's own machine). The pick is the
## body nearest the aim dot by angle (CombatRules.aim_gap, its size taken
## off) within PICK_RANGE; it is kept to KEEP_RANGE while it lives.
## See docs/design/kin.md, decision 7 and "Part c — plan".

## Farthest a press picks a target (m).
const PICK_RANGE := 80.0
## A target farther than this is dropped (m).
const KEEP_RANGE := 150.0
## How far off the aim dot (rad, the body's size taken off) still counts.
const MAX_GAP := 0.1
## A press released before this (s) is a tap; held longer, a hold.
const HOLD := 0.25


## The index of the candidate (`centres`, `radii`) nearest the aim `ray`
## (CombatRules.aim_ray) within PICK_RANGE of `from` and MAX_GAP of the dot,
## or -1. Of two the dot is on as much, the nearer wins.
static func pick(ray: Array[Vector3], from: Vector3, centres: PackedVector3Array, radii: PackedFloat32Array) -> int:
	var best := -1
	var best_gap := INF
	var best_dist := INF
	for i in centres.size():
		var dist := from.distance_to(centres[i])
		if dist > PICK_RANGE + radii[i]:
			continue
		var gap := CombatRules.aim_gap(ray, centres[i], radii[i])
		if gap > MAX_GAP:
			continue
		if gap < best_gap - 0.0001 or (absf(gap - best_gap) <= 0.0001 and dist < best_dist):
			best = i
			best_gap = gap
			best_dist = dist
	return best


## Whether a target at `at`, seen from `from`, is kept.
static func keeps(from: Vector3, at: Vector3, alive: bool) -> bool:
	return alive and from.distance_to(at) <= KEEP_RANGE


## Whether a press held `held` seconds is a hold (else a tap).
static func is_hold(held: float) -> bool:
	return held >= HOLD
