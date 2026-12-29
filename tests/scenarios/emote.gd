extends Scenario
## Phase 31 task c2: the radial menu of emotes (hold R on a dragon). A tap
## at a wild dragon opens no menu; a hold does, with the mating call only.
## Choosing it starts the display and courts that dragon only (another
## near the player takes no notice); everyone near sees the icon. Released in the
## centre, nothing is sent. A call past 40 m and an order to a stranger are
## refused and told. Accepted, the wild dragon is family: its menu has the
## eight orders, an order is taken, a mating call to it is refused.
## Screenshots: menu, icon, family_menu.
## See docs/design/kin.md, "Task c2 — plan".
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var t := session.targeting
	var em := session.emotes
	var court := session.courtship
	check(em != null, "The session has emotes")
	check(await wait_for_landing(60.0), "The dragon lands")
	DebugConsole.execute("grow adult")
	await wait_seconds(0.5)
	session.fauna.paused = true
	var at := d.global_position
	var fwd := -d.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP)
	var adult := GrowthRules.adult(GrowthRules.stages())
	var water := DragonDef.load_by_id(&"water")
	var w1 := session.wild.spawn_at(water, adult, _ground(at + fwd * 20.0))
	var w2 := session.wild.spawn_at(water, adult, _ground(at - fwd * 18.0 + side * 6.0))
	for w: WildDragon in [w1, w2]:
		_quiet(w.brain)
	# A wild dragon takes a call only while it warns the caller off (WildBrain.court).
	var warns := func(w: WildDragon) -> bool: return w.brain.state == WildBrain.State.WARN and w.brain.foe == d.net_id
	check(await _until(func() -> bool: return warns.call(w1) and warns.call(w2), 5.0),
			"Both wild dragons warn the player (%s %d, %s %d)" % [w1.brain.state_name(), w1.brain.foe, w2.brain.state_name(), w2.brain.foe])

	# A tap: targeted, no menu.
	aim_dot_at(Targeting.body_centre(w1.dragon))
	await _press(0.05)
	check(t.id == w1.dragon.net_id and t.is_dragon_target(), "A tap targets the wild dragon")
	check(t.menus_opened == 0 and not t.menu_open, "A tap opens no menu")
	check(DebugConsole.execute("emote").contains("unknown"), "It is unknown (%s)" % DebugConsole.execute("emote"))

	# A hold: the menu, with the mating call only.
	d.input.target = true
	await wait_seconds(TargetRules.HOLD + 0.15)
	check(t.menu_open and t.menu_items == [EmoteRules.MATING_CALL], "Held, the menu opens with the mating call (%s)" % [t.menu_items])
	t.move_cursor(Vector2(0.0, -90.0))
	check(t.menu_choice() == EmoteRules.MATING_CALL, "The mouse up points at it")
	if not is_headless():
		await wait_physics_frames(2)
		await screenshot("menu")
	var displays := court.displays
	var stamina := d.vitals.stamina.value
	d.input.target = false
	await wait_physics_frames(10)
	check(not t.menu_open, "Released, the menu closes")
	check(d.display_anim > 0.0, "The mating call starts the display")
	check(court.displays == displays + 1 and em.received == 1 and em.last_emote == EmoteRules.MATING_CALL,
			"The server hears the mating call (%d, %d)" % [court.displays, em.received])
	check(d.vitals.stamina.value < stamina - d.def.display_stamina * 0.8, "It costs stamina")
	check(w1.brain.state == WildBrain.State.COURTED and w1.brain.suitor == d.net_id and w1.brain.interest > 0.0,
			"The called dragon is courted (%s, %.2f)" % [w1.brain.state_name(), w1.brain.interest])
	check(w2.brain.state != WildBrain.State.COURTED and w2.brain.interest == 0.0, "The other one near takes no notice (%s)" % w2.brain.state_name())
	check(int(em.last_shown.get("id", 0)) == d.net_id and em.last_shown.get("emote") == EmoteRules.MATING_CALL, "The icon is shown over the caller (%s)" % [em.last_shown])
	if not is_headless():
		check(t.icons != null and t.icons.count() > 0, "An icon is up")
		await screenshot("icon")

	# Released in the centre: nothing is sent.
	await wait_seconds(EmoteRules.CALL_REST + 0.2)
	var sent := t.emotes_sent
	d.input.target = true
	await wait_seconds(TargetRules.HOLD + 0.15)
	check(t.menu_open, "The menu opens again")
	d.input.target = false
	await wait_physics_frames(10)
	check(t.emotes_sent == sent and d.display_anim == 0.0, "Released in the centre, nothing is sent")

	# Too far for a mating call.
	w2.pilot.place(_ground(at - fwd * (EmoteRules.CALL_RANGE + 15.0)), 0.0, false)
	await wait_physics_frames(2)
	t.set_target(Targeting.BODY, w2.dragon.net_id)
	t.emote(EmoteRules.MATING_CALL)
	await wait_physics_frames(10)
	note("too_far", {"failed": t.calls_failed, "distance": d.global_position.distance_to(w2.dragon.global_position), "said": "\n".join(session.nesting.current_message()), "stamina": d.vitals.stamina.value, "anim": d.display_anim})
	check(em.last_refusal.contains("too far") and w2.brain.interest == 0.0, "A call past %d m is refused (%s)" % [int(EmoteRules.CALL_RANGE), em.last_refusal])
	check("\n".join(session.nesting.current_message()).contains("too far"), "and the player is told")

	# An order to a stranger: refused.
	var refused := em.refused
	t.set_target(Targeting.BODY, w1.dragon.net_id)
	t.emote(EmoteRules.FOLLOW)
	await wait_physics_frames(4)
	check(em.refused == refused + 1 and em.last_refusal.contains("family"), "An order to a stranger is refused (%s)" % em.last_refusal)
	check(em.orders == 0, "No order given")

	# Accepted: family.
	w1.brain.set_interest(d.net_id, 1.0)
	check(w1.brain.mate == d.net_id, "The wild dragon accepts the player (%s)" % w1.brain.state_name())
	check(await _until(func() -> bool: return em.is_family(w1.dragon.net_id), 2.0), "It is family now (%s)" % [Array(em.family)])
	check(DebugConsole.execute("emote family").contains(str(w1.dragon.net_id)), "console emote family")
	aim_dot_at(Targeting.body_centre(w1.dragon))
	d.input.target = true
	await wait_seconds(TargetRules.HOLD + 0.15)
	check(t.menu_open and t.menu_items.size() == 8 and not (EmoteRules.MATING_CALL in t.menu_items), "Its menu has the eight orders (%s)" % [t.menu_items])
	t.move_cursor(Vector2(90.0, 0.0))
	var choice := t.menu_choice()
	check(choice == EmoteRules.HOME, "The mouse right points at go home (%s)" % choice)
	if not is_headless():
		await wait_physics_frames(2)
		await screenshot("family_menu")
	d.input.target = false
	await wait_physics_frames(6)
	check(em.orders == 1 and em.last_order.get("emote") == EmoteRules.HOME and int(em.last_order.get("target", 0)) == w1.dragon.net_id,
			"The order is taken (%s)" % [em.last_order])
	check(em.last_shown.get("emote") == EmoteRules.HOME, "Its icon is shown")
	t.emote(EmoteRules.MATING_CALL)
	await wait_physics_frames(10)
	check(em.last_refusal.contains("no mating call"), "A mating call to family is refused (%s)" % em.last_refusal)
	session.fauna.paused = false
	session.wild.clear()


func _ground(p: Vector3) -> Vector3:
	p.y = world().shape.height_at(p.x, p.z)
	return p


func _quiet(b: WildBrain) -> void:
	b.hunger = 0.0
	b.thirst = 0.0
	b.hours_to_patrol = 1000.0


func _press(seconds: float) -> void:
	var d := dragon()
	d.input.target = true
	await wait_physics_frames(2)
	if seconds > 0.05:
		await wait_seconds(seconds)
	d.input.target = false
	await wait_physics_frames(2)


func _until(condition: Callable, timeout: float) -> bool:
	var deadline := game_msec() + int(timeout * 1000.0)
	while game_msec() < deadline:
		if condition.call():
			return true
		await get_tree().physics_frame
	return condition.call()
