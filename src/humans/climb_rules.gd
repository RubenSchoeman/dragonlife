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


## Whether `p` (tree frame) is in `shape`'s haul zone: round the trunk and
## under the crotch, from HAUL_BELOW under the crotch up to the crown floor.
static func in_haul_zone(shape: AncientTreeShape, p: Vector3) -> bool:
	var top := shape.crown_floor()
	if p.y < shape.crotch_bottom() - HAUL_BELOW or p.y > top + 0.5:
		return false
	return Vector2(p.x, p.z).length() <= maxf(shape.trunk_radius_at(minf(p.y, top)), shape.def.floor_radius) + HAUL_REACH


# --- NPC humans (raiders) ----------------------------------------------------

## A raider starts climbing within this (m, flat) of its foot spot.
const NPC_AT_FOOT := 1.5
## A raider climbs this far off the bark (m).
const NPC_GAP := 0.6
## A target counts as up a tree this far over the ground (m).
const UP_A_TREE := 10.0


## Where a raider coming from `from` starts climbing `site`: on the ground
## by the trunk, on its side.
static func npc_foot(site: AncientTreeSite, from: Vector3, ground: float) -> Vector3:
	var local := site.to_local(from)
	var side := Vector2(local.x, local.z)
	side = side.normalized() if side.length() > 0.01 else Vector2(1.0, 0.0)
	var at := site.to_world(Vector3(side.x, 0.0, side.y) * (site.shape.trunk_radius_at(0.0) + NPC_GAP))
	at.y = ground
	return at


## A raider's climb: straight up its side of the trunk at the tree's climb
## speed (or `speed` m/s: a cat's), through the branches near the top, as a
## hauling player, then out onto the crown floor beside the trunk's top
## (`npc_at_top`).
static func npc_climb(site: AncientTreeSite, pos: Vector3, dt: float, speed: float = -1.0) -> Vector3:
	var local := site.to_local(pos)
	var side := Vector2(local.x, local.z)
	side = side.normalized() if side.length() > 0.01 else Vector2(1.0, 0.0)
	var top := site.shape.crown_floor()
	var y := minf(local.y + (speed if speed > 0.0 else site.def.climb_speed) * dt, top)
	if y >= top:
		return site.to_world(site.shape.floor_point(side))
	var r := site.shape.trunk_radius_at(y) + NPC_GAP
	return site.to_world(Vector3(side.x * r, y, side.y * r))


## The way down (a cat's): in from the crown floor to the trunk's side by
## the top, then straight down that side at `speed` m/s to `ground` (world
## height). With `foot` (world), down the side that foot is on: the line it
## came up by (the crown spot it rested on may be round the trunk from it).
static func npc_descend(site: AncientTreeSite, pos: Vector3, dt: float, speed: float, ground: float,
		foot := Vector3.INF) -> Vector3:
	var local := site.to_local(pos if foot == Vector3.INF else foot)
	if foot != Vector3.INF:
		local.y = site.to_local(pos).y
	var side := Vector2(local.x, local.z)
	side = side.normalized() if side.length() > 0.01 else Vector2(1.0, 0.0)
	var bottom := ground - site.foot.y
	var y := maxf(minf(local.y, site.shape.crown_floor()) - speed * dt, bottom)
	var r := site.shape.trunk_radius_at(maxf(y, 0.0)) + NPC_GAP
	return site.to_world(Vector3(side.x * r, y, side.y * r))


static func npc_at_top(site: AncientTreeSite, pos: Vector3) -> bool:
	return site.to_local(pos).y >= site.shape.crown_floor() - 0.01


## Fastest climb of any kind of ancient tree (m/s), for the server's check.
static func fastest_climb() -> float:
	var top := 0.0
	for def: AncientTreeDef in ContentRegistry.all("ancient_trees"):
		top = maxf(top, def.climb_speed)
	return top


## Whether a climber rising at `rate` (smoothed m/s) is believable.
static func rate_ok(rate: float) -> bool:
	return rate <= fastest_climb() + RATE_SLACK
