extends Scenario
## Spike: do edits survive the area unloading and loading again, with and
## without a stream on the terrain?

func timeout_seconds() -> float:
	return 120.0

func run() -> void:
	var mode: String = Cmdline.user_args().get("stream", "none")
	var w := world()
	if mode == "memory":
		w.terrain.stream = VoxelStreamMemory.new()
	var cam := camera()
	var p := w.shape.find_land(Vector2(300, 300))
	cam.global_position = Vector3(p.x, 100, p.y)
	var h := await wait_for_ground(p.x, p.y)
	check(not is_nan(h), "ground")
	var c := Vector3(p.x, h, p.y)
	check(await wait_for_area(c, 8.0), "area")
	var t := w.voxel_tool()
	t.mode = VoxelTool.MODE_REMOVE
	var probe := c - Vector3(0, 2, 0)
	var before := w.voxel_sdf(probe)
	var t0 := Time.get_ticks_usec()
	for i in 1000:
		t.do_sphere(c + Vector3(randf_range(-30,30), randf_range(-6,0), randf_range(-30,30)), 1.5)
	note("usec_per_op", (Time.get_ticks_usec() - t0) / 1000.0)
	t.do_sphere(c, 4.0)
	var after := w.voxel_sdf(probe)
	note("before", before); note("after", after)
	cam.global_position = c + Vector3(6000, 300, 0)
	await wait_seconds(8.0)
	note("loaded_while_away", w.is_area_loaded(c, 4.0))
	cam.global_position = c + Vector3(0, 20, 0)
	check(await wait_for_area(c, 8.0), "area again")
	var again := w.voxel_sdf(probe)
	note("again", again)
	check(again > 0.0, "edit survived (%s)" % mode)
