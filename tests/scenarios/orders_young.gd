extends AbilityScenario
## Phase 31 task c3: orders to the young (T with one targeted, the radial menu).
## A fire adult with a nest and a mate (sent along with console `order
## follow mate`) lays two eggs; an egg takes no
## orders. Grown to a juvenile and a hatchling: the juvenile told to follow
## follows its player off; a hatchling at home stays in the nest until it
## too is told; told to stay, the juvenile stays while its player goes on.
## "All: attack" reaches both young and the mate; they go for a raider near
## their player and for a deer their player struck. The orders are in the
## nest's records and young brought back into the game keep them, by their
## player. "All: go home" sends them back to the nest.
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
	var brood := s.brood
	var orders := s.orders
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
	w.brain.hunger = 0.0
	w.brain.thirst = 0.0
	w.brain.hours_to_patrol = 1000.0
	await _until(func() -> bool: return w.brain.state == WildBrain.State.WARN, 3.0)
	DebugConsole.execute("court accept")
	DebugConsole.execute("mate settle")
	var g := s.mates.mate_of(d.player_name)
	check(g != null, "The player has a mate")
	check(DebugConsole.execute("order follow mate").contains("mate: follow"), "console order follow mate")
	DebugConsole.execute("young lay")
	DebugConsole.execute("young lay")
	var all := brood.of_nest(nest.id)
	check(all.size() == 2, "Two eggs (%d)" % all.size())
	if all.size() < 2 or g == null:
		return

	# An egg takes no orders.
	var given := orders.given
	await _order(all[0].dragon, EmoteRules.FOLLOW)
	check(orders.given == given and orders.last_line.contains("egg"), "An egg cannot follow (%s)" % orders.last_line)

	# A juvenile and a hatchling.
	DebugConsole.execute("young age 2.5 %d" % all[0].young_id)
	DebugConsole.execute("young age 0.5 %d" % all[1].young_id)
	DebugConsole.execute("food 100")
	await wait_physics_frames(3)
	var juv := brood.of_dragon(all[0].dragon.net_id)
	var hat := brood.of_dragon(all[1].dragon.net_id)
	check(juv != null and juv.dragon.stage.id == &"juvenile" and hat != null and hat.dragon.stage.id == &"hatchling",
			"A juvenile and a hatchling (%s, %s)" % [juv.dragon.stage.id if juv != null else &"-", hat.dragon.stage.id if hat != null else &"-"])
	if juv == null or hat == null:
		return
	for y: NestYoung in [juv, hat]:
		y.brain.hunger = 0.0

	check(await _order(juv.dragon, EmoteRules.FOLLOW), "The juvenile takes the follow order (%s)" % orders.last_line)
	check(OrderRules.read(nest.young_by_id(juv.young_id)) == OrderRules.FOLLOW, "It is in its record (%s)" % [nest.young_by_id(juv.young_id)])
	var off := _dry_land(nest.position, 90.0)
	_go(off)
	await wait_for_landing(20.0)
	check(await _until(func() -> bool: return _gap(juv) < YoungBrain.FOLLOW_DISTANCE + 4.0, 45.0),
			"The juvenile follows its player 90 m off (%.1f m, %s)" % [_gap(juv), juv.brain.state_name()])
	check(juv.brain.state == YoungBrain.State.ESCORT, "following its player (%s)" % juv.brain.state_name())
	check(OrderRules.flat(hat.pilot.position, nest.position) < YoungBrain.HOME_RANGE + 1.0, "The hatchling stays in the nest (%.1f m)" % OrderRules.flat(hat.pilot.position, nest.position))
	if not is_headless():
		await _shot("young_follow", juv.dragon)

	check(await _order(hat.dragon, EmoteRules.FOLLOW), "The hatchling takes the follow order (%s)" % orders.last_line)
	check(await _until(func() -> bool: return _gap(hat) < YoungBrain.FOLLOW_DISTANCE + 4.0, 60.0),
			"The hatchling comes to its player too (%.1f m, %s)" % [_gap(hat), hat.brain.state_name()])

	# Stay.
	check(await _order(juv.dragon, EmoteRules.STAY), "The juvenile takes the stay order (%s)" % orders.last_line)
	var spot := OrderRules.read_stay(nest.young_by_id(juv.young_id))
	check(spot != Vector3.INF, "Its stay spot is kept")
	_go(_dry_land(off, 45.0))
	await wait_for_landing(20.0)
	await wait_seconds(6.0)
	check(OrderRules.flat(juv.pilot.position, spot) < OrderRules.STAY_ARRIVE + 1.0 and juv.brain.state == YoungBrain.State.STAY,
			"It stays (%.1f m from its spot, %s)" % [OrderRules.flat(juv.pilot.position, spot), juv.brain.state_name()])
	check(await _until(func() -> bool: return _gap(hat) < YoungBrain.FOLLOW_DISTANCE + 4.0, 40.0), "while the hatchling comes along (%.1f m)" % _gap(hat))

	# All: attack.
	_go(spot + Vector3(4.0, 0.0, 0.0))
	await wait_for_landing(20.0)
	check(await _order(juv.dragon, EmoteRules.ALL_ATTACK), "All: attack is taken (%s)" % orders.last_line)
	check(orders.last_line.contains("(3)"), "by both young and the mate (%s)" % orders.last_line)
	await _until(func() -> bool: return _gap(juv) < 10.0 and _gap(hat) < 10.0, 30.0)
	s.fauna.paused = true
	var raider := s.fauna.sim.spawn(ContentRegistry.get_def("humans", &"footman") as FaunaDef, 1.0, _ground(d.global_position + Vector3(14.0, 0.0, 0.0)))
	raider.raid = 999
	var hit := func() -> bool: return not raider.is_alive() or s.npc_of(juv.dragon).claws + s.npc_of(hat.dragon).claws + s.npc_of(juv.dragon).bites > 0
	check(await _until(func() -> bool: return juv.hostile == raider.id or hat.hostile == raider.id, 3.0),
			"The young go for a raider near their player (%d, %d)" % [juv.hostile, hat.hostile])
	check(await _until(hit, 30.0), "and strike it (%s, %s)" % [juv.brain.state_name(), hat.brain.state_name()])
	s.fauna.sim.remove(raider.id)
	await wait_physics_frames(BroodService.SENSE_EVERY + 2)
	var deer := s.fauna.sim.spawn(fauna_def(&"deer"), 1.0, _ground(d.global_position + Vector3(-12.0, 0.0, 5.0)))
	await wait_physics_frames(BroodService.SENSE_EVERY + 2)
	check(juv.hostile == 0 and hat.hostile == 0, "A deer passing by is left alone")
	s.fauna.damage(deer.id, 1.0, -d.net_id)
	check(await _until(func() -> bool: return juv.hostile == deer.id and hat.hostile == deer.id, 2.0), "The player strikes it: the young go for it")
	s.fauna.sim.remove(deer.id)
	s.fauna.paused = false

	# Saved and brought back.
	for y: NestYoung in [juv, hat]:
		check(OrderRules.read(nest.young_by_id(y.young_id)) == OrderRules.ATTACK, "The record of young %d says attack" % y.young_id)
	var ids := [juv.young_id, hat.young_id]
	brood.clear()
	check(brood.of_nest(nest.id).is_empty(), "Taken out of the game")
	check(await _until(func() -> bool: return brood.of_nest(nest.id).size() == 2, 3.0), "They come back")
	for y in brood.of_nest(nest.id):
		check(y.brain.order == OrderRules.ATTACK and y.brain.order_by == d.player_name, "young %d keeps its order" % y.young_id)
		check(_gap(y) < 30.0, "by its player, away from the nest (%.0f m)" % _gap(y))
	check(DebugConsole.execute("order").contains("young %d: attack" % ids[0]), "console order lists them (%s)" % DebugConsole.execute("order"))

	# All: go home.
	var back := brood.of_nest(nest.id)
	check(await _order(back[0].dragon, EmoteRules.ALL_HOME), "All: go home is taken (%s)" % orders.last_line)
	_go(nest.position + Vector3(3.0, 0.0, 3.0))
	await wait_for_landing(20.0)
	var home := func() -> bool:
		for y in brood.of_nest(nest.id):
			if OrderRules.flat(y.pilot.position, nest.position) > YoungBrain.HOME_RANGE + 6.0:
				return false
		return true
	check(await _until(home, 60.0), "They go home")
	DebugConsole.execute("creative off")


