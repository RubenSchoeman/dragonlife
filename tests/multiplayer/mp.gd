extends Scenario
## Phase 3 multiplayer test, run by tools/run_mp_test.sh: one headless
## dedicated server and two headless bot clients (BotA, then BotB a few
## seconds later) all run this script. The server side directs the bots by
## RPC (this node is /root/ScenarioRunner/Scenario on every machine) and
## checks join, late join, seeing each other in the right place, flying,
## server teleport, refused cheating moves, range, terrain edits (sent to
## late joiners and live), growth stages and the mother as others see them,
## the mother's fight, a wild dragon that warns and hurts a bot, a part torn
## off its body, a nest built by a bot, a family (two bots pair, lay, warm,
## and one lives on as the egg with a share of its XP), levelling (XP and
## buying upgrades from a client), a human player (BotH, started late by
## the run script: it shoots BotA, is bitten and clawed, rides, earns XP,
## is killed and comes back), and leaving.

const NEAR := 1.0

## Server: reply id -> result. Bot: queued commands.
var _replies := {}
var _commands: Array[Dictionary] = []
var _next_command := 1
## Command id -> its name (for a missing reply's message).
var _asked := {}
## Server: bot name -> peer id, filled by `bot_ready`.
var _bots := {}


func timeout_seconds() -> float:
	return 600.0


func wants_fauna() -> bool:
	return true


## No mother comes until the server makes BotA young (the bots start as adults).
func wants_mother() -> bool:
	return true


func run() -> void:
	if main().config.mode == NetConfig.Mode.DEDICATED:
		await _run_server()
	else:
		await _run_bot()


# --- Server (director) --------------------------------------------------------

