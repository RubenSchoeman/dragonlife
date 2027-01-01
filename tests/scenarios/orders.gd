extends AbilityScenario
## Phase 31 task c3: orders to the mate (T with it targeted, the radial menu). A
## fire adult builds a nest and settles a mate. Told to follow, it follows
## on foot and into the air, and 700 m from the nest it is still in the
## game, put down by its player when left behind. Told to stay, it stays
## where it was while the player goes on. Told to go home, it flies back to
## the nest and guards it. Told to attack, it follows and fights a wild
## dragon that bit its player and a deer its player struck. The order is in
## the nest's record and a mate brought back into the game keeps it, by
## its player. "All: go home" reaches it too.
## See docs/design/kin.md, "Task c3 — plan".
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 420.0


func run() -> void:
	var d := dragon()
	var s := session()
	var nesting := s.nesting
	var mates := s.mates
	var orders := s.orders
	var t := s.targeting
	check(orders != null, "The session has orders")
	check(await wait_for_landing(60.0), "The dragon lands")
	DebugConsole.execute("creative on")
	var said := DebugConsole.execute("nest spot")
	check(said.begins_with("Moved to"), "nest spot finds open land (%s)" % said)
	check(await wait_for_landing(60.0), "The dragon stands there")
	d.input.nest = true
	await wait_seconds(NestService.HOLD_SECONDS + 0.4)
	d.input.nest = false
	await wait_physics_frames(3)
	var nest := nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built")
	if nest == null:
		return
	var adult := GrowthRules.adult(GrowthRules.stages())
	var w := s.wild.spawn_at(DragonDef.load_by_id(&"fire"), adult, d.global_position + Vector3(0.0, 0.0, 25.0))
	_quiet(w.brain)
	await _until(func() -> bool: return w.brain.state == WildBrain.State.WARN, 3.0)
	DebugConsole.execute("court accept")
	DebugConsole.execute("mate settle")
	var g := mates.mate_of(d.player_name)
	check(g != null and nest.has_mate(), "The player has a mate at the nest")
	if g == null:
		return
	check(OrderRules.read(nest.mate) == OrderRules.HOME, "A new mate keeps to the nest")
	check(DebugConsole.execute("order").contains("mate: home"), "console order lists it (%s)" % DebugConsole.execute("order"))
	await _until(func() -> bool: return g.brain.state == MotherBrain.State.GUARD, 30.0)

	# Follow.
	check(await _order(g, EmoteRules.FOLLOW), "The mate takes the follow order (%s)" % orders.last_line)
	check(OrderRules.read(nest.mate) == OrderRules.FOLLOW and str(nest.mate.get("order_by", "")) == d.player_name, "It is in the nest's record (%s)" % [nest.mate])
	check("\n".join(nesting.current_message()).contains("follows you"), "The player is told (%s)" % "\n".join(nesting.current_message()))
	var walk_to := _dry_land(nest.position, 70.0)
	_go(walk_to)
	await wait_for_landing(20.0)
	check(await _until(func() -> bool: return _gap(g) < OrderRules.MATE_KEEP + 4.0 and g.pilot.on_ground(), 40.0),
			"It follows its player 70 m from the nest (%.1f m, %s)" % [_gap(g), g.brain.state_name()])
	check(g.brain.state == MotherBrain.State.ESCORT, "following (%s)" % g.brain.state_name())
	if not is_headless():
		await _shot("follow", g.dragon)

	# Into the air.
	s.teleport_local(d.global_position + Vector3.UP * 40.0)
	d.input.flap = true
	var flew := await _until(func() -> bool: return g.dragon.motion.mode == DragonMode.AIR, 15.0)
	check(flew, "It flies after its player (%s)" % g.brain.state_name())
	await wait_seconds(3.0)
	d.input.flap = false
	check(await wait_for_landing(60.0), "The player lands again")
	check(await _until(func() -> bool: return _gap(g) < OrderRules.MATE_KEEP + 4.0 and g.pilot.on_ground(), 40.0),
			"and it lands by it (%.1f m)" % _gap(g))

	# Far from the nest: still in the game, put down by its player.
	var far := _dry_land(nest.position, 700.0)
	_go(far)
	await wait_for_landing(20.0)
	check(await _until(func() -> bool: return mates.catch_ups > 0 and mates.mate_of(d.player_name) != null, 5.0),
			"Left far behind, it is put down near its player (%d)" % mates.catch_ups)
	g = mates.mate_of(d.player_name)
	if g == null:
		return
	check(await _until(func() -> bool: return _gap(g) < OrderRules.MATE_KEEP + 4.0, 30.0), "It is by its player 700 m from the nest (%.1f m)" % _gap(g))
	await wait_seconds(MateService.CHECK_EVERY / 60.0 * 3.0)
	check(mates.mate_of(d.player_name) == g, "and stays in the game there")

	# Stay.
	check(await _order(g, EmoteRules.STAY), "The mate takes the stay order (%s)" % orders.last_line)
	var spot := OrderRules.read_stay(nest.mate)
	check(spot != Vector3.INF and OrderRules.flat(spot, g.pilot.position) < 1.0, "Its stay spot is where it stood (%s)" % [nest.mate])
	_go(_dry_land(far, 60.0))
	await wait_for_landing(20.0)
	await wait_seconds(8.0)
	check(OrderRules.flat(g.pilot.position, spot) < OrderRules.STAY_ARRIVE + 1.0 and g.brain.state == MotherBrain.State.STAY,
			"It stays while its player goes 60 m off (%.1f m from its spot, %s)" % [OrderRules.flat(g.pilot.position, spot), g.brain.state_name()])
	if not is_headless():
		await _shot("stay", g.dragon)

	# Home: it flies back to the nest.
	check(await _order(g, EmoteRules.HOME), "The mate takes the home order (%s)" % orders.last_line)
	check(not nest.mate.has("stay_at") and not nest.mate.has("order_by"), "The record forgets the spot (%s)" % [nest.mate])
	check(await _until(func() -> bool: return g.brain.state == MotherBrain.State.GUARD and OrderRules.flat(g.pilot.position, nest.position) < MotherBrain.POST_DISTANCE + 2.0, 120.0),
			"It goes home and guards the nest (%.0f m, %s)" % [OrderRules.flat(g.pilot.position, nest.position), g.brain.state_name()])

	# Attack, away from the nest (at home it would fight a stranger anyway).
	_go(nest.position + Vector3(2.0, 0.0, 2.0))
	await wait_for_landing(20.0)
	check(await _order(g, EmoteRules.ATTACK), "The mate takes the attack order (%s)" % orders.last_line)
	var field := _dry_land(nest.position, 200.0)
	_go(field)
	await wait_for_landing(20.0)
	check(await _until(func() -> bool: return _gap(g) < OrderRules.MATE_KEEP + 4.0 and g.pilot.on_ground(), 60.0),
			"Told to attack, it follows its player first (%.1f m)" % _gap(g))
	var foe := s.wild.spawn_at(DragonDef.load_by_id(&"fire"), adult, _ground(d.global_position + Vector3(20.0, 0.0, 0.0)))
	_quiet(foe.brain)
	await wait_physics_frames(2)
	check(orders.hostile_for(d.player_name, 0) == 0, "A wild dragon that did nothing is no hostile")
	s.combat.hurt_dragon(d, 5.0, foe.dragon)
	check(orders.hostile_for(d.player_name, 0) == HostileRules.body_key(foe.dragon.net_id), "It bit the player: hostile")
	var foe_npc := s.npc_of(foe.dragon)
	check(await _until(func() -> bool: return foe_npc.last_attacker == g.dragon.net_id or foe.dragon.vitals.dead, 40.0),
			"The mate fights it (%s, foe hurt %d times)" % [g.brain.state_name(), foe_npc.hits])
	if not is_headless():
		await _shot("attack", foe.dragon)
	s.wild.clear()
	await wait_physics_frames(4)
	s.fauna.paused = true
	var deer := s.fauna.sim.spawn(fauna_def(&"deer"), 1.0, _ground(d.global_position + Vector3(-12.0, 0.0, 6.0)))
	await wait_physics_frames(GuardianService.SENSE_EVERY + 2)
	check(g.hostile == 0, "A deer the player did not strike is left alone")
	s.fauna.damage(deer.id, 1.0, -d.net_id)
	var full := deer.health
	check(await _until(func() -> bool: return g.hostile == deer.id, 2.0), "The player strikes a deer: the mate goes for it (%d)" % g.hostile)
	check(await _until(func() -> bool: return not deer.is_alive() or deer.health < full - 0.01, 30.0),
			"and claws it (%.0f of %.0f, %s)" % [deer.health, full, g.brain.state_name()])
	s.fauna.paused = false

	# Saved and brought back: the order holds, by its player.
	check(OrderRules.read(nest.mate) == OrderRules.ATTACK, "The record says attack (%s)" % [nest.mate])
	mates.clear()
	check(mates.mate_of(d.player_name) == null, "Taken out of the game")
	check(await _until(func() -> bool: return mates.mate_of(d.player_name) != null, 3.0), "It comes back")
	g = mates.mate_of(d.player_name)
	if g == null:
		return
	check(g.brain.order == OrderRules.ATTACK and g.brain.order_by == d.player_name, "with its order (%s by %s)" % [g.brain.order, g.brain.order_by])
	check(_gap(g) < 30.0, "by its player, 200 m from the nest (%.0f m)" % _gap(g))

	# All: go home.
	check(await _order(g, EmoteRules.ALL_HOME), "All: go home is taken (%s)" % orders.last_line)
	check(OrderRules.read(nest.mate) == OrderRules.HOME and orders.last_line.contains("(1)"), "it reaches the mate (%s)" % orders.last_line)
	DebugConsole.execute("creative off")


