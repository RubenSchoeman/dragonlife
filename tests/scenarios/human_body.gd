extends Scenario
## Phase 16 task 1: humans' bodies. `human` spawns footmen and archers on
## the server, and they reach the client's fauna layer as humans; a row of
## human views stands, walks, runs, swings and lies dead; screenshots up
## close and beside an adult dragon. Phase 19: a knight (plate, great helm,
## lance) stands and thrusts. On the flat test level. See docs/design/humans.md.
const TAGS := ["visual"]

const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true

## [label, role, speed, state, health]
const ROW := [
	["stand", &"footman", 0.0, Creature.State.IDLE, 1.0],
	["walk", &"footman", 1.4, Creature.State.WANDER, 1.0],
	["swing", &"footman", 0.0, Creature.State.ATTACK, 1.0],
	["archer_run", &"archer", 6.0, Creature.State.FLEE, 1.0],
	["archer_swing", &"archer", 0.0, Creature.State.ATTACK, 1.0],
	["dead", &"footman", 0.0, Creature.State.IDLE, 0.0],
	["knight", &"knight", 0.0, Creature.State.IDLE, 1.0],
	["knight_thrust", &"knight", 0.0, Creature.State.ATTACK, 1.0],
]


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var w := world()
	var d := dragon()
	DebugConsole.execute("grow adult")
	# Dry, flat ground: the test level east of its blocks.
	DebugConsole.execute("tp 100 0")
	check(await wait_for_landing(30.0), "The dragon lands on dry ground")
	var said := DebugConsole.execute("human footman 3")
	DebugConsole.execute("human archer 2 16")
	note("spawn", said)
	var fauna := main().session.fauna
	var humans: Array[Creature] = []
	for c: Creature in fauna.sim.creatures.values():
		if c.def is HumanDef:
			humans.append(c)
	check(humans.size() == 5, "Five humans on the server (%d)" % humans.size())
	await wait_seconds(1.5)
	for c in humans:
		var ground := w.shape.height_at(c.position.x, c.position.z)
		check(c.is_alive() and absf(c.position.y - ground) < 1.0, "%s stands on the ground" % c.describe())
	if not is_headless():
		var shown := 0
		for id: int in w.fauna_layer.views:
			if (w.fauna_layer.views[id] as CreatureView).def is HumanDef:
				shown += 1
		check(shown == 5, "The client draws five humans (%d)" % shown)
	note("humans", DebugConsole.execute("humans"))
	DebugConsole.execute("killall")

	# A row of human views in every pose, 2.5 m apart, 9 m in front.
	var fwd := d.motion.forward()
	var side := fwd.cross(Vector3.UP).normalized()
	var start := d.global_position + fwd * 9.0 - side * 6.0
	var row := Node3D.new()
	row.name = "HumanRow"
	w.add_child(row)
	var views: Array[CreatureView] = []
	var now := Time.get_ticks_msec() / 1000.0
	for i in ROW.size():
		var e: Array = ROW[i]
		var view := CreatureView.new(HumanDef.by_id(e[1]), 1.0)
		row.add_child(view)
		var s := CreatureState.new()
		var p := start + side * 2.5 * i
		s.position = Vector3(p.x, w.shape.height_at(p.x, p.z), p.z)
		s.yaw = d.motion.yaw + PI + (0.6 if i % 2 == 0 else -0.6)
		s.speed = e[2]
		s.state = e[3]
		s.health = e[4]
		view.push(s, now - 0.2)
		view.push(s, now)
		views.append(view)
	await wait_seconds(0.3)
	var walk: Dictionary = views[1].pose_now()
	check(absf(walk["legs"][0]) > 0.05 or absf(walk["legs"][1]) > 0.05, "The walker's legs swing")
	var arms_seen: Array[float] = []
	for k in 8:
		arms_seen.append(views[2].pose_now()["arms"][1])
		await wait_seconds(0.15)
	note("swing_arm", arms_seen)
	check(arms_seen.max() > 1.8, "The swing raises the sword over the shoulder (max %.2f)" % arms_seen.max())
	check(views[2].pose_now()["arms"][0] > 0.3, "The shield is raised while fighting")
	check(views[5].pose_now()["lying"] > 0.9, "The dead one lies down")
	var reach_seen: Array[float] = []
	for k in 8:
		reach_seen.append(views[7].pose_now()["arms"][1])
		await wait_seconds(0.15)
	check(reach_seen.max() - reach_seen.min() > 0.3, "The knight thrusts its lance (arm %.2f..%.2f)" % [reach_seen.min(), reach_seen.max()])
	if is_headless():
		return

	var cam := camera()
	var mid := start + side * 2.5 * (ROW.size() - 1) * 0.5
	mid.y = w.shape.height_at(mid.x, mid.z)
	cam.global_position = _above_ground(mid - fwd * 6.5 - side * 0.5, 1.8)
	cam.aim_at(mid + Vector3.UP * 0.9)
	await wait_seconds(0.6)
	await screenshot("row")
	cam.global_position = _above_ground(views[2].global_position - fwd * 2.6 - side * 1.0, 1.5)
	cam.aim_at(views[2].global_position + Vector3.UP * 1.1)
	for k in 3:
		await wait_seconds(0.35)
		await screenshot("swing%d" % k)
	cam.global_position = _above_ground(views[6].global_position - fwd * 3.2 + side * 1.4, 1.6)
	cam.aim_at(views[6].global_position + Vector3.UP * 1.1)
	await wait_seconds(0.4)
	await screenshot("knight")
	var both := (d.global_position + mid) * 0.5
	note("dragon", [d.global_position, d.is_grounded()])
	cam.global_position = _above_ground(both - side * 13.0, 3.5)
	cam.aim_at(Vector3(both.x, w.shape.height_at(both.x, both.z) + 1.5, both.z))
	await wait_seconds(0.6)
	await screenshot("beside_dragon")


func _above_ground(p: Vector3, up: float) -> Vector3:
	return Vector3(p.x, world().shape.height_at(p.x, p.z) + up, p.z)