## Gives `emote` to `to` through the radial menu's path (target, emote).
func _order(to: Dragon, emote: StringName) -> bool:
	var s := session()
	var given := s.orders.given
	s.targeting.set_target(Targeting.BODY, to.net_id)
	s.targeting.emote(emote)
	return await _until(func() -> bool: return s.orders.given > given, 2.0)


func _gap(y: NestYoung) -> float:
	return OrderRules.flat(y.pilot.position, dragon().global_position)


func _go(at: Vector3) -> void:
	var h := maxf(world().shape.height_at(at.x, at.z), TerrainShape.SEA_LEVEL)
	session().teleport_local(Vector3(at.x, h + 1.5, at.z))


func _dry_land(from: Vector3, dist: float) -> Vector3:
	var shape := world().shape
	for i in 24:
		var a := TAU * i / 24.0
		var p := from + Vector3(cos(a), 0.0, sin(a)) * dist
		var ok := true
		for o: Vector3 in [Vector3.ZERO, Vector3(0, 0, 25), Vector3(8, 0, 0), Vector3(0, 0, 8), Vector3(-8, 0, 0)]:
			var h := shape.height_at(p.x + o.x, p.z + o.z)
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


func _shot(label: String, other: Dragon) -> void:
	var a := other.global_position
	var b := dragon().global_position
	var mid := (a + b) * 0.5
	var side := (b - a).cross(Vector3.UP).normalized()
	if side.length() < 0.1:
		side = Vector3.RIGHT
	var cam := camera()
	cam.global_position = mid + side * 14.0 + Vector3.UP * 5.0
	cam.look_at(mid + Vector3.UP * 1.0)
	await wait_frames(4)
