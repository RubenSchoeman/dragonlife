extends Scenario
## Phase 16 task 2: humans fight. Footmen of a castle patrol its courtyard;
## an adult dragon lands among them: one spots it and shouts, the others
## hear, they gather and strike it (it loses health); with three of the four
## dead the last one runs for the gate. See docs/design/humans.md, "Brain".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var w := world()
	var d := dragon()
	DebugConsole.execute("grow adult")
	var site := w.castle_sites().nearest(d.global_position, 6000.0)
	check(site != null, "A castle nearby")
	if site == null:
		return
	note("site", site.describe())
	var fauna := main().session.fauna
	var l := site.layout()
	var xf := site.transform()
	# Four footmen on courtyard spots, far from the gate, before the dragon comes.
	var spots := l.spots.duplicate()
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(l.gate) > b.distance_to(l.gate))
	var group := fauna.sim.new_group()
	var men: Array[Creature] = []
	for i in 4:
		var p: Vector3 = xf * (spots[i * 2] as Vector3)
		var c := fauna.spawn(HumanDef.by_id(&"footman"), 1.0, Vector3(p.x, site.base, p.z), group)
		c.castle = site.id
		men.append(c)
	DebugConsole.execute("tpcastle %s yard" % site.id)
	check(await wait_for_landing(30.0), "The dragon lands in the courtyard")
	for c in men:
		check(absf(c.position.y - site.base) < 0.6, "%s stands on the courtyard" % c.describe())
	var full := d.vitals.health.value
	var shouted := false
	var struck := false
	for i in 150:
		await wait_seconds(0.1)
		for c in men:
			if c.state == Creature.State.ALERT or c.alarm_id != 0:
				shouted = true
		if d.vitals.health.value < full - 1.0 and men.any(func(c: Creature) -> bool: return c.state == Creature.State.ATTACK):
			struck = true
			break
	note("humans", DebugConsole.execute("humans"))
	check(shouted, "The footmen spot the dragon and raise the alarm")
	check(struck, "They strike it (health %.1f of %.1f)" % [d.vitals.health.value, full])
	for c in men:
		check(c.position.y < site.base + 0.6, "%s never climbed a wall" % c.describe())
	if not is_headless():
		var cam := camera()
		var at := d.global_position
		cam.global_position = at + (xf.basis * l.gate_out) * 12.0 + Vector3(0, 5, 0)
		cam.aim_at(at + Vector3(0, 1, 0))
		await wait_frames(10)

	# Three of four killed: the last one runs.
	for c in men.slice(0, 3):
		fauna.damage(c.id, 1000.0, -d.net_id)
	await wait_seconds(1.0)
	note("last", men[3].describe())
	check(men[3].state == Creature.State.FLEE, "The last footman runs (%s)" % men[3].state_name())
	var corpses := 0
	for item: FoodItem in w.items.items.values():
		if item.fauna == &"footman":
			corpses += 1
	check(corpses == 3, "Three dead footmen lie there (%d)" % corpses)
	DebugConsole.execute("killall")
