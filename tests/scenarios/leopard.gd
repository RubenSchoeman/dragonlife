extends Scenario
## Owner request 2026-11-24: leopards, snow leopards and black panthers are
## friends of dragons. A leopard beside a hatchling leaves it alone; a wolf
## bites the hatchling, and the leopard goes for the wolf and kills it.
## Screenshot: the three cats side by side.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const START_STAGE := &"hatchling"


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var s := main().session
	var fauna := s.fauna
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	# The hatchling must live through the wolf's bites.
	DebugConsole.execute("creative on")
	var at := d.global_position
	var fwd := Vector3(-sin(d.motion.yaw), 0.0, -cos(d.motion.yaw))
	var side := fwd.cross(Vector3.UP)

	# A leopard next to a hatchling leaves it alone.
	var cat := fauna.spawn(ContentRegistry.get_def("fauna", &"leopard"), 1.0, _ground(at + side * 6.0))
	var cat_id := cat.id
	var went_for_dragon := [false]
	var watch := func() -> void:
		var c := fauna.sim.get_creature(cat_id)
		if c != null and c.target == -d.net_id:
			went_for_dragon[0] = true
	for i in 30:
		await wait_seconds(0.1)
		watch.call()
	check(not went_for_dragon[0], "The leopard leaves the hatchling alone")
	check(fauna.sim.get_creature(cat_id) != null and fauna.sim.get_creature(cat_id).state != Creature.State.FLEE, "and does not run from it")

	# A wolf bites the hatchling: the leopard kills the wolf.
	var wolf := fauna.spawn(ContentRegistry.get_def("fauna", &"wolf"), 1.0, _ground(at + fwd * 8.0))
	var wolf_id := wolf.id
	var bitten := false
	var t := 0.0
	while t < 40.0 and fauna.sim.get_creature(wolf_id) != null:
		await wait_seconds(0.1)
		t += 0.1
		watch.call()
		bitten = bitten or fauna.sim.dragon_foes.has(wolf_id)
	check(bitten, "The wolf bit the hatchling and became a foe of the dragons' friends")
	var c := fauna.sim.get_creature(cat_id)
	check(fauna.sim.get_creature(wolf_id) == null, "The leopard killed the wolf (%.1f s)" % t)
	note("wolf_killed_after", t)
	check(c != null, "The leopard lives")
	check(not went_for_dragon[0], "The leopard never went for the dragon")

	# The three cats side by side.
	fauna.paused = true
	var row := at + fwd * 6.0
	var i := 0
	for id: StringName in [&"leopard", &"snow_leopard", &"black_panther"]:
		var k := fauna.spawn(ContentRegistry.get_def("fauna", id), 1.0, _ground(row + side * (float(i) - 1.0) * 2.5))
		k.yaw = d.motion.yaw + PI * 0.5
		i += 1
	if c != null:
		fauna.remove(cat_id)
	await wait_seconds(0.5)
	await screenshot("cats")


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, world().shape.height_at(p.x, p.z), p.z)
