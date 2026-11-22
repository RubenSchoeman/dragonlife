class_name FarmBuildingService
extends RefCounted
## The farms' building damage: house, barn, well, the yard fence and the
## pens' fences and gates. On the server, dragons' claws, breath and shots
## hit them through here (every elemental attack, by AbilityDef.wood_ratio);
## a segment that breaks is a heap of charred timber (`FarmSite.broken`),
## the farm's view is rebuilt, and a pen broken open loses its animals.
## Clients get the damage in the farm record. See docs/design/farms.md,
## "Phase 27".

var session: Session
## Farm id -> CastleWalls (only farms that were hit).
var walls := {}
## For tests and the console: segments hit and broken.
var stats := {"hits": 0, "breaks": 0}
## Farms not from the seed (tests); looked at after the world's.
var extra: Array[FarmSite] = []


func _init(p_session: Session) -> void:
	session = p_session


func sites() -> FarmSites:
	return session.world.farm_sites() if session != null and session.world != null else null


func walls_of(site: FarmSite) -> CastleWalls:
	var w: CastleWalls = walls.get(site.id)
	if w == null:
		w = CastleWalls.new(site.id)
		walls[site.id] = w
	return w


## Walls version of a farm (0: never hit): part of the farm record's version.
func version_of(id: StringName) -> int:
	var w: CastleWalls = walls.get(id)
	return w.version if w != null else 0


## The farm whose yard (grown by `margin`) covers world point `p`, or null.
func site_near(p: Vector3, margin: float) -> FarmSite:
	var s := sites()
	var f := s.covering(p.x, p.z, margin) if s != null else null
	if f != null:
		return f
	for e in extra:
		if e.covers(p.x, p.z, margin):
			return e
	return null


## The farm with this id (the world's or an extra one), or null.
func by_id(id: StringName) -> FarmSite:
	for e in extra:
		if e.id == id:
			return e
	var s := sites()
	return s.by_id(id) if s != null else null


## `seg` of `site` takes `amount` (already scaled to wood). Returns true
## when it broke.
func hit(site: FarmSite, seg: CastleSegment, amount: float) -> bool:
	if amount <= 0.0 or site.broken.has(seg.index):
		return false
	stats["hits"] = int(stats["hits"]) + 1
	if not walls_of(site).hit(seg, amount):
		return false
	_break(site, seg)
	return true


## A claw strike of `d` (`ratio`: the player's damage_dealt). Returns the
## segments hit.
func claw(d: Dragon, ratio: float, slack: float) -> int:
	var chest := d.chest()
	var site := site_near(chest, d.def.claw_reach + slack)
	if site == null:
		return 0
	var segs := FarmStrike.claw_segments(site, d.def, chest, d.motion.yaw, slack)
	for seg in segs:
		hit(site, seg, d.def.claw_damage * site.def.claw_ratio * ratio)
	return segs.size()


## One pass of a breath: `dmg` is the damage it does a body in this pass.
## Returns the segments hit.
func breath(ab: AbilityDef, origin: Vector3, dir: Vector3, dmg: float) -> int:
	if ab.wood_ratio <= 0.0 or dmg <= 0.0:
		return 0
	var site := site_near(origin, ab.reach)
	if site == null:
		return 0
	var segs := FarmStrike.cone_segments(site, ab, origin, dir)
	for seg in segs:
		hit(site, seg, dmg * ab.wood_ratio)
	return segs.size()


## A shot came down at `at`: every segment in its splash (and the one it
## touched) takes `dmg` × the wood ratio. Returns the segments hit.
func shot(ab: AbilityDef, at: Vector3, dmg: float) -> int:
	if ab.wood_ratio <= 0.0 or dmg <= 0.0:
		return 0
	var radius := maxf(ab.splash_radius, 0.3)
	var site := site_near(at, radius)
	if site == null:
		return 0
	var segs := FarmStrike.splash_segments(site, at, radius)
	for seg in segs:
		hit(site, seg, dmg * ab.wood_ratio)
	return segs.size()


## The farm a shot at `at` has flown into (its terrace or a standing
## building, fence or well), or null.
func stops_shot(at: Vector3) -> FarmSite:
	var site := site_near(at, 0.0)
	if site == null or not FarmStrike.solid_at(site, at):
		return null
	return site


## Sets a farm's damage as a whole (a loaded save, or the server's word on
## a client): broken segments turn to heaps at once, with no sound.
func set_damage(site: FarmSite, damage: Dictionary) -> void:
	var w := walls_of(site)
	if w.damage == damage:
		return
	w.damage = damage.duplicate()
	w.version += 1
	var now := w.broken_in(site.layout().segments)
	for index: int in site.broken.keys():
		if not now.has(index):
			site.set_broken(index, false)
	for index: int in now:
		site.set_broken(index)
	_show(site)
	_let_out(site)


## Breaks `seg` now (console, tests).
func break_now(site: FarmSite, seg: CastleSegment) -> void:
	if site.broken.has(seg.index):
		return
	walls_of(site).hit(seg, seg.health)
	_break(site, seg)


## Adds "walls": {index: damage} to the farms.json record of every farm that
## was hit (`farms`: the farm services' records).
func add_to_save(farms: Dictionary) -> void:
	for id: StringName in walls:
		var w: CastleWalls = walls[id]
		if w.damage.is_empty():
			continue
		var record: Dictionary = farms.get(String(id), {})
		record["walls"] = w.to_save()
		farms[String(id)] = record


## Takes farms.json's content: the walls of every farm that has some.
func from_save(farms: Dictionary) -> void:
	for id: Variant in farms:
		var record: Variant = farms[id]
		if not record is Dictionary or not (record as Dictionary).has("walls"):
			continue
		var site := by_id(StringName(str(id)))
		var damage := CastleWalls.damage_from(record["walls"])
		if site != null and not damage.is_empty():
			set_damage(site, damage)


func _break(site: FarmSite, seg: CastleSegment) -> void:
	site.set_broken(seg.index)
	stats["breaks"] = int(stats["breaks"]) + 1
	_show(site)
	if session != null:
		var at := site.transform() * seg.bounds.get_center()
		session.cue(&"rock_crash", at, 0.8, clampf(seg.bounds.size.length() / 6.0, 0.6, 2.5))
	_let_out(site)


## Rebuilds the farm's view (collision and mesh) when it is in the scene.
func _show(site: FarmSite) -> void:
	var layer := session.world.farm_layer if session != null and session.world != null else null
	var view := layer.view_of(site.id) if layer != null else null
	if view != null:
		view.set_broken()


## A pen broken open loses its animals (server).
func _let_out(site: FarmSite) -> void:
	var fa := session.fauna.farm_animals if session != null and session.fauna != null else null
	if fa != null and session.is_server():
		fa.check_pens(site)
