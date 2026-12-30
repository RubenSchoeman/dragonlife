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
		&"bank":
			_bank(s, rng, n)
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
## the normalised distance from the middle (0..1). `wobble` (from _wobble)
## bends the outline so footprints are not all ellipses.
static func _spot(s: CloudSpec, rng: RandomNumberGenerator, spread: float, wobble: Vector4 = Vector4.ZERO) -> Vector3:
	var r := sqrt(rng.randf()) * spread
	var a := rng.randf() * TAU
	var w := _outline(a, wobble)
	return Vector3(cos(a) * r * w * s.width * 0.5, sin(a) * r * w * s.depth * 0.5, r)


## How far the outline reaches at angle `a` (1 = the ellipse).
static func _outline(a: float, wobble: Vector4) -> float:
	return 1.0 + wobble.x * sin(2.0 * a + wobble.y) + wobble.z * sin(3.0 * a + wobble.w)


## The ways a heap can be built (CloudDef.forms picks from these):
## dome: one rounded heap; twin: two towers; ridge: a long line of domes;
## lopsided: the peak to one side over a long low shelf; flat: a wide heap
## with a flat top and a few turrets; cluster: several heaps grown together.
const HEAP_FORMS: Array[StringName] = [&"dome", &"twin", &"ridge", &"lopsided", &"flat", &"cluster"]


## Cauliflower heap: columns of blobs under the domes of its form, each
## column smaller as it rises; a ring of wide low blobs makes the flat base.
## Besides the form, each heap draws its own outline, dome sharpness, blob
## size (chunky or fine) and squash, so no two look alike.
static func _heap(s: CloudSpec, rng: RandomNumberGenerator, n: int, height_share: float) -> void:
	var d := s.def
	var forms: Array = d.forms if not d.forms.is_empty() else [&"dome"]
	var form: StringName = forms[rng.randi() % forms.size()]
	s.form = form
	var tall := s.tall * height_share
	var chunk := rng.randf_range(0.7, 1.35)
	n = clampi(roundi(n / pow(chunk, 1.3)), maxi(6, d.blobs.x / 2), d.blobs.y * 2)
	var squash := d.squash * rng.randf_range(0.8, 1.15)
	var sharp := rng.randf_range(0.45, 1.3)
	var wobble := Vector4(rng.randf_range(0.0, 0.18), rng.randf() * TAU, rng.randf_range(0.0, 0.12), rng.randf() * TAU)
	var cap := INF
	# Crowns in footprint units (-1..1 across the width and depth), their
	# height share and the spread of each one's dome.
	var crown_at: Array[Vector2] = []
	var crown_h: Array[float] = []
	var spread := 1.0
	match form:
		&"twin":
			var a := rng.randf() * TAU
			var off := Vector2(cos(a), sin(a)) * rng.randf_range(0.3, 0.45)
			crown_at = [off, -off]
			crown_h = [1.0, rng.randf_range(0.55, 0.95)]
			spread = 0.65
		&"ridge":
			s.depth *= rng.randf_range(0.45, 0.65)
			var k := rng.randi_range(3, 5)
			for i in k:
				crown_at.append(Vector2(lerpf(-0.6, 0.6, float(i) / (k - 1)) + rng.randf_range(-0.08, 0.08), rng.randf_range(-0.2, 0.2)))
				crown_h.append(rng.randf_range(0.45, 1.0))
			crown_h[rng.randi() % k] = 1.0
			spread = 0.45
		&"lopsided":
			var a := rng.randf() * TAU
			crown_at = [Vector2(cos(a), sin(a)) * rng.randf_range(0.35, 0.55), Vector2(cos(a), sin(a)) * -0.35]
			crown_h = [1.0, rng.randf_range(0.25, 0.4)]
			spread = 0.85
		&"flat":
			cap = tall * rng.randf_range(0.55, 0.75)
			sharp = rng.randf_range(0.25, 0.45)
			crown_at = [Vector2.ZERO]
			crown_h = [1.0]
			for i in rng.randi_range(1, 3):
				crown_at.append(Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5)))
				crown_h.append(rng.randf_range(0.75, 1.0))
		&"cluster":
			var k := rng.randi_range(3, 5)
			for i in k:
				var a := TAU * i / k + rng.randf_range(-0.5, 0.5)
				crown_at.append(Vector2(cos(a), sin(a)) * rng.randf_range(0.2, 0.55))
				crown_h.append(rng.randf_range(0.35, 0.8))
			crown_h[rng.randi() % k] = 1.0
			spread = 0.42
		_:
			crown_at = [Vector2(rng.randf_range(-0.15, 0.15), rng.randf_range(-0.15, 0.15))]
			crown_h = [1.0]
	var big := s.width * d.blob_size.y * chunk
	var small := s.width * d.blob_size.x * chunk
	var hx := s.width * 0.5
	var hz := s.depth * 0.5
	var dome := func(x: float, z: float) -> float:
		var most := 0.0
		for k in crown_at.size():
			var q := Vector2((x / hx - crown_at[k].x) / spread, (z / hz - crown_at[k].y) / spread)
			most = maxf(most, tall * crown_h[k] * pow(maxf(0.0, 1.0 - q.length_squared()), sharp))
		# A flat top: the dome cut off, turrets (crowns over the cap) stand out.
		if most > cap:
			var turret := 0.0
			for k in range(1, crown_at.size()):
				var q := Vector2(x / hx - crown_at[k].x, z / hz - crown_at[k].y) / 0.18
				turret = maxf(turret, tall * crown_h[k] * maxf(0.0, 1.0 - q.length_squared()))
			most = maxf(cap, minf(most, turret))
		return most
	# A big blob on top of each crown, so every dome has a peak.
	for k in crown_at.size():
		var cx := crown_at[k].x * hx
		var cz := crown_at[k].y * hz
		var h: float = dome.call(cx, cz)
		var cr := big * (0.75 if crown_h[k] >= 1.0 else lerpf(0.5, 0.7, crown_h[k]))
		cr = minf(cr, h / maxf(squash, 0.1) * 0.9)
		_add(s, Vector3(cx, maxf(cr * squash * 0.4, h - cr * squash), cz), Vector3(cr, cr * squash, cr))
	# Base ring, following the outline.
	var ring := maxi(3, n / 4)
	for i in ring:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / ring
		var rr := rng.randf_range(0.55, 0.8) * _outline(a, wobble)
		var r := lerpf(small, big, rng.randf_range(0.3, 0.8))
		var bx := cos(a) * rr * hx
		var bz := sin(a) * rr * hz
		_add(s, Vector3(bx, r * squash * 0.35, bz), Vector3(r, r * squash * 0.7, r))
	# Columns under the domes: first one up to each crown (so no top floats
	# free), then at random spots.
	var left := n - crown_at.size() - ring
	var tries := 0
	while left > 0 and tries < n * 4:
		var spine := tries < crown_at.size()
		var p := Vector3(crown_at[tries].x * hx, crown_at[tries].y * hz, crown_at[tries].length()) if spine \
				else _spot(s, rng, 0.85, wobble)
		tries += 1
		var under: float = dome.call(p.x, p.y)
		if under < tall * 0.08:
			continue
		var top := under * (0.92 if spine else rng.randf_range(0.6, 1.0))
		var r := big * rng.randf_range(0.9, 1.1) if spine else lerpf(big, small, p.z) * rng.randf_range(0.75, 1.15)
		var y := r * squash * 0.4
		while left > 0:
			var rv := r * squash
			_add(s, Vector3(p.x + rng.randf_range(-0.2, 0.2) * r, minf(y, maxf(rv * 0.4, top - rv)),
					p.y + rng.randf_range(-0.2, 0.2) * r), Vector3(r, rv, r))
			left -= 1
			if y + rv >= top:
				break
			y += rv * rng.randf_range(0.6, 0.9)
			r *= rng.randf_range(0.93, 0.98) if spine else rng.randf_range(0.8, 0.92)
			if spine:
				r = maxf(r, small)
			elif r < small * 0.6:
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


