class_name FarmStrike
extends RefCounted
## What of a farm's buildings, fences and well a dragon's claw, breath or
## shot touches: CastleStrike's tests for a FarmSite, in the farm's own
## frame (FarmSite.to_local). Plain static rules. See docs/design/farms.md,
## "Phase 27".


## The standing segments a claw strike from `chest` (world) facing `yaw`
## reaches.
static func claw_segments(site: FarmSite, def: DragonDef, chest: Vector3, yaw: float, slack: float = 0.0) -> Array[CastleSegment]:
	var out: Array[CastleSegment] = []
	var xf := site.transform()
	var local := site.to_local(chest)
	for seg in site.layout().segments:
		if site.broken.has(seg.index):
			continue
		var at := xf * CastleStrike.closest(seg, local)
		if CombatRules.claw_hits(def, chest, yaw, at, 0.0, slack):
			out.append(seg)
	return out


## The standing segments a breath from `origin` along `dir` (world) touches.
static func cone_segments(site: FarmSite, ab: AbilityDef, origin: Vector3, dir: Vector3) -> Array[CastleSegment]:
	var out: Array[CastleSegment] = []
	var xf := site.transform()
	var inv := xf.affine_inverse()
	for seg in site.layout().segments:
		if site.broken.has(seg.index):
			continue
		for i in CastleStrike.CONE_SAMPLES:
			var along := origin + dir * ab.reach * float(i + 1) / float(CastleStrike.CONE_SAMPLES)
			var at := xf * CastleStrike.closest(seg, inv * along)
			if AbilityRules.in_cone(ab, origin, dir, at):
				out.append(seg)
				break
	return out


## The standing segments within `radius` of world point `at`.
static func splash_segments(site: FarmSite, at: Vector3, radius: float) -> Array[CastleSegment]:
	var out: Array[CastleSegment] = []
	var local := site.to_local(at)
	for seg in site.layout().segments:
		if site.broken.has(seg.index):
			continue
		if CastleStrike.closest(seg, local).distance_to(local) <= radius:
			out.append(seg)
	return out


## Whether world point `p` is inside the terrace or a standing building,
## fence or the well.
static func solid_at(site: FarmSite, p: Vector3) -> bool:
	var local := site.to_local(p)
	if FarmMeshes.terrace_box(site).has_point(local):
		return true
	for seg in site.layout().segments:
		if site.broken.has(seg.index) or not seg.bounds.grow(0.01).has_point(local):
			continue
		for box in seg.boxes:
			if box.has_point(local):
				return true
	return false
