extends AbilityScenario
## Phase 9 play-test, second half: win a fight as an adult. A wild
## adolescent warns the adult player that lands near its lair (it does not
## flee from it). The player walks up and strikes; it fights back with
## claw, teeth and its breath; the player bites and claws until it is dead,
## hurt but alive. Its body lies there: the player eats from it and tears a
## part off it; no dragon lives in that territory for a while.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []
## The lair on the test level: open ground south-east, nothing in the way
## for hundreds of metres east (the pillar by the spawn was).
const LAIR_FROM_OPEN_GROUND := Vector2(20.0, 200.0)


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var d := dragon()
	var s := session()
	var p := player()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(d.stage.id == &"adult", "The player is an adult")
	var lair := open_ground(LAIR_FROM_OPEN_GROUND)
	s.teleport_local(_ground(lair + Vector3(25.0, 0.0, 0.0)) + Vector3.UP * 1.5)
	check(await wait_for_landing(30.0), "The player lands 25 m from the lair")
	var w := s.wild.spawn_at(DragonDef.load_by_id(&"ice"), GrowthRules.by_id(&"adolescent"), lair)
	var wd := w.dragon
	var wild_id := wd.net_id
	var brain := w.brain
	brain.hunger = 0.0
	brain.thirst = 0.0
	brain.hours_to_patrol = 1000.0
	var ratio := AggressionRules.size_ratio(wd.def, d.def)
	note("size_ratio", ratio)
	note("wild_health", wd.vitals.health.max_value)
	check(not AggressionRules.is_much_bigger(ratio), "An adult is not much bigger than an adolescent (%.2f)" % ratio)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.WARN, 2.0), "A wild adolescent warns an adult player, it does not flee (%s)" % brain.state_name())

	# The fight: walk at it, bite and claw whenever they reach.
	var health0 := d.vitals.health.value
	var seconds := await _fight(w, "fight")
	var health_after := _lowest
	note("fight_seconds", seconds)
	note("player_health", [health_after, health0])
	note("player_bites_claws", [p.bites, p.claws])
	note("wild_claws_bites_breath", [w.npc.claws, w.npc.bites, w.npc.breath_seconds])
	note("wild_fled", brain.flees)
	check(brain.attacks >= 1, "Struck, it fights back (%d claw strikes, %d bites, %.1f s of breath)" % [w.npc.claws, w.npc.bites, w.npc.breath_seconds])
	note("wild_fled", brain.flees)
	check(not s.dragons.has(wild_id), "The player kills it (%.0f s; %d bites, %d claw strikes)" % [seconds, p.bites, p.claws])
	check(not d.vitals.dead, "and lives (health %.0f of %.0f)" % [d.vitals.health.value, health0])
	check(health_after < health0, "The fight cost it health (%.0f of %.0f)" % [health_after, health0])
	check(p.dragon_hits >= 2, "It took more than one hit (%d)" % p.dragon_hits)
	if d.vitals.dead or s.dragons.has(wild_id):
		return
	check(s.wild.wild.is_empty(), "Its territory is empty")

	# The body: eat from it, tear a part off it.
	var body: FoodItem = null
	for item: FoodItem in world().items.items.values():
		if item.dragon_type == &"ice":
			body = item
	check(body != null and is_equal_approx(body.scale, 0.75), "The adolescent's body lies there")
	if body == null:
		return
	if not is_headless():
		await _shot_at("won", body.position)
	DebugConsole.execute("setvital food 20")
	var food0 := d.vitals.food.value
	# Stand so the mouth is over the middle of the body.
	var off := d.mouth() - d.global_position
	s.teleport_local(_ground(body.position - Vector3(off.x, 0.0, off.z)) + Vector3.UP * 0.3)
	await wait_seconds(1.0)
	d.input.eat = true
	await wait_seconds(2.0)
	d.input.eat = false
	note("eaten", [food0, d.vitals.food.value, body.left])
	check(p.last_feed == "food:dragon_meat" and d.vitals.food.value > food0 + 20.0 and body.left < 1.0, "The player eats from it (food %.0f -> %.0f; %s)" % [food0, d.vitals.food.value, p.last_feed])
	var bites := p.bites
	d.input.bite = true
	await _until(func() -> bool: return p.bites > bites, 3.0)
	await wait_physics_frames(2)
	var held := world().items.carried_by(d.net_id)
	check(held != null and held.is_part() and held.part_of == &"ice", "and tears a part off it (%s)" % p.last_bite)
	d.input.bite = false
	await wait_physics_frames(3)
	for item: FoodItem in world().items.items.values():
		s.remove_food(item.id)

	# An equal: a wild adult of the player's own kind of size. The player
	# strikes first and keeps striking; it must win with health to spare.
	d.vitals.reset()
	s.teleport_local(_ground(lair + Vector3(25.0, 0.0, 0.0)) + Vector3.UP * 1.5)
	await wait_for_landing(30.0)
	for species: StringName in [&"fire", &"earth"]:
		d.vitals.reset()
		var e := s.wild.spawn_at(DragonDef.load_by_id(species), GrowthRules.adult(GrowthRules.stages()), lair)
		var e_id := e.dragon.net_id
		e.brain.hunger = 0.0
		e.brain.thirst = 0.0
		e.brain.hours_to_patrol = 1000.0
		var bites0 := p.bites + p.claws
		var took := await _fight(e, "")
		note("%s_adult_seconds" % species, took)
		note("%s_adult_player_health" % species, _lowest)
		note("%s_adult_killed" % species, not s.dragons.has(e_id))
		note("%s_adult_player_strikes" % species, p.bites + p.claws - bites0)
		note("%s_adult_wild_claws_bites_shots_breath" % species, [e.npc.claws, e.npc.bites, e.npc.shots, e.npc.breath_seconds])
		note("%s_adult_fled" % species, e.brain.flees)
		var killed := not s.dragons.has(e_id)
		check(not d.vitals.dead and (killed or e.brain.flees > 0), "An adult player that strikes first and keeps striking beats a wild %s adult: it %s (%.0f s, health %.0f left)" % [
				species, "is killed" if killed else "flees", took, _lowest])
		check(_lowest < d.vitals.health.max_value - 10.0, "but not unhurt (health %.0f)" % _lowest)
		check(_lowest > d.vitals.health.max_value * 0.25, "and not by a hair (health %.0f)" % _lowest)
		if d.vitals.dead:
			await _until(func() -> bool: return not d.vitals.dead, 10.0)
			await wait_seconds(0.5)
			s.teleport_local(_ground(lair + Vector3(25.0, 0.0, 0.0)) + Vector3.UP * 1.5)
			await wait_for_landing(30.0)
		s.wild.clear()
		for item: FoodItem in world().items.items.values():
			s.remove_food(item.id)