func _run_server() -> void:
	var session := main().session
	check(main().dragon == null, "A dedicated server should have no dragon of its own")
	# Edits before anyone joins: nothing is loaded yet, so they wait here, and
	# both bots must get them with the edit log after welcome.
	var land := world().shape.find_land(Vector2.ZERO)
	var early: Array[Vector3] = []
	for i in 3:
		var x := land.x + 26.0 + i * 3.0
		var p := Vector3(x, world().shape.height_at(x, land.y), land.y)
		session.dig_at(DigOp.remove_sphere(p, 2.5))
		early.append(p)
	check(world().edits.edit_log.size() == 3, "The server should log edits made before anyone joins")
	check(await _wait_until(func() -> bool: return _bots.has("BotA"), 60.0), "BotA should join and land")
	check(await _wait_until(func() -> bool: return _bots.has("BotB"), 60.0), "BotB should join later and land")
	if failures.size() > 0:
		return
	var a: int = _bots["BotA"]
	var b: int = _bots["BotB"]
	var pa: NetPlayer = session.players[a]
	var pb: NetPlayer = session.players[b]
	var id_a := pa.dragon.net_id
	var id_b := pb.dragon.net_id
	check(pa.dragon.global_position.distance_to(pb.dragon.global_position) > 5.0, "Players should spawn apart")

	# Late join: BotB was told about BotA, and BotA about BotB.
	await wait_seconds(1.0)
	var view_a := await ask(a, "view")
	var view_b := await ask(b, "view")
	check(_near(view_b, id_a, pa.dragon.global_position, NEAR), "BotB (late joiner) should see BotA where the server has it: %s" % _miss(view_b, id_a, pa.dragon.global_position))
	check(_near(view_a, id_b, pb.dragon.global_position, NEAR), "BotA should see BotB where the server has it: %s" % _miss(view_a, id_b, pb.dragon.global_position))
	check(_near(view_a, id_a, pa.dragon.global_position, NEAR), "The server's copy of BotA should match BotA's own dragon")

	# Each smells the other: always a player's mark on the scent compass.
	check(view_a.get("scents", {}).get(id_b, -1) == ScentRules.Mood.PLAYER and view_b.get("scents", {}).get(id_a, -1) == ScentRules.Mood.PLAYER,
			"Both bots should smell the other as a player (%s, %s)" % [view_a.get("scents"), view_b.get("scents")])

	# Weather set on the server reaches both clients at once.
	world().weather.set_override(&"rain", world().clock.seconds, 2.0)
	await wait_seconds(1.0)
	var wa := await ask(a, "view")
	var wb := await ask(b, "view")
	check(wa.get("weather") == world().weather.to_dict() and wb.get("weather") == world().weather.to_dict(),
			"Both bots should be told the weather set on the server (%s, %s)" % [wa.get("weather"), wb.get("weather")])
	world().weather.clear_override(world().clock.seconds)

	# A storm started on the server reaches both clients at once (then is
	# forgotten again, so its wind does not move the bots below).
	main().session.storms.start_storm(pa.dragon.global_position)
	await wait_seconds(1.0)
	var sa := await ask(a, "view")
	var sb := await ask(b, "view")
	check(not world().storm.to_dict().is_empty() and sa.get("storm") == world().storm.to_dict() and sb.get("storm") == world().storm.to_dict(),
			"Both bots should be told the storm started on the server (%s, %s)" % [sa.get("storm"), sb.get("storm")])
	world().storm.clear()

	# BotA flies; BotB watches it go.
	var start := pa.dragon.global_position
	var flight := ask_later(a, "fly", {"seconds": 4.0})
	await wait_seconds(2.5)
	var server_mid := pa.dragon.global_position
	view_b = await ask(b, "view")
	note("mid_flight_error_m", _distance(view_b, id_a, server_mid))
	check(_near(view_b, id_a, server_mid, 12.0), "Mid-flight, BotB should see BotA close to where the server has it: %s" % _miss(view_b, id_a, server_mid))
	check(pa.dragon.motion.mode == DragonMode.AIR, "The server should see BotA flying")
	var flown := await _reply(flight, 60.0)
	check(flown.get("landed", false), "BotA should land after its flight")
	await wait_seconds(1.0)
	var landed := pa.dragon.global_position
	note("flight_m", start.distance_to(landed))
	check(start.distance_to(landed) > 40.0, "BotA should have flown more than 40 m (got %.0f)" % start.distance_to(landed))
	view_a = await ask(a, "view")
	view_b = await ask(b, "view")
	check(_near(view_a, id_a, landed, NEAR), "After landing the server should have BotA where BotA is: %s" % _miss(view_a, id_a, landed))
	check(_near(view_b, id_a, landed, NEAR), "After landing BotB should see BotA there too: %s" % _miss(view_b, id_a, landed))
	check(pa.rejected_moves == 0 and pb.rejected_moves == 0, "Honest moves should never be rejected (%d, %d)" % [pa.rejected_moves, pb.rejected_moves])
	note("reports_a", pa.reports)

	# Vitals: the server runs them; BotA sees its own copy.
	var va := await ask(a, "vitals")
	note("vitals_a", va)
	check(pa.dragon.vitals.food.value < pa.dragon.vitals.food.max_value, "Food should drain on the server")
	check(absf(float(va.get("food", -1.0)) - pa.dragon.vitals.food.value) < 1.0,
			"BotA's copy of its food should match the server (%s vs %.1f)" % [va.get("food"), pa.dragon.vitals.food.value])
	check(absf(float(va.get("stamina", -1.0)) - pa.dragon.vitals.stamina.value) < 6.0,
			"BotA's copy of its stamina should match the server (%s vs %.1f)" % [va.get("stamina"), pa.dragon.vitals.stamina.value])

	# Food: the server puts meat in front of BotA; both bots see it; BotA
	# eats it (the server decides), and it goes for BotB too.
	pa.dragon.vitals.food.set_value(30.0)
	var meat := session.spawn_food(FoodDef.load_by_id(&"meat"), pa.dragon.mouth() + Vector3.DOWN * 0.3)
	await wait_seconds(0.5)
	var items_b := await ask(b, "items")
	check(items_b.get("ids", []).has(meat.id), "BotB should see the meat the server put down (%s)" % [items_b])
	var ate := await ask(a, "eat", {"seconds": 3.0})
	note("bot_eat", ate)
	check(not world().items.items.has(meat.id), "BotA should have eaten the meat on the server (last: %s)" % pa.last_feed)
	check(pa.dragon.vitals.food.value > 60.0, "Eating should fill BotA's food on the server (%.1f)" % pa.dragon.vitals.food.value)
	await wait_seconds(0.5)
	items_b = await ask(b, "items")
	check(not items_b.get("ids", []).has(meat.id), "BotB should see the meat gone")
	# Animals near BotB are seen by it (and move there as on the server);
	# one far away is not.
	note("server_fauna", DebugConsole.execute("fauna"))
	check(session.fauna.sim.creatures.size() > 0, "Animals should have appeared round the players")
	var known := await ask(b, "creatures")
	check(known.get("ids", []).size() > 0 and known.get("ids", []).size() <= session.fauna.sim.creatures.size(),
			"BotB should be told about the animals near it (%d of %d)" % [known.get("ids", []).size(), session.fauna.sim.creatures.size()])
	session.fauna.spawning = false
	var deer := session.fauna.spawn(ContentRegistry.get_def("fauna", &"deer"), 1.0, pa.dragon.global_position + Vector3(150.0, 0.0, 0.0))
	var far_deer := session.fauna.spawn(ContentRegistry.get_def("fauna", &"deer"), 1.0, pa.dragon.global_position + Vector3(1500.0, 0.0, 0.0))
	await wait_seconds(1.0)
	var seen := await ask(b, "creatures")
	check(seen.get("ids", []).has(deer.id), "BotB should see the deer 150 m away (%s)" % [seen.get("ids")])
	check(not seen.get("ids", []).has(far_deer.id), "BotB should not see a deer 1.5 km away")
	var seen_at: Vector3 = seen.get("where", {}).get(deer.id, Vector3.INF)
	check(seen_at.distance_to(deer.position) < 5.0, "BotB's deer is where the server's is (%s vs %s)" % [seen_at, deer.position])
	session.fauna.remove(deer.id)
	session.fauna.remove(far_deer.id)
	# BotA bites a rabbit at its mouth: the server kills it and BotA carries
	# the corpse while the key is held; BotB sees it carried, then dropped.
	session.fauna.paused = true
	var rabbit := session.fauna.spawn(ContentRegistry.get_def("fauna", &"rabbit"), 1.0, pa.dragon.mouth())
	var bite_wait := ask_later(a, "bite", {"hold": 1.5})
	await wait_seconds(1.0)
	note("bot_bite", pa.last_bite)
	check(pa.last_bite == "killed rabbit, carrying it", "BotA's bite should kill the rabbit and pick it up (%s)" % pa.last_bite)
	var carried := session.world.items.carried_by(pa.dragon.net_id)
	check(carried != null, "The server should have BotA carrying the corpse")
	var items_seen := await ask(b, "items")
	if carried != null:
		check(items_seen.get("carried_by", {}).get(carried.id, -1) == pa.dragon.net_id, "BotB should see BotA carrying it (%s)" % [items_seen])
	await _reply(bite_wait, 10.0)
	await wait_seconds(1.0)
	check(carried != null and carried.carried_by == 0, "Releasing the key should drop it on the server")
	items_seen = await ask(b, "items")
	if carried != null:
		check(items_seen.get("carried_by", {}).get(carried.id, -1) == 0, "BotB should see it dropped")
		session.remove_food(carried.id)
	session.fauna.paused = false
	# BotA breathes fire: the server sees the breath and spends BotA's bar;
	# BotB sees BotA breathing.
	var bar := pa.dragon.vitals.energy.value
	var breath_wait := ask_later(a, "breathe", {"hold": 1.5})
	await wait_seconds(1.0)
	check(pa.dragon.breathing, "The server should see BotA breathing")
	var breath_seen := await ask(b, "breathing")
	check(breath_seen.get(id_a, false), "BotB should see BotA breathing (%s)" % [breath_seen])
	await _reply(breath_wait, 10.0)
	await wait_seconds(0.5)
	var spent := bar - pa.dragon.vitals.energy.value
	note("bot_breath", [pa.breath_seconds, spent])
	check(pa.breath_seconds > 1.0 and spent > 12.0, "The server should spend BotA's bar while it breathes (%.1f s, %.1f)" % [pa.breath_seconds, spent])
	check(not pa.dragon.breathing, "and see it stop")
	# BotA's breath hurts an animal on the server, and BotB's dragon when it
	# stands in the flames (PvP).
	session.fauna.paused = true
	var origin := AbilityRules.mouth(pa.dragon.def, pa.dragon.global_position, pa.dragon.motion.yaw)
	var fwd := pa.dragon.motion.forward()
	var burnt := session.fauna.spawn(ContentRegistry.get_def("fauna", &"deer"), 1.0, origin + fwd * 7.0)
	var to_deer := (CombatRules.centre(burnt) - origin).normalized()
	var deer_health := burnt.health
	var hits := pa.ability_hits
	await ask(a, "breathe", {"hold": 1.0, "pitch": asin(to_deer.y)})
	var deer_lost := deer_health - (burnt.health if session.fauna.sim.get_creature(burnt.id) != null else 0.0)
	note("bot_breath_deer", [deer_lost, pa.last_ability_hit])
	check(deer_lost > 10.0 and pa.ability_hits > hits, "BotA's breath should hurt a deer on the server (%.1f, %s)" % [deer_lost, pa.last_ability_hit])
	session.fauna.remove(burnt.id)
	session.fauna.paused = false
	var b_home := pb.dragon.global_position
	session.teleport_player(b, _ground_point(origin + fwd * 6.0))
	await wait_seconds(1.0)
	origin = AbilityRules.mouth(pa.dragon.def, pa.dragon.global_position, pa.dragon.motion.yaw)
	var to_b := (pb.dragon.chest() - origin).normalized()
	var b_health := pb.dragon.vitals.health.value
	await ask(a, "breathe", {"hold": 1.0, "pitch": asin(to_b.y)})
	note("bot_breath_pvp", [b_health - pb.dragon.vitals.health.value, pa.last_ability_hit])
	check(pb.dragon.vitals.health.value < b_health - 10.0, "BotA's breath should burn BotB (%.1f)" % (b_health - pb.dragon.vitals.health.value))
	pb.dragon.vitals.reset()
	pb.effects.clear()
	# The breath set the ground alight (wildfire): put it out for the claw test.
	session.fires.field.clear()
	# BotA's claw reaches BotB standing in front of it; not with PvP off.
	session.teleport_player(b, _ground_point(pa.dragon.global_position + fwd * 4.0))
	await wait_seconds(1.0)
	# The server saw BotA's breath a few ticks longer than BotA held it.
	pb.effects.clear()
	pb.dragon.vitals.reset()
	b_health = pb.dragon.vitals.health.value
	var dragon_hits := pa.dragon_hits
	await ask(a, "claw")
	await wait_seconds(0.3)
	var claw_lost := b_health - pb.dragon.vitals.health.value
	note("bot_claw_pvp", [claw_lost, pa.last_claw])
	check(absf(claw_lost - pa.dragon.def.claw_damage) < 0.5 and pa.dragon_hits == dragon_hits + 1,
			"BotA's claw should hurt BotB by its claw damage (%.1f, %s)" % [claw_lost, pa.last_claw])
	var vb := await ask(b, "vitals")
	check(absf(float(vb.get("health", 0.0)) - pb.dragon.vitals.health.value) < 3.0, "BotB should know it was hurt (%s)" % [vb.get("health")])
	session.settings.pvp = 0.0
	await wait_seconds(pa.dragon.def.claw_cooldown + 0.2)
	b_health = pb.dragon.vitals.health.value
	await ask(a, "claw")
	await wait_seconds(0.3)
	check(pb.dragon.vitals.health.value >= b_health and pa.dragon_hits == dragon_hits + 1, "With PvP off the claw should not reach BotB (%s)" % pa.last_claw)
	session.settings.pvp = 1.0
	pb.dragon.vitals.reset()
	await _tail_sweep(a, b, pa, pb)
	session.teleport_player(b, b_home)
	await ask(b, "settle")
	await wait_seconds(0.5)
	seen = await ask(b, "creatures")
	check(not seen.get("ids", []).has(deer.id), "A removed deer goes for BotB too")
	# Items far from a player are not sent to it.
	var far := session.spawn_food(FoodDef.load_by_id(&"berries"), pa.dragon.global_position + Vector3(900.0, 0.0, 0.0))
	await wait_seconds(0.5)
	items_b = await ask(b, "items")
	check(not items_b.get("ids", []).has(far.id), "BotB should not be told about food 900 m away (%s)" % [items_b])
	check(session.entities.items_seen_by(b) == 0, "The server should not count far food as seen by BotB")
	session.remove_food(far.id)

	# The server moves BotA (teleport command): BotA's own dragon follows.
	var target := _ground_point(landed + Vector3(150.0, 0.0, 0.0))
	session.teleport_player(a, target)
	await wait_seconds(2.0)
	view_a = await ask(a, "view")
	check(_near(view_a, id_a, target, 3.0), "BotA should be moved by the server's teleport: %s" % _miss(view_a, id_a, target))
	check(pa.rejected_moves == 0, "A server teleport is not a rejected move")
	await ask(a, "settle")

	# Cheats: BotA moves itself 400 m in one tick, then into the ground.
	var before := pa.dragon.global_position
	await ask(a, "cheat", {"offset": Vector3(400.0, 0.0, 0.0)})
	await wait_seconds(1.5)
	view_a = await ask(a, "view")
	check(pa.rejected_moves == 1, "A 400 m jump should be rejected (rejected %d)" % pa.rejected_moves)
	check(_near(view_a, id_a, before, 3.0), "BotA should be put back after the jump: %s" % _miss(view_a, id_a, before))
	await ask(a, "settle")
	before = pa.dragon.global_position
	await ask(a, "cheat", {"offset": Vector3(0.0, -4.0, 0.0)})
	await wait_seconds(1.5)
	view_a = await ask(a, "view")
	check(pa.rejected_moves == 2, "Moving into the ground should be rejected (rejected %d)" % pa.rejected_moves)
	check(_near(view_a, id_a, before, 3.0), "BotA should be put back out of the ground: %s" % _miss(view_a, id_a, before))
	await ask(a, "settle")

	# Range: far away, the two bots forget each other; back, they meet again.
	var home := pa.dragon.global_position
	session.teleport_player(a, _ground_point(home + Vector3(3000.0, 0.0, 0.0)))
	await wait_seconds(2.0)
	view_a = await ask(a, "view")
	view_b = await ask(b, "view")
	check(not view_b.has(id_a), "BotB should forget BotA 3 km away")
	check(not view_a.has(id_b), "BotA should forget BotB 3 km away")
	check(pa.dragon.global_position.distance_to(home) > 2500.0, "The server should have BotA far away")
	session.teleport_player(a, home)
	await ask(a, "settle")
	await wait_seconds(1.0)
	view_b = await ask(b, "view")
	check(_near(view_b, id_a, pa.dragon.global_position, NEAR), "BotB should see BotA again when it comes back: %s" % _miss(view_b, id_a, pa.dragon.global_position))
	check(pa.rejected_moves == 2, "Coming back by server teleport should not be rejected")

	# Nests (Phase 10): BotA is moved to land that suits its species, taps
	# the nest key (a report), holds it (the server builds), and BotB, who
	# is nowhere near, is told about the nest and about its removal.
	var nest_def := NestDef.of(pa.dragon.species.id)
	var nest_spot := NestCommands.find_spot(session, pa.dragon.species, nest_def, Vector2(home.x, home.z))
	check(not nest_spot.is_empty(), "There should be a nesting place for BotA's species")
	if not nest_spot.is_empty():
		session.teleport_player(a, (nest_spot["floor"] as Vector3) + Vector3.UP)
		await ask(a, "settle")
		var tapped := await ask(a, "nest_key", {"seconds": 0.3})
		note("nest_report", tapped)
		check(str(tapped.get("message")).contains("Hold the nest key"), "BotA's tap should show a good nesting place (%s)" % [tapped.get("message")])
		check(session.nesting.nests.is_empty(), "A tap should build nothing")
		await ask(a, "nest_key", {"seconds": NestService.HOLD_SECONDS + 0.5})
		await wait_seconds(0.5)
		var bot_nest := session.nesting.nest_of("BotA")
		check(bot_nest != null, "Holding the key should build BotA's nest on the server (%s)" % session.nesting.last_refusal)
		if bot_nest != null:
			check(bot_nest.position.distance_to(pa.dragon.global_position) < 2.0, "where BotA stands")
			var nests_a := await ask(a, "nests")
			check(str(nests_a.get("message")).contains("You built a nest"), "BotA should be told it built one (%s)" % [nests_a.get("message")])
			var nests_b := await ask(b, "nests")
			note("nests_b", nests_b)
			check(nests_b.get("nests", {}).has(bot_nest.id) and (nests_b["nests"][bot_nest.id] as Vector3).distance_to(bot_nest.position) < 0.01,
					"BotB should know BotA's nest and where it is (%s)" % [nests_b])
			check(str(nests_b.get("owners", {}).get(bot_nest.id)) == "BotA", "and whose it is")
			session.nesting.remove(bot_nest.id)
			await wait_seconds(0.5)
			nests_b = await ask(b, "nests")
			check(nests_b.get("nests", {}).is_empty(), "A removed nest should go for BotB too (%s)" % [nests_b])
		session.teleport_player(a, home)
		var back_home := await ask(a, "settle")
		check(back_home.get("landed", false), "BotA should stand at home again after the trip (ground near a dug hole loads again)")
		check(pa.rejected_moves == 2, "Nest building should reject no moves")

	# Stamina: the server empties BotA's stamina mid-flight. An honest client
	# stops flapping when told and is never corrected...
	var flight2 := ask_later(a, "fly", {"seconds": 3.0})
	await wait_seconds(1.0)
	pa.dragon.vitals.stamina.set_value(0.0)
	pa.dragon.vitals.exhausted = true
	var tired_flight := await _reply(flight2, 60.0)
	note("exhausted_flight", tired_flight)
	check(tired_flight.get("flap_blocked", false), "BotA should be told it is exhausted and stop flapping")
	check(pa.rejected_moves == 2, "An honest exhausted flight should not be rejected (%d: %s)" % [pa.rejected_moves, pa.last_rejection])
	await ask(a, "settle")
	var viewer: VoxelViewer = pa.dragon.get_node("VoxelViewer") if pa.dragon.has_node("VoxelViewer") else null
	# ...a cheating one that keeps flapping is put back.
	var cheat := ask_later(a, "cheat_flap", {"seconds": 2.5})
	while not _replies.has(cheat):
		pa.dragon.vitals.stamina.set_value(0.0)
		pa.dragon.vitals.exhausted = true
		await get_tree().physics_frame
	note("cheat_flap_rejection", pa.last_rejection)
	check(pa.rejected_moves > 2 and pa.last_rejection == "flapping while exhausted",
			"Flapping while exhausted should be rejected (%d: %s)" % [pa.rejected_moves, pa.last_rejection])
	pa.dragon.vitals.reset()
	await ask(a, "settle")

	# Death: the server kills BotA. BotA is told, BotB sees the body, and
	# BotA comes back at the spawn point without being called a cheat.
	var rejected_before := pa.rejected_moves
	pa.dragon.vitals.damage(1000.0, session.settings.effective())
	await wait_seconds(1.0)
	var dead_a := await ask(a, "vitals")
	var dead_view := await ask(b, "deaths")
	note("death_a", [dead_a, dead_view])
	check(dead_a.get("dead", false), "BotA should be told its dragon died")
	check(dead_view.get(id_a, false), "BotB should see BotA's dragon lying dead")
	check(await _wait_until(func() -> bool: return not pa.dragon.vitals.dead, 8.0), "BotA should come back within 5 s")
	await ask(a, "settle")
	var alive_a := await ask(a, "vitals")
	var back_view := await ask(b, "deaths")
	var spawn := session._spawn_point(0)
	var spawn_dist := Vector2(pa.dragon.global_position.x - spawn.x, pa.dragon.global_position.z - spawn.z).length()
	check(not alive_a.get("dead", true) and float(alive_a.get("health", 0.0)) > 99.0, "BotA should be alive with full health (%s)" % alive_a)
	check(not back_view.get(id_a, true), "BotB should see BotA alive again")
	check(spawn_dist < 3.0, "BotA should be back at the spawn point (%.1f m)" % spawn_dist)
	check(pa.rejected_moves == rejected_before, "Dying and coming back should not be rejected (%d: %s)" % [pa.rejected_moves, pa.last_rejection])

	# World settings reach every client (and late joiners got them after
	# welcome: BotB checks dig_power 1 below came from the server).
	var before_settings := await ask(b, "settings")
	check(is_equal_approx(float(before_settings.get("dig_power", 0.0)), 1.0), "BotB should have the world settings after joining (%s)" % before_settings)
	DebugConsole.execute("difficulty hard")
	await wait_seconds(0.5)
	var hard_a := await ask(a, "settings")
	note("settings_a", hard_a)
	check(is_equal_approx(float(hard_a.get("hunger", 0.0)), 1.5), "BotA should be told the difficulty changed (%s)" % hard_a)
	DebugConsole.execute("difficulty normal")

	# Terrain edits: the early ones reached both bots (late joiners), and are
	# applied on the server now that terrain is loaded round the players.
	var early_values := await _probe_all(a, b, early)
	note("early_edit_values", early_values)
	# (The tail sweep test's level op came after them: all edits so far.)
	_check_probes(early_values, world().edits.edit_log.size(), "early edits")
	# BotA digs live; BotB and the server see the same holes. (BotA comes
	# near BotB first: a client loads full detail only round itself.)
	session.teleport_player(a, _ground_point(pb.dragon.global_position + Vector3(40.0, 0.0, 0.0)))
	await ask(a, "settle")
	var dug := await ask(a, "dig", {"seconds": 3.0})
	note("bot_dig", dug)
	check(pa.digs >= 3, "BotA's bites should be accepted by the server (%d, refused %d: %s)" % [pa.digs, pa.refused_digs, pa.last_dig_refusal])
	var ops := world().edits.edit_log.ops
	var live: Array[Vector3] = []
	for op in ops.slice(maxi(ops.size() - 3, 3)):
		live.append(op.center)
	var live_values := await _probe_all(a, b, live)
	note("live_edit_values", live_values)
	_check_probes(live_values, ops.size(), "BotA's bites")
	var refused := pa.refused_digs
	await ask(a, "bad_dig")
	await wait_seconds(0.5)
	check(pa.refused_digs == refused + 1, "A bite 50 m from the dragon should be refused")
	check(world().edits.edit_log.size() == ops.size(), "A refused bite should not become an edit")

	# Life: the server makes BotA a hatchling. Both bots see the new stage,
	# and the mother that comes for it (an ordinary dragon, owner 0).
	var species_id := pa.dragon.species.id
	check(session.mothers.mothers.is_empty(), "No mother while every player is an adult")
	session.set_player_age(a, GrowthRules.by_id(&"hatchling").from_day)
	check(pa.dragon.stage.id == &"hatchling", "The server should make BotA a hatchling (%s)" % pa.dragon.stage.id)
	check(await _wait_until(func() -> bool: return session.mothers.mother_of(species_id) != null, 3.0), "A mother should come for the hatchling")
	await wait_seconds(1.0)
	var stages_a := await ask(a, "stages")
	var stages_b := await ask(b, "stages")
	note("stages_b", stages_b)
	check(stages_a.get(id_a, {}).get("stage", "") == "hatchling", "BotA should know it is a hatchling (%s)" % [stages_a.get(id_a)])
	check(stages_b.get(id_a, {}).get("stage", "") == "hatchling", "BotB should see BotA as a hatchling (%s)" % [stages_b.get(id_a)])
	check(stages_b.get(id_b, {}).get("stage", "") == "adult", "BotB itself stays an adult")
	var mother := session.mothers.mother_of(species_id)
	if mother != null:
		var mother_id := mother.dragon.net_id
		for bot: String in ["BotA", "BotB"]:
			var seen_mother: Dictionary = (stages_a if bot == "BotA" else stages_b).get(mother_id, {})
			check(not seen_mother.is_empty(), "%s should see the mother" % bot)
			check(seen_mother.get("owner", -1) == 0 and seen_mother.get("name", "") == MotherService.NAME,
					"%s: she is nobody's dragon (%s)" % [bot, seen_mother])
			check(seen_mother.get("stage", "") == "adult" and seen_mother.get("type", "") == String(species_id),
					"%s: an adult of BotA's species (%s)" % [bot, seen_mother])
			check(seen_mother.get("flying", false), "%s: flying in (%s)" % [bot, seen_mother])
		# She moves for BotB as on the server (she flies at up to 30 m/s, and
		# the bot's answer takes a moment).
		var mother_before := mother.dragon.global_position
		view_b = await ask(b, "view")
		var mother_error := minf(_distance(view_b, mother_id, mother_before), _distance(view_b, mother_id, mother.dragon.global_position))
		note("mother_error_m", mother_error)
		note("mother", DebugConsole.execute("mother"))
		check(mother_error < 15.0, "BotB should see the mother where the server has her (off by %.1f m)" % mother_error)
		# She fights a strange dragon that hurt her; the bots see it gone and
		# its body lying there (Phase 9).
		var strange_species := &"ice" if species_id != &"ice" else &"earth"
		var stranger := NpcCommands.spawn_still(session, DragonDef.load_by_id(strange_species), GrowthRules.by_id(&"juvenile"),
				_ground_point(mother.dragon.global_position + Vector3(15.0, 0.0, 0.0)), 0.0)
		var stranger_id := stranger.net_id
		await wait_seconds(0.5)
		stages_b = await ask(b, "stages")
		check(stages_b.get(stranger_id, {}).get("type", "") == String(strange_species), "BotB should see the strange dragon (%s)" % [stages_b.get(stranger_id)])
		mother.npc.hurt(1.0, stranger_id)
		check(await _wait_until(func() -> bool: return mother.brain.state == MotherBrain.State.FIGHT or not session.dragons.has(stranger_id), 3.0),
				"Hurt by it, the mother should fight the strange dragon (%s)" % mother.brain.state_name())
		check(await _wait_until(func() -> bool: return not session.dragons.has(stranger_id), 40.0), "and kill it (%d claws, %d bites, %.1f s of breath)" % [
				mother.npc.claws, mother.npc.bites, mother.npc.breath_seconds])
		note("mother_fight", DebugConsole.execute("mother"))
		await wait_seconds(1.0)
		stages_b = await ask(b, "stages")
		check(not stages_b.has(stranger_id), "BotB should see the strange dragon gone")
		check(stages_b.has(mother_id), "and the mother still there")
		# Its body: seen by every bot within the range items are sent at.
		var strange_body: FoodItem = null
		for item: FoodItem in world().items.items.values():
			if item.dragon_type == strange_species:
				strange_body = item
		check(strange_body != null, "The strange dragon's body should lie there")
		if strange_body != null:
			var saw_body := 0
			for bot_player: NetPlayer in [pa, pb]:
				if bot_player.dragon.global_position.distance_to(strange_body.position) > EntitySync.ITEM_ENTER - 50.0:
					continue
				saw_body += 1
				var fight_items := await ask(bot_player.peer_id, "items")
				check(fight_items.get("bodies", {}).get(strange_body.id, {}).get("type", "") == String(strange_species),
						"%s should see its body (%s)" % [bot_player.player_name, fight_items.get("bodies")])
			note("bots_near_strange_body", saw_body)
			session.remove_food(strange_body.id)
		# A player who meets the hatchling later is told its stage with the dragon.
		var hatch_home := pa.dragon.global_position
		session.teleport_player(a, _ground_point(hatch_home + Vector3(3000.0, 0.0, 0.0)))
		await wait_seconds(2.0)
		stages_b = await ask(b, "stages")
		check(not stages_b.has(id_a) and stages_b.has(mother_id), "BotB should forget the far hatchling but still see the mother")
		session.teleport_player(a, hatch_home)
		await ask(a, "settle")
		await wait_seconds(1.0)
		stages_b = await ask(b, "stages")
		check(stages_b.get(id_a, {}).get("stage", "") == "hatchling", "BotB should meet BotA again as a hatchling (%s)" % [stages_b.get(id_a)])
		# Grown up again: the stage goes back for everyone, the mother leaves
		# and (switched off, to save her the flight) is gone for the bots too.
		session.set_player_age(a, GrowthRules.by_id(&"adult").from_day)
		check(await _wait_until(func() -> bool: return mother.brain.state == MotherBrain.State.LEAVE, 3.0), "The mother should leave when BotA is grown (%s)" % mother.brain.state_name())
		session.mothers.enabled = false
		await wait_seconds(1.0)
		stages_b = await ask(b, "stages")
		check(stages_b.get(id_a, {}).get("stage", "") == "adult", "BotB should see BotA grown up again (%s)" % [stages_b.get(id_a)])
		check(not stages_b.has(mother_id), "BotB should see the mother go")
		check(not session.dragons.has(mother_id), "and she is gone on the server")
		await ask(a, "settle")

	# A wild dragon on real clients (Phase 9): both bots see it; it warns the
	# adult it minds; struck in that bot's name it attacks and hurts it, and
	# the bot is told; killed, it is gone for both and its body lies there.
	session.teleport_player(a, _ground_point(pb.dragon.global_position + Vector3(40.0, 0.0, 0.0)))
	await ask(a, "settle")
	pa.dragon.vitals.reset()
	pb.dragon.vitals.reset()
	var w := session.wild.spawn_at(DragonDef.load_by_id(&"fire"), GrowthRules.adult(GrowthRules.stages()),
			_ground_point(pb.dragon.global_position + Vector3(0.0, 0.0, 30.0)))
	var wild_id := w.dragon.net_id
	w.brain.hunger = 0.0
	w.brain.thirst = 0.0
	w.brain.hours_to_patrol = 1000.0
	await wait_seconds(1.0)
	for bot: String in ["BotA", "BotB"]:
		var seen_wild: Dictionary = (await ask(_bots[bot], "stages")).get(wild_id, {})
		check(seen_wild.get("owner", -1) == 0 and seen_wild.get("type", "") == "fire" and seen_wild.get("stage", "") == "adult", "%s should see the wild dragon (%s)" % [bot, seen_wild])
	check(await _wait_until(func() -> bool: return w.brain.state == WildBrain.State.WARN and (w.foe_id == id_a or w.foe_id == id_b), 5.0),
			"The wild adult should warn an adult bot near its lair (%s)" % w.brain.state_name())
	var victim := pa if w.foe_id == id_a else pb
	var watcher := b if victim == pa else a
	note("wild_minds", victim.player_name)
	w.npc.hurt(5.0, victim.dragon.net_id)
	check(await _wait_until(func() -> bool: return w.brain.state == WildBrain.State.ATTACK, 2.0), "Struck, it should attack (%s)" % w.brain.state_name())
	var full := victim.dragon.vitals.health.max_value
	check(await _wait_until(func() -> bool: return victim.dragon.vitals.health.value < full - 1.0 or victim.dragon.vitals.dead, 30.0),
			"It should hurt %s (%d claws, %d bites, %.1f s of breath)" % [victim.player_name, w.npc.claws, w.npc.bites, w.npc.breath_seconds])
	var wild_where := w.dragon.global_position
	var watched := await ask(watcher, "view")
	var told := await ask(victim.peer_id, "vitals")
	note("wild_attack", [w.npc.claws, w.npc.bites, w.npc.breath_seconds, told.get("health")])
	check(float(told.get("health", full)) < full - 1.0 or told.get("dead", false), "%s should be told it was hurt (%s)" % [victim.player_name, told.get("health")])
	var wild_error := minf(_distance(watched, wild_id, wild_where), _distance(watched, wild_id, w.dragon.global_position))
	note("wild_error_m", wild_error)
	check(wild_error < 15.0, "The other bot should see the wild dragon where the server has it (off by %.1f m)" % wild_error)
	session.combat.hurt_dragon(w.dragon, 10000.0, victim.dragon)
	check(await _wait_until(func() -> bool: return not session.dragons.has(wild_id), 2.0), "Killed, the wild dragon should be gone on the server")
	if victim.dragon.vitals.dead:
		await _wait_until(func() -> bool: return not victim.dragon.vitals.dead, 8.0)
		session.teleport_player(victim.peer_id, _ground_point(wild_where + Vector3(20.0, 0.0, 0.0)))
	victim.dragon.vitals.reset()
	await ask(victim.peer_id, "settle")
	var wild_body: FoodItem = null
	for item: FoodItem in world().items.items.values():
		if item.dragon_type == &"fire" and item.position.distance_to(wild_where) < 30.0 and (wild_body == null or item.id > wild_body.id):
			wild_body = item
	check(wild_body != null and PartRules.count(wild_body.parts) == 12, "Its body should lie there with all its parts")
	if wild_body != null:
		await wait_seconds(0.5)
		for bot: String in ["BotA", "BotB"]:
			var bot_items := await ask(_bots[bot], "items")
			check(not (await ask(_bots[bot], "stages")).has(wild_id), "%s should see the wild dragon gone" % bot)
			check(bot_items.get("bodies", {}).get(wild_body.id, {}).get("parts", 0) == 12, "%s should see its body with 12 parts (%s)" % [bot, bot_items.get("bodies")])
		# Dragon parts on real clients: BotB bites at the body and holds a
		# part; BotA sees it in BotB's mouth, the body with one less, and the
		# part on the ground when BotB lets go.
		var to_mouth := pb.dragon.mouth() - pb.dragon.global_position
		session.teleport_player(b, _ground_point(wild_body.position - Vector3(to_mouth.x, 0.0, to_mouth.z)) + Vector3.UP * 0.5)
		await ask(b, "settle")
		var torn_before := pb.parts_torn
		var part_wait := ask_later(b, "bite", {"hold": 1.5})
		check(await _wait_until(func() -> bool: return pb.parts_torn > torn_before, 1.2), "BotB's bite should tear a part off the body (%s)" % pb.last_bite)
		var held_part := world().items.carried_by(id_b)
		check(held_part != null and held_part.is_part() and held_part.part_of == &"fire", "BotB should hold a part of the fire dragon (%s)" % pb.last_bite)
		note("part_torn", pb.last_bite)
		await wait_seconds(0.4)
		var parts_a := await ask(a, "items")
		if held_part != null:
			check(parts_a.get("parts", {}).get(held_part.id, "") == held_part.label(), "BotA should see the part (%s)" % [parts_a.get("parts")])
			check(parts_a.get("carried_by", {}).get(held_part.id, -1) == id_b, "in BotB's mouth (%s)" % [parts_a.get("carried_by", {}).get(held_part.id)])
		check(parts_a.get("bodies", {}).get(wild_body.id, {}).get("parts", 0) == 11, "BotA should see the body with one part less (%s)" % [parts_a.get("bodies")])
		await _reply(part_wait, 10.0)
		await wait_seconds(0.5)
		parts_a = await ask(a, "items")
		if held_part != null:
			check(held_part.carried_by == 0, "Let go, the part should be dropped on the server")
			check(parts_a.get("carried_by", {}).get(held_part.id, -1) == 0, "BotA should see the part on the ground (%s)" % [parts_a.get("carried_by", {}).get(held_part.id)])

	# Family (Phase 10 task 7): both bots grown, BotA has a nest. BotA
	# displays to BotB, who is asked to answer, displays back, and they are
	# a pair: the nest is theirs together (both clients know). BotB lays an
	# egg with the nest key; each of them alone warms it; they cannot hurt
	# each other nor the egg. BotB dies and lives on as the egg on its own
	# client; dying again with no young, its line ends and the nest stays
	# with BotA.
	await _family(a, b, pa, pb, home)

	# Levelling (Phase 11 task 4): XP reaches BotA's client with a level
	# line; BotA buys upgrades from its client until its points run out;
	# its client gets the same numbers. BotB sees nothing of it.
	await _levelling(a, b, pa, pb)

	# Humans (Phase 16 task 4): footmen by BotA fight it, both bots see them;
	# one killed is gone for both. A castle's garrison count reaches BotA.
	await _humans(a, b, pa, pb)

	# Raids (Phase 21 task 5): BotA's nest 200 m from a castle with an egg;
	# BotA hears the war horn, both bots see the party march and the egg
	# broken; the party goes home.
	await _raid(a, b, pa, pb)

	# A human player (Phase 22 task 5): BotH joins as a human; it and BotA
	# fight; it rides; it earns XP; BotA kills it; it comes back.
	await _human_vs_dragon(a, pa)

	# Leave.
	ask_later(a, "leave")
	check(await _wait_until(func() -> bool: return not session.players.has(a), 10.0), "The server should drop BotA when it leaves")
	await wait_seconds(1.0)
	view_b = await ask(b, "view")
	check(not view_b.has(id_a), "BotB should see BotA's dragon go")
	check(not session.dragons.has(id_a), "BotA's dragon should be gone on the server")
	var clock_error := absf(float(view_b["time"]) - world().clock.seconds)
	note("clock_error_s", clock_error)
	check(clock_error < 0.5, "BotB's world clock should match the server's (off by %.2f s)" % clock_error)
	note("net", session.describe())
	await ask(b, "finish")


