extends Scenario
## Owner request 2026-11-26: big cats climb trees, ancient ones too
## (CatClimb). A leopard is sent up a plain tree near the dragon
## (`catclimb`): it climbs up into the crown, rests, and comes down
## (`catclimb down`). Then at an ancient tree (`tptree foot`) it climbs the
## trunk to the crown floor and starts back down. Screenshots: `plain`,
## `trunk`, `crown`.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const START_STAGE := &"adult"


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var d := dragon()
	var s := main().session
	var fauna := s.fauna
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	DebugConsole.execute("creative on")
	var leopard := ContentRegistry.get_def("fauna", &"leopard") as FaunaDef

	# A plain tree near the dragon.
	var tree := {}
	var here := d.global_position
	for ring in 12:
		for k in 8:
			var a := TAU * k / 8.0
			var p := here + Vector3(cos(a), 0.0, sin(a)) * 25.0 * ring
			p.y = world().shape.height_at(p.x, p.z)
			tree = fauna.sim.terrain.rest_tree(p)
			if not tree.is_empty() and tree["site"] == null:
				break
			tree = {}
		if not tree.is_empty():
			break
	check(not tree.is_empty(), "A climbable tree near the dragon")
	if tree.is_empty():
		return
	var foot: Vector3 = tree["foot"]
	var top: Vector3 = tree["top"]
	var cat := fauna.spawn(leopard, 1.0, _ground(foot + Vector3(8.0, 0.0, 0.0)))
	var id := cat.id
	note("plain_tree", DebugConsole.execute("catclimb"))
	var t := 0.0
	while t < 40.0 and not CatClimb.resting(cat):
		await wait_seconds(0.25)
		t += 0.25
	check(CatClimb.resting(cat), "The leopard walked to the tree and climbed it (%.1f s)" % t)
	check(absf(cat.position.y - top.y) < 0.05 and top.y - foot.y > 2.0, "It rests %.1f m up, in the crown" % (cat.position.y - foot.y))
	if not is_headless():
		var cam := camera()
		cam.global_position = cat.position + Vector3(6.0, 0.5, 6.0)
		cam.look_at(cat.position)
		await wait_seconds(0.6)
	await wait_seconds(2.0)
	check(CatClimb.resting(cat) and fauna.sim.get_creature(id) != null, "It stays up there resting")
	DebugConsole.execute("catclimb down")
	t = 0.0
	while t < 20.0 and CatClimb.in_tree(cat):
		await wait_seconds(0.25)
		t += 0.25
	var g := world().shape.height_at(cat.position.x, cat.position.z)
	check(not CatClimb.in_tree(cat) and absf(cat.position.y - g) < 0.6 and cat.position.distance_to(foot) < 3.0,
			"It came down to the foot (%.1f s; %.1f m off the ground, %.1f m from the foot)" % [t, cat.position.y - g, cat.position.distance_to(foot)])
	fauna.remove(id)

	# An ancient tree (the dragon goes: animals are drawn round it).
	d = dragon()
	note("tptree", DebugConsole.execute("tptree foot"))
	await wait_for_landing(30.0)
	var site := world().ancient_trees().nearest(d.global_position, 8000.0)
	check(site != null, "An ancient tree")
	if site != null:
		check(site.flat_distance(d.global_position) < 200.0, "The dragon is at its foot (%.0f m)" % site.flat_distance(d.global_position))
	if site == null:
		return
	var out := site.to_world(Vector3(site.shape.trunk_radius_at(0.0) + 14.0, 0.0, 0.0))
	cat = fauna.spawn(leopard, 1.0, _ground(out))
	id = cat.id
	note("ancient", DebugConsole.execute("catclimb ancient"))
	var floor_y := site.to_world(Vector3(0.0, site.shape.crown_floor(), 0.0)).y
	var shot := false
	t = 0.0
	var t0 := game_msec()
	var y0 := cat.position.y
	while t < 150.0 and not CatClimb.resting(cat):
		await wait_seconds(0.25)
		t += 0.25
		if is_equal_approx(fmod(t, 10.0), 0.0):
			note("climb_%d" % int(t), [snappedf(cat.position.y - y0, 0.1), cat.tree_climb, (game_msec() - t0) / 1000.0, Engine.get_frames_per_second()])
		if not shot and cat.tree_climb > 0 and cat.position.y > site.foot.y + 20.0 and not is_headless():
			shot = true
			var cam := camera()
			var away := (Vector3(cat.position.x, 0.0, cat.position.z) - Vector3(site.foot.x, 0.0, site.foot.z)).normalized()
			cam.global_position = cat.position + away * 16.0 + Vector3.UP * 3.0
			cam.look_at(cat.position)
			await wait_seconds(0.4)
	note("climb_seconds", t)
	check(CatClimb.resting(cat), "The leopard climbed the ancient tree (%.0f s)" % t)
	check(absf(cat.position.y - floor_y) < 0.5, "It rests on the crown floor (%.1f m up)" % (cat.position.y - site.foot.y))
	if not is_headless():
		var cam := camera()
		var out2 := (Vector3(cat.position.x, 0.0, cat.position.z) - Vector3(site.foot.x, 0.0, site.foot.z)).normalized()
		cam.global_position = cat.position + out2 * 8.0 + Vector3.UP * 4.0
		cam.look_at(cat.position)
		await wait_seconds(0.6)
	DebugConsole.execute("catclimb down")
	var from_y := cat.position.y
	await wait_seconds(6.0)
	check(cat.tree_climb < 0 and cat.position.y < from_y - 10.0, "It climbs back down the trunk (%.0f m in 6 s)" % (from_y - cat.position.y))
	fauna.remove(id)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, world().shape.height_at(p.x, p.z), p.z)
