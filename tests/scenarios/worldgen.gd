extends Scenario
## Phase 1: the loaded voxel terrain matches TerrainShape — ground where it
## should be, a real hollow cave, and solid rock next to it.
const TAGS := ["smoke", "world"]


func timeout_seconds() -> float:
	return 120.0


func run() -> void:
	var w := world()
	var cam := camera()
	var shape := w.shape
	note("seed", w.world_seed)

	# --- Ground under the spawn point ---------------------------------------
	var spot := _find_plain_ground(Vector2(cam.position.x, cam.position.z))
	cam.position = Vector3(spot.x, shape.height_at(spot.x, spot.y) + 30.0, spot.y)
	var t0 := Time.get_ticks_msec()
	var ground := await wait_for_ground(spot.x, spot.y)
	check(not is_nan(ground), "Terrain collision should load under the viewer")
	if is_nan(ground):
		return
	note("first_collision_ms", Time.get_ticks_msec() - t0)
	var expected := shape.height_at(spot.x, spot.y)
	note("ground_y", ground)
	note("expected_y", expected)
	check(absf(ground - expected) < 1.5, "Ground height should match TerrainShape (got %.2f, expected %.2f)" % [ground, expected])
	await wait_seconds(4.0)
	await screenshot("spawn")

	# --- A cave --------------------------------------------------------------
	var cave := _find_cave(spot)
	check(cave != Vector3.INF, "TerrainShape should have a cave within 600 m of spawn")
	if cave == Vector3.INF:
		return
	note("cave_at", [cave.x, cave.y, cave.z])
	var cave_top := shape.height_at(cave.x, cave.z)
	cam.position = Vector3(cave.x, cave_top + 30.0, cave.z)
	check(await wait_for_area(cave, 6.0), "Voxels around the cave should load")
	var inside := w.voxel_sdf(cave)
	note("cave_sdf", inside)
	check(inside > 0.0, "Cave centre should be air in the voxel data")
	var rock := _find_rock_near(cave)
	check(w.voxel_sdf(rock) < 0.0, "Rock beside the cave should be solid in the voxel data")

	# Look into the cave from inside it.
	if not is_headless():
		cam.position = cave
		cam.aim_at(cave + _open_direction(cave) * 10.0)
		await wait_seconds(3.0)
		await screenshot("cave")
		cam.position = Vector3(spot.x, expected + 250.0, spot.y)
		cam.aim_at(cam.position + Vector3(300.0, -200.0, 300.0))
		await wait_seconds(10.0)
		await screenshot("high")


## Ground with no cave just below it, so the surface is where the height says.
func _find_plain_ground(from: Vector2) -> Vector2:
	var shape := world().shape
	for i in 200:
		var p := from + Vector2(i * 13.0, i * 7.0)
		var f := shape.sample(p.x, p.y)
		var h := f[0]
		if h < 6.0:
			continue
		var clear := true
		for d in [0.5, 2.0, 4.0, 8.0]:
			if shape.sdf_with_height(p.x, h - d, p.y, h, f[4]) > -0.5:
				clear = false
		if clear:
			return p
	return from


## A point well inside a cave, 15-50 m below the surface, near `from`.
func _find_cave(from: Vector2) -> Vector3:
	var shape := world().shape
	for ring in 40:
		for cell in TerrainShape._ring_points(ring):
			var x := from.x + cell.x * 16.0
			var z := from.y + cell.y * 16.0
			var f := shape.sample(x, z)
			var h := f[0]
			if h < 20.0:
				continue
			var y := floorf(h) - 15.0
			while y > h - 50.0:
				if shape.sdf_with_height(x, y, z, h, f[4]) > 3.0:
					return Vector3(x, y, z)
				y -= 3.0
	return Vector3.INF


func _find_rock_near(cave: Vector3) -> Vector3:
	var shape := world().shape
	for i in range(8, 60, 4):
		for dir: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]:
			var p := cave + dir * float(i)
			if shape.sdf_at(p.x, p.y, p.z) < -3.0:
				return p
	return cave + Vector3(0.0, -400.0, 0.0)


## Horizontal direction in which the cave continues furthest.
func _open_direction(cave: Vector3) -> Vector3:
	var shape := world().shape
	var best := Vector3.RIGHT
	var best_len := 0
	for i in 16:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0)
		var length := 0
		while length < 40 and shape.sdf_at(cave.x + dir.x * length, cave.y, cave.z + dir.z * length) > 0.0:
			length += 1
		if length > best_len:
			best_len = length
			best = dir
	return best
