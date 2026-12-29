extends Scenario
## Phase 4: the dragon holds dig while walking forward and aiming down
## ahead, which digs a sloping tunnel; then it turns on the spot digging a
## chamber. Also checks that the server refuses bites out of reach or too fast.
const TAGS := ["smoke"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	var session := main().session
	var peer := multiplayer.get_unique_id()
	var start := d.global_position
	var ground := start.y
	note("start", start)
	await screenshot("before")

	# Tunnel: walk slowly ahead while biting the ground ahead and below.
	d.input.look_yaw = d.motion.yaw
	d.input.dig = true
	var t_end := game_msec() + 9000
	var saw_digging := false
	var saw_debris := false
	var shot := false
	while game_msec() < t_end:
		saw_digging = saw_digging or d.digging
		if world().debris != null and world().debris.active_count() > 0:
			saw_debris = true
			if not shot and d.global_position.distance_to(start) > 4.0:
				shot = true
				await wait_frames(10)
				await screenshot("debris")
		var forward := Vector3(-sin(d.motion.yaw), 0.0, -cos(d.motion.yaw))
		d.input.dig_target = d.dig_target_toward(d.chest() + forward * 3.0 + Vector3.DOWN * 3.0)
		d.input.move = Vector2(0.0, 0.35) if d.input.dig_target == Vector3.INF or d.global_position.distance_to(start) < 30.0 else Vector2.ZERO
		await get_tree().physics_frame
	d.input.move = Vector2.ZERO
	check(saw_digging, "The dragon should show it is digging (animation, sent to others)")
	check(saw_debris or world().debris == null, "Fresh holes should throw debris (when drawing)")
	var player: NetPlayer = session.players[peer]
	note("bites", player.digs)
	note("chamber_bites", 0)
	note("refused", player.refused_digs)
	note("last_refusal", player.last_dig_refusal)
	note("depth_m", ground - d.global_position.y)
	note("travel_m", start.distance_to(d.global_position))
	check(player.digs >= 8, "Holding dig for 9 s should take many bites (got %d)" % player.digs)
	check(world().edits.edit_log.size() == player.digs, "Every bite should be one edit op")
	check(world().edits.edit_log.pending_count == 0, "Bites next to the dragon should apply at once")
	check(ground - d.global_position.y > 3.0, "The dragon should be well below the ground it started on (%.1f m)" % (ground - d.global_position.y))
	var last := world().edits.edit_log.ops[-1]
	check(world().voxel_sdf(last.center) > 0.0, "The last bite's centre should now be air")
	await screenshot("tunnel")

	# Chamber: turn on the spot, biting level all around.
	var bites_before := player.digs
	t_end = game_msec() + 6000
	var yaw := d.motion.yaw
	while game_msec() < t_end:
		yaw += 0.02
		var dir := Vector3(-sin(yaw), 0.0, -cos(yaw))
		d.input.dig_target = d.dig_target_toward(d.chest() + dir * 4.0 + Vector3.UP * 0.5)
		await get_tree().physics_frame
	d.input.dig = false
	d.input.dig_target = Vector3.INF
	note("chamber_bites", player.digs - bites_before)
	check(player.digs - bites_before >= 6, "Digging round should take more bites (got %d)" % (player.digs - bites_before))
	check(player.rejected_moves == 0, "Digging should never trip the move check")
	await screenshot("chamber")

	# The server refuses bites out of reach, too fast, or into thin air.
	var c := d.chest()
	var forward := Vector3(-sin(d.motion.yaw), 0.0, -cos(d.motion.yaw))
	check(session.try_dig(peer, c + forward * 20.0).begins_with("out of reach"), "A bite 20 m away should be refused")
	check(session.try_dig(peer, c + Vector3.UP * 30.0).begins_with("out of reach"), "A bite up in the sky should be refused")
	var below := c + Vector3.DOWN * 4.0
	var results := []
	for i in 3:
		results.append(session.try_dig(peer, below))
	note("fast_results", results)
	check(results[2] == "too fast", "Three bites in one tick should not all be allowed (%s)" % [results])
	check(DebugConsole.execute("edits").contains("edits"), "The edits command should report the log")
