extends Scenario
## Phase 25: farm animals. Task 1: the look — a cow, pig, sheep, goat and
## two chickens (one running, wings flapping) side by side on open ground;
## screenshots with the renderer. Task 2: the pens of seed 1's nearest farm
## (the fort's `-1_0/0`) fill as the dragon comes near, every animal in
## its pen on the terrace; landing in the yard sends the cows to the far
## side of their pen and the chickens scattering; a pen's gate broken, its
## pigs run off wild. Task 3: the cows are milked dry (`farm take`) and
## their milk comes back with the clock (`time`). Task 4: an adult grabs a
## cow by its pen and flies off with it (struck off; its corpse is beef);
## away 2 km and back, the counts hold: the dead and run-off stay gone.
## See docs/design/farms.md, "Phase 25".
const TAGS := ["world"]

const ROW: Array[StringName] = [&"cow", &"pig", &"sheep", &"goat", &"chicken", &"chicken"]


func timeout_seconds() -> float:
	return 200.0


func wants_farms() -> bool:
	return true


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	var w := world()
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	DebugConsole.execute("fauna off")
	DebugConsole.execute("killall")
	await _look(d, fauna, w)
	await _pens(d, fauna, w)
	await _produce(fauna, w)
	await _carry_and_return(d, fauna, w)


## The look: the row standing still side on (the last chicken running).
func _look(d: Dragon, fauna: FaunaService, w: World) -> void:
	fauna.paused = true
	var origin := d.global_position
	var spot := w.shape.find_land(Vector2(origin.x + 120.0, origin.z))
	var at := Vector3(spot.x, w.shape.height_at(spot.x, spot.y), spot.y)
	var x := 0.0
	var made: Array[Creature] = []
	for id in ROW:
		var def := FaunaDef.find(id)
		check(def != null, "%s is content" % id)
		if def == null:
			continue
		var p := at + Vector3(x, 0.0, 0.0)
		p.y = w.shape.height_at(p.x, p.z)
		var c := fauna.spawn(def, 1.0, p, 0, -PI * 0.5)
		c.state = Creature.State.GRAZE
		c.timer = 60.0
		made.append(c)
		x += def.length * 0.5 + 1.4
	var runner: Creature = made[made.size() - 1]
	runner.state = Creature.State.FLEE
	runner.speed = runner.def.run_speed
	for c in made:
		check(absf(c.position.y - w.shape.height_at(c.position.x, c.position.z)) < 0.5, "%s stands on the ground" % c.def.id)
	var mid := at + Vector3(x * 0.5, 0.0, 0.0)
	var cam := camera()
	cam.global_position = _over(w, mid + Vector3(0.0, 0.0, 7.5), 1.4)
	cam.look_at(mid + Vector3(0.0, 0.6, 0.0))
	cam.sync_look()
	await wait_seconds(1.5)
	if not is_headless():
		check(w.fauna_layer.views.size() == made.size(), "All %d animals are drawn (%d)" % [made.size(), w.fauna_layer.views.size()])
	await screenshot("row")
	var hen := made[made.size() - 2].position.lerp(runner.position, 0.5)
	cam.global_position = _over(w, hen + Vector3(-0.4, 0.0, 2.0), 0.6)
	cam.look_at(hen + Vector3(0.0, 0.25, 0.0))
	cam.sync_look()
	await wait_seconds(0.4)
	await screenshot("chickens")
	cam.global_position = _over(w, made[0].position + Vector3(-1.5, 0.0, 3.5), 1.5)
	cam.look_at(made[0].position + Vector3(0.5, 0.9, 0.0))
	cam.sync_look()
	await wait_seconds(0.4)
	await screenshot("cow")
	DebugConsole.execute("killall")
	main().set_freecam(false)
	fauna.paused = false


## `p` lifted to `up` m over the ground there.
func _over(w: World, p: Vector3, up: float) -> Vector3:
	return Vector3(p.x, w.shape.height_at(p.x, p.z) + up, p.z)


