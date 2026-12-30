extends AbilityScenario
## Phase 10 task 3: courting a wild dragon. A fire adult meets a wild water
## adult (another species: any two pair since Phase 31), which warns it;
## the player displays (R) and the wild dragon
## watches it instead (it stops warning, does not attack, answers the
## displays). Without a nest its interest stops at half. With a full nest
## the player comes back (no new warning), displays, gives a horn (a stick
## is no gift) and displays until it is accepted; the wild dragon then
## follows it home, out of its territory. Screenshots: display, follow.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"fire"


## The dragon the mating calls go to.
var _to: Dragon

func timeout_seconds() -> float:
	return 360.0


func run() -> void:
	var d := dragon()
	var s := session()
	var nesting := s.nesting
	var court := s.courtship
	var items := world().items
	check(await wait_for_landing(60.0), "The dragon lands")
	var said := DebugConsole.execute("nest spot")
	check(said.begins_with("Moved to"), "nest spot finds hot open land (%s)" % said)
	check(await wait_for_landing(60.0), "The dragon stands there")
	var home := d.global_position
	note("home", home)

	# A wild water adult 250 m away warns the player.
	var meet := _dry_land(home, 250.0)
	_go(meet)
	check(await wait_for_landing(30.0), "The player lands 250 m from home")
	meet = d.global_position
	var w := s.wild.spawn_at(DragonDef.load_by_id(&"water"), GrowthRules.adult(GrowthRules.stages()), meet + Vector3(0.0, 0.0, 30.0))
	var wd := w.dragon
	_to = wd
	var brain := w.brain
	_quiet(brain)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.WARN, 3.0), "A wild water adult warns the player (%s)" % brain.state_name())

	# A display: it watches instead.
	var stamina := d.vitals.stamina.value
	await _display()
	check(d.display_anim > 0.0 or court.displays == 1, "The display key starts a display")
	check(court.displays == 1, "The server sees it (%d)" % court.displays)
	check(d.vitals.stamina.value < stamina - d.def.display_stamina * 0.8, "It costs stamina (%.0f -> %.0f)" % [stamina, d.vitals.stamina.value])
	check(brain.state == WildBrain.State.COURTED and brain.suitor == d.net_id, "The wild dragon watches the player (%s)" % brain.state_name())
	check(absf(brain.interest - CourtshipRules.DISPLAY_GAIN * CourtshipRules.NO_NEST_FACTOR) < 0.002, "Interest %.3f after one display without a nest" % brain.interest)
	var told := "\n".join(nesting.current_message())
	check(told.contains("interest"), "The player is told (%s)" % told)
	var answered := false
	var still := true
	var start := d.global_position
	var t0 := game_msec()
	d.input.move = Vector2(0.0, 1.0)
	while game_msec() - t0 < 1000:
		await get_tree().physics_frame
		still = still and Territories.flat(d.global_position, start) < 0.3
	d.input.move = Vector2.ZERO
	check(still, "Displaying, the dragon stands still")
	check(DragonState.capture(d).displaying or d.display_anim == 0.0, "The display is sent to others")
	if not is_headless():
		await _shot("display", wd)
	await _display_next()
	t0 = game_msec()
	while game_msec() - t0 < int((brain.warn_seconds + 3.0) * 1000.0):
		await get_tree().physics_frame
		answered = answered or wd.display_anim > 0.0
	check(answered, "It answers a display with its own")
	check(brain.state == WildBrain.State.COURTED and brain.attacks == 0, "Past the warning time it still watches, no attack (%s)" % brain.state_name())
	check(d.vitals.health.value >= d.vitals.health.max_value - 0.01, "The player is unhurt")
	var facing := absf(angle_difference(wd.motion.yaw, WildBrain._yaw_to(wd.global_position, d.global_position)))
	check(facing < 0.4, "It faces the player (%.2f rad off)" % facing)

	# Without a nest it goes no further than half.
	for i in 8:
		await _display_next()
	note("interest_no_nest", brain.interest)
	check(brain.interest < CourtshipRules.NO_NEST_CAP, "Displays alone without a nest stay under half (%.3f)" % brain.interest)
	DebugConsole.execute("court interest 0.495")
	await _display_next()
	check(absf(brain.interest - CourtshipRules.NO_NEST_CAP) < 0.002, "Without a nest interest stops at %.1f (%.3f)" % [CourtshipRules.NO_NEST_CAP, brain.interest])
	told = "\n".join(nesting.current_message())
	check(told.contains("no nest"), "and the player is told why (%s)" % told)
	check(brain.mate == 0, "It does not accept")

	# Home: build a nest, fill it.
	_go(home)
	check(await wait_for_landing(30.0), "Back home")
	d.input.nest = true
	await wait_seconds(NestService.HOLD_SECONDS + 0.4)
	d.input.nest = false
	await wait_physics_frames(3)
	var nest := nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built")
	if nest == null:
		return
	for m: String in ["dry_grass 9", "horn 2", "stick 2"]:
		DebugConsole.execute("nest give " + m)
	check(is_equal_approx(nest.worth(), nest.quality), "and filled (worth %.2f)" % nest.worth())
	check(await _until(func() -> bool: return brain.state != WildBrain.State.COURTED, WildBrain.SUITOR_LOST_SECONDS + 3.0), "The suitor gone, the wild dragon goes home (%s)" % brain.state_name())
	check(brain.suitor == d.net_id and brain.interest > 0.4, "but remembers it (interest %.2f)" % brain.interest)

	# Back: watched again at once.
	var warnings := brain.warnings
	_go(meet)
	await wait_for_landing(30.0)
	check(await _until(func() -> bool: return brain.state == WildBrain.State.COURTED, 3.0) and brain.warnings == warnings,
			"Back again, it watches the player without a new warning (%s)" % brain.state_name())
	var before := brain.interest
	await _display_next()
	check(brain.interest > CourtshipRules.NO_NEST_CAP and brain.interest > before, "With a nest interest passes half (%.2f)" % brain.interest)

	# Gifts: a stick is nothing, a horn is something.
	DebugConsole.execute("thing stick")
	var stick := items.nearest(d.mouth(), 3.0, FoodItems.PARTS)
	before = brain.interest
	await _give(wd)
	check(stick != null and items.items.has(stick.id) and absf(brain.interest - before) < 0.01, "A stick is no gift: it stays on the ground")
	check("\n".join(nesting.current_message()).contains("no notice"), "The player is told (%s)" % "\n".join(nesting.current_message()))
	if stick != null:
		s.remove_food(stick.id)
	_go(meet)
	await wait_for_landing(20.0)
	DebugConsole.execute("part horn earth")
	var horn := items.nearest(d.mouth(), 3.0, FoodItems.PARTS)
	before = brain.interest
	await _give(wd)
	note("horn_gain", brain.interest - before)
	check(horn != null and not items.items.has(horn.id) and brain.gifts == 1 and court.gifts == 1, "A horn dropped in front of it is taken")
	check(brain.interest > before + 0.2 or brain.mate == d.net_id, "Interest rises (%.2f -> %.2f)" % [before, brain.interest])

	# Displays until it accepts.
	_go(meet)
	await wait_for_landing(20.0)
	var n := 0
	while brain.mate == 0 and n < 15:
		await _display_next()
		n += 1
	note("displays_to_accept", court.displays)
	check(brain.mate == d.net_id and brain.state == WildBrain.State.FOLLOW, "It accepts the player (%s, interest %.2f)" % [brain.state_name(), brain.interest])
	told = "\n".join(nesting.current_message())
	check(told.contains("accepts you"), "The player is told (%s)" % told)
	check(court.accepted == 1, "once")

	# It follows the player home, out of its territory.
	_go(home + Vector3(6.0, 0.0, 0.0))
	await wait_for_landing(30.0)
	t0 = game_msec()
	var came := await _until(func() -> bool: return Territories.flat(wd.global_position, d.global_position) < 15.0 and w.pilot.on_ground(), 90.0)
	note("follow_seconds", (game_msec() - t0) / 1000.0)
	check(came, "It follows the player home (%.0f m off, %s)" % [Territories.flat(wd.global_position, d.global_position), brain.state_name()])
	check(s.wild.wild.has(wd.net_id) and brain.state == WildBrain.State.FOLLOW, "and stays with it")
	check(DebugConsole.execute("court").contains("follows its mate"), "`court` says so")
	if not is_headless():
		await _shot("follow", wd)
	s.wild.clear()


