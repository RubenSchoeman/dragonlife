class_name FieldMeshes
extends RefCounted
## The plants on field plots: one small flat-shaded clump mesh per crop and
## stage (FieldRules), and where each clump stands on a plot (a grid with
## seeded jitter, draped on the terrain shape). FieldView puts them in one
## MultiMesh per crop and stage. Plain class. See docs/design/farms.md,
## "Phase 26".

## Clumps a side on a plot: grain is sown thick, leafy and root crops in rows.
const GRAIN_GRID := 7
const ROW_GRID := 5
## Clumps stand this far in from the plot's edge (share of a cell).
const EDGE := 0.5
const STRAW := Color(0.78, 0.7, 0.45)
const SOIL_DARK := Color(0.22, 0.16, 0.1)

static var _cache := {}
static var _material: StandardMaterial3D


## Clumps a side for a crop on a plot.
static func grid_of(crop: CropDef) -> int:
	return GRAIN_GRID if crop == null or crop.shape == &"grain" else ROW_GRID


## Whether a stage shows plants at all (ploughed soil is only the furrows).
static func drawn(stage: int) -> bool:
	return stage != FieldRules.PLOUGHED


## The clump mesh of `crop` at `stage` (cached; null for a ploughed plot).
static func clump(crop: CropDef, stage: int) -> ArrayMesh:
	if crop == null or not drawn(stage):
		return null
	var key := "%s:%d" % [crop.id, stage]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)  # flat shading
	match stage:
		FieldRules.STUBBLE:
			for i in 3:
				var a := TAU * i / 3.0
				_spike(st, Vector3(cos(a), 0.0, sin(a)) * 0.07, 0.025, 0.12, STRAW.darkened(0.1 * i), STRAW)
		FieldRules.SOWN:
			_mound(st, Vector3.ZERO, 0.14, 0.08, SOIL_DARK)
		FieldRules.SPROUTING:
			for i in 2:
				_spike(st, Vector3(0.04 * (i * 2 - 1), 0.0, 0.0), 0.02, 0.12 + 0.04 * i, crop.color_green, crop.color_green.lightened(0.2))
		_:
			var ripe := stage == FieldRules.RIPE
			var h := crop.height * (1.0 if ripe else 0.6)
			match crop.shape:
				&"grain":
					_grain(st, crop, h, ripe)
				&"leafy":
					_leafy(st, crop, h, ripe)
				_:
					_root(st, crop, h, ripe)
	var mesh := st.commit()
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 1.0
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, _material)
	_cache[key] = mesh
	return mesh


## Where the clumps of plot `p` stand, in the farm's own frame (y on the
## terrain shape), for `crop` with `eaten` of its portions gone (fewer
## clumps). `shape` null: on the plot's flat middle height.
static func spots(site: FarmSite, p: FarmPlot, crop: CropDef, eaten_share: float, shape: TerrainShape) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var n := grid_of(crop)
	var cell := p.size / n
	var corner := p.local - Vector3(p.size * 0.5, 0.0, p.size * 0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([site.layout_seed, p.index, 0xf1e1d])
	var xf := site.transform()
	var keep := 1.0 - clampf(eaten_share, 0.0, 1.0)
	for i in n:
		for j in n:
			var jitter := Vector3(rng.randf_range(-0.3, 0.3), 0.0, rng.randf_range(-0.3, 0.3)) * cell
			var turn := rng.randf() * TAU
			var size := rng.randf_range(0.85, 1.15)
			if rng.randf() >= keep:
				continue
			var local := corner + Vector3((j + EDGE) * cell, 0.0, (i + EDGE) * cell) + jitter
			if shape != null:
				var world := xf * local
				local.y = shape.height_at(world.x, world.z) - site.base + FarmMeshes.PLOT_LIFT
			else:
				local.y = p.centre.y - site.base
			out.append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), local))
	return out


## A thin four-sided spike from `at` up `h`, `r` wide at its foot.
static func _spike(st: SurfaceTool, at: Vector3, r: float, h: float, foot: Color, tip: Color) -> void:
	var top := at + Vector3(0.0, h, 0.0)
	var base := [at + Vector3(r, 0, 0), at + Vector3(0, 0, r), at + Vector3(-r, 0, 0), at + Vector3(0, 0, -r)]
	for i in 4:
		var a: Vector3 = base[i]
		var b: Vector3 = base[(i + 1) % 4]
		var out := ((a + b) * 0.5 - at).normalized()
		CastleMeshes.tri_out(st, a, b, top, out, foot.lerp(tip, 0.5 + 0.1 * i))


## A low four-sided mound (soil, a cabbage, a root's crown).
static func _mound(st: SurfaceTool, at: Vector3, r: float, h: float, color: Color) -> void:
	var top := at + Vector3(0.0, h, 0.0)
	var ring: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0
		ring.append(at + Vector3(cos(a) * r, h * 0.45, sin(a) * r))
	for i in 6:
		var a := ring[i]
		var b := ring[(i + 1) % 6]
		var mid := (a + b) * 0.5
		CastleMeshes.tri_out(st, a, b, top, (mid - at).normalized() + Vector3.UP, color.lightened(0.05 * (i % 2)))
		var fa := Vector3(a.x, at.y, a.z) + (a - at) * -0.1
		var fb := Vector3(b.x, at.y, b.z) + (b - at) * -0.1
		CastleMeshes.quad(st, fa, fb, b, a, (mid - at).normalized(), color.darkened(0.12))


## Wheat or barley: five stalks, ripe ones golden with ears.
static func _grain(st: SurfaceTool, crop: CropDef, h: float, ripe: bool) -> void:
	var col := crop.color_ripe if ripe else crop.color_green
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		var at := Vector3(cos(a), 0.0, sin(a)) * 0.09 * float(i % 3)
		var hh := h * (0.85 + 0.05 * i)
		_spike(st, at, 0.03, hh, col.darkened(0.25), col)
		if ripe:
			var ear := at + Vector3(0.0, hh * 0.78, 0.0)
			_spike(st, ear, 0.05, hh * 0.25, col, col.lightened(0.15))


## Cabbage: a ring of leaves round a head (ripe: a full pale head).
static func _leafy(st: SurfaceTool, crop: CropDef, h: float, ripe: bool) -> void:
	var col := crop.color_green
	var r := h * (0.75 if ripe else 0.6)
	for i in 5:
		var a := TAU * i / 5.0
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-out.z, 0.0, out.x)
		CastleMeshes.tri_out(st, out * 0.03 - side * r * 0.35, out * 0.03 + side * r * 0.35, out * r + Vector3(0, h * 0.5, 0), out + Vector3.UP, col.darkened(0.08 * (i % 2)))
	_mound(st, Vector3.ZERO, r * 0.55, h * (0.9 if ripe else 0.6), crop.color_ripe if ripe else col.lightened(0.1))


## Carrots or turnips: a tuft of leaves; ripe, the root's top shows.
static func _root(st: SurfaceTool, crop: CropDef, h: float, ripe: bool) -> void:
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		var lean := Vector3(cos(a), 0.0, sin(a)) * 0.04
		_spike(st, lean, 0.025, h * (0.8 + 0.1 * (i % 2)), crop.color_green.darkened(0.15), crop.color_green)
	if ripe:
		_mound(st, Vector3.ZERO, 0.07, 0.06, crop.color_ripe)