## The pens of the nearest farm.
func _pens(d: Dragon, fauna: FaunaService, w: World) -> void:
	var site := w.farm_sites().nearest(d.global_position, FarmCommands.LOOK)
	check(site != null, "There is a farm near the start")
	if site == null:
		return
	note("farm", site.describe())
	var fa := fauna.farm_animals
	var l := site.layout()
	# Stand 60 m off the gate, on the ground: the pens fill.
	var off := site.transform() * Vector3(0.0, 0.0, -site.footprint * 0.5 - 60.0)
	DebugConsole.execute("tp %f %f" % [off.x, off.z])
	check(await wait_for_landing(30.0), "The dragon lands by the farm")
	await wait_seconds(2.5)
	var full := fa.herds_of(site).total()
	check(full > 0 and fa.live_of(site.id).size() == full, "Every head is spawned (%d of %d)" % [fa.live_of(site.id).size(), full])
	note("animals", DebugConsole.execute("farm animals %s" % site.id))
	var fine := true
	for cid: int in fa.live_of(site.id):
		var c := fauna.sim.get_creature(cid)
		var inside := l.pens[c.pen].has(site.to_local(c.position), -0.3)
		if not inside or absf(c.position.y - site.base) > 0.1 or c.def.id != l.pens[c.pen].kind:
			fine = false
			note("misplaced", c.describe())
	check(fine, "Each animal stands in its own pen on the terrace")
	if not is_headless():
		await wait_seconds(0.5)
		var drawn := 0
		for cid: int in fa.live_of(site.id):
			if w.fauna_layer.views.has(cid):
				drawn += 1
		check(drawn == full, "All are drawn (%d)" % drawn)
		var cam := camera()
		cam.global_position = site.transform() * Vector3(0.0, 14.0, -site.footprint * 0.5 - 12.0)
		cam.look_at(site.centre)
		cam.sync_look()
		await wait_seconds(0.6)
		await screenshot("pens")
		main().set_freecam(false)
	# The dragon lands in the yard beside the cow pen's gate.
	var cows := l.pen_of(&"cow")
	if cows != null:
		var by_gate := cows.gate + (cows.gate - Vector3(cows.rect.get_center().x, 0.0, cows.rect.get_center().y)).normalized() * 2.5
		var at := PenBrain.world_spot(site, by_gate)
		main().session.teleport_local(at + Vector3(0.0, 3.0, 0.0))
		check(await wait_for_landing(20.0), "The dragon lands in the yard by the cow pen")
		await wait_seconds(4.0)
		var far := PenBrain.far_spots(site, cows, d.global_position)[0]
		var ran := 0
		var n := 0
		for cid: int in fa.live_of(site.id):
			var c := fauna.sim.get_creature(cid)
			if c.def.id != &"cow":
				continue
			n += 1
			if PenBrain._flat(c.position, far) < PenBrain._flat(c.position, d.global_position) and cows.has(site.to_local(c.position), -0.3):
				ran += 1
		check(n > 0 and ran == n, "The cows ran to the far side of their pen (%d of %d)" % [ran, n])
		if not is_headless():
			var cam := camera()
			cam.global_position = d.global_position + Vector3(0.0, 9.0, 0.0) + (d.global_position - PenBrain.world_spot(site, Vector3(cows.rect.get_center().x, 0.0, cows.rect.get_center().y))).normalized() * 8.0
			cam.look_at(PenBrain.world_spot(site, Vector3(cows.rect.get_center().x, 0.0, cows.rect.get_center().y)))
			cam.sync_look()
			await wait_seconds(0.4)
			await screenshot("cows_shy")
			main().set_freecam(false)
	# Chickens scatter when the dragon is by their coop.
	var coop := l.pen_of(&"chicken")
	if coop != null:
		var by := coop.gate + (coop.gate - Vector3(coop.rect.get_center().x, 0.0, coop.rect.get_center().y)).normalized() * 2.5
		main().session.teleport_local(PenBrain.world_spot(site, by) + Vector3(0.0, 3.0, 0.0))
		check(await wait_for_landing(20.0), "The dragon lands by the coop")
		var goals := {}
		for i in 30:
			await wait_seconds(0.1)
			for cid: int in fa.live_of(site.id):
				var c := fauna.sim.get_creature(cid)
				if c != null and c.def.id == &"chicken" and c.state == Creature.State.FLEE:
					goals[c.goal] = true
		check(goals.size() >= 3, "The chickens scatter about the coop (%d spots)" % goals.size())
	# Break the pig pen's gate: the pigs run off wild.
	var pigs := l.pen_of(&"pig")
	if pigs != null:
		var before := fa.herds_of(site).count(&"pig")
		# Wild animals live in active spawner cells (as in play, round a player).
		DebugConsole.execute("fauna on")
		await wait_seconds(1.5)
		note("break", DebugConsole.execute("farm fence break %d %s" % [l.pens.find(pigs), site.id]))
		await wait_seconds(3.0)
		var wild := 0
		for c: Creature in fauna.sim.creatures.values():
			if c.def.id == &"pig" and c.farm == &"":
				wild += 1
		check(before > 0 and fa.herds_of(site).count(&"pig") == 0 and wild == before, "The pigs ran off wild (%d of %d)" % [wild, before])
		note("after", DebugConsole.execute("farm animals %s" % site.id))
		DebugConsole.execute("fauna off")


