class_name CloudShape
extends RefCounted
## Turns a CloudSpec into blobs (centre + radii in the cloud's local frame,
## base at y = 0, width along x), from the spec's own seed: the same cloud
## always has the same shape. Plain, unit-tested. The mesh (CloudMeshes) and
## the shadow (CloudShadowMap) are both made from these blobs.
## See docs/design/clouds.md.


static func fill(s: CloudSpec) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = s.shape_seed
	var n := rng.randi_range(s.def.blobs.x, s.def.blobs.y)
	s.blob_centers = PackedVector3Array()
	s.blob_radii = PackedVector3Array()
	match s.def.shape:
		&"heap":
			_heap(s, rng, n, 1.0)
		&"tower":
			_tower(s, rng, n)
		&"sheet":
			_sheet(s, rng, n)
		&"puffs":
			_puffs(s, rng, n)
		&"streaks":
			_streaks(s, rng, n)
		_:
			_heap(s, rng, n, 1.0)
	_lean(s)
	s.measure()


## Tops pushed downwind (shear): each blob moves along the wind by
## `lean` times its height.
static func _lean(s: CloudSpec) -> void:
	if is_zero_approx(s.def.lean):
		return
	var down := Vector3(cos(s.wind_angle), 0.0, sin(s.wind_angle)).rotated(Vector3.UP, -s.yaw)
	for i in s.blob_centers.size():
		var c := s.blob_centers[i]
		s.blob_centers[i] = c + down * s.def.lean * c.y


static func _add(s: CloudSpec, c: Vector3, r: Vector3) -> void:
	s.blob_centers.append(c)
	s.blob_radii.append(r)


## A point in the footprint ellipse scaled by `spread`, as (x, z, r) with r
## the normalised distance from the middle (0..1).
static func _spot(s: CloudSpec, rng: RandomNumberGenerator, spread: float) -> Vector3:
	var r := sqrt(rng.randf()) * spread
	var a := rng.randf() * TAU
	return Vector3(cos(a) * r * s.width * 0.5, sin(a) * r * s.depth * 0.5, r)


## Cauliflower heap: columns of blobs under one or more domes (crowns), each
## column smaller as it rises; a ring of wide low blobs makes the flat base.
static func _heap(s: CloudSpec, rng: RandomNumberGenerator, n: int, height_share: float) -> void:
	var d := s.def
	var tall := s.tall * height_share
	var big := s.width * d.blob_size.y
	var small := s.width * d.blob_size.x
	# Crowns: the first in the middle at full height, others off to the side
	# and lower. Each gets a big blob at its top so every dome has a peak.
	var crowns := rng.randi_range(d.crowns.x, d.crowns.y)
	var spread := 1.0 if crowns == 1 else 0.7
	var crown_at: Array[Vector2] = [Vector2.ZERO]
	var crown_h: Array[float] = [tall]
	var a0 := rng.randf() * TAU
	for k in range(1, crowns):
		var a := a0 + TAU * k / crowns + rng.randf_range(-0.4, 0.4)
		var rr := rng.randf_range(0.3, 0.45)
		crown_at.append(Vector2(cos(a) * rr * s.width * 0.5, sin(a) * rr * s.depth * 0.5))
		crown_h.append(tall * rng.randf_range(0.55, 0.85))
	for k in crowns:
		var cr := big * (0.85 if k == 0 else 0.7)
		_add(s, Vector3(crown_at[k].x, crown_h[k] - cr * d.squash, crown_at[k].y), Vector3(cr, cr * d.squash, cr))
	var dome := func(x: float, z: float) -> float:
		var most := 0.0
		for k in crowns:
			var q := Vector2((x - crown_at[k].x) / (s.width * 0.5 * spread), (z - crown_at[k].y) / (s.depth * 0.5 * spread))
			most = maxf(most, crown_h[k] * pow(maxf(0.0, 1.0 - q.length_squared()), 0.7))
		return most
	# Base ring.
	var ring := maxi(3, n / 4)
	for i in ring:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / ring
		var rr := rng.randf_range(0.55, 0.8)
		var r := lerpf(small, big, rng.randf_range(0.4, 0.8))
		_add(s, Vector3(cos(a) * rr * s.width * 0.5, r * d.squash * 0.35, sin(a) * rr * s.depth * 0.5),
				Vector3(r, r * d.squash * 0.7, r))
	var left := n - crowns - ring
	while left > 0:
		var p := _spot(s, rng, 0.85)
		var top: float = dome.call(p.x, p.y) * rng.randf_range(0.65, 1.0)
	# Columns.
		var r := lerpf(big, small, p.z) * rng.randf_range(0.8, 1.1)
		var y := r * d.squash * 0.4
		while left > 0:
			var rv := r * d.squash
			_add(s, Vector3(p.x + rng.randf_range(-0.2, 0.2) * r, minf(y, maxf(rv * 0.4, top - rv)),
					p.y + rng.randf_range(-0.2, 0.2) * r), Vector3(r, rv, r))
			left -= 1
			if y + rv >= top:
				break
			y += rv * rng.randf_range(0.6, 0.9)
			r *= rng.randf_range(0.8, 0.92)
			if r < small * 0.6:
				break


