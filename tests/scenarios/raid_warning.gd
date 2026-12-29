extends Scenario
## Phase 21 task 2: the raid timer and warning. An adult builds a nest 300 m
## from the nearest castle: the castle finds it and keeps a timer (the
## next raid 2-4 in-game days off). `raid warn`: the war horn sounds from
## the castle's way, a HUD line says so, the home marker shows the raid
## sign. The timer is saved in castles.json and loaded. The raid time comes:
## the raid starts (task 3 marches it: scenario raid_march), the next one is 2-4
## days on. The castle cleared: no more raids. Screenshot: sign.
## See docs/design/raids.md, "Timer and warning".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []

const DRAGON_TYPE := &"fire"


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var m := main()
	var session := m.session
	var w := world()
	var d := dragon()
	var raids := session.raids
	var clock := w.clock
	DebugConsole.execute("grow adult")
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var site := w.castle_sites().nearest(d.global_position, CastleCommands.LOOK)
	check(site != null, "A castle nearby")
	if site == null:
		return
	note("site", site.describe())
	var spot := spot_clear_of_farms(site, 300.0)
	DebugConsole.execute("tp %f %f" % [spot.x, spot.z])
	await wait_for_landing(30.0)
	var nest := session.nesting.add(d.player_name, d.species.id, d.global_position, 0.0, 0.6)
	session.raids.update()

	# 1. Found: the castle keeps a timer.
	var t := raids.timer_of(nest.id)
	check(not t.is_empty() and t["castle"] == site.id, "The castle %s will raid the nest (%s)" % [site.id, t])
	if t.is_empty():
		return
	var ahead := (float(t["next"]) - clock.seconds) / clock.day_length
	check(ahead >= 2.0 and ahead <= 4.0, "The first raid is 2-4 in-game days off (%.2f)" % ahead)
	var info := DebugConsole.execute("raid info")
	note("info", info)
	check(info.contains(String(site.id)) and info.contains("raiders"), "`raid info` names the castle and the party's size")
	check(not nest.raid_warned and not HomeMarker.raid_coming(d, session.nesting), "No raid sign yet")

	# 2. The war horn.
	var horns_before := int(session.cues.played.get(RaidService.HORN, 0)) + int(session.cues.muted.get(RaidService.HORN, 0))
	note("warn", DebugConsole.execute("raid warn"))
	await wait_physics_frames(2)
	var said := "\n".join(session.nesting.current_message())
	note("message", said)
	check(said.contains("war horn") and said.contains(RaidRules.compass(d.global_position, site.centre)),
			"A HUD line tells of the horn and the castle's way")
	var horns := int(session.cues.played.get(RaidService.HORN, 0)) + int(session.cues.muted.get(RaidService.HORN, 0))
	check(horns == horns_before + 1, "The horn sounds once (%d)" % (horns - horns_before))
	check(nest.raid_warned and HomeMarker.raid_coming(d, session.nesting), "The home marker shows the raid sign")
	check(raids.warnings == 1, "Warned once")
	# The sign, seen from 200 m off.
	DebugConsole.execute("tp %f %f" % [nest.position.x + 200.0, nest.position.z])
	await wait_for_landing(20.0)
	var size := m.hud.get_viewport().get_visible_rect().size
	var found := false
	for i in 8:
		m.dragon_camera.yaw = TAU * i / 8.0
		await wait_frames(3)
		var hs := m.hud.home_spot(d, size)
		if not hs.is_empty() and hs["raid"] and not hs["edge"]:
			found = true
			break
	check(found, "The HUD marker knows a raid is coming")

	# 3. Saved and loaded (castles.json, through JSON as on disk).
	var next: float = raids.timer_of(nest.id)["next"]
	var castles := {}
	raids.add_to_save(castles)
	check(castles.has(String(site.id)) and (castles[String(site.id)]["raids"] as Dictionary).has(str(nest.id)),
			"Saved under the raiding castle")
	raids.from_save(JSON.parse_string(JSON.stringify(castles)))
	raids.update()
	check(not raids.timer_of(nest.id).is_empty() and absf(float(raids.timer_of(nest.id)["next"]) - next) < 0.02,
			"After a load the next raid is at the same time")

	# 4. The raid time comes.
	var started := []
	raids.raid_started.connect(func(n: BuiltNest, s: CastleSite, count: int) -> void: started.append([n.id, s.id, count]))
	# The loaded time (the save rounds it to 0.01 s, maybe up).
	clock.seconds = float(raids.timer_of(nest.id)["next"])
	raids.update()
	check(started == [[nest.id, site.id, 0]], "The raid starts at its time (%s)" % [started])
	check(nest.raid_warned == not raids.party_of(nest.id).is_empty(), "The sign stays only while a party is out (task 3)")
	var t2 := raids.timer_of(nest.id)
	ahead = (float(t2["next"]) - clock.seconds) / clock.day_length
	check(int(t2["count"]) == 1 and ahead >= 2.0 and ahead <= 4.0, "The next raid is 2-4 days on (%.2f)" % ahead)

	# 5. The castle cleared: no more raids (unless another held castle is in range).
	session.fauna.garrisons.empty(site)
	raids.update()
	var after := raids.timer_of(nest.id)
	check(after.is_empty() or after["castle"] != site.id, "A cleared castle raids no more (%s)" % [after])
	note("info_after", DebugConsole.execute("raid info"))
