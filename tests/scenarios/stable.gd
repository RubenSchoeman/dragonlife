extends Scenario
## Phase 18 task 2: castle stables. Near a castle its tame horses stand at
## the stable, an open shed in a courtyard corner. A dragon landing by the
## stable sends them to the far side of the courtyard, never out of the
## castle. A killed horse is gone from the castle's stable for good (and
## leaves a big corpse). With a renderer: the shed with its horses, and the
## horses huddled away from the dragon.
## See docs/design/horses.md, "Tame horses".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 150.0


func _horses(site: CastleSite) -> Array[Creature]:
	var out: Array[Creature] = []
	for c: Creature in main().session.fauna.sim.creatures.values():
		if c.castle == site.id and c.def.id == CastleGarrison.HORSE and c.mount_id == 0:
			out.append(c)  # (not the riders' horses)
	return out


## How many of the stable's horses the castle's riders take.
func _ridden(site: CastleSite) -> int:
	var n := 0
	for role: Variant in site.def.garrison:
		var h := HumanDef.by_id(StringName(str(role)))
		if h != null and h.mounted:
			n += int(site.def.garrison[role])
	return mini(n, site.def.stable)


func _world(site: CastleSite, local: Vector3) -> Vector3:
	var p := site.transform() * local
	return Vector3(p.x, site.base, p.z)


func _put(p: Vector3) -> void:
	var d := dragon()
	d.global_position = Vector3(p.x, maxf(world().shape.height_at(p.x, p.z), 0.0) + 0.5, p.z)
	d.motion.velocity = Vector3.ZERO


func run() -> void:
	var w := world()
	var d := dragon()
	var fauna := main().session.fauna
	DebugConsole.execute("grow adult")
	DebugConsole.execute("garrison on")
	var site := w.castle_sites().nearest(d.global_position, 6000.0)
	check(site != null and site.def.stable > 0, "A castle with a stable nearby")
	if site == null or site.def.stable <= 0:
		return
	note("site", site.describe())
	note("info", DebugConsole.execute("castle info %s" % site.id))
	var l := site.layout()
	var near := site.centre + Vector3(250.0, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [near.x, near.z])
	await wait_for_landing(30.0)
	await wait_seconds(1.5)
	var horses := _horses(site)
	var kept := site.def.stable - _ridden(site)
	check(horses.size() == kept and kept > 0, "Its stable's horses are there (%d of %d, the riders have the rest)" % [horses.size(), kept])
	check(l.stable.has_volume(), "It has a shed")
	var shed := _world(site, l.stable.get_center())
	for c in horses:
		check(site.covers(c.position.x, c.position.z), "%s is in the castle" % c.describe())
		check(Vector2(c.position.x - shed.x, c.position.z - shed.z).length() < 12.0, "%s stands by the stable" % c.describe())
	note("garrison", DebugConsole.execute("garrison %s" % site.id))

	if not is_headless():
		var cam := camera()
		# From the gate's way (the keep may stand beside the stable).
		var toward := _world(site, l.gate) - shed
		toward.y = 0.0
		toward = toward.normalized()
		cam.global_position = shed + toward * 12.0 + Vector3.UP * 6.0
		cam.aim_at(shed + Vector3.UP * 1.2)
		await wait_frames(10)

	# The dragon lands by the stable: the horses run to the far side.
	var by := shed + (site.centre - shed).normalized() * 5.0
	by.y = site.base
	d.global_position = by + Vector3.UP * 0.2
	d.motion.velocity = Vector3.ZERO
	var start := {}
	for c in horses:
		start[c.id] = Vector2(c.position.x - by.x, c.position.z - by.z).length()
	var waited := 0.0
	var outside := 0
	while waited < 8.0:
		await wait_seconds(0.1)
		waited += 0.1
		d.vitals.health.fill()  # the garrison fights it
		d.global_position = by + Vector3.UP * 0.2
		for c in _horses(site):
			if not site.covers(c.position.x, c.position.z):
				outside += 1
	check(outside == 0, "No horse leaves the castle")
	var far := 0
	var dists := PackedFloat32Array()
	for c in _horses(site):
		var dist := Vector2(c.position.x - by.x, c.position.z - by.z).length()
		dists.append(dist)
		if dist > maxf(float(start.get(c.id, 0.0)) + 8.0, 15.0):
			far += 1
	note("horse_distances_m", dists)
	var told := PackedStringArray()
	for c in _horses(site):
		told.append("%s goal %s blocked %s speed %.1f" % [c.describe(), c.goal, c.blocked, c.speed])
	note("horses", told)
	check(far == horses.size(), "Every horse ran off across the courtyard (%d of %d)" % [far, horses.size()])
	if not is_headless():
		var cam := camera()
		cam.global_position = site.centre + Vector3.UP * 32.0 + (site.centre - by).normalized() * 4.0
		cam.aim_at(site.centre)
		for i in 10:
			d.vitals.health.fill()  # the garrison fights it
			await wait_frames(1)
		d.vitals.health.fill()

	# Kill one: the stable has one fewer, for good.
	var g: CastleGarrison = fauna.garrisons.garrison_of(site)
	var victim: Creature = _horses(site)[0]
	var corpse_before := fauna.last_corpse
	fauna.damage(victim.id, 10000.0, -d.net_id)
	for i in 3:
		d.vitals.health.fill()
		await wait_seconds(0.1)
	check(not fauna.sim.creatures.has(victim.id), "The horse is dead")
	var corpse := fauna.last_corpse
	check(corpse != null and corpse != corpse_before and corpse.total_food() > 50.0, "It leaves a big corpse (%.0f food)" % (corpse.total_food() if corpse != null else 0.0))
	check(g.count(CastleGarrison.HORSE) == site.def.stable - 1, "The stable has one fewer (%d)" % g.count(CastleGarrison.HORSE))
	check(g.lost() == 0.0 or g.lost() < 0.2, "A dead horse is no loss of people")
	# (`tp` would move the free camera after a screenshot: put the dragon.)
	_put(site.centre + Vector3(2000.0, 0.0, 0.0))
	await wait_seconds(1.5)
	check(_horses(site).is_empty(), "Far away, the horses are folded back")
	_put(near)
	await wait_seconds(1.5)
	check(_horses(site).size() == kept - 1, "Back: still one fewer (%d)" % _horses(site).size())
	DebugConsole.execute("killall")
