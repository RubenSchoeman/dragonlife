extends Scenario
## Things let go of in the air fall (FallRules, Falls): meat dropped from
## high up is in the air for a while and lands on the ground below; a knight
## let out of the jaws high up falls (out of play on the way), is hurt
## landing, and is back in play on its feet.

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	var falls := session.combat.falls
	var player: NetPlayer = session.players[multiplayer.get_unique_id()]
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	fauna.paused = true
	var home := d.global_position

	# Meat, carried 30 m up and let go.
	var spot := _ground_at(d.mouth())
	var meat := session.spawn_food(ContentRegistry.get_def("foods", &"meat"), spot)
	aim_dot_at(meat.position)
	await _press_bite(d)
	check(meat.carried_by == d.net_id, "The meat is picked up (%s)" % player.last_bite)
	d.teleport(d.global_position + Vector3.UP * 30.0)
	await wait_physics_frames(2)
	var start := game_msec()
	d.input.bite = false
	await wait_physics_frames(6)
	var ground := world().shape.height_at(meat.position.x, meat.position.z)
	check(meat.carried_by == 0 and meat.falling() and falls.count() == 1, "Let go high up, it falls")
	check(meat.position.y > ground + 10.0, "...and is still high in the air (%.1f m up)" % (meat.position.y - ground))
	check(await wait_for_falls(), "It lands")
	var seconds := (game_msec() - start) / 1000.0
	note("meat_fall_s", seconds)
	check(seconds > 1.0, "The fall takes a while (%.2f s)" % seconds)
	ground = world().shape.height_at(meat.position.x, meat.position.z)
	check(not meat.falling() and absf(meat.position.y - ground) < 1.0, "It lies on the ground (%.1f vs %.1f)" % [meat.position.y, ground])
	session.remove_food(meat.id)

	# A knight, held 10 m up and let go.
	d.teleport(home + Vector3.UP * 0.5)
	check(await wait_for_landing(30.0), "The dragon lands again")
	await wait_seconds(d.def.bite_cooldown + 0.2)
	var knight := fauna.spawn(ContentRegistry.get_def("humans", &"knight"), 1.0, _ground_at(d.mouth()))
	aim_dot_at(CombatRules.centre(knight))
	await _press_bite(d)
	check(player.last_bite == "bit knight, holding it", "The knight is held (%s)" % player.last_bite)
	d.teleport(d.global_position + Vector3.UP * 10.0)
	await wait_physics_frames(2)
	var hurt_before := knight.health
	d.input.bite = false
	await wait_physics_frames(6)
	ground = world().shape.height_at(knight.position.x, knight.position.z)
	check(falls.is_falling(knight.id) and knight.held_by == 0 and knight.state == Creature.State.HELD,
			"Let go, the knight falls (out of play on the way down)")
	check(knight.position.y > ground + 4.0, "...from high up (%.1f m)" % (knight.position.y - ground))
	check(await wait_for_falls(), "It lands")
	note("knight_fall_m", knight.fall_height)
	note("knight_health", [hurt_before, knight.health])
	ground = world().shape.height_at(knight.position.x, knight.position.z)
	check(absf(knight.position.y - ground) < 1.0, "It is on the ground (%.1f vs %.1f)" % [knight.position.y, ground])
	check(knight.health < hurt_before, "The fall hurts it (%.0f -> %.0f)" % [hurt_before, knight.health])
	check(knight.is_alive() and knight.state != Creature.State.HELD, "It is back in play (%s)" % Creature.STATE_NAMES[knight.state])


func _ground_at(p: Vector3) -> Vector3:
	return Vector3(p.x, world().shape.height_at(p.x, p.z), p.z)


## Presses Mouse 1 and keeps it held.
func _press_bite(d: Dragon) -> void:
	d.input.bite = false
	await wait_physics_frames(1)
	d.input.bite = true
	await wait_physics_frames(6)
