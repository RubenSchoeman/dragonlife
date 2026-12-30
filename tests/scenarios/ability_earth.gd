extends AbilityScenario
## Phase 7: rock spit, played as an earth dragon. A rock knocks a crater
## where it lands (one dig op); a rock on a deer hits it for 45 and stops
## there; a goat next to the landing point is hurt by the splash; holding Q
## while digging digs bigger, faster bites paid from the bar (dig boost
## x1.6), and does not shoot. Recharge: a portion of boar meat and a
## crystal outcrop (plains) eaten bare refill the bar.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"earth"


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	var d := dragon()
	var fauna := session().fauna
	var abilities := session().abilities
	var p := player()
	var log := world().edits.edit_log
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(DebugConsole.execute("ability rock_spit").contains("rock_spit"), "Switch to rock spit")
	fauna.paused = true
	d.vitals.energy.fill()

	# A shot at the ground 14 m ahead knocks a crater.
	var spot := ahead(14.0)
	aim_at(spot)
	var ops := log.size()
	await _shoot_and_wait()
	var landed := abilities.last_landing
	note("landing", landed)
	check(log.size() == ops + 1, "The rock knocks a crater: one dig op (%d -> %d)" % [ops, log.size()])
	if log.size() > ops:
		var op := log.ops[-1]
		check(absf(op.radius - d.ability.crater_radius) < 0.06, "of radius %.1f (%.1f)" % [d.ability.crater_radius, op.radius])
		check(world().voxel_sdf(op.center) > 0.0 or not world().is_area_loaded(op.center, 2.0), "The crater is air now")
	check(int(abilities.stats.get("craters", 0)) == 1, "counted (%s)" % [abilities.stats])
	var cues := session().cues
	check(cues.count(d.ability.sound) == 1 and cues.count(d.ability.hit_sound) == 1, "The shot is heard leaving and landing (%s)" % [cues.played])

	# A deer standing where the rock goes: hit for 45, the rock stops there.
	var deer := fauna.spawn(fauna_def(&"deer"), 1.0, Vector3(landed.x, 0.0, landed.z))
	var health := deer.health
	await wait_seconds(d.ability.cooldown)
	aim_at(CombatRules.centre(deer))
	ops = log.size()
	await _shoot_and_wait()
	var lost := health - (deer.health if fauna.sim.get_creature(deer.id) != null else 0.0)
	note("deer_lost", lost)
	check(absf(lost - d.ability.damage) < 0.5 or fauna.sim.get_creature(deer.id) == null, "The rock hits the deer for %.0f (%.1f)" % [d.ability.damage, lost])
	check(p.last_ability_hit.contains("deer"), "The hit is counted (%s)" % p.last_ability_hit)
	check(log.size() == ops, "A rock stopped by an animal digs no crater")
	fauna.remove(deer.id)

	# A goat a metre from where a rock lands: the splash hurts it.
	await wait_seconds(d.ability.cooldown)
	var spot2 := ahead(18.0)
	aim_at(spot2)
	await _shoot_and_wait()
	var where := abilities.last_landing
	var goat := fauna.spawn(fauna_def(&"goat"), 1.0, where + Vector3(1.2, 0.0, 0.0))
	var goat_health := goat.health
	await wait_seconds(d.ability.cooldown)
	aim_at(where)
	await _shoot_and_wait()
	note("goat_lost", goat_health - goat.health)
	note("splash_from", abilities.last_landing.distance_to(CombatRules.centre(goat)))
	check(goat.health < goat_health or fauna.sim.get_creature(goat.id) == null, "The splash hurts a goat next to the landing (%.1f m)" % abilities.last_landing.distance_to(CombatRules.centre(goat)))
	fauna.remove(goat.id)
	fauna.paused = false

	# Dig boost: dig down for 3 s without Q, then 3 s with it.
	d.vitals.energy.fill()
	d.vitals.stamina.fill()
	d.input.look_yaw = d.motion.yaw
	d.input.look_pitch = -0.6
	var plain := await _dig(3.0, false)
	var energy := d.vitals.energy.value
	var shots := p.shots
	var boosted := await _dig(3.0, true)
	note("bites_plain_3s", plain)
	note("dig_refusals", [p.refused_digs, p.last_dig_refusal])
	note("bites_boosted_3s", boosted)
	note("energy_boosted_3s", energy - d.vitals.energy.value)
	# How many bites land depends on how fast the hole leaves reach, so the
	# rate itself is checked on the rule the local and server side share.
	var rate := Engine.physics_ticks_per_second
	check(DigRules.interval_ticks(d.def, 1.6, rate) < DigRules.interval_ticks(d.def, 1.0, rate) and boosted >= plain,
			"Holding Q digs faster (%d bites, %d without)" % [boosted, plain])
	check(p.boosted_digs >= boosted - 1, "The server boosted them (%d)" % p.boosted_digs)
	var spent := energy - d.vitals.energy.value
	# Each bite costs the per-second price for the (boosted) time between bites.
	var per_bite := AbilityRules.dig_boost_cost(d.ability, d.def.dig_rate * d.ability.dig_boost, 1.0)
	check(boosted > 0 and absf(spent / boosted - per_bite) < per_bite * 0.3, "The boost costs about %.0f/s, %.1f a bite (%.1f for %d)" % [d.ability.energy_per_second, per_bite, spent, boosted])
	check(p.shots == shots, "and shoots nothing")
	var last := log.ops[-1]
	check(absf(last.radius - d.def.dig_radius * d.ability.dig_boost) < 0.06, "Boosted bites are bigger (%.2f m)" % last.radius)
	note("ability", DebugConsole.execute("ability"))
	# Recharge from its own foods.
	await check_recharge(&"boar_meat", &"plains", &"crystal_outcrop")


func _shoot_and_wait() -> void:
	var d := dragon()
	var abilities := session().abilities
	var landings := abilities.landings
	d.input.ability = true
	await wait_physics_frames(2)
	d.input.ability = false
	var waited := 0.0
	while abilities.landings == landings and not abilities.projectiles.is_empty() and waited < 6.0:
		await wait_physics_frames(6)
		waited += 0.1
	await wait_physics_frames(2)


## Digs straight ahead and down for `seconds`; returns the bites taken.
func _dig(seconds: float, boost: bool) -> int:
	var d := dragon()
	var p := player()
	var side := d.global_position + Vector3(-cos(d.motion.yaw), 0.0, sin(d.motion.yaw)) * 25.0
	session().teleport_local(Vector3(side.x, world().shape.height_at(side.x, side.z) + 1.0, side.z))
	await wait_for_landing(20.0)
	var before := p.digs
	d.input.dig = true
	d.input.ability = boost
	var t_end := game_msec() + int(seconds * 1000.0)
	while game_msec() < t_end:
		# The first ground in reach, from ahead to straight down.
		d.input.dig_target = Vector3.INF
		for i in 8:
			var a := 0.4 + i * 0.16
			d.input.dig_target = d.dig_target_toward(d.chest() + d.motion.forward() * cos(a) * 4.0 + Vector3.DOWN * sin(a) * 4.0)
			if d.input.dig_target != Vector3.INF:
				break
		d.input.move = Vector2(0.0, 0.35) if d.input.dig_target == Vector3.INF else Vector2.ZERO
		await get_tree().physics_frame
	d.input.move = Vector2.ZERO
	d.input.dig = false
	d.input.ability = false
	d.input.dig_target = Vector3.INF
	await wait_physics_frames(2)
	return p.digs - before
