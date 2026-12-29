extends Scenario
## Phase 30: ancient trees in the world. The nearest tree is found from the
## seed; once its kind is baked it is in the voxels (`AncientTreeLayer`):
## the voxels match the trees' formula (turned by the site's yaw), the
## dragon lands on the crown floor and at the foot, the crown floor stands
## between the ground and the dragon, no plants grow round the foot and a
## dig cuts the trunk. With a renderer: pictures near, on the crown and far.
## See docs/design/ancient_trees.md.
const TEST_LEVEL := true
## Fast game time (tools/run_scenario.sh: --fixed-fps 60); see Scenario.game_seconds().
const FAST := true
const TAGS := ["visual"]


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var w := world()
	var d := dragon()
	var site := w.ancient_trees().nearest(d.global_position, WorldCommands.TREE_LOOK)
	check(site != null, "An ancient tree within %.0f m" % WorldCommands.TREE_LOOK)
	if site == null:
		return
	note("site", "%s %s foot %s yaw %.2f" % [site.id, site.def.id, site.foot, site.yaw])
	var info := DebugConsole.execute("tree")
	note("tree", info)
	check(info.contains(String(site.id)), "`tree` names the nearest tree")

	# Onto the crown; the tree comes into the voxels once its kind is baked.
	var t0 := game_msec()
	note("tptree", DebugConsole.execute("tptree %s crown" % site.id))
	while not w.tree_layer.is_in(site.id) and game_msec() - t0 < 90000:
		await wait_frames(10)
	note("in_after_ms", game_msec() - t0)
	check(w.tree_layer.is_in(site.id), "The tree is in the voxels")
	check(await wait_for_landing(30.0), "Lands on the crown")
	var crown := site.crown_point()
	note("crown_y", crown.y)
	note("dragon_y", d.global_position.y)
	check(absf(d.global_position.y - crown.y) < 3.0, "Stands on the crown floor (%.1f, floor %.1f)" % [d.global_position.y, crown.y])
	check(site.in_crown(d.global_position), "In the crown")
	check(DebugConsole.execute("tree").contains("in its crown"), "`tree` says so")

	# Voxels against the formula round the crown and the trunk.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var sum := 0.0
	var worst := 0.0
	var n := 0
	for i in 600:
		var part: Array = site.shape.parts[rng.randi() % site.shape.parts.size()]
		var p := site.to_world(_near_surface(part, rng))
		if not w.is_area_loaded(p, 1.0):
			continue
		var want := w.terrain_sdf(p)
		if absf(want) > 2.0:
			continue
		var e := absf(w.voxel_sdf(p) - want)
		sum += e
		worst = maxf(worst, e)
		n += 1
	note("match", {"samples": n, "mean": sum / maxf(n, 1), "worst": worst})
	check(n >= 40 and sum / maxf(n, 1) < 1.2, "The voxels match the tree's formula (mean %.2f m over %d)" % [sum / maxf(n, 1), n])

	# The crown floor stands between the ground and the dragon: arrows from
	# straight under it hit wood.
	var under := d.global_position
	var blocked := false
	for k in 40:
		var y := lerpf(w.shape.height_at(under.x, under.z) + 2.0, d.global_position.y - 1.0, k / 39.0)
		if w.terrain_sdf(Vector3(under.x, y, under.z)) < 0.0:
			blocked = true
	check(blocked, "Wood between the ground and the dragon")

	# No plants round the foot.
	var on := 0
	for gx in range(-1, 2):
		for gz in range(-1, 2):
			var c := site.foot + Vector3(gx, 0, gz) * FloraScatter.CELL
			var plants := w.flora_in_cell_at(c.x, c.z)
			for id: StringName in plants:
				var arr: PackedFloat32Array = plants[id]
				for i in range(0, arr.size(), FloraScatter.STRIDE):
					if Vector2(arr[i] - site.foot.x, arr[i + 2] - site.foot.z).length() <= site.shape.ground_reach:
						on += 1
	check(on == 0, "No plants round the foot (%d)" % on)

	# At the foot.
	note("foot", DebugConsole.execute("tptree %s foot" % site.id))
	await wait_seconds(0.5)
	check(await wait_for_landing(30.0), "Lands at the foot")
	note("foot_y", d.global_position.y)

	# A dig into the trunk opens it.
	var side := site.to_world(Vector3(site.shape.trunk_radius_at(12.0) - 3.5, 12.0, 0.0))
	var before := w.voxel_sdf(side)
	w.edits.add(DigOp.remove_sphere(side, 5.0), true)
	await wait_frames(20)
	var after := w.voxel_sdf(side)
	note("dig", {"before": before, "after": after})
	check(before < 0.0 and after > 0.0, "A dig opens the trunk (%.1f -> %.1f)" % [before, after])

	if not is_headless():
		var cam := camera()
		var out := site.to_world(Vector3(-170.0, 70.0, -120.0))
		cam.global_position = out
		cam.aim_at(site.to_world(Vector3(0, 90, 0)))
		await wait_seconds(4.0)
		note("cam", "%s current %s" % [cam.global_position, cam.current])
		await screenshot("near")
		cam.global_position = site.to_world(Vector3(-site.def.floor_radius - 25.0, site.shape.crown_floor() + 20.0, 0.0))
		cam.aim_at(crown)
		await wait_seconds(2.0)
		await screenshot("crown")
		cam.global_position = site.to_world(Vector3(-1300.0, 160.0, -900.0))
		cam.aim_at(site.to_world(Vector3(0, 90, 0)))
		await wait_seconds(6.0)
		await screenshot("far")


static func _near_surface(part: Array, rng: RandomNumberGenerator) -> Vector3:
	var dir := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
	var jitter := Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
	var a: Vector3 = part[1]
	if part[0] == AncientTreeShape.Kind.CAPSULE:
		var t := rng.randf()
		var b: Vector3 = part[2]
		return a.lerp(b, t) + dir * lerpf(part[3], part[4], t) + jitter
	return a + dir * (part[2] as Vector3) + jitter