## Presses the display key for a few ticks.
func _display() -> void:
	# A mating call to the wild dragon (as from the radial menu on R).
	var t := main().session.targeting
	t.set_target(Targeting.BODY, _to.net_id)
	t.emote(EmoteRules.MATING_CALL)
	await wait_physics_frames(8)


## Waits for the current display (and the rest after it) to end, then
## displays again.
func _display_next() -> void:
	var d := dragon()
	while d.display_anim > 0.0:
		await get_tree().physics_frame
	await wait_seconds(Dragon.DISPLAY_REST + 0.1)
	if d.vitals.stamina.value < d.def.display_stamina * 2.0:
		await wait_seconds(3.0)
	await _display()


## Picks up what lies at the mouth and drops it in front of `other`'s mouth.
func _give(other: Dragon) -> void:
	var d := dragon()
	await wait_seconds(d.def.bite_cooldown + 0.2)
	d.input.bite = true
	await wait_physics_frames(6)
	var mouth := other.mouth()
	var toward := Vector3(d.global_position.x - mouth.x, 0.0, d.global_position.z - mouth.z).normalized()
	var spot := mouth + toward * 2.0
	var offset := d.mouth() - d.global_position
	d.teleport(Vector3(spot.x - offset.x, world().shape.height_at(spot.x, spot.z) + 1.0, spot.z - offset.z))
	await wait_for_landing(20.0)
	await wait_physics_frames(3)
	d.input.bite = false
	await wait_physics_frames(1)
	await wait_for_falls()
	await wait_physics_frames(4)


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
		for off: Vector3 in [Vector3.ZERO, Vector3(0, 0, 30), Vector3(8, 0, 0), Vector3(0, 0, 8), Vector3(-8, 0, 0)]:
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


## A picture of `at` and the player's dragon from the side, a little above.
func _shot(label: String, at: Dragon) -> void:
	var d := dragon()
	var a := at.global_position
	var b := d.global_position
	var mid := (a + b) * 0.5
	var along := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var apart := minf(along.length(), 60.0)
	var across := Vector3(-along.z, 0.0, along.x).normalized() if along.length() > 0.1 else Vector3.RIGHT
	var cam := camera()
	cam.global_position = mid + across * (apart * 0.6 + 12.0) + Vector3.UP * 5.0
	cam.look_at(mid + Vector3.UP * 2.0)
	await wait_seconds(0.4)
	dragon()
