extends Scenario
## Phase 31 task c1: targeting (R) and the light line. A tap aimed at a
## deer targets it (a wild dragon behind the player is not picked); a hold
## aimed at the sky keeps the target, a tap there clears it; aimed at a
## dragon, R targets it (a tap does not call it: see scenario emote); a target taken past 150 m or killed is dropped; the HUD names the
## target; console `target nearest`. With a screen the line is drawn.
## Screenshots: deer, dragon.
## See docs/design/kin.md, "Part c — plan".

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var t := session.targeting
	var fauna := session.fauna
	check(t != null, "The session has a Targeting node")
	check(InputMap.has_action("target") and not InputMap.has_action("display"), "R is the target action now")
	check(await wait_for_landing(60.0), "The dragon lands")
	DebugConsole.execute("grow adult")
	await wait_seconds(0.5)
	fauna.paused = true
	var at := d.global_position
	var fwd := -d.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP)
	var deer_def := ContentRegistry.get_def("fauna", &"deer") as FaunaDef
	var deer := fauna.spawn(deer_def, 1.0, _ground(at + fwd * 20.0))
	var deer2 := fauna.spawn(deer_def, 1.0, _ground(at + fwd * 30.0 + side * 12.0))
	var wild := session.add_npc_dragon(DragonDef.load_by_id(&"water"), WildDragonService.NAME,
			_ground(at - fwd * 25.0) + Vector3.UP, 0.0, GrowthRules.by_id(&"adult"), NpcDragon.KIND_STILL)
	await wait_seconds(0.5)

	# Aimed at the deer, a tap targets it.
	aim_dot_at(CombatRules.centre(deer))
	await _tap()
	check(t.kind == Targeting.CREATURE and t.id == deer.id, "A tap at the deer targets it (%s %d)" % [t.kind, t.id])
	check(not t.is_dragon_target(), "Not the wild dragon behind")
	var hud := Hud.target_line(session)
	check(hud.begins_with("Deer"), "The HUD names it (%s)" % hud)
	note("hud", hud)
	await _look(CombatRules.centre(deer))
	if not is_headless():
		check(t.line != null and t.line.drawn, "The light line is drawn")
		await screenshot("deer")

	# A hold at the sky keeps it; a tap there clears it.
	_aim_up()
	await _press(0.5)
	check(t.kind == Targeting.CREATURE and t.id == deer.id, "A hold at the sky keeps the target")
	await _tap()
	check(not t.has_target() and t.cleared_count == 1, "A tap at the sky clears it")

	# Aimed at the dragon: targeted; a tap does not call (the mating call is in the radial menu).
	var displays := session.courtship.displays
	aim_dot_at(Targeting.body_centre(wild))
	await _tap()
	check(t.kind == Targeting.BODY and t.id == wild.net_id and t.is_dragon_target(), "A tap at the wild dragon targets it")
	await wait_physics_frames(3)
	check(session.courtship.displays == displays and d.display_anim == 0.0, "A tap courts nobody (%d -> %d)" % [displays, session.courtship.displays])
	hud = Hud.target_line(session)
	check(hud.contains("Water"), "The HUD names its species (%s)" % hud)
	if not is_headless():
		await _look(Targeting.body_centre(wild))
		await screenshot("dragon")

	# Taken past 150 m: dropped.
	aim_dot_at(CombatRules.centre(deer2))
	await _tap()
	check(t.kind == Targeting.CREATURE and t.id == deer2.id, "The second deer is targeted")
	deer2.position = at + fwd * (TargetRules.KEEP_RANGE + 20.0)
	await wait_physics_frames(2)
	check(not t.has_target() and t.last_drop == "far", "Past 150 m it is dropped (%s)" % t.last_drop)

	# Killed: dropped.
	aim_dot_at(CombatRules.centre(deer))
	await _tap()
	check(t.id == deer.id, "The deer again")
	fauna.damage(deer.id, 10000.0)
	await wait_physics_frames(3)
	check(not t.has_target() and t.dropped_count == 2, "Killed, it is dropped (%s)" % t.last_drop)

	# The console.
	var said := DebugConsole.execute("target nearest")
	check(t.has_target() and said.begins_with("Target: "), "target nearest (%s)" % said)
	said = DebugConsole.execute("target clear")
	check(not t.has_target() and said == "Target: none", "target clear (%s)" % said)
	fauna.paused = false


func _ground(p: Vector3) -> Vector3:
	p.y = world().shape.height_at(p.x, p.z)
	return p


func _aim_up() -> void:
	var d := dragon()
	d.input.look_pitch = 1.2


func _tap() -> void:
	await _press(0.05)


func _press(seconds: float) -> void:
	var d := dragon()
	d.input.target = true
	await wait_physics_frames(2)
	if seconds > 0.05:
		await wait_seconds(seconds)
	d.input.target = false
	await wait_physics_frames(2)


## Turns the camera to look at `p` (for screenshots).
func _look(p: Vector3) -> void:
	var d := dragon()
	var to := p - d.global_position
	main().dragon_camera.yaw = atan2(-to.x, -to.z)
	await wait_frames(5)
