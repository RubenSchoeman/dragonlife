extends AbilityScenario
## Phase 7: fire breath. A deer in the flames is hurt (20/s), set burning
## (5/s for 4 s after) and runs from the fire; a rabbit burns to death and
## leaves a corpse; fire cooks a corpse (+50 % food, once) and burns a berry
## bush bare; the bar empties while it lasts. With a renderer: pictures of
## a burning deer and a cooked corpse.
## Recharge: a portion of lizard meat and a fire pepper bush (volcanic)
## eaten bare refill the bar; plain meat does not.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 210.0


func run() -> void:
	var d := dragon()
	var fauna := session().fauna
	var p := player()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	# Open ground: a deer running from the fire meets no wall.
	session().teleport_local(open_ground() + Vector3.UP)
	check(await wait_for_landing(10.0), "The dragon stands on open ground")
	check(d.ability.id == &"fire_breath", "A fire dragon breathes fire")
	fauna.paused = true

	# A deer 8 m ahead.
	var deer := fauna.spawn(fauna_def(&"deer"), 1.0, ahead(8.0))
	var lost := await breathe_at(deer, 1.0)
	note("deer_lost_1s", lost)
	check(absf(lost - d.ability.damage_per_second) < 4.5, "A second of fire takes about 20 (%.1f)" % lost)
	check(deer.effects.is_burning(), "The deer is burning")
	check(p.ability_hits > 0 and p.last_ability_hit.contains("deer"), "The hit is counted (%d, %s)" % [p.ability_hits, p.last_ability_hit])
	check(CreatureState.capture(deer).effects & StatusEffects.BURNING, "Clients are told it burns")
	var after_breath := deer.health
	var start := deer.position
	fauna.paused = false
	if not is_headless():
		await wait_seconds(0.4)
		await look_from_side()
	await wait_seconds(2.0)
	note("deer_burnt_2s", after_breath - deer.health)
	check(after_breath - deer.health > 6.0, "It keeps burning after the breath (%.1f)" % (after_breath - deer.health))
	check(deer.state == Creature.State.FLEE, "and runs (%s)" % deer.state_name())
	# Away from where the fire last caught it: the breath's, or the burning
	# grass it ran into (which may lie beyond it, so it can run back past
	# the dragon).
	var run := deer.position - start
	var fire_at := deer.effects.hit_from
	var away := run.length() if fire_at == Vector3.INF else Vector2(deer.position.x - fire_at.x, deer.position.z - fire_at.z).length()
	note("deer_run", [start, deer.position, fire_at])
	check(run.length() > 5.0 and away > 3.0, "away from the fire (ran %.1f m, %.1f m from where it caught)" % [run.length(), away])
	fauna.remove(deer.id)
	fauna.paused = true

	# A rabbit burns to death; its corpse is credited to the dragon's fire.
	var items := world().items.items.size()
	var rabbit := fauna.spawn(fauna_def(&"rabbit"), 1.0, ahead(7.0))
	await breathe_at(rabbit, 1.5)
	check(fauna.sim.get_creature(rabbit.id) == null, "The rabbit burns to death")
	check(world().items.items.size() == items + 1, "and leaves a corpse")
	var corpse := fauna.last_corpse
	if corpse != null:
		session().remove_food(corpse.id)

	# Cooking a corpse. Put out the grass the breath set alight first: a
	# ground fire under the corpse would cook it before the breath does.
	DebugConsole.execute("fire clear")
	var deer_corpse := fauna.make_corpse(fauna_def(&"deer"), 1.0, ahead(7.0))
	var portions := deer_corpse.portions
	var cooked_before := int(session().abilities.stats.get("corpses_cooked", 0))
	aim_at(deer_corpse.position + Vector3.UP * 0.3)
	await breathe(0.5)
	check(deer_corpse.cooked, "Fire cooks a corpse")
	check(absf(deer_corpse.portions - portions * AbilityRules.COOK_BONUS) < 0.01, "worth half as much again (%.2f -> %.2f)" % [portions, deer_corpse.portions])
	await breathe(0.5)
	check(absf(deer_corpse.portions - portions * AbilityRules.COOK_BONUS) < 0.01, "only once")
	check(int(session().abilities.stats.get("corpses_cooked", 0)) == cooked_before + 1, "counted once (%s)" % [session().abilities.stats])
	if not is_headless():
		await look_from_side()
	session().remove_food(deer_corpse.id)
	fauna.paused = false

	# Burning a berry bush bare.
	var bush := find_plant(&"forest", &"berry_bush")
	check(not bush.is_empty(), "There is a berry bush in the forest")
	if not bush.is_empty():
		check(await stand_facing(bush["position"], 7.0), "The dragon stands by the bush")
		var now := session().server_seconds()
		check(session().harvest.can_eat(bush["key"], bush["def"], now), "The bush has berries")
		aim_at(bush["position"] + Vector3.UP * 0.5)
		await breathe(0.5)
		check(not session().harvest.can_eat(bush["key"], bush["def"], session().server_seconds()), "Fire burns them off")
		check(int(session().abilities.stats.get("plants_burnt", 0)) >= 1, "counted (%s)" % [session().abilities.stats])

	# Breathe until the bar is empty.
	d.vitals.energy.fill()
	var sounds := d.ensure_sounds()
	var roars := int(sounds.played.get(d.ability.sound, 0))
	d.input.ability = true
	await wait_seconds(9.0)
	check(not d.breathing and d.vitals.energy.value < AbilityRules.BREATH_MIN + 0.2, "A full bar lasts about 8 s (%.1f left)" % d.vitals.energy.value)
	roars = int(sounds.played.get(d.ability.sound, 0)) - roars
	note("breath_roars", roars)
	check(roars >= 15, "The breath roars while held (%s %d times)" % [d.ability.sound, roars])
	d.input.ability = false
	note("ability", DebugConsole.execute("ability"))
	# Recharge from its own foods.
	await check_recharge(&"lizard_meat", &"volcanic", &"fire_pepper_bush")
	check(await eat_item_energy(&"meat", 1.0) < 1.0, "Plain meat does not refill the bar")
