extends Scenario
## Phase 22 part D: a human player rides. The use key gets it on a castle's
## stable horse (one fewer in the stable); it trots and gallops at the
## horse's speeds without tiring; the crossbow cannot be taken up in the
## saddle; the sword kills a deer from the saddle; a couched lance does
## nothing at a trot and strikes a still dragon at a gallop; the horse will
## not go into deep water; the use key gets it off (the horse stands there,
## tame) and on again; the save keeps the horse; the horse dies and the
## rider is thrown (a corpse, the rider hurt, on foot).
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const BODY := "human"


func timeout_seconds() -> float:
	return 180.0


func _peer() -> int:
	return main().session.multiplayer.get_unique_id()


func _do(what: String) -> String:
	return main().session.weapons.apply(_peer(), {"do": what})


## Presses the use key for a few ticks (the input path).
func _use(h: HumanBody) -> void:
	h.input.dig = true
	await wait_frames(3)
	h.input.dig = false
	await wait_frames(3)


## Puts it at `at` (on the ground) facing `target`.
func _face(h: HumanBody, at: Vector3, target: Vector3) -> void:
	var to := target - at
	var yaw := atan2(-to.x, -to.z)
	h.teleport(Vector3(at.x, world().shape.height_at(at.x, at.z) + 0.3, at.z), yaw)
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
	check(h.hand.weapons.size() == 5 and h.hand.find(&"lance") == 4, "It carries five weapons, the lance last")
	h.weapon_intents.append({"do": "switch", "index": 4})
	await wait_frames(3)
	check(h.hand.weapon_id() != &"lance", "On foot it cannot take up the lance (%s)" % h.hand.weapon_id())

	# A stable horse of the castle at the gate.
	var site := w.castle_sites().nearest(h.global_position, 300.0)
	check(site != null, "A castle near")
	if site == null:
		return
	var horse: Creature = null
	for i in 20:
		await wait_seconds(0.5)
		for c: Creature in session.fauna.sim.creatures.values():
			if c.castle == site.id and c.def.rideable and c.mount_id == 0:
				horse = c
		if horse != null:
			break
	check(horse != null, "A stable horse in the castle")
	if horse == null:
		return
	var garrison := session.fauna.garrisons.garrison_of(site)
	var stable := garrison.count(CastleGarrison.HORSE)
	_face(h, horse.position + Vector3(1.5, 0.0, 0.0), horse.position)
	await wait_frames(12)
	horse.position = h.global_position + Vector3(-1.5, 0.0, 0.0)
	await _use(h)
	note("mount", session.rides.last_result)
	check(h.is_mounted(), "The use key gets it on the stable horse (%s)" % session.rides.last_result)
	check(not session.fauna.sim.creatures.has(horse.id), "The ridden horse is no animal of its own now")
	check(garrison.count(CastleGarrison.HORSE) == stable - 1, "The castle's stable has one fewer (%d -> %d)" % [stable, garrison.count(CastleGarrison.HORSE)])
	check(h.capture_state(h.net_id).ride == RideRules.kind_index(h.horse), "Its state says it rides a horse")
	check(DebugConsole.execute("ride").begins_with("Horse"), "`ride` shows the horse's health")
	await wait_seconds(0.5)

	# Open ground away from the castle.
	var spot := _dry_spot(h.global_position, site.centre)
	DebugConsole.execute("tp %f %f" % [spot.x, spot.z])
	check(await _wait_grounded(h, 30.0), "Out on open ground")
	DebugConsole.execute("garrison off")
	check(h.is_mounted(), "Still in the saddle after the teleport")

	# Speeds: a trot, then a gallop; the rider does not tire.
	var def := h.horse
	h.input.look_yaw = h.heading()
	h.input.move = Vector2(0.0, 1.0)
	await wait_seconds(3.0)
	var trot := h.motion.horizontal_speed()
	note("trot", trot)
	check(absf(trot - RideRules.speed(def, false)) < 0.5, "The move keys trot (%.1f m/s)" % trot)
	var stamina := h.vitals.stamina.value
	h.input.sprint = true
	await wait_seconds(3.0)
	var gallop := h.motion.horizontal_speed()
	note("gallop", gallop)
	check(absf(gallop - def.run_speed) < 0.6, "Sprint gallops at the horse's speed (%.1f m/s)" % gallop)
	check(h.vitals.stamina.value >= stamina - 0.01, "Galloping costs the rider no stamina")
	h.input.move = Vector2.ZERO
	h.input.sprint = false
	await wait_seconds(3.5)

	# No crossbow in the saddle.
	session.weapons.switch_to(h, &"crossbow")
	await wait_frames(3)
	check(h.hand.weapon_id() != &"crossbow", "The crossbow cannot be taken up on a horse (%s)" % h.hand.weapon_id())
	session.weapons.switch_to(h, &"sword")
	await wait_seconds(0.6)

	# The sword reaches a deer at the horse's feet from the saddle.
	var deer_def := ContentRegistry.get_def("fauna", &"deer") as FaunaDef
	var deer := session.fauna.spawn(deer_def, 1.0, _ahead(h, 2.0), session.fauna.sim.new_group(), h.heading())
	var killed := false
	for i in 20:
		deer.position = _ahead(h, 2.0)
		deer.position.y = session.combat.ground_below(deer.position + Vector3.UP * 3.0).y
		deer.speed = 0.0
		var r := _do("press")
		if i == 0:
			note("saddle_swing", r)
		if r.contains("killed deer"):
			killed = true
			break
		await wait_seconds(h.hand.weapon().swing_time + 0.05)
	check(killed, "The sword kills a deer from the saddle")

	# The lance: nothing at a trot, a strike at a gallop.
	session.weapons.switch_to(h, &"lance")
	await wait_seconds(0.6)
	check(h.hand.weapon_id() == &"lance", "On a horse it takes up the lance")
	DebugConsole.execute("npc fire adolescent 60")
	var dragon: Dragon = null
	for npc: NpcDragon in session.npcs.values():
		dragon = npc.dragon
	check(dragon != null, "A still dragon stands 60 m off")
	if dragon == null:
		return
	await wait_seconds(1.0)
	var dh := dragon.vitals.health.value
	var hits := session.weapons.lance_hits
	await _charge(h, dragon, false)
	check(session.weapons.lance_hits == hits and dragon.vitals.health.value == dh, "A couched lance at a trot does nothing (%.0f)" % dragon.vitals.health.value)
	await _charge(h, dragon, true)
	note("lance", session.weapons.last_result)
	check(session.weapons.lance_hits == hits + 1, "A couched lance at a gallop strikes once (%s)" % session.weapons.last_result)
	check(dragon.vitals.health.value < dh, "The dragon is hurt (%.0f -> %.0f)" % [dh, dragon.vitals.health.value])
	check(not h.hand.couched, "The lance comes up after the strike")
	DebugConsole.execute("npc clear")
	await wait_seconds(0.5)

	# Deep water: the horse stops at the edge.
	var shore := _shore(h.global_position)
	if shore.is_empty():
		note("deep_water", "no shore found")
	else:
		var land: Vector3 = shore["land"]
		var sea: Vector3 = shore["sea"]
		DebugConsole.execute("tp %f %f" % [land.x, land.z])
		check(await _wait_grounded(h, 30.0), "On the shore")
		_face(h, h.global_position, sea)
		h.input.move = Vector2(0.0, 1.0)
		var deepest := -1000.0
		for i in 8 * 60:
			await get_tree().physics_frame
			h.input.look_yaw = h.heading()
			deepest = maxf(deepest, w.shape.water_depth_at(h.global_position.x, h.global_position.z))
		h.input.move = Vector2.ZERO
		note("deepest", deepest)
		check(h.is_mounted() and deepest <= RideRules.wade_depth(h.horse, h.horse_scale) + 0.5,
				"The horse will not go into deep water (deepest %.1f m)" % deepest)
		DebugConsole.execute("tp %f %f" % [spot.x, spot.z])
		check(await _wait_grounded(h, 30.0), "Back on open ground")

	# Off and on again.
	var health := h.horse_health
	await _use(h)
	note("dismount", session.rides.last_result)
	check(not h.is_mounted(), "The use key gets it off (%s)" % session.rides.last_result)
	check(h.hand.weapon_id() != &"lance", "Off the horse the lance is put away (%s)" % h.hand.weapon_id())
	var left: Creature = null
	for c: Creature in session.fauna.sim.creatures.values():
		if c.def.rideable and c.tame and c.position.distance_to(h.global_position) < 4.0:
			left = c
	check(left != null, "The horse stands beside it, tame")
	if left != null:
		check(absf(left.health - health) < 0.5, "It keeps its health (%.0f)" % left.health)
		check(WeaponService.is_friend(left), "Its blows leave the tame horse alone")
	await wait_seconds(0.5)
	await _use(h)
	check(h.is_mounted(), "And on again (%s)" % session.rides.last_result)

	# The save keeps the horse.
	var player: NetPlayer = session.players.get(_peer())
	session._remember_player(player)
	var rec: Dictionary = (session._saved_players.get(player.player_name, {}) as Dictionary).get("human", {})
	check(rec.has("horse") and String((rec["horse"] as Dictionary).get("fauna", "")) == String(def.id), "The save keeps the horse")

	# Thrown: the horse dies under it at a gallop.
	h.input.look_yaw = h.heading()
	h.input.move = Vector2(0.0, 1.0)
	h.input.sprint = true
	await wait_seconds(3.0)
	var speed := h.motion.horizontal_speed()
	var rider := h.vitals.health.value
	var at := h.global_position
	DebugConsole.execute("ride hurt 1000")
	h.input.move = Vector2.ZERO
	h.input.sprint = false
	await wait_frames(3)
	check(not h.is_mounted() and session.rides.thrown == 1, "The horse dies: the rider is thrown")
	check(h.vitals.health.value < rider, "Thrown at %.0f m/s it is hurt (%.0f -> %.0f)" % [speed, rider, h.vitals.health.value])
	var corpse := false
	for item: FoodItem in session.world.items.items.values():
		if item.is_corpse() and item.fauna == def.id and item.position.distance_to(at) < 10.0:
			corpse = true
	check(corpse, "The horse lies dead there")
	await wait_seconds(0.5)
	check(h.capture_state(h.net_id).ride == 0, "Its state says it is on foot")


