extends AbilityScenario
## Phase 19 task 3: knights. On a plain a knight charges an adult dragon at
## a gallop, strikes once as it passes, rides on, wheels and charges again;
## bites from the front are halved by its shield; fire hurts it far less
## than a footman; with its horse dead it fights on foot with a sword. An
## adult fighting one (a bot that flies up over each charge and comes down
## on the knight between them: a charge cannot be dodged on the ground)
## kills it but takes a beating; a juvenile standing its ground loses. On
## open ground of the test level.
## See docs/design/humans.md, "Knights".
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
## The fighting bot goes up over the lance while the horse is faster than this (m/s).
const GALLOPING := 4.0
## and flaps while less than this (m) above the knight (STRIKE_HEIGHT 3).
const SAFE_HEIGHT := 6.0


func timeout_seconds() -> float:
	return 300.0


func _pair(role: StringName, at: Vector3, yaw: float) -> Creature:
	var fauna := session().fauna
	var horse := fauna.spawn(FaunaDef.find(&"horse"), 1.0, _ground(at), 0, yaw)
	var rider := fauna.spawn(HumanDef.by_id(role), 1.0, _ground(at), fauna.sim.new_group(), yaw)
	fauna.sim.mount(rider, horse)
	return rider


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, world().shape.height_at(p.x, p.z), p.z)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Keeps the dragon standing at `at` (health refilled) for `seconds`;
## returns the health lost each time it was hit, with the knight's
## distance then: [[lost, metres], ...], plus the farthest the knight rode
## off between hits as "away".
func _stand(at: Vector3, knight: Creature, seconds: float, until_hits: int) -> Dictionary:
	var d := dragon()
	var hits := []
	var away := 0.0
	var farthest := 0.0
	var t := 0.0
	while t < seconds and hits.size() < until_hits:
		d.global_position = _ground(at) + Vector3.UP * 0.3
		d.motion.velocity = Vector3.ZERO
		var before := d.vitals.health.value
		await wait_physics_frames(1)
		t += get_physics_process_delta_time()
		var lost := before - d.vitals.health.value
		var dist := _flat(knight.position, at)
		farthest = maxf(farthest, dist)
		if lost > 5.0:
			if not hits.is_empty():
				away = maxf(away, farthest)
			hits.append([lost, dist])
			farthest = 0.0
		d.vitals.health.fill()
	return {"hits": hits, "away": away, "seconds": t}


## The dragon fights `knight` (and its horse) until the knight is dead, the
## dragon is down to `give_up` of its health, or `seconds` are over, the way
## a player would who cannot dodge a charge on the ground (the lance takes
## anything within KnightCharge.LANCE_ARC): while the knight gallops (run-up,
## charge, pass, wheel) it flies up over the lance (HumanBrain.STRIKE_HEIGHT);
## when the knight slows to wait under it, it comes down on it from the side
## or behind and bites and claws whatever is in reach, and goes up again as
## the knight rides off. Without a horse (or `fly` false: standing its
## ground) it just goes after the knight.
## Returns {"won", "lowest" (share of health), "seconds", "strikes", "hit"
## (lance strikes taken), "charges", "flights", "horse_dead", "dead"}.
func _fight(knight: Creature, seconds: float, give_up: float, fly := true) -> Dictionary:
	var d := dragon()
	var s := session()
	var fauna := s.fauna
	var horse := fauna.sim.get_creature(knight.mount_id)
	var full := d.vitals.health.max_value
	var lowest := 1.0
	var frame := 0
	var t := 0.0
	var p := player()
	var strikes0 := p.bites + p.claws
	var hit := 0
	var charges := 0
	var flights := 0
	var was_up := false
	var was := KnightCharge.NONE
	while t < seconds and knight.is_alive() and not d.vitals.dead:
		var share := d.vitals.health.value / full
		lowest = minf(lowest, share)
		if share <= give_up:
			break
		var mount := fauna.sim.get_creature(knight.mount_id)
		var target := knight.position if mount == null else mount.position
		var to := target - d.global_position
		var dist := Vector2(to.x, to.z).length()
		var in_bite := s.combat.bite_would_reach(d, knight) or (mount != null and s.combat.bite_would_reach(d, mount))
		var in_claw := s.combat.claw_would_hit(d, knight) or (mount != null and s.combat.claw_would_hit(d, mount))
		# The aim dot on whichever of rider and horse is nearer the teeth (a
		# bite takes what is nearest the dot).
		var aim := knight
		if mount != null and d.mouth().distance_to(CombatRules.centre(mount)) < d.mouth().distance_to(CombatRules.centre(knight)):
			aim = mount
		aim_dot_at(CombatRules.centre(aim))
		if knight.charge == KnightCharge.CHARGE and was != KnightCharge.CHARGE:
			charges += 1
		was = knight.charge
		var move := Vector2.ZERO
		var rise := d.global_position.y - knight.position.y
		var galloping := fly and mount != null and mount.speed > GALLOPING
		var up := galloping
		d.input.flap = false
		d.input.descend = false
		if up:
			# Over the lance before it comes: up, and drift after it.
			d.input.flap = rise < SAFE_HEIGHT
			if d.input.flap and not was_up:
				flights += 1
			move = Vector2(0.0, 1.0) if dist > 10.0 else Vector2.ZERO
		elif not in_bite:
			# It waits under us (or rides on foot): down on it.
			move = Vector2(0.0, 1.0)
			d.input.descend = d.motion.mode != DragonMode.GROUND and dist < 8.0
		was_up = up
		d.input.move = move
		d.input.sprint = move.y > 0.0 and dist > 6.0 and d.motion.mode == DragonMode.GROUND
		# A press each: a held bite would grip.
		d.input.bite = in_bite and frame % 4 < 2
		d.input.claw = in_claw and frame % 4 >= 2
		frame += 1
		var before := d.vitals.health.value
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if before - d.vitals.health.value > 15.0:
			hit += 1
	d.input.clear()
	return {"won": not knight.is_alive(), "lowest": lowest, "seconds": t,
		"strikes": p.bites + p.claws - strikes0, "hit": hit, "charges": charges, "flights": flights,
		"horse_dead": horse == null or not horse.is_alive(), "dead": d.vitals.dead}


