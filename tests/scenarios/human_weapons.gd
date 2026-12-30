extends Scenario
## Phase 22 part C: a human player's weapons. The attack key swings the
## sword (castle people are never hurt by it), it kills a deer (stamina
## falls; a swing too soon does nothing); the sword misses a dragon 2.2 m
## off that the spear reaches; a short bow draw shoots nothing, a full one
## hits the dragon 20 m off; the crossbow shoots, then reloads; the shield
## blocks a wolf's bites.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const BODY := "human"


func timeout_seconds() -> float:
	return 150.0


func _peer() -> int:
	return main().session.multiplayer.get_unique_id()


func _do(what: String, extra: Dictionary = {}) -> String:
	var intent := extra.duplicate()
	intent["do"] = what
	return main().session.weapons.apply(_peer(), intent)


## Puts the human at `at` (on the ground) facing `target`.
func _face(h: HumanBody, at: Vector3, target: Vector3) -> void:
	var to := target - at
	var yaw := atan2(-to.x, -to.z)
	h.teleport(Vector3(at.x, main().session.combat.ground_below(at + Vector3.UP * 3.0).y, at.z), yaw)
	h.input.look_yaw = yaw
	h.input.look_pitch = 0.0


func _ahead(h: HumanBody, dist: float) -> Vector3:
	var yaw := h.heading()
	return h.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * dist


