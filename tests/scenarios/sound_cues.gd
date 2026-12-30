extends Scenario
## Phase 13 task 2: the server's sound cues (Session.cue), played on this
## machine (singleplayer: the local server's own player). A deer hit gives
## a thud and a bleat, again too soon only once, killed its last cry; a
## cue far away or for the dragon's own grunt is not played here; a blow
## on the player's dragon thuds (its grunt is its own: DragonSounds); a
## level reached chimes; a button clicks. The other cues are checked in
## their own scenarios (ability_fire, ability_earth, mother,
## wild_aggression, nest_build, brood, menu_flow) and the mp test.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var cues := session.cues
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	check(ContentRegistry.problems().is_empty(), "Content has no problems: %s" % ", ".join(ContentRegistry.problems()))
	SoundBank.warm()
	check(cues != null and cues.get_child_count() == SoundCues.POOL + 1, "The session has its cue players")
	for id: StringName in [&"hit", &"growl", &"mother_call", &"egg_cold", &"level_up", &"nest_built", &"ui_click"]:
		check(SoundDef.exists(id), "There is a %s sound" % id)
	for f: FaunaDef in ContentRegistry.all("fauna"):
		if f.id != &"fish":
			check(f.cry_sound != &"", "A %s cries" % f.id)
	for ab: AbilityDef in ContentRegistry.all("abilities"):
		check(ab.sound != &"", "%s has a sound" % ab.id)
	session.fauna.paused = true

	# An animal hit and killed.
	var forward := Vector3(-sin(d.motion.yaw), 0.0, -cos(d.motion.yaw))
	var at := d.global_position + forward * 8.0
	var deer := session.fauna.spawn(ContentRegistry.get_def("fauna", &"deer") as FaunaDef, 1.0, Vector3(at.x, world().shape.height_at(at.x, at.z), at.z))
	await wait_physics_frames(2)
	session.fauna.damage(deer.id, 5.0, -d.net_id)
	check(cues.count(&"hit") == 1 and cues.count(&"cry_bleat") == 1, "A hit deer thuds and bleats (%s)" % [cues.played])
	session.fauna.damage(deer.id, 5.0, -d.net_id)
	check(cues.count(&"cry_bleat") == 1, "Hit again at once it does not bleat again (%s)" % [cues.played])
	await wait_seconds(1.0)
	session.fauna.damage(deer.id, 1000.0, -d.net_id)
	check(cues.count(&"hit") == 2 and cues.count(&"cry_bleat") == 2, "Killed: a thud and its last cry (%s)" % [cues.played])
	var p: AudioStreamPlayer3D = cues.get_node("At1")
	check(p.bus == &"Effects" and p.stream is AudioStreamWAV, "Cues play baked streams on Effects")

	# Far and own sounds.
	session.cue(&"growl", d.global_position + Vector3(3000.0, 0.0, 0.0))
	check(cues.count(&"growl") == 0, "A growl 3 km away is not heard")
	session.cue(&"growl", d.global_position + Vector3(30.0, 0.0, 0.0), 1.0, 2.0)
	check(cues.count(&"growl") == 1, "One 30 m away is")
	session.cue(&"dragon_hurt", d.global_position, 1.0, 1.0, d.owner_peer)
	check(cues.count(&"dragon_hurt") == 0, "Its own grunt is not cued to its owner")

	# A blow on the player's dragon.
	var hits := cues.count(&"hit")
	var lost := session.combat.hurt_dragon(d, 10.0)
	check(lost > 0.0 and cues.count(&"hit") == hits + 1, "A blow on the dragon thuds (lost %.1f)" % lost)
	check(cues.count(&"dragon_hurt") == 0, "and the grunt is its own sounds' (from its health)")

	# Level up.
	var player: NetPlayer = session.players[d.owner_peer]
	session.give_xp(player, LevelRules.xp_for_level(2), "the sound test")
	check(d.experience.level() >= 2 and cues.count(&"level_up") == 1, "A level reached chimes (%s)" % [cues.played])
	var flat: AudioStreamPlayer = cues.get_node("Flat")
	check(flat.stream != null and flat.bus == &"Effects", "on the flat player")

	# A button.
	var clicks := UiSounds.clicks
	var b := Button.new()
	main().add_child(b)
	b.pressed.emit()
	check(UiSounds.clicks == clicks + 1, "A button clicks")
	b.queue_free()
	note("played", cues.played)
