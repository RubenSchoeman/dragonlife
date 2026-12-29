extends Scenario
## Owner request 2026-12-29 (feature/cave-test-level): a test level that is
## only a cave system, made from a number, to try the growth stages in caves
## (docs/design/cave_level.md). The adult spawns on the hub's floor, deep
## enough to count as a cave; it walks along a narrow tunnel; as a hatchling
## it walks a crawl tunnel an adult cannot fit. Screenshots (with a display):
## `hub`, `grand`, `crawl`.
const TAGS := ["smoke"]

const CAVE_LEVEL := 1
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const START_STAGE := &"adult"


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var shape := world().shape as CaveLevelShape
	check(shape != null, "The world is a cave level")
	if shape == null:
		return
	check(shape.layout.level == CAVE_LEVEL, "It is level %d" % CAVE_LEVEL)
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var hub_floor := float(shape.layout.find("hub")["floor"])
	check(absf(d.global_position.y - hub_floor) < 1.5,
			"It stands on the hub's floor (%.2f m, floor %.2f)" % [d.global_position.y, hub_floor])
	var sense := world().cave_sense
	sense.measure(d.global_position + Vector3.UP * 1.0)
	note("hub_sense", sense.describe())
	check(sense.target > 0.5, "The hub counts as a cave (%s)" % sense.describe())
	if not is_headless():
		await _shot("hub", shape.place_of("hub") + Vector3(18.0, 6.0, 18.0), shape.place_of("hub") + Vector3.UP * 3.0)
		var grand: Dictionary = shape.layout.tunnels_of(&"grand")[0]
		await _shot("grand", (grand["a"] as Vector3) + Vector3.UP * 2.0, grand["b"])
		d = dragon()

	# --- An adult walks a narrow tunnel ---------------------------------------
	var narrow: Dictionary = shape.layout.tunnels_of(&"narrow")[0]
	check(await _walks(narrow, 3.0), "An adult walks along %s" % narrow["name"])

	# --- A hatchling walks a crawl tunnel -------------------------------------
	note("grow", DebugConsole.execute("grow hatchling"))
	d = dragon()
	check(d.stage.id == &"hatchling", "Now a hatchling")
	var crawl: Dictionary = shape.layout.tunnels_of(&"crawl")[0]
	var cap := d._capsule()
	check(cap.y * 2.0 < float(crawl["radius"]) * 1.6 * (1.0 - CaveLevelLayout.WOBBLE),
			"A hatchling (%.2f m) fits the crawl tunnel" % (cap.y * 2.0))
	check(await _walks(crawl, 1.5), "A hatchling walks along %s" % crawl["name"])
	if not is_headless():
		var dir := ((crawl["b"] as Vector3) - (crawl["a"] as Vector3)).normalized()
		await _shot("crawl", d.global_position - dir * 4.0 + Vector3.UP * 0.6, d.global_position + Vector3.UP * 0.4)


## Puts the dragon in the middle of `tunnel` facing toward its far end and
## walks it there for 3 s; true if it went at least `metres` along it.
func _walks(tunnel: Dictionary, metres: float) -> bool:
	var d := dragon()
	var a: Vector3 = tunnel["a"]
	var b: Vector3 = tunnel["b"]
	var dir := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var start := (world().shape as CaveLevelShape).place_of(tunnel["name"]) + Vector3.UP * 0.3
	await wait_for_area(start, 16.0, 30.0)
	var yaw := atan2(-dir.x, -dir.z)
	d.teleport(start, yaw)
	if not await wait_for_landing(10.0):
		note(tunnel["name"] + "_landed", false)
		return false
	d.input.look_yaw = yaw
	d.input.move = Vector2(0.0, 1.0)
	await wait_seconds(3.0)
	d.input.move = Vector2.ZERO
	var moved := (d.global_position - start).dot(dir)
	note(tunnel["name"] + "_moved", moved)
	return moved > metres


func _shot(label: String, from: Vector3, look: Vector3) -> void:
	var cam := camera()
	cam.global_position = from
	cam.look_at(look)
	await wait_frames(40)
	await screenshot(label)
