extends Scenario
## Spike (Phase 30b): a grown, leafless ancient tree (spikes/tree_grow.gd)
## written straight into a `VoxelMeshSDF` grid (no mesh bake) and put into
## the voxels with a `VoxelModifierMesh`. Measures grow + fill time, checks
## the voxels match the grid (so the server can sample the same grid),
## lands a ray on the crown floor, times frames flying round, screenshots.
## Run: tools/run_scenario.sh spikes/tree_grow_spike [--trees=10] [--cell=1.5] [--kind=oak]
## Look: tools/screenshot.sh spikes/tree_grow_spike

const TreeGrow := preload("res://spikes/tree_grow.gd")


func timeout_seconds() -> float:
	return 400.0


func run() -> void:
	var w := world()
	var args := Cmdline.user_args()
	var trees := int(args.get("trees", "10"))
	var g := TreeGrow.new()
	g.cell = float(args.get("cell", "1.5"))
	_kind(g, args.get("kind", "oak"))
	var t0 := Time.get_ticks_usec()
	g.grow()
	var grow_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var grid := g.fill()
	note("grow", {"parts": g.parts.size(), "grow_ms": grow_ms, "fill_ms": grid.ms, "evals": grid.evals, "res": str(grid.res),
		"bytes": grid.sdf_f32.size() * 4, "bounds": str(g.bounds(4.0))})
	var data := grid.duplicate()
	data.erase("ms")
	data.erase("evals")
	var sdf := VoxelMeshSDF.new()
	sdf._set_data(data)
	check(sdf.is_baked(), "the grid is taken as a baked SDF")

	var land := w.shape.find_land(Vector2(300, 300))
	var sites: Array[Vector3] = []
	for i in trees:
		var p := land + Vector2(i % 4, i / 4) * 450.0
		sites.append(Vector3(p.x, w.shape.height_at(p.x, p.y) - 2.0, p.y))
	for s in sites:
		var m := VoxelModifierMesh.new()
		m.mesh_sdf = sdf
		m.operation = VoxelModifier.OPERATION_ADD
		m.position = s
		w.terrain.add_child(m)
	var base := sites[0]
	var eye := Node3D.new()
	main().add_child(eye)
	eye.global_position = base + Vector3(0, g.crown_height, 0)
	w.add_viewer(eye, true)
	check(await wait_for_area(eye.global_position, 4.0, 60.0), "crown area loads")
	await wait_frames(30)

	# Where the add-on puts a grid's samples: a slab (sdf = y - 10) over the tree.
	var slab_at := Vector3(eye.global_position.floor()) + Vector3(0, 60, 0)
	for conv in ["centre", "corner"]:
		var res := Vector3i(8, 20, 8)
		var arr := PackedFloat32Array()
		arr.resize(res.x * res.y * res.z)
		for i in arr.size():
			var y := i % res.y
			arr[i] = y + (0.5 if conv == "centre" else 0.0) - 10.0
		var mx := Vector3(res) if conv == "centre" else Vector3(res - Vector3i.ONE)
		var slab := VoxelMeshSDF.new()
		slab._set_data({"v": 0, "res": res, "sdf_f32": arr, "min_pos": Vector3.ZERO, "max_pos": mx})
		var sm := VoxelModifierMesh.new()
		sm.mesh_sdf = slab
		sm.operation = VoxelModifier.OPERATION_ADD
		sm.position = slab_at + (Vector3(20, 0, 0) if conv == "corner" else Vector3.ZERO)
		w.terrain.add_child(sm)
		await wait_frames(60)
		var col := []
		for y in range(5, 16):
			col.append("%d:%.2f" % [y, w.voxel_sdf(sm.position + Vector3(4, y, 4))])
		note("slab_" + conv, {"loaded": w.is_area_loaded(sm.position + Vector3(4, 10, 4), 1.0), "col": " ".join(col)})
		sm.queue_free()

	# Voxels against the grid (sign and value near the surface).
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var n := 0
	var sum := 0.0
	var worst := 0.0
	for i in 600:
		var part: Array = g.parts[rng.randi() % g.parts.size()]
		if part[3] < 0.0:
			continue
		var a: Vector3 = part[0]
		var b: Vector3 = part[1]
		var t := rng.randf()
		var dir := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var local := a.lerp(b, t) + dir * (lerpf(part[2], part[3], t) + rng.randf_range(-1.5, 1.5))
		var p := (base + local).floor()  # voxel_sdf reads the voxel at the floored point
		local = p - base
		if not w.is_area_loaded(p, 1.0):
			continue
		var want := minf(TreeGrow.sample(grid, local), w.shape.sdf_at(p.x, p.y, p.z))
		if is_inf(want) or absf(want) > 2.5:
			continue
		var e := absf(w.voxel_sdf(p) - want)
		worst = maxf(worst, e)
		sum += e
		n += 1
	note("match", {"samples": n, "mean": sum / maxf(n, 1), "worst": worst})
	check(n > 50 and sum / maxf(n, 1) < 0.3, "voxels match the grid")

	# A ray lands on the crown floor.
	var space := main().get_world_3d().direct_space_state
	var hit_y := NAN
	for i in 120:
		var q := PhysicsRayQueryParameters3D.create(base + Vector3(3, g.crown_height + 30, 2), base + Vector3(3, g.crown_height - 30, 2), w.terrain.collision_layer)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			hit_y = hit.position.y - base.y
			break
		await wait_physics_frames(2)
	var line := []
	for k in range(0, 13):
		var yy := g.crown_height + 0.0 + k * 0.5
		var lp := Vector3(3.0, yy, 2.0)
		line.append("%.1f: grid %.2f vox %.2f" % [yy, TreeGrow.sample(grid, lp), w.voxel_sdf(base + lp)])
	note("line", line)
	var xs := []
	for xx in [-40.0, -20.0, 20.0, 40.0]:
		for zz in [-40.0, 40.0]:
			var lp := Vector3(xx, g.crown_height - 20.0, zz)
			xs.append("%.0f,%.0f: grid %.2f vox %.2f" % [xx, zz, TreeGrow.sample(grid, lp), w.voxel_sdf(base + lp)])
	note("spots", xs)
	var floor := TreeGrow.floor_y(grid, g.crown_height + 30.0, 3.0, 2.0)
	note("floor", {"ray": hit_y, "grid": floor})
	check(absf(hit_y - floor) < 1.0 and absf(floor - g.crown_height) < 6.0, "a ray lands on the crown floor (%.1f, grid %.1f)" % [hit_y, floor])

	# Frame time flying round.
	var times: Array[float] = []
	for i in 600:
		var a := i / 600.0 * TAU
		eye.global_position = base + Vector3(cos(a) * 400.0, g.crown_height, sin(a) * 400.0)
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		times.append((Time.get_ticks_usec() - f0) / 1000.0)
	times.sort()
	note("frame_ms", {"median": times[times.size() / 2], "p95": times[int(times.size() * 0.95)], "max": times[-1]})

	if not is_headless():
		var cam := camera()
		var mid := base + Vector3(0, g.crown_height * 0.6, 0)
		for shot: Array in [["side", Vector3(-230, 60, -170), mid], ["low", Vector3(110, 45, -120), base + Vector3(0, 110, 0)],
				["crown", Vector3(-30, g.crown_height + 45, -40), base + Vector3(0, g.crown_height, 0)], ["far", Vector3(-600, 180, -450), mid]]:
			eye.global_position = base + shot[1]
			cam.global_position = base + shot[1]
			cam.aim_at(shot[2])
			await wait_seconds(5.0)
			await screenshot(shot[0])


func _kind(g: RefCounted, kind: String) -> void:
	match kind:
		"fir":
			g.limbs = 7
			g.limb_rise = 0.15
			g.limb_length = 30.0
			g.fork_angle = 0.35
			g.max_depth = 4
		"baobab":
			g.trunk_radius = 22.0
			g.fork_radius = 18.0
			g.limbs = 6
			g.limb_rise = 0.9
			g.limb_length = 26.0
			g.max_depth = 4
