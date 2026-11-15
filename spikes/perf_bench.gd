extends Scenario
## Performance pass spike: times single calls of the suspects inside the
## server's tick. Run: tools/run_scenario.sh spikes/perf_bench

const START_STAGE := &"juvenile"


func timeout_seconds() -> float:
	return 200.0


func wants_fauna() -> bool:
	return true


func wants_mother() -> bool:
	return true


func wants_wild() -> bool:
	return true


func run() -> void:
	var d := dragon()
	var s := main().session
	DebugConsole.execute("creative on")
	check(await wait_for_landing(60.0), "lands")
	DebugConsole.execute("spawn deer 8 25")
	await wait_seconds(6.0)
	var p := d.global_position
	var w := world()
	_time("height_at", 2000, func() -> void: w.shape.height_at(p.x + randf() * 50.0, p.z + randf() * 50.0))
	var ct := WorldCreatureTerrain.new(w)
	_time("creature_terrain.sample", 2000, func() -> void: ct.sample(p.x + randf() * 50.0, p.z + randf() * 50.0))
	_time("settings.effective", 2000, func() -> void: s.settings.effective())
	_time("vitals_activity", 2000, func() -> void: VitalsActivity.of_dragon(d))
	var ratios := s.settings.effective()
	_time("vitals.step", 2000, func() -> void: d.vitals.step(VitalsActivity.of_dragon(d), ratios, 0.0))
	var player: NetPlayer = s.players.values()[0]
	_time("_grow", 2000, func() -> void: s._grow(player, 0.0))
	_time("_update_vitals", 500, func() -> void: s._update_vitals())
	_time("combat.tick", 500, func() -> void: s.combat.tick())
	_time("_carried_mass", 500, func() -> void: s.combat._carried_mass(d))
	_time("abilities.tick", 500, func() -> void: s.abilities.tick())
	_time("mothers.server_tick", 300, func() -> void: s.mothers.server_tick(1))
	_time("mothers.server_tick(sense)", 300, func() -> void: s.mothers.server_tick(0))
	var m := s.mothers.mother_of(d.species.id)
	if m != null:
		_time("mother pilot.step", 300, func() -> void: m.pilot.step(m.brain.target, m.brain.fly, m.brain.run, 1.0 / 60.0, m.brain.face_yaw))
		_time("NpcFight.look", 300, func() -> void: NpcFight.look(s, m.npc, null, 1))
		_time("_find_threat", 300, func() -> void: s.mothers._find_threat(m))
		_time("_find_foe", 300, func() -> void: s.mothers._find_foe(m, true))
		_time("_food_waiting", 300, func() -> void: s.mothers._food_waiting(m))
		_time("needs_of", 300, func() -> void: s.mothers.needs_of(d.species.id))
	_time("mates.server_tick", 300, func() -> void: s.mates.server_tick(1))
	_time("brood.server_tick", 300, func() -> void: s.brood.server_tick(1))
	_time("courtship.server_tick", 300, func() -> void: s.courtship.server_tick())
	_time("_update_npcs", 300, func() -> void: s._update_npcs())
	var sim: FaunaSim = s.fauna.sim
	var cs: Array = sim.creatures.values()
	var grid := sim._build_grid()
	var groups := sim._group_centres()
	var dragons: Array[Dictionary] = [{"id": d.net_id, "position": d.global_position, "length": d.def.body_length, "egg": false}]
	var corpses: Array[Dictionary] = []
	_time("sim._build_grid", 200, func() -> void: sim._build_grid())
	_time("sim._group_centres", 200, func() -> void: sim._group_centres())
	_time("per animal: _sense", 2000, func() -> void: sim._sense(cs[randi() % cs.size()], dragons, corpses, grid, groups))
	_time("per animal: _sense+think", 2000, func() -> void:
		var c: Creature = cs[randi() % cs.size()]
		CreatureBrain.think(c, sim._sense(c, dragons, corpses, grid, groups), 0.0))
	_time("per animal: motion", 2000, func() -> void: CreatureMotion.step(cs[randi() % cs.size()], sim.terrain, 0.0))
	_time("per animal: effects", 2000, func() -> void: (cs[randi() % cs.size()] as Creature).effects.step(0.0))
	_time("fauna._step", 50, func() -> void: s.fauna._step(0.1))
	_time("fauna._draw_local", 50, func() -> void: s.fauna._draw_local())
	_time("fauna.spawner.update", 50, func() -> void: s.fauna.spawner.update(s.fauna._viewers(), s.fauna.sim, s.server_seconds()))
	note("animals", s.fauna.sim.creatures.size())
	note("items", w.items.items.size())
	# A wild dragon round the player.
	var t := s.wild.map().nearest(d.global_position)
	main().teleport_subject(t.lair + Vector3(200.0, 30.0, 0.0))
	await wait_seconds(6.0)
	note("wild", s.wild.wild.size())
	_time("wild.server_tick", 300, func() -> void: s.wild.server_tick(1))
	_time("wild.server_tick(0)", 300, func() -> void: s.wild.server_tick(0))
	check(true, "ran")


func _time(label: String, reps: int, f: Callable) -> void:
	var t := Time.get_ticks_usec()
	for i in reps:
		f.call()
	var us := float(Time.get_ticks_usec() - t) / reps
	note(label, snappedf(us, 0.1))
	print("[bench] %-28s %8.1f us" % [label, us])