func run() -> void:
	var session := main().session
	var w := world()
	var h := body() as HumanBody
	check(h != null, "The player plays a human")
	if h == null:
		return
	DebugConsole.execute("time 10")
	DebugConsole.execute("garrison on")
	check(await _wait_grounded(h, 40.0), "It stands on the ground")
	check(h.hand.weapons.size() == 5 and h.hand.weapon_id() == &"sword", "It carries five weapons and holds the sword")
	check(DebugConsole.execute("weapon").begins_with("Sword"), "`weapon` says it holds the sword")

	# The attack key swings (the input path).
	var swings := session.weapons.swings
	h.input.bite = true
	await wait_seconds(0.2)
	h.input.bite = false
	await wait_seconds(0.2)
	check(session.weapons.swings == swings + 1, "Mouse 1 swings the sword once (%d)" % (session.weapons.swings - swings))
	check(h.capture_state(h.net_id).weapon == 0, "Its state carries the weapon held")

	# Castle people are friends: never hurt by its blows.
	var site := w.castle_sites().nearest(h.global_position, 300.0)
	var friend: Creature = null
	await wait_seconds(3.0)
	if site != null:
		var best := INF
		for c: Creature in session.fauna.sim.creatures.values():
			if c.castle == site.id and c.def is HumanDef and c.position.distance_to(h.global_position) < best:
				best = c.position.distance_to(h.global_position)
				friend = c
	check(friend != null, "A castle human to try")
	if friend != null:
		var health := friend.health
		_face(h, friend.position + Vector3(1.0, 0.0, 0.0), CombatRules.centre(friend))
		await wait_seconds(0.9)
		_face(h, friend.position + Vector3(1.0, 0.0, 0.0), CombatRules.centre(friend))
		var r := _do("press")
		note("friend_swing", r)
		check(r.contains("missed") and friend.health == health, "The sword leaves a castle man alone (%s)" % r)

	# Away from the castle, on open ground.
	var spot := _dry_spot(h.global_position, site.centre if site != null else h.global_position)
	DebugConsole.execute("tp %f %f" % [spot.x, spot.z])
	check(await _wait_grounded(h, 30.0), "Out on open ground")
	DebugConsole.execute("garrison off")

	# Sword against a deer.
	var deer_def := ContentRegistry.get_def("fauna", &"deer") as FaunaDef
	var deer := session.fauna.spawn(deer_def, 1.0, _ahead(h, 1.4), session.fauna.sim.new_group(), h.heading())
	var stamina := h.vitals.stamina.value
	var killed := false
	var too_fast := ""
	var hits := 0
	for i in 20:
		if not session.fauna.sim.creatures.has(deer.id):
			killed = true
			break
		await wait_seconds(h.hand.weapon().swing_time + 0.05)
		if not session.fauna.sim.creatures.has(deer.id):
			killed = true
			break
		deer.position = _ahead(h, 1.4)
		deer.speed = 0.0
		var r := _do("press")
		if r.contains("hit") or r.contains("killed"):
			hits += 1
		killed = r.contains("killed deer")
		if i == 0:
			too_fast = _do("press")
		if killed:
			break
	note("deer_hits", hits)
	check(killed, "The sword kills a deer (%d hits)" % hits)
	check(too_fast == "too fast", "A second swing at once does nothing (%s)" % too_fast)
	check(h.vitals.stamina.value < stamina, "Swinging costs stamina (%.0f -> %.0f)" % [stamina, h.vitals.stamina.value])
	DebugConsole.execute("setvital stamina 100")

	# A still NPC dragon: the sword misses it 2.2 m off, the spear reaches.
	DebugConsole.execute("npc fire adolescent 10")
	var dragon: Dragon = null
	for npc: NpcDragon in session.npcs.values():
		dragon = npc.dragon
	check(dragon != null, "A still dragon stands there")
	if dragon == null:
		return
	await wait_seconds(1.0)
	var centre := CombatRules.dragon_centre(dragon.def, dragon.global_position)
	var radius := CombatRules.dragon_radius(dragon.def)
	var away_dir := h.global_position - dragon.global_position
	away_dir.y = 0.0
	away_dir = away_dir.normalized()
	var chest_up := h.def.height * 0.68
	var gap := 2.2
	var flat := gap + radius
	for i in 6:
		var p := dragon.global_position + away_dir * flat
		var ground := session.combat.ground_below(p + Vector3.UP * 3.0)
		var chest := ground + Vector3.UP * chest_up
		var dist := chest.distance_to(centre) - radius
		flat += gap - dist
	var stand := dragon.global_position + away_dir * flat
	_face(h, stand, centre)
	await wait_seconds(0.9)
	_face(h, stand, centre)
	note("dragon_gap", h.chest().distance_to(centre) - radius)
	var dh := dragon.vitals.health.value
	var r1 := _do("press")
	check(dragon.vitals.health.value == dh, "The sword does not reach a dragon 2.2 m off (%s)" % r1)
	_do("switch", {"index": 1})
	check(h.hand.weapon_id() == &"spear", "Takes up the spear")
	await wait_seconds(0.9)
	_face(h, stand, centre)
	var r2 := _do("press")
	note("spear", r2)
	check(dragon.vitals.health.value < dh, "The spear does (%s, %.0f -> %.0f)" % [r2, dh, dragon.vitals.health.value])

	# The bow, 20 m off.
	_do("switch", {"index": 2})
	var bow_at := dragon.global_position + away_dir * 20.0
	_face(h, bow_at, centre)
	await wait_seconds(1.2)
	var shots := int(session.abilities.stats.get("player_shots", 0))
	_do("press")
	await wait_seconds(0.1)
	var short := _do("release")
	check(short == "too short a draw" and int(session.abilities.stats.get("player_shots", 0)) == shots, "A short draw shoots nothing (%s)" % short)
	_aim(h, centre, WeaponDef.by_id(&"bow"))
	_do("press")
	await wait_seconds(0.6)
	check(h.hand.is_drawing() and h.capture_state(h.net_id).breathing, "Drawing shows in its state")
	await wait_seconds(0.6)
	_aim(h, centre, WeaponDef.by_id(&"bow"))
	dh = dragon.vitals.health.value
	var loose := _do("release")
	note("bow", loose)
	check(loose.begins_with("shot arrow"), "A full draw looses an arrow (%s)" % loose)
	await wait_seconds(1.2)
	note("bow_damage", dh - dragon.vitals.health.value)
	check(dragon.vitals.health.value < dh, "The arrow hits the dragon 20 m off (%.1f)" % (dh - dragon.vitals.health.value))

	# The crossbow: shoots at once, then reloads.
	_do("switch", {"index": 3})
	await wait_seconds(WeaponHand.SWITCH_TIME + 0.1)
	_aim(h, centre, WeaponDef.by_id(&"crossbow"))
	dh = dragon.vitals.health.value
	var bolt := _do("press")
	await wait_seconds(0.6)
	var again := _do("press")
	note("crossbow", bolt)
	check(bolt.begins_with("shot bolt"), "The crossbow shoots (%s)" % bolt)
	check(again == "reloading", "then reloads (%s)" % again)
	check(Hud.weapon_line(h).contains("reloading"), "The HUD says so (%s)" % Hud.weapon_line(h))
	await wait_seconds(0.6)
	var after := dragon.vitals.health.value if is_instance_valid(dragon) else 0.0
	note("bolt_damage", dh - after)
	check(dh - after > 10.0, "The bolt hits hard (%.1f)" % (dh - after))
	DebugConsole.execute("npc clear")

	# The shield blocks a wolf's bites.
	_do("switch", {"index": 0})
	await wait_seconds(WeaponHand.SWITCH_TIME + 0.1)
	DebugConsole.execute("setvital health 60")
	_do("block", {"on": true})
	check(h.hand.blocking and h.capture_state(h.net_id).grip, "It raises the shield")
	var wolf_def := ContentRegistry.get_def("fauna", &"wolf") as FaunaDef
	# Nothing else to eat: a hungry wolf goes for the small body.
	for item: FoodItem in session.world.items.items.values():
		if item.is_corpse():
			session.remove_food(item.id)
	var wolf := session.fauna.spawn(wolf_def, 1.0, _ahead(h, 4.0), session.fauna.sim.new_group(), h.heading() + PI)
	wolf.full = 0.0
	var blocked := session.combat.blocked
	var start_health := h.vitals.health.value
	var yaw := h.heading()
	for i in 60 * 15:
		await get_tree().physics_frame
		# It keeps facing the wolf.
		if session.fauna.sim.creatures.has(wolf.id):
			var to := wolf.position - h.global_position
			yaw = atan2(-to.x, -to.z)
			h.motion.yaw = yaw
		if session.combat.blocked >= blocked + 2:
			break
	var lost := start_health - h.vitals.health.value
	var n := session.combat.blocked - blocked
	note("blocked_bites", n)
	note("blocked_loss", lost)
	check(n >= 1, "The shield blocks the wolf's bites (%d)" % n)
	if n > 0:
		check(lost < wolf_def.bite_damage * n * 0.6, "and they hurt less (%.1f for %d bites of %.0f)" % [lost, n, wolf_def.bite_damage])
	_do("block", {"on": false})
	session.fauna.remove(wolf.id)
	check(h.vitals.health.value > 0.0, "It lives")