func run() -> void:
	var d := dragon()
	var s := session()
	var fauna := s.fauna
	var w := world()
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	# Open flat ground on the test level, well clear of its blocks.
	var open := Vector2(150.0, 150.0)
	s.teleport_local(Vector3(open.x, w.shape.height_at(open.x, open.y) + 2.0, open.y))
	d.motion.mode = DragonMode.AIR
	check(await wait_for_landing(60.0), "The dragon lands on open ground")
	DebugConsole.execute("grow adult")
	DebugConsole.execute("fauna off")
	DebugConsole.execute("garrison off")
	DebugConsole.execute("killall")
	await wait_seconds(0.5)
	var home := d.global_position
	var k := HumanDef.by_id(&"knight")

	# 1. The charge: strike, ride on, wheel, strike again.
	var knight := _pair(&"knight", home + Vector3(60.0, 0.0, 0.0), PI * 0.5)
	var stood := await _stand(home, knight, 30.0, 3)
	note("charges", stood)
	var hits: Array = stood["hits"]
	check(hits.size() >= 2, "The knight charges, wheels and charges again (%d hits in %.0f s)" % [hits.size(), float(stood["seconds"])])
	for h: Array in hits:
		check(float(h[0]) <= k.charge_damage + 0.5 and float(h[0]) > k.charge_damage * 0.5, "One strike a pass, at speed (%.1f)" % float(h[0]))
	check(float(stood["away"]) > 15.0, "Between strikes it rides off and comes again (%.0f m out)" % float(stood["away"]))
	if not is_headless():
		var cam := camera()
		cam.global_position = home + Vector3(0.0, 4.0, 18.0)
		cam.aim_at(knight.position + Vector3.UP)
		await wait_frames(5)
		main().set_freecam(false)
	DebugConsole.execute("killall")
	await wait_seconds(0.5)

	# 2. The shield and the plate: bites from the front halved; fire hurts
	# it far less than a footman.
	fauna.paused = true
	var front_knight := fauna.spawn(k, 1.0, _ground(home + Vector3(30.0, 0.0, 0.0)), 0, PI * 0.5)
	var back_knight := fauna.spawn(k, 1.0, _ground(home + Vector3(-30.0, 0.0, 0.0)), 0, PI * 0.5)
	# (yaw PI/2 faces -x: the first faces the dragon, the second away.)
	var bite := d.def.bite_damage
	var hf := front_knight.health
	fauna.damage(front_knight.id, bite, -d.net_id, false, d.global_position)
	var hb := back_knight.health
	fauna.damage(back_knight.id, bite, -d.net_id, false, d.global_position)
	var front := hf - front_knight.health
	var back := hb - back_knight.health
	note("bite_front_back", [front, back])
	check(back > bite * 0.35 and back < bite * 0.55, "Plate takes over half a bite (%.1f of %.1f)" % [back, bite])
	check(absf(front - back * (1.0 - k.shield_block)) < 0.5, "and the shield half of the rest from the front (%.1f)" % front)
	DebugConsole.execute("killall")
	await wait_physics_frames(2)
	d.vitals.health.fill()
	var burnt_knight := fauna.spawn(k, 1.0, ahead(7.0), 0, d.motion.yaw)
	var burnt_knight_lost := await breathe_at(burnt_knight, 1.0)
	DebugConsole.execute("killall")
	await wait_physics_frames(2)
	d.vitals.energy.fill()
	var footman := fauna.spawn(HumanDef.by_id(&"footman"), 1.0, ahead(7.0), 0, d.motion.yaw)
	var footman_lost := await breathe_at(footman, 1.0)
	note("fire_knight_footman", [burnt_knight_lost, footman_lost])
	check(burnt_knight_lost > 0.0 and burnt_knight_lost < footman_lost * 0.35, "Fire hurts a knight little (%.1f a second; a footman %.1f)" % [burnt_knight_lost, footman_lost])
	DebugConsole.execute("killall")
	await wait_physics_frames(2)
	fauna.paused = false

	# 3. Its horse killed, it fights on foot with a sword.
	knight = _pair(&"knight", home + Vector3(6.0, 0.0, 0.0), PI * 0.5)
	fauna.damage(knight.mount_id, 1.0e6, -d.net_id)
	await wait_physics_frames(2)
	check(knight.is_alive() and knight.mount_id == 0, "Its horse dead, the knight is on foot")
	var swords := []
	var t := 0.0
	while t < 15.0 and swords.size() < 2:
		d.global_position = _ground(home) + Vector3.UP * 0.3
		d.motion.velocity = Vector3.ZERO
		var before := d.vitals.health.value
		await wait_physics_frames(1)
		t += get_physics_process_delta_time()
		if before - d.vitals.health.value > 3.0:
			swords.append(before - d.vitals.health.value)
		d.vitals.health.fill()
	note("sword", {"hits": swords, "seconds": t})
	check(swords.size() >= 2, "It walks up and strikes with its sword (%d in %.0f s)" % [swords.size(), t])
	for h: float in swords:
		check(h <= k.foot_damage + 0.5, "a sword cut, not a lance (%.1f)" % h)
	if not is_headless():
		var cam := camera()
		cam.global_position = knight.position + Vector3(0.0, 2.5, 6.0)
		cam.aim_at(knight.position + Vector3.UP)
		await wait_frames(5)
		main().set_freecam(false)
	DebugConsole.execute("killall")
	await wait_seconds(0.5)

	# 4. An adult against a knight: it wins, with real effort.
	DebugConsole.execute("setvital stamina 1000")
	d.vitals.health.fill()
	knight = _pair(&"knight", home + Vector3(70.0, 0.0, 0.0), PI * 0.5)
	var adult := await _fight(knight, 120.0, 0.05)
	note("adult_fight", adult)
	check(bool(adult["won"]), "An adult kills the knight (%.0f s, %d strikes, horse dead %s)" % [float(adult["seconds"]), int(adult["strikes"]), str(adult["horse_dead"])])
	check(float(adult["lowest"]) < 0.75, "but takes a beating (down to %.0f %% health)" % (float(adult["lowest"]) * 100.0))
	check(float(adult["lowest"]) > 0.05, "and lives (lowest %.0f %%)" % (float(adult["lowest"]) * 100.0))
	DebugConsole.execute("killall")
	await wait_seconds(0.5)

	# 5. A juvenile against a knight: standing its ground, it loses. (Flying
	# up it only keeps out of reach.) Back home first: the adult's fight wandered.
	DebugConsole.execute("grow juvenile")
	s.teleport_local(_ground(home) + Vector3.UP * 0.5)
	await wait_seconds(0.5)
	DebugConsole.execute("setvital stamina 1000")
	d.vitals.health.fill()
	knight = _pair(&"knight", home + Vector3(40.0, 0.0, 0.0), PI * 0.5)
	var young := await _fight(knight, 120.0, 0.1, false)
	note("juvenile_fight", young)
	note("knight_left", knight.health)
	check(not bool(young["won"]) and (bool(young["dead"]) or float(young["lowest"]) <= 0.1), "A juvenile loses (dead %s, down to %.0f %%; the knight has %.0f of %.0f)" % [str(young["dead"]), float(young["lowest"]) * 100.0, knight.health, k.max_health])
	d.vitals.health.fill()
	DebugConsole.execute("killall")
