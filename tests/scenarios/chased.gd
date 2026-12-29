extends AbilityScenario
## Phase 9 play-test, first half: get chased as a juvenile. A juvenile lands
## 100 m from the lair of a wild adult. It is attacked without a warning,
## flies for its life (straight away from the lair, flapping up and gliding
## in turn), is followed, and gets away alive from an earth adult: it gives
## the chase up and goes home. A fire adult catches it (accepted 2026-11-16:
## a juvenile's wings tire twice as fast since the 2026-11-15 play-test, and
## the fire breath reaches it). A juvenile that stays is killed.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []
## The lair on the test level: open ground south-east, nothing in the way
## for hundreds of metres east (the pillar by the spawn was).
const LAIR_FROM_OPEN_GROUND := Vector2(20.0, 200.0)

const START_STAGE := &"juvenile"
## How far from the lair the juvenile lands (m): inside the adult's sight.
const START := 100.0
## Seconds before the player reacts.
const REACTION := 1.0
## The fleeing juvenile flaps up to GLIDE_FROM metres over the ground, then
## glides down to FLAP_BELOW.
const GLIDE_FROM := 30.0
const FLAP_BELOW := 12.0


func timeout_seconds() -> float:
	return 420.0


func run() -> void:
	var d := dragon()
	var s := session()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(d.stage.id == &"juvenile" and d.stage.can_fly, "The player is a juvenile that can fly")
	var lair := open_ground(LAIR_FROM_OPEN_GROUND)
	note("lair", lair)
	# It flees over open ground, as a player would: the way the land is lowest.
	var side := _lowest_way(lair)
	note("flees_toward", side)
	await _chase(&"earth", lair, side, true)
	await _chase(&"fire", lair, side, false)

	# One that stays is killed.
	if d.vitals.dead:
		await _until(func() -> bool: return not d.vitals.dead, 10.0)
		await wait_seconds(0.5)
	d.vitals.reset()
	_go(lair + side * 40.0)
	await wait_for_landing(30.0)
	var w := s.wild.spawn_at(DragonDef.load_by_id(&"earth"), GrowthRules.adult(GrowthRules.stages()), lair)
	_quiet(w.brain)
	var t0 := game_msec()
	var died := await _until(func() -> bool: return d.vitals.dead, 60.0)
	note("stayed_dead_after", (game_msec() - t0) / 1000.0)
	check(died, "A juvenile that stays 40 m from the lair is killed (health %.0f)" % d.vitals.health.value)
	s.wild.clear()


