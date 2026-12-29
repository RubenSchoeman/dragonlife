extends Scenario
## Phase 30b: one tree of every kind (the nearest of each, from the seed).
## The dragon is put over each crown floor and lands on it: every kind's
## grid is made, the floor holds and is where the shape says. With a
## renderer: a picture of each kind from the side and of its crown.
## Pick kinds: tools/screenshot.sh tree_kinds -- --kinds=baobab,banyan
## See docs/design/ancient_trees.md, "Phase 30b".
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := ["visual"]

## Cells searched outward from the start for each kind.
const SEARCH := 40


func timeout_seconds() -> float:
	return 900.0


func run() -> void:
	var w := world()
	var d := dragon()
	DebugConsole.execute("grow adult")
	var want := {}
	var only := String(Cmdline.user_args().get("kinds", ""))
	for def: AncientTreeDef in ContentRegistry.all("ancient_trees"):
		if only == "" or def.id in only.split(","):
			want[def.id] = null
	var found := _find(w.ancient_trees(), d.global_position, want)
	for id: StringName in want:
		check(found.has(id), "A %s near enough to visit" % id)
	for id: StringName in found:
		await _visit(w, d, found[id])


## The nearest site of each wanted kind, searching cells outward.
func _find(sites: AncientTreeSites, from: Vector3, want: Dictionary) -> Dictionary:
	var out := {}
	var start := AncientTreeSites.cell_of(from.x, from.z)
	for ring in SEARCH:
		for cx in range(-ring, ring + 1):
			for cz in range(-ring, ring + 1):
				if maxi(absi(cx), absi(cz)) != ring:
					continue
				var s := sites.site_of(start + Vector2i(cx, cz))
				if s != null and want.has(s.def.id) and not out.has(s.def.id):
					out[s.def.id] = s
		if out.size() == want.size():
			break
	return out


func _visit(w: World, d: Dragon, site: AncientTreeSite) -> void:
	var t0 := game_msec()
	DebugConsole.execute("tptree %s crown" % site.id)
	while not w.tree_layer.is_in(site.id) and game_msec() - t0 < 120000:
		await wait_frames(10)
	# Once the tree is in the voxels and meshed, onto the crown again.
	await wait_for_area(site.crown_point(), 4.0, 60.0)
	DebugConsole.execute("tptree %s crown" % site.id)
	await wait_frames(5)
	var landed := await wait_for_landing(40.0)
	var crown := site.crown_point()
	note(String(site.def.id), {"site": String(site.id), "in_ms": game_msec() - t0, "floor": crown.y - site.foot.y,
		"dragon_over_floor": d.global_position.y - crown.y, "reach": site.shape.reach, "top": site.shape.bounds.end.y})
	check(w.tree_layer.is_in(site.id), "%s: in the voxels" % site.def.id)
	check(landed and absf(d.global_position.y - crown.y) < 2.5,
			"%s: the dragon stands on the crown floor (%.1f over it)" % [site.def.id, d.global_position.y - crown.y])
	check(site.in_crown(d.global_position), "%s: in its crown" % site.def.id)
	if is_headless():
		return
	var cam := camera()
	var mid := site.to_world(Vector3(0, site.shape.bounds.end.y * 0.5, 0))
	var back := site.shape.reach * 1.6 + 120.0
	cam.global_position = site.to_world(Vector3(-back * 0.8, site.shape.bounds.end.y * 0.4, -back * 0.6))
	cam.aim_at(mid)
	await wait_seconds(4.0)
	await screenshot("%s_side" % site.def.id)
	cam.global_position = site.to_world(Vector3(-site.def.floor_radius - 30.0, site.shape.crown_floor() + 35.0, -20.0))
	cam.aim_at(crown)
	await wait_seconds(2.0)
	await screenshot("%s_crown" % site.def.id)
	# Frame time circling the tree, uncapped (as `flythrough`).
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var times: Array[float] = []
	var ring := site.shape.reach + 60.0
	for i in 300:
		var a := i / 300.0 * TAU
		cam.global_position = site.to_world(Vector3(cos(a) * ring, site.shape.crown_floor(), sin(a) * ring))
		cam.aim_at(mid)
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		times.append((Time.get_ticks_usec() - f0) / 1000.0)
	times.sort()
	Engine.max_fps = 60
	note("frame_ms_" + String(site.def.id), {"median": times[150], "p95": times[285], "max": times[-1]})
	dragon()  # the view (and the terrain round it) back to the dragon
