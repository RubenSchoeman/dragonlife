class_name CastleStrike
extends RefCounted
## What of a castle a dragon's claw, breath or shot touches, and how hard a
## human falls when the wall under it breaks. Plain static rules, in the
## castle's own frame (CastleSite.to_local). See docs/design/castles.md,
## "Phase 20 addendum".

## A fall this high (m) or less does not hurt (CreatureMotion.HUMAN_DROP).
const SAFE_FALL := 2.5
## Share of full health a fall takes per metre past SAFE_FALL.
const FALL_SHARE := 0.1
## Points along a breath's axis tested against a segment.
const CONE_SAMPLES := 8
## Creatures this far over the rubble are on the fallen section (m).
const ON_TOP := 0.5


## Damage a fall of `drop` metres does to a body of `max_health`.
static func fall_damage(drop: float, max_health: float) -> float:
	return maxf(drop - SAFE_FALL, 0.0) * FALL_SHARE * max_health


## The point of `seg`'s solid boxes closest to local point `p`.
static func closest(seg: CastleSegment, p: Vector3) -> Vector3:
	var best := p
	var best_d := INF
	for box in seg.boxes:
		var q := Vector3(clampf(p.x, box.position.x, box.end.x), clampf(p.y, box.position.y, box.end.y),
				clampf(p.z, box.position.z, box.end.z))
		var d := q.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = q
	return best


## The standing segments a claw strike from `chest` (world) facing `yaw`
## reaches.
static func claw_segments(site: CastleSite, def: DragonDef, chest: Vector3, yaw: float, slack: float = 0.0) -> Array[CastleSegment]:
	var out: Array[CastleSegment] = []
	var xf := site.transform()
	var local := site.to_local(chest)
	for seg in site.layout().segments:
		if site.is_broken(seg.index):
			continue
		var at := xf * closest(seg, local)
		if CombatRules.claw_hits(def, chest, yaw, at, 0.0, slack):
			out.append(seg)
	return out


## The standing segments a breath from `origin` along `dir` (world) touches.
static func cone_segments(site: CastleSite, ab: AbilityDef, origin: Vector3, dir: Vector3) -> Array[CastleSegment]:
	var out: Array[CastleSegment] = []
	var xf := site.transform()
	var inv := xf.affine_inverse()
	for seg in site.layout().segments:
		if site.is_broken(seg.index):
			continue
		for i in CONE_SAMPLES:
			var along := origin + dir * ab.reach * float(i + 1) / float(CONE_SAMPLES)
			var at := xf * closest(seg, inv * along)
			if AbilityRules.in_cone(ab, origin, dir, at):
				out.append(seg)
				break
	return out


## The standing segments within `radius` of world point `at`.
static func splash_segments(site: CastleSite, at: Vector3, radius: float) -> Array[CastleSegment]:
	var out: Array[CastleSegment] = []
	var local := site.to_local(at)
	for seg in site.layout().segments:
		if site.is_broken(seg.index):
			continue
		if closest(seg, local).distance_to(local) <= radius:
			out.append(seg)
	return out


## Whether world point `p` is inside the plinth or a standing segment.
static func solid_at(site: CastleSite, p: Vector3) -> bool:
	var local := site.to_local(p)
	if CastleMeshes.plinth_box(site).has_point(local):
		return true
	for seg in site.layout().segments:
		if site.is_broken(seg.index) or not seg.bounds.grow(0.01).has_point(local):
			continue
		for box in seg.boxes:
			if box.has_point(local):
				return true
	return false


## Whether world point `p` is over `seg`'s ground (x, z).
static func over(site: CastleSite, seg: CastleSegment, p: Vector3) -> bool:
	var local := site.to_local(p)
	var b := seg.bounds
	return local.x >= b.position.x and local.x <= b.end.x and local.z >= b.position.z and local.z <= b.end.z