## Rides at the still dragon from 40 m off (lance couched), past it; at a
## gallop or a trot.
func _charge(h: HumanBody, dragon: Dragon, gallop: bool) -> void:
	var to := h.global_position - dragon.global_position
	to.y = 0.0
	var start := dragon.global_position + to.normalized() * 40.0
	_face(h, start, dragon.global_position)
	await _wait_grounded(h, 10.0)
	var pressed := _do("press")
	h.input.move = Vector2(0.0, 1.0)
	h.input.sprint = gallop
	var closest := INF
	var at_closest := ""
	for i in 8 * 60:
		await get_tree().physics_frame
		var aim := dragon.global_position - h.global_position
		var flat := Vector2(aim.x, aim.z).length()
		if flat < closest:
			closest = flat
			var c := CombatRules.dragon_centre(dragon.def, dragon.global_position)
			at_closest = "%.1f m, %.1f m/s, couched %s, chest-centre %.1f, radius %.1f" % [flat, h.motion.horizontal_speed(), h.hand.couched, h.chest().distance_to(c), CombatRules.dragon_radius(dragon.def)]
		if flat > 6.0:
			h.input.look_yaw = atan2(-aim.x, -aim.z)
		if not h.hand.couched or (aim.dot(Vector3(-sin(h.heading()), 0.0, -cos(h.heading()))) < 0.0 and flat > 8.0):
			break
	note("charge_gallop" if gallop else "charge_trot", "%s; closest %s; %s" % [pressed, at_closest, main().session.weapons.last_result])
	_do("release")
	h.input.move = Vector2.ZERO
	h.input.sprint = false
	await wait_seconds(3.0)


