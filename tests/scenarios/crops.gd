extends Scenario
## Phase 26: crops and farmers at the fort's farm (seed 1). Part 1 (task
## 2): the farm's plots are drawn as plants by their stage. See
## docs/design/farms.md, "Phase 26".


func timeout_seconds() -> float:
	return 240.0


func wants_farms() -> bool:
	return true


func run() -> void:
	var w := world()
	var d := dragon()
	var site := w.farm_sites().nearest(d.global_position, FarmCommands.LOOK)
	check(site != null, "A farm near the start")
	if site == null:
		return
	note("site", site.describe())
	var fw := main().session.fauna.farm_work
	var work := fw.work_of(site)
	check(work.plots.size() == site.plots.size() and work.plots.size() > 0, "Its plots have states (%d)" % work.plots.size())
	note("fields_start", work.describe())

	# Part 1: every stage drawn, one crop each.
	var crops := [&"wheat", &"cabbage", &"carrot", &"barley", &"turnip"]
	var now := ProduceRules.hours_of(w.clock)
	for i in work.plots.size():
		work.set_plot(i, i % (FieldRules.RIPE + 1), crops[i % crops.size()], now)
	DebugConsole.execute("tpfarm %s gate" % site.id)
	check(await wait_for_landing(20.0), "Lands by the gate")
	await wait_seconds(1.0)
	var view := w.farm_layer.view_of(site.id)
	if not is_headless():
		check(view != null and view.fields != null, "The fields are drawn")
		if view != null and view.fields != null:
			note("field_layers", view.fields.layer_count())
			check(view.fields.layer_count() >= 4, "A layer per crop and stage (%d)" % view.fields.layer_count())
			check(view.fields.shown_key == work.look_key(), "They show the farm's plots")
		var cam := camera()
		var mid := Vector3.ZERO
		for p in site.plots:
			mid += p.centre
		mid /= site.plots.size()
		for i in 2:
			var dir := (mid - site.centre).normalized().rotated(Vector3.UP, 0.6 * (i * 2 - 1))
			cam.global_position = mid + dir * (14.0 + 10.0 * i) + Vector3.UP * (7.0 + 8.0 * i)
			cam.aim_at(mid)
			await wait_seconds(3.0)
			await screenshot("fields%d" % i)
	else:
		check(view == null or view.fields == null, "Not drawn headless")
