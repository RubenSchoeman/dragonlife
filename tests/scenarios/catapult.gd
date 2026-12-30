extends Scenario
## Phase 17 task 3: catapults. Near a big castle its two catapults stand in
## the courtyard with two footmen each beside them. An adult dragon on the
## ground ~80 m off: the nearest catapult turns, winds up and throws stones
## that come down near it. Kill its crew: it stops. Break it: the castle
## has one catapult fewer. With a renderer: the catapult and its crew.
## See docs/design/siege.md, "Catapults".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	var w := world()
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison on")
	var site: CastleSite = null
	for s in w.castle_sites().near(d.global_position, 6000.0):
		if s.def.catapults > 0 and (site == null or s.centre.distance_to(d.global_position) < site.centre.distance_to(d.global_position)):
			site = s
	check(site != null, "A castle with catapults nearby")
	if site == null:
		return
	note("site", site.describe())
	var near := site.centre + Vector3(250.0, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [near.x, near.z])
	await wait_for_landing(30.0)
	await wait_seconds(1.5)
	var cats := _catapults(site)
	check(cats.size() == site.def.catapults, "Its catapults are there (%d)" % cats.size())
	if cats.is_empty():
		return
	for cat in cats:
		check(_crew(cat).size() == (cat.def as SiegeDef).crew, "%s has its crew" % cat.describe())
	note("siege", DebugConsole.execute("siege"))

	# Stand ~80 m out in front of one.
	var cat: Creature = cats[0]
	var spot := cat.position + cat.forward() * 80.0
	DebugConsole.execute("tp %f %f" % [spot.x, spot.z])
	await wait_for_landing(30.0)
	# The drop from 30 m glides on a way: put it on the spot.
	d.global_position = Vector3(spot.x, w.shape.height_at(spot.x, spot.z) + 0.2, spot.z)
	d.motion.velocity = Vector3.ZERO
	await wait_for_landing(10.0)
	note("dragon_from_catapult_m", d.global_position.distance_to(cat.position))
	var stones := {}  # projectile id -> [last position, creature id]
	var waited := 0.0
	var shot_pic := false
	while waited < 30.0:
		await wait_seconds(0.1)
		waited += 0.1
		d.vitals.health.fill()  # it stays to be shot at
		_track(stones)
		if not is_headless() and not shot_pic and cat.state == Creature.State.SHOOT and waited > 3.0:
			shot_pic = true
			var cam := camera()
			var side := cat.forward().cross(Vector3.UP).normalized()
			cam.global_position = cat.position + side * 5.0 - cat.forward() * 9.0 + Vector3.UP * 5.0
			cam.aim_at(cat.position + Vector3.UP * 1.5)
			await wait_frames(10)
	var mine := stones.values().filter(func(v: Array) -> bool: return v[1] == cat.id)
	note("stones", mine.size())
	check(mine.size() >= 2, "The catapult throws stones (%d in 30 s)" % mine.size())
	var nearest := INF
	var centre := CombatRules.dragon_centre(d.def, d.global_position)
	for v: Array in mine:
		nearest = minf(nearest, (v[0] as Vector3).distance_to(centre))
	note("nearest_stone_m", nearest)
	check(nearest < 12.0, "A stone comes down near the dragon (%.1f m)" % nearest)

	# Kill the crew: it stops. The castle posts free footmen to a crewless
	# catapult (GarrisonService.assign_crews, by design); one that ran in
	# made this flaky under load, so any new crewman is killed as soon as
	# he is posted.
	note("nocrew", DebugConsole.execute("siege nocrew"))
	var recrewed := 0
	recrewed += _kill_crew(cat)
	await wait_seconds(1.0)
	recrewed += _kill_crew(cat)
	_track(stones)
	var before := stones.values().filter(func(v: Array) -> bool: return v[1] == cat.id).size()
	waited = 0.0
	while waited < 15.0:
		await wait_seconds(0.1)
		waited += 0.1
		d.vitals.health.fill()
		recrewed += _kill_crew(cat)
		_track(stones)
	note("recrewed", recrewed)
	var after := stones.values().filter(func(v: Array) -> bool: return v[1] == cat.id).size()
	check(after == before, "Without its crew it throws no more (%d → %d)" % [before, after])
	check(cat.state == Creature.State.IDLE, "It stands idle (%s)" % cat.state_name())

	# Break it.
	var g := fauna.garrisons.garrison_of(site)
	var count := g.count(&"catapult")
	DebugConsole.execute("tp %f %f" % [cat.position.x + 6.0, cat.position.z + 6.0])
	note("break", DebugConsole.execute("siege break"))
	await wait_seconds(0.5)
	check(not fauna.sim.creatures.has(cat.id), "Broken, it is gone")
	check(g.count(&"catapult") == count - 1, "The castle has one catapult fewer (%d)" % g.count(&"catapult"))
	DebugConsole.execute("killall")


func _catapults(site: CastleSite) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in main().session.fauna.sim.creatures.values():
		if c.castle == site.id and c.def is SiegeDef:
			out.append(c)
	return out


func _crew(cat: Creature) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in main().session.fauna.sim.creatures.values():
		if c.post_of == cat.id:
			out.append(c)
	return out


## Kills whoever is posted to `cat` now; returns how many.
func _kill_crew(cat: Creature) -> int:
	var men := _crew(cat)
	for c in men:
		main().session.fauna.damage(c.id, 1.0e6)
	return men.size()


## Notes where each catapult stone in flight is now.
func _track(stones: Dictionary) -> void:
	for p: Projectile in main().session.abilities.projectiles.values():
		if p.ability.id == &"catapult_stone":
			stones[p.id] = [p.position, p.creature_id]