func _humans(a: int, b: int, pa: NetPlayer, _pb: NetPlayer) -> void:
	var session := main().session
	var fauna := session.fauna
	var d := pa.dragon
	check(not d.vitals.dead and not d.is_egg(), "BotA is about for the humans")
	var group := fauna.sim.new_group()
	var men: Array[Creature] = []
	for i in 2:
		var p := d.global_position + d.motion.forward() * 7.0 + Vector3(i * 1.5, 0.0, 0.0)
		men.append(fauna.spawn(HumanDef.by_id(&"footman"), 1.0, p, group, d.motion.yaw + PI))
	var full := d.vitals.health.value
	check(await _wait_until(func() -> bool: return d.vitals.health.value < full - 1.0 or d.vitals.dead, 15.0),
			"The footmen strike BotA (%s)" % men[0].describe())
	var seen_a := await ask(a, "creatures")
	var seen_b := await ask(b, "creatures")
	for c in men:
		check(seen_a.get("ids", []).has(c.id), "BotA sees footman #%d" % c.id)
		check(seen_b.get("ids", []).has(c.id), "BotB sees footman #%d" % c.id)
	var victim := men[0]
	fauna.damage(victim.id, 1000.0, -d.net_id)
	check(not fauna.sim.creatures.has(victim.id), "Killed by BotA, the footman is gone on the server")
	await wait_seconds(1.0)
	seen_a = await ask(a, "creatures")
	seen_b = await ask(b, "creatures")
	check(not seen_a.get("ids", []).has(victim.id), "and for BotA")
	check(not seen_b.get("ids", []).has(victim.id), "and for BotB")
	check(seen_b.get("ids", []).has(men[1].id), "BotB still sees the other")
	fauna.remove(men[1].id)
	if not d.vitals.dead:
		d.vitals.health.set_value(d.vitals.health.max_value)

	# A rider (Phase 18 task 3): BotB sees it riding; killed, its horse is
	# wild and still seen, not riding.
	var horse := fauna.spawn(FaunaDef.find(&"horse"), 1.0, d.global_position + d.motion.forward() * 40.0, 0, d.motion.yaw + PI)
	var rider := fauna.spawn(HumanDef.by_id(&"footman"), 1.0, horse.position, fauna.sim.new_group(), d.motion.yaw + PI)
	fauna.sim.mount(rider, horse)
	await wait_seconds(1.0)
	seen_b = await ask(b, "creatures")
	check((seen_b.get("riding", []) as Array).has(rider.id), "BotB sees the footman riding (%s)" % rider.describe())
	check(seen_b.get("ids", []).has(horse.id) and not (seen_b.get("riding", []) as Array).has(horse.id), "and its horse, not riding")
	fauna.damage(rider.id, 1000.0, -d.net_id)
	check(horse.mount_id == 0 and horse.state == Creature.State.FLEE, "Its rider killed, the horse bolts (%s)" % horse.describe())
	await wait_seconds(1.0)
	seen_b = await ask(b, "creatures")
	check(not seen_b.get("ids", []).has(rider.id) and seen_b.get("ids", []).has(horse.id), "BotB sees the rider gone, the horse still there")
	fauna.remove(horse.id)
	if not d.vitals.dead:
		d.vitals.health.set_value(d.vitals.health.max_value)

	# Castle state: one castle's garrison loses a footman; BotA is told.
	var site := world().castle_sites().nearest(d.global_position)
	if site == null:
		return
	session.entities.castle_range = 1.0e7
	var g := fauna.garrisons.garrison_of(site)
	g.died(&"footman")
	var want := g.count(&"footman")
	var told := {}
	for i in 30:
		await wait_seconds(0.2)
		told = await ask(a, "castles")
		if int((told.get(String(site.id), {}) as Dictionary).get("footman", -1)) == want:
			break
	note("castle_told", told)
	check(int((told.get(String(site.id), {}) as Dictionary).get("footman", -1)) == want,
			"BotA is told castle %s has %d footmen" % [site.id, want])
	g.fill()
	# Castle economy (Phase 29 task 4): the store, purse and fed reach BotA,
	# and it works out the same prices as the server.
	var cst := fauna.garrisons.store_of(site.id)
	var cfood := fauna.garrisons.food_of(site.id)
	cst.receive(17)
	cfood.set_fed(0.5)
	var econ := {}
	for i in 30:
		await wait_seconds(0.2)
		econ = await ask(a, "castle_econ", {"id": String(site.id)})
		if int(econ.get("coin", -1)) == cst.coin and absf(float(econ.get("fed", -1.0)) - cfood.fed) < 0.001:
			break
	note("econ_told", econ)
	check(int(econ.get("coin", -1)) == cst.coin and absf(float(econ.get("fed", -1.0)) - cfood.fed) < 0.001,
			"BotA is told castle %s's purse (%d) and fed (%.2f)" % [site.id, cst.coin, cfood.fed])
	var mine := EconomyCommands.price_list(cst, site, session)
	var theirs: Dictionary = econ.get("prices", {})
	var same := not theirs.is_empty()
	for good: StringName in mine:
		same = same and theirs.get(String(good), []) == [int(mine[good]["buy"]), int(mine[good]["sell"])]
	check(same, "BotA works out the server's prices at castle %s" % site.id)
	cst.pay(17)
	cfood.set_fed(1.0)
	# Castle walls: a wall piece the server breaks is rubble for BotA too.
	var wall_segs := site.layout().of_kind(&"wall")
	var seg: CastleSegment = wall_segs[0] if not wall_segs.is_empty() else null
	if seg != null:
		session.castle_walls.break_now(site, seg)
		var walls := {}
		for i in 30:
			await wait_seconds(0.2)
			walls = await ask(a, "walls")
			if (walls.get(String(site.id), []) as Array).has(seg.index):
				break
		note("walls_told", walls)
		check((walls.get(String(site.id), []) as Array).has(seg.index),
				"BotA sees wall %d of castle %s broken" % [seg.index, site.id])
	# Farm state (Phase 25): a farm loses an animal and is milked; BotA is told.
	var farm := world().farm_sites().nearest(d.global_position, FarmCommands.LOOK)
	if farm != null and fauna.farm_animals != null:
		var h := fauna.farm_animals.herds_of(farm)
		var kind := farm.layout().pens[0].kind
		h.died(kind)
		h.take(kind, 1, ProduceRules.hours_of(world().clock))
		var heads := h.count(kind)
		var farms := {}
		for i in 30:
			await wait_seconds(0.2)
			farms = await ask(a, "farms")
			if int(((farms.get(String(farm.id), {}) as Dictionary).get("pens", {}) as Dictionary).get(String(kind), -1)) == heads:
				break
		note("farm_told", farms)
		var rec: Dictionary = farms.get(String(farm.id), {})
		check(int((rec.get("pens", {}) as Dictionary).get(String(kind), -1)) == heads,
				"BotA is told farm %s has %d %s" % [farm.id, heads, kind])
		check(ProduceRules.gives(FaunaDef.find(kind)) == (rec.get("produce", {}) as Dictionary).has(String(kind)),
				"BotA is told what was taken from the %s pen" % kind)
		h.fill()
		# Fields (Phase 26): a plot set ripe wheat reaches BotA in the record.
		var work := fauna.farm_work.work_of(farm)
		if not work.plots.is_empty():
			work.set_plot(0, FieldRules.RIPE, &"wheat", ProduceRules.hours_of(world().clock))
			var plot0: Array = []
			for i in 30:
				await wait_seconds(0.2)
				farms = await ask(a, "farms")
				var plots: Variant = (farms.get(String(farm.id), {}) as Dictionary).get("plots", [])
				plot0 = plots[0] if plots is Array and not (plots as Array).is_empty() else []
				if plot0.size() >= 2 and int(plot0[1]) == FieldRules.RIPE and str(plot0[0]) == "wheat":
					break
			note("plot_told", plot0)
			check(plot0.size() >= 2 and int(plot0[1]) == FieldRules.RIPE and str(plot0[0]) == "wheat",
					"BotA is told plot 0 of farm %s is ripe wheat" % farm.id)
		# The store (Phase 27): eggs put in reach BotA.
		work.store_add(&"eggs", 3.0)
		var eggs := 0.0
		for i in 30:
			await wait_seconds(0.2)
			farms = await ask(a, "farms")
			var store: Variant = (farms.get(String(farm.id), {}) as Dictionary).get("store", {})
			eggs = float((store as Dictionary).get("eggs", 0.0)) if store is Dictionary else 0.0
			if eggs >= 3.0:
				break
		note("store_told", eggs)
		check(eggs >= 3.0, "BotA is told farm %s's store has %.1f eggs" % [farm.id, eggs])
		# The farm's purse (Phase 29): a change reaches BotA in the record.
		work.coin_add(11)
		var fcoin := -1
		for i in 30:
			await wait_seconds(0.2)
			farms = await ask(a, "farms")
			fcoin = int((farms.get(String(farm.id), {}) as Dictionary).get("coin", -1))
			if fcoin == work.store.coin:
				break
		note("farm_coin_told", fcoin)
		check(fcoin == work.store.coin, "BotA is told farm %s's purse (%d)" % [farm.id, work.store.coin])
		work.coin_add(-11)
		# Broken buildings (Phase 27): the barn broken reaches BotA.
		session.farm_buildings.break_now(farm, farm.layout().barn)
		var walls := {}
		for i in 30:
			await wait_seconds(0.2)
			farms = await ask(a, "farms")
			walls = (farms.get(String(farm.id), {}) as Dictionary).get("walls", {})
			if walls.has(str(farm.layout().barn.index)):
				break
		note("walls_told", walls)
		check(walls.has(str(farm.layout().barn.index)), "BotA is told farm %s's barn is broken" % farm.id)
		await _farm_defence(a, pa, farm)
	session.entities.castle_range = EntitySync.CASTLE_RANGE


