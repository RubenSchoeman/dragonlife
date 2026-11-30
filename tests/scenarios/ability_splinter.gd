extends AbilityScenario
## The splinter dragon's spike volley: holding Q shoots a spike every
## cooldown, each paid from the bar; a tap shoots one; the spikes scatter a
## little, hurt a deer they hit and knock no craters; a dry bar stops the
## volley. With a renderer it takes a picture of a volley in flight.

const DRAGON_TYPE := &"splinter"


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var d := dragon()
	var fauna := session().fauna
	var abilities := session().abilities
	var p := player()
	var log := world().edits.edit_log
	check(await wait_for_landing(60.0), "The dragon should land after spawning")
	check(d.def.id == &"splinter", "Playing a splinter dragon (%s)" % d.def.id)
	DebugConsole.execute("grow adult")
	await wait_physics_frames(5)
	d = dragon()
	var ab := d.ability
	check(ab != null and ab.id == &"spike_volley" and ab.rapid, "Its ability is the spike volley")
	if ab == null:
		return
	fauna.paused = true
	# Level ground with 40 m clear ahead (the world's start is on a slope).
	var level := _level_ground(Vector2(d.global_position.x, d.global_position.z))
	check(level != Vector2.INF, "There is level ground near the start")
	if level != Vector2.INF:
		session().teleport_local(Vector3(level.x, world().shape.height_at(level.x, level.y) + 1.0, level.y))
		d.motion.yaw = 0.0
		d.rotation.y = 0.0
		d.input.look_yaw = 0.0
		check(await wait_for_landing(30.0), "The dragon lands there")
		await wait_physics_frames(10)
	d.vitals.energy.fill()

	# A tap: one spike.
	aim_at(ahead(25.0) + Vector3.UP * 3.0)
	var shots := p.shots
	d.input.ability = true
	await wait_physics_frames(2)
	d.input.ability = false
	await wait_physics_frames(4)
	check(p.shots == shots + 1, "A tap shoots one spike (%d)" % (p.shots - shots))
	await wait_seconds(0.5)

	# Held for a second: a spike every cooldown, each paid for.
	d.vitals.energy.fill()
	var energy := d.vitals.energy.value
	var ops := log.size()
	shots = p.shots
	var tick := session().tick
	d.input.ability = true
	await wait_physics_frames(30)
	note("in_flight", abilities.projectiles.size())
	check(abilities.projectiles.size() >= 2, "Several spikes are in the air at once (%d)" % abilities.projectiles.size())
	await wait_physics_frames(30)
	d.input.ability = false
	# Counted in physics ticks: a slow machine's seconds are longer.
	var held := session().tick - tick
	await wait_physics_frames(3)
	var fired := p.shots - shots
	var expected := float(held) / AbilityRules.cooldown_ticks(ab, Engine.physics_ticks_per_second)
	note("shots_held", [fired, held])
	check(absf(fired - expected) <= 1.5, "Held for %d ticks it shoots about %.0f spikes (%d)" % [held, expected, fired])
	var spent := energy - d.vitals.energy.value
	check(absf(spent - fired * ab.energy_per_use) < ab.energy_per_use + 0.5, "Each spike costs %.0f (%.1f for %d)" % [ab.energy_per_use, spent, fired])
	await wait_seconds(ab.max_flight + 0.3)
	check(log.size() == ops, "Spikes knock no craters")
	check(abilities.projectiles.is_empty(), "All spikes have come down (%d left)" % abilities.projectiles.size())

	# A volley at a deer 15 m off hurts it, spike by spike.
	var deer := fauna.spawn(fauna_def(&"deer"), 1.0, ahead(15.0))
	var health := deer.health
	d.vitals.energy.fill()
	aim_at(CombatRules.centre(deer))
	d.input.ability = true
	await wait_seconds(0.8)
	d.input.ability = false
	await wait_seconds(0.6)
	var alive := fauna.sim.get_creature(deer.id) != null
	var lost := health - (deer.health if alive else 0.0)
	note("deer_lost", lost)
	check(lost >= ab.damage * 2.0 - 0.5, "The volley hits the deer more than once (%.1f lost, %.0f a spike)" % [lost, ab.damage])
	check(p.last_ability_hit.contains("deer"), "The hits are counted (%s)" % p.last_ability_hit)
	if alive:
		fauna.remove(deer.id)

	# A dry bar: the volley stops.
	d.vitals.energy.value = ab.energy_per_use * 2.5
	shots = p.shots
	d.input.ability = true
	await wait_seconds(1.0)
	d.input.ability = false
	await wait_physics_frames(3)
	check(p.shots - shots == 2, "With energy for two the volley stops after two (%d)" % (p.shots - shots))
	check(p.last_shot == "no energy", "and the server says why (%s)" % p.last_shot)
	fauna.paused = false
	note("ability", DebugConsole.execute("ability"))
	if is_headless():
		return
	# A picture of a volley in flight (the free camera takes the dragon's
	# keys away, so it comes last).
	d.vitals.energy.fill()
	d.input.look_pitch = 0.12
	d.input.ability = true
	await wait_physics_frames(40)
	var cam := camera()
	cam.position = d.global_position + Vector3(8.0, 3.5, 4.0)
	cam.aim_at(d.global_position + Vector3(0.0, 3.0, -9.0))
	await wait_frames(2)
	await screenshot("volley")


## The nearest spot to `from` where the ground is dry and stays within a
## metre of level for 40 m to the north (the way yaw 0 faces), or INF.
func _level_ground(from: Vector2) -> Vector2:
	var shape := world().shape
	for ring in range(1, 60):
		for p in TerrainShape._ring_points(ring):
			var at := from + Vector2(p) * 24.0
			var h := shape.height_at(at.x, at.y)
			if h < 2.0:
				continue
			var level := true
			for step in range(-1, 9):
				for side: float in [-4.0, 0.0, 4.0]:
					if absf(shape.height_at(at.x + side, at.y - step * 5.0) - h) > 1.0:
						level = false
			if level:
				return at
	return Vector2.INF