## Milk the fort farm's cows dry; six in-game hours later each has half a
## milking again.
func _produce(fauna: FaunaService, w: World) -> void:
	var site := w.farm_sites().nearest(dragon().global_position, FarmCommands.LOOK)
	var l := site.layout()
	var cows := l.pens.find(l.pen_of(&"cow"))
	if cows < 0:
		return
	var h := fauna.farm_animals.herds_of(site)
	var heads := h.count(&"cow")
	note("produce_before", DebugConsole.execute("farm produce %s" % site.id))
	var said := DebugConsole.execute("farm take %d 99 %s" % [cows, site.id])
	note("take", said)
	check(said.begins_with("Took %d milk" % heads), "The full cows are milked: one milking a head (%s)" % said)
	var hour := w.clock.hour()
	DebugConsole.execute("time %f" % fposmod(hour + 6.0, 24.0))
	var now := ProduceRules.hours_of(w.clock)
	check(absf(h.stock(&"cow", now) - heads * 0.5) < 0.05, "Six hours on, half a milking a head (%.2f)" % h.stock(&"cow", now))
	note("produce_after", DebugConsole.execute("farm produce %s" % site.id))


## An adult grabs a cow and carries it off; then away and back.
func _carry_and_return(d: Dragon, fauna: FaunaService, w: World) -> void:
	var site := w.farm_sites().nearest(d.global_position, FarmCommands.LOOK)
	var fa := fauna.farm_animals
	var l := site.layout()
	var cows := l.pen_of(&"cow")
	if cows == null:
		return
	DebugConsole.execute("grow adult")
	var by_gate := cows.gate + (cows.gate - Vector3(cows.rect.get_center().x, 0.0, cows.rect.get_center().y)).normalized() * 4.0
	main().session.teleport_local(PenBrain.world_spot(site, by_gate) + Vector3(0.0, 3.0, 0.0))
	check(await wait_for_landing(20.0), "The adult lands by the cow pen")
	await wait_seconds(1.0)
	var cow: Creature = null
	for cid: int in fa.live_of(site.id):
		var c := fauna.sim.get_creature(cid)
		if c != null and c.def.id == &"cow":
			cow = c
			break
	check(cow != null, "A cow is about")
	if cow == null:
		return
	var heads := fa.herds_of(site).count(&"cow")
	# Over the fence into its jaws (as the hunt scenario puts prey at the mouth).
	cow.position = d.mouth()
	d.input.bite = false
	await wait_physics_frames(1)
	d.input.bite = true
	await wait_physics_frames(4)
	var player: NetPlayer = main().session.players[multiplayer.get_unique_id()]
	note("bite_cow", player.last_bite)
	check(player.last_bite.contains("cow") and (cow.state == Creature.State.HELD or not cow.is_alive()), "The cow is in the jaws (%s)" % player.last_bite)
	d.input.flap = true
	await wait_seconds(3.0)
	d.input.flap = false
	check(d.global_position.y > site.base + 4.0, "The dragon flies off with it (%.1f m over the yard)" % (d.global_position.y - site.base))
	await wait_seconds(3.0)
	var carried := w.items.carried_by(d.net_id)
	check(carried != null and carried.fauna == &"cow" and carried.def.id == &"beef", "It carries the cow's carcass: beef")
	check(fa.herds_of(site).count(&"cow") == heads - 1, "The cow is struck off its pen (%d of %d left)" % [fa.herds_of(site).count(&"cow"), heads])
	d.input.bite = false
	# Away 2 km and back: folded, then the same counts again.
	var left := fa.herds_of(site).total()
	var away := site.centre + Vector3(2000.0, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [away.x, away.z])
	await wait_seconds(3.0)
	check(fa.live_of(site.id).is_empty(), "Far away, the farm's animals are folded away")
	var off := site.transform() * Vector3(0.0, 0.0, -site.footprint * 0.5 - 60.0)
	DebugConsole.execute("tp %f %f" % [off.x, off.z])
	check(await wait_for_landing(30.0), "Back by the farm")
	await wait_seconds(2.5)
	check(fa.herds_of(site).total() == left and fa.live_of(site.id).size() == left, "Back: %d animals, as many as were left (%d)" % [fa.live_of(site.id).size(), left])
	check(fa.herds_of(site).count(&"pig") == 0, "The pigs that ran off stay gone")
	note("save", JSON.stringify(fa.to_save()))
