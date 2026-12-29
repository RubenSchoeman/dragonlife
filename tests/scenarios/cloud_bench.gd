extends Scenario
## How many clouds the frame can take (feature/clouds): spawns more and more
## cumulus round the camera with `clouds spawn` and measures each step with
## `clouds bench` (clouds on, then off). Real renderer only:
## `tools/screenshot.sh cloud_bench` (screenshot cloud_bench_<n>).
const TAGS := ["visual", "world"]

const STEPS: Array[int] = [0, 50, 100, 200, 400]
const SECONDS := 4.0


func timeout_seconds() -> float:
	return 600.0


func run() -> void:
	DebugConsole.execute("timescale 0")
	DebugConsole.execute("time 12")
	DebugConsole.execute("weather fair now")
	var cam := camera()
	if is_headless():
		# No renderer, no cloud layer: the command says so.
		check(world().cloud_layer == null, "A headless world has no clouds to measure")
		check(DebugConsole.execute("clouds spawn 5").begins_with("No clouds"), "`clouds spawn` says there are none")
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var w := world()
	var cl := w.cloud_layer
	var start := cam.position
	cam.position = Vector3(start.x, maxf(w.shape.height_at(start.x, start.z), 0.0) + 120.0, start.z)
	cam.aim_at(cam.position + Vector3(100.0, 18.0, 30.0))
	await wait_seconds(3.0)
	var have := 0
	for n in STEPS:
		if n > have:
			DebugConsole.execute("clouds spawn %d cumulus 5500" % (n - have))
			have = n
		check(cl.start_bench(SECONDS), "The bench starts (%d spawned)" % n)
		var t := 0.0
		while cl.is_benching() and t < 120.0:
			await wait_frames(1)
			t += get_process_delta_time()
		check(not cl.is_benching(), "The bench ends (%d spawned)" % n)
		note("spawned_%d" % n, cl.bench_report())
		await screenshot(str(n))
	DebugConsole.execute("clouds clear")
	check(cl.extra_count() == 0, "`clouds clear` removes the spawned clouds")