## Phase 28: a farm's alarm sends a sally BotA sees; a recruit from the
## farm walks to the castle, BotA sees it, and once in the courtyard the
## castle record BotA gets holds the refilled count.
func _farm_defence(a: int, pa: NetPlayer, farm: FarmSite) -> void:
	var fauna := main().session.fauna
	var gs := fauna.garrisons
	var site := world().castle_sites().by_id(farm.castle_id)
	if site == null or fauna.sallies == null:
		return
	# BotA by the farm (the far side from the castle), back afterwards.
	var back := pa.body.global_position
	var side := (farm.centre - site.centre).normalized()
	var by := farm.centre + side * 60.0
	main().session.teleport_player(a, Vector3(by.x, maxf(world().shape.height_at(by.x, by.z), TerrainShape.SEA_LEVEL) + 1.0, by.z))
	await wait_seconds(2.0)
	await _farm_defence_at(a, farm, site)
	main().session.teleport_player(a, back + Vector3.UP)
	await wait_seconds(2.0)


func _farm_defence_at(a: int, farm: FarmSite, site: CastleSite) -> void:
	var fauna := main().session.fauna
	var gs := fauna.garrisons
	var party := fauna.sallies.alarm(farm.id, main().session.server_seconds())
	var p := fauna.sallies.sally_of(farm.id)
	check(party < 0 and not p.is_empty(), "Farm %s's alarm sends a sally from %s" % [farm.id, site.id])
	if not p.is_empty():
		var members: Array = (p["members"] as Array).duplicate()
		var seen := {}
		for i in 20:
			await wait_seconds(0.25)
			seen = await ask(a, "creatures")
			if members.all(func(cid: int) -> bool: return (seen.get("ids", []) as Array).has(cid)):
				break
		var missed := members.filter(func(cid: int) -> bool: return not (seen.get("ids", []) as Array).has(cid))
		check(missed.is_empty(), "BotA sees the sally (%d of %d)" % [members.size() - missed.size(), members.size()])
		# Home at once (they would fight BotA).
		for cid: int in members:
			var c := fauna.sim.get_creature(cid)
			if c != null:
				gs.fold_raider(c)
		fauna.sallies.sallies.erase(party)
	# A recruit: the castle one footman short.
	var g := gs.garrison_of(site)
	g.died(&"footman")
	var want := g.count(&"footman") + 1
	var r := gs.send_recruit(site.id, farm.id, &"footman")
	check(r != null, "A recruit walks from %s to %s" % [farm.id, site.id])
	if r == null:
		g.join(&"footman")
		return
	var seen_r := {}
	for i in 20:
		await wait_seconds(0.25)
		seen_r = await ask(a, "creatures")
		if (seen_r.get("ids", []) as Array).has(r.id):
			break
	check((seen_r.get("ids", []) as Array).has(r.id), "BotA sees the recruit #%d" % r.id)
	# Put it in the courtyard: it joins on the next update.
	RoadFollow.stop(r)
	var yard := CastleCommands.place_of(world(), site, &"yard")
	for i in 30:
		if not gs.recruits.has(r.id):
			break
		r.position = yard
		await wait_seconds(0.2)
	note("recruit_at", [r.position, site.covers(r.position.x, r.position.z), gs.recruits.has(r.id)])
	check(not gs.recruits.has(r.id) and gs.live_of(site.id).has(r.id), "The recruit joined %s's garrison" % site.id)
	var have := g.count(&"footman")
	var told := {}
	for i in 30:
		await wait_seconds(0.2)
		told = await ask(a, "castles")
		have = g.count(&"footman")
		if int((told.get(String(site.id), {}) as Dictionary).get("footman", -1)) == have:
			break
	check(have >= want and int((told.get(String(site.id), {}) as Dictionary).get("footman", -1)) == have,
			"BotA is told castle %s has %d footmen (%d before the recruit)" % [site.id, have, want - 1])


