extends Scenario
## Phase 22 part B: playing a human. It starts outside a castle's gate and
## the castle's people leave it alone; it walks, runs (stamina falls; out
## of it, it walks), jumps, swims and drinks; a long fall kills it and it
## comes back at a castle gate; the save keeps it a human where it was.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := ["visual"]

const BODY := "human"
const SAVE := "scenario_human_walk"


func timeout_seconds() -> float:
	return 200.0


func _flat_speed(h: HumanBody) -> float:
	return Vector2(h.velocity.x, h.velocity.z).length()


func run() -> void:
	var session := main().session
	var w := world()
	var h := body() as HumanBody
	check(h != null, "The player plays a human")
	if h == null:
		return
	check(main().dragon == null and session.local_dragon == null, "and no dragon")
	check(DebugConsole.execute("dragon").begins_with("human"), "`dragon` says it is a human")
	DebugConsole.execute("time 10")
	DebugConsole.execute("garrison on")

	# Starts outside a castle gate.
	var site := w.castle_sites().nearest(h.global_position, 200.0)
	check(site != null, "It starts by a castle (at %s)" % h.global_position)
	check(await _wait_grounded(h, 40.0), "It stands on the ground")
	if site != null:
		var g := session.fauna.garrisons.garrison_of(site)
		check(not g.is_cleared(), "a castle still held")
		note("start_from_castle_m", CastleSites.flat(h.global_position, site.centre))
	await screenshot("start")

	# Walk.
	h.input.look_yaw = h.heading()
	h.input.move = Vector2(0.0, 1.0)
	await wait_seconds(2.0)
	note("walk_speed", _flat_speed(h))
	check(absf(_flat_speed(h) - h.def.walk_speed) < 0.4, "It walks at %.1f m/s (%.2f)" % [h.def.walk_speed, _flat_speed(h)])
	check(h.vitals.stamina.is_full(), "Walking costs no stamina")

	# Run, then out of stamina it walks.
	h.input.sprint = true
	await wait_seconds(2.0)
	note("run_speed", _flat_speed(h))
	check(absf(_flat_speed(h) - h.def.run_speed) < 0.8, "It runs at %.1f m/s (%.2f)" % [h.def.run_speed, _flat_speed(h)])
	check(h.vitals.stamina.value < h.vitals.stamina.max_value - 8.0, "Running costs stamina (%.0f)" % h.vitals.stamina.value)
	await screenshot("run")
	DebugConsole.execute("setvital stamina 0.5")
	await wait_seconds(1.5)
	check(h.vitals.exhausted, "Out of stamina it is exhausted")
	check(_flat_speed(h) < h.def.walk_speed + 0.4, "Exhausted, it walks though sprint is held (%.2f)" % _flat_speed(h))
	h.input.clear()
	DebugConsole.execute("setvital stamina 100")
	await wait_seconds(0.5)

	# Jump.
	check(await _wait_grounded(h, 10.0), "It stands still")
	var ground_y := h.global_position.y
	var before := h.vitals.stamina.value
	h.input.flap = true
	var top := ground_y
	var airborne := false
	var lowest := before
	for i in 90:
		await get_tree().physics_frame
		top = maxf(top, h.global_position.y)
		lowest = minf(lowest, h.vitals.stamina.value)
		airborne = airborne or h.motion.mode == DragonMode.AIR
	h.input.flap = false
	note("jump_height", top - ground_y)
	check(airborne, "Jump leaves the ground")
	check(top - ground_y > 0.35 and top - ground_y < 1.2, "It jumps about 0.6 m (%.2f)" % (top - ground_y))
	check(h.motion.mode == DragonMode.GROUND, "and lands")
	check(lowest < before - h.def.jump_stamina * 0.5, "A jump costs stamina (%.1f -> %.1f)" % [before, lowest])

	# The castle's people leave it alone.
	if site != null:
		var near := HumanBrain.gate_point(site, 2.0)
		DebugConsole.execute("tp %f %f" % [near.x, near.z])
		await _wait_grounded(h, 20.0)
		await wait_seconds(6.0)
		var men := 0
		var hostile := 0
		for c: Creature in session.fauna.sim.creatures.values():
			if c.castle == site.id and c.def is HumanDef:
				men += 1
				if c.state in [Creature.State.ALERT, Creature.State.CHASE, Creature.State.ATTACK, Creature.State.SHOOT]:
					hostile += 1
		note("garrison_near", men)
		check(men > 0, "The garrison is there (%d)" % men)
		check(hostile == 0, "No one of the castle raises the alarm at a human (%d did)" % hostile)
		check(h.vitals.health.is_full(), "nor hurts it")
		await screenshot("gate")

	# Swim and drink.
	var spot := w.shape.find_water(Vector2(h.global_position.x, h.global_position.z), 8.0)
	var land := w.shape.find_land(spot)
	var seaward := (spot - land).normalized()
	var deep := spot
	# From the spot itself (already 8 m deep: on the test level `find_land`
	# finds the pool's far shore, so "seaward" points out of it).
	for i in 60:
		deep = spot + seaward * (i * 5.0)
		if w.shape.water_depth_at(deep.x, deep.y) > 5.0:
			break
	note("swim_depth", w.shape.water_depth_at(deep.x, deep.y))
	check(w.shape.water_depth_at(deep.x, deep.y) > 4.0, "Deep water to swim in")
	DebugConsole.execute("tp %f %f" % [deep.x, deep.y])
	var swimming := false
	for i in 60 * 20:
		await get_tree().physics_frame
		if h.motion.mode == DragonMode.SWIM:
			swimming = true
			break
	check(swimming, "In deep water it swims")
	# Put on the bottom by `tp`: it comes up to the surface.
	for i in 60 * 20:
		await get_tree().physics_frame
		if absf(h.global_position.y - (TerrainShape.SEA_LEVEL - h.def.float_depth)) < 0.2:
			break
	await wait_seconds(1.0)
	var float_y := TerrainShape.SEA_LEVEL - h.def.float_depth
	note("swim_y", h.global_position.y)
	check(absf(h.global_position.y - float_y) < 0.3, "at the surface, feet %.1f m under (%.2f)" % [h.def.float_depth, h.global_position.y])
	DebugConsole.execute("setvital stamina 100")
	DebugConsole.execute("setvital water 40")
	h.input.look_yaw = h.heading()
	h.input.move = Vector2(0.0, 1.0)
	h.input.eat = true
	await wait_seconds(3.0)
	note("swim_speed", _flat_speed(h))
	check(absf(_flat_speed(h) - h.def.swim_speed) < 0.4, "It swims at %.1f m/s (%.2f)" % [h.def.swim_speed, _flat_speed(h)])
	check(h.vitals.stamina.value < 100.0 - h.def.swim_stamina * 1.5, "Swimming tires it (%.1f)" % h.vitals.stamina.value)
	check(h.vitals.water.value > 60.0, "It drinks the water it swims in (%.0f)" % h.vitals.water.value)
	await screenshot("swim")
	h.input.clear()

	# A long fall kills it; it comes back at a castle gate.
	DebugConsole.execute("setvital water 100")
	var high := Vector2(land.x, land.y) + (land - spot).normalized() * 30.0
	DebugConsole.execute("tp %f %f" % [high.x, high.y])
	var ground := await wait_for_ground(high.x, high.y)
	await _wait_grounded(h, 20.0)
	session.teleport_local(Vector3(high.x, ground + 40.0, high.y))
	var died := false
	for i in 60 * 10:
		await get_tree().physics_frame
		if h.vitals.dead:
			died = true
			break
	check(died, "A 40 m fall kills it (impact %.1f m/s)" % session.players.values()[0].last_fall_impact)
	await screenshot("dead")
	var dead_at := h.global_position
	await wait_seconds(Session.RESPAWN_SECONDS + 1.0)
	check(not h.vitals.dead and h.vitals.health.is_full(), "It comes back with full health")
	var back := w.castle_sites().nearest(h.global_position, 200.0)
	check(back != null, "at a castle (%s)" % h.global_position)
	note("respawn_moved_m", dead_at.distance_to(h.global_position))
	check(await _wait_grounded(h, 40.0), "standing on the ground")

	# The save keeps it a human where it was.
	session.world_save = WorldSave.new("user://saves/%s" % SAVE)
	session.world_save.world_seed = w.world_seed
	session.save_world()
	var r := WorldSave.read("user://saves/%s" % SAVE)
	check(not r.has("error"), "The save reads back (%s)" % r.get("error", ""))
	if not r.has("error"):
		var rec: Dictionary = (r["save"] as WorldSave).players.get(h.player_name, {})
		check(rec.get("body", "") == "human", "The player record says human (%s)" % rec.get("body", "?"))
		var hp: Vector3 = (rec.get("human", {}) as Dictionary).get("position", Vector3.INF)
		check(hp.distance_to(h.global_position) < 1.0, "and where it stands (%s)" % hp)
	# Back in the game under the same name: there again.
	var again := session._add_human_player(999, h.player_name)
	check(again.body.global_position.distance_to(h.global_position) < 1.0, "Joining again puts it where it was")
	session.players.erase(999)
	session._remove_body(again.body.net_id)
	session.world_save = null
	SaveCatalog.delete(SAVE, WorldSave.SAVES_DIR)


func _wait_grounded(h: HumanBody, timeout: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		if h.is_grounded() and absf(h.motion.velocity.y) < 0.01:
			return true
	return false