## A land point with deep sea a little way off: {land, sea}, or {} if none.
func _shore(from: Vector3) -> Dictionary:
	var shape := world().shape
	for k in 16:
		var dir := Vector3(cos(TAU * k / 16.0), 0.0, sin(TAU * k / 16.0))
		for step in range(1, 200):
			var p := from + dir * float(step) * 10.0
			if shape.water_depth_at(p.x, p.z) > 4.0:
				# Back toward the land: the last dry point 15 m before the water.
				for back in range(1, 40):
					var q := p - dir * float(back) * 2.0
					if shape.height_at(q.x, q.z) > TerrainShape.SEA_LEVEL + 0.5:
						return {"land": q - dir * 12.0, "sea": p}
				break
	return {}


func _dry_spot(from: Vector3, centre: Vector3) -> Vector3:
	var shape := world().shape
	for r: float in [300.0, 250.0, 350.0, 400.0]:
		for i in 24:
			var a := TAU * i / 24.0
			var p := centre + Vector3(cos(a), 0.0, sin(a)) * r
			var hgt := shape.height_at(p.x, p.z)
			var flat := true
			for o: Vector2 in [Vector2(60, 0), Vector2(-60, 0), Vector2(0, 60), Vector2(0, -60)]:
				var h2 := shape.height_at(p.x + o.x, p.z + o.y)
				flat = flat and absf(h2 - hgt) < 8.0 and h2 > TerrainShape.SEA_LEVEL + 3.0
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
