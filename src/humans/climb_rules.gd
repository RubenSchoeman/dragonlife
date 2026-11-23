class_name ClimbRules
extends RefCounted
## How a human climbs an ancient tree: it holds on to the wood and crawls
## over it. Forward climbs "up" the surface (straight up a trunk; out along
## the underside of a crown floor or a branch, to its edge), back climbs
## down, left and right go round. It is held at a small gap from the wood.
## Where the wood under it is a floor to stand on, it stands. Plain rules;
## the surface (`probe`) comes from AncientTreeSite.surface_at.
## See docs/design/ancient_trees.md, decision 10.

## A human grabs the wood within this of its body (m past its radius)...
const GRAB := 0.9
## ...when the way it moves points this much into the wood (cosine).
const FACE := 0.5
## Held this far off the wood (m past its radius).
const HOLD := 0.15
## Lets go when the wood is further than this (m past its radius).
const LOSE := 1.6
## Pull toward the held gap (1/s), at most PULL_MAX (m/s).
const PULL := 4.0
const PULL_MAX := 2.0
## Wood whose normal points up more than this (y) is a floor to stand on.
const STAND := 0.64
## Letting go with a jump: pushed off (m/s) and up (m/s).
const PUSH_OFF := 3.0
const PUSH_UP := 2.0
## The server allows rising this much faster than the fastest climb (m/s).
const RATE_SLACK := 0.6
## Hauling up (see `hauls`): the zone round the trunk's top reaches this far
## past the trunk (m) and this far under where the top branches leave it.
const HAUL_REACH := 3.0
const HAUL_BELOW := 12.0
## Wood whose normal points down more than this (y) blocks the way up.
const OVERHANG := -0.3
## A haul ends this close to its spot on the crown floor (m).
const HAUL_DONE := 0.6


## Whether a human moving `dir` (world, flat) grabs the wood whose surface
## `probe` describes ({gap, normal, out}; gap past the body's radius).
static func grabs(probe: Dictionary, dir: Vector3) -> bool:
	if probe.is_empty() or float(probe["gap"]) > GRAB:
		return false
	var n: Vector3 = probe["normal"]
	var into := Vector3(-n.x, 0.0, -n.z)
	if into.length() < 0.3 or dir == Vector3.ZERO:
		return false
	return Vector3(dir.x, 0.0, dir.z).normalized().dot(into.normalized()) >= FACE


## Whether a climber here has let go (the wood too far, or none).
static func lost(probe: Dictionary) -> bool:
	return probe.is_empty() or float(probe["gap"]) > LOSE


## Whether the wood here is a floor to stand on.
static func is_floor(probe: Dictionary) -> bool:
	return not probe.is_empty() and (probe["normal"] as Vector3).y > STAND


## "Up" along the surface: the world's up laid on it; where that is
## nothing (under or on a flat), outward from the trunk (`out`).
static func up_along(normal: Vector3, out: Vector3) -> Vector3:
	var u := Vector3.UP - normal * normal.y
	if u.length() > 0.2:
		return u.normalized()
	var o := out - normal * normal.dot(out)
	return o.normalized() if o.length() > 0.01 else u.normalized()


## The climber's velocity: `forward` (−1..1) up or down the surface, `side`
## (−1..1) round it, at `speed` (m/s), plus the pull to the held gap.
static func velocity(probe: Dictionary, forward: float, side: float, speed: float) -> Vector3:
	var n: Vector3 = probe["normal"]
	var u := up_along(n, probe["out"])
	var right := (-n).cross(u).normalized()
	var v := (u * forward + right * side).limit_length(1.0) * speed
	var pull := clampf((float(probe["gap"]) - HOLD) * PULL, -PULL_MAX, PULL_MAX)
	return v - n * pull


## Whether a climber pressing up hauls itself up through the branches to
## the crown floor: in the haul zone (`probe.haul`) and under wood that
## blocks the way up (or already hauling). The branches round the trunk's
## top are too tangled to crawl over; the haul goes straight through them
## at the climb speed. See docs/design/ancient_trees.md, decision 10.
static func hauls(probe: Dictionary, forward: float, hauling: bool) -> bool:
	if probe.is_empty() or not bool(probe.get("haul", false)) or forward <= 0.0:
		return false
	return hauling or (probe["normal"] as Vector3).y < OVERHANG


## Whether `p` (tree frame) is in `shape`'s haul zone: round the trunk,
## from HAUL_BELOW under the top branches up to the crown floor.
static func in_haul_zone(shape: AncientTreeShape, p: Vector3) -> bool:
	var top := shape.crown_floor()
	if p.y < top - shape.def.branch_drop - HAUL_BELOW or p.y > top + 0.5:
		return false
	return Vector2(p.x, p.z).length() <= shape.trunk_radius_at(minf(p.y, top)) + HAUL_REACH


## Fastest climb of any kind of ancient tree (m/s), for the server's check.
static func fastest_climb() -> float:
	var top := 0.0
	for def: AncientTreeDef in ContentRegistry.all("ancient_trees"):
		top = maxf(top, def.climb_speed)
	return top


## Whether a climber rising at `rate` (smoothed m/s) is believable.
static func rate_ok(rate: float) -> bool:
	return rate <= fastest_climb() + RATE_SLACK