func _human_vs_dragon(a: int, pa: NetPlayer) -> void:
	var session := main().session
	var fauna := session.fauna
	# The run script starts BotH (a human) once this file is there.
	var marker := FileAccess.open(out_dir.path_join("want_human"), FileAccess.WRITE)
	if marker != null:
		marker.store_string("1")
		marker.close()
	check(await _wait_until(func() -> bool: return _bots.has("BotH"), 90.0), "BotH should join as a human")
	if not _bots.has("BotH"):
		return
	var hp: int = _bots["BotH"]
	var ph: NetPlayer = session.players[hp]
	var h := ph.body as HumanBody
	check(h != null and ph.dragon == null, "BotH plays a human on the server")
	var d := pa.dragon
	if h == null or d.vitals.dead or d.is_egg():
		check(false, "BotA is about for the human (%s)" % [d.vitals.dead])
		return
	var id_a := d.net_id
	var id_h := h.net_id
	session.settings.pvp = 1.0
	d.vitals.reset()
	fauna.garrisons.enabled = false

	# BotH stands 12 m in front of BotA; each sees the other.
	session.teleport_player(hp, _in_front_of(d, 12.0))
	await ask(hp, "settle")
	await wait_seconds(1.0)
	var view_a := await ask(a, "view")
	var view_h := await ask(hp, "view")
	check(_near(view_a, id_h, h.global_position, NEAR), "BotA sees BotH's human where the server has it: %s" % _miss(view_a, id_h, h.global_position))
	check(_near(view_h, id_a, d.global_position, NEAR), "BotH sees BotA's dragon where the server has it: %s" % _miss(view_h, id_a, d.global_position))
	check(_near(view_h, id_h, h.global_position, NEAR), "The server's copy of BotH matches BotH's own body")

	# BotH draws its bow fully and looses at BotA.
	var a_health := d.vitals.health.value
	var shots := int(session.abilities.stats.get("player_shots", 0))
	var shot := await ask(hp, "shoot", {"target": CombatRules.dragon_centre(d.def, d.global_position)})
	await wait_seconds(1.0)
	note("human_shot", [shot, a_health - d.vitals.health.value, session.weapons.last_result])
	check(int(session.abilities.stats.get("player_shots", 0)) == shots + 1, "BotH's arrow flies on the server (%s)" % session.weapons.last_result)
	check(d.vitals.health.value < a_health, "BotH's arrow hurts BotA (%.1f)" % (a_health - d.vitals.health.value))

	# BotA bites and claws BotH.
	d.vitals.reset()
	session.teleport_player(hp, _in_front_of(d, 0.8))
	await ask(hp, "settle")
	var h_health := h.vitals.health.value
	var human_hits := pa.human_hits
	await ask(a, "bite", {"hold": 0.2})
	await wait_seconds(0.3)
	note("bite_human", [pa.last_bite, h_health - h.vitals.health.value])
	check(absf(h_health - h.vitals.health.value - d.def.bite_damage) < 0.5 and pa.human_hits == human_hits + 1,
			"BotA's bite hurts BotH by its bite damage (%s, %.1f)" % [pa.last_bite, h_health - h.vitals.health.value])
	await wait_seconds(d.def.claw_cooldown)
	h_health = h.vitals.health.value
	await ask(a, "claw")
	await wait_seconds(0.3)
	note("claw_human", [pa.last_claw, h_health - h.vitals.health.value])
	check(absf(h_health - h.vitals.health.value - d.def.claw_damage) < 0.5, "BotA's claw hurts BotH by its claw damage (%s)" % pa.last_claw)
	var vh := await ask(hp, "vitals")
	check(absf(float(vh.get("health", 0.0)) - h.vitals.health.value) < 3.0, "BotH knows it was hurt (%s vs %.1f)" % [vh.get("health"), h.vitals.health.value])
	session.settings.pvp = 0.0
	await wait_seconds(d.def.claw_cooldown + 0.2)
	h_health = h.vitals.health.value
	await ask(a, "claw")
	await wait_seconds(0.3)
	check(h.vitals.health.value >= h_health, "With PvP off BotA's claw does not reach BotH (%s)" % pa.last_claw)
	session.settings.pvp = 1.0
	h.vitals.reset()

	# A tame horse beside BotH: it gets on with the use key, BotA sees it
	# riding, it gallops. Far enough from BotA that the horse does not bolt.
	session.teleport_player(hp, _in_front_of(d, 120.0))
	await ask(hp, "settle")
	var kinds := RideRules.kinds()
	var horse := fauna.spawn(kinds[0], 1.0, h.global_position + Vector3(1.5, 0.0, 0.0), fauna.sim.new_group(), 0.0)
	horse.tame = true
	await wait_seconds(0.5)
	await ask(hp, "use")
	await wait_seconds(0.5)
	check(h.is_mounted(), "BotH gets on the tame horse with the use key (%s)" % session.rides.last_result)
	await wait_seconds(1.0)
	var riding := await ask(a, "riding")
	check((riding.get("ids", []) as Array).has(id_h), "BotA sees BotH riding (%s)" % [riding])
	var start := h.global_position
	var rejected := ph.rejected_moves
	await ask(hp, "gallop", {"seconds": 4.0})
	await wait_seconds(0.5)
	note("gallop_m", start.distance_to(h.global_position))
	check(start.distance_to(h.global_position) > 30.0, "BotH gallops more than 30 m (%.0f)" % start.distance_to(h.global_position))
	check(ph.rejected_moves == rejected, "A gallop is an honest move (%d rejected)" % (ph.rejected_moves - rejected))
	view_a = await ask(a, "view")
	check(_near(view_a, id_h, h.global_position, 3.0), "BotA sees the rider where the server has it: %s" % _miss(view_a, id_h, h.global_position))
	var vr := await ask(hp, "ride")
	check(bool(vr.get("mounted", false)), "BotH's own client knows it rides (%s)" % [vr])

	# BotA claws the rider: the horse takes most of it.
	if h.is_mounted():
		session.teleport_player(hp, _in_front_of(d, 1.5))
		await ask(hp, "settle")
		await wait_seconds(d.def.claw_cooldown)
		var horse_before := h.horse_health
		h_health = h.vitals.health.value
		await ask(a, "claw")
		await wait_seconds(0.3)
		var horse_lost := horse_before - h.horse_health
		var rider_lost := h_health - h.vitals.health.value
		note("claw_rider", [pa.last_claw, horse_lost, rider_lost])
		check(horse_lost > rider_lost and horse_lost > 0.0, "The horse takes most of BotA's claw (%.1f, rider %.1f)" % [horse_lost, rider_lost])
		await _gust_human(a, hp, pa, ph, d, h, id_h)

	# XP: a deer BotH kills reaches BotH's client.
	var deer := fauna.spawn(FaunaDef.find(&"deer"), 1.0, h.global_position + Vector3(3.0, 0.0, 0.0), fauna.sim.new_group(), 0.0)
	fauna.damage(deer.id, 1000.0, -h.net_id)
	check(h.experience.xp > 0.0, "Killing a deer gives BotH XP (%.1f)" % h.experience.xp)
	await wait_seconds(1.0)
	var xh := await ask(hp, "xp")
	check(absf(float(xh.get("xp", -1.0)) - h.experience.xp) < 0.01, "BotH's client has its XP (%s vs %.1f)" % [xh.get("xp"), h.experience.xp])

	# An ancient tree (Phase 30): BotH climbs its trunk on its own client;
	# the server takes the climb as honest and BotA sees BotH up the trunk.
	if h.is_mounted():
		await ask(hp, "use")
		await wait_seconds(0.5)
	var tree := world().ancient_trees().nearest(h.global_position, WorldCommands.TREE_LOOK)
	check(tree != null, "An ancient tree near BotH")
	if tree != null:
		# On the ground a few steps from the bark, between two roots.
		var side := Vector3(cos(AncientTreeShape.TURN), 0.0, sin(AncientTreeShape.TURN))
		var near_bark := tree.to_world(side * (tree.shape.trunk_radius_at(0.0) + 2.5))
		near_bark.y = world().shape.height_at(near_bark.x, near_bark.z) + 1.0
		session.teleport_player(hp, near_bark)
		await ask(hp, "settle")
		var climb_rejected := ph.rejected_moves
		var y0 := h.global_position.y
		var cl := await ask(hp, "climb", {"tree": tree.id, "seconds": 20.0})
		note("climb", [cl, h.global_position.y - y0])
		check(cl.get("mode", "") == "cling", "BotH holds on to the trunk on its client (%s)" % [cl])
		check(h.global_position.y > y0 + 4.0, "The server has BotH up the trunk (%.1f m)" % (h.global_position.y - y0))
		check(ph.rejected_moves == climb_rejected, "The climb is an honest move (%d rejected, %s)" % [ph.rejected_moves - climb_rejected, ph.last_rejection])
		# BotA watches from the ground nearby (the tree BotH found may be far
		# from where BotA was).
		var watch := tree.to_world(side * (tree.shape.ground_reach + 15.0))
		watch.y = world().shape.height_at(watch.x, watch.z) + 1.0
		session.teleport_player(a, watch)
		await ask(a, "settle")
		await wait_seconds(1.0)
		view_a = await ask(a, "view")
		check(_near(view_a, id_h, h.global_position, 3.0), "BotA sees BotH up the trunk: %s" % _miss(view_a, id_h, h.global_position))
		await ask(hp, "letgo")

	# BotA kills BotH: BotA gains the kill XP; BotH comes back on foot with its XP.
	var a_xp := d.experience.xp
	var h_xp := h.experience.xp
	session.teleport_player(hp, _in_front_of(d, 0.8))
	await ask(hp, "settle")
	h.vitals.health.set_value(3.0)
	await wait_seconds(d.def.bite_cooldown)
	for i in 3:
		await ask(a, "bite", {"hold": 0.2})
		await wait_seconds(d.def.bite_cooldown + 0.1)
		if h.vitals.dead:
			break
	note("kill_human", [pa.last_bite, d.experience.xp - a_xp])
	check(h.vitals.dead, "BotA's bite kills BotH (%s)" % pa.last_bite)
	var want := LevelRules.human_player_kill_xp(HumanDef.by_id(h.def.look)) * session.settings.xp_gain
	check(d.experience.xp >= a_xp + want - 0.01, "BotA gets the kill XP (%.1f, want %.1f)" % [d.experience.xp - a_xp, want])
	check(await _wait_until(func() -> bool: return not h.vitals.dead, Session.RESPAWN_SECONDS + 10.0), "BotH comes back")
	check(not h.is_mounted() and absf(h.experience.xp - h_xp) < 0.01, "on foot, its XP kept (%.1f)" % h.experience.xp)
	await ask(hp, "settle")
	var vback := await ask(hp, "vitals")
	check(not bool(vback.get("dead", true)), "BotH's client knows it is alive again")

	ask_later(hp, "leave")
	check(await _wait_until(func() -> bool: return not session.players.has(hp), 10.0), "The server drops BotH when it leaves")
	await wait_seconds(1.0)
	view_a = await ask(a, "view")
	check(not view_a.has(id_h), "BotA sees BotH's human go")


## A ground point `gap` m in front of `d`'s mouth (server).
## Wing gust (feature/wing-gust, task 5): BotA's gust throws the mounted
## BotH off its horse and knocks it down on BotH's own machine (gust_hit):
## pushed, lying, its keys dead; the server sees it lying (FLAG3_DOWN),
## refuses its weapons and takes the push as an honest move.
func _gust_human(a: int, hp: int, pa: NetPlayer, ph: NetPlayer, d: Dragon, h: HumanBody, id_h: int) -> void:
	var session := main().session
	var rejected := ph.rejected_moves
	var from := h.global_position
	var watch := ask_later(hp, "watch_down", {"id": d.net_id, "seconds": 4.0})
	await wait_seconds(0.3)
	await ask(a, "gust")
	await wait_seconds(0.3)
	note("bot_gust_human", pa.last_gust)
	check(pa.last_gust.contains("knocked down 1"), "BotA's gust knocks BotH down (%s)" % pa.last_gust)
	check(not h.is_mounted(), "and throws it off its horse")
	check(ph.effects.is_down(), "The server keeps BotH down")
	check(session.weapons.apply(hp, {"do": "press"}) == "knocked down", "and refuses its weapons meanwhile")
	await wait_seconds(0.3)
	check(h.is_knocked_down(), "The server sees BotH lying (FLAG3_DOWN)")
	var seen := await _reply(watch, 10.0)
	note("bot_gust_watch", seen)
	check(bool(seen.get("gust", false)), "BotH sees BotA's wings beat (FLAG3_GUST)")
	check(float(seen.get("down", 0.0)) > 0.5, "BotH's own machine is knocked down (gust_hit, %.1f s)" % float(seen.get("down", 0.0)))
	check(float(seen.get("knock", 0.0)) > 1.0, "and pushed (%.1f m/s)" % float(seen.get("knock", 0.0)))
	check(not bool(seen.get("mounted", true)), "BotH's client knows it is off the horse")
	check(float(seen.get("walked_down", 1.0)) < 0.3, "Its move key does nothing while down (%.2f m)" % float(seen.get("walked_down", 1.0)))
	note("bot_gust_pushed_m", Vector2(h.global_position.x - from.x, h.global_position.z - from.z).length())
	check(ph.rejected_moves == rejected, "The push is an honest move (%d rejected: %s)" % [ph.rejected_moves - rejected, ph.last_rejection])
	check(not ph.effects.is_down() and not h.is_knocked_down(), "BotH is up again")
	session.weapons.apply(hp, {"do": "release"})
	for c: Creature in main().session.fauna.sim.creatures.values():
		if c.def.id == &"horse" and not c.tame:
			main().session.fauna.remove(c.id)


func _in_front_of(d: Dragon, gap: float) -> Vector3:
	var forward := Vector3(-sin(d.motion.yaw), 0.0, -cos(d.motion.yaw))
	var mouth := d.mouth()
	var at := Vector3(mouth.x, 0.0, mouth.z) + forward * gap
	return main().session.combat.ground_below(Vector3(at.x, mouth.y + 4.0, at.z)) + Vector3.UP * 0.2


