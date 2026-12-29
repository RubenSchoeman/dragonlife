extends Scenario
## Phase 30 task 5 part b: a raid on a nest in an ancient tree's crown. The
## raiders run to the trunk and climb it (archers do not), come out on the
## crown floor and go for the eggs. To keep the test short the raiders are
## put by the tree when they set out and the tree's climb is made 10 times
## faster. See docs/design/ancient_trees.md, decision 10.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const DRAGON_TYPE := &"fire"
const CLIMB_FAST := 10.0


func timeout_seconds() -> float:
	return 300.0


func _raiders() -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in main().session.fauna.sim.creatures.values():
		if c.raid != 0 and c.def is HumanDef:
			out.append(c)
	return out


func _until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await wait_physics_frames(30)
		t += 0.5
	return cond.call()


func run() -> void:
	var session := main().session
	var w := world()
	var d := dragon()
	var raids := session.raids
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison off")
	check(await wait_for_landing(60.0), "The dragon lands")

	# A tree within a castle's raid search.
	var site: AncientTreeSite = null
	var castle: CastleSite = null
	for t in w.ancient_trees().near(d.global_position, WorldCommands.TREE_LOOK):
		castle = w.castle_sites().nearest(t.foot, RaidRules.SEARCH * 0.9)
		if castle != null and t.flat_distance(castle.centre) < castle.def.raid_range * 0.95:
			site = t
			break
	check(site != null, "An ancient tree near a castle")
	if site == null:
		return
	note("site", "%s %s, castle %s %.0f m off" % [site.id, site.def.id, castle.id, site.flat_distance(castle.centre)])
	DebugConsole.execute("tptree %s crown" % site.id)
	await _until(func() -> bool: return w.tree_layer.is_in(site.id), 90.0)
	check(await wait_for_landing(30.0), "The dragon stands on the crown")
	var nest := session.nesting.add(d.player_name, d.species.id, d.global_position, 0.0, 0.6)
	session.brood.lay(nest)
	session.brood.lay(nest)
	check(session.brood.of_nest(nest.id).size() == 2, "Two eggs in the tree nest")
	# The dragon stays by its eggs (keeping them warm); raiders go for the
	# eggs first.

	raids.update()
	var t := raids.timer_of(nest.id)
	check(not t.is_empty(), "A castle will raid the tree nest (%s)" % t)
	if t.is_empty():
		return
	raids.set_next(nest.id, w.clock.seconds)
	raids.update()
	var party := raids.party_of(nest.id)
	check(not party.is_empty(), "The raiders set out (%s)" % party)
	if party.is_empty():
		return
	var speed := site.def.climb_speed
	site.def.climb_speed = speed * CLIMB_FAST
	var foot := site.foot
	var k := 0
	for c in _raiders():
		var at := site.to_world(Vector3(site.shape.trunk_radius_at(0.0) + 25.0, 0.0, 0.0).rotated(Vector3.UP, 0.4 * k))
		at.y = w.shape.height_at(at.x, at.z)
		c.position = at
		k += 1
	note("raiders", k)

	var climbed := await _until(func() -> bool:
		for c in _raiders():
			if c.climbing:
				return true
		return false, 40.0)
	check(climbed, "A raider climbs the trunk")
	var archers_climb := false
	for c in _raiders():
		if c.climbing and (c.def as HumanDef).missile_def() != null:
			archers_climb = true
	check(not archers_climb, "No archer climbs")
	var crown := site.crown_point()
	var up := await _until(func() -> bool:
		for c in _raiders():
			if not c.climbing and c.position.y > crown.y - 2.0:
				return true
		return false, 60.0)
	check(up, "A raider comes out on the crown floor")
	var heights: Array = []
	for c in _raiders():
		heights.append("%s %.0f%s" % [c.def.id, c.position.y - foot.y, " climbing" if c.climbing else ""])
	note("heights", heights)
	var struck := await _until(func() -> bool: return int(raids.party_of(nest.id).get("struck", 0)) >= 1, 60.0)
	note("deaths", session.brood.deaths)
	check(struck, "Up there it breaks an egg (%s)" % raids.party_of(nest.id))
	site.def.climb_speed = speed
