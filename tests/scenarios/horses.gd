extends Scenario
## Phase 18 task 1: wild horses. A horse is drawn with long legs, a mane and
## a raised head (next to a deer for size); a herd runs as one from a dragon
## only one of them saw; horses outrun deer; a dead horse leaves a big corpse.
## On the flat test level, away from its blocks.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	var w := world()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	# Open flat ground east of the test level's blocks (they all lie within
	# about 65 m of the spawn).
	var open := Vector2(100.0, 0.0)
	session.teleport_local(Vector3(open.x, w.shape.height_at(open.x, open.y) + 2.0, open.y))
	d.motion.mode = DragonMode.AIR
	check(await wait_for_landing(60.0), "The dragon lands on open ground")
	note("where", DebugConsole.execute("where"))
	DebugConsole.execute("fauna off")
	DebugConsole.execute("killall")
	var horse_def := ContentRegistry.get_def("fauna", &"horse") as FaunaDef
	var deer_def := ContentRegistry.get_def("fauna", &"deer") as FaunaDef
	check(horse_def != null, "The horse is shipped content")
	if horse_def == null:
		return

	# The look: a horse beside a deer, standing still, side on.
	fauna.paused = true
	var origin := d.global_position
	var spot := w.shape.find_land(Vector2(origin.x + 120.0, origin.z))
	var at := Vector3(spot.x, w.shape.height_at(spot.x, spot.y), spot.y)
	var horse := fauna.spawn(horse_def, 1.0, at, 0, -PI * 0.5)
	var deer := fauna.spawn(deer_def, 1.0, at + Vector3(3.5, 0.0, 0.0), 0, -PI * 0.5)
	for c: Creature in [horse, deer]:
		c.state = Creature.State.GRAZE
		c.timer = 60.0
	var cam := camera()
	cam.global_position = at + Vector3(1.5, 1.6, 8.0)
	cam.look_at(at + Vector3(1.5, 1.0, 0.0))
	cam.sync_look()
	await wait_seconds(1.5)
	check(w.fauna_layer == null or w.fauna_layer.views.size() == 2, "Both animals are drawn")
	await screenshot("beside_deer")
	cam.global_position = at + Vector3(-3.0, 1.8, 3.0)
	cam.look_at(at + Vector3(0.0, 1.3, 0.0))
	cam.sync_look()
	await wait_seconds(0.5)
	await screenshot("close")
	DebugConsole.execute("killall")
	main().set_freecam(false)
	# With the free camera 120 m off, the ground under the dragon can lose
	# its collision and the dragon drop through: put it back and land it.
	session.teleport_local(origin + Vector3.UP * 2.0)
	d.motion.mode = DragonMode.AIR
	check(await wait_for_landing(60.0), "The dragon lands back on open ground")
	fauna.paused = false

	# A herd: one horse 45 m in front of the dragon sees it; the others stand
	# 110-130 m out on the far side, past their flee distance.
	var fwd := _open_direction(w, d.global_position)
	check(fwd != Vector3.ZERO, "There is open dry ground round the dragon")
	if fwd == Vector3.ZERO:
		return
	var side := fwd.cross(Vector3.UP)
	var group := fauna.sim.new_group()
	var herd: Array[Creature] = []
	var base := d.global_position + fwd * 45.0
	herd.append(fauna.spawn(horse_def, 1.0, base, group))
	for i in 4:
		var p := d.global_position + fwd * (112.0 + 4.0 * i) + side * (float(i) - 1.5) * 6.0
		herd.append(fauna.spawn(horse_def, 1.0, p, group))
	for c in herd:
		c.home = base + fwd * 40.0
	var far_start := herd[4].position.distance_to(d.global_position)
	check(far_start > horse_def.flee_distance, "The far horses start past their flee distance (%.0f m)" % far_start)
	await wait_seconds(2.0)
	var running := 0
	for c in herd:
		if c.state == Creature.State.FLEE:
			running += 1
	note("herd", {"running": running, "states": herd.map(func(c: Creature) -> String: return c.state_name())})
	check(running == herd.size(), "The whole herd runs from the dragon one of them saw (%d of %d)" % [running, herd.size()])
	main().dragon_camera.yaw = atan2(-fwd.x, -fwd.z)
	await screenshot("herd_runs")
	await wait_seconds(2.0)
	var top := 0.0
	for c in herd:
		top = maxf(top, c.speed)
	note("gallop", top)
	check(top > deer_def.run_speed, "They gallop faster than a deer runs (%.1f > %.1f m/s)" % [top, deer_def.run_speed])
	check(herd[4].position.distance_to(d.global_position) > far_start + 15.0, "The far horses get away from the dragon")
	DebugConsole.execute("killall")

	# A dead horse leaves a big corpse.
	var items_before := w.items.items.size()
	var victim := fauna.spawn(horse_def, 1.0, d.global_position + fwd * 6.0)
	fauna.damage(victim.id, 9999.0)
	await wait_seconds(0.5)
	var corpse: FoodItem = null
	for item: FoodItem in w.items.items.values():
		if item.fauna == &"horse":
			corpse = item
	check(w.items.items.size() == items_before + 1 and corpse != null, "A dead horse leaves a corpse")
	if corpse != null:
		note("corpse_food", corpse.total_food())
		check(absf(corpse.total_food() - horse_def.meat) < 1.0, "It holds %.0f food (%.0f)" % [horse_def.meat, corpse.total_food()])
		check(horse_def.mass > d.def.carry_capacity * 1.5, "Too heavy for a dragon to carry off")


## A heading along which the ground is dry and gentle for 260 m (ZERO = none).
func _open_direction(w: World, from: Vector3) -> Vector3:
	for i in 16:
		var a := TAU * i / 16.0
		var dir := Vector3(-sin(a), 0.0, -cos(a))
		var ok := true
		var last := w.shape.height_at(from.x, from.z)
		for k in range(1, 27):
			var p := from + dir * 10.0 * k
			var h := w.shape.height_at(p.x, p.z)
			if w.shape.water_depth_at(p.x, p.z) > 0.0 or absf(h - last) > 4.0:
				ok = false
				break
			last = h
		if ok:
			return dir
	return Vector3.ZERO
