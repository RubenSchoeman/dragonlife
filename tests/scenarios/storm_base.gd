extends Scenario
## Owner request 2026-12-30: the storm's base at least 4 times thicker and
## more menacing, under the columns that rise out of it. On the test level a
## storm stands over the player: its base's clouds are thick, half way up it
## is cloud nearly everywhere, under it the air is clear. With a renderer,
## screenshots from the ground: `front` (the whole storm coming), `near` (the
## front overhead), `under`, and `side` from the height of the base.
const TAGS := ["visual"]

const TEST_LEVEL := true
## The base before the change was 180 m thick on average (120 to 240 m).
const OLD_THICKNESS := 180.0


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	DebugConsole.execute("time 13")
	DebugConsole.execute("clouds cover 0")
	DebugConsole.execute("creative on")  # its bolts would kill the dragon
	var w := world()
	var s := w.storm
	var home := dragon().global_position
	var flat := Vector2(home.x, home.z)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	s.begin_at(s.def if s.def != null else ContentRegistry.get_def("storms", &"thunderstorm"), flat, w.clock.seconds, rng, 0.5)
	await wait_seconds(1.0)

	# The base's own clouds, measured.
	var specs := StormClouds.specs(s)
	var total := 0.0
	var n := 0
	for spec in specs:
		CloudShape.fill(spec)
		if spec.def.id == s.def.shelf:
			total += spec.top() - spec.center.y
			n += 1
	var thick := total / maxf(n, 1)
	note("base_thickness_m", thick)
	check(thick >= OLD_THICKNESS * 4.0, "The base is 4 times thicker (%.0f m)" % thick)
	var deep := 0
	var below := 0
	for i in 40:
		deep += 1 if _in_cloud(specs, Vector3(i * 50.0, 800.0, 0.0)) else 0
		below += 1 if _in_cloud(specs, Vector3(i * 50.0, 150.0, 0.0)) else 0
	check(deep > 25, "Half way up the base it is cloud nearly everywhere (%d of 40)" % deep)
	check(below == 0, "Clear air under it")
	if is_headless():
		return

	var cl := w.cloud_layer  # none without a renderer
	var deadline := Time.get_ticks_msec() + 20000
	while cl.storm_waiting() > 0 and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	note("stats", cl.stats())
	var cam := camera()
	await _shoot(cam, s, w, "front", Vector3(6300.0, 60.0, 300.0), Vector3(2500.0, 1100.0, 0.0))
	await _shoot(cam, s, w, "near", Vector3(4300.0, 60.0, 0.0), Vector3(2500.0, 900.0, 300.0))
	await _shoot(cam, s, w, "side", Vector3(5600.0, 900.0, 2500.0), Vector3(2500.0, 1100.0, 0.0))
	await _shoot(cam, s, w, "under", Vector3(1500.0, 60.0, 0.0), Vector3(3500.0, 450.0, 400.0))


## Whether storm-space point `p` is inside one of the filled clouds.
func _in_cloud(specs: Array[CloudSpec], p: Vector3) -> bool:
	for spec in specs:
		if spec.inside(p) > 0.0:
			return true
	return false


## A screenshot from `from` towards `to`, both in storm space (x to its front).
func _shoot(cam: Node3D, s: StormState, w: World, label: String, from: Vector3, to: Vector3) -> void:
	cam.position = s.to_world(from, w.clock.seconds)
	cam.call(&"aim_at", s.to_world(to, w.clock.seconds))
	await wait_seconds(3.0)
	await screenshot(label)
