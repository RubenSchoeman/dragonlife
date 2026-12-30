extends Scenario
## Phase 14 task 1: the home marker. With a nest built, flown 200 m off,
## the HUD shows a quiet marker on the nest when the camera looks toward
## it, on the screen's edge (an arrow) when it looks away; near the nest it
## is hidden. The option turns it off. Screenshots: far, edge.
## See docs/design/hunting.md.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var d := dragon()
	var m := main()
	var session := m.session
	check(await wait_for_landing(60.0), "The dragon lands")
	var said := DebugConsole.execute("nest spot")
	note("spot", said)
	check(await wait_for_landing(60.0), "It stands on a nesting spot")
	DebugConsole.execute("nest build")
	await wait_physics_frames(3)
	var nest := session.nesting.nest_of(d.player_name)
	check(nest != null, "A nest is built (%s)" % "\n".join(session.nesting.current_message()))
	if nest == null:
		return
	var size := m.hud.get_viewport().get_visible_rect().size
	check(not m.hud.home_spot(d, size).is_empty(), "At the nest the marker still shows (always visible)")
	note("home_near", DebugConsole.execute("home"))

	# 200 m off.
	DebugConsole.execute("tp %f %f" % [nest.position.x + 200.0, nest.position.z])
	await wait_for_landing(20.0)  # may come down in water: fine
	var off := Vector2(d.global_position.x - nest.position.x, d.global_position.z - nest.position.z).length()
	check(off > 60.0, "It is well away from the nest (%.0f m)" % off)
	note("home_far", DebugConsole.execute("home"))
	var on_screen := 0
	var on_edge := 0
	var agree := true
	for i in 8:
		m.dragon_camera.yaw = TAU * i / 8.0
		await wait_frames(4)
		var spot := m.hud.home_spot(d, size)
		if spot.is_empty():
			agree = false
			continue
		var cam := m.dragon_camera.global_transform
		var toward := (nest.position - cam.origin).normalized()
		var facing := toward.dot(-cam.basis.z)
		note("yaw_%d" % i, [facing, spot["edge"], spot["at"]])
		if spot["edge"]:
			on_edge += 1
			if facing > 0.9:
				agree = false
			if facing < -0.5 and (spot["dir"] as Vector2).y <= 0.0:
				agree = false
		else:
			on_screen += 1
			if facing < 0.3:
				agree = false
			if on_screen == 1:
				await screenshot("far")
		if spot["edge"] and facing < -0.5 and on_edge == 1:
			await screenshot("edge")
		check(absf(float(spot["alpha"]) - HomeMarker.ALPHA) < 0.001, "Far away it is at its usual opacity")
	check(on_screen >= 1 and on_edge >= 1, "Looking about, the marker is on the nest some of the time and on the edge the rest (%d, %d)" % [on_screen, on_edge])
	check(agree, "On the nest when looking toward it, on the edge (low when behind) when looking away")

	# The option.
	GameOptions.active().home_marker = false
	check(not DebugConsole.execute("home").contains("marker on"), "The option turns it off")
	GameOptions.active().home_marker = true
