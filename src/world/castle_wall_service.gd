class_name CastleWallService
extends RefCounted
## Server: the castles' segment damage. Dragons' claws, breath and shots
## hit walls through here; a segment that breaks turns to rubble on the
## site (`CastleSite.broken`), the castle's view is rebuilt, and the humans
## standing on it fall. See docs/design/castles.md, "Phase 20 addendum".

var session: Session
## Castle id -> CastleWalls (only castles that were hit).
var walls := {}
## For tests and the console: segments hit, segments broken, humans felled.
var stats := {"hits": 0, "breaks": 0, "fell": 0}


func _init(p_session: Session) -> void:
	session = p_session


func sites() -> CastleSites:
	return session.world.castle_sites() if session != null and session.world != null else null


func walls_of(site: CastleSite) -> CastleWalls:
	var w: CastleWalls = walls.get(site.id)
	if w == null:
		w = CastleWalls.new(site.id)
		walls[site.id] = w
	return w


## The castle whose footprint (grown by `margin`) covers world point `p`.
func site_near(p: Vector3, margin: float) -> CastleSite:
	var s := sites()
	return s.covering(p.x, p.z, margin) if s != null else null


## `seg` of `site` takes `amount` (already scaled to stone). `by`: net id of
## the dragon that hit it (0: none). Returns true when it broke.
func hit(site: CastleSite, seg: CastleSegment, amount: float, by: int = 0) -> bool:
	if amount <= 0.0 or site.is_broken(seg.index):
		return false
	stats["hits"] = int(stats["hits"]) + 1
	if not walls_of(site).hit(seg, amount):
		return false
	_break(site, seg, by)
	return true


## A claw strike of `d` (`ratio`: the player's damage_dealt). Returns the
## segments hit.
func claw(d: Dragon, ratio: float, slack: float) -> int:
	var chest := d.chest()
	var site := site_near(chest, d.def.claw_reach + slack)
	if site == null:
		return 0
	var segs := CastleStrike.claw_segments(site, d.def, chest, d.motion.yaw, slack)
	for seg in segs:
		hit(site, seg, d.def.claw_damage * site.def.claw_ratio * ratio, d.net_id)
	return segs.size()


## One pass of a breath: `dmg` is the damage it does a body in this pass.
## Returns the segments hit.
func breath(d: Dragon, ab: AbilityDef, origin: Vector3, dir: Vector3, dmg: float) -> int:
	if ab.stone_ratio <= 0.0 or dmg <= 0.0:
		return 0
	var site := site_near(origin, ab.reach)
	if site == null:
		return 0
	var segs := CastleStrike.cone_segments(site, ab, origin, dir)
	for seg in segs:
		hit(site, seg, dmg * ab.stone_ratio, d.net_id)
	return segs.size()


## A shot came down at `at`: every segment in its splash (and the one it
## touched) takes `dmg` × the stone ratio. `skip`: a castle it passes
## through (its shooter's). Returns the segments hit.
func shot(ab: AbilityDef, at: Vector3, dmg: float, by: int, skip: StringName = &"") -> int:
	if ab.stone_ratio <= 0.0 or dmg <= 0.0:
		return 0
	var radius := maxf(ab.splash_radius, 0.3)
	var site := site_near(at, radius)
	if site == null or site.id == skip:
		return 0
	var segs := CastleStrike.splash_segments(site, at, radius)
	for seg in segs:
		hit(site, seg, dmg * ab.stone_ratio, by)
	return segs.size()


## The castle a shot at `at` has flown into (inside its plinth or a standing
## segment), or null. `skip`: the shooter's own castle.
func stops_shot(at: Vector3, skip: StringName = &"") -> CastleSite:
	var site := site_near(at, 0.0)
	if site == null or site.id == skip or not CastleStrike.solid_at(site, at):
		return null
	return site


## Breaks `seg` now (console, tests).
func break_now(site: CastleSite, seg: CastleSegment, by: int = 0) -> void:
	if site.is_broken(seg.index):
		return
	var w := walls_of(site)
	w.hit(seg, seg.health)
	_break(site, seg, by)


func _break(site: CastleSite, seg: CastleSegment, by: int) -> void:
	site.broken[seg.index] = true
	stats["breaks"] = int(stats["breaks"]) + 1
	var at := site.transform() * seg.bounds.get_center()
	var view := session.world.castle_layer.view_of(site.id) if session.world.castle_layer != null else null
	if view != null:
		view.set_broken(site.broken)
	session.cue(&"rock_crash", at, 1.0, clampf(seg.bounds.size.length() / 6.0, 1.0, 3.0))
	_fall(site, seg, by)


## Creatures standing on a fallen segment drop onto its rubble and are hurt.
func _fall(site: CastleSite, seg: CastleSegment, by: int) -> void:
	var fauna := session.fauna
	if fauna == null or fauna.sim == null:
		return
	for c: Creature in fauna.sim.creatures.values():
		if not c.is_alive() or c.state == Creature.State.HELD or not CastleStrike.over(site, seg, c.position):
			continue
		var ground := session.world.shape.height_at(c.position.x, c.position.z)
		var stand := CastleGround.stand(site, c.position.x, c.position.z, ground)
		var drop := c.position.y - stand
		if drop <= CastleStrike.ON_TOP:
			continue
		c.position.y = stand
		stats["fell"] = int(stats["fell"]) + 1
		var dmg := CastleStrike.fall_damage(drop, c.def.health_for(c.scale))
		if dmg > 0.0:
			fauna.damage(c.id, dmg, -by if by != 0 else 0, false)
