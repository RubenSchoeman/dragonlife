extends AbilityScenario
## RPG HUD branch, wet and frozen (docs/design/rpg_hud.md): a burning dragon
## that swims is put out and stays wet; a new burn while wet lasts half as
## long; wet ground wets, lava dries; frost freezes, mud only slows; the
## owner's status copy (Session.local_status) follows.
const TAGS := []

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var s := session()
	var d := dragon()
	var w := world()
	var shape := w.shape
	DebugConsole.execute("time 10")
	DebugConsole.execute("weather clear now")
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	s.fauna.paused = true
	var player: NetPlayer = s.players.get(s.multiplayer.get_unique_id())
	check(player != null, "The local player is on the server")
	if player == null:
		return

	# On dry land: not wet. Set burning.
	await wait_physics_frames(WetRules.CHECK_TICKS * 2)
	check(not player.effects.is_wet(), "On dry land in clear weather the dragon is dry (%s)" % player.effects.describe())
	check(DebugConsole.execute("effect burn 20").contains("burning"), "The console sets it burning")
	check(s.local_status().burn_left > 10.0, "The status copy says burning (%.1f)" % s.local_status().burn_left)

	# Into the sea: put out, wet.
	var start := d.global_position
	var deep := TestLevelShape.POOL_CENTRE  # the test level's pool, 10 m deep
	s.teleport_local(Vector3(deep.x, TerrainShape.SEA_LEVEL + 3.0, deep.y))  # (from `tp`'s 30 m it would glide past the pool)
	var swimming := false
	for i in 60 * 30:
		await get_tree().physics_frame
		if d.motion.mode == DragonMode.SWIM:
			swimming = true
			break
	check(swimming, "The dragon swims")
	await wait_physics_frames(WetRules.CHECK_TICKS * 2)
	note("in_water", player.effects.describe())
	check(player.effects.is_wet(), "Swimming makes it wet")
	check(not player.effects.is_burning(), "Swimming puts the burning out")
	check(s.local_status().wet_left > WetRules.WET_SECONDS - 1.0 and s.local_status().burn_left == 0.0, "The status copy says wet, not burning")

	# Back on land: still wet; a new burn is short.
	s.teleport_local(start + Vector3.UP * 2.0)
	check(await wait_for_landing(30.0), "Back on land")
	await wait_physics_frames(WetRules.CHECK_TICKS * 2)
	check(player.effects.is_wet(), "It stays wet for a while out of the water")
	DebugConsole.execute("effect burn 10")
	note("burn_while_wet", player.effects.burn_left)
	check(player.effects.burn_left <= 10.0 * StatusEffects.WET_BURN + 0.01, "A burn while wet lasts half as long (%.1f)" % player.effects.burn_left)

	# Lava dries it; wet ground wets it again.
	DebugConsole.execute("effect clear")
	DebugConsole.execute("patch lava 0")
	await wait_physics_frames(WetRules.CHECK_TICKS * 2)
	DebugConsole.execute("patch clear")
	DebugConsole.execute("effect clear")
	player.effects.soak(WetRules.WET_SECONDS)
	DebugConsole.execute("patch lava 0")
	await wait_physics_frames(WetRules.CHECK_TICKS * 2)
	check(not player.effects.is_wet(), "Lava dries it (%s)" % player.effects.describe())
	DebugConsole.execute("patch clear")
	DebugConsole.execute("effect clear")
	DebugConsole.execute("patch wet 0")
	await wait_physics_frames(WetRules.CHECK_TICKS * 2)
	check(player.effects.is_wet(), "Wet ground wets it (%s)" % DebugConsole.execute("patch"))
	DebugConsole.execute("patch clear")
	DebugConsole.execute("effect clear")

	# Frost freezes, mud only slows.
	DebugConsole.execute("patch frost 0")
	await wait_physics_frames(10)
	check(d.patch_slow < 1.0 and d.patch_cold, "Standing in frost: slowed and cold (x%.2f)" % d.patch_slow)
	DebugConsole.execute("patch clear")
	DebugConsole.execute("patch mud 0")
	await wait_physics_frames(10)
	check(d.patch_slow < 1.0 and not d.patch_cold, "Standing in mud: slowed, not cold")
	DebugConsole.execute("patch clear")
	await wait_physics_frames(10)
	check(is_equal_approx(d.patch_slow, 1.0) and not d.patch_cold, "Out of the patches: neither")
	d.effects.apply(AbilityDef.load_by_id(&"frost_breath"), d.global_position, Vector3.FORWARD)
	check(d.effects.is_frozen(), "A frost breath hit freezes")
	DebugConsole.execute("effect clear")

	# Rain wets.
	DebugConsole.execute("weather rain now")
	await wait_physics_frames(WetRules.CHECK_TICKS * 2)
	note("rain_level", WetRules.rain_at(w, d.global_position))
	check(player.effects.is_wet(), "Rain wets it (rain %.2f)" % WetRules.rain_at(w, d.global_position))
	DebugConsole.execute("weather clear now")