## The player's lowest health in the last `_fight`.
var _lowest := 0.0


## The player fights the wild dragon `w` until one is dead, the wild one
## has fled 60 m off, or 90 s are over: it walks (runs) at it and bites and
## claws whenever they reach. Returns the seconds it took. `picture`:
## label of a screenshot taken after the second hit ("" = none).
func _fight(w: WildDragon, picture: String) -> float:
	var d := dragon()
	var s := session()
	var wd := w.dragon
	var wild_id := wd.net_id
	var t0 := game_msec()
	var pictured := is_headless() or picture == ""
	var frame := 0
	var over := false
	_lowest = d.vitals.health.value
	while not over and game_msec() - t0 < 90000:
		var to := wd.global_position - d.global_position
		d.input.look_yaw = atan2(-to.x, -to.z)
		var in_bite := s.combat.bite_would_reach_dragon(d, wd)
		var in_claw := s.combat.claw_would_hit_dragon(d, wd)
		d.input.move = Vector2.ZERO if in_bite else Vector2(0.0, 1.0)
		d.input.sprint = not in_bite and Vector2(to.x, to.z).length() > 12.0
		# A press each: a held bite would grip.
		d.input.bite = in_bite and frame % 4 < 2
		d.input.claw = in_claw and frame % 4 >= 2
		frame += 1
		await get_tree().physics_frame
		_lowest = minf(_lowest, d.vitals.health.value)
		over = d.vitals.dead or not s.dragons.has(wild_id) or (w.brain.state == WildBrain.State.FLEE and to.length() > 60.0)
		if not pictured and w.npc.hits >= 2 and not over:
			pictured = true
			d.input.clear()
			await _shot(picture, wd)
	d.input.clear()
	return (game_msec() - t0) / 1000.0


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
	await _shot_at(label, (at.global_position + dragon().global_position) * 0.5)


func _shot_at(label: String, mid: Vector3) -> void:
	var cam := camera()
	cam.global_position = mid + Vector3(9.0, 6.0, 14.0)
	cam.look_at(mid + Vector3.UP * 1.5)
	await wait_seconds(0.4)
	dragon()
