extends RefCounted
## Spike (Phase 30b): grows a leafless ancient tree as a skeleton of short
## tapered segments (trunk with buttress roots, a great fork whose crotch is
## the crown floor, limbs that fork in two down to thin tips: pipe-model
## radii, golden-angle fork planes, upward bend), then writes its signed
## distance straight into a grid (smooth union, so joints swell like wood).
## The grid becomes a `VoxelMeshSDF` without a mesh bake, and the same grid
## can be sampled for the server's checks. Never imported by src/.

const SINK := 6.0

## Shape numbers (an oak-like spreading giant).
var crown_height := 140.0
var trunk_radius := 15.0
var fork_radius := 10.0
var root_count := 7
var root_reach := 34.0
var root_radius := 7.0
var root_height := 22.0
var limbs := 5
var limb_rise := 0.32  # radians over the horizontal
var limb_length := 44.0
var length_ratio := 0.72
var fork_angle := 0.62
var bend := 0.025  # turn toward up per step (rad)
var min_radius := 2.0
## Pull toward the crown's edge per step.
var spread := 0.05
var max_depth := 4
## Tiers of side limbs lower on the trunk: heights as a share of the fork's.
var side_tiers := [0.55, 0.78]
var floor_radius := 18.0
var floor_thickness := 4.0
var seed_value := 1
## Grid cell (m).
var cell := 1.5

## [a, b, ra, rb] for capsules; [centre, radii, 0, -1] for the floor ellipsoid.
var parts: Array = []
var _rng := RandomNumberGenerator.new()


func grow() -> void:
	parts.clear()
	_rng.seed = seed_value
	# Trunk: straight-ish, flaring at the foot, a slight lean that comes back.
	var steps := 12
	var lean := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized() * 2.5
	var prev := Vector3(0, -SINK, 0)
	var prev_r := trunk_radius * 1.15
	var fork_y := crown_height - floor_thickness
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var p := Vector3(0, lerpf(-SINK, fork_y, t), 0) + lean * sin(t * PI)
		var r := lerpf(trunk_radius, fork_radius, pow(t, 0.7))
		parts.append([prev, p, prev_r, r])
		prev = p
		prev_r = r
	var top := prev
	# Buttress roots: out and down into the ground, evenly round the trunk.
	for i in root_count:
		var a := (i + _rng.randf_range(-0.15, 0.15)) * TAU / root_count
		var out := Vector3(cos(a), 0, sin(a))
		var start := Vector3(0, root_height, 0) + out * trunk_radius * 0.4
		var mid := out * (trunk_radius + root_reach * 0.45) + Vector3(0, root_height * 0.25, 0)
		var end := out * (trunk_radius + root_reach) + Vector3(0, -SINK - 2.0, 0)
		parts.append([start, mid, root_radius * 1.3, root_radius])
		parts.append([mid, end, root_radius, root_radius * 0.35])
	# The crotch: a flat swelling where the limbs part; its top is the floor.
	parts.append([top + Vector3(0, 0, 0), Vector3(floor_radius, floor_thickness, floor_radius), 0.0, -1.0])
	# Limbs, evenly round, then forking.
	var limb_r := fork_radius / pow(float(limbs), 1.0 / 2.3)
	for i in limbs:
		var a := (i + _rng.randf_range(-0.1, 0.1)) * TAU / limbs + 0.3
		var out := Vector3(cos(a), 0, sin(a))
		var dir := (out * cos(limb_rise) + Vector3.UP * sin(limb_rise)).normalized()
		var start := top + out * fork_radius * 0.8 - Vector3(0, floor_thickness, 0)
		_branch(start, dir, limb_length, limb_r, 0, a)
	# Side limbs lower down, between the ones above, nearly level.
	for tier in side_tiers.size():
		var h: float = side_tiers[tier] * fork_y
		var r_here := lerpf(trunk_radius, fork_radius, pow(h / fork_y, 0.7))
		for i in limbs:
			var a := (i + 0.5 * (tier + 1) + _rng.randf_range(-0.12, 0.12)) * TAU / limbs + 0.3
			var out := Vector3(cos(a), 0, sin(a))
			var dir := (out * cos(0.12) + Vector3.UP * sin(0.12)).normalized()
			var start := Vector3(0, h, 0) + lean * sin(h / fork_y * PI) + out * r_here * 0.5
			_branch(start, dir, limb_length * (0.65 + 0.15 * tier), r_here * 0.42, 1, a)


func _branch(start: Vector3, dir: Vector3, length: float, r0: float, depth: int, phase: float) -> void:
	var n := maxi(2, int(length / 7.0))
	var p := start
	var r := r0
	var r_end := r0 * 0.82
	for i in n:
		var t := float(i + 1) / n
		var outward := Vector3(p.x, 0, p.z).normalized() * spread
		dir = (dir + Vector3.UP * bend + outward + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.5, 0.5), _rng.randf_range(-1, 1)) * 0.06).normalized()
		var q := p + dir * (length / n)
		var rq := lerpf(r0, r_end, t)
		parts.append([p, q, r, rq])
		p = q
		r = rq
	if depth >= max_depth or r_end < min_radius * 1.4:
		# A tip: taper to the thinnest.
		parts.append([p, p + dir * length * 0.35, r_end, maxf(min_radius, r_end * 0.6)])
		return
	# Fork in two (a dominant and a lesser child), in a plane turned by the
	# golden angle each level so the crown fills evenly.
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.1:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized().rotated(dir, phase + depth * 2.39996)
	var share := _rng.randf_range(0.55, 0.65)
	for k in 2:
		var w := share if k == 0 else 1.0 - share
		var rc := r_end * pow(w, 1.0 / 2.3)
		var ang := fork_angle * (1.0 - w) * 2.0 * (1.0 if k == 0 else -1.0)
		var cd := dir.rotated(side, ang).normalized()
		_branch(p, cd, length * length_ratio * (0.9 + 0.2 * w), rc, depth + 1, phase + k * 1.3)