## A deep heavy bank, solid from base to top (a storm's base): pouches
## hanging at different heights under it, a wall of big lobes round its side
## that bulges out over the foot, and a broken, domed top.
static func _bank(s: CloudSpec, rng: RandomNumberGenerator, n: int) -> void:
	var d := s.def
	var hx := s.width * 0.5
	var hz := s.depth * 0.5
	var pouches := n * 3 / 10
	var top := n * 3 / 10
	var wall := n - pouches - top
	for i in pouches:
		var p := _spot(s, rng, 0.85)
		var r := s.width * rng.randf_range(d.blob_size.x, d.blob_size.y)
		var rv := minf(r * d.squash, s.tall * 0.3)
		_add(s, Vector3(p.x, rv * rng.randf_range(0.75, 1.3), p.y), Vector3(r, rv, r))
	# Rings one above the other, the middle ones the widest.
	var rings := 3
	for i in wall:
		var ring := i % rings
		var share := (ring + 0.5) / rings
		var a := TAU * (float(i) / wall * rings + ring * 0.37 + rng.randf_range(-0.05, 0.05))
		var out: float = [0.62, 0.8, 0.66][ring] * rng.randf_range(0.88, 1.1)
		var r := s.width * lerpf(d.blob_size.x, d.blob_size.y, rng.randf_range(0.45, 1.0))
		var rv := minf(r * d.squash, s.tall * 0.3)
		_add(s, Vector3(cos(a) * hx * out, lerpf(rv, s.tall - rv, share) + rng.randf_range(-0.06, 0.06) * s.tall, sin(a) * hz * out),
				Vector3(r, rv, r))
	for i in top:
		var p := _spot(s, rng, 0.7) if i > 0 else Vector3.ZERO
		var r := s.width * lerpf(d.blob_size.y, d.blob_size.x, p.z) * rng.randf_range(0.9, 1.15)
		var rv := minf(r * d.squash, s.tall * 0.3)
		_add(s, Vector3(p.x, (s.tall - rv) * lerpf(1.0, 0.8, p.z), p.y), Vector3(r, rv, r))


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
