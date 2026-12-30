extends Scenario
## Phase 15: castles in the world. The nearest castle is found from the
## seed; `tpcastle` puts the dragon on a wall and in the courtyard, where it
## stands on the stone; no plants grow on the footprint; the castle is drawn
## (with a renderer) and freed again far away. See docs/design/castles.md.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := []


func timeout_seconds() -> float:
	return 150.0


func run() -> void:
	var w := world()
	var d := dragon()
	var listed := DebugConsole.execute("castles")
	note("castles", listed)
	var site := w.castle_sites().nearest(d.global_position, CastleCommands.LOOK)
	check(site != null, "A castle within %.0f m" % CastleCommands.LOOK)
	if site == null:
		return
	check(listed.contains(String(site.id)), "`castles` lists the nearest castle")
	note("site", site.describe())

	# On a wall.
	DebugConsole.execute("tpcastle %s wall" % site.id)
	var wall_top := (site.transform() * site.layout().wall_walk[0]).y
	check(await wait_for_landing(20.0), "Lands on the wall")
	note("wall_y", d.global_position.y)
	check(absf(d.global_position.y - wall_top) < 1.0, "Stands on the wall top (%.2f, wall %.2f)" % [d.global_position.y, wall_top])
	var view := w.castle_layer.view_of(site.id)
	check(view != null, "The castle is in the scene")
	check(view != null and view.is_drawn() != is_headless(), "Drawn only with a renderer")

	var info := DebugConsole.execute("castle info")
	note("info", info)
	check(info.contains(String(site.id)) and info.contains("solid"), "`castle info` describes it, solid")

	# In the courtyard.
	DebugConsole.execute("tpcastle yard")
	await wait_seconds(0.5)
	check(await wait_for_landing(20.0), "Lands in the courtyard")
	note("yard_y", d.global_position.y)
	check(absf(d.global_position.y - site.base) < 1.0, "Stands on the plinth (%.2f, top %.2f)" % [d.global_position.y, site.base])
	check(site.covers(d.global_position.x, d.global_position.z), "Inside the walls")

	# No plants on the footprint.
	var half := site.footprint * 0.5
	var on := 0
	var near := 0
	for gx in range(-1, 2):
		for gz in range(-1, 2):
			var p := site.transform() * Vector3(gx * half, 0.0, gz * half)
			var plants := w.flora_in_cell_at(p.x, p.z)
			for id: StringName in plants:
				var arr: PackedFloat32Array = plants[id]
				for i in range(0, arr.size(), FloraScatter.STRIDE):
					if site.covers(arr[i], arr[i + 2], FloraScatter.CASTLE_MARGIN):
						on += 1
					elif site.covers(arr[i], arr[i + 2], 30.0):
						near += 1
	note("plants_round", near)
	check(on == 0, "No plants on the castle (%d)" % on)

	if not is_headless():
		var cam := camera()
		for i in 3:
			var dir := Vector3(cos(i * 2.1), 0.0, sin(i * 2.1))
			cam.global_position = site.centre + dir * (70.0 + 40.0 * i) + Vector3.UP * (18.0 + 25.0 * i)
			cam.aim_at(site.centre + Vector3.UP * 6.0)
			await wait_seconds(4.0)
		cam.global_position = site.centre + Vector3(0.0, 2000.0, 0.0)
		d = dragon()

	# Far away it is freed.
	var far := site.centre + Vector3(9000.0, 0.0, 0.0)
	DebugConsole.execute("tp %f %f" % [far.x, far.z])
	# The layer pins a view for PIN seconds of the wall clock (a client's
	# teleport round trip), which fast game time outruns: wait in real time.
	var until := Time.get_ticks_msec() + int((CastleLayer.PIN + 2.0) * 1000.0)
	while w.castle_layer.view_of(site.id) != null and Time.get_ticks_msec() < until:
		await get_tree().physics_frame
	check(w.castle_layer.view_of(site.id) == null, "Freed far away")
	note("views_far", w.castle_layer.view_count())
