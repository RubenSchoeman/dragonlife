extends AbilityScenario
## RPG HUD branch (docs/design/rpg_hud.md): the action bar's cooldown
## sweeps start on a bite, a claw strike and a display; the ability ring
## drains with a breath; the status row shows burning, wet, frozen, slowed,
## carrying and exhausted in order with timers. Screenshots with the renderer.
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func _ids(chips: Array[Dictionary]) -> Array:
	return chips.map(func(c: Dictionary) -> StringName: return c["id"])


func run() -> void:
	var s := session()
	var d := dragon()
	var m := main()
	DebugConsole.execute("time 10")
	DebugConsole.execute("weather clear now")
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	s.fauna.paused = true
	check(m.hud != null, "There is a HUD")
	check(d.ability != null and d.ability.icon in AbilityDef.ICONS, "The dragon's ability has an element icon (%s)" % (d.ability.icon if d.ability != null else &"-"))
	var row := StatusRow.new()
	check(row.update(Hud.status_state(s)).is_empty(), "Nothing on a fresh dragon (%s)" % Hud.status_state(s))
	look_from_side()
	DebugConsole.execute("setvital food 60")
	DebugConsole.execute("setvital water 12")
	await wait_frames(5)
	if not is_headless():
		check(m.hud.layout != null, "The HUD laid itself out")
	await screenshot("calm")

	# Bite and claw: the sweeps start and run out.
	d.input.bite = true
	await wait_physics_frames(2)
	d.input.bite = false
	check(d.cooldowns.fraction(ActionCooldowns.BITE) > 0.8, "A bite starts its sweep (%.2f)" % d.cooldowns.fraction(ActionCooldowns.BITE))
	d.input.claw = true
	await wait_physics_frames(2)
	d.input.claw = false
	check(d.cooldowns.fraction(ActionCooldowns.CLAW) > 0.8, "A claw strike starts its sweep")
	await screenshot("cooldowns")
	await wait_seconds(d.def.claw_cooldown + 0.1)
	check(d.cooldowns.fraction(ActionCooldowns.BITE) == 0.0 and d.cooldowns.fraction(ActionCooldowns.CLAW) == 0.0, "Both ready again")

	# A breath drains the ring.
	var before := d.vitals.energy.fraction()
	await breathe(1.5)
	check(d.vitals.energy.fraction() < before, "The breath drains the bar the ring shows (%.2f -> %.2f)" % [before, d.vitals.energy.fraction()])
	check(d.ability_usable() or d.vitals.energy.value < AbilityRules.BREATH_MIN, "Usable while there is energy")
	DebugConsole.execute("setvital energy 0")
	await wait_physics_frames(2)
	check(not d.ability_usable(), "An empty bar dims the icon")
	DebugConsole.execute("setvital energy 45")

	# Statuses.
	DebugConsole.execute("effect burn 6")
	DebugConsole.execute("effect frozen 4")
	var chips := row.update(Hud.status_state(s))
	check(_ids(chips) == [StatusRow.BURNING, StatusRow.FROZEN], "Burning then frozen (%s)" % [_ids(chips)])
	check(chips[0]["text"] == "6s", "Burning shows its seconds (%s)" % chips[0]["text"])
	await screenshot("burning_frozen")
	DebugConsole.execute("effect wet 30")
	chips = row.update(Hud.status_state(s))
	check(_ids(chips) == [StatusRow.FROZEN, StatusRow.WET], "Wet puts the burning out (%s)" % [_ids(chips)])
	DebugConsole.execute("effect clear")
	DebugConsole.execute("effect slowed 3")
	chips = row.update(Hud.status_state(s))
	check(_ids(chips) == [StatusRow.SLOWED], "Slowed alone (%s)" % [_ids(chips)])
	DebugConsole.execute("effect clear")

	# Carrying meat.
	await wait_seconds(0.5)
	var mouth := d.mouth()
	var meat := s.spawn_food(ContentRegistry.get_def("foods", &"meat"), Vector3(mouth.x, world().shape.height_at(mouth.x, mouth.z), mouth.z))
	aim_dot_at(meat.position)
	d.input.bite = false
	await wait_physics_frames(1)
	d.input.bite = true
	await wait_physics_frames(8)
	check(meat.carried_by == d.net_id, "The meat is picked up")
	chips = row.update(Hud.status_state(s))
	check(_ids(chips).has(StatusRow.CARRYING), "Carrying shows (%s)" % [_ids(chips)])
	await screenshot("carrying")
	d.input.bite = false
	await wait_physics_frames(4)

	# Exhausted: the ring fills as stamina comes back.
	DebugConsole.execute("setvital stamina 0")
	await wait_physics_frames(3)
	chips = row.update(Hud.status_state(s))
	check(_ids(chips).has(StatusRow.EXHAUSTED), "Exhausted shows (%s)" % [_ids(chips)])
	await screenshot("exhausted")
	DebugConsole.execute("setvital stamina 100")
	await wait_physics_frames(3)
	check(not _ids(row.update(Hud.status_state(s))).has(StatusRow.EXHAUSTED), "Rested, it goes")

	# The layout at a few window sizes stays on screen.
	for size: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		var l := HudLayout.compute(size)
		check(Rect2(Vector2.ZERO, size).encloses(l.bounds()), "The HUD fits a %dx%d screen" % [size.x, size.y])
