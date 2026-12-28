extends Scenario
## Spike (feature/tail-sweep task 4): can a "level" edit (a flat floor by cut
## and fill, docs/design/tail_sweep.md) be written voxel by voxel through
## VoxelTool on the VoxelLodTerrain (full load mode), and do the lower LODs
## and collision follow? Run: tools/run_scenario.sh spikes/level_write
## (tools/screenshot.sh spikes/level_write for the near and far pictures).

const RADIUS := 3.6
const UP := 3.0
const DOWN := 1.5


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var w := world()
	var cam := camera()
	# A sloped spot: walk out from land until the ground falls 2 m over 6 m.
	var p := w.shape.find_land(Vector2(300, 300))
	var spot := Vector2.INF
	for i in 400:
		var q := p + Vector2(i * 3.0, 0.0)
		var a := w.shape.height_at(q.x - 3.0, q.y)
		var b := w.shape.height_at(q.x + 3.0, q.y)
		if absf(a - b) > 2.0 and absf(a - b) < 5.0 and w.shape.height_at(q.x, q.y) > TerrainShape.SEA_LEVEL + 2.0:
			spot = q
			break
	check(spot != Vector2.INF, "found a slope")
	if spot == Vector2.INF:
		return
	cam.global_position = Vector3(spot.x + 12.0, w.shape.height_at(spot.x, spot.y) + 8.0, spot.y + 12.0)
	cam.look_at(Vector3(spot.x, w.shape.height_at(spot.x, spot.y), spot.y))
	var h := await wait_for_ground(spot.x, spot.y)
	var c := Vector3(spot.x, h, spot.y)
	check(await wait_for_area(c, 10.0), "area loaded")
	await wait_seconds(1.0)
	await screenshot("before")
	var high := Vector3(c.x - 1.5, 0, c.z)
	var low := Vector3(c.x + 1.5, 0, c.z)
	note("ground_high_before", w.shape.height_at(high.x, high.z) - c.y)
	note("ground_low_before", w.shape.height_at(low.x, low.z) - c.y)

	var t := w.voxel_tool()
	var col0 := PackedStringArray()
	for y in range(roundi(c.y) - 4, roundi(c.y) + 5):
		col0.append("%d:%.2f" % [y, t.get_voxel_f(Vector3i(roundi(low.x), y, roundi(low.z)))])
	note("low_column_before", " ".join(col0))
	var box := AABB(c - Vector3(RADIUS + 1.0, DOWN + 1.0, RADIUS + 1.0), Vector3(RADIUS + 1.0, 0, RADIUS + 1.0) * 2.0 + Vector3(0, DOWN + UP + 2.0, 0))
	check(t.is_area_editable(box), "editable")
	var t0 := Time.get_ticks_usec()
	var lo := Vector3i(box.position.floor())
	var hi := Vector3i(box.end.ceil())
	var written := 0
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.z, hi.z + 1):
			var d := Vector2(x - c.x, z - c.z).length()
			var wgt := clampf(RADIUS - d, 0.0, 1.0)
			if wgt <= 0.0:
				continue
			for y in range(lo.y, hi.y + 1):
				if y < c.y - DOWN or y > c.y + UP:
					continue
				var v := Vector3i(x, y, z)
				var sdf := t.get_voxel_f(v)
				t.set_voxel_f(v, lerpf(sdf, y - c.y, wgt))
				written += 1
	note("voxels_written", written)
	# The same through a copied buffer, a metre higher up (air: only a timing).
	var t1 := Time.get_ticks_usec()
	var size := hi - lo + Vector3i.ONE
	var buf := VoxelBuffer.new()
	buf.create(size.x, size.y, size.z)
	var mask := 1 << VoxelBuffer.CHANNEL_SDF
	t.copy(lo, buf, mask)
	note("usec_copy", Time.get_ticks_usec() - t1)
	for x in size.x:
		for z in size.z:
			for y in size.y:
				var v := buf.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF)
				buf.set_voxel_f(v, x, y, z, VoxelBuffer.CHANNEL_SDF)
	note("usec_loop", Time.get_ticks_usec() - t1)
	t.paste(lo, buf, mask)
	# And the per-voxel write again, now that everything is warm.
	var t2 := Time.get_ticks_usec()
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.z, hi.z + 1):
			for y in range(roundi(c.y - DOWN), roundi(c.y + UP)):
				var v := Vector3i(x, y + 30, z)
				t.set_voxel_f(v, t.get_voxel_f(v))
	note("usec_again", Time.get_ticks_usec() - t2)
	note("usec_buffer", Time.get_ticks_usec() - t1)
	note("buffer_voxels", size.x * size.y * size.z)
	note("c_y", c.y)
	var col := PackedStringArray()
	for y in range(roundi(c.y) - 4, roundi(c.y) + 5):
		col.append("%d:%.2f" % [y, t.get_voxel_f(Vector3i(roundi(low.x), y, roundi(low.z)))])
	note("low_column", " ".join(col))
	note("usec", Time.get_ticks_usec() - t0)
	await wait_seconds(1.5)
	note("voxel_high_after", _floor_by_voxel(t, high, c.y))
	note("voxel_low_after", _floor_by_voxel(t, low, c.y))
	check(absf(_floor_by_voxel(t, high, c.y) - c.y) < 0.6, "the high side is cut to the floor")
	check(absf(_floor_by_voxel(t, low, c.y) - c.y) < 0.6, "the low side is filled to the floor")
	# Collision: a ray straight down on each side.
	var space := cam.get_world_3d().direct_space_state
	for side: Vector3 in [high, low]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(side.x, c.y + 10.0, side.z), Vector3(side.x, c.y - 10.0, side.z), 1)
		var hit := space.intersect_ray(q)
		var y := (hit["position"] as Vector3).y if not hit.is_empty() else NAN
		note("collision_%s" % ("high" if side == high else "low"), y - c.y)
		check(not hit.is_empty() and absf(y - c.y) < 0.6, "collision follows (%.2f)" % (y - c.y))
	await screenshot("near")
	# Lower LODs: look from far away.
	cam.global_position = c + Vector3(250.0, 120.0, 250.0)
	cam.look_at(c)
	await wait_seconds(4.0)
	await screenshot("far")
	cam.global_position = c + Vector3(0.0, 12.0, 14.0)
	cam.look_at(c)
	await wait_seconds(4.0)
	note("voxel_high_back", _floor_by_voxel(t, high, c.y))
	check(absf(_floor_by_voxel(t, high, c.y) - c.y) < 0.6, "still level after a trip away")
	await screenshot("back")


## The floor height under `p` from the voxels (the zero crossing going down).
func _floor_by_voxel(t: VoxelTool, p: Vector3, around: float) -> float:
	var prev := t.get_voxel_f(Vector3i(roundi(p.x), roundi(around + 6.0), roundi(p.z)))
	for i in range(5, -8, -1):
		var y := roundi(around) + i
		var v := t.get_voxel_f(Vector3i(roundi(p.x), y, roundi(p.z)))
		if v < 0.0 and prev >= 0.0:
			return y + v / (v - prev)
		prev = v
	return NAN