## One chase by a wild adult of `species`, the juvenile fleeing along `side`;
## `escapes`: whether it should get away (else it is caught and killed).
func _chase(species: StringName, lair: Vector3, side: Vector3, escapes: bool) -> void:
	var d := dragon()
	var s := session()
	if d.vitals.dead:
		await _until(func() -> bool: return not d.vitals.dead, 10.0)
		await wait_seconds(0.5)
	d.vitals.reset()
	_go(lair + side * START)
	check(await wait_for_landing(30.0), "The juvenile lands %.0f m from the lair" % START)
	await wait_seconds(1.5)
	var w := s.wild.spawn_at(DragonDef.load_by_id(species), GrowthRules.adult(GrowthRules.stages()), lair)
	var wd := w.dragon
	var brain := w.brain
	_quiet(brain)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.ATTACK and w.foe_id == d.net_id, 2.0),
			"A wild %s adult attacks the juvenile in its territory (%s)" % [species, brain.state_name()])
	check(brain.warnings == 0, "without a warning")
	await wait_seconds(REACTION)

	# Flee as a player would: turn away from the lair, take off, climb, then
	# glide and flap in turn (a juvenile's stamina lasts 10 s of flapping).
	var away_yaw := atan2(-side.x, -side.z)
	d.input.look_yaw = away_yaw
	d.input.move = Vector2(0.0, 1.0)
	d.input.flap = true
	var t0 := game_msec()
	var nearest := [INF]
	var lowest_stamina := [INF]
	if not is_headless():
		await wait_seconds(5.0)
		await _shot("chase_%s" % species, wd)
	var away := await _until(func() -> bool:
		nearest[0] = minf(float(nearest[0]), wd.global_position.distance_to(d.global_position))
		lowest_stamina[0] = minf(float(lowest_stamina[0]), d.vitals.stamina.value)
		var p := d.global_position
		var height := p.y - maxf(world().shape.height_at(p.x, p.z), TerrainShape.SEA_LEVEL)
		if height > GLIDE_FROM or d.vitals.stamina.value < 10.0:
			d.input.flap = false
		elif height < FLAP_BELOW and d.vitals.stamina.value > 25.0:
			d.input.flap = true
		return d.vitals.dead or (brain.state != WildBrain.State.ATTACK and brain.state != WildBrain.State.WARN), 150.0)
	var seconds := (game_msec() - t0) / 1000.0
	var from_lair := Territories.flat(d.global_position, lair)
	note("%s_chase_seconds" % species, seconds)
	note("%s_nearest_m" % species, nearest[0])
	note("%s_from_lair_m" % species, from_lair)
	note("%s_gap_m" % species, wd.global_position.distance_to(d.global_position))
	note("%s_lowest_stamina" % species, lowest_stamina[0])
	note("%s_health" % species, [d.vitals.health.value, d.vitals.health.max_value])
	note("%s_strikes_shots_breath" % species, [w.npc.claws + w.npc.bites, w.npc.shots, w.npc.breath_seconds])
	if not escapes:
		check(d.vitals.dead, "The %s adult catches the fleeing juvenile (health %.0f, %.0f s, %.0f m from the lair)" % [
				species, d.vitals.health.value, seconds, from_lair])
		d.input.clear()
		s.wild.clear()
		return
	check(away and not d.vitals.dead, "The juvenile gets away from the %s adult alive (health %.0f of %.0f, %.0f s, never nearer than %.0f m)" % [
			species, d.vitals.health.value, d.vitals.health.max_value, seconds, float(nearest[0])])
	check(brain.attacks == 1 and wd.motion.mode == DragonMode.AIR or Territories.flat(wd.global_position, lair) > 50.0, "It was followed (%.0f m from the lair)" % Territories.flat(wd.global_position, lair))
	check(from_lair < brain.radius * AggressionRules.CHASE_RADII + 60.0, "The chase ends by the territory's edge (%.0f m from the lair)" % from_lair)
	d.input.clear()
	check(await _until(func() -> bool: return brain.state == WildBrain.State.RETURN or brain.state == WildBrain.State.REST, 5.0), "The adult goes home (%s)" % brain.state_name())
	await wait_for_landing(40.0)
	s.wild.clear()


## The direction (of 8) from `from` over the lowest land within 500 m: a
## juvenile that must climb a hillside is caught.
func _lowest_way(from: Vector3) -> Vector3:
	var best := Vector3.RIGHT
	var best_high := INF
	for i in 8:
		var dir := Vector3(cos(TAU * i / 8.0), 0.0, sin(TAU * i / 8.0))
		var high := -INF
		for step in range(1, 11):
			var p := from + dir * (50.0 * step)
			high = maxf(high, world().shape.height_at(p.x, p.z))
		var start := from + dir * START
		if world().shape.height_at(start.x, start.z) < TerrainShape.SEA_LEVEL + 1.0:
			continue  # it must stand on dry land when it is noticed
		if high < best_high:
			best_high = high
			best = dir
	return best


func _quiet(brain: WildBrain) -> void:
	brain.hunger = 0.0
	brain.thirst = 0.0
	brain.hours_to_patrol = 1000.0


func _go(at: Vector3) -> void:
	var h := maxf(world().shape.height_at(at.x, at.z), TerrainShape.SEA_LEVEL)
	session().teleport_local(Vector3(at.x, h + 1.5, at.z))


func _ground(at: Vector3) -> Vector3:
	return Vector3(at.x, world().shape.height_at(at.x, at.z), at.z)


func _until(done: Callable, seconds: float) -> bool:
	var deadline := game_msec() + int(seconds * 1000.0)
	while game_msec() < deadline:
		if done.call():
			return true
		await get_tree().physics_frame
	return done.call()


func _shot(label: String, at: Dragon) -> void:
	var d := dragon()
	var a := at.global_position
	var b := d.global_position
	var mid := (a + b) * 0.5
	var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var across := Vector3(-along.z, 0.0, along.x).normalized() if along.length() > 0.1 else Vector3.RIGHT
	var cam := camera()
	cam.global_position = mid + across * (minf(along.length(), 80.0) * 0.6 + 14.0) + Vector3.UP * 7.0
	cam.look_at(mid + Vector3.UP * 2.0)
	await wait_seconds(0.8)
	dragon()
