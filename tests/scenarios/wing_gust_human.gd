extends Scenario
## Side branch feature/wing-gust (docs/design/wing_gust.md), task 4: a human
## player in a dragon's wing gust is pushed back and knocked down: it lies
## there (drawn lying, a status chip), its keys do nothing and the server
## refuses its weapons, then it gets up. Riding, it is thrown off first (the
## horse bolts, the fall hurts). A tail sweep pushes it too (not down).
## The dragon is an NPC dragon whose gust the server runs as a player's.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const BODY := "human"


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var session := main().session
	var h := body() as HumanBody
	check(h != null, "The player plays a human")
	if h == null:
		return
	check(await _wait_grounded(h, 40.0), "It stands on the ground")
	session.fauna.paused = true
	var player: NetPlayer = session.players[session.multiplayer.get_unique_id()]
	var yaw := h.heading()
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	# An adult dragon 6 m in front, facing the human.
	var at := h.global_position + fwd * 6.0
	var d := NpcCommands.spawn_still(session, DragonDef.load_by_id(&"fire"), GrowthRules.adult(GrowthRules.stages()),
			Vector3(at.x, world().shape.height_at(at.x, at.z) + 0.2, at.z), yaw + PI)
	await wait_seconds(0.6)
	var from := _flat(h.global_position, d.chest())
	var hit := session.combat._gust_strike(d, 0.0)
	note("gust", hit)
	check(hit.w == 1 and hit.y == 1, "The gust blows the human and knocks it down (%s)" % hit)
	check(h.motion.is_down() and player.effects.is_down(), "Knocked down here and on the server")
	check(h.capture_state(1).down, "Its state says so (FLAG3_DOWN)")
	check(Hud.status_state(session).has(StatusRow.DOWN), "A Knocked down chip on the HUD")
	await wait_seconds(0.6)
	var pushed := _flat(h.global_position, d.chest()) - from
	note("human_pushed_m", pushed)
	check(pushed > 1.0, "It is blown back (%.2f m)" % pushed)
	check(player.rejected_moves == 0, "The server takes the push (%s)" % player.last_rejection)
	var lay := h.global_position
	h.input.move = Vector2(0.0, 1.0)
	check(session.weapons.apply(session.multiplayer.get_unique_id(), {"do": "press"}) == "knocked down", "Its weapons are refused")
	await wait_seconds(0.5)
	check(_flat(h.global_position, lay) < 0.1, "Its keys do nothing while down (%.2f m)" % _flat(h.global_position, lay))
	if h.view != null:
		check(h.view.knocked_down(), "It is drawn lying")
	if not is_headless():
		await screenshot("human_down")
	await wait_seconds(GustRules.down_seconds(d.def, 0.0))
	check(not h.motion.is_down() and not player.effects.is_down(), "It gets up")
	await wait_seconds(0.5)
	check(_flat(h.global_position, lay) > 0.5, "and walks again")
	h.input.move = Vector2.ZERO
	session.weapons.apply(session.multiplayer.get_unique_id(), {"do": "release"})

	# Riding: thrown off.
	await _ride(h, player, d)
	# A tail sweep from behind it: pushed, not knocked down.
	await _tail(h, player, d)
	DebugConsole.execute("npc clear")
	session.fauna.paused = false


func _ride(h: HumanBody, player: NetPlayer, d: Dragon) -> void:
	var session := main().session
	var yaw := d.motion.yaw
	var spot := d.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * 5.0
	h.teleport(Vector3(spot.x, world().shape.height_at(spot.x, spot.z) + 0.3, spot.z), yaw + PI)
	await wait_seconds(0.5)
	var horse := session.fauna.spawn(ContentRegistry.get_def("fauna", &"horse") as FaunaDef, 1.0, h.global_position + Vector3(0.0, 0.0, 0.5))
	horse.tame = true
	var said := session.rides.mount_nearest(player)
	check(h.is_mounted(), "It gets on a horse (%s)" % said)
	await wait_seconds(0.5)
	var health := h.vitals.health.value
	var thrown := session.rides.thrown
	var hit := session.combat._gust_strike(d, 0.0)
	note("gust_mounted", hit)
	check(not h.is_mounted() and session.rides.thrown == thrown + 1, "The gust throws it off its horse")
	check(h.motion.is_down(), "and knocks it down")
	var loose: Creature = null
	for c: Creature in session.fauna.sim.creatures.values():
		if c.def.id == &"horse":
			loose = c
	check(loose != null and not loose.tame and loose.state == Creature.State.FLEE, "The horse is back among the animals, wild, bolting")
	note("thrown_health", "%.0f → %.0f" % [health, h.vitals.health.value])
	if loose != null:
		session.fauna.remove(loose.id)
	await wait_seconds(GustRules.down_seconds(d.def, 0.0) + 0.3)


func _tail(h: HumanBody, player: NetPlayer, d: Dragon) -> void:
	var session := main().session
	var yaw := d.motion.yaw
	var hips := TailRules.hips(d.def, d.global_position, yaw)
	var spot := hips + Vector3(sin(yaw), 0.0, cos(yaw)) * 2.5
	h.teleport(Vector3(spot.x, world().shape.height_at(spot.x, spot.z) + 0.3, spot.z), yaw)
	await wait_seconds(0.6)
	var from := _flat(h.global_position, hips)
	var health := h.vitals.health.value
	var hit := session.combat._tail_strike(d, 1.0, 0.0)
	note("tail", hit)
	check(hit.w == 1 and h.vitals.health.value < health, "A tail sweep hits the human behind")
	check(h.motion.knock_velocity().length() > 0.0 and not h.motion.is_down(), "It is pushed, not knocked down")
	await wait_seconds(0.5)
	var moved := _flat(h.global_position, hips) - from
	note("tail_pushed_m", moved)
	check(moved > 0.8, "It is shoved back (%.2f m)" % moved)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _wait_grounded(h: HumanBody, seconds: float) -> bool:
	for i in roundi(seconds * 60.0):
		await get_tree().physics_frame
		if h.is_grounded():
			return true
	return false
