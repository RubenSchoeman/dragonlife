extends Scenario
## Big caves (docs/design/caves.md): every kind is near the start, hollow in
## the loaded voxels, big enough for its users; with the renderer, shots
## inside each kind and from outside into a mouth.
const TAGS := ["visual", "world"]

const KINDS := [TerrainShape.CAVERN, TerrainShape.TUNNEL, TerrainShape.NOODLE]


func timeout_seconds() -> float:
	return 240.0


func run() -> void:
	var w := world()
	var shape := w.shape
	var cam := camera()
	var start := Vector2(cam.position.x, cam.position.z)
	var cavern := Vector3.INF
	var open := Vector3(start.x, shape.height_at(start.x, start.y) + 2.0, start.y)
	w.cave_sense.measure(open)
	check(w.cave_sense.target == 0.0, "Out on the land is not a cave (%s)" % w.cave_sense.describe())
	for kind: int in KINDS:
		var name: String = CaveFinder.NAMES[kind]
		var p := CaveFinder.find(shape, start, kind)
		check(p != Vector3.INF, "A %s within 1500 m of the start" % name)
		if p == Vector3.INF:
			continue
		note(name + "_at", [p.x, p.y, p.z])
		note(name + "_depth", shape.height_at(p.x, p.z) - p.y)
		cam.position = p + Vector3.UP * 2.0
		check(await wait_for_area(p, 8.0), "Voxels round the %s load" % name)
		var agree := _voxels_agree(p)
		note(name + "_voxels_agree", agree)
		check(agree.x > 0 and agree.y >= agree.x * 0.9, "The %s is hollow in the voxel data (%d of %d clear-air voxels)" % [name, agree.y, agree.x])
		var up := CaveFinder.clear_above(shape, p)
		note(name + "_headroom", up)
		check(up >= CaveFinder.HEADROOM[kind], "The %s has room above its floor (%.1f m)" % [name, up])
		w.cave_sense.measure(p + Vector3.UP * 0.5)
		note(name + "_sense", w.cave_sense.describe())
		check(w.cave_sense.target > 0.8, "Deep in the %s counts as in a cave (%s)" % [name, w.cave_sense.describe()])
		if kind == TerrainShape.CAVERN:
			cavern = p
		if not is_headless():
			await _shot_with_dragon(p, up, name, 8.0 if kind == TerrainShape.CAVERN else 4.0)
			if kind == TerrainShape.TUNNEL:
				# With night vision (neutral light), to judge the rock's
				# colours and bands.
				var nv := main().night_vision
				nv.toggle(true)
				await wait_seconds(NightVisionRules.FADE + 0.2)
				await screenshot("rock")
				nv.toggle(false)
	if cavern != Vector3.INF:
		await _glow(cavern)
	if not is_headless():
		await _mouth_shot(shape, start)


## The dragon at `p` in a cave, seen from a few metres back along the cave.
func _shot_with_dragon(p: Vector3, headroom: float, label: String, wait: float) -> void:
	var d := dragon()
	d.teleport(p + Vector3.UP * 0.5)
	var dir := _open_direction(world().shape, p)
	var cam := camera()
	cam.position = p - dir * minf(6.0, headroom * 2.0) + Vector3.UP * minf(2.5, headroom * 0.6)
	cam.aim_at(p + dir * 6.0 + Vector3.UP * 0.5)
	await wait_seconds(wait)
	await screenshot(label)


## The player's dragon in the cavern: its glow lights the rock round it.
func _glow(at: Vector3) -> void:
	var d := dragon()
	d.teleport(at + Vector3.UP * 0.5)
	var cam := camera()
	var dir := _open_direction(world().shape, at)
	cam.position = at - dir * 7.0 + Vector3.UP * 3.0
	cam.aim_at(at + Vector3.UP * 1.5)
	await wait_seconds(3.0)
	note("glow_sense", world().cave_sense.describe())
	if is_headless():
		return
	check(d.eyes != null and d.eyes.glow > 0.8, "The dragon's eyes glow in the cavern")
	await screenshot("glow")
	var decor := world().cave_decor
	var t := 0.0
	while not decor.is_settled() or decor.cell_count() < 9:
		await wait_seconds(0.25)
		t += 0.25
		if t > 20.0:
			break
	note("decor", "%d cells, %d pieces, %d lights" % [decor.cell_count(), decor.piece_count(), decor.lit_count()])
	check(decor.piece_count() > 20, "Stalactites, stalagmites and crystals round the cavern (%d)" % decor.piece_count())
	# Up at the cavern's ceiling, where the stalactites hang.
	cam.position = at + Vector3.UP * 1.5
	cam.aim_at(at + dir * 10.0 + Vector3.UP * 9.0)
	await wait_seconds(2.0)
	await screenshot("decor")


## Of the voxels within 2 m of `p` the formula says are clear air (sdf > 0.5),
## how many the loaded voxel data has as air: Vector2i(clear, hollow).
func _voxels_agree(p: Vector3) -> Vector2i:
	var shape := world().shape
	var clear := 0
	var hollow := 0
	for dx in range(-2, 3):
		for dy in range(-1, 4):
			for dz in range(-2, 3):
				var v := Vector3i(p.round()) + Vector3i(dx, dy, dz)
				if shape.sdf_at(v.x, v.y, v.z) > 0.5:
					clear += 1
					if world().voxel_tool().get_voxel_f(v) > 0.0:
						hollow += 1
	return Vector2i(clear, hollow)


## From the open air into the nearest cave mouth.
func _mouth_shot(shape: TerrainShape, from: Vector2) -> void:
	for ring in 60:
		for cell in TerrainShape._ring_points(ring):
			var x := from.x + cell.x * 16.0
			var z := from.y + cell.y * 16.0
			var f := shape.sample(x, z)
			if f[0] < 20.0 or f[4] < 0.5:
				continue
			var wide := true
			for o: Vector2 in [Vector2.ZERO, Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
				var g := shape.height_at(x + o.x, z + o.y)
				if shape.sdf_at(x + o.x, g - 2.0, z + o.y) <= 0.0:
					wide = false
			if wide and shape.sdf_with_height(x, f[0] - 10.0, z, f[0], f[4]) > 0.0:
				var hole := Vector3(x, f[0] - 6.0, z)
				var cam := camera()
				cam.position = hole + Vector3(5.0, 30.0, 5.0)
				await wait_for_area(hole, 10.0)
				cam.aim_at(hole)
				await wait_seconds(3.0)
				note("mouth_at", [x, f[0], z])
				await screenshot("mouth")
				return


## Horizontal direction in which the cave runs furthest from `p`.
func _open_direction(shape: TerrainShape, p: Vector3) -> Vector3:
	var best := Vector3.RIGHT
	var best_len := 0.0
	for i in 16:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0)
		var t := 0.0
		while t < 60.0 and shape.sdf_at(p.x + dir.x * t, p.y, p.z + dir.z * t) > 0.0:
			t += 1.0
		if t > best_len:
			best_len = t
			best = dir
	return best
