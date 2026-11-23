extends Scenario
## Spike (Phase 30): can an ancient tree be terrain? Bakes a tree mesh into a
## `VoxelMeshSDF`, puts it into the voxels with a `VoxelModifierMesh` and
## checks voxels against an analytic SDF, collision, digging and cost.
## Run: tools/run_scenario.sh spikes/ancient_tree [--trees=10] [--cells=128]
## Look: tools/screenshot.sh spikes/ancient_tree

const CROWN := 138.0

var _parts: Array = []  # [kind, a, b, r1, r2] ; kind 0 = tapered capsule, 1 = ellipsoid (a = centre, b = radii)


func timeout_seconds() -> float:
	return 300.0


func run() -> void:
	var w := world()
	var args := Cmdline.user_args()
	var trees := int(args.get("trees", "10"))
	var cells := int(args.get("cells", "128"))
	_skeleton()

	# --- bake ---------------------------------------------------------------
	var t0 := Time.get_ticks_usec()
	var mesh := _mesh()
	var t_mesh := (Time.get_ticks_usec() - t0) / 1000.0
	var sdf := VoxelMeshSDF.new()
	sdf.mesh = mesh
	sdf.cell_count = cells
	sdf.bake_mode = int(args.get("mode", str(VoxelMeshSDF.BAKE_MODE_ACCURATE_PARTITIONED)))
	sdf.boundary_sign_fix_enabled = true
	t0 = Time.get_ticks_usec()
	sdf.bake()
	var t_bake := (Time.get_ticks_usec() - t0) / 1000.0
	note("bake", {"mode": sdf.bake_mode, "mesh_ms": t_mesh, "bake_ms": t_bake, "cells": cells, "aabb": str(sdf.get_aabb()), "baked": sdf.is_baked()})

	# --- place trees ----------------------------------------------------------
	var land := w.shape.find_land(Vector2(300, 300))
	var sites: Array[Vector3] = []
	for i in trees:
		var p := land + Vector2(i % 4, i / 4) * 450.0
		sites.append(Vector3(p.x, w.shape.height_at(p.x, p.y) - 3.0, p.y))
	for s in sites.slice(0, 0 if args.get("baseline", "") != "" else sites.size()):
		var m := VoxelModifierMesh.new()
		m.mesh_sdf = sdf
		m.operation = VoxelModifier.OPERATION_ADD
		m.position = s
		w.terrain.add_child(m)
	var base := sites[0]
	note("site", str(base))

	# --- viewer at the crown --------------------------------------------------
	var eye := Node3D.new()
	main().add_child(eye)
	eye.global_position = base + Vector3(0, CROWN, 0)
	w.add_viewer(eye, true)
	var crown_loaded := await wait_for_area(eye.global_position, 4.0, 60.0)
	check(crown_loaded, "crown area should load")
	await wait_frames(30)

	# --- voxels against the analytic SDF -------------------------------------
	var worst := 0.0
	var sum := 0.0
	var n := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 400:
		var part: Array = _parts[rng.randi() % _parts.size()]
		var local := _surface_point(part, rng)
		var p := base + local + Vector3(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
		if not w.is_area_loaded(p, 1.0):
			continue
		var analytic := minf(_sdf(p - base), w.shape.sdf_at(p.x, p.y, p.z))
		var vox := w.voxel_sdf(p)
		if absf(analytic) > 2.5:
			continue  # voxels clamp far from the surface
		var e := absf(vox - analytic)
		worst = maxf(worst, e)
		sum += e
		n += 1
	note("sdf_match", {"samples": n, "mean_err": sum / maxf(n, 1), "worst_err": worst})
	check(n > 50 and sum / maxf(n, 1) < 1.0, "voxels should match the analytic tree within 1 m on average")

	# --- collision: land on the platform --------------------------------------
	var space := main().get_world_3d().direct_space_state
	var hit_y := NAN
	for i in 120:
		var q := PhysicsRayQueryParameters3D.create(base + Vector3(6, CROWN + 20, 3), base + Vector3(6, CROWN - 40, 3), w.terrain.collision_layer)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			hit_y = hit.position.y - base.y
			break
		await wait_physics_frames(2)
	note("platform_hit_local_y", hit_y)
	check(not is_nan(hit_y) and absf(hit_y - (CROWN + 2.0)) < 3.0, "a ray should land on the platform top")

	# --- digging on top of the modifier --------------------------------------
	var dig_at := base + Vector3(0, 60, 0)
	var before := w.voxel_sdf(dig_at)
	w.edits.add(DigOp.remove_sphere(dig_at, 4.0), true)
	await wait_frames(20)
	var after := w.voxel_sdf(dig_at)
	note("dig", {"before": before, "after": after})
	check(before < 0.0 and after > 0.0, "a dig inside the trunk should open air")

	# --- cost: fly round and time frames --------------------------------------
	var times: Array[float] = []
	for i in 600:
		var a := i / 600.0 * TAU
		eye.global_position = base + Vector3(cos(a) * 400.0, CROWN, sin(a) * 400.0)
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		times.append((Time.get_ticks_usec() - f0) / 1000.0)
	times.sort()
	note("frame_ms", {"median": times[times.size() / 2], "p95": times[int(times.size() * 0.95)], "max": times[-1]})

	if not is_headless():
		var cam := camera()
		cam.global_position = base + Vector3(-160, 90, -160)
		cam.look_at(base + Vector3(0, 90, 0))
		await wait_seconds(4.0)
		screenshot("near")
		cam.global_position = base + Vector3(0, CROWN + 6, -60)
		cam.look_at(base + Vector3(0, CROWN, 10))
		await wait_seconds(2.0)
		screenshot("crown")
		cam.global_position = base + Vector3(-1400, 200, -1400)
		cam.look_at(base + Vector3(0, 80, 0))
		await wait_seconds(6.0)
		screenshot("far")


func _skeleton() -> void:
	_parts.append([0, Vector3(0, -4, 0), Vector3(0, CROWN, 0), 11.0, 6.5])  # trunk
	for i in 4:  # root flare
		var a := i * TAU / 4.0 + 0.4
		_parts.append([0, Vector3(cos(a) * 16.0, -3, sin(a) * 16.0), Vector3(0, 22, 0), 3.5, 6.0])
	_parts.append([1, Vector3(0, CROWN, 0), Vector3(20, 3, 20), 0, 0])  # crotch platform
	for i in 5:  # side branches
		var a := i * TAU / 5.0
		var out := Vector3(cos(a), 0, sin(a))
		var start := Vector3(0, CROWN - 25.0 + i * 3.0, 0)
		var end := start + out * 48.0 + Vector3(0, 18, 0)
		_parts.append([0, start, end, 5.0, 2.5])
		_parts.append([1, end + Vector3(0, 6, 0), Vector3(16, 9, 16), 0, 0])  # leaf mass
	_parts.append([1, Vector3(0, CROWN + 45, 0), Vector3(22, 10, 22), 0, 0])  # top leaf mass


func _sdf(p: Vector3) -> float:
	var d := INF
	for part: Array in _parts:
		if part[0] == 0:
			var a: Vector3 = part[1]
			var ba: Vector3 = part[2] - a
			var t := clampf((p - a).dot(ba) / ba.length_squared(), 0.0, 1.0)
			d = minf(d, (p - (a + ba * t)).length() - lerpf(part[3], part[4], t))
		else:
			var c: Vector3 = part[1]
			var r: Vector3 = part[2]
			var q := (p - c) / r
			var k0 := q.length()
			var k1 := ((p - c) / (r * r)).length()
			d = minf(d, k0 * (k0 - 1.0) / maxf(k1, 1e-4))
	return d


func _surface_point(part: Array, rng: RandomNumberGenerator) -> Vector3:
	var dir := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
	if part[0] == 0:
		var t := rng.randf()
		var a: Vector3 = part[1]
		var b: Vector3 = part[2]
		return a.lerp(b, t) + dir * lerpf(part[3], part[4], t)
	return part[1] + dir * part[2]


func _mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	for part: Array in _parts:
		if part[0] == 0:
			var a: Vector3 = part[1]
			var b: Vector3 = part[2]
			var cyl := CylinderMesh.new()
			cyl.height = a.distance_to(b)
			cyl.bottom_radius = part[3]
			cyl.top_radius = part[4]
			cyl.radial_segments = 16
			cyl.rings = 1
			st.append_from(cyl, 0, _along(a, b))
			for end in [[a, part[3]], [b, part[4]]]:
				var sph := SphereMesh.new()
				sph.radius = end[1]
				sph.height = end[1] * 2.0
				sph.radial_segments = 16
				sph.rings = 8
				st.append_from(sph, 0, Transform3D(Basis(), end[0]))
		else:
			var sph := SphereMesh.new()
			sph.radius = 1.0
			sph.height = 2.0
			sph.radial_segments = 20
			sph.rings = 10
			st.append_from(sph, 0, Transform3D(Basis.from_scale(part[2]), part[1]))
	return st.commit()


static func _along(a: Vector3, b: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	return Transform3D(Basis(x, y, z), (a + b) * 0.5)
