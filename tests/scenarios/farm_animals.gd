extends Scenario
## Phase 25: farm animals. Task 1: the look — a cow, pig, sheep, goat and
## two chickens (one running, wings flapping) side by side on open ground;
## screenshots with the renderer. See docs/design/farms.md, "Phase 25".

const ROW: Array[StringName] = [&"cow", &"pig", &"sheep", &"goat", &"chicken", &"chicken"]


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var d := dragon()
	var session := main().session
	var fauna := session.fauna
	var w := world()
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	DebugConsole.execute("fauna off")
	DebugConsole.execute("killall")
	await _look(d, fauna, w)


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