## Bounds of all parts, grown by `margin`.
func bounds(margin: float) -> AABB:
	var box := AABB(Vector3.ZERO, Vector3.ZERO)
	for part: Array in parts:
		box = box.merge(_part_box(part))
	return box.grow(margin)


func _part_box(part: Array) -> AABB:
	if part[3] < 0.0:
		var e: Vector3 = part[1]
		return AABB(part[0] - e, e * 2.0)
	var a: Vector3 = part[0]
	var b: Vector3 = part[1]
	var r := maxf(part[2], part[3])
	var box := AABB(a, Vector3.ZERO).expand(b)
	return box.grow(r)


static func smin(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


## Fills the grid. Returns {res, min_pos, max_pos, sdf_f32, ms}.
func fill() -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var box := bounds(4.0)
	var res := Vector3i((box.size / cell).ceil()) + Vector3i.ONE
	var far := cell * 4.0
	var sdf := PackedFloat32Array()
	sdf.resize(res.x * res.y * res.z)
	sdf.fill(far)
	# The terrain reads sample i at min_pos + i * (max_pos - min_pos) / res
	# (measured, spike): corners, with max_pos one cell past the last sample.
	var origin := box.position
	var evals := 0
	for part: Array in parts:
		var is_ell: bool = part[3] < 0.0
		var k := 4.0 if is_ell else clampf(0.6 * minf(part[2], part[3]) + 0.8, 1.0, 6.0)
		var pb := _part_box(part).grow(k + cell * 2.0)
		var lo := Vector3i(((pb.position - origin) / cell).floor()).clamp(Vector3i.ZERO, res - Vector3i.ONE)
		var hi := Vector3i(((pb.end - origin) / cell).ceil()).clamp(Vector3i.ZERO, res - Vector3i.ONE)
		var a: Vector3 = part[0]
		var b: Vector3 = part[1]
		var ra: float = part[2]
		var rb: float = part[3]
		var ba := b - a
		var bb := maxf(ba.dot(ba), 1e-6)
		var inv_r := Vector3.ONE
		var inv_r2 := Vector3.ONE
		if is_ell:
			inv_r = Vector3.ONE / b
			inv_r2 = inv_r * inv_r
		for z in range(lo.z, hi.z + 1):
			for x in range(lo.x, hi.x + 1):
				var base := res.y * (x + res.x * z)
				for y in range(lo.y, hi.y + 1):
					var p := origin + Vector3(x, y, z) * cell
					var d: float
					if is_ell:
						var q := p - a
						var k0 := (q * inv_r).length()
						var k1 := (q * inv_r2).length()
						d = k0 * (k0 - 1.0) / maxf(k1, 1e-6)
					else:
						var pa := p - a
						var t := clampf(pa.dot(ba) / bb, 0.0, 1.0)
						d = (pa - ba * t).length() - lerpf(ra, rb, t)
					var i := base + y
					sdf[i] = smin(sdf[i], d, k)
					evals += 1
	return {"v": 0, "res": res, "min_pos": box.position, "max_pos": box.position + Vector3(res) * cell,
		"sdf_f32": sdf, "ms": (Time.get_ticks_usec() - t0) / 1000.0, "evals": evals}


## Trilinear sample of a filled grid at a tree-local point.
static func sample(g: Dictionary, p: Vector3) -> float:
	var res: Vector3i = g.res
	var lo: Vector3 = g.min_pos
	var c: float = (g.max_pos.x - lo.x) / res.x
	var f := (p - lo) / c
	if f.x < 0 or f.y < 0 or f.z < 0 or f.x > res.x - 1.001 or f.y > res.y - 1.001 or f.z > res.z - 1.001:
		return INF
	var i := Vector3i(f.floor())
	var t := f - Vector3(i)
	var s: PackedFloat32Array = g.sdf_f32
	var v := 0.0
	for dz in 2:
		for dx in 2:
			for dy in 2:
				var w := (t.x if dx else 1.0 - t.x) * (t.y if dy else 1.0 - t.y) * (t.z if dz else 1.0 - t.z)
				v += w * s[(i.y + dy) + res.y * ((i.x + dx) + res.x * (i.z + dz))]
	return v


## The crown floor's height: down the axis to the first wood under the top.
static func floor_y(g: Dictionary, top: float, x: float = 2.0, z: float = 2.0) -> float:
	var y := top
	while y > 0.0:
		if sample(g, Vector3(x, y, z)) < 0.0:
			return y
		y -= 0.25
	return NAN
