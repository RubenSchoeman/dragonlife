extends Scenario
## Phase 23: farms in the world. The nearest farm is found from the seed;
## `tpfarm` puts the dragon in its yard, on the barn's roof and on a field,
## where it stands on what is there; no plants grow on the yard, its ramp or
## its plots; the farm is drawn (with a renderer) and freed again far away.
## See docs/design/farms.md.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 180.0


func run() -> void:
	var w := world()
	var d := dragon()
	var listed := DebugConsole.execute("farms")
	note("farms", listed)
	var site := w.farm_sites().nearest(d.global_position, FarmCommands.LOOK)
	check(site != null, "A farm within %.0f m" % FarmCommands.LOOK)
	if site == null:
		return
	check(listed.contains(String(site.id)), "`farms` lists the nearest farm")
	note("site", site.describe())
	var castle := w.castle_sites().by_id(site.castle_id)
	check(castle != null and CastleSites.flat(castle.centre, site.centre) <= FarmSites.FAR + 0.1, "It lies within %.0f m of its castle" % FarmSites.FAR)

	# In the yard, on the terrace.
	DebugConsole.execute("tpfarm %s yard" % site.id)
	check(await wait_for_landing(20.0), "Lands in the yard")
	note("yard_y", d.global_position.y)
	check(absf(d.global_position.y - site.base) < 1.0, "Stands on the terrace (%.2f, top %.2f)" % [d.global_position.y, site.base])
	check(site.covers(d.global_position.x, d.global_position.z), "Inside the yard")
	var view := w.farm_layer.view_of(site.id)
	check(view != null, "The farm is in the scene")
	check(view != null and view.is_drawn() != is_headless(), "Drawn only with a renderer")
	var info := DebugConsole.execute("farm info")
	note("info", info)
	check(info.contains(String(site.id)) and info.contains("solid"), "`farm info` describes it, solid")

	# On the barn's roof.
	DebugConsole.execute("tpfarm barn")
	await wait_seconds(0.5)
	check(await wait_for_landing(20.0), "Lands on the barn")
	var barn := site.layout().barn
	var eaves := site.base + barn.top()
	note("barn_y", d.global_position.y)
	check(d.global_position.y > eaves - 0.5, "Stands on the barn's roof (%.2f, eaves %.2f)" % [d.global_position.y, eaves])

	# On a field: the ground there.
	var plots := w.farm_sites().plots_of(site)
	check(not plots.is_empty(), "It has field plots (%d)" % plots.size())
	if not plots.is_empty():
		DebugConsole.execute("tpfarm field")
		await wait_seconds(0.5)
		check(await wait_for_landing(20.0), "Lands on a field")
		var ground := w.shape.height_at(d.global_position.x, d.global_position.z)
		note("field_y", d.global_position.y)
		check(absf(d.global_position.y - ground) < 1.5, "Stands on the ground of the field (%.2f, ground %.2f)" % [d.global_position.y, ground])

	# No plants on the yard, the ramp or a plot.
	var on := 0
	var near := 0
	var cells := {}
	for gx in range(-2, 3):
		for gz in range(-2, 3):
			var p := site.transform() * Vector3(gx * 24.0, 0.0, gz * 24.0)
			cells[FloraScatter.cell_of(p.x, p.z)] = p
	for cell: Vector2i in cells:
		var p: Vector3 = cells[cell]
		var plants := w.flora_in_cell_at(p.x, p.z)
		for id: StringName in plants:
			var arr: PackedFloat32Array = plants[id]
			for i in range(0, arr.size(), FloraScatter.STRIDE):
				var local := Vector2(arr[i] - site.centre.x, arr[i + 2] - site.centre.z).rotated(-site.yaw)
				var bad := site.covers(arr[i], arr[i + 2]) or site.on_ramp(local)
				for plot in plots:
					bad = bad or (absf(local.x - plot.local.x) <= plot.size * 0.5 and absf(local.y - plot.local.z) <= plot.size * 0.5)
				if bad:
					on += 1
				elif site.covers(arr[i], arr[i + 2], 60.0):
					near += 1
	note("plants_round", near)
	check(on == 0, "No plants on the yard, ramp or fields (%d)" % on)

	if not is_headless():
		var cam := camera()
		for i in 3:
			var dir := Vector3(cos(i * 2.1 - site.yaw), 0.0, sin(i * 2.1 - site.yaw))
			cam.global_position = site.centre + dir * (50.0 + 30.0 * i) + Vector3.UP * (16.0 + 22.0 * i)
			cam.aim_at(site.centre)
			await wait_seconds(4.0)
		cam.global_position = site.centre + Vector3(0.0, 2000.0, 0.0)
		d = dragon()

	# Far away it is freed.
	var far := site.centre + Vector3(9000.0, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [far.x, far.z])
	# The layer pins a view for PIN seconds of the wall clock (a client's
	# teleport round trip), which fast game time outruns: wait in real time.
	var until := Time.get_ticks_msec() + int((FarmLayer.PIN + 2.0) * 1000.0)
	while w.farm_layer.view_of(site.id) != null and Time.get_ticks_msec() < until:
		await get_tree().physics_frame
	check(w.farm_layer.view_of(site.id) == null, "Freed far away")
	note("views_far", w.farm_layer.view_count())