## Aims the look at `target` from where its shots leave, lifted for the drop.
func _aim(h: HumanBody, target: Vector3, weapon: WeaponDef) -> void:
	var from := h.global_position + Vector3.UP * h.def.height * 0.88
	var to := target - from
	var d := Vector2(to.x, to.z).length()
	var g := weapon.missile_def().gravity
	h.input.look_yaw = atan2(-to.x, -to.z)
	h.input.look_pitch = atan2(to.y, d) + g * d / (2.0 * weapon.missile_speed * weapon.missile_speed)


## Dry, gentle ground 250–400 m from the castle (`centre`).
func _dry_spot(from: Vector3, centre: Vector3) -> Vector3:
	var shape := world().shape
	for r: float in [300.0, 250.0, 350.0, 400.0]:
		for i in 24:
			var a := TAU * i / 24.0
			var p := centre + Vector3(cos(a), 0.0, sin(a)) * r
			var hgt := shape.height_at(p.x, p.z)
			var flat := true
			for o: Vector2 in [Vector2(30, 0), Vector2(-30, 0), Vector2(0, 30), Vector2(0, -30)]:
				var h2 := shape.height_at(p.x + o.x, p.z + o.y)
				flat = flat and absf(h2 - hgt) < 6.0 and h2 > TerrainShape.SEA_LEVEL + 3.0
			if hgt > TerrainShape.SEA_LEVEL + 3.0 and flat:
				return p
	return from


func _wait_grounded(h: HumanBody, seconds: float) -> bool:
	# Wall-clock: after a `tp` the ground's collision loads in real time,
	# which fast game time outruns.
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		if h.is_grounded():
			return true
	return false
