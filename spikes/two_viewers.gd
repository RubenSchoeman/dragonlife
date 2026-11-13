extends Scenario
## Spike (Phase 5): does VoxelLodTerrain load full detail round each of two
## viewers far apart? Run: tools/run_scenario.sh spikes/two_viewers --server=24601 [--gap=200]

func timeout_seconds() -> float:
	return 120.0

func run() -> void:
	var w := world()
	var gap := float(Cmdline.user_args().get("gap", "200"))
	var a := Node3D.new()
	var b := Node3D.new()
	main().add_child(a)
	main().add_child(b)
	var pa := Vector3(0, w.shape.height_at(0, 0), 0)
	var pb := Vector3(gap, w.shape.height_at(gap, 0), 0)
	a.global_position = pa
	b.global_position = pb
	for n in [a, b]:
		var v := w.add_viewer(n, true)
		v.view_distance = 300
		v.requires_visuals = false
	note("extent", w.terrain.get_data_block_region_extent())
	var la := await wait_for_area(pa, 3.0, 15.0)
	var lb := await wait_for_area(pb, 3.0, 15.0)
	var mid := (pa + pb) * 0.5
	mid.y = w.shape.height_at(mid.x, mid.z)
	note("loaded", {"a": la, "b": lb, "mid": w.is_area_loaded(mid, 3.0)})
	var row := ""
	for i in range(-8, int(gap / 16.0) + 9):
		var q := Vector3(i * 16.0 + 8.0, 0.0, 8.0)
		q.y = w.shape.height_at(q.x, q.z)
		row += "#" if w.is_area_loaded(q, 1.0) else "."
	note("row", row)
	check(la and lb, "both viewers should have full detail round them")