func _raid(a: int, b: int, pa: NetPlayer, pb: NetPlayer) -> void:
	var session := main().session
	var fauna := session.fauna
	var raids := session.raids
	var back_a := pa.dragon.global_position
	var back_b := pb.dragon.global_position
	var site := world().castle_sites().nearest(back_a)
	check(site != null, "A castle for the raid")
	if site == null or pa.dragon.vitals.dead:
		return
	fauna.garrisons.enabled = false  # only the raiders come out
	var at := _ground_point(site.centre + Vector3(200.0, 0.0, 0.0))
	var nest := session.nesting.add("BotA", pa.dragon.species.id, at - Vector3.UP, 0.0, 0.6)
	session.brood.lay(nest)
	check(nest.young.size() == 1, "An egg in BotA's raided nest")
	if nest.young.is_empty():
		fauna.garrisons.enabled = true
		session.nesting.remove(nest.id)
		return
	nest.young[0]["warmth"] = 1.0
	var egg_id := session.brood.of_nest(nest.id)[0].dragon.net_id
	# Both 80-90 m off: near enough for a march, out of the raiders' way.
	session.teleport_player(a, _ground_point(nest.position + Vector3(80.0, 0.0, 0.0)))
	session.teleport_player(b, _ground_point(nest.position + Vector3(0.0, 0.0, 90.0)))
	await ask(a, "settle")
	await ask(b, "settle")
	raids.update()
	check(raids.timer_of(nest.id).get("castle", &"") == site.id, "Castle %s times a raid on BotA's nest" % site.id)
	if raids.timer_of(nest.id).is_empty():
		fauna.garrisons.enabled = true
		session.nesting.remove(nest.id)
		return
	var horns_b := int((await ask(b, "sounds")).get("played", {}).get(String(RaidService.HORN), 0))
	var horns_a := int((await ask(a, "sounds")).get("played", {}).get(String(RaidService.HORN), 0))
	var clock := world().clock
	raids.set_next(nest.id, clock.seconds + RaidRules.warning_seconds(site.def, clock.day_length))
	raids.update()
	await wait_seconds(1.0)
	var heard_a := await ask(a, "sounds")
	var told_a := await ask(a, "nests")
	note("raid_horn_a", told_a.get("message"))
	check(int(heard_a.get("played", {}).get(String(RaidService.HORN), 0)) == horns_a + 1, "BotA hears the war horn (%s)" % [heard_a.get("played")])
	check(str(told_a.get("message")).contains("war horn"), "BotA is told raiders are coming (%s)" % [told_a.get("message")])
	var heard_b := await ask(b, "sounds")
	check(int(heard_b.get("played", {}).get(String(RaidService.HORN), 0)) == horns_b, "BotB, not of the nest, hears no horn")
	nest.young[0]["warmth"] = 1.0
	raids.set_next(nest.id, clock.seconds)
	raids.update()
	var p := raids.party_of(nest.id)
	check(not p.is_empty(), "A party marches on BotA's nest")
	if not p.is_empty():
		var members: Array = (p["members"] as Array).duplicate()
		await wait_seconds(1.5)
		var seen_a := await ask(a, "creatures")
		var seen_b := await ask(b, "creatures")
		var in_a := 0
		var in_b := 0
		for id: int in members:
			in_a += 1 if seen_a.get("ids", []).has(id) else 0
			in_b += 1 if seen_b.get("ids", []).has(id) else 0
		check(in_a == members.size() and in_b == members.size(), "Both bots see the party of %d (BotA %d, BotB %d)" % [members.size(), in_a, in_b])
		var gone := false
		for i in 30:
			# Kept warm (its parent is out of the raiders' way, too far to warm it).
			for rec: Dictionary in nest.young:
				rec["warmth"] = 1.0
			await wait_seconds(3.0)
			var st := await ask(a, "stages")
			await ask(b, "view")
			if not st.has(egg_id):
				gone = true
				break
		check(gone and int(raids.party_of(nest.id).get("struck", 0)) == 1, "The raiders break the egg; BotA sees it go (%s)" % [raids.describe_party(nest)])
		var stages_b := await ask(b, "stages")
		check(not stages_b.has(egg_id), "and BotB")
		var said := await ask(a, "nests")
		note("raid_egg_a", said.get("message"))
		check(str(said.get("message")).contains("egg was broken"), "BotA is told (%s)" % [said.get("message")])
		var home := false
		for i in 40:
			await wait_seconds(3.0)
			await ask(a, "view")
			await ask(b, "view")
			if raids.party_of(nest.id).is_empty():
				home = true
				break
		check(home, "The party goes home (%s)" % [raids.describe_party(nest)])
		var out := 0
		for c: Creature in fauna.sim.creatures.values():
			out += 1 if c.raid != 0 else 0
		check(out == 0, "Nobody is on a raid any more (%d)" % out)
	fauna.garrisons.enabled = true
	session.nesting.remove(nest.id)
	session.teleport_player(a, back_a)
	session.teleport_player(b, back_b)
	await ask(a, "settle")
	await ask(b, "settle")


func _levelling(a: int, b: int, pa: NetPlayer, pb: NetPlayer) -> void:
	var session := main().session
	var health_before := pa.dragon.def.max_health
	var before_a: Dictionary = (await ask(a, "sounds")).get("played", {})
	var before_b: Dictionary = (await ask(b, "sounds")).get("played", {})
	var gain := session.give_xp(pa, LevelRules.xp_for_level(3), "the multiplayer test")
	check(pa.dragon.experience.level() == 3, "BotA should reach level 3 on the server (%.0f XP)" % pa.dragon.experience.xp)
	await wait_seconds(0.5)
	var seen := await ask(a, "xp")
	note("xp_a", seen)
	check(absf(float(seen.get("xp", -1.0)) - pa.dragon.experience.xp) < 0.01, "BotA's client should get its XP (%s, server %.1f)" % [seen.get("xp"), pa.dragon.experience.xp])
	check(int(seen.get("level", 0)) == 3 and str(seen.get("message")).contains("Level 3"), "and be told of its level (%s: %s)" % [seen.get("level"), seen.get("message")])
	check(gain > 0.0 and int(seen.get("points", 0)) == 2, "with 2 points to spend (%s)" % [seen.get("points")])
	var other := await ask(b, "xp")
	check(not str(other.get("message")).contains("Level 3"), "BotB should not hear of BotA's level")
	# Sound cues (Phase 13 task 2): the level chime only to BotA; a growl at
	# BotA to whoever is within its reach; one far from both to nobody.
	# Cues go unreliable (Session.sound_cue): under load one can be lost
	# (full check 2026-12-30), so the near growl is sent again, up to 3
	# times, until BotA has it; the far one is checked on its own.
	var growl := SoundDef.load_by_id(&"growl")
	var b_hears := SoundCueRules.hears(pa.dragon.global_position, pb.dragon.global_position, SoundCueRules.reach(growl))
	var heard_a := {}
	var sends := 0
	while sends < 3:
		session.cue(&"growl", pa.dragon.global_position)
		sends += 1
		await wait_seconds(0.5)
		heard_a = (await ask(a, "sounds")).get("played", {})
		if int(heard_a.get("growl", 0)) > int(before_a.get("growl", 0)):
			break
	var near_a := int(heard_a.get("growl", 0))
	session.cue(&"growl", pa.dragon.global_position + Vector3(5000.0, 0.0, 0.0))
	await wait_seconds(0.5)
	heard_a = (await ask(a, "sounds")).get("played", {})
	var heard_b: Dictionary = (await ask(b, "sounds")).get("played", {})
	note("sounds_a", heard_a)
	note("sounds_b", heard_b)
	note("growl_sends", sends)
	check((int(heard_a.get("level_up", 0)) - int(before_a.get("level_up", 0))) == 1, "BotA's client should chime for its level (%s)" % [heard_a])
	check((int(heard_b.get("level_up", 0)) - int(before_b.get("level_up", 0))) == 0, "BotB's should not (%s)" % [heard_b])
	check(near_a - int(before_a.get("growl", 0)) == 1, "A growl at BotA is heard there once (%d sent: %s)" % [sends, heard_a])
	check(int(heard_a.get("growl", 0)) == near_a, "and the far one not (%s)" % [heard_a])
	var b_got := int(heard_b.get("growl", 0)) - int(before_b.get("growl", 0))
	check((b_got >= 1 and b_got <= sends) if b_hears else b_got == 0, "BotB hears it only within its reach (%.0f m away, %d sent: %s)" % [
			pa.dragon.global_position.distance_to(pb.dragon.global_position), sends, heard_b])
	# Buys from the client (the upgrade screen's path: Session.ask_upgrade).
	for i in 2:
		var bought := await ask(a, "buy", {"id": "tough_hide"})
		check(str(bought.get("message")).contains("rank %d" % (i + 1)), "BotA's buy %d should be answered (%s)" % [i + 1, bought.get("message")])
	check(int(pa.dragon.experience.upgrades.get("tough_hide", 0)) == 2, "The server should give BotA rank 2 (%s)" % [pa.dragon.experience.upgrades])
	check(pa.dragon.def.max_health > health_before * 1.15, "BotA's health should grow on the server (%.0f → %.0f)" % [health_before, pa.dragon.def.max_health])
	var refused := await ask(a, "buy", {"id": "strong_claws"})
	check(str(refused.get("message")).contains("point") and not pa.dragon.experience.upgrades.has("strong_claws"), "With no points left a buy is refused (%s)" % [refused.get("message")])
	seen = await ask(a, "xp")
	check(int((seen.get("upgrades", {}) as Dictionary).get("tough_hide", 0)) == 2 and int(seen.get("points", -1)) == 0, "BotA's client should know its ranks (%s, %s points)" % [seen.get("upgrades"), seen.get("points")])
	check(absf(float(seen.get("max_health", 0.0)) - pa.dragon.def.max_health) < 0.01, "and use the server's numbers (health %s, server %.1f)" % [seen.get("max_health"), pa.dragon.def.max_health])
	check(absf(float(seen.get("health_bar", 0.0)) - pa.dragon.vitals.health.max_value) < 0.5, "its health bar too (%s, server %.1f)" % [seen.get("health_bar"), pa.dragon.vitals.health.max_value])
	# Tough hide grows the dragon, and the other player sees it bigger.
	var big := pa.dragon.size()
	check(big > 1.05, "Tough hide makes BotA's dragon bigger on the server (%.2f)" % big)
	var seen_size := float((await ask(b, "size_of", {"id": pa.dragon.net_id})).get("size", -1.0))
	note("size_seen_by_b", seen_size)
	check(seen_size < 0.0 or absf(seen_size - big) < 0.001, "BotB draws it at the same size (%.2f, server %.2f; -1: out of sight)" % [seen_size, big])
	session.reset_upgrades(a)
	session.set_player_xp(a, 0.0)


