extends AbilityScenario
## Forest fog (docs/design/forest_fog.md) on the test level, which has no
## woods: the console lays the fog everywhere. A wing gust in it blows a gap
## that opens, holds and closes again; without fog a gust leaves nothing.
## With a renderer the pictures are measured too: the ground in the gap is
## clearer than before the gust. Screenshots `before`, `gap`, `closed`.
const TAGS := ["visual"]

const TEST_LEVEL := true


func timeout_seconds() -> float:
	return 90.0


func run() -> void:
	var d := dragon()
	check(await wait_for_landing(60.0), "The dragon lands after spawning")
	var fog := world().forest_fog
	if fog == null:
		check(is_headless(), "A world with a renderer has fog")
		return
	DebugConsole.execute("timescale 0")
	DebugConsole.execute("weather clear now")
	DebugConsole.execute("time 23")
	await _gust(d)
	check(fog.open_gusts() == 0, "Without fog a gust leaves no gap")
	DebugConsole.execute("fog everywhere")
	await wait_seconds(5.5)  # the gust's cooldown
	check(fog.visible, "The fog is drawn (%s)" % fog.stats())
	var foggy := await _ahead_light("before")
	var made := fog.gusts_made
	await _gust(d)
	check(fog.gusts_made == made + 1 and fog.open_gusts() == 1, "A gust in the fog blows one gap")
	await wait_seconds(FogRules.GUST_OPEN + 0.3)
	var gap := await _ahead_light("gap")
	await wait_seconds(FogRules.gust_seconds())
	check(fog.open_gusts() == 0, "The gap closes again")
	var closed := await _ahead_light("closed")
	note("light", {"before": foggy, "gap": gap, "closed": closed})
	check(gap < foggy * 0.75, "The dark ground shows through the gap (light %.3f, in fog %.3f)" % [gap, foggy])
	check(absf(closed - foggy) < foggy * 0.15, "and is hidden again after (%.3f)" % closed)
	DebugConsole.execute("fog auto")
	await wait_seconds(1.0 / ForestFog.GLIDE + 1.0)
	check(not fog.visible, "Handed back, a dry night has no fog (%s)" % fog.stats())


## Takes the screenshot; how light the picture is just over the dragon's
## head, where the fog ahead of it is (0..1; fog is lighter than the night).
func _ahead_light(label: String) -> float:
	var path := await screenshot(label)
	var img := Image.load_from_file(path)
	var sum := 0.0
	var n := 0
	for y in range(int(img.get_height() * 0.44), int(img.get_height() * 0.49)):
		for x in range(int(img.get_width() * 0.44), int(img.get_width() * 0.56)):
			sum += img.get_pixel(x, y).get_luminance()
			n += 1
	return snappedf(sum / n, 0.001)


## Presses the gust and waits for the downstroke.
func _gust(d: Dragon) -> void:
	d.input.gust = true
	await wait_physics_frames(3)
	d.input.gust = false
	await wait_seconds(AttackPose.GUST_CONTACT + 0.1)