## Gives `emote` to the mate through the radial menu's path (target, emote).
func _order(g: Guardian, emote: StringName) -> bool:
	var s := session()
	var given := s.orders.given
	s.targeting.set_target(Targeting.BODY, g.dragon.net_id)
	s.targeting.emote(emote)
	return await _until(func() -> bool: return s.orders.given > given, 2.0)


func _gap(g: Guardian) -> float:
	return OrderRules.flat(g.pilot.position, dragon().global_position)


func _quiet(b: WildBrain) -> void:
	b.hunger = 0.0
	b.thirst = 0.0
	b.hours_to_patrol = 1000.0


## Puts the player's dragon just over the ground (or the water) at `at`.
func _go(at: Vector3) -> void:
	var h := maxf(world().shape.height_at(at.x, at.z), TerrainShape.SEA_LEVEL)
	session().teleport_local(Vector3(at.x, h + 1.5, at.z))


## A point on dry, fairly level land about `dist` m from `from`.
func _dry_land(from: Vector3, dist: float) -> Vector3:
	var shape := world().shape
	for i in 24:
		var a := TAU * i / 24.0
		var p := from + Vector3(cos(a), 0.0, sin(a)) * dist
		var ok := true
		for off: Vector3 in [Vector3.ZERO, Vector3(0, 0, 25), Vector3(8, 0, 0), Vector3(0, 0, 8), Vector3(-8, 0, 0)]:
			var h := shape.height_at(p.x + off.x, p.z + off.z)
			if h < TerrainShape.SEA_LEVEL + 2.0 or absf(h - shape.height_at(p.x, p.z)) > 4.0:
				ok = false
		if ok:
			return _ground(p)
	return _ground(from + Vector3(dist, 0.0, 0.0))


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, world().shape.height_at(at.x, at.z), at.z)


func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


## A picture of a dragon and the player from the side, a little above.
func _shot(label: String, other: Dragon) -> void:
	var a := other.global_position
	var b := dragon().global_position
	var mid := (a + b) * 0.5
	var side := (b - a).cross(Vector3.UP).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	var cam := camera()
	cam.global_position = mid + side * 22.0 + Vector3.UP * 8.0
	cam.look_at(mid + Vector3.UP * 2.0)
	await wait_frames(4)