func _family(a: int, b: int, pa: NetPlayer, pb: NetPlayer, home: Vector3) -> void:
	var session := main().session
	var adult := GrowthRules.adult(GrowthRules.stages())
	for peer in [a, b]:
		session.set_player_age(peer, adult.from_day)
		(session.players[peer] as NetPlayer).dragon.vitals.reset()
	var species := pa.dragon.species
	var spot := NestCommands.find_spot(session, species, NestDef.of(species.id), Vector2(home.x + 60.0, home.z))
	check(not spot.is_empty(), "There should be a nesting place for the family")
	if spot.is_empty():
		return
	var floor_at: Vector3 = spot["floor"]
	var nest := session.nesting.add("BotA", species.id, floor_at, 0.0, 1.0)
	session.teleport_player(a, floor_at + Vector3(-2.0, 1.0, 0.0))
	session.teleport_player(b, floor_at + Vector3(2.5, 1.0, 0.0))
	await ask(a, "settle")
	await ask(b, "settle")
	var id_b := pb.dragon.net_id
	var displays := session.courtship.displays
	await ask(a, "call", {"to": id_b})
	check(await _wait_until(func() -> bool: return session.courtship.displays == displays + 1, 2.0), "The server should hear BotA's mating call to BotB (%d)" % session.courtship.displays)
	check(session.emotes.last_emote == EmoteRules.MATING_CALL, "It came as an emote")
	await wait_seconds(0.3)
	var asked := await ask(b, "nests")
	check(str(asked.get("message")).contains("BotA calls to you"), "BotB should be asked to answer (%s)" % [asked.get("message")])
	check(not nest.has_partner(), "One call pairs nobody")
	var seen_icon := await ask(b, "emotes")
	check(int(seen_icon.get("shown_id", 0)) == pa.dragon.net_id and str(seen_icon.get("shown")) == "mating_call", "BotB sees BotA's mating call over its head (%s)" % [seen_icon])
	await ask(b, "call", {"to": pa.dragon.net_id})
	check(await _wait_until(func() -> bool: return nest.partner == "BotB", 3.0), "BotB's answer should make them a pair (%s)" % session.courtship.last_pair_refusal)
	await wait_seconds(0.5)
	var seen_a := await ask(a, "nests")
	var seen_b := await ask(b, "nests")
	note("pair", [seen_a, seen_b])
	for seen: Dictionary in [seen_a, seen_b]:
		check(str(seen.get("partners", {}).get(nest.id, "")) == "BotB" and str(seen.get("owners", {}).get(nest.id, "")) == "BotA",
				"Both clients should know the nest is BotA's and BotB's (%s)" % [seen])
		check(str(seen.get("message")).contains("are a pair"), "and be told they are a pair (%s)" % [seen.get("message")])
	check(not session.combat.can_hurt(pa.dragon, pb.dragon) and not session.combat.can_hurt(pb.dragon, pa.dragon),
			"The two of a pair should not hurt each other")
	# Paired: each is the other's family; an order to the partner is a message.
	var knows := false
	for i in 8:
		var fa := await ask(a, "emotes")
		knows = (fa.get("family", []) as Array).has(id_b)
		if knows:
			break
		await wait_seconds(0.4)
	check(knows, "BotA's client should know BotB as family")
	var orders := session.emotes.orders
	await ask(a, "order", {"to": id_b, "emote": "follow"})
	check(await _wait_until(func() -> bool: return session.emotes.orders == orders + 1, 2.0), "The server takes BotA's order to its partner (%s)" % session.emotes.last_refusal)
	await wait_seconds(0.3)
	var told := await ask(b, "nests")
	check(str(told.get("message")).contains("BotA: follow me!"), "BotB is told (%s)" % [told.get("message")])

	# BotB lays; the egg is on both clients.
	var food_before := pb.dragon.vitals.food.fraction()
	var laid := await ask(b, "nest_key", {"seconds": NestService.HOLD_SECONDS + 0.5})
	await wait_seconds(0.5)
	check(nest.young.size() == 1, "BotB should lay an egg in the shared nest (%s; %s)" % [session.brood.last_refusal, laid.get("message")])
	if nest.young.is_empty():
		return
	check(pb.dragon.vitals.food.fraction() < food_before - BroodRules.LAY_FOOD * 0.9, "It should cost BotB food")
	var egg := session.brood.of_nest(nest.id)[0]
	var egg_id := egg.dragon.net_id
	var stages_a := await ask(a, "stages")
	check(stages_a.get(egg_id, {}).get("stage", "") == "egg", "BotA should see the egg (%s)" % [stages_a.get(egg_id)])
	check(not session.combat.can_hurt(pa.dragon, egg.dragon) and not session.combat.can_hurt(pb.dragon, egg.dragon),
			"Neither of the pair should hurt the egg")
	# Each of them warms it alone.
	var rec: Dictionary = nest.young[0]
	for who: Array in [["BotB", a], ["BotA", b]]:
		session.teleport_player(who[1], floor_at + Vector3(40.0, 1.0, 0.0))
		await wait_seconds(0.5)
		rec["warmth"] = 0.5
		await wait_seconds(1.5)
		check(float(rec["warmth"]) > 0.52, "%s alone should keep the egg warm (warmth %.3f)" % [who[0], float(rec["warmth"])])
		session.teleport_player(who[1], floor_at + Vector3(-2.0 if who[0] == "BotB" else 2.5, 1.0, 0.0))
		await ask(who[1], "settle")
	rec["warmth"] = 1.0

	# BotB dies and lives on as the egg, on its own client too, with a
	# share of its XP.
	session.set_player_xp(b, 400.0)
	pb.dragon.vitals.damage(10000.0, session.settings.effective())
	check(await _wait_until(func() -> bool: return pb.dragon.is_egg() and not pb.dragon.vitals.dead, Session.RESPAWN_SECONDS + 4.0),
			"BotB should live on as the egg (%s)" % pb.dragon.stage.id)
	await wait_seconds(1.0)
	var own_b := await ask(b, "stages")
	var heard_b := await ask(b, "nests")
	note("bloodline_b", heard_b.get("message"))
	check(own_b.get(id_b, {}).get("stage", "") == "egg", "BotB's client should know it is the egg (%s)" % [own_b.get(id_b)])
	check(str(heard_b.get("message")).contains("live on as your egg") and str(heard_b.get("message")).contains("BotA still keeps the nest"),
			"BotB should be told (%s)" % [heard_b.get("message")])
	check(pb.generation == 2 and nest.young.is_empty() and nest.partner == "BotB", "Generation 2; the egg's record is gone; the pair holds (%d, %s)" % [pb.generation, nest.describe()])
	check(pb.dragon.global_position.distance_to(floor_at) < 2.0, "BotB is in the nest")
	var heir_xp := LevelRules.heir_xp(400.0)
	var xp_b := await ask(b, "xp")
	check(absf(pb.dragon.experience.xp - heir_xp) < 0.5 and absf(float(xp_b.get("xp", -1.0)) - heir_xp) < 0.5,
			"BotB's egg keeps %.0f XP, on its client too (server %.1f, client %s)" % [heir_xp, pb.dragon.experience.xp, xp_b.get("xp")])

	# Dies again with no young: its line ends; the nest stays with BotA.
	pb.dragon.vitals.damage(10000.0, session.settings.effective())
	check(await _wait_until(func() -> bool: return not pb.dragon.vitals.dead and pb.generation == 1, Session.RESPAWN_SECONDS + 4.0), "BotB starts a new line")
	await wait_seconds(0.5)
	var ended := await ask(b, "nests")
	check(str(ended.get("message")).contains("Your nest stays with BotA"), "BotB should be told the nest stays with BotA (%s)" % [ended.get("message")])
	xp_b = await ask(b, "xp")
	check(float(xp_b.get("xp", -1.0)) == 0.0, "A new line: BotB's client has no XP (%s)" % [xp_b.get("xp")])
	check(session.nesting.nests.has(nest.id) and nest.owner == "BotA" and not nest.has_partner(), "The nest is BotA's alone (%s)" % nest.describe())
	var after_a := await ask(a, "nests")
	check(str(after_a.get("partners", {}).get(nest.id, "?")) == "", "BotA's client knows (%s)" % [after_a.get("partners")])
	session.nesting.remove(nest.id)
	session.teleport_player(a, home)
	session.teleport_player(b, home + Vector3(8.0, 0.0, 0.0))
	await ask(a, "settle")
	await ask(b, "settle")


## Terrain values at `points` on the server (worked out from the formula and
## the edit log: a dedicated server loads no voxels) and voxel values on
## both bots, plus each bot's log size: {"server": [...], "a": {...}, "b": {...}}.
## feature/tail-sweep: BotA sweeps its tail at BotB standing behind it.
## BotB is hurt and knocked back (on its own machine: `tail_hit`), sees the
## swing on BotA's puppet (FLAG3_TAIL), and the level op reaches both bots.
func _tail_sweep(a: int, b: int, pa: NetPlayer, pb: NetPlayer) -> void:
	var session := main().session
	var da := pa.dragon
	var hips := TailRules.hips(da.def, da.global_position, da.motion.yaw)
	# Clear of BotA's body (so it lands), well in the tail's reach.
	var gap := CombatRules.dragon_radius(pb.dragon.def) + 1.2
	session.teleport_player(b, _ground_point(hips - da.motion.forward() * gap))
	# As for the claw test: a second to arrive (a `settle` here waited for
	# a landing that did not come within its 30 s).
	await wait_seconds(1.0)
	pb.effects.clear()
	pb.dragon.vitals.reset()
	hips = TailRules.hips(da.def, da.global_position, da.motion.yaw)
	var from_hips := Vector2(pb.dragon.global_position.x - hips.x, pb.dragon.global_position.z - hips.z).length()
	var b_health := pb.dragon.vitals.health.value
	var log_size := world().edits.edit_log.size()
	var watch := ask_later(b, "watch_tail", {"id": da.net_id, "seconds": 4.0})
	await wait_seconds(0.3)
	await ask(a, "tail")
	await wait_seconds(0.3)
	note("bot_tail", [pa.last_tail, b_health - pb.dragon.vitals.health.value])
	check(pa.last_tail.begins_with("hit 1"), "BotA's tail sweep should hit BotB behind it (%s)" % pa.last_tail)
	check(absf(b_health - pb.dragon.vitals.health.value - da.def.tail_damage) < 0.5,
			"BotB should lose the tail's damage (%.1f of %.1f)" % [b_health - pb.dragon.vitals.health.value, da.def.tail_damage])
	var seen := await _reply(watch, 10.0)
	note("bot_tail_watch", seen)
	check(bool(seen.get("seen", false)), "BotB should see BotA's tail swing (FLAG3_TAIL)")
	check(float(seen.get("knock", 0.0)) > 1.0, "BotB's own machine should be told of the knock (tail_hit, %.1f m/s)" % float(seen.get("knock", 0.0)))
	var moved := Vector2(pb.dragon.global_position.x - hips.x, pb.dragon.global_position.z - hips.z).length() - from_hips
	note("bot_tail_knock_m", moved)
	check(moved > 0.5, "and the server should see it knocked back (%.2f m)" % moved)
	check(pa.last_tail.ends_with("levelled") and world().edits.edit_log.size() == log_size + 1, "The sweep on the ground should level (%s)" % pa.last_tail)
	var op := world().edits.edit_log.ops[world().edits.edit_log.size() - 1]
	check(op.kind == DigOp.Kind.LEVEL, "The new op is a level")
	var points: Array[Vector3] = [op.center + Vector3(1.5, 0.8, 0.5), op.center + Vector3(-1.5, 0.8, -0.5)]
	var values := await _probe_all(a, b, points)
	note("tail_level_values", values)
	_check_probes(values, world().edits.edit_log.size(), "BotA's tail level")
	pb.dragon.vitals.reset()


func _probe_all(a: int, b: int, points: Array[Vector3]) -> Dictionary:
	var server := []
	for p in points:
		# Voxels are read at the corner below the point.
		server.append(world().terrain_sdf(p.floor()))
	return {"server": server, "a": await ask(a, "probe", {"points": points}), "b": await ask(b, "probe", {"points": points})}


func _check_probes(values: Dictionary, log_size: int, what: String) -> void:
	for bot: String in ["a", "b"]:
		var r: Dictionary = values[bot]
		check(int(r.get("size", 0)) == log_size, "Bot %s should have all %d edits after %s (has %s)" % [bot, log_size, what, r.get("size")])
		var bot_values: Array = r.get("values", [])
		for i in values["server"].size():
			var sv: float = values["server"][i]
			check(sv > 0.0, "%s: the server's voxel %d should be air (%.2f)" % [what, i, sv])
			check(i < bot_values.size() and absf(float(bot_values[i]) - sv) < 0.1,
					"%s: bot %s's voxel %d should match the server (%s vs %.2f)" % [what, bot, i, bot_values[i] if i < bot_values.size() else "none", sv])


## Sends a command to a bot and waits for its reply.
func ask(peer: int, command: String, args: Dictionary = {}) -> Dictionary:
	return await _reply(ask_later(peer, command, args), 30.0)


## Sends a command; returns its id for `_reply`.
func ask_later(peer: int, command: String, args: Dictionary = {}) -> int:
	var id := _next_command
	_next_command += 1
	_asked[id] = command
	bot_command.rpc_id(peer, id, command, args)
	return id


func _reply(id: int, timeout: float) -> Dictionary:
	if not await _wait_until(func() -> bool: return _replies.has(id), timeout):
		check(false, "Bot command %d (%s) got no reply" % [id, _asked.get(id, "?")])
		return {}
	return _replies[id]