## Cumulonimbus: a fat trunk of overlapping layers (each two or three big
## blobs round the axis, a little narrower as it rises), lumps on its sides,
## a skirt at the base and a wide flat anvil on top.
static func _tower(s: CloudSpec, rng: RandomNumberGenerator, n: int) -> void:
	var d := s.def
	var trunk_r := s.width * 0.3
	var anvil_y := s.tall * 0.8
	var y := trunk_r * 0.5
	var left := n
	while y < anvil_y and left > 0:
		var shrink := lerpf(1.0, 0.75, y / anvil_y)
		for j in mini(left, rng.randi_range(2, 3)):
			var a := rng.randf() * TAU
			var off := trunk_r * rng.randf_range(0.15, 0.45) * shrink
			var r := trunk_r * rng.randf_range(0.6, 0.85) * shrink
			_add(s, Vector3(cos(a) * off, y, sin(a) * off), Vector3(r, r * d.squash, r))
			left -= 1
		y += trunk_r * shrink * rng.randf_range(0.45, 0.65)
	# Skirt: wide low blobs round the foot.
	for i in mini(left, 5):
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / 5.0
		var r := trunk_r * rng.randf_range(0.5, 0.7)
		_add(s, Vector3(cos(a) * trunk_r * 1.1, r * 0.35, sin(a) * trunk_r * 0.9 * s.depth / s.width),
				Vector3(r, r * d.squash * 0.6, r))
		left -= 1
	# Anvil.
	var anvil := mini(left, maxi(8, left * 3 / 5))
	for i in anvil:
		var p := _spot(s, rng, 0.9)
		var r := s.width * rng.randf_range(d.blob_size.x, d.blob_size.y) * lerpf(1.3, 0.8, p.z)
		var rv := minf(r * 0.28, (s.tall - anvil_y) * 0.45)
		_add(s, Vector3(p.x, anvil_y + rv + rng.randf() * maxf(0.0, s.tall - anvil_y - rv * 2.0) * (1.0 - p.z * 0.5), p.y),
				Vector3(r, rv, r))
	left -= anvil
	# Lumps on the trunk's sides.
	for i in left:
		var a := rng.randf() * TAU
		var ly := rng.randf_range(0.1, 0.95) * anvil_y
		var shrink := lerpf(1.0, 0.75, ly / anvil_y)
		var r := trunk_r * rng.randf_range(0.3, 0.45) * shrink
		var off := trunk_r * shrink * 0.75
		_add(s, Vector3(cos(a) * off, ly, sin(a) * off), Vector3(r, r * d.squash, r))


## A flat lumpy sheet: blobs over the whole footprint, low.
static func _sheet(s: CloudSpec, rng: RandomNumberGenerator, n: int) -> void:
	var d := s.def
	for i in n:
		var p := _spot(s, rng, 0.9)
		var r := s.width * rng.randf_range(d.blob_size.x, d.blob_size.y)
		var rv := minf(r * d.squash, s.tall * 0.6)
		_add(s, Vector3(p.x, rv * 0.5 + rng.randf() * maxf(0.0, s.tall - rv * 1.5), p.y), Vector3(r, rv, r))


## A field of separate small puffs, each one to three blobs.
static func _puffs(s: CloudSpec, rng: RandomNumberGenerator, n: int) -> void:
	var d := s.def
	var left := n
	while left > 0:
		var p := _spot(s, rng, 1.0)
		var r := s.width * rng.randf_range(d.blob_size.x, d.blob_size.y)
		var y := rng.randf() * s.tall * 0.5
		var parts := mini(left, rng.randi_range(1, 3))
		for j in parts:
			var rj := r * (1.0 if j == 0 else rng.randf_range(0.55, 0.8))
			_add(s, Vector3(p.x + (rng.randf_range(-1.0, 1.0) * r if j > 0 else 0.0), y + rj * d.squash * 0.5,
					p.y + (rng.randf_range(-1.0, 1.0) * r if j > 0 else 0.0)), Vector3(rj, rj * d.squash, rj))
		left -= parts


## Long thin streaks along the local x (the wind), side by side.
static func _streaks(s: CloudSpec, rng: RandomNumberGenerator, n: int) -> void:
	var d := s.def
	for i in n:
		var r := s.width * rng.randf_range(d.blob_size.x, d.blob_size.y)
		var length := s.width * rng.randf_range(0.22, 0.45)
		var z := (float(i) / maxf(1.0, n - 1.0) - 0.5) * s.depth * 0.8 + rng.randf_range(-0.1, 0.1) * s.depth
		var x := rng.randf_range(-0.25, 0.25) * s.width
		var rv := clampf(r * d.squash, 4.0, s.tall * 0.5)
		_add(s, Vector3(x, rv + rng.randf() * maxf(0.0, s.tall - rv * 2.0), z), Vector3(length, rv, r))