func _wait_until(condition: Callable, timeout: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await get_tree().physics_frame
	return false


func _ground_point(p: Vector3) -> Vector3:
	return Vector3(p.x, maxf(world().shape.height_at(p.x, p.z), TerrainShape.SEA_LEVEL) + 1.0, p.z)


func _distance(view: Dictionary, id: int, where: Vector3) -> float:
	return (view[id] as Vector3).distance_to(where) if view.has(id) else INF


func _near(view: Dictionary, id: int, where: Vector3, tolerance: float) -> bool:
	return _distance(view, id, where) <= tolerance


func _miss(view: Dictionary, id: int, where: Vector3) -> String:
	if not view.has(id):
		return "not seen at all"
	return "off by %.2f m" % _distance(view, id, where)


@rpc("any_peer", "call_remote", "reliable")
func bot_ready(bot_name: String) -> void:
	_bots[bot_name] = multiplayer.get_remote_sender_id()


@rpc("any_peer", "call_remote", "reliable")
func bot_reply(id: int, result: Dictionary) -> void:
	_replies[id] = result


# --- Bot --------------------------------------------------------------------------

func _run_bot() -> void:
	if main().config.body_kind == PlayerBody.KIND_HUMAN:
		await _run_human_bot()
		return
	check(await _wait_until(func() -> bool: return main().dragon != null, 30.0), "The bot should be welcomed and get a dragon")
	if failures.size() > 0:
		return
	var d := dragon()
	check(await wait_for_landing(60.0), "The bot's dragon should land after spawning")
	bot_ready.rpc_id(1, main().config.player_name)
	while true:
		if _commands.is_empty():
			if not await _wait_until(func() -> bool: return not _commands.is_empty(), 200.0):
				check(false, "The server stopped sending commands")
				return
		var c: Dictionary = _commands.pop_front()
		var result := {}
		match c["command"]:
			"view":
				result["time"] = world().clock.seconds
				result["weather"] = world().weather.to_dict()
				result["scents"] = main().session.scents.smelled
				result["storm"] = world().storm.to_dict()
				for id: int in main().session.dragons:
					result[id] = (main().session.dragons[id] as Dragon).global_position
				for id: int in main().session.bodies:
					result[id] = (main().session.bodies[id] as PlayerBody).global_position
			"riding":
				var ids := []
				for b: PlayerBody in main().session.bodies.values():
					if b is HumanBody and (b as HumanBody).is_mounted():
						ids.append(b.net_id)
				result["ids"] = ids
			"fly":
				d.input.look_yaw = d.motion.yaw
				d.input.move = Vector2(0.0, 1.0)
				d.input.flap = true
				var blocked := false
				var t_fly := Time.get_ticks_msec() + int(float(c["args"]["seconds"]) * 1000.0)
				while Time.get_ticks_msec() < t_fly:
					await get_tree().physics_frame
					blocked = blocked or not d.motion.flap_allowed
				result["flap_blocked"] = blocked
				d.input.flap = false
				d.input.move = Vector2(0.0, -1.0)  # brake down to land
				result["landed"] = await wait_for_landing(30.0)
				d.input.clear()
			"dig":
				d.input.look_yaw = d.motion.yaw
				d.input.dig = true
				var t_end := Time.get_ticks_msec() + int(float(c["args"]["seconds"]) * 1000.0)
				while Time.get_ticks_msec() < t_end:
					var forward := Vector3(-sin(d.motion.yaw), 0.0, -cos(d.motion.yaw))
					d.input.dig_target = d.dig_target_toward(d.chest() + forward * 3.0 + Vector3.DOWN * 3.0)
					# Nothing in reach: step forward to the edge of the hole.
					d.input.move = Vector2(0.0, 0.35) if d.input.dig_target == Vector3.INF else Vector2.ZERO
					await get_tree().physics_frame
				d.input.clear()
				await wait_seconds(0.5)
				result["size"] = world().edits.edit_log.size()
			"vitals":
				var v := main().session.local_vitals()
				for stat_name in Vitals.STATS:
					result[stat_name] = v.stat(stat_name).value
				result["exhausted"] = v.exhausted
				result["dead"] = v.dead
			"settings":
				result = main().session.settings.to_dict()
			"deaths":
				for id: int in main().session.dragons:
					result[id] = (main().session.dragons[id] as Dragon).is_dead()
			"stages":
				for id: int in main().session.dragons:
					var other := main().session.dragons[id] as Dragon
					result[id] = {"stage": String(other.stage.id), "type": String(other.species.id), "owner": other.owner_peer,
							"name": other.player_name, "flying": other.motion.mode == DragonMode.AIR}
			"cheat_flap":
				# Ignores the server's "exhausted" and keeps flapping upward.
				d.input.flap = true
				var t_cheat := Time.get_ticks_msec() + int(float(c["args"]["seconds"]) * 1000.0)
				while Time.get_ticks_msec() < t_cheat:
					await get_tree().physics_frame
					d.vitals.exhausted = false
				d.input.flap = false
				d.input.move = Vector2(0.0, -1.0)
				result["landed"] = await wait_for_landing(30.0)
				d.input.clear()
			"nest_key":
				d.input.nest = true
				await wait_seconds(float(c["args"]["seconds"]))
				d.input.nest = false
				result["message"] = "\n".join(main().session.nesting.current_message())
			"nests":
				var where := {}
				var owners := {}
				var partners := {}
				for n: BuiltNest in main().session.nesting.nests.values():
					where[n.id] = n.position
					owners[n.id] = n.owner
					partners[n.id] = n.partner
				result["nests"] = where
				result["owners"] = owners
				result["partners"] = partners
				result["message"] = "\n".join(main().session.nesting.current_message())
			"items":
				result["ids"] = world().items.items.keys()
				var carried := {}
				for item: FoodItem in world().items.items.values():
					carried[item.id] = item.carried_by
				result["carried_by"] = carried
				var loose := {}
				var bodies := {}
				for item: FoodItem in world().items.items.values():
					if item.is_part():
						loose[item.id] = item.label()
					elif item.dragon_type != &"":
						bodies[item.id] = {"type": String(item.dragon_type), "parts": PartRules.count(item.parts)}
				result["parts"] = loose
				result["bodies"] = bodies
			"breathe":
				d.input.look_yaw = d.motion.yaw
				d.input.look_pitch = float(c["args"].get("pitch", d.input.look_pitch))
				d.input.ability = true
				await wait_seconds(float(c["args"]["hold"]))
				d.input.ability = false
			"call", "order":
				# A mating call or an order to dragon `to`, as from the radial menu.
				var t := main().session.targeting
				t.set_target(Targeting.BODY, int(c["args"]["to"]))
				t.emote(EmoteRules.MATING_CALL if c["command"] == "call" else StringName(c["args"]["emote"]))
				await wait_physics_frames(8)
				if c["command"] == "call":
					await wait_seconds(Dragon.DISPLAY_ANIM + 0.2)
			"emotes":
				var em := main().session.emotes
				result["family"] = Array(em.family)
				result["shown_id"] = int(em.last_shown.get("id", 0))
				result["shown"] = String(em.last_shown.get("emote", ""))
			"breathing":
				for id: int in main().session.dragons:
					result[id] = (main().session.dragons[id] as Dragon).breathing
			"claw":
				d.input.claw = true
				await wait_physics_frames(3)
				d.input.claw = false
			"tail":
				d.input.tail = true
				await wait_physics_frames(3)
				d.input.tail = false
			"gust":
				d.input.gust = true
				await wait_physics_frames(3)
				d.input.gust = false
			"watch_tail":
				# Whether the dragon `id` is seen sweeping (its puppet's flag).
				var other: Dragon = main().session.dragons.get(int(c["args"]["id"]))
				var until := Time.get_ticks_msec() + int(float(c["args"]["seconds"]) * 1000.0)
				result["seen"] = false
				result["knock"] = 0.0
				var start := d.global_position
				while other != null and Time.get_ticks_msec() < until:
					await get_tree().physics_frame
					result["seen"] = result["seen"] or other.tail_anim > 0.0
					result["knock"] = maxf(result["knock"], d.effects.knock_velocity().length())
				result["moved"] = d.global_position.distance_to(start)
			"bite":
				d.input.bite = true
				await wait_seconds(float(c["args"]["hold"]))
				d.input.bite = false
			"castles":
				for id: StringName in main().session.entities.castles:
					result[String(id)] = main().session.entities.castles[id].get("garrison", {})
			"castle_econ":
				var cs := main().session.world.castle_sites().by_id(StringName(str(c["args"]["id"])))
				var told := EconomyCommands.told(main().session, cs) if cs != null else {}
				if not told.is_empty():
					result["coin"] = told.get("coin", -1)
					result["fed"] = told.get("fed", -1.0)
					var cstore := EconomyCommands.store_of(main().session, cs)
					var list := EconomyCommands.price_list(cstore, cs, main().session)
					var prices := {}
					for good: StringName in list:
						prices[String(good)] = [int(list[good]["buy"]), int(list[good]["sell"])]
					result["prices"] = prices
			"farms":
				for id: StringName in main().session.entities.farms:
					result[String(id)] = main().session.entities.farms[id]
			"walls":
				for id: StringName in main().session.entities.castles:
					var site := main().session.world.castle_sites().by_id(id)
					if site != null:
						result[String(id)] = site.broken.keys()
			"creatures":
				var fauna := main().session.fauna
				result["ids"] = fauna.known.keys()
				var where := {}
				var riding := []
				for id: int in fauna.last_states:
					var st := fauna.last_states[id] as CreatureState
					where[id] = st.position
					if st.riding:
						riding.append(id)
				result["where"] = where
				result["riding"] = riding
			"eat":
				d.input.eat = true
				var saw_eating := false
				var t_eat := Time.get_ticks_msec() + int(float(c["args"]["seconds"]) * 1000.0)
				while Time.get_ticks_msec() < t_eat:
					saw_eating = saw_eating or d.eating
					await get_tree().physics_frame
				d.input.eat = false
				result["eating_shown"] = saw_eating
				result["items_left"] = world().items.items.size()
			"bad_dig":
				main().session.request_dig.rpc_id(1, d.chest() + Vector3(50.0, 0.0, 0.0), false)
			"probe":
				var values := []
				for p: Vector3 in c["args"]["points"]:
					await wait_for_area(p, 4.0, 20.0)
					# Applied within a few ticks once loaded.
					await wait_physics_frames(5)
					values.append(world().voxel_sdf(p))
				result["values"] = values
				result["size"] = world().edits.edit_log.size()
				result["pending"] = world().edits.edit_log.pending_count
			"settle":
				result["landed"] = await wait_for_landing(30.0)
				await wait_physics_frames(30)
			"cheat":
				# Moves without asking the server, as a cheating client would.
				d.teleport(d.global_position + (c["args"]["offset"] as Vector3))
			"xp":
				var mine := main().session.local_dragon
				result["xp"] = mine.experience.xp
				result["level"] = mine.experience.level()
				result["points"] = main().session.upgrade_points(mine)
				result["upgrades"] = mine.experience.upgrades.duplicate()
				result["max_health"] = mine.def.max_health
				result["health_bar"] = main().session.local_vitals().health.max_value
				result["message"] = "\n".join(main().session.nesting.current_message())
			"size_of":
				# How big another dragon is drawn here (Tough hide grows it).
				var other: Dragon = main().session.dragons.get(int(c["args"]["id"]))
				result["size"] = other.size() if other != null else -1.0
			"sounds":
				var played := {}
				for id: StringName in main().session.cues.played:
					played[String(id)] = main().session.cues.played[id]
				result["played"] = played
			"buy":
				main().session.ask_upgrade(StringName(c["args"]["id"]))
				await wait_seconds(0.6)
				result["message"] = "\n".join(main().session.nesting.current_message())
			"leave":
				bot_reply.rpc_id(1, c["id"], result)
				await wait_seconds(0.2)
				multiplayer.multiplayer_peer.close()
				note("left", true)
				check(true, "Left the game")
				return
			"finish":
				bot_reply.rpc_id(1, c["id"], result)
				await wait_seconds(0.2)
				check(true, "Finished")
				return
		bot_reply.rpc_id(1, c["id"], result)


## A bot that plays a human (BotH): its own commands.
func _run_human_bot() -> void:
	var session := main().session
	check(await _wait_until(func() -> bool: return session.local_body is HumanBody, 30.0), "The bot should be welcomed as a human")
	if failures.size() > 0:
		return
	var h := body() as HumanBody  # keyboard control off: the bot drives it
	check(await _wait_grounded(h, 60.0), "The human should stand on the ground after spawning")
	bot_ready.rpc_id(1, main().config.player_name)
	while true:
		if _commands.is_empty():
			if not await _wait_until(func() -> bool: return not _commands.is_empty(), 200.0):
				check(false, "The server stopped sending commands")
				return
		var c: Dictionary = _commands.pop_front()
		var result := {}
		match c["command"]:
			"view":
				result["time"] = world().clock.seconds
				for id: int in session.bodies:
					result[id] = (session.bodies[id] as PlayerBody).global_position
			"settle":
				await wait_physics_frames(5)
				result["grounded"] = await _wait_grounded(h, 30.0)
				await wait_physics_frames(20)
			"vitals":
				var v := session.local_vitals()
				for stat_name in Vitals.STATS:
					result[stat_name] = v.stat(stat_name).value
				result["dead"] = v.dead
			"xp":
				result["xp"] = h.experience.xp
				result["level"] = h.experience.level()
			"ride":
				result["mounted"] = h.is_mounted()
				result["health"] = h.horse_health
			"shoot":
				# Takes up the bow, draws fully at the target and looses.
				var bow := WeaponDef.by_id(&"bow")
				session.weapons.switch_to(h, &"bow")
				await wait_seconds(WeaponHand.SWITCH_TIME + 0.2)
				var target: Vector3 = c["args"]["target"]
				var from := h.global_position + Vector3.UP * h.def.height * 0.88
				var to := target - from
				var flat := Vector2(to.x, to.z).length()
				h.input.look_yaw = atan2(-to.x, -to.z)
				h.input.look_pitch = atan2(to.y, flat) + bow.missile_def().gravity * flat / (2.0 * bow.missile_speed * bow.missile_speed)
				await wait_physics_frames(3)
				h.input.bite = true
				await wait_seconds(bow.draw_time + 0.15)
				h.input.bite = false
				await wait_physics_frames(3)
				result["hand"] = h.hand.describe()
			"use":
				h.input.dig = true
				await wait_physics_frames(3)
				h.input.dig = false
				await wait_seconds(0.3)
			"climb":
				# Faces the tree's trunk and walks into it, then climbs.
				var tree := world().ancient_trees().by_id(StringName(c["args"]["tree"]))
				if tree == null:
					var mine := world().ancient_trees().nearest(h.global_position, 3000.0)
					result["error"] = "no tree %s here; nearest %s" % [c["args"]["tree"], mine.id if mine != null else &"none"]
					bot_reply.rpc_id(1, c["id"], result)
					continue
				await _wait_until(func() -> bool: return world().tree_layer.is_in(tree.id), 90.0)
				var to := Vector3(tree.foot.x - h.global_position.x, 0.0, tree.foot.z - h.global_position.z)
				h.input.look_yaw = atan2(-to.x, -to.z)
				h.input.move = Vector2(0.0, 1.0)
				await wait_seconds(float(c["args"]["seconds"]))
				result["mode"] = DragonMode.NAMES[h.motion.mode]
				result["y"] = h.global_position.y
				h.input.move = Vector2.ZERO
				await wait_seconds(1.0)
			"letgo":
				h.input.flap = true
				await wait_physics_frames(3)
				h.input.clear()
				await _wait_grounded(h, 30.0)
			"watch_down":
				# Watches for dragon `id`'s gust and its own knock-down, holding
				# the move key all along (it must do nothing while down).
				var other: Dragon = session.dragons.get(int(c["args"]["id"]))
				var until := Time.get_ticks_msec() + int(float(c["args"]["seconds"]) * 1000.0)
				result["gust"] = false
				result["down"] = 0.0
				result["knock"] = 0.0
				var walked := 0.0
				var last := h.global_position
				h.input.look_yaw = h.motion.yaw
				h.input.move = Vector2(0.0, 1.0)
				while Time.get_ticks_msec() < until:
					await get_tree().physics_frame
					result["gust"] = result["gust"] or (other != null and other.gust_anim > 0.0)
					result["down"] = maxf(result["down"], h.motion.down_left)
					var k := h.motion.knock_velocity()
					result["knock"] = maxf(result["knock"], k.length())
					if h.motion.is_down() and k == Vector3.ZERO:
						walked += Vector2(h.global_position.x - last.x, h.global_position.z - last.z).length()
					last = h.global_position
				h.input.move = Vector2.ZERO
				result["walked_down"] = walked
				result["mounted"] = h.is_mounted()
			"gallop":
				h.input.look_yaw = h.motion.yaw
				h.input.look_pitch = 0.0
				h.input.move = Vector2(0.0, 1.0)
				h.input.sprint = true
				await wait_seconds(float(c["args"]["seconds"]))
				h.input.clear()
				await wait_seconds(1.0)
			"leave":
				bot_reply.rpc_id(1, c["id"], result)
				await wait_seconds(0.2)
				multiplayer.multiplayer_peer.close()
				note("left", true)
				check(true, "Left the game")
				return
		bot_reply.rpc_id(1, c["id"], result)


func _wait_grounded(h: HumanBody, seconds: float) -> bool:
	for i in roundi(seconds * 60.0):
		await get_tree().physics_frame
		if h.is_grounded():
			return true
	return false


@rpc("authority", "call_remote", "reliable")
func bot_command(id: int, command: String, args: Dictionary) -> void:
	_commands.append({"id": id, "command": command, "args": args})
